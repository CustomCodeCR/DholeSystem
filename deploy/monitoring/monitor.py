#!/usr/bin/env python3
"""Independent host observer. Docker read-only inspection; no Docker socket in Gateway."""
import concurrent.futures
import datetime as dt
import fcntl
import json
import io
import select
import tarfile
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import uuid
from pathlib import Path

APIS = ("gateway", "auth", "crm", "operations", "analytics", "config", "auditlogs",
        "pricing", "dataExtraction", "ai", "agent", "hermes", "dynamics-connector",
        "reports", "notifications", "storage", "content", "courier", "integrations")
WORKERS = {
    "auth-workers": "auth-workers", "crm-workers": "crm-workers",
    "operations-workers": "operations-workers", "analytics-workers": "analytics-workers",
    "config-workers": "config-workers", "auditlogs-workers": "auditlogs-workers",
    "pricing-workers": "pricing-workers", "dataExtraction-workers": "dataextraction-workers",
    "ai-workers": "ai-workers", "agent-workers": "dhole-agent-workers",
    "dynamics-connector-workers": "dynamics-worker", "reports-workers": "reports-workers",
    "notifications-workers": "notifications-workers", "storage-workers": "storage-workers",
    "content-workers": "content-workers", "courier-workers": "courier-workers",
    "integrations-workers": "integrations-workers",
}
VERSION = re.compile(r"^v?(\d+\.\d+\.\d+)(?:[-+][0-9A-Za-z.-]+)?$")
EVENT = "notifications.notification.requested"
def utc():
    return dt.datetime.now(dt.timezone.utc).isoformat()

def result(status, verification, reason="", code=None, latency=None, version=None):
    return {"status": status, "verification": verification, "reason": reason,
            "statusCode": code, "latencyMs": latency, "version": version, "checkedAt": utc()}

def version_of(data):
    if not isinstance(data, dict): return None
    value = data.get("version") or data.get("serviceVersion") or data.get("applicationVersion")
    if not isinstance(value, str): return None
    match = VERSION.fullmatch(value)
    return match.group(1) if match else None

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

def http(url, limit=4096):
    start = time.monotonic()
    request = urllib.request.Request(url, headers={"Cache-Control": "no-cache", "User-Agent": "DholeMonitoring/1.0"})
    try:
        with urllib.request.build_opener(NoRedirect()).open(request, timeout=8) as response:
            return response.status, response.headers.get_content_type(), response.read(limit), round((time.monotonic()-start)*1000)
    except urllib.error.HTTPError as error:
        return error.code, "", b"", round((time.monotonic()-start)*1000)
    except (OSError, ValueError):
        return None, "", b"", round((time.monotonic()-start)*1000)

def probe_api(origin, key):
    code, media, body, latency = http(origin + "/api/health/" + ("data-extraction" if key == "dataExtraction" else key))
    if code in (401, 403, 424, 429):
        return result("unknown", "http", "probe_unavailable", code, latency)
    if code is None or not 200 <= code < 300 or media == "text/html":
        return result("offline", "http", "http_failure", code, latency)
    data = {}
    if media == "application/json":
        try: data = json.loads(body)
        except (ValueError, UnicodeError): return result("offline", "http", "invalid_response", code, latency)
    if isinstance(data, dict) and str(data.get("status", "")).lower() in ("unhealthy", "unavailable", "notready"):
        return result("offline", "http", "unhealthy", code, latency, version_of(data))
    return result("online", "http", "", code, latency, version_of(data))

def probe_web(origin, require_version=True):
    if not origin: return result("unknown", "http", "not_configured")
    code, media, _, latency = http(origin + "/")
    if code is None or not 200 <= code < 300 or media != "text/html":
        return result("offline", "http", "http_failure", code, latency)
    if not require_version:
        return result("online", "http", "", code, latency)
    vcode, vmedia, body, vlatency = http(origin + "/version.json")
    try: version = version_of(json.loads(body)) if vmedia == "application/json" else None
    except (ValueError, UnicodeError): version = None
    if vcode != 200 or not version:
        return result("offline", "http", "invalid_response", vcode, latency+vlatency)
    return result("online", "http", "", code, latency+vlatency, version)

def docker(*args):
    return subprocess.run(["docker", *args], check=True, capture_output=True, text=True, timeout=12).stdout.strip()

def worker_status(states):
    if not states: return result("offline", "process", "container_missing")
    if any(not s.get("Running") or s.get("Restarting") for s in states):
        return result("offline", "process", "process_stopped")
    health = [(s.get("Health") or {}).get("Status") for s in states]
    if "unhealthy" in health: return result("offline", "health", "unhealthy")
    if "starting" in health: return result("unknown", "health", "starting")
    if all(h == "healthy" for h in health): return result("online", "health")
    return result("online", "process", "process_only")

# Read-only, bounded local snapshots from actual worker loops. No HTTP port or
# Docker socket is exposed to Gateway or browser. Old images retain process-only evidence.
WORKER_HEALTH_PATH = "/tmp/dhole-worker-health.json"
WORKER_PROBE_NAMES = frozenset(("outbox", "redis-stream", "realtime-outbox",
    "notification-dispatch", "queue-dispatch", "schedule-dispatch", "durable-jobs"))
NATIVE_WORKERS = frozenset(("crm-workers", "courier-workers"))

def decode_worker_snapshot(raw, key, state, now=None):
    now = now or dt.datetime.now(dt.timezone.utc)
    try:
        if len(raw) > 4096:
            raise ValueError("oversized worker snapshot")
        data = json.loads(raw)
        if data["schemaVersion"] != 1 or data["service"] != key:
            raise ValueError("wrong worker identity")
        version = version_of(data)
        if not version:
            raise ValueError("missing runtime version")
        checked = dt.datetime.fromisoformat(data["checkedAt"].replace("Z", "+00:00"))
        started = dt.datetime.fromisoformat(state["StartedAt"].replace("Z", "+00:00"))
        age = (now - checked).total_seconds()
        if age < -10 or checked < started:
            raise ValueError("snapshot predates active worker")
        if age > 120:
            return result("unknown", "health", "worker_probe_stale", version=version)
        checks = data["checks"]
        native = data["nativeHealth"]
        if (not isinstance(checks, dict) or not set(checks) <= WORKER_PROBE_NAMES
                or not all(v in ("ready", "failed", "stale", "starting") for v in checks.values())
                or native not in ("ready", "failed", "not_configured")):
            raise ValueError("invalid worker evidence")
        values = set(checks.values())
        expected = ("disabled" if not checks else
                    "unhealthy" if native == "failed" or values & {"failed", "stale"} else
                    "starting" if "starting" in values else "ready")
        if data["status"] != expected:
            raise ValueError("inconsistent worker health")
        if expected == "ready":
            check = result("online", "health", version=version)
        elif expected == "unhealthy":
            check = result("offline", "health", "worker_probe_failed", version=version)
        elif expected == "disabled":
            check = result("unknown", "health", "worker_probe_disabled", version=version)
        else:
            check = result("unknown", "health", "worker_probe_starting", version=version)
        check["checkedAt"] = checked.isoformat()
        check["evidence"] = sorted(checks)
        return check
    except (ValueError, TypeError, KeyError, AttributeError, UnicodeError, OverflowError):
        return result("unknown", "health", "worker_probe_invalid")

def read_worker_snapshot(container, key, state):
    # docker cp streams a tar archive from the exact running container. Never
    # extract to disk or follow links; bound both duration and memory.
    try:
        with subprocess.Popen(["docker", "cp", container + ":" + WORKER_HEALTH_PATH, "-"],
                              stdout=subprocess.PIPE, stderr=subprocess.DEVNULL) as process:
            raw = bytearray()
            deadline = time.monotonic() + 5
            try:
                while True:
                    left = deadline - time.monotonic()
                    if left <= 0 or not select.select([process.stdout], [], [], left)[0]:
                        raise TimeoutError()
                    chunk = os.read(process.stdout.fileno(), 4096)
                    if not chunk:
                        break
                    raw.extend(chunk)
                    if len(raw) > 32768:
                        raise ValueError("oversized worker archive")
                if process.wait(timeout=max(0.1, deadline-time.monotonic())) != 0:
                    return None  # Legacy image without the readiness file.
            except (ValueError, TimeoutError, subprocess.TimeoutExpired):
                process.kill()
                process.wait()
                return result("unknown", "health", "worker_probe_invalid")
        with tarfile.open(fileobj=io.BytesIO(raw), mode="r:") as archive:
            members = archive.getmembers()
            if len(members) != 1 or not members[0].isfile() or members[0].size > 4096:
                raise ValueError("invalid worker archive")
            if Path(members[0].name).name != Path(WORKER_HEALTH_PATH).name:
                raise ValueError("wrong worker archive entry")
            with archive.extractfile(members[0]) as stream:
                return decode_worker_snapshot(stream.read(4097), key, state)
    except (OSError, ValueError, tarfile.TarError, subprocess.SubprocessError, TypeError):
        return result("unknown", "health", "worker_probe_invalid")

def functional_worker_status(key, ids, states):
    baseline = worker_status(states)
    if baseline["status"] != "online" or key in NATIVE_WORKERS:
        return baseline
    checks = [read_worker_snapshot(cid, key, state) for cid, state in zip(ids, states)]
    if all(check is None for check in checks):
        return baseline
    for status in ("offline", "unknown"):
        for check in checks:
            if check is not None and check["status"] == status:
                return check
    if any(check is None for check in checks):
        return result("unknown", "health", "worker_probe_missing")
    if len({check["version"] for check in checks}) != 1:
        return result("unknown", "health", "worker_probe_invalid")
    # All replicas must prove readiness, not just the first responding worker.
    check = min(checks, key=lambda item: item["checkedAt"])
    check["evidence"] = sorted(set.intersection(*(set(item.get("evidence", [])) for item in checks)))
    return check

def worker_project(project, key):
    if key == "dynamics-connector-workers":
        return "dhole-dynamics-staging" if project == "dhole-staging" else "dhole-dynamics-production"
    if key == "integrations-workers":
        return "dhole-staging-integrations" if project == "dhole-staging" else "dhole-integrations"
    return project

def probe_active_agent():
    # Same generation selection as the production Agent orchestrator. Never probe staging.
    candidates = []
    for line in docker("ps", "--format", '{{.ID}}|{{.Label "com.docker.compose.project"}}|{{.Label "com.docker.compose.service"}}').splitlines():
        cid, project, service = line.split("|", 2)
        if project == "dhole" and service == "dhole-agent-workers":
            candidates.append((cid, project, service))
        elif re.fullmatch(r"dhole-agent-prod[1-9][0-9]*", project):
            expected = "dhole-agent-workers-prod1" if project == "dhole-agent-prod1" else "dhole-agent-workers"
            if service == expected:
                candidates.append((cid, project, service))
    if not candidates:
        return worker_status([])
    if len(candidates) != 1:
        return result("unknown", "process", "observer_unavailable")
    cid, project, service = candidates[0]
    inspected = json.loads(docker("inspect", cid))[0]
    if "dhole" not in inspected["NetworkSettings"]["Networks"]:
        return result("unknown", "process", "observer_unavailable")
    check = functional_worker_status("agent-workers", [cid], [inspected["State"]])
    check["target"] = project + "/" + service
    return check

def probe_worker(project, key, service):
    if project == "dhole" and key == "agent-workers":
        try:
            return probe_active_agent()
        except (OSError, subprocess.SubprocessError, ValueError, KeyError, IndexError, TypeError):
            return result("unknown", "process", "observer_unavailable")
    project = worker_project(project, key)
    try:
        ids = docker("ps", "-aq", "--filter", "label=com.docker.compose.project="+project,
                     "--filter", "label=com.docker.compose.service="+service).splitlines()
        if not ids: return worker_status([])
        states = [json.loads(line) for line in docker("inspect", "--format", "{{json .State}}", *ids).splitlines()]
        return functional_worker_status(key, ids, states)
    except (OSError, subprocess.SubprocessError, ValueError):
        return result("unknown", "process", "observer_unavailable")

def scan(config):
    gateway = probe_api(config["apiOrigin"], "gateway")
    checks = {"gateway": gateway}
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        tasks = {pool.submit(probe_worker, config["project"], key, service): key for key, service in WORKERS.items()}
        for key in APIS:
            if key == "gateway": continue
            if gateway["status"] == "online":
                tasks[pool.submit(probe_api, config["apiOrigin"], key)] = key
            else:
                checks[key] = result("unknown", "http", "gateway_unavailable")
        for key, origin, version in (("web", config.get("erpOrigin"), True),
                                      ("galago-web", config.get("courierOrigin"), True),
                                      ("pangolin-web", config.get("pangolinOrigin"), False)):
            tasks[pool.submit(probe_web, origin, version)] = key
        for task in concurrent.futures.as_completed(tasks):
            checks[tasks[task]] = task.result()
    # Preserve Courier's existing HTTP readiness; CRM retains native Docker health.
    if gateway["status"] == "online" and checks["courier-workers"]["status"] == "online":
        readiness = probe_api(config["apiOrigin"], "courier-workers")
        if readiness["status"] != "unknown":
            readiness["verification"] = "health"
            checks["courier-workers"] = readiness
    for key, service in WORKERS.items():
        project = worker_project(config["project"], key)
        checks[key].setdefault("target", project + "/" + service)
    for key, origin in (("web", config.get("erpOrigin")), ("galago-web", config.get("courierOrigin")), ("pangolin-web", config.get("pangolinOrigin"))):
        if origin: checks[key]["target"] = origin
    return checks

def advance(state, checks, channels):
    states = state.setdefault("states", {})
    history = state.setdefault("history", [])
    outbox = state.setdefault("outbox", [])
    for key, check in checks.items():
        s = states.setdefault(key, {"active": False, "previous": "", "count": 0})
        current = check["status"]
        s["count"] = s["count"] + 1 if s["previous"] == current else 1
        s["previous"] = current
        if current == "unknown" or s["count"] < 2: continue
        active = current == "offline"
        if s["active"] == active: continue
        s["active"] = active
        incident = {"id": str(uuid.uuid4()), "key": key, "status": current,
                    "at": check["checkedAt"], "reason": check.get("reason", "")}
        history.append(incident)
        for channel in channels:
            outbox.append({"incident": incident, "channel": channel})
    state["history"] = history[-200:]
    return state

def redis_container(config):
    name = config.get("redisContainer")
    if name:
        ids = [name]
    elif config["project"] == "dhole-staging":
        ids = docker("ps", "-q", "--filter", "label=com.docker.compose.project=dhole-staging-infra",
                     "--filter", "label=com.docker.compose.service=redis").splitlines()
    else:
        ids = ["redis"]
    if len(ids) != 1 or not re.fullmatch(r"[a-zA-Z0-9][a-zA-Z0-9_.-]*", ids[0]): raise RuntimeError("Redis container ambiguous or invalid")
    networks = json.loads(docker("inspect", "--format", "{{json .NetworkSettings.Networks}}", ids[0]))
    if config["project"] not in networks: raise RuntimeError("Redis environment mismatch")
    return ids[0]

def subscribers(config):
    output = docker("exec", redis_container(config), "redis-cli", "--raw", "SMEMBERS",
                    "dhole.monitoring:subscribers:"+config["project"])
    values = []
    for value in output.splitlines():
        if not value: continue
        values.append(str(uuid.UUID(value)))
    return sorted(set(values))

def publish(config, item):
    event = item["incident"]
    channel = item["channel"]
    allowed = set(config.get("userIds" if channel == "System" else "emails", []))
    # Never deliver to a new subscriber retroactively or to an unsubscribed user.
    target = sorted(allowed.intersection(item.get("recipients", [])))
    recipients = ([{"userId": x, "address": ""} for x in target]
                  if channel == "System" else [{"address": x} for x in target])
    if not recipients: return
    recovered = event["status"] == "online"
    subject = ("Servicio recuperado" if recovered else "Servicio sin conexión") + ": " + event["key"]
    payload = {"notificationType": "monitoring.service.recovered" if recovered else "monitoring.service.down",
               "channel": channel, "entityType": "service-monitor", "entityId": event["key"],
               "idempotencyKey": "monitoring:" + config["project"] + ":" + event["id"] + ":" + channel,
               "subject": "["+config["project"]+"] "+subject,
               "body": subject + "\nFecha UTC: " + event["at"] + "\nRevise Plataforma / Estado de servicios.",
               "recipients": recipients, "maxAttempts": 3}
    output = docker("exec", redis_container(config), "redis-cli", "--raw", "XADD",
                    "dhole.notifications.events", "*", "message_type", EVENT,
                    "payload_json", json.dumps(payload, ensure_ascii=False),
                    "header:message_id", event["id"], "header:message_type", EVENT,
                    "header:source_service", "DholeMonitoring", "header:created_at_utc", utc())
    if not re.fullmatch(r"\d+-\d+", output): raise RuntimeError("Redis did not acknowledge notification")

def atomic(path, data, mode):
    # Unique temporary files avoid ownership conflicts after a runner changes.
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent, delete=False) as f:
        temporary = f.name
        os.fchmod(f.fileno(), mode)
        json.dump(data, f, ensure_ascii=False)
        f.flush()
        os.fsync(f.fileno())
    os.replace(temporary, path)
    directory = os.open(path.parent, os.O_RDONLY)
    try: os.fsync(directory)
    finally: os.close(directory)

def run(config_path):
    os.umask(0o007)
    config = json.loads(config_path.read_text())
    if config["project"] not in ("dhole", "dhole-staging"): raise ValueError("Invalid environment")
    public = Path(config["snapshotDir"])
    state_path = config_path.parent / "state.json"
    with open(config_path.parent / "lock", "a") as lock:
        try: fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError: return
        state = json.loads(state_path.read_text()) if state_path.exists() else {}
        # Two runners may schedule the same environment. A shared lock and interval
        # prevent duplicate cycles and premature debounce transitions.
        if time.time() - state.get("lastScanStarted", 0) < 20 and (public / "status.json").exists(): return
        state["lastScanStarted"] = time.time()
        # Retain historical incident records; do not send alerts for a retired monitor.
        retired = [item for item in state.get("outbox", []) if item.get("incident", {}).get("key") == "fennec-web"]
        if retired:
            state.setdefault("retiredOutbox", []).extend(retired)
            state["outbox"] = [item for item in state["outbox"] if item not in retired]
        checks = scan(config)
        try:
            state["subscriberCache"] = subscribers(config)
            subscriptions_available = True
        except (OSError, subprocess.SubprocessError, ValueError, RuntimeError):
            subscriptions_available = False
        config["userIds"] = sorted(set(config.get("userIds", []) + state.get("subscriberCache", [])))
        channels = (["System"] if config.get("userIds") else []) + (["Email"] if config.get("emails") else [])
        advance(state, checks, channels)
        for item in state.get("outbox", []):
            if "recipients" not in item:
                item["recipients"] = config.get("userIds" if item["channel"] == "System" else "emails", [])
        # Commit incident and outbox atomically before publishing. Retries retain idempotencyKey.
        atomic(state_path, state, 0o660)
        for item in list(state.get("outbox", []))[:20]:
            if not subscriptions_available: break
            try: publish(config, item)
            except (OSError, subprocess.SubprocessError, ValueError, RuntimeError):
                break
            state["outbox"].remove(item)
            atomic(state_path, state, 0o660)
        for key, check in checks.items():
            check["incidentActive"] = state["states"][key]["active"]
        atomic(public / "status.json", {"schemaVersion": 1, "checkedAt": utc(), "environment": config["project"],
            "checks": checks, "incidents": [event for event in state["history"] if event.get("key") != "fennec-web"][-50:],
            "notificationConfigured": bool(channels), "subscriptionAvailable": subscriptions_available, "pendingNotifications": len(state["outbox"])}, 0o644)

if __name__ == "__main__":
    run(Path(sys.argv[1]))

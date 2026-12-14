#!/usr/bin/env python3
"""Read-only staging diagnostics. No real JWTs, secret values or response bodies."""
import concurrent.futures
import datetime
import json
import subprocess
import sys
import urllib.error
import urllib.request
from pathlib import Path

ALIASES = ("gateway", "auth", "crm", "operations", "integrations", "analytics",
           "config", "auditlogs", "pricing", "data-extraction", "ai", "agent",
           "hermes", "dynamics-connector", "reports", "notifications", "storage",
           "content", "courier", "courier-workers", "web", "galago-web", "pangolin-web")
ORIGIN = "http://127.0.0.1:18080"
WEB = "http://127.0.0.1:18081"
PROJECTS = ("dhole-staging", "dhole-staging-integrations", "dhole-dynamics-staging")

class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None

def status(url, headers=None):
    try:
        with urllib.request.build_opener(NoRedirect()).open(
                urllib.request.Request(url, headers=headers or {}), timeout=12) as r:
            return r.status
    except urllib.error.HTTPError as e:
        return e.code
    except (OSError, ValueError):
        return None

def docker(*args):
    return subprocess.run(["docker", *args], check=True, capture_output=True,
                          text=True, timeout=20).stdout.strip()

# Each named API must parse a large header itself, not only at the Gateway.
API_CONTAINERS = {
    "dhole-staging": ("auth-api","crm-api","operations-api","analytics-api","config-api",
                      "auditlogs-api","pricing-api","dataextraction-api","ai-api","dhole-agent-api",
                      "reports-api","notifications-api","storage-api","content-api","courier-api","api-gateway"),
    "dhole-staging-integrations": ("integrations-api",),
    "dhole-dynamics-staging": ("dynamics-api",),
}

def direct_status(url, size=0):
    headers = {"Authorization": "Bearer " + "x" * size} if size else {}
    try:
        opener = urllib.request.build_opener(urllib.request.ProxyHandler({}), NoRedirect())
        with opener.open(urllib.request.Request(url, headers=headers), timeout=3) as r:
            return r.status
    except urllib.error.HTTPError as e:
        return e.code
    except (OSError, ValueError):
        return None

def probe_container(project, service):
    try:
        ids = docker("ps", "-q", "--filter", "label=com.docker.compose.project="+project,
                     "--filter", "label=com.docker.compose.service="+service).splitlines()
        if len(ids) != 1:
            return service, "missing or ambiguous container", False
        networks = json.loads(docker("inspect", "--format", "{{json .NetworkSettings.Networks}}", ids[0]))
        ip = networks.get("dhole-staging", {}).get("IPAddress")
        if not ip:
            return service, "staging network unavailable", False
        import ipaddress
        if not ipaddress.ip_address(ip).is_private:
            return service, "unexpected non-private address", False
        exposed = json.loads(docker("inspect", "--format", "{{json .Config.ExposedPorts}}", ids[0])) or {}
        ports = list(dict.fromkeys([int(p.split("/")[0]) for p in exposed if p.endswith("/tcp")] +
                                   [8080, 5203, 5204, 5205, 5206, 5207, 5208, 5209]))
        for port in ports:
            for path in ("/health", "/ready", "/health/ready"):
                url = f"http://{ip}:{port}{path}"
                baseline = direct_status(url)
                if baseline != 200:
                    continue
                values = [direct_status(url, size) for size in (1024, 48*1024, 96*1024)]
                # Public health may return 200 or auth rejection with invalid credentials.
                passed = all(v in (200, 401, 403) for v in values)
                return service, f"baseline={baseline}, header probes={values}", passed
        return service, "no reachable HTTP health endpoint", False
    except (OSError, ValueError, KeyError, subprocess.SubprocessError, TypeError):
        return service, "direct probe unavailable", False

def main():
    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        results = dict(zip(ALIASES, pool.map(lambda k: status(ORIGIN + "/api/health/" + k), ALIASES)))
    for key, code in results.items():
        print(f"Gateway health {key}: {code if code is not None else 'no response'}")
        if key in ("galago-web", "pangolin-web"):
            if code == 424:
                failures.append("Public web monitor not configured " + key)
        elif key != "hermes" and code != 200:
            failures.append("Gateway health " + key)
    for base in (WEB, ORIGIN):
        for size in (1024, 48 * 1024, 96 * 1024):
            # Intentionally invalid token: the only accepted result is auth rejection.
            code = status(base + "/api/monitoring/status", {"Authorization": "Bearer " + "x" * size})
            print(f"Header probe {base} {size} bytes: {code}")
            if code not in (401, 403):
                failures.append(f"Header probe {base} {size}")
    for size in (1024, 48*1024, 96*1024):
        code = status(ORIGIN + "/api/auth/system-access/erp", {"Authorization": "Bearer " + "x" * size})
        print(f"Delegated Auth header {size}: {code}")
        if code not in (401,403):
            failures.append("Delegated Auth header budget")
    with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool:
        futures = [pool.submit(probe_container, project, service)
                   for project, services in API_CONTAINERS.items() for service in services]
        for future in concurrent.futures.as_completed(futures):
            service, evidence, passed = future.result()
            print(f"Direct API header {service}: {evidence}")
            if not passed:
                failures.append("Direct API header " + service)
    for project in PROJECTS:
        rows = docker("ps", "-a", "--filter", "label=com.docker.compose.project=" + project,
                      "--format", '{{.Label "com.docker.compose.service"}}|{{.Status}}').splitlines()
        print(f"Compose project {project}: {len(rows)} containers")
        for row in rows:
            print(row)
            if not row.split("|", 1)[-1].startswith("Up ") or "(unhealthy)" in row:
                failures.append("Container " + project + "/" + row.split("|", 1)[0])
    try:
        path = Path("/opt/dhole/monitoring/dhole-staging/public/status.json")
        data = json.loads(path.read_text())
        age = (datetime.datetime.now(datetime.timezone.utc) -
               datetime.datetime.fromisoformat(data["checkedAt"])).total_seconds()
        assert data["environment"] == "dhole-staging" and data["schemaVersion"] == 1
        assert 0 <= age < 120 and len(data["checks"]) == 39
        print(f"Observer: fresh snapshot age {round(age)} seconds; {len(data['checks'])} checks")
        for key, check in sorted(data["checks"].items()):
            print(f"Observer {key}: {check.get('status')} ({check.get('reason') or 'ok'})")
        # The 7.0.31 release may not claim health on an older running image.
        manifest = json.loads((Path(__file__).resolve().parents[2] / "release-manifest.json").read_text())
        worker_release = manifest.get("workerHealthRelease731", {})
        for key, expected in worker_release.get("workers", {}).items():
            check = data["checks"].get(key, {})
            disabled = (expected.get("allowDisabled") is True and check.get("status") == "unknown"
                        and check.get("reason") == "worker_probe_disabled")
            valid = (check.get("verification") == "health"
                     and check.get("version") == expected["version"]
                     and (disabled or check.get("status") == "online")
                     and set(expected["requiredEvidence"]) <= set(check.get("evidence", [])))
            print(f"Worker functional {key}: version={check.get('version')}, verification={check.get('verification')}, accepted={valid}")
            if not valid:
                failures.append("Worker functional readiness " + key)
        for key in worker_release.get("existingNativeWorkers", []):
            check = data["checks"].get(key, {})
            if check.get("status") != "online" or check.get("verification") != "health":
                failures.append("Native worker readiness " + key)
    except (OSError, ValueError, TypeError, KeyError, AssertionError):
        failures.append("Observer missing, stale or invalid")
        print("Observer snapshot missing, stale or invalid")
    if failures:
        for failure in failures:
            print("::error::" + failure)
        return 1
    return 0

if __name__ == "__main__":
    if "--self-test" in sys.argv:
        assert len(ALIASES) == 23 and len(set(ALIASES)) == 23
        assert all("staging" in p for p in PROJECTS)
        assert ORIGIN.endswith(":18080") and WEB.endswith(":18081")
        assert sum(map(len, API_CONTAINERS.values())) == 18
        assert set(API_CONTAINERS) == set(PROJECTS)
        print("PASS: staging-only diagnostics inventory")
    else:
        sys.exit(main())

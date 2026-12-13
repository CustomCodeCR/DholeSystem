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

def main():
    failures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as pool:
        results = dict(zip(ALIASES, pool.map(lambda k: status(ORIGIN + "/api/health/" + k), ALIASES)))
    for key, code in results.items():
        print(f"Gateway health {key}: {code if code is not None else 'no response'}")
        if key not in ("hermes", "galago-web", "pangolin-web") and code != 200:
            failures.append("Gateway health " + key)
    for base in (WEB, ORIGIN):
        for size in (1024, 48 * 1024, 96 * 1024):
            # Intentionally invalid token: the only accepted result is auth rejection.
            code = status(base + "/api/monitoring/status", {"Authorization": "Bearer " + "x" * size})
            print(f"Header probe {base} {size} bytes: {code}")
            if code not in (401, 403):
                failures.append(f"Header probe {base} {size}")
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
        print("PASS: staging-only diagnostics inventory")
    else:
        sys.exit(main())

#!/usr/bin/env python3
"""Validate planned Pricing credentials and active Reports, before replacement."""
import json
import subprocess
import sys

CAPABILITIES = ("Template", "QuoteGroup", "Tabular")

def validate(services, runtime):
    reports = services["reports-api"]["environment"]
    keys = [reports.get("Reports__InternalKeys__" + cap) for cap in CAPABILITIES]
    if any(not isinstance(k, str) or len(k) < 32 for k in keys) or len(set(keys)) != len(keys):
        raise ValueError("Missing, weak or reused Reports credentials")
    for cap, key in zip(CAPABILITIES, keys):
        if runtime.get("Reports__InternalKeys__" + cap) != key:
            raise ValueError("Active Reports credential differs from plan")
        for service in ("pricing-api", "pricing-workers"):
            if services[service]["environment"].get("Reports__Client__InternalKeys__" + cap) != key:
                raise ValueError("Pricing credential differs from plan")

def run(*args):
    return subprocess.check_output(list(args), stderr=subprocess.DEVNULL, text=True)

def main():
    try:
        compose = ("docker", "compose", *sys.argv[1:])
        services = json.loads(run(*compose, "config", "--format", "json"))["services"]
        cid = run(*compose, "ps", "-q", "reports-api").strip()
        if not cid or "\n" in cid:
            raise ValueError("Expected one active Reports container")
        container = json.loads(run("docker", "inspect", cid))[0]
        if not container["State"]["Running"]:
            raise ValueError("Reports container not running")
        runtime = dict(item.split("=", 1) for item in container["Config"]["Env"] if "=" in item)
        validate(services, runtime)
    except (OSError, subprocess.SubprocessError, KeyError, IndexError, ValueError, TypeError):
        raise SystemExit("::error::Reports/Pricing credential preflight failed; no container changed (values hidden)")
    print("Reports/Pricing credentials match active Reports (values hidden)")
if __name__ == "__main__":
    main()

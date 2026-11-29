"""Read-only integration preflight; never creates PRs or deploys.

The inventory is an observation, not live GitHub attestation. Refresh it
from authenticated GitHub before each review. QA evidence is independently
required by verify_operations_origin_qa.py.
"""
import argparse
import json
import re
from pathlib import Path

from verify_operations_origin_qa import inspect as inspect_qa, RELEASE_PROFILES

RELEASE = "DH-20261128-OPERATIONS-ORIGIN"
BRANCH = "feature/operations-origin-workflow"


def sha(value):
    return isinstance(value, str) and bool(re.fullmatch("[0-9a-f]{40}", value)) and value != "0" * 40


def evidence(value):
    return isinstance(value, str) and bool(value.strip()) and value.strip().lower() not in {"pending", "n/a", "none", "todo"}


def inspect(manifest, matrix, inventory):
    errors, blockers = inspect_qa(manifest, matrix)
    release = manifest.get("releaseId")
    branch, _ = RELEASE_PROFILES.get(release, (BRANCH, set()))
    if release not in RELEASE_PROFILES or inventory.get("releaseId") != release or inventory.get("branch") != branch:
        errors.append("integration inventory identity mismatch")
    rows = inventory.get("repositories", [])
    names = [r["component"] for r in rows]
    expected = set(manifest["releaseComponents"])
    if len(names) != len(expected) or set(names) != expected:
        errors.append("integration inventory repository roster missing or duplicate")
    by_name = {c["component"]: c for c in manifest["components"]}
    for row in rows:
        name = row["component"]
        component = by_name.get(name, {})
        head = row.get("candidateSha")
        if not all(sha(row.get(key)) for key in ("candidateSha", "developSha", "masterSha")):
            errors.append(f"{name}: invalid branch SHA")
        if name != "DholeSystem" and head != component.get("candidateSha"):
            blockers.append(f"{name}: observed HEAD differs from manifest")
        if row.get("version") != component.get("version"):
            blockers.append(f"{name}: candidate version differs from manifest")
        if type(row.get("behindDevelop")) is not int or row["behindDevelop"] != 0:
            blockers.append(f"{name}: candidate not up to date with develop")
        if type(row.get("aheadDevelop")) is not int or row["aheadDevelop"] <= 0:
            blockers.append(f"{name}: candidate diff not established")
        tested = matrix.get("componentValidation", {}).get(name, {})
        if tested.get("sha") != head:
            blockers.append(f"{name}: QA not tied to observed HEAD")
        ci = row.get("ci", {})
        if ci.get("status") != "PASSED" or ci.get("sha") != head or not evidence(ci.get("evidence")):
            blockers.append(f"{name}: required CI not evidenced for observed HEAD")
        if row.get("diffReviewed") is not True or not evidence(row.get("diffEvidence")):
            blockers.append(f"{name}: final diff review pending")
        if row.get("branchProtectionVerified") is not True:
            blockers.append(f"{name}: required branch protection not verified")
    return errors, blockers


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", default="release-manifest.json")
    parser.add_argument("--matrix", default="docs/releases/operations-origin-qa-matrix.json")
    parser.add_argument("--inventory", default="docs/releases/operations-origin-integration-inventory.json")
    args = parser.parse_args()
    try:
        manifest, matrix, inventory = [json.loads(Path(p).read_text()) for p in (args.manifest, args.matrix, args.inventory)]
        errors, blockers = inspect(manifest, matrix, inventory)
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        print(f"INTEGRATION_INVALID: {exc}")
        return 2
    for reason in errors + blockers:
        print(reason)
    if errors:
        print("INTEGRATION_INVALID")
        return 2
    if blockers:
        print(f"INTEGRATION_BLOCKED: {len(blockers)} pending checks")
        return 1
    print("INTEGRATION_EVIDENCE_COMPLETE: refresh live SHAs and request review; no merge/deployment authorized")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

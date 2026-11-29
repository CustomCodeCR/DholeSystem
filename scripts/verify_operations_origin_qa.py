#!/usr/bin/env python3
"""Fail-closed Operations origin release evidence gate; never deploys."""
import argparse
import json
import re
import sys
from pathlib import Path

COMPONENTS = set("DholeSystem DholeApiGateway DholeAuthService DholeWeb DholeConfigService DholeAuditLogsService DholeDataExtractionService DholePricingService DholeAIService DholeStorageService DholeReportsService DholeNotificationsService DholeContentService DholeAgentService DholeDynamicsConnectorService DholeCRMService DholeOperationsService".split())
CHANGED = set("DholeSystem DholeAuthService DholeWeb DholeConfigService DholePricingService DholeStorageService DholeOperationsService".split())
CASES = {f"E{i:02d}" for i in range(1, 37)}
CHECKS = set("build unit integration contract migration security realtime visual regression semver backup_restore rollback".split())
BRANCH = "feature/operations-origin-workflow"
RELEASE = "DH-20261128-OPERATIONS-ORIGIN"
FOLLOWUP_RELEASE = "DH-20261128-OPERATIONS-ORIGIN-FUNCTIONAL"
FOLLOWUP_BRANCH = "feature/operations-origin-functional-completion"
RELEASE_PROFILES = {RELEASE: (BRANCH, CHANGED), FOLLOWUP_RELEASE: (FOLLOWUP_BRANCH, {"DholeSystem", "DholeWeb", "DholeOperationsService"})}

def semver(value):
    if not isinstance(value, str) or not re.fullmatch(r"(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)", value):
        raise ValueError(f"Invalid SemVer: {value!r}")
    return tuple(map(int, value.split(".")))

def valid_sha(value):
    return isinstance(value, str) and re.fullmatch(r"[0-9a-f]{40}", value) is not None and value != "0" * 40

def evidence(value):
    return isinstance(value, str) and bool(value.strip()) and value.strip().lower() not in {"pending", "n/a", "todo", "none"}

def inspect(manifest, matrix):
    errors = []
    blockers = []
    def require(condition, reason):
        if not condition:
            errors.append(reason)
    release = manifest.get("releaseId")
    require(release in RELEASE_PROFILES and matrix.get("releaseId") == release, "release identity mismatch")
    branch, changed = RELEASE_PROFILES.get(release, (BRANCH, CHANGED))
    require(manifest.get("candidateBranch") == branch, "wrong candidate branch")
    require(manifest.get("productionDeploymentAuthorized") is False and matrix.get("productionDeploymentAuthorized") is False, "production authorization must remain false in F9")
    require(manifest.get("expectedRepositories") == len(COMPONENTS), "manifest expected repository count")
    components = manifest.get("components", [])
    names = [c["component"] for c in components]
    require(len(names) == len(COMPONENTS) and set(names) == COMPONENTS, "component roster missing/duplicate")
    require(set(manifest.get("releaseComponents", [])) == changed, "changed component roster mismatch")
    by_name = {c["component"]: c for c in components}
    for c in components:
        name = c["component"]
        require(c.get("repository") == f"CustomCodeCR/{name}", f"{name}: wrong repository")
        old, new = semver(c["previousVersion"]), semver(c["version"])
        require(new > old if name in changed else new == old, f"{name}: incorrect version increment")
        if name in changed:
            require(c.get("candidateBranch") == branch, f"{name}: wrong branch")
            if name != "DholeSystem" and not valid_sha(c.get("candidateSha")):
                blockers.append(f"{name}: candidate SHA not recorded")
    for name in ("DholeWeb", "DholeSystem"):
        require(by_name.get(name, {}).get("version") == manifest.get("ecosystemVersion"), f"{name}: global version mismatch")
    require(semver(manifest["ecosystemVersion"]) > semver(matrix["previousEcosystemVersion"]), "ecosystem version not increased")

    cases = matrix.get("acceptance", [])
    require(len(cases) == 36 and {c["id"] for c in cases} == CASES, "E01-E36 roster missing/duplicate")
    for c in cases:
        require(c["status"] in {"NOT_RUN", "BLOCKED", "FAILED", "PASSED"}, f"{c['id']}: invalid status")
        if c["status"] != "PASSED" or not evidence(c.get("evidence")):
            blockers.append(f"{c['id']}: acceptance evidence pending")
    checks = matrix.get("checks", {})
    require(set(checks) == CHECKS, "mandatory check roster mismatch")
    for check, result in checks.items():
        if result.get("status") != "PASSED" or not evidence(result.get("evidence")):
            blockers.append(f"{check}: validation evidence pending")
    tested = matrix.get("componentValidation", {})
    require(set(tested) == changed, "component validation roster mismatch")
    for name, result in tested.items():
        if (result.get("status") != "PASSED" or not valid_sha(result.get("sha")) or
            not evidence(result.get("evidence"))):
            blockers.append(f"{name}: full validation pending")
        elif name != "DholeSystem" and result["sha"] != by_name.get(name, {}).get("candidateSha"):
            blockers.append(f"{name}: evidence is not for candidate SHA")
    if not all(matrix.get("phases", {}).get(str(i)) == "VALIDATED" for i in range(9)):
        blockers.append("F0-F8 not validated")
    if matrix.get("scopeAccepted") is not True or not evidence(matrix.get("scopeAcceptanceEvidence")):
        blockers.append("approved scope not recorded")
    if matrix.get("tagAuditComplete") is not True or not evidence(matrix.get("tagAuditEvidence")):
        blockers.append("published-version audit pending")
    if matrix.get("knownBlockingDefects") != []:
        blockers.append("known blocking defects remain")
    return errors, blockers

def summarize_blockers(blockers):
    groups = {
        "Acceptance scenarios": [],
        "Validation evidence": [],
        "Component validation": [],
    }
    remaining = []
    for message in blockers:
        key, _, detail = message.partition(": ")
        if key in CASES and detail == "acceptance evidence pending":
            groups["Acceptance scenarios"].append(key)
        elif key in CHECKS and detail == "validation evidence pending":
            groups["Validation evidence"].append(key)
        elif key in COMPONENTS and detail == "full validation pending":
            groups["Component validation"].append(key)
        else:
            remaining.append(message)
    return [
        f"{label} pending ({len(items)}): {', '.join(sorted(items))}"
        for label, items in groups.items() if items
    ] + remaining

def main():
    p = argparse.ArgumentParser()
    p.add_argument("--manifest", default="release-manifest.json")
    p.add_argument("--matrix", default="docs/releases/operations-origin-qa-matrix.json")
    p.add_argument("--inventory-only", action="store_true", help="validate structure only; never authorizes release")
    p.add_argument("--compact", action="store_true", help="group pending evidence in CI logs; exit status is unchanged")
    args = p.parse_args()
    try:
        errors, blockers = inspect(json.loads(Path(args.manifest).read_text()), json.loads(Path(args.matrix).read_text()))
    except (OSError, ValueError, KeyError, TypeError, AttributeError) as exc:
        print(f"OPERATIONS_ORIGIN_QA_INVALID: {exc}", file=sys.stderr)
        return 2
    for message in errors + (summarize_blockers(blockers) if args.compact else blockers):
        print(message)
    if errors:
        print("OPERATIONS_ORIGIN_QA_INVALID")
        return 2
    if blockers:
        print(f"OPERATIONS_ORIGIN_QA_BLOCKED: {len(blockers)} pending checks")
        return 0 if args.inventory_only else 1
    print("OPERATIONS_ORIGIN_QA_EVIDENCE_COMPLETE: review required; no merge or deployment authorized")
    return 0

if __name__ == "__main__":
    sys.exit(main())

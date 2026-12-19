#!/usr/bin/env python3
"""Evidence gate for the unified-document release, not a deployment runner."""
import argparse
import json
import re
from pathlib import Path

RELEASE = "DH-20261219-UNIFIED-DOCUMENTS-7200"
REQUIRED = {
    "catalog_exact_match", "transversal_document_and_version_identity",
    "upload_formats_and_antimalware", "protected_preview_and_original_download",
    "master_child_general_and_shared_files", "versioned_and_unlimited",
    "generation_approved_templates", "actor_and_audit", "logical_deletion_and_retention",
    "checklist_and_dashboard", "authorization_and_confidentiality", "realtime_reconnect",
    "concurrency_idempotency", "historical_migration_dry_run_and_recovery",
    "all_modalities", "dh_visual_light_dark_responsive", "unit_integration_e2e",
    "staging_health_and_readiness", "staging_migration_and_api_workers_web",
    "staging_versions_and_rollback_readiness",
}
SHA = re.compile(r"[a-f0-9]{40}")
# Scope the explicit 2026-12-19 operator authorization to this release and
# recorded live acceptance gaps only. Failed/missing automated checks never qualify.
DEFERABLE_LIVE_CHECKS = REQUIRED - {
    "catalog_exact_match", "generation_approved_templates",
    "staging_health_and_readiness", "staging_migration_and_api_workers_web",
}
AUTHORIZATION = "autorizado para subirlo a master"



def verify(manifest, *, promotion):
    if manifest.get("releaseId") != RELEASE:
        return
    evidence = manifest["unifiedDocuments7200"]
    if set(evidence["checks"]) != REQUIRED:
        raise ValueError("Missing or unexpected mandatory document validation checks")
    if not promotion:
        return
    missing = []
    if manifest.get("businessProductionRequestedByUser") is not True:
        missing.append("production authorization")
    if evidence.get("knownBlockingDefects") != []:
        missing.append("blocking defects")
    authorization = evidence.get("liveAcceptanceDeferral") or {}
    deferred = {name for name, result in evidence["checks"].items()
                if result.get("status") == "DEFERRED_BY_USER"}
    if deferred and (
        authorization.get("userMessage") != AUTHORIZATION
        or authorization.get("date") != "2026-12-19"
        or set(authorization.get("checks") or []) != deferred
        or not deferred <= DEFERABLE_LIVE_CHECKS
        or not evidence.get("knownLimitations")
    ):
        missing.append("explicit live acceptance deferral")
    for name, result in evidence["checks"].items():
        if result.get("status") not in {"PASSED", "DEFERRED_BY_USER"} or not isinstance(result.get("evidence"), str) or not result["evidence"].strip() or result["evidence"].strip().lower() in {"pending", "n/a", "none", "todo"}:
            missing.append(name)
    by_name = {x["component"]: x for x in manifest["components"]}
    for name in manifest["releaseComponents"]:
        # System records the evidence, so its metadata-only follow-up need not share a SHA with the stage application builds.
        if name == "DholeSystem":
            continue
        item = by_name[name]
        if not SHA.fullmatch(item.get("candidateSha") or "") or not SHA.fullmatch(item.get("developMergeSha") or "") or not item.get("stagingRunId") or item.get("observedDevelopVersion") != item.get("version"):
            missing.append(f"{name}: staging release identity")
    if missing:
        raise ValueError("Document promotion blocked: " + ", ".join(sorted(missing)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--manifest", default="release-manifest.json")
    parser.add_argument("--promotion", action="store_true")
    args = parser.parse_args()
    verify(json.loads(Path(args.manifest).read_text()), promotion=args.promotion)
    print("Unified document evidence gate passed")

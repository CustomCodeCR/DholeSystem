import copy
import unittest

from verify_operations_origin_qa import CASES, CHANGED, CHECKS, COMPONENTS, BRANCH, RELEASE, inspect, semver

def fixture():
    manifest = {
        "releaseId": RELEASE, "candidateBranch": BRANCH,
        "productionDeploymentAuthorized": False, "expectedRepositories": 17,
        "ecosystemVersion": "1.147.0", "releaseComponents": sorted(CHANGED),
        "components": [
            {"component": name, "repository": "CustomCodeCR/" + name,
             "previousVersion": "1.146.5" if name in {"DholeWeb", "DholeSystem"} else "1.0.0",
             "version": "1.147.0" if name in {"DholeWeb", "DholeSystem"} else "1.1.0" if name in CHANGED else "1.0.0",
             "candidateBranch": BRANCH if name in CHANGED else None,
             "candidateSha": "a" * 40 if name in CHANGED and name != "DholeSystem" else None}
            for name in sorted(COMPONENTS)
        ],
    }
    matrix = {
        "releaseId": RELEASE, "previousEcosystemVersion": "1.146.5",
        "productionDeploymentAuthorized": False,
        "acceptance": [{"id": i, "status": "PASSED", "evidence": "synthetic evidence"} for i in sorted(CASES)],
        "checks": {c: {"status": "PASSED", "evidence": "synthetic evidence"} for c in CHECKS},
        "componentValidation": {n: {"status": "PASSED", "sha": "a" * 40, "evidence": "synthetic evidence"} for n in CHANGED},
        "phases": {str(i): "VALIDATED" for i in range(9)},
        "scopeAccepted": True, "scopeAcceptanceEvidence": "synthetic approval",
        "tagAuditComplete": True, "tagAuditEvidence": "synthetic audit",
        "knownBlockingDefects": [],
    }
    return manifest, matrix

class OperationsOriginGateTests(unittest.TestCase):
    def test_complete_synthetic_evidence(self):
        self.assertEqual(inspect(*fixture()), ([], []))

    def test_followup_does_not_relax_acceptance(self):
        from verify_operations_origin_qa import FOLLOWUP_RELEASE, FOLLOWUP_BRANCH, RELEASE_PROFILES
        manifest, matrix = fixture()
        _, changed = RELEASE_PROFILES[FOLLOWUP_RELEASE]
        manifest.update(releaseId=FOLLOWUP_RELEASE, candidateBranch=FOLLOWUP_BRANCH, releaseComponents=sorted(changed))
        matrix["releaseId"] = FOLLOWUP_RELEASE
        for row in manifest["components"]:
            if row["component"] in changed:
                row["candidateBranch"] = FOLLOWUP_BRANCH
            else:
                row["version"] = row["previousVersion"]
                row["candidateBranch"] = None
                row["candidateSha"] = None
        matrix["componentValidation"] = {k: v for k, v in matrix["componentValidation"].items() if k in changed}
        matrix["acceptance"][0]["status"] = "NOT_RUN"
        errors, blockers = inspect(manifest, matrix)
        self.assertEqual(errors, [])
        self.assertIn("E01: acceptance evidence pending", blockers)

    def test_missing_or_duplicate_scenario_fails(self):
        manifest, matrix = fixture()
        matrix["acceptance"][-1] = copy.deepcopy(matrix["acceptance"][0])
        self.assertIn("E01-E36 roster missing/duplicate", inspect(manifest, matrix)[0])

    def test_pending_or_unsupported_pass_blocks(self):
        manifest, matrix = fixture()
        matrix["acceptance"][0]["status"] = "NOT_RUN"
        matrix["acceptance"][1]["evidence"] = "pending"
        matrix["checks"]["security"]["evidence"] = None
        errors, blockers = inspect(manifest, matrix)
        self.assertEqual(errors, [])
        self.assertIn("E01: acceptance evidence pending", blockers)
        self.assertIn("E02: acceptance evidence pending", blockers)
        self.assertIn("security: validation evidence pending", blockers)

    def test_compact_reporting_keeps_all_pending_identifiers_and_other_errors(self):
        from verify_operations_origin_qa import summarize_blockers
        blockers = ["E01: acceptance evidence pending", "E02: acceptance evidence pending",
                    "security: validation evidence pending", "DholeWeb: full validation pending",
                    "known blocking defects remain"]
        self.assertEqual(summarize_blockers(blockers), [
            "Acceptance scenarios pending (2): E01, E02",
            "Validation evidence pending (1): security",
            "Component validation pending (1): DholeWeb",
            "known blocking defects remain",
        ])
        self.assertEqual(summarize_blockers([]), [])

    def test_stale_sha_blocks(self):
        manifest, matrix = fixture()
        matrix["componentValidation"]["DholeOperationsService"]["sha"] = "b" * 40
        self.assertIn("DholeOperationsService: evidence is not for candidate SHA", inspect(manifest, matrix)[1])

    def test_version_must_increase_only_for_changed_components(self):
        manifest, matrix = fixture()
        for component in manifest["components"]:
            if component["component"] == "DholeAuthService":
                component["version"] = component["previousVersion"]
            elif component["component"] == "DholeCRMService":
                component["version"] = "1.1.0"
        errors, _ = inspect(manifest, matrix)
        self.assertIn("DholeAuthService: incorrect version increment", errors)
        self.assertIn("DholeCRMService: incorrect version increment", errors)

    def test_partial_phase_and_missing_approval_block(self):
        manifest, matrix = fixture()
        matrix["phases"]["8"] = "PARTIAL"
        matrix["scopeAccepted"] = False
        matrix["knownBlockingDefects"] = ["legacy ACL"]
        blockers = inspect(manifest, matrix)[1]
        self.assertIn("F0-F8 not validated", blockers)
        self.assertIn("approved scope not recorded", blockers)
        self.assertIn("known blocking defects remain", blockers)

    def test_production_authorization_not_in_f9(self):
        manifest, matrix = fixture()
        manifest["productionDeploymentAuthorized"] = True
        self.assertIn("production authorization must remain false in F9", inspect(manifest, matrix)[0])

    def test_invalid_semver_rejected(self):
        for value in ("1.01.0", "v1.2.3", "1.2.3-rc.1", None):
            with self.subTest(value=value), self.assertRaises(ValueError):
                semver(value)

if __name__ == "__main__":
    unittest.main()

import copy
import unittest
from unittest.mock import patch

import verify_operations_origin_integration as gate


class IntegrationPreflightTests(unittest.TestCase):
    def setUp(self):
        self.head = "a" * 40
        self.manifest = {"releaseId": gate.RELEASE, "releaseComponents": ["DholeSystem", "DholeWeb"], "components": [
            {"component": "DholeSystem", "version": "1.147.0"},
            {"component": "DholeWeb", "version": "1.147.0", "candidateSha": self.head},
        ]}
        self.matrix = {"componentValidation": {
            name: {"sha": self.head} for name in self.manifest["releaseComponents"]
        }}
        self.inventory = {"releaseId": gate.RELEASE, "branch": gate.BRANCH, "repositories": [
            {"component": name, "candidateSha": self.head, "developSha": "b" * 40,
             "masterSha": "c" * 40, "version": "1.147.0", "aheadDevelop": 1,
             "behindDevelop": 0, "diffReviewed": True, "diffEvidence": "synthetic review",
             "branchProtectionVerified": True,
             "ci": {"status": "PASSED", "sha": self.head, "evidence": "synthetic CI"}}
            for name in self.manifest["releaseComponents"]
        ]}

    def inspect(self, qa=([], [])):
        with patch.object(gate, "inspect_qa", return_value=copy.deepcopy(qa)):
            return gate.inspect(self.manifest, self.matrix, self.inventory)

    def test_complete_synthetic_evidence(self):
        self.assertEqual(self.inspect(), ([], []))

    def test_qa_blocker_is_preserved(self):
        self.assertIn("E01 pending", self.inspect(([], ["E01 pending"]))[1])

    def test_observed_head_mismatch(self):
        self.inventory["repositories"][1]["candidateSha"] = "d" * 40
        self.assertTrue(any("differs from manifest" in x for x in self.inspect()[1]))

    def test_system_evidence_must_match_observed_head(self):
        self.inventory["repositories"][0]["candidateSha"] = "d" * 40
        self.assertTrue(any("DholeSystem: QA not tied" in x for x in self.inspect()[1]))

    def test_absent_ci_and_stale_ci(self):
        row = self.inventory["repositories"][1]
        row["ci"]["status"] = "NOT_EVIDENCED"
        self.assertTrue(any("required CI" in x for x in self.inspect()[1]))
        row["ci"]["status"] = "PASSED"
        row["ci"]["sha"] = "d" * 40
        self.assertTrue(any("required CI" in x for x in self.inspect()[1]))

    def test_behind_develop_blocks(self):
        self.inventory["repositories"][0]["behindDevelop"] = 1
        self.assertTrue(any("not up to date" in x for x in self.inspect()[1]))

    def test_protection_and_review_required(self):
        row = self.inventory["repositories"][0]
        row["branchProtectionVerified"] = False
        row["diffReviewed"] = False
        blockers = self.inspect()[1]
        self.assertTrue(any("protection" in x for x in blockers))
        self.assertTrue(any("diff review" in x for x in blockers))

    def test_duplicate_roster_and_bad_sha_rejected(self):
        self.inventory["repositories"][0]["masterSha"] = "invalid"
        self.inventory["repositories"].append(copy.deepcopy(self.inventory["repositories"][0]))
        errors, _ = self.inspect()
        self.assertTrue(any("roster" in x for x in errors))
        self.assertTrue(any("invalid branch SHA" in x for x in errors))


if __name__ == "__main__":
    unittest.main()

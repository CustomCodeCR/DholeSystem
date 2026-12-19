import unittest
from verify_unified_document_release import AUTHORIZATION, REQUIRED, RELEASE, verify


class UnifiedDocumentReleaseTests(unittest.TestCase):
    def manifest(self):
        return {"releaseId": RELEASE, "businessProductionRequestedByUser": True,
                "unifiedDocuments7200": {"checks": {key: {"status": "PASSED", "evidence": "test fixture"} for key in REQUIRED}, "knownBlockingDefects": []},
                "components": [{"component": "DholeWeb", "version": "7.20.0", "observedDevelopVersion": "7.20.0", "candidateSha": "a" * 40, "developMergeSha": "b" * 40, "stagingRunId": 123}],
                "releaseComponents": ["DholeSystem", "DholeWeb"]}

    def test_valid_promotion(self):
        verify(self.manifest(), promotion=True)

    def test_pending_fails_promotion_but_allows_develop_ci(self):
        manifest = self.manifest()
        manifest["unifiedDocuments7200"]["checks"]["upload_formats_and_antimalware"] = {"status": "NOT_RUN", "evidence": None}
        verify(manifest, promotion=False)
        with self.assertRaisesRegex(ValueError, "upload_formats_and_antimalware"):
            verify(manifest, promotion=True)

    def test_missing_check_fails_every_branch(self):
        manifest = self.manifest()
        del manifest["unifiedDocuments7200"]["checks"]["checklist_and_dashboard"]
        with self.assertRaises(ValueError):
            verify(manifest, promotion=False)

    def test_stale_staging_identity_fails_promotion(self):
        manifest = self.manifest()
        manifest["components"][0]["observedDevelopVersion"] = "7.19.3"
        with self.assertRaisesRegex(ValueError, "staging release identity"):
            verify(manifest, promotion=True)

    def test_explicit_live_deferral_preserves_nonpass_status(self):
        manifest = self.manifest()
        evidence = manifest["unifiedDocuments7200"]
        name = "realtime_reconnect"
        evidence["checks"][name] = {"status": "DEFERRED_BY_USER", "evidence": "CI passed; authenticated staging unavailable"}
        with self.assertRaisesRegex(ValueError, "explicit live acceptance deferral"):
            verify(manifest, promotion=True)
        evidence["knownLimitations"] = ["Live reconnect not verified"]
        evidence["liveAcceptanceDeferral"] = {"userMessage": AUTHORIZATION, "date": "2026-12-19", "checks": [name]}
        verify(manifest, promotion=True)
        evidence["checks"][name]["status"] = "FAILED"
        with self.assertRaisesRegex(ValueError, name):
            verify(manifest, promotion=True)

    def test_core_release_evidence_cannot_be_deferred(self):
        manifest = self.manifest()
        evidence = manifest["unifiedDocuments7200"]
        name = "staging_health_and_readiness"
        evidence["checks"][name] = {"status": "DEFERRED_BY_USER", "evidence": "not verified"}
        evidence["knownLimitations"] = ["No health"]
        evidence["liveAcceptanceDeferral"] = {"userMessage": AUTHORIZATION, "date": "2026-12-19", "checks": [name]}
        with self.assertRaisesRegex(ValueError, "explicit live acceptance deferral"):
            verify(manifest, promotion=True)

    def test_other_release_is_noop(self):
        verify({"releaseId": "other"}, promotion=True)

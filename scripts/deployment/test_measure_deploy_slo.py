import unittest
from measure_deploy_slo import measure
class SloTests(unittest.TestCase):
    def test_queue_counts_and_parallel_jobs_do_not_double_count(self):
        run={"id":1,"status":"completed","conclusion":"success","created_at":"2026-12-01T12:00:00Z"}
        jobs=[{"name":"build","started_at":"2026-12-01T12:01:00Z","completed_at":"2026-12-01T12:02:00Z"},
              {"name":"deploy","started_at":"2026-12-01T12:01:30Z","completed_at":"2026-12-01T12:05:00Z",
               "steps":[{"name":"Deploy service","conclusion":"success"}]}]
        r=measure(run,jobs)
        self.assertEqual(r["elapsedSeconds"],300)
        self.assertEqual(r["activeJobSeconds"],240)
        self.assertEqual(r["queueAndOrchestrationSeconds"],60)
        self.assertFalse(r["sloMet"])
    def test_skipped_or_failed_never_count_as_success(self):
        run={"id":1,"status":"completed","conclusion":"success","created_at":"2026-12-01T12:00:00Z"}
        jobs=[{"name":"deploy","started_at":"2026-12-01T12:00:01Z","completed_at":"2026-12-01T12:00:30Z",
               "steps":[{"name":"Deploy service","conclusion":"skipped"}]}]
        self.assertFalse(measure(run,jobs)["sloMet"])
        jobs[0]["steps"][0]["conclusion"]="success"
        self.assertTrue(measure(run,jobs)["sloMet"])
        run["conclusion"]="failure"
        self.assertFalse(measure(run,jobs)["sloMet"])
    def test_pending_is_unknown(self):
        self.assertIsNone(measure({"id":1,"created_at":"2026-12-01T12:00:00Z","status":"queued"},[])["sloMet"])

import importlib.util
import unittest
from pathlib import Path

spec=importlib.util.spec_from_file_location("monitor",Path(__file__).with_name("monitor.py"))
m=importlib.util.module_from_spec(spec);spec.loader.exec_module(m)

class MonitorTests(unittest.TestCase):
    def test_process_is_not_functional_health(self):
        self.assertEqual(m.worker_status([{"Running":True}])["verification"],"process")
        self.assertEqual(m.worker_status([{"Running":True,"Health":{"Status":"healthy"}}])["verification"],"health")
        self.assertEqual(m.worker_status([{"Running":False}])["status"],"offline")
        self.assertEqual(m.worker_status([])["status"],"offline")
        self.assertEqual(m.worker_status([{"Running":True,"Health":{"Status":"starting"}}])["status"],"unknown")
    def test_incident_debounce_and_recovery(self):
        state={}
        def scan(status): m.advance(state,{"auth":m.result(status,"http")},["System","Email"])
        scan("offline"); self.assertFalse(state["history"])
        scan("offline"); self.assertEqual(len(state["outbox"]),2)
        scan("offline"); self.assertEqual(len(state["outbox"]),2)
        scan("unknown"); self.assertTrue(state["states"]["auth"]["active"])
        scan("online"); self.assertEqual(len(state["history"]),1)
        scan("online"); self.assertEqual(len(state["history"]),2)
        self.assertEqual(len(state["outbox"]),4)
        self.assertEqual(state["history"][1]["status"],"online")
    def test_no_recipients_no_notification(self):
        state={}
        for _ in range(2): m.advance(state,{"auth":m.result("offline","http")},[])
        self.assertEqual(len(state["history"]),1)
        self.assertEqual(state["outbox"],[])
    def test_worker_inventory(self):
        self.assertEqual(len(m.WORKERS),16)
        self.assertEqual(m.WORKERS["dynamics-connector-workers"],"dynamics-worker")
if __name__=="__main__": unittest.main()

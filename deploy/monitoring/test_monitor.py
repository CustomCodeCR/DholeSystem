import importlib.util
import unittest
from pathlib import Path
from unittest.mock import patch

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
    def test_data_extraction_uses_gateway_alias(self):
        with patch.object(m,"http",return_value=(200,"application/json",b'{"status":"Healthy"}',10)) as call:
            self.assertEqual(m.probe_api("https://example.test","dataExtraction")["status"],"online")
            call.assert_called_once_with("https://example.test/api/health/data-extraction")
    def test_subscriber_ids_are_validated(self):
        with patch.object(m,"redis_container",return_value="redis"), patch.object(m,"docker",return_value="invalid"):
            with self.assertRaises(ValueError): m.subscribers({"project":"dhole"})
    def test_unsubscribed_user_receives_no_old_event(self):
        config={"project":"dhole","userIds":[]}
        item={"incident":{"id":"test","status":"offline","key":"auth","at":"2026-12-04"},"channel":"System","recipients":["old"]}
        with patch.object(m,"docker") as docker:
            m.publish(config,item)
            docker.assert_not_called()
    def test_worker_inventory(self):
        self.assertEqual(len(m.WORKERS),17)
        self.assertEqual(m.WORKERS["dynamics-connector-workers"],"dynamics-worker")
    def test_pangolin_probes_configured_public_site(self):
        from unittest.mock import patch
        config={"project":"dhole","apiOrigin":"https://api.example.test","erpOrigin":"https://erp.example.test","courierOrigin":"https://courier.example.test","pangolinOrigin":"https://www.example.test"}
        with patch.object(m,"probe_api",return_value=m.result("online","http")), patch.object(m,"probe_worker",side_effect=lambda *a:m.result("online","process")), patch.object(m,"probe_web",side_effect=lambda *a:m.result("online","http")):
            checks=m.scan(config)
        self.assertEqual(checks["pangolin-web"]["target"],"https://www.example.test")
        self.assertNotIn("fennec-web",checks)
        self.assertEqual(len(checks),39)
    def test_integrations_worker_is_environment_specific(self):
        self.assertIn("integrations",m.APIS)
        self.assertEqual(m.WORKERS["integrations-workers"],"integrations-workers")
        self.assertEqual(m.worker_project("dhole-staging","integrations-workers"),"dhole-staging-integrations")
        self.assertEqual(m.worker_project("dhole","integrations-workers"),"dhole-integrations")
        with patch.object(m,"docker",return_value="") as docker:
            self.assertEqual(m.probe_worker("dhole-staging","integrations-workers","integrations-workers")["status"],"offline")
            docker.assert_called_once_with("ps","-aq","--filter","label=com.docker.compose.project=dhole-staging-integrations","--filter","label=com.docker.compose.service=integrations-workers")
    def test_agent_active_prod3_and_no_staging_cross_read(self):
        row = 'abc|dhole-agent-prod3|dhole-agent-workers'
        details = '[{"State":{"Running":true},"NetworkSettings":{"Networks":{"dhole":{}}}}]'
        with patch.object(m,"docker",side_effect=[row,details]), patch.object(m,"read_worker_snapshot",return_value=None):
            check=m.probe_worker("dhole","agent-workers","dhole-agent-workers")
            self.assertEqual(check["status"],"online")
            self.assertEqual(check["target"],"dhole-agent-prod3/dhole-agent-workers")
        with patch.object(m,"docker",return_value=row+'\nxyz|dhole-agent-prod2|dhole-agent-workers'):
            self.assertEqual(m.probe_worker("dhole","agent-workers","dhole-agent-workers")["status"],"unknown")
        with patch.object(m,"docker",return_value="") as docker:
            self.assertEqual(m.probe_worker("dhole-staging","agent-workers","dhole-agent-workers")["status"],"offline")
            docker.assert_called_once_with("ps","-aq","--filter","label=com.docker.compose.project=dhole-staging","--filter","label=com.docker.compose.service=dhole-agent-workers")
    def test_production_only_web_origins_match_staging_gateway_and_observer(self):
        root=Path(__file__).resolve().parents[1]
        overlay=(root/"docker-compose.staging.yml").read_text()
        installer=Path(__file__).with_name("install.sh").read_text()
        self.assertIn("DHOLE_MONITOR_PANGOLIN_ORIGIN: https://logisticacastrofallas.com",overlay)
        self.assertIn("COURIER_WEB_MONITOR_ORIGIN: https://courier.logisticacastrofallas.com",overlay)
        self.assertIn('else "https://logisticacastrofallas.com"',installer)
        self.assertIn('else "https://courier.logisticacastrofallas.com"',installer)
        self.assertIn('else "https://dhole-api.customcodecr.com"',installer)
        self.assertIn('else "https://dhole.customcodecr.com"',installer)
    def test_courier_worker_functional_readiness_is_not_inferred_for_other_workers(self):
        config={"project":"dhole-staging","apiOrigin":"https://api.example.test","erpOrigin":"https://erp.example.test","courierOrigin":"https://courier.logisticacastrofallas.com","pangolinOrigin":"https://logisticacastrofallas.com"}
        with patch.object(m,"probe_api",side_effect=lambda *a:m.result("online","http")), patch.object(m,"probe_worker",side_effect=lambda *a:m.result("online","process","process_only")), patch.object(m,"probe_web",side_effect=lambda *a:m.result("online","http")):
            checks=m.scan(config)
        self.assertEqual(checks["courier-workers"]["verification"],"health")
        self.assertEqual(checks["pricing-workers"]["verification"],"process")
        self.assertEqual(checks["pangolin-web"]["target"],config["pangolinOrigin"])
        self.assertEqual(checks["galago-web"]["target"],config["courierOrigin"])
    def test_worker_probe_requires_actual_cycle_and_runtime_identity(self):
        now=m.dt.datetime.now(m.dt.timezone.utc)
        state={"Running":True,"StartedAt":(now-m.dt.timedelta(minutes=5)).isoformat()}
        data={"schemaVersion":1,"service":"auth-workers","version":"3.50.3",
              "checkedAt":now.isoformat(),"checks":{"outbox":"ready","redis-stream":"ready"},
              "nativeHealth":"ready","status":"ready"}
        def check(**overrides):
            return m.decode_worker_snapshot(m.json.dumps({**data,**overrides}).encode(),"auth-workers",state,now)
        self.assertEqual(check()["status"],"online")
        self.assertEqual(check()["version"],"3.50.3")
        self.assertEqual(check()["evidence"],["outbox","redis-stream"])
        self.assertEqual(check(service="pricing-workers")["reason"],"worker_probe_invalid")
        self.assertEqual(check(checks={})["reason"],"worker_probe_invalid")
        self.assertEqual(check(checks={"outbox":"failed"})["reason"],"worker_probe_invalid")
        self.assertEqual(check(checks={"outbox":"failed"},status="unhealthy")["status"],"offline")
        self.assertEqual(check(nativeHealth="failed",status="unhealthy")["status"],"offline")
        self.assertEqual(check(checks={"outbox":"starting"},status="starting")["status"],"unknown")
        self.assertEqual(check(checks={},status="disabled")["reason"],"worker_probe_disabled")
        self.assertEqual(check(checkedAt=(now-m.dt.timedelta(seconds=121)).isoformat())["reason"],"worker_probe_stale")
        self.assertEqual(check(checkedAt=(now-m.dt.timedelta(minutes=6)).isoformat())["reason"],"worker_probe_invalid")
    def test_worker_probe_requires_all_replicas_and_preserves_native_health(self):
        states=[{"Running":True},{"Running":True}]
        ready=m.result("online","health",version="2.0.1")
        ready["evidence"]=["outbox"]
        failed=m.result("offline","health","worker_probe_failed",version="2.0.1")
        with patch.object(m,"read_worker_snapshot",side_effect=[None,None]):
            self.assertEqual(m.functional_worker_status("auth-workers",["a","b"],states)["verification"],"process")
        with patch.object(m,"read_worker_snapshot",side_effect=[ready,None]):
            self.assertEqual(m.functional_worker_status("auth-workers",["a","b"],states)["status"],"unknown")
        with patch.object(m,"read_worker_snapshot",side_effect=[ready,failed]):
            self.assertEqual(m.functional_worker_status("auth-workers",["a","b"],states)["status"],"offline")
        with patch.object(m,"read_worker_snapshot",side_effect=[ready,ready.copy()]):
            self.assertEqual(m.functional_worker_status("auth-workers",["a","b"],states)["verification"],"health")
        with patch.object(m,"read_worker_snapshot") as probe:
            self.assertEqual(m.functional_worker_status("crm-workers",["a"],[{"Running":True,"Health":{"Status":"healthy"}}])["status"],"online")
            probe.assert_not_called()
if __name__=="__main__": unittest.main()


"""Cross-repository release gate (run with all sibling clones)."""
import pathlib
import unittest

ROOT = pathlib.Path(__file__).resolve().parents[2]

def source(repo, path):
    return (ROOT / repo / path).read_text()

class SellerAcceptanceContract(unittest.TestCase):
    def test_crm_projection_has_dedicated_acceptance_scope_not_seller_readall(self):
        crm = source('DholeCRMService', 'src/Dhole.Crm.Api/Endpoints/OperationsAccountContractEndpoints.cs')
        self.assertNotIn('OperationsIntegration:ReaderUserId', crm)
        self.assertIn('OperationsIntegration:Acceptance:Key', crm)
        self.assertIn('AcceptanceProjectionScope', crm)

    def test_worker_uses_dedicated_key_and_claims_abandoned_pending(self):
        worker = source('DholeOperationsService', 'src/Dhole.Operations.Workers/Services/OperationsPricingAcceptanceInboxWorker.cs')
        self.assertIn('Crm:OperationsAcceptance:ProjectionKey', worker)
        self.assertIn('StreamAutoClaimAsync', worker)
        self.assertIn('claimed.NextStartId', worker)

    def test_pricing_replays_original_acceptance_only_if_binding_missing(self):
        recovery = source('DholePricingService', 'src/Dhole.Pricing.Workers/Workers/PricingHistoricalIdtraWorker.cs')
        self.assertIn('RecoverMissingAcceptanceAsync', recovery)
        self.assertIn('ConfirmedOperationsIdtras', recovery)
        self.assertIn('original.PayloadJson', recovery)

    def test_deploy_does_not_reuse_general_service_key(self):
        crm = source('DholeSystem', 'deploy/docker-compose.services.yml')
        operations = source('DholeOperationsService', 'deploy/docker-compose.operations.yml')
        self.assertIn('OperationsIntegration__Acceptance__Key: ${OPERATIONS_CRM_ACCEPTANCE_KEY', crm)
        self.assertIn('Crm__OperationsAcceptance__ProjectionKey: ${OPERATIONS_CRM_ACCEPTANCE_KEY', operations)

if __name__ == '__main__':
    unittest.main()

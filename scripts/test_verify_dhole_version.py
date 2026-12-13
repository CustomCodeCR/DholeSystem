import unittest
from verify_dhole_version import verify_component_versions


class VersionPolicyTest(unittest.TestCase):
    def test_incremental_staging_and_full_promotion(self):
        current = {"Web": "7.0.23", "System": "7.0.23", "Pricing": "4.0.2", "Auth": "3.50.1"}
        staging = {"Web": "7.0.22", "System": "7.0.22", "Pricing": "4.0.1", "Auth": "3.50.1"}
        master = {"Web": "3.43.1", "System": "3.43.1", "Pricing": "1.40.1", "Auth": "2.3.0"}
        verify_component_versions(current, staging, ["Web", "System", "Pricing"])
        verify_component_versions(current, master, list(current))

    def test_undeclared_version_change_and_missing_increment_fail(self):
        with self.assertRaises(AssertionError):
            verify_component_versions({"Web": "2.0.0", "Auth": "2.0.0"}, {"Web": "1.0.0", "Auth": "1.0.0"}, ["Web"])
        with self.assertRaises(AssertionError):
            verify_component_versions({"Web": "1.0.0"}, {"Web": "1.0.0"}, ["Web"])
        with self.assertRaises(AssertionError):
            verify_component_versions({"Web": "2.0.0"}, {"Web": "1.0.0", "Auth": "1.0.0"}, ["Web"])


if __name__ == "__main__":
    unittest.main()

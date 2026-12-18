import importlib.util
from pathlib import Path
import tempfile
import unittest

spec = importlib.util.spec_from_file_location("provision", Path(__file__).resolve().parents[1] / "deploy/provision-operations-crm-acceptance-key.py")
p = importlib.util.module_from_spec(spec)
spec.loader.exec_module(p)


class ProvisionTests(unittest.TestCase):
    def env(self, folder, data):
        path = Path(folder) / ".env"
        path.write_bytes(data)
        path.chmod(0o600)
        return path

    def test_create_and_reuse(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.env(folder, b"INTERNAL_SERVICE_KEY=shared\nUNRELATED=value")
            p.provision(path)
            first = path.read_bytes()
            self.assertTrue(p.validate(first))
            self.assertEqual(64, len(p.values(first, p.KEY)))
            self.assertIn(b"UNRELATED=value", first)
            p.provision(path)
            self.assertEqual(first, path.read_bytes())
            self.assertEqual(0o600, path.stat().st_mode & 0o777)

    def test_empty_assignment_replaced(self):
        with tempfile.TemporaryDirectory() as folder:
            path = self.env(folder, b"INTERNAL_SERVICE_KEY=shared\nOPERATIONS_CRM_ACCEPTANCE_KEY=\n")
            p.provision(path)
            self.assertTrue(p.validate(path.read_bytes()))

    def test_distinct_environment_credentials(self):
        with tempfile.TemporaryDirectory() as a, tempfile.TemporaryDirectory() as b:
            first = self.env(a, b"INTERNAL_SERVICE_KEY=shared\n")
            second = self.env(b, b"INTERNAL_SERVICE_KEY=shared\n")
            p.provision(first)
            p.provision(second)
            self.assertNotEqual(p.values(first.read_bytes(), p.KEY), p.values(second.read_bytes(), p.KEY))

    def test_reject_shared_or_duplicate_credentials(self):
        for data in (b'INTERNAL_SERVICE_KEY="shared"\nOPERATIONS_CRM_ACCEPTANCE_KEY=shared\n',
                     b'INTERNAL_SERVICE_KEY=shared\nOPERATIONS_CRM_ACCEPTANCE_KEY=a\nOPERATIONS_CRM_ACCEPTANCE_KEY=b\n'):
            with tempfile.TemporaryDirectory() as folder:
                path = self.env(folder, data)
                with self.assertRaises(ValueError):
                    p.provision(path)
                self.assertEqual(data, path.read_bytes())


if __name__ == "__main__":
    unittest.main()

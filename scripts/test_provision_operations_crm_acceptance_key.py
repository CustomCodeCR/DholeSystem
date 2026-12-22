import importlib.util
from pathlib import Path
import tempfile
import os
import subprocess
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



schedule_spec = importlib.util.spec_from_file_location("schedule", Path(__file__).resolve().parents[1] / "deploy/provision-operations-pricing-schedule-key.py")
schedule = importlib.util.module_from_spec(schedule_spec)
schedule_spec.loader.exec_module(schedule)


class ScheduleProvisionTests(unittest.TestCase):
    def env(self, root, name, data):
        path = Path(root) / name
        path.write_bytes(data)
        path.chmod(0o600)
        return path

    def test_existing_env_only_preserves_inode_mode_and_other_values(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            path = self.env(root, ".env.staging", b"INTERNAL_SERVICE_KEY=shared\nUNRELATED=keep")
            before = path.stat()
            root.chmod(0o500)
            try:
                key = schedule.provision(path)
                first = path.read_bytes()
                self.assertEqual(key, schedule.provision(path))
                self.assertEqual(first, path.read_bytes())
                self.assertTrue(first.startswith(b"INTERNAL_SERVICE_KEY=shared\nUNRELATED=keep\n"))
                self.assertEqual(before.st_ino, path.stat().st_ino)
                self.assertEqual(0o600, path.stat().st_mode & 0o777)
                self.assertEqual([".env.staging"], [item.name for item in root.iterdir()])
            finally:
                root.chmod(0o700)

    def test_staging_and_production_are_independent(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            prod = self.env(root, ".env", b"INTERNAL_SERVICE_KEY=shared\n")
            stage = self.env(root, ".env.staging", b"INTERNAL_SERVICE_KEY=shared\n")
            stage_key = schedule.provision(stage, prod)
            self.assertEqual(b"INTERNAL_SERVICE_KEY=shared\n", prod.read_bytes())
            prod_key = schedule.provision(prod, stage)
            self.assertNotEqual(stage_key, prod_key)
            self.assertEqual(stage_key, schedule.provision(stage, prod))

    def test_reject_invalid_existing_shared_duplicate_or_insecure(self):
        key = schedule.KEY
        for data in (key + b"=\n", key + b"=invalid\n",
                     key + b"=" + b"a"*64 + b"\nINTERNAL_SERVICE_KEY=" + b"a"*64 + b"\n",
                     key + b"=" + b"a"*64 + b"\n" + key + b"=" + b"b"*64 + b"\n"):
            with tempfile.TemporaryDirectory() as folder:
                path = self.env(folder, ".env", data)
                with self.assertRaises(ValueError):
                    schedule.provision(path)
                self.assertEqual(data, path.read_bytes())
        with tempfile.TemporaryDirectory() as folder:
            path = self.env(folder, ".env", b"UNRELATED=value\n")
            path.chmod(0o644)
            with self.assertRaises(ValueError):
                schedule.provision(path)
            self.assertEqual(b"UNRELATED=value\n", path.read_bytes())

    def test_runtime_env_copies_omit_key_without_mutating_sources(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            base = b"POSTGRES_USER=test\nPOSTGRES_PASSWORD=test\nAUTH_JWT_SECRET=test\n"
            prod = self.env(root, ".env", base + schedule.KEY + b"=" + b"a"*64 + b"\n")
            stage = self.env(root, ".env.staging", base + b"export " + schedule.KEY + b" = " + b"b"*64 + b"\n")
            old_prod, old_stage = prod.read_bytes(), stage.read_bytes()
            result = subprocess.run(
                ["bash", str(Path(__file__).resolve().parents[1] / "deploy/prepare-environments.sh"), str(prod), str(root / "runtime")],
                env={**os.environ, "DHOLE_STAGING_ENV_SOURCE": str(stage), "DHOLE_HERMES_ENV_SOURCE": str(root / "missing")},
                capture_output=True, check=True)
            for name in (".env.production", ".env.staging"):
                self.assertNotIn(schedule.KEY, (root / "runtime" / name).read_bytes())
            self.assertEqual(old_prod, prod.read_bytes())
            self.assertEqual(old_stage, stage.read_bytes())
            self.assertNotIn(b"a"*64, result.stdout + result.stderr)
            self.assertNotIn(b"b"*64, result.stdout + result.stderr)

    def test_reject_symlink_and_missing_file_without_creating_anything(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            actual = self.env(root, ".env", b"UNRELATED=value\n")
            link = root / ".env.staging"
            link.symlink_to(actual)
            with self.assertRaises(OSError):
                schedule.provision(link)
            missing = root / ".env.missing"
            with self.assertRaises(OSError):
                schedule.provision(missing)
            self.assertFalse(missing.exists())
            self.assertEqual(b"UNRELATED=value\n", actual.read_bytes())


if __name__ == "__main__":
    unittest.main()

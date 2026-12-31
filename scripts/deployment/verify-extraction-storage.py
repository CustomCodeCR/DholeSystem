"""Validate desired credentials and the running Storage API without logging their values."""

import json
import subprocess
import sys

STORAGE = "storage-api"
EXTRACTION = ("dataextraction-api", "dataextraction-workers")
OPERATIONS = ("Upload", "Download")


def read_json(command, error):
    try:
        result = subprocess.run(command, capture_output=True, check=True, text=True)
        return json.loads(result.stdout)
    except (OSError, subprocess.CalledProcessError, ValueError):
        raise SystemExit(error) from None


def verify_credentials(services, running_storage):
    storage = services.get(STORAGE, {}).get("environment", {})
    expected = {}
    for operation in OPERATIONS:
        name = f"Storage__DataExtraction__{operation}Key"
        value = storage.get(name) or ""
        if not value.strip() or len(value) < 32:
            raise SystemExit(f"{STORAGE}: configure {name} in the environment secret file.")
        if running_storage.get(name) != value:
            raise SystemExit(f"{STORAGE}: redeploy with the configured {name} before deploying DataExtraction.")
        expected[operation] = value

    if expected["Upload"] == expected["Download"]:
        raise SystemExit(f"{STORAGE}: DataExtraction upload and download credentials must be distinct.")

    for service in EXTRACTION:
        environment = services.get(service, {}).get("environment", {})
        for operation, value in expected.items():
            name = f"StorageService__{operation}Key"
            if environment.get(name) != value:
                raise SystemExit(f"{service}: {name} must match the corresponding {STORAGE} credential.")


def main():
    compose = ["docker", "compose", *sys.argv[1:]]
    services = read_json(
        [*compose, "config", "--format", "json"], "Could not render the DataExtraction Compose configuration."
    )["services"]
    try:
        result = subprocess.run(
            [*compose, "ps", "-q", "--status", "running", STORAGE],
            capture_output=True, check=True, text=True,
        )
    except (OSError, subprocess.CalledProcessError):
        raise SystemExit(f"Could not find the running {STORAGE} service.") from None

    containers = result.stdout.split()
    if len(containers) != 1:
        raise SystemExit(f"Expected one running {STORAGE} container.")
    storage = read_json(
        ["docker", "inspect", containers[0]], f"Could not inspect the running {STORAGE} container."
    )[0]
    running_environment = dict(item.split("=", 1) for item in storage["Config"]["Env"] if "=" in item)
    verify_credentials(services, running_environment)
    print("DataExtraction Storage credentials match the running Storage API.")


if __name__ == "__main__":
    main()

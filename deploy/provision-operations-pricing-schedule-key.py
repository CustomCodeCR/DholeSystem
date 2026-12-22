#!/usr/bin/env python3
"""Provision an isolated per-environment machine credential without adding it to shared .env files."""
import fcntl
import os
import re
import secrets
import sys
from pathlib import Path

def provision(root, environment):
    if environment not in ("staging", "production"):
        raise ValueError("invalid environment")
    root.mkdir(mode=0o700, exist_ok=True)
    if root.is_symlink() or root.stat().st_mode & 0o077:
        raise ValueError("credential directory must be private")
    lock = os.open(root / f"{environment}.lock", os.O_CREAT | os.O_RDWR | os.O_NOFOLLOW, 0o600)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX)
        path = root / f"{environment}.key"
        if not path.exists():
            temp = root / f".{environment}.{secrets.token_hex(8)}"
            fd = os.open(temp, os.O_CREAT | os.O_EXCL | os.O_WRONLY | os.O_NOFOLLOW, 0o600)
            try:
                with os.fdopen(fd, "w") as out:
                    out.write(secrets.token_hex(32) + "\n")
                    out.flush()
                    os.fsync(out.fileno())
                os.replace(temp, path)
            finally:
                if temp.exists():
                    temp.unlink()
        if path.is_symlink() or path.stat().st_mode & 0o077:
            raise ValueError("credential file must be private")
        value = path.read_text().strip()
        if not re.fullmatch(r"[0-9a-f]{64}", value):
            raise ValueError("invalid existing credential")
        return value
    finally:
        os.close(lock)

if __name__ == "__main__":
    try:
        key = provision(Path("/opt/dhole/.itinerary-credentials"), sys.argv[1])
        # Register the secret with Actions masking before writing the job-local variable.
        print("::add-mask::" + key)
        with open(os.environ["GITHUB_ENV"], "a") as env:
            env.write("DHOLE_OPERATIONS_PRICING_SCHEDULE_KEY=" + key + "\n")
        print("Dedicated itinerary credential ready (value hidden).")
    except (OSError, ValueError, IndexError, KeyError):
        print("::error::Itinerary credential provisioning failed; no service deployment should proceed.", file=sys.stderr)
        sys.exit(1)

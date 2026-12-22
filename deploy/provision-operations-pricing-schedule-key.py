#!/usr/bin/env python3
"""Persist the itinerary credential in the existing protected environment only."""
import fcntl
import os
import re
import secrets
import stat
import sys
from pathlib import Path

KEY = b"DHOLE_OPERATIONS_PRICING_SCHEDULE_KEY"
ENVIRONMENTS = {"staging": Path("/opt/dhole/.env.staging"),
                "production": Path("/opt/dhole/.env")}


def values(data, key):
    pattern = re.compile(rb"^[ \t]*(?:export[ \t]+)?" + re.escape(key) + rb"[ \t]*=[ \t]*(.*)$")
    result = []
    for line in data.splitlines():
        match = pattern.match(line)
        if not match:
            continue
        value = match.group(1).strip()
        if value.startswith((b"'", b'"')):
            end = value.find(value[:1], 1)
            if end < 0 or (value[end+1:].strip() and not value[end+1:].strip().startswith(b"#")):
                raise ValueError("invalid credential assignment")
            value = value[1:end]
        else:
            value = re.split(rb"[ \t]+#", value, maxsplit=1)[0].strip()
        result.append(value)
    if len(result) > 1:
        raise ValueError("duplicate credential assignment")
    return result[0] if result else None


def check_private(fd):
    info = os.fstat(fd)
    if not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077 or info.st_uid != os.geteuid():
        raise ValueError("existing environment must be private and owned by the runner")
    return info


def provision(path, other_path=None):
    # The existing host deployment lease serializes deployments. Lock the
    # canonical file itself as well. No mkdir, temporary files or replacement.
    with os.fdopen(os.open(path, os.O_RDWR | os.O_NOFOLLOW), "r+b", buffering=0) as env:
        fcntl.flock(env.fileno(), fcntl.LOCK_EX)
        info = check_private(env.fileno())
        data = env.read()
        dedicated = values(data, KEY)
        forbidden = {values(data, name) for name in (
            b"INTERNAL_SERVICE_KEY", b"OPERATIONS_CRM_ACCEPTANCE_KEY",
            b"DHOLE_PRICING_OPERATIONS_BINDING_KEY", b"JWT_SECRET",
            b"AUTH_JWT_SECRET", b"AUTH_JWT_SECRET_KEY", b"JWT_SECRET_KEY")}
        if other_path is not None:
            with os.fdopen(os.open(other_path, os.O_RDONLY | os.O_NOFOLLOW), "rb") as other:
                check_private(other.fileno())
                forbidden.add(values(other.read(), KEY))
        if dedicated is not None:
            if not re.fullmatch(rb"[0-9a-f]{64}", dedicated) or dedicated in forbidden:
                raise ValueError("existing dedicated credential is invalid or reused")
            return dedicated.decode("ascii")
        credential = secrets.token_hex(32).encode("ascii")
        while credential in forbidden:
            credential = secrets.token_hex(32).encode("ascii")
        suffix = (b"" if not data or data.endswith(b"\n") else b"\n") + KEY + b"=" + credential + b"\n"
        # Append only to the existing inode. If the write fails, restore its
        # original length while still holding the lock; never rewrite other keys.
        if path.is_symlink() or path.stat().st_ino != info.st_ino:
            raise ValueError("canonical environment changed concurrently")
        try:
            env.seek(0, os.SEEK_END)
            if env.write(suffix) != len(suffix):
                raise OSError("short write")
            os.fsync(env.fileno())
        except OSError:
            os.ftruncate(env.fileno(), len(data))
            os.fsync(env.fileno())
            raise
        return credential.decode("ascii")


if __name__ == "__main__":
    try:
        if len(sys.argv) != 2 or sys.argv[1] not in ENVIRONMENTS:
            raise ValueError("invalid environment")
        selected = sys.argv[1]
        other = "production" if selected == "staging" else "staging"
        # Require the Actions environment before modifying any canonical file.
        github_env = os.environ["GITHUB_ENV"]
        key = provision(ENVIRONMENTS[selected], ENVIRONMENTS[other])
        print("::add-mask::" + key, flush=True)
        with open(github_env, "a") as env:
            env.write(KEY.decode("ascii") + "=" + key + "\n")
        print("Dedicated itinerary credential ready (value hidden).")
    except (OSError, ValueError, KeyError):
        print("::error::Itinerary credential provisioning failed; verify the existing protected environment file.", file=sys.stderr)
        sys.exit(1)

#!/usr/bin/env python3
"""Provision the dedicated acceptance credential in one canonical host environment.

Run inside the existing host deployment lease; never print credential values.
Existing credentials are preserved. No fallback to the shared service key.
"""
import fcntl
import os
import re
import secrets
import sys
from pathlib import Path

KEY = "OPERATIONS_CRM_ACCEPTANCE_KEY"
SHARED = "INTERNAL_SERVICE_KEY"


def values(data, key):
    pattern = re.compile(rb"^\s*(?:export\s+)?"+key.encode()+rb"\s*=\s*(.*)$")
    result = []
    for line in data.splitlines():
        match = pattern.match(line)
        if not match:
            continue
        value = match.group(1).strip()
        if value.startswith((b"'", b'"')):
            quote = value[:1]
            end = value.find(quote, 1)
            if end < 0 or value[end+1:].strip() and not value[end+1:].strip().startswith(b"#"):
                raise ValueError("invalid credential configuration")
            value = value[1:end]
        else:
            value = re.split(rb"\s+#", value, maxsplit=1)[0].strip()
        result.append(value)
    if len(result) > 1:
        raise ValueError("duplicate credential assignment")
    return result[0] if result else None


def validate(data):
    shared = values(data, SHARED)
    if not shared:
        raise ValueError("shared service credential missing")
    dedicated = values(data, KEY)
    if dedicated:
        if dedicated == shared or b"$" in dedicated or b"$" in shared:
            raise ValueError("dedicated credential must be distinct and literal")
        return True
    return False


def provision(path: Path):
    if validate(path.read_bytes()):
        return
    # Lock and re-read the canonical file, not a runner-local copy. This
    # ensures both service deployments use the same persisted random value.
    with path.open("r+b") as source:
        fcntl.flock(source.fileno(), fcntl.LOCK_EX)
        data = source.read()
        if validate(data):
            return
        if os.fstat(source.fileno()).st_mode & 0o007:
            raise ValueError("canonical environment accessible to other users")
        credential = secrets.token_hex(32).encode()
        key_line = KEY.encode() + b"=" + credential
        if values(data, KEY) is not None:
            lines = data.splitlines(keepends=True)
            pattern = re.compile(rb"^\s*(?:export\s+)?"+KEY.encode()+rb"\s*=")
            new_data = b"".join(key_line + b"\n" if pattern.match(line) else line for line in lines)
        else:
            new_data = data + (b"" if not data or data.endswith(b"\n") else b"\n") + key_line + b"\n"
        # Atomic replacement within the protected directory, preserving mode
        # and ownership. Refuse to silently change access permissions.
        import tempfile
        st = os.fstat(source.fileno())
        fd, temp = tempfile.mkstemp(prefix=".dhole-crm-acceptance-", dir=path.parent)
        try:
            os.fchmod(fd, st.st_mode & 0o777)
            if (os.fstat(fd).st_uid, os.fstat(fd).st_gid) != (st.st_uid, st.st_gid):
                os.fchown(fd, st.st_uid, st.st_gid)
            with os.fdopen(fd, "wb") as out:
                fd = -1
                out.write(new_data)
                out.flush()
                os.fsync(out.fileno())
            # Existing deployment lease serializes callers across replacement.
            if path.is_symlink() or path.stat().st_ino != st.st_ino:
                raise ValueError("canonical environment changed concurrently")
            os.replace(temp, path)
        finally:
            if fd >= 0:
                os.close(fd)
            if os.path.exists(temp):
                os.unlink(temp)


if __name__ == "__main__":
    try:
        if len(sys.argv) != 2:
            raise ValueError("one canonical environment path is required")
        provision(Path(sys.argv[1]))
        print("CRM acceptance credential provisioned or already present.")
    except (OSError, ValueError):
        print("CRM acceptance credential provisioning failed; verify protected environment permissions and distinct literal credentials.", file=sys.stderr)
        sys.exit(1)

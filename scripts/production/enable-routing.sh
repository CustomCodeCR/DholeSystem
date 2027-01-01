#!/usr/bin/env bash
set -euo pipefail
umask 077

ops="${1:?Operations release checkout}"
work="${2:?private work directory}"
sha="${DHOLE_ROUTING_WORKER_SHA:?}"
[[ "$GITHUB_REPOSITORY" == CustomCodeCR/DholeSystem && "$GITHUB_REF" == refs/heads/master &&
   "$GITHUB_EVENT_NAME" == workflow_dispatch && "$GITHUB_ACTOR" == MauLang18 &&
   "$GITHUB_TRIGGERING_ACTOR" == MauLang18 && "$sha" =~ ^[0-9a-f]{40}$ ]]
[[ "$(git -C "$ops" rev-parse HEAD)" == "$sha" ]]
[[ "$(jq -r .releaseId "$ops/version.json")" == DH-20261231-OPERATIONAL-ROUTING-7483 ]]
[[ "$(jq -r .operationalRouting7483.productionDeploymentAuthorized release-manifest.json)" == true ]]
lock_dir="$HOME/.local/state/dhole-deploy-locks"
mkdir -m 700 -p -- "$lock_dir"
exec 8>"$lock_dir/host-infrastructure.lock"
flock -x -w 120 8

export DHOLE_NETWORK=dhole DHOLE_IMAGE_TAG=latest OPERATIONS_CHECKLIST_ENABLED=true OPERATIONS_DOCUMENTS_ENABLED=true
bash deploy/prepare-environments.sh /opt/dhole/.env "$work"
export DHOLE_ENV_FILE="$work/.env.production"
compose=(docker compose --env-file "$DHOLE_ENV_FILE" -f deploy/docker-compose.services.yml
    -f "$ops/deploy/docker-compose.operations.yml" -p dhole)
version="$(jq -r .version "$ops/version.json")"
flag() {
    docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$1" |
        awk -F= '$1 == "OperationsRoutingExecution__Enabled" && $2 ~ /^(true|false)$/ {print $2}'
}
exact() {
    local name="$1" id="$2" expected
    [[ -n "$id" ]]
    expected="$(docker image inspect --format '{{.Id}}' "dhole/$name:latest-${sha::12}")"
    [[ "$(docker inspect --format '{{.Image}}' "$id")" == "$expected" &&
       "$(docker image inspect --format '{{.Id}}' "dhole/$name:latest")" == "$expected" ]]
}
api="$("${compose[@]}" ps -q operations-api)"
worker="$("${compose[@]}" ps -q operations-workers)"
exact operations-api "$api"
exact operations-workers "$worker"
previous="$(flag "$api")"
[[ "$previous" =~ ^(true|false)$ && "$(flag "$worker")" == "$previous" ]]

ready() {
    local value="$1" address
    api="$("${compose[@]}" ps -q operations-api)"
    worker="$("${compose[@]}" ps -q operations-workers)"
    [[ -n "$api" && -n "$worker" && "$(flag "$api")" == "$value" && "$(flag "$worker")" == "$value" ]] || return 1
    exact operations-api "$api" && exact operations-workers "$worker" || return 1
    address="$(docker inspect --format '{{(index .NetworkSettings.Networks "dhole").IPAddress}}' "$api")"
    [[ -n "$address" ]] && curl -fsS --max-time 3 "http://$address:8080/ready" >/dev/null &&
        docker exec "$worker" cat /tmp/dhole-worker-health.json |
            jq -e --arg version "$version" '.service == "operations-workers" and
                ((.version // .serviceVersion // .applicationVersion // "") | split("+")[0]) == $version and
                .checks.outbox == "ready" and .checks["redis-stream"] == "ready"' >/dev/null
}
wait_ready() {
    local value="$1" attempt
    for attempt in {1..60}; do
        if ready "$value" 2>/dev/null; then return 0; fi
        sleep 2
    done
    return 1
}
rollout() {
    OPERATIONS_ROUTING_EXECUTION_ENABLED="$1" "${compose[@]}" up -d --no-deps --force-recreate --pull never \
        operations-api operations-workers
}
wait_ready "$previous"
if [[ "$previous" == false ]]; then
    trap 'rollout "$previous" && wait_ready "$previous" || echo "::error::Routing feature rollback did not recover readiness"' EXIT
    rollout true
    wait_ready true
fi

# Preserve the same canonical key used by the production Compose workflow.
python3 - <<'PY'
import fcntl
import os
from pathlib import Path
import re
import stat
import tempfile

path = Path("/opt/dhole/.env")
key = b"OPERATIONS_ROUTING_EXECUTION_ENABLED"
with os.fdopen(os.open(path, os.O_RDONLY | os.O_NOFOLLOW), "rb") as src:
    fcntl.flock(src.fileno(), fcntl.LOCK_EX)
    info = os.fstat(src.fileno())
    if info.st_uid != os.geteuid() or not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077:
        raise SystemExit("Invalid canonical environment ownership")
    data = src.read()
    pattern = rb"(?m)^[ \t]*(?:export[ \t]+)?" + key + rb"[ \t]*=[^\r\n]*"
    updated, matches = re.subn(pattern, key + b"=true", data)
    if matches > 1:
        raise SystemExit("Duplicate routing feature flag")
    if matches == 0:
        updated = data + (b"" if not data or data.endswith(b"\n") else b"\n") + key + b"=true\n"
    if updated != data:
        fd, name = tempfile.mkstemp(prefix=".dhole-routing-env-", dir=path.parent)
        try:
            with os.fdopen(fd, "wb") as dest:
                replacement = os.fstat(dest.fileno())
                if (replacement.st_uid, replacement.st_gid) != (info.st_uid, info.st_gid):
                    os.fchown(dest.fileno(), info.st_uid, info.st_gid)
                os.fchmod(dest.fileno(), stat.S_IMODE(info.st_mode))
                dest.write(updated)
                dest.flush()
                os.fsync(dest.fileno())
            if path.lstat().st_ino != info.st_ino:
                raise SystemExit("Canonical environment changed concurrently")
            os.replace(name, path)
        finally:
            Path(name).unlink(missing_ok=True)
PY
trap - EXIT
for id in "$api" "$worker"; do
    docker inspect --format '{{.Name}} {{.Config.Image}} {{.Image}}' "$id"
done
echo 'Motor dinámico activo y servicios de Operations saludables.'

#!/usr/bin/env bash
set -euo pipefail
umask 077

ops="${1:?Operations release checkout}"
work="${2:?private work directory}"
sha="${DHOLE_ROUTING_WORKER_SHA:?}"
[[ "$GITHUB_REPOSITORY" == CustomCodeCR/DholeSystem &&
   "$GITHUB_EVENT_NAME" == workflow_dispatch && "$GITHUB_ACTOR" == MauLang18 &&
   "$GITHUB_TRIGGERING_ACTOR" == MauLang18 && "$sha" =~ ^[0-9a-f]{40}$ ]]
[[ "$GITHUB_REF" == refs/heads/master ||
   ( "$GITHUB_REF" == refs/heads/release/operational-routing-7483-master && "${DHOLE_ROUTING_RUN:-}" =~ ^[0-9]{8}-[0-9]{6}$ ) ]]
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
path = Path("/opt/dhole/.env")
key = b"OPERATIONS_ROUTING_EXECUTION_ENABLED"
with os.fdopen(os.open(path, os.O_RDWR | os.O_NOFOLLOW), "r+b", buffering=0) as env:
    fcntl.flock(env.fileno(), fcntl.LOCK_EX)
    info = os.fstat(env.fileno())
    if info.st_uid != os.geteuid() or not stat.S_ISREG(info.st_mode) or info.st_mode & 0o077:
        raise SystemExit("Invalid canonical environment ownership")
    data = env.read()
    prefix = rb"(?m)^[ \t]*(?:export[ \t]+)?" + key + rb"[ \t]*=[ \t]*"
    matches = list(re.finditer(prefix + rb"([^\r\n]*)", data))
    if len(matches) > 1:
        raise SystemExit("Duplicate routing feature flag")
    if path.is_symlink() or path.stat().st_ino != info.st_ino:
        raise SystemExit("Canonical environment changed concurrently")
    if matches:
        field = matches[0]
        setting = re.fullmatch(rb"""(?P<q>['"]?)(?P<value>true|false)(?P=q)(?:[ \t]*(?:#.*)?)""", field[1])
        if setting is None:
            raise SystemExit("Unsupported routing feature flag value")
        if setting["value"] == b"false":
            quote = setting["q"]
            offset = field.start(1)
            previous = quote + b"false" + quote
            updated = quote + b"true" + quote + b" "
            try:
                env.seek(offset)
                if env.write(updated) != len(updated):
                    raise OSError("Short routing feature flag write")
                os.fsync(env.fileno())
            except OSError:
                env.seek(offset)
                env.write(previous)
                os.fsync(env.fileno())
                raise
    else:
        suffix = (b"" if not data or data.endswith(b"\n") else b"\n") + key + b"=true\n"
        try:
            env.seek(0, os.SEEK_END)
            if env.write(suffix) != len(suffix):
                raise OSError("Short routing feature flag append")
            os.fsync(env.fileno())
        except OSError:
            os.ftruncate(env.fileno(), len(data))
            os.fsync(env.fileno())
            raise
PY
trap - EXIT
for id in "$api" "$worker"; do
    docker inspect --format '{{.Name}} {{.Config.Image}} {{.Image}}' "$id"
done
echo 'Motor dinámico activo y servicios de Operations saludables.'

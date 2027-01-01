#!/usr/bin/env bash
set -euo pipefail

[[ "${GITHUB_REPOSITORY:-}" == CustomCodeCR/DholeSystem &&
   "${GITHUB_EVENT_NAME:-}" == workflow_dispatch ]]
[[ "$GITHUB_REF" == refs/heads/fix/operational-routing-13153 ||
   ( "$GITHUB_REF" == refs/heads/release/operational-routing-7483-master && "$GITHUB_ACTOR" == MauLang18 ) ]]

date -u +'%FT%TZ'
git rev-parse HEAD
for service in api-gateway operations-api operations-workers pricing-api pricing-workers dhole-web; do
    mapfile -t containers < <(docker ps -q --filter label=com.docker.compose.project=dhole --filter "label=com.docker.compose.service=$service")
    printf '%s containers=%s\n' "$service" "${#containers[@]}"
    for container in "${containers[@]}"; do
        docker inspect --format '{{.Name}} {{.Config.Image}} {{.Image}}' "$container"
        image="$(docker inspect --format '{{.Image}}' "$container")"
        docker image inspect --format '{{json .RepoDigests}} {{index .Config.Labels "org.opencontainers.image.version"}} {{index .Config.Labels "org.opencontainers.image.revision"}}' "$image"
        docker image inspect --format '{{json .RepoTags}}' "$image"
        case "$service" in
            operations-*)
                docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$container" |
                    awk -F= '$1 ~ /^Operations(Itinerary|Workflow2027|RoutingExecution|Checklist|Documents|Relational|DestinationRecovery|HistoricalRecovery)__[A-Za-z]+$/ && $2 ~ /^(true|false)$/ && NF == 2'
                ;;
        esac
    done
done

# The production deployment preflight uses this PostgreSQL container.
[[ "$(docker inspect --format '{{.State.Running}}' postgres)" == true ]]
mapfile -t workers < <(docker ps -q --filter label=com.docker.compose.project=dhole --filter label=com.docker.compose.service=operations-workers)
[[ "${#workers[@]}" == 1 ]]
db="$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "${workers[0]}" |
    awk -F';' '/^ConnectionStrings__Postgres=Host=postgres;/ {
        for (i = 2; i <= NF; i++) if ($i ~ /^Database=/) print substr($i, 10)
    }')"
[[ "$db" =~ ^[a-z][a-z0-9_]{0,62}$ ]]
docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on -c statement_timeout=60000' postgres \
    sh -ec 'exec psql -wXqAt -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$1"' sh "$db" \
    < scripts/production/routing-inventory.sql

# This deployed revision was checked to use read-only transactions for diagnose.
if [[ "$GITHUB_REF" == refs/heads/release/operational-routing-7483-master ]]; then
    [[ "${OPERATIONS_RUNTIME_SHA:-}" =~ ^[0-9a-f]{40}$ ]]
    [[ "$(docker inspect --format '{{.Image}}' "${workers[0]}")" == \
       "$(docker image inspect --format '{{.Id}}' "dhole/operations-workers:latest-${OPERATIONS_RUNTIME_SHA::12}")" ]]
    PYTHONDONTWRITEBYTECODE=1 python3 - "${workers[0]}" <<'PYTHON'
import json, subprocess, sys

sys.path.insert(0, "deploy/monitoring")
import monitor

worker = sys.argv[1]
state = json.loads(subprocess.check_output(["docker", "inspect", "--format", "{{json .State}}", worker], text=True))
check = monitor.read_worker_snapshot(worker, "operations-workers", state)
print(json.dumps({"worker_readiness": check}))
assert check and check["status"] == "online" and check["version"] == "1.45.51"
PYTHON
    docker exec -i -e DHOLE_ROUTING_RECONCILIATION_PRODUCTION=1 "${workers[0]}" \
        dotnet /app/Dhole.Operations.Workers.dll --reconcile-routing-production diagnose <<< '{}'
elif [[ "$(docker inspect --format '{{.Image}}' "${workers[0]}")" == \
      "$(docker image inspect --format '{{.Id}}' dhole/operations-workers:latest-472f48d2dad3)" ]]; then
    docker exec -i -e DHOLE_ROUTING_RECONCILIATION_STAGING=1 -e OperationsRoutingExecution__Enabled=true \
        "${workers[0]}" dotnet /app/Dhole.Operations.Workers.dll --reconcile-routing-staging diagnose </dev/null
else
    echo 'Worker image changed; current binary was not used for diagnosis.' >&2
    exit 1
fi

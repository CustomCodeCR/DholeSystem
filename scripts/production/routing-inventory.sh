#!/usr/bin/env bash
set -euo pipefail

[[ "${GITHUB_REPOSITORY:-}" == CustomCodeCR/DholeSystem &&
   "${GITHUB_EVENT_NAME:-}" == workflow_dispatch ]]
[[ "$GITHUB_REF" =~ ^refs/heads/fix/operational-routing-(13153|by-mode)$ ||
   ( "$GITHUB_REF" == refs/heads/fix/universal-legacy-routing-20270101 && "$GITHUB_ACTOR" == MauLang18 ) ||
   ( "$GITHUB_REF" == refs/heads/master && "$GITHUB_ACTOR" == MauLang18 ) ]]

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
if [[ "$GITHUB_REF" == refs/heads/master ]]; then
    [[ "${OPERATIONS_RUNTIME_SHA:-}" =~ ^[0-9a-f]{40}$ ]]
    [[ "$(docker inspect --format '{{.Image}}' "${workers[0]}")" == \
       "$(docker image inspect --format '{{.Id}}' "dhole/operations-workers:latest-${OPERATIONS_RUNTIME_SHA::12}")" ]]
    by_mode=0
    if [[ "$(jq -r .releaseId version.json)" == DH-20261231-OPERATIONAL-ROUTING-MODE-748[567] ]]; then by_mode=1; fi
    docker exec -i -e DHOLE_ROUTING_RECONCILIATION_PRODUCTION=1 -e "DHOLE_ROUTING_BY_MODE=$by_mode" "${workers[0]}" \
        dotnet /app/Dhole.Operations.Workers.dll --reconcile-routing-production diagnose <<< '{}'
fi

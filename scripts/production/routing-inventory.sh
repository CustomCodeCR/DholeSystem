#!/usr/bin/env bash
set -euo pipefail

[[ "${GITHUB_REPOSITORY:-}" == CustomCodeCR/DholeSystem &&
   "${GITHUB_REF:-}" == refs/heads/fix/operational-routing-13153 &&
   "${GITHUB_EVENT_NAME:-}" == workflow_dispatch ]]

date -u +'%FT%TZ'
git rev-parse HEAD
for service in operations-api operations-workers pricing-api pricing-workers web; do
    mapfile -t containers < <(docker ps -q --filter label=com.docker.compose.project=dhole --filter "label=com.docker.compose.service=$service")
    printf '%s containers=%s\n' "$service" "${#containers[@]}"
    for container in "${containers[@]}"; do
        docker inspect --format '{{.Name}} {{.Config.Image}} {{.Image}}' "$container"
        image="$(docker inspect --format '{{.Image}}' "$container")"
        docker image inspect --format '{{json .RepoDigests}} {{index .Config.Labels "org.opencontainers.image.version"}} {{index .Config.Labels "org.opencontainers.image.revision"}}' "$image"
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
envfile=/opt/dhole/.env.production
db="$(sed -n 's/^OPERATIONS_DB=//p' "$envfile" | head -n1 | tr -d '\r')"
db="${db:-dhole_operations}"
[[ "$db" =~ ^[a-z][a-z0-9_]{0,62}$ ]]
docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on -c statement_timeout=60000' postgres \
    sh -ec 'exec psql -wXqAt -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$1"' sh "$db" \
    < scripts/production/routing-inventory.sql

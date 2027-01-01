#!/usr/bin/env bash
set -Eeuo pipefail
umask 077

mode="${1:?restore or diagnose}"
work="${2:?private evidence directory}"
sha="${DHOLE_ROUTING_WORKER_SHA:?}"
[[ "$sha" =~ ^[0-9a-f]{40}$ && "$GITHUB_RUN_ID" =~ ^[0-9]+$ ]]
image_tag=ci
if [[ "$GITHUB_REPOSITORY" == CustomCodeCR/DholeOperationsService ]]; then
    [[ "$mode" == diagnose && "$GITHUB_REF" == refs/heads/master && "$sha" == "$GITHUB_SHA" &&
       "$GITHUB_EVENT_NAME" =~ ^(push|workflow_dispatch)$ ]]
    image_tag=latest
else
    [[ "$GITHUB_REPOSITORY" == CustomCodeCR/DholeSystem &&
       "$GITHUB_EVENT_NAME" == workflow_dispatch ]]
    [[ "$GITHUB_REF" == refs/heads/fix/operational-routing-13153 ||
       ( "$mode" =~ ^(diagnose|restore)$ && "$GITHUB_REF" == refs/heads/release/operational-routing-7483-master &&
         "$GITHUB_ACTOR" == MauLang18 ) ]]
fi
mapfile -t workers < <(docker ps -q --filter label=com.docker.compose.project=dhole --filter label=com.docker.compose.service=operations-workers)
[[ "${#workers[@]}" == 1 ]]
worker="${workers[0]}"
db_env="$(docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$worker" | awk '/^ConnectionStrings__Postgres=Host=postgres;/')"
db="$(awk -F';' '{for(i=2;i<=NF;i++) if ($i ~ /^Database=/) print substr($i,10)}' <<< "$db_env")"
[[ "$db" =~ ^[a-z][a-z0-9_]{0,62}$ ]]
db_user="$(docker exec postgres sh -ec 'printf "%s" "$POSTGRES_USER"')"
[[ -n "$db_user" ]]
live_sql=(docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on' postgres psql -wXqAt -v ON_ERROR_STOP=1 -U "$db_user" -d "$db")
trap 'printf "Preflight %s falló en la línea %s.\n" "$mode" "$LINENO" >&2' ERR
case "$mode" in
    restore)
        [[ "${DHOLE_ROUTING_RUN:-}" =~ ^[0-9]{8}-[0-9]{6}$ ]]
        backup="${XDG_STATE_HOME:-$HOME/.local/state}/dhole-operations-routing/production/$sha-$DHOLE_ROUTING_RUN"
        [[ "$(stat -c %a "$backup")" == 700 ]]
        (cd "$backup" && sha256sum --status -c backup.sha256)
        archive_sha="$(cut -d' ' -f1 "$backup/backup.sha256")"
        identity="$(cat "$backup/database")"
        [[ "$identity" == "$("${live_sql[@]}" -c 'SELECT current_database(), system_identifier FROM pg_control_system()')" ]]
        container="dhole-routing-restore-$GITHUB_RUN_ID"
        postgres_image="$(docker inspect --format '{{.Image}}' postgres)"
        printf 'POSTGRES_PASSWORD=%s\n' "$(openssl rand -hex 32)" > "$work/clone.env"
        container_id="$(docker run -d --name "$container" --network none --cpus 1 --memory 1g \
            --env-file "$work/clone.env" "$postgres_image")"
        trap 'docker rm -fv "$container_id" >/dev/null' EXIT
        for attempt in {1..60}; do
            if docker exec "$container_id" pg_isready -q -U postgres -h 127.0.0.1; then break; fi
            sleep 1
        done
        clone_sql=(docker exec -i "$container_id" psql -wXqAt -v ON_ERROR_STOP=1 -U postgres -d postgres)
        clone_identity="$("${clone_sql[@]}" -c 'SELECT system_identifier FROM pg_control_system()')"
        [[ "$clone_identity" =~ ^[0-9]+$ && "$clone_identity" != "${identity#*|}" ]]
        docker exec -i "$container_id" pg_restore --exit-on-error --single-transaction --no-owner --no-privileges \
            -U postgres -d postgres < "$backup/operations.dump" 2>"$work/restore.log" || {
            echo "La restauración aislada falló." >&2
            exit 1
        }
        "${clone_sql[@]}" <<'SQL'
SELECT jsonb_build_object(
    'cases', (SELECT count(*) FROM operations.operations_cases),
    'uniqueCases', (SELECT count(DISTINCT id) FROM operations.operations_cases),
    'routingPlans', (SELECT count(*) FROM operations.operations_routing_executions),
    'auditEntries', (SELECT count(*) FROM operations.operations_case_audit_entries),
    'schemaConstraints', (SELECT count(*) FROM pg_constraint WHERE connamespace = 'operations'::regnamespace));
SQL
        if [[ "${VERIFY_CRITICAL_HISTORY:-}" == 1 ]]; then
            "${clone_sql[@]}" < scripts/production/routing-critical-history.sql > "$work/historical.json"
            "${live_sql[@]}" < scripts/production/routing-critical-history.sql > "$work/current.json"
            jq -ne --slurpfile before "$work/historical.json" --slurpfile after "$work/current.json" '
              ["IDTRA13153","IDTRA999.12877","IDTRA13151"] | map(. as $id |
                ($before[0][$id]) as $b | ($after[0][$id]) as $a |
                {case:$id, documents:((($b.documents|map(.[0:2])) - ($a.documents|map(.[0:2]))) | length == 0),
                 versionHistory:(($b.documentVersions - $a.documentVersions) | length == 0),
                 audit:(($b.auditEntries - $a.auditEntries) | length == 0),
                 departure:(($b.origin - $a.origin) | length == 0),
                 documentCountBefore:($b.documents|length), documentCountAfter:($a.documents|length)})' |
              tee "$work/history-check.json"
            jq -e 'all(.[]; .documents and .versionHistory and .audit and .departure)' "$work/history-check.json" >/dev/null
        fi
        printf 'Restauración aislada completada. Respaldo %s, SHA256 %s.\n' "$DHOLE_ROUTING_RUN" "$archive_sha"
        ;;
    diagnose)
        image="dhole/operations-workers:$image_tag-${sha::12}"
        docker image inspect --format '{{.Id}}' "$image"
        env_file="$work/worker.env"
        # Use the deployed worker's own credentials without exposing or saving them in evidence.
        docker inspect --format '{{range .Config.Env}}{{println .}}{{end}}' "$worker" |
            awk '!/^ConnectionStrings__Postgres=/' > "$env_file"
        [[ "$db_env" != *$'\n'* && "${db_env,,}" != *';options='* ]]
        printf '%s;Options=-c default_transaction_read_only=on\n' "${db_env%;}" >> "$env_file"
        "${live_sql[@]}" < scripts/production/routing-critical-itineraries.sql > "$work/itineraries.json"
        jq -e 'type == "object"' "$work/itineraries.json" >/dev/null
        cursor=''
        : > "$work/inspected.ids"
        : > "$work/pages.jsonl"
        while true; do
            docker run --rm -i --network "container:$worker" --env-file "$env_file" \
                -e DHOLE_ROUTING_RECONCILIATION_PRODUCTION=1 -e DHOLE_ROUTING_BATCHED=1 \
                -e "DHOLE_ROUTING_AFTER_CASE=$cursor" --entrypoint dotnet "$image" \
                /app/Dhole.Operations.Workers.dll --reconcile-routing-production diagnose < "$work/itineraries.json" > "$work/page.json"
            jq -e -c 'select((.rows | type) == "array" and (.total | type) == "number")' "$work/page.json" >> "$work/pages.jsonl"
            jq -r '.rows[].caseId' "$work/page.json" >> "$work/inspected.ids"
            cursor="$(jq -r '.rows[-1].caseId // empty' "$work/page.json")"
            [[ -n "$cursor" ]] || break
        done
        LC_ALL=C sort -o "$work/inspected.ids" "$work/inspected.ids"
        "${live_sql[@]}" -c 'SELECT id FROM operations.operations_cases ORDER BY id' > "$work/current.ids"
        jq -s '[.[].rows[]]' "$work/pages.jsonl" > "$work/candidate.json"
        cat "$work/candidate.json"
        cmp -s "$work/inspected.ids" "$work/current.ids"
        jq -se 'all(.[].rows[]; .result != "ERROR")' "$work/pages.jsonl" >/dev/null
        ;;
    *) exit 2 ;;
esac

#!/usr/bin/env bash
# Uses only the existing staging PostgreSQL container and its configured identity.
# Never reads or logs a credential, and never touches production.
set -euo pipefail
[[ "${GITHUB_REF:-}" == refs/heads/develop ]] || { echo 'Staging develop only'; exit 1; }
release="$(node -p "require('./release-manifest.json').releaseId")"
[[ "$release" == 'DH-20261224-CARGO-QA-NO-TOKEN-7303' ]] || exit 0
mapfile -t containers < <(docker ps -q --filter 'label=com.docker.compose.project=dhole-staging-infra' --filter 'label=com.docker.compose.service=postgres')
[[ "${#containers[@]}" == 1 && -n "${containers[0]}" ]] || { echo 'Expected exactly one staging PostgreSQL container'; exit 1; }
# Output is a single categorical result; no shipment payload or PII is returned.
result="$(docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on -c statement_timeout=5000' "${containers[0]}" sh -ec 'exec psql -X -A -t -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "${OPERATIONS_DB:-dhole_operations}"' <<'SQL'
BEGIN READ ONLY;
WITH target AS (
  SELECT cargo_detail_json AS cargo
  FROM operations.operations_cases
  WHERE id='7ca50b63-8faa-497e-a867-6152533f8daa'::uuid
), rows AS (
  SELECT line FROM target CROSS JOIN LATERAL jsonb_array_elements(
    CASE WHEN jsonb_typeof(cargo->'Lines')='array' THEN cargo->'Lines'
         WHEN jsonb_typeof(cargo->'lines')='array' THEN cargo->'lines' ELSE '[]'::jsonb END
  ) AS l(line)
), normalized AS (
  SELECT COALESCE(line->'CommercialDescription',line->'commercialDescription') #>> '{}' AS description,
    COALESCE(line->'Quantity',line->'quantity') AS quantity,
    COALESCE(line->'Gross',line->'gross') AS gross,
    COALESCE(line->'Volume',line->'volume') AS volume,
    COALESCE(line->'Size',line->'size') AS size,
    COALESCE(line->'Stackable',line->'stackable') AS stackable
  FROM rows
), matching AS (
  SELECT * FROM normalized WHERE upper(trim(description))='ENTREPISO'
)
SELECT CASE
  WHEN NOT EXISTS (SELECT 1 FROM target) THEN 'CASE_ABSENT'
  WHEN NOT EXISTS (SELECT 1 FROM matching) THEN 'CARGO_ROW_ABSENT'
  WHEN EXISTS (SELECT 1 FROM matching WHERE quantity='2'::jsonb AND stackable='true'::jsonb
    AND COALESCE(gross->>'Unit',gross->>'unit')='KG'
    AND COALESCE(volume->>'Unit',volume->>'unit')='CBM'
    AND (COALESCE(gross->>'Value',gross->>'value'))::numeric *
      CASE WHEN COALESCE(gross->>'IsTotal',gross->>'isTotal')='true' THEN 1 ELSE 2 END=2368
    AND (COALESCE(volume->>'Value',volume->>'value'))::numeric *
      CASE WHEN COALESCE(volume->>'IsTotal',volume->>'isTotal')='true' THEN 1 ELSE 2 END=10.35
    AND (NULLIF(COALESCE(size->>'Length',size->>'length'),'') IS NULL
      OR NULLIF(COALESCE(size->>'Width',size->>'width'),'') IS NULL
      OR NULLIF(COALESCE(size->>'Height',size->>'height'),'') IS NULL
      OR NULLIF(COALESCE(size->>'Unit',size->>'unit'),'') IS NULL))
  THEN 'EXACT_SCENARIO_PRESENT' ELSE 'SCENARIO_CHANGED' END;
ROLLBACK;
SQL
)"
case "$result" in
  EXACT_SCENARIO_PRESENT) echo 'PASS: actual staging ENTREPISO persisted values match; no edits or transfer performed';;
  CASE_ABSENT|CARGO_ROW_ABSENT|SCENARIO_CHANGED) echo "FAIL: real staging verification incomplete ($result); synthetic CI is separate evidence"; exit 1;;
  *) echo 'Unexpected staging query result'; exit 1;;
esac

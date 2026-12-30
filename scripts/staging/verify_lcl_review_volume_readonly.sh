#!/usr/bin/env bash
set -euo pipefail
[[ "${GITHUB_REF:-}" == refs/heads/develop ]]
case "$(node -p "require('./release-manifest.json').releaseId")" in
  DH-20261228-LCL-COMMERCIAL-VOLUME-7471) target_only=false ;;
  DH-20261230-LCL-CHARGEABLE-VOLUME-74739) target_only=true ;;
  *) exit 0 ;;
esac

mapfile -t containers < <(docker ps -q --filter 'label=com.docker.compose.project=dhole-staging-infra' --filter 'label=com.docker.compose.service=postgres')
[[ "${#containers[@]}" == 1 && -n "${containers[0]}" ]]
query() {
  docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on -c statement_timeout=10000' "${containers[0]}" sh -ec '
    case "$1" in
      operations) database="${OPERATIONS_DB:-dhole_operations}";;
      pricing) database="${PRICING_DB:-dhole_pricing}";;
      *) exit 1;;
    esac
    exec psql -X -A -t -q -v ON_ERROR_STOP=1 -v recovered="$2" -v target_only="$3" -U "$POSTGRES_USER" -d "$database"
  ' sh "$1" "${2:-[]}" "$target_only"
}

recovered="$(query operations <<'SQL'
SELECT coalesce(jsonb_agg(jsonb_build_object(
    'id', r.id, 'physical', v->'PhysicalCbm', 'chargeable', v->'ChargeableCbm',
    'amendment', r.amendment_version)), '[]'::jsonb)
FROM operations.operations_quote_discrepancy_reviews r
CROSS JOIN LATERAL (
    SELECT row->'CargoVolumes' v, row FROM jsonb_array_elements(r.differences_json) row
    WHERE row->>'Field' = 'volumeValue' AND row->>'Status' = 'CHANGED'
) measurement
WHERE r.status IN ('PENDING_PRICING', 'REVIEWING') AND (
  (:'target_only'::boolean AND coalesce(v->>'PhysicalCbm', row->>'MeasurementValue',
      replace(split_part(row->>'Current', ' ', 1), ',', '.')) IN ('1.35', '1.350', '1.3500', '1.350000')
    AND replace(split_part(row->>'Quoted', ' ', 1), ',', '.') IN ('1.28', '1.280', '1.2800', '1.280000')
    AND (v->>'PhysicalWeightKg')::numeric = 560)
  OR (NOT :'target_only'::boolean AND v->'ReservedExtraCbm' IS NOT NULL AND EXISTS (
    SELECT 1 FROM operations.operations_case_audit_entries a
    WHERE a.case_id = r.case_id AND a.action_code = 'operations.pricing-review.lcl-volume-reconciled'
    AND a.after_json->>'reviewId' = r.id::text
  ))
);
SQL
)"
if [[ "$recovered" == '[]' ]]; then
  echo '::notice::Staging has no recovered LCL request to validate. Real-record acceptance remains pending.'
  exit 0
fi

receipt="$(query pricing "$recovered" <<'SQL'
WITH expected AS (
    SELECT * FROM jsonb_to_recordset(:'recovered'::jsonb)
        AS e(id uuid, physical numeric, chargeable numeric, amendment bigint)
), reconciled AS (
    SELECT e.id, e.physical, e.chargeable, r.prepared_revision_number,
        q.id AS rate_id, q.revision_number, q.pending_reapproval, q.status, q.total_volume_cbm,
        q.cargo_lines_json#>>'{measurements,ChargeableVolumeCbm}' AS billable,
        ((r.evidence_json::jsonb->>'amendmentVersion')::bigint >= e.amendment AND EXISTS (
            SELECT 1 FROM jsonb_array_elements(r.evidence_json::jsonb->'rows') row
            WHERE row->>'Field' = 'volumeValue'
            AND (row->'CargoVolumes'->>'PhysicalCbm')::numeric = e.physical
            AND (row->'CargoVolumes'->>'ChargeableCbm')::numeric = e.chargeable
        )) AS pricing_synced
    FROM expected e
    LEFT JOIN pricing.pricing_operations_review_requests r ON r.operations_request_id = e.id
    LEFT JOIN pricing."RateHeaders" q ON q.id = r.accepted_option_id
), drafts AS (
    SELECT *, billable::numeric = chargeable AND total_volume_cbm = physical AND EXISTS (
        SELECT 1 FROM pricing."RateDetails" d WHERE d.rate_header_id = rate_id
        AND d.charge_basis = 'PerChargeableCbm' AND d.quantity = greatest(1, chargeable)
    ) AS volume_and_cost_basis_match
    FROM reconciled WHERE prepared_revision_number = revision_number AND pending_reapproval
)
SELECT json_build_object('operations', (SELECT count(*) FROM expected),
    'pricing', (SELECT count(*) FROM reconciled WHERE pricing_synced),
    'preparedDrafts', (SELECT count(*) FROM drafts),
    'verifiedDrafts', (SELECT count(*) FROM drafts WHERE volume_and_cost_basis_match),
    'case1350', (SELECT count(*) FROM drafts WHERE volume_and_cost_basis_match AND physical = 1.350 AND chargeable = 1.350));
SQL
)"
printf 'Staging LCL reconciliation: %s\n' "$receipt"
node -e 'const r=JSON.parse(process.argv[1]); if(r.operations !== r.pricing || process.argv[2] === "true" && r.preparedDrafts !== r.verifiedDrafts) process.exit(1)' "$receipt" "$target_only"

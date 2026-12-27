#!/usr/bin/env bash
set -euo pipefail
[[ "${GITHUB_REF:-}" == refs/heads/hotfix/commercial-reconciliation-74515-diagnostics ]] || { echo 'Staging develop only'; exit 1; }
[[ "$(node -p "require('./release-manifest.json').releaseId")" == DH-20261227-COMMERCIAL-RECEIPTS-74516 ]] || exit 0
mapfile -t containers < <(docker ps -q --filter 'label=com.docker.compose.project=dhole-staging-infra' --filter 'label=com.docker.compose.service=postgres')
[[ "${#containers[@]}" == 1 && -n "${containers[0]}" ]] || { echo 'Expected exactly one staging PostgreSQL container'; exit 1; }
query() {
  docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on -c statement_timeout=10000' "${containers[0]}"     sh -ec 'case "$1" in
      pricing) database="${PRICING_DB:-dhole_pricing}";;
      operations) database="${OPERATIONS_DB:-dhole_operations}";;
      *) exit 1;;
    esac
    exec psql -X -A -t -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$database"' sh "$1"
}
pricing="$(query pricing <<'SQL'
WITH targets(label, request_id, quo, revision) AS (
  VALUES ('A', 'fcdd0d97-d1fa-45d2-9839-b4e814513950'::uuid, 'QUO-00000-000763', 2),
         ('B', '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid, 'QUO-00000-000665', 7)
)
SELECT label, count(r.id) = 1 AND coalesce(bool_and(
    q.status = 'AcceptedByClient' AND NOT q.pending_reapproval AND NOT q.required_approval
    AND q.quo_number = t.quo AND q.revision_number = t.revision
    AND r.status = 'RESOLVED_MODIFIED' AND r.evidence_json::jsonb->>'resolvedRevisionNumber' = t.revision::text
    AND EXISTS (SELECT 1 FROM pricing.outbox_messages o WHERE o.event_name = 'pricing.operations-review.revision-saved.v1'
      AND o.correlation_id LIKE 'pricing-review:' || r.operations_request_id::text || ':%'
      AND o.payload_json->>'savedRevision' = t.revision::text AND o.payload_json->>'commerciallyAccepted' = 'true')), false)
FROM targets t
LEFT JOIN pricing.pricing_operations_review_requests r ON t.request_id IN (r.id, r.operations_request_id)
LEFT JOIN pricing."RateHeaders" q ON q.id = r.accepted_option_id
GROUP BY label ORDER BY label;
SQL
)"
operations="$(query operations <<'SQL'
WITH targets(label, request_id, revision) AS (
  VALUES ('A', 'fcdd0d97-d1fa-45d2-9839-b4e814513950'::uuid, 2),
         ('B', '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid, 7)
)
SELECT label, count(r.id) = 1 AND coalesce(bool_and(
    r.status = 'RESOLVED_MODIFIED' AND r.reconciled_revision = t.revision AND r.resolved_at_utc IS NOT NULL
    AND EXISTS (SELECT 1 FROM operations.operations_case_quote_links l WHERE l.case_id = r.case_id
      AND l.quote_id = r.quote_id AND l.quote_option_id = r.accepted_option_id
      AND l.is_primary AND l.status = 'ACCEPTED' AND l.snapshot_version = t.revision)
    AND CASE t.label WHEN 'A' THEN (
      SELECT jsonb_object_agg(upper(item->>'equipmentCode'), item->'quantity') = '{"20DV":1,"40NOR":1}'::jsonb
      FROM jsonb_array_elements(r.reconciled_snapshot_json->'equipment') item
    ) ELSE EXISTS (SELECT 1 FROM jsonb_array_elements(r.reconciled_snapshot_json->'costLines') line
      JOIN operations.operations_cost_checks c ON c.line_id = line->>'rateDetailId' AND c.case_id = r.case_id
      WHERE c.commercial_revision = t.revision AND c.status = 'MATCH' AND c.actual_amount = c.quoted_amount
        AND line->>'costDetailType' = 'Freight' AND c.actual_amount = 9250)
    AND EXISTS (SELECT 1 FROM operations.operations_case_audit_entries a
      WHERE a.case_id = r.case_id AND a.action_code = 'operations.pricing-review.difference-authorized'
        AND a.after_json->>'ReviewId' = r.id::text AND a.after_json#>>'{Row,Field}' = 'weightValue') END), false)
FROM targets t LEFT JOIN operations.operations_quote_discrepancy_reviews r ON t.request_id IN (r.id, r.pricing_request_id)
GROUP BY label ORDER BY label;
WITH target AS (
  SELECT c.id FROM operations.operations_cases c
  JOIN operations.operations_case_quote_links l ON l.case_id=c.id AND l.is_primary AND l.status='ACCEPTED'
  WHERE c.id='89e649c3-c3bd-46e5-bfe8-f13c8b1315ba'::uuid AND c.idtra='IDTRA999.12957'
    AND l.quote_number='QUO-00000-000755' AND l.snapshot_version=10
)
SELECT 'C', CASE WHEN NOT EXISTS (SELECT FROM target) THEN 'unverified'
  WHEN EXISTS (SELECT FROM operations.operations_quote_discrepancy_reviews r JOIN target c ON r.case_id=c.id
    WHERE r.status IN ('PENDING_PRICING','REVIEWING') AND jsonb_array_length(r.differences_json)>0)
    OR EXISTS (SELECT FROM operations.operations_case_service_lines s JOIN target c ON s.case_id=c.id WHERE s.requires_pricing_review)
  THEN 'active-obligations'
  WHEN EXISTS (SELECT FROM operations.operations_quote_discrepancy_reviews r JOIN target c ON r.case_id=c.id
    WHERE r.status IN ('PENDING_PRICING','REVIEWING'))
    OR EXISTS (SELECT FROM operations.operations_pricing_review_requests r JOIN target c ON r.case_id=c.id
      WHERE r.status NOT IN ('RESOLVED_NO_PRICE_CHANGE','RESOLVED_MODIFIED'))
    OR EXISTS (SELECT FROM operations.operations_commercial_alerts a JOIN target c ON a.case_id=c.id WHERE a.status <> 'RESOLVED')
  THEN 'open-without-confirmed-evidence' ELSE 'clear' END;
SQL
)"
printf 'Pricing closure (A, B):\n%s\nOperations closure and persisted evidence (A, B, C):\n%s\n' "$pricing" "$operations"
[[ "$pricing" == $'A|t\nB|t' ]]
[[ "$operations" == $'A|t\nB|t\nC|clear' || "$operations" == $'A|t\nB|t\nC|active-obligations' ]]

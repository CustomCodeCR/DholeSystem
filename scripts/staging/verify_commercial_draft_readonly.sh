#!/usr/bin/env bash
set -euo pipefail
[[ "${GITHUB_REF:-}" == refs/heads/develop ]]
release="$(node -p "require('./release-manifest.json').releaseId")"
verify_hotfix=false
case "$release" in
  DH-20261227-OPERATIONS-COMMERCIAL-DRAFT-7460|DH-20261227-COMMERCIAL-REVIEW-7466|DH-20261227-DESTINATION-COMMERCIAL-7467) ;;
  DH-20261227-OPERATIONS-RECONCILIATION-7468) verify_hotfix=true ;;
  DH-20261227-PRICING-DASHBOARD-7469) ;;
  *) exit 0 ;;
esac

mapfile -t containers < <(docker ps -q --filter 'label=com.docker.compose.project=dhole-staging-infra' --filter 'label=com.docker.compose.service=postgres')
[[ "${#containers[@]}" == 1 && -n "${containers[0]}" ]]
query() {
  docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on -c statement_timeout=10000' "${containers[0]}" sh -ec '
    case "$1" in
      pricing) database="${PRICING_DB:-dhole_pricing}";;
      operations) database="${OPERATIONS_DB:-dhole_operations}";;
      *) exit 1;;
    esac
    exec psql -X -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$database" -v verify_hotfix="$2"
  ' sh "$1" "$verify_hotfix"
}

query operations <<'SQL'
WITH target AS (
    SELECT c.id FROM operations.operations_cases c
    JOIN operations.operations_case_quote_links q ON q.case_id = c.id AND q.is_primary
    WHERE c.id = 'edb8ea1b-0833-45f0-9355-ff3bacca418b'
      AND c.idtra = 'IDTRA12971' AND q.quote_number = 'QUO-00000-000660'
)
SELECT r.id AS operations_request, r.status,
    CASE WHEN EXISTS (
        SELECT 1 FROM operations.operations_case_audit_entries a
        WHERE a.case_id = r.case_id AND a.after_json->>'reviewId' = r.id::text
          AND (a.action_code = 'operations.pricing-review.submitted'
            OR (a.action_code = 'operations.pricing-review.requested' AND a.after_json ? 'changes'))
    ) THEN 'explicit'
    WHEN r.reason IN ('Cambios operativos verificados en el expediente.',
        'Recotización integral requerida: Cambios operativos verificados en el expediente.')
        OR r.reason LIKE 'Cambio de cliente/división: %'
        OR EXISTS (
        SELECT 1 FROM operations.operations_case_audit_entries a
        WHERE a.case_id = r.case_id AND a.after_json->>'reviewId' = r.id::text
          AND a.action_code IN ('operations.pricing-review.exw-routed', 'operations.pricing-review.route-edit-requested')
    ) THEN 'automatic'
    ELSE 'unverified' END AS source
FROM operations.operations_quote_discrepancy_reviews r JOIN target c ON c.id = r.case_id
UNION ALL
SELECT r.id, r.status, CASE WHEN r.reason = 'Servicio de recolección requerido por cambio operativo a EXW.'
    THEN 'automatic EXW' ELSE 'unverified' END
FROM operations.operations_pricing_review_requests r JOIN target c ON c.id = r.case_id
ORDER BY 1;
SELECT s.sequence, s.kind, s.department_code, s.status
FROM operations.operations_case_stages s
WHERE s.case_id = 'edb8ea1b-0833-45f0-9355-ff3bacca418b'
  AND s.is_routing_stage AND s.status NOT IN ('SUPERSEDED', 'SKIPPED')
ORDER BY s.sequence;
SELECT r.status, r.commercial_revision, r.reconciled_revision, k.status AS cost_status,
    k.quoted_amount, k.actual_amount, k.currency_code
FROM operations.operations_quote_discrepancy_reviews r
LEFT JOIN operations.operations_cost_checks k ON k.case_id = r.case_id
  AND k.commercial_revision = r.reconciled_revision
  AND k.line_id IN (
    SELECT item->>'rateDetailId'
    FROM jsonb_array_elements(coalesce(r.reconciled_snapshot_json::jsonb->'costLines', '[]'::jsonb)) item
    WHERE item->>'costDetailType' = 'Freight'
  )
WHERE r.pricing_request_id = '7d472092-5843-4a14-865a-134667645d8f';

\if :verify_hotfix
SELECT q.quote_id, q.quote_option_id, q.snapshot_version,
    r.id AS operations_request, r.pricing_request_id, r.status, r.reconciled_revision
FROM operations.operations_case_quote_links q
JOIN operations.operations_quote_discrepancy_reviews r ON r.case_id = q.case_id
WHERE q.is_primary AND q.quote_number = 'QUO-00000-000660'
  AND q.case_id = 'edb8ea1b-0833-45f0-9355-ff3bacca418b'
  AND r.pricing_request_id = '7d472092-5843-4a14-865a-134667645d8f';

SELECT s.sequence, s.kind, s.department_code, t.name AS team, s.status,
    s.plan_json->>'LocationRole' AS location_role, s.plan_json->>'LocationLabel' AS location,
    jsonb_array_length(s.checklist_json) AS checklist_items
FROM operations.operations_case_stages s
LEFT JOIN operations.operations_teams t ON t.id = s.team_id
WHERE s.case_id = 'edb8ea1b-0833-45f0-9355-ff3bacca418b'
  AND s.is_routing_stage AND s.status NOT IN ('SUPERSEDED', 'SKIPPED')
ORDER BY s.sequence;
\endif
SQL

query pricing <<'SQL'
SELECT r.id AS pricing_request_id, r.quote_id, r.accepted_option_id, r.operations_request_id, r.status, r.work_status, r.work_version,
    q.revision_number, q.status AS quote_status, q.pending_reapproval, q.required_approval,
    q.accepted_at_utc IS NOT NULL AS has_acceptance_date, r.prepared_revision_number,
    EXISTS (SELECT 1 FROM pricing.outbox_messages o
      WHERE o.event_name = 'pricing.operations-review.revision-saved.v1'
        AND o.correlation_id LIKE 'pricing-review:' || r.operations_request_id::text || ':%'
        AND o.payload_json->>'savedRevision' = q.revision_number::text
        AND o.payload_json->>'commerciallyAccepted' = 'true') AS acceptance_published,
    r.prepared_revision_number IS NOT NULL AS prepared_revision,
    coalesce(jsonb_array_length(r.evidence_json::jsonb->'rows'), 0) AS evidence_rows,
    coalesce(jsonb_array_length(r.evidence_json::jsonb->'pricingDecisions'), 0) AS decision_records,
    coalesce(jsonb_array_length(r.evidence_json::jsonb->'pricingPendingNoApply'), 0) AS awaiting_confirmation
FROM pricing.pricing_operations_review_requests r
JOIN pricing."RateHeaders" q ON q.id = r.accepted_option_id
WHERE r.case_id = 'edb8ea1b-0833-45f0-9355-ff3bacca418b'
  AND r.idtra = 'IDTRA12971' AND q.quo_number = 'QUO-00000-000660'
ORDER BY r.operations_request_id;

SELECT r.id, q.revision_number, r.status,
    r.status IN ('PENDING_REVIEW', 'REVISION_REQUIRED')
        AND r.work_status IS DISTINCT FROM 'CorrectionRequested'
        AND r.work_status IS DISTINCT FROM 'AwaitingOperations' AS dashboard_pending,
    r.evidence_json::jsonb->>'resolvedRevisionNumber' AS resolved_revision,
    EXISTS (SELECT 1 FROM pricing.outbox_messages o
        WHERE o.event_name = 'audit.event.registered'
          AND o.payload_json->>'entityId' = q.id::text
          AND o.payload_json->>'eventType' = 'pricing.rate-header.approval-changed'
          AND (o.payload_json->>'afterJson')::jsonb->>'revisionNumber' = q.revision_number::text
          AND (o.payload_json->>'afterJson')::jsonb->>'requiredApproval' = 'false'
          AND (o.payload_json->>'payloadJson')::jsonb->>'marginApproved' = 'true') AS approved_revision_audit,
    EXISTS (SELECT 1 FROM pricing.outbox_messages o
        WHERE o.event_name = 'pricing.opening.notification.prepare.v1'
          AND o.correlation_id = 'opening-prepare:' || replace(q.id::text, '-', '') || ':r' || q.revision_number::text)
        AS accepted_revision_intent
FROM pricing.pricing_operations_review_requests r
JOIN pricing."RateHeaders" q ON q.id = r.accepted_option_id
WHERE r.id = '7d472092-5843-4a14-865a-134667645d8f'
  AND r.case_id = 'edb8ea1b-0833-45f0-9355-ff3bacca418b'
  AND q.quo_number = 'QUO-00000-000660';
SQL

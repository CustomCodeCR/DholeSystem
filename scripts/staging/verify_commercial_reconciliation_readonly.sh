#!/usr/bin/env bash
set -euo pipefail
[[ "${GITHUB_REF:-}" == refs/heads/hotfix/commercial-reconciliation-74515-diagnostics ]] || { echo 'Staging develop only'; exit 1; }
[[ "$(node -p "require('./release-manifest.json').releaseId")" == DH-20261226-COMMERCIAL-RECONCILIATION-74515 ]] || exit 0
mapfile -t containers < <(docker ps -q --filter 'label=com.docker.compose.project=dhole-staging-infra' --filter 'label=com.docker.compose.service=postgres')
[[ "${#containers[@]}" == 1 && -n "${containers[0]}" ]] || { echo 'Expected exactly one staging PostgreSQL container'; exit 1; }
query() {
  docker exec -i -e 'PGOPTIONS=-c default_transaction_read_only=on -c statement_timeout=10000' "${containers[0]}"     sh -ec 'case "$1" in
      pricing) database="${PRICING_DB:-dhole_pricing}";;
      operations) database="${OPERATIONS_DB:-dhole_operations}";;
      config) database="${CONFIG_DB:-dhole_config}";;
      *) exit 1;;
    esac
    exec psql -X -A -t -q -v ON_ERROR_STOP=1 -U "$POSTGRES_USER" -d "$database"' sh "$1"
}
echo 'Pricing current quote, review and accepted-event evidence'
query pricing <<'SQL'
WITH targets(label, request_id, quo, revision) AS (
  VALUES ('A', 'fcdd0d97-d1fa-45d2-9839-b4e814513950'::uuid, 'QUO-00000-000763', 2),
         ('B', '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid, 'QUO-00000-000665', 7),
         ('C', '89e649c3-c3bd-46e5-bfe8-f13c8b1315ba'::uuid, 'QUO-00000-000755', 10)
)
SELECT jsonb_build_object('case', t.label, 'rateFound', q.id IS NOT NULL,
  'rateStatus',q.status, 'revision',q.revision_number, 'pendingApproval',q.pending_reapproval OR q.required_approval,
  'statusTimestampExists',q.commercial_status_changed_at_utc IS NOT NULL,
  'reviewFound',r.id IS NOT NULL,'reviewStatus',r.status,'preparedRevision',r.prepared_revision_number,
  'reviewVersion',r.version,'amendment',r.evidence_json::jsonb->>'amendmentVersion',
  'workStatus',r.work_status,'resolvedRevision',r.evidence_json::jsonb->>'resolvedRevisionNumber',
  'decisionMarker',CASE WHEN r.decision_reason LIKE '%reaprobada; conciliación operativa pendiente.' THEN 'accepted'
    WHEN r.decision_reason LIKE '%pendiente de envío y reaprobación.' THEN 'prepared'
    WHEN r.decision_reason LIKE '%Quedan diferencias por resolver.' THEN 'residual' ELSE 'other' END,
  'pendingFields',jsonb_array_length(coalesce(r.evidence_json::jsonb->'rows','[]'::jsonb)),
  'appliedFields', (SELECT count(*) FROM jsonb_object_keys(coalesce(r.evidence_json::jsonb->'pricingApplications','{}'::jsonb))),
  'noApplyDecisions', (SELECT count(*) FROM jsonb_array_elements(coalesce(r.evidence_json::jsonb->'pricingDecisions','[]'::jsonb)) d
    WHERE d->>'outcome' IN ('NO_PRICE_CHANGE_REQUIRED','PARTIAL_VALIDATION')),
  'acceptanceEvents', (SELECT count(*) FROM pricing.outbox_messages o WHERE o.event_name='pricing.opening.notification.prepare.v1'
    AND o.correlation_id='opening-prepare:'||replace(q.id::text,'-','')||':r'||t.revision),
  'reconciliationEvents', (SELECT count(*) FROM pricing.outbox_messages o WHERE o.event_name='pricing.operations-review.revision-saved.v1'
    AND o.correlation_id LIKE 'pricing-review:'||r.operations_request_id::text||':%'
    AND o.payload_json->>'commerciallyAccepted'='true'))
FROM targets t LEFT JOIN pricing.pricing_operations_review_requests r
  ON CASE WHEN t.label='C' THEN r.case_id=t.request_id ELSE t.request_id IN (r.id,r.operations_request_id) END
LEFT JOIN pricing."RateHeaders" q ON q.id=r.accepted_option_id OR (r.id IS NULL AND q.quo_number=t.quo)
ORDER BY t.label, r.requested_at_utc DESC NULLS LAST;
SQL
echo 'Operations linked reference, request, alert and confirmation evidence'
query operations <<'SQL'
WITH targets(label, request_id) AS (
  VALUES ('A', 'fcdd0d97-d1fa-45d2-9839-b4e814513950'::uuid),
         ('B', '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid),
         ('C', '89e649c3-c3bd-46e5-bfe8-f13c8b1315ba'::uuid)
)
SELECT jsonb_build_object('case',t.label,'caseFound',c.id IS NOT NULL,'caseStatus',c.status,
  'reviewFound',r.id IS NOT NULL,'status',r.status,'commercialRevision',r.commercial_revision,
  'reconciledRevision',r.reconciled_revision,'latestPricingVersion',r.latest_pricing_version,
  'amendment',r.amendment_version,'referenceRevision',l.snapshot_version,
  'pendingFields',(SELECT coalesce(jsonb_agg(CASE WHEN v->>'Field' LIKE 'cost:%' THEN 'cost' ELSE v->>'Field' END),'[]')
    FROM jsonb_array_elements(coalesce(r.differences_json,'[]')) v),
  'authorizations',(SELECT count(*) FROM operations.operations_case_audit_entries a
    WHERE a.case_id=c.id AND a.action_code='operations.pricing-review.difference-authorized' AND a.after_json->>'ReviewId'=r.id::text),
  'pendingAlerts',(SELECT count(*) FROM operations.operations_commercial_alerts a WHERE a.case_id=c.id AND a.status <> 'RESOLVED'),
  'pendingServices',(SELECT count(*) FROM operations.operations_case_service_lines s WHERE s.case_id=c.id AND s.requires_pricing_review),
  'serviceReviews',(SELECT count(*) FROM operations.operations_pricing_review_requests s
    WHERE s.case_id=c.id AND s.status NOT IN ('RESOLVED_NO_PRICE_CHANGE','RESOLVED_MODIFIED')))
FROM targets t LEFT JOIN operations.operations_quote_discrepancy_reviews r
  ON CASE WHEN t.label='C' THEN r.case_id=t.request_id ELSE t.request_id IN (r.id,r.pricing_request_id) END
LEFT JOIN operations.operations_cases c ON c.id=CASE WHEN t.label='C' THEN t.request_id ELSE r.case_id END
LEFT JOIN operations.operations_case_quote_links l ON l.case_id=c.id AND l.is_primary
ORDER BY t.label, r.requested_at_utc DESC NULLS LAST;
SQL
echo 'Accepted revision publication attempts'
query pricing <<'SQL'
WITH targets(label,id) AS (VALUES ('A','fcdd0d97-d1fa-45d2-9839-b4e814513950'::uuid),
  ('B','35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid),('C','89e649c3-c3bd-46e5-bfe8-f13c8b1315ba'::uuid))
SELECT jsonb_build_object('publicationFor',t.label,'status',o.status,'version',o.payload_json->>'Version',
  'amendment',o.payload_json->>'amendmentVersion','generation',substring(o.correlation_id from 'reconcile-r[0-9]+(-[0-9]+)-a'))
FROM targets t JOIN pricing.pricing_operations_review_requests r ON (t.id IN (r.id,r.operations_request_id) OR t.label='C' AND r.case_id=t.id)
JOIN pricing.outbox_messages o ON o.event_name='pricing.operations-review.revision-saved.v1'
  AND o.correlation_id LIKE 'pricing-review:'||r.operations_request_id::text||':%'
ORDER BY t.label,o.created_at;
SQL
echo 'Operations acknowledgement events and residual cost evidence'
query operations <<'SQL'
WITH targets(label,id) AS (VALUES ('A','fcdd0d97-d1fa-45d2-9839-b4e814513950'::uuid),
  ('B','35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid))
SELECT jsonb_build_object('ackFor',t.label,'status',o.status,'version',o.payload_json->>'Version',
  'amendment',o.payload_json->>'amendmentVersion','matched',o.payload_json->>'matched','outcome',o.payload_json->>'outcome')
FROM targets t JOIN operations.operations_quote_discrepancy_reviews r ON t.id IN (r.id,r.pricing_request_id)
JOIN operations.outbox_messages o ON o.event_name='operations.pricing-review.reconciled.v1'
  AND o.correlation_id LIKE 'operations-review:'||r.id::text||':%'
ORDER BY t.label,o.created_at;
WITH target AS (SELECT r.* FROM operations.operations_quote_discrepancy_reviews r
 WHERE '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid IN (r.id,r.pricing_request_id))
SELECT jsonb_build_object('costFieldKind',CASE WHEN field->>'Field'='cost:pickup:unquoted' THEN 'unquoted-pickup'
  WHEN field->'AdditionalCost'<>'null'::jsonb THEN 'additional' ELSE 'quoted' END,
  'expectedActualMatchesReport',field#>>'{CostValue,Actual}'='9250',
  'expectedQuoteMatchesReport',field#>>'{CostValue,Quoted}'='9100',
  'checkHistory',(SELECT jsonb_agg(jsonb_build_object('revision',c.commercial_revision,'status',c.status,
    'matchesActual',c.actual_amount=9250,'matchesQuoted',c.quoted_amount=9100) ORDER BY c.commercial_revision)
    FROM operations.operations_cost_checks c WHERE c.case_id=r.case_id AND 'cost:'||c.line_id=field->>'Field'),
  'sameIdInAcceptedRevision',EXISTS (SELECT 1 FROM jsonb_array_elements(r.reconciled_snapshot_json->'costLines') line
    WHERE 'cost:'||(line->>'rateDetailId')=field->>'Field'),
  'acceptedFreightsAtReportedAmount',(SELECT count(*) FROM jsonb_array_elements(r.reconciled_snapshot_json->'costLines') line
    WHERE line->>'costDetailType'='Freight' AND ((line->>'commercialUnitCost')::numeric=9250 OR (line->>'commercialCostSubtotal')::numeric=9250)))
FROM target r CROSS JOIN LATERAL jsonb_array_elements(r.differences_json) field;
SQL
echo 'Terminal status constraint'
query pricing <<'SQL'
SELECT jsonb_build_object('allowsResolvedModified',strpos(pg_get_constraintdef(oid),'RESOLVED_MODIFIED')>0)
FROM pg_constraint WHERE conrelid='pricing.pricing_operations_review_requests'::regclass
  AND conname='ck_pricing_operations_review_status';
SQL
echo 'Archived fare and current allocation'
query operations <<'SQL'
WITH b AS (
 SELECT r.case_id, r.reconciled_snapshot_json, field->>'Field' AS field
 FROM operations.operations_quote_discrepancy_reviews r CROSS JOIN LATERAL jsonb_array_elements(r.differences_json) field
 WHERE '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid IN (r.id,r.pricing_request_id)
), checks AS (
 SELECT c.*, b.reconciled_snapshot_json FROM b JOIN operations.operations_cost_checks c ON c.case_id=b.case_id AND 'cost:'||c.line_id=b.field
), archived AS (
 SELECT c.*, history.after_json->>'SnapshotJson' AS snapshot_json
 FROM checks c LEFT JOIN operations.operations_case_audit_entries history ON history.case_id=c.case_id
  AND history.action_code='operations.pricing-review.reference-archived'
  AND history.after_json->>'Revision'=c.commercial_revision::text
)
SELECT jsonb_build_object('archivedRevision',a.commercial_revision,'historyExists',a.snapshot_json IS NOT NULL,
  'historicalLineExists',old_line IS NOT NULL,'newLineExists',new_line IS NOT NULL,
  'historicalCurrencyMatches', lower(old_line->>'currencyCode')=lower(a.currency_code),
  'acceptedCurrencyMatches', lower(new_line->>'currencyCode')=lower(a.currency_code),
  'sameSource',old_line->'sourceCostId' IS NOT DISTINCT FROM new_line->'sourceCostId',
  'sameService',old_line->'serviceId' IS NOT DISTINCT FROM new_line->'serviceId',
  'sameBasis',old_line->>'chargeBasis'=new_line->>'chargeBasis',
  'sameQuantity',(old_line->>'commercialQuantity')::numeric=(new_line->>'commercialQuantity')::numeric,
  'sameEquipment',a.snapshot_json::jsonb->'equipment'=a.reconciled_snapshot_json->'equipment')
FROM archived a
LEFT JOIN LATERAL (SELECT line AS old_line FROM jsonb_array_elements(a.snapshot_json::jsonb->'costLines') line WHERE line->>'rateDetailId'=a.line_id) old_line ON true
LEFT JOIN LATERAL (SELECT line AS new_line FROM jsonb_array_elements(a.reconciled_snapshot_json->'costLines') line WHERE line->>'rateDetailId'=a.line_id) new_line ON true;
SQL
echo 'Freight currency catalog identity'
query pricing <<'SQL'
SELECT jsonb_build_object('currency',c->>'currencyCode','iso',c->>'currencyIso','catalogCode',c->>'currencyCatalogCode',
    'catalogIdentitySupplied',c->>'currencyCatalogId' IS NOT NULL)
FROM pricing.pricing_operations_review_requests r
JOIN LATERAL (SELECT o.payload_json FROM pricing.outbox_messages o
   WHERE o.event_name='pricing.operations-review.revision-saved.v1'
     AND o.correlation_id LIKE 'pricing-review:'||r.operations_request_id::text||':%'
   ORDER BY o.created_at DESC LIMIT 1) o ON true
CROSS JOIN LATERAL jsonb_array_elements(o.payload_json->'costs') c
WHERE '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid IN (r.id,r.operations_request_id)
  AND (c->>'costAmount')::numeric=9250 AND c->>'costDetailType'='Freight';
SQL
query operations <<'SQL'
SELECT jsonb_build_object('checkCurrency',c.currency_code,'requestedCurrency',f#>>'{CostValue,CurrencyCode}',
    'acceptedCurrency',line->>'currencyCode')
FROM operations.operations_quote_discrepancy_reviews r CROSS JOIN LATERAL jsonb_array_elements(r.differences_json) f
JOIN operations.operations_cost_checks c ON 'cost:'||c.line_id=f->>'Field'
CROSS JOIN LATERAL jsonb_array_elements(r.reconciled_snapshot_json->'costLines') line
WHERE '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid IN (r.id,r.pricing_request_id) AND c.case_id=r.case_id
  AND line->>'rateDetailId'=c.line_id;
SQL

echo 'Staging Config currency alias'
query config <<'SQL'
SELECT jsonb_build_object('legacyCurrencyAliasIsActiveUsd', EXISTS (SELECT 1 FROM config."CatalogItems" c
    WHERE coalesce(to_jsonb(c)->>'Code',to_jsonb(c)->>'code')='CUR-2026-001'
      AND coalesce(to_jsonb(c)->>'Value',to_jsonb(c)->>'value')='USD'
      AND coalesce(to_jsonb(c)->>'IsActive',to_jsonb(c)->>'is_active')='true'));
SQL
echo 'C requested commercial values against the accepted reference'
query operations <<'SQL'
SELECT jsonb_build_object('field',split_part(field->>'Field',':',1),
  'referenceContainsRequestedValue',
  CASE split_part(field->>'Field',':',1)
    WHEN 'incoterm' THEN upper(field->>'Current') IN (upper(q.snapshot_json->>'incoterm'),upper(q.snapshot_json->>'incotermName'))
    WHEN 'pickupAddress' THEN lower(trim(q.snapshot_json->>'pickupAddress'))=lower(trim(field->>'Current'))
    WHEN 'service' THEN (field->>'Current' IS NOT NULL)=EXISTS (
      SELECT FROM jsonb_array_elements(q.snapshot_json->'services') service
      WHERE service->>'serviceId'=split_part(field->>'Field',':',2))
  END)
FROM operations.operations_quote_discrepancy_reviews r
JOIN operations.operations_accepted_quote_snapshots q ON q.case_id=r.case_id AND q.quote_id=r.quote_id AND q.accepted_option_id=r.accepted_option_id
CROSS JOIN LATERAL jsonb_array_elements(r.differences_json) field
WHERE r.case_id='89e649c3-c3bd-46e5-bfe8-f13c8b1315ba'::uuid AND r.status IN ('PENDING_PRICING','REVIEWING')
  AND q.commercial_revision=10;
SQL
echo 'B evidence behind the verification gate'
query operations <<'SQL'
WITH target AS (SELECT * FROM operations.operations_quote_discrepancy_reviews r
  WHERE '35450607-2922-4ab3-b490-ba362a8f8cc4'::uuid IN (r.id,r.pricing_request_id))
SELECT jsonb_build_object('status',r.status,'closed',r.resolved_at_utc IS NOT NULL,'revision',r.reconciled_revision,
  'primaryRevision',l.snapshot_version,
  'confirmedFreight',(SELECT count(*) FROM jsonb_array_elements(r.reconciled_snapshot_json->'costLines') line
    JOIN operations.operations_cost_checks c ON c.line_id=line->>'rateDetailId' AND c.case_id=r.case_id
    WHERE c.commercial_revision=7 AND c.status='MATCH' AND c.actual_amount=c.quoted_amount AND c.actual_amount=9250
      AND line->>'costDetailType'='Freight'),
  'verifiedUnitCost',(SELECT count(*) FROM jsonb_array_elements(r.reconciled_snapshot_json->'costLines') line
    JOIN operations.operations_cost_checks c ON c.line_id=line->>'rateDetailId' AND c.case_id=r.case_id
    WHERE c.commercial_revision=7 AND c.status='MATCH' AND c.actual_amount=c.quoted_amount AND c.actual_amount=9250
      AND line->>'costDetailType'='Freight' AND (line->>'commercialUnitCost')::numeric=9250),
  'authorizedFields',(SELECT coalesce(jsonb_agg(a.after_json#>>'{Row,Field}'),'[]')
    FROM operations.operations_case_audit_entries a WHERE a.case_id=r.case_id
      AND a.action_code='operations.pricing-review.difference-authorized' AND a.after_json->>'ReviewId'=r.id::text),
  'pendingAlerts',(SELECT count(*) FROM operations.operations_commercial_alerts a WHERE a.case_id=r.case_id AND a.status <> 'RESOLVED'))
FROM target r JOIN operations.operations_case_quote_links l ON l.case_id=r.case_id AND l.is_primary
 AND l.quote_id=r.quote_id AND l.quote_option_id=r.accepted_option_id;
SQL

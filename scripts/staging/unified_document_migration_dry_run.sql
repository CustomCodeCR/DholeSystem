-- Pre-migration diagnostic for OperationsUnifiedDocuments20261219.
-- Execute as a read-only database user on an isolated/staging backup before any schema migration.
-- Only aggregate counts are returned. No document bytes or confidential names are exported.
-- Required psql variables: regression_case_id, booking_reference_name, loading_reference_name.
\set ON_ERROR_STOP on
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout = '60s';

SELECT count(*) AS logical_documents,
       count(*) FILTER (WHERE d.owner_stage_id IS NULL OR d.access_class IS NULL) AS unproven_ownership,
       count(*) FILTER (WHERE d.owner_stage_id IS NOT NULL AND s.id IS NULL) AS inconsistent_owner,
       count(*) FILTER (WHERE d.access_class = 'OPERATIONAL' AND s.id IS NOT NULL) AS eligible_verified_documents
FROM operations.operations_documents d
LEFT JOIN operations.operations_case_stages s ON s.id = d.owner_stage_id AND s.case_id = d.case_id;

SELECT count(*) AS retained_versions,
       count(*) FILTER (WHERE v.uploaded_by = '00000000-0000-0000-0000-000000000000'::uuid) AS actor_unregistered,
       count(*) FILTER (WHERE d.access_class = 'OPERATIONAL' AND s.id IS NOT NULL) AS eligible_verified_versions,
       count(*) FILTER (WHERE v.sha256 IS NULL) AS version_missing_hash
FROM operations.operations_document_versions v
JOIN operations.operations_documents d ON d.id = v.document_id
LEFT JOIN operations.operations_case_stages s ON s.id = d.owner_stage_id AND s.case_id = d.case_id;

-- Repeated type groups may be legitimate unlimited documents, never auto-collapse.
SELECT count(*) AS repeated_type_groups, coalesce(sum(n),0) AS documents_in_repeated_type_groups
FROM (
  SELECT case_id, document_type_code, count(*) AS n
  FROM operations.operations_documents
  WHERE status NOT IN ('DELETED','REMOVED','ANNULED','VOIDED')
  GROUP BY case_id, document_type_code HAVING count(*) > 1
) duplicate_groups;

-- Equal verified hashes are diagnostic only; physical storage identity is independent.
SELECT count(*) AS same_case_hash_groups, coalesce(sum(n),0) AS versions_in_equal_hash_groups
FROM (
  SELECT d.case_id, v.sha256, count(*) AS n
  FROM operations.operations_document_versions v JOIN operations.operations_documents d ON d.id=v.document_id
  WHERE v.sha256 IS NOT NULL AND v.sha256 <> ''
  GROUP BY d.case_id, v.sha256 HAVING count(*) > 1
) duplicate_groups;

SELECT count(*) AS reference_case_versions,
       count(*) FILTER (WHERE v.file_name = :'booking_reference_name') AS booking_reference_versions,
       count(*) FILTER (WHERE v.file_name = :'loading_reference_name') AS loading_reference_versions
FROM operations.operations_document_versions v JOIN operations.operations_documents d ON d.id=v.document_id
WHERE d.case_id = :'regression_case_id'::uuid;

ROLLBACK;

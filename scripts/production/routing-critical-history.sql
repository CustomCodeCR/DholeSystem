SELECT jsonb_object_agg(c.idtra, jsonb_build_object(
    'documents', coalesce((SELECT jsonb_agg(jsonb_build_array(d.id, d.owner_stage_id, d.current_version_id) ORDER BY d.id)
        FROM operations.operations_documents d WHERE d.case_id = c.id), '[]'::jsonb),
    'documentVersions', coalesce((SELECT jsonb_agg(v.id ORDER BY v.id)
        FROM operations.operations_document_versions v
        JOIN operations.operations_documents d ON d.id = v.document_id
        WHERE d.case_id = c.id), '[]'::jsonb),
    'auditEntries', coalesce((SELECT jsonb_agg(a.id ORDER BY a.id)
        FROM operations.operations_case_audit_entries a WHERE a.case_id = c.id), '[]'::jsonb),
    'origin', coalesce((SELECT jsonb_agg(jsonb_build_array(s.id, s.status, extract(epoch FROM o.actual_departure_at_utc), o.departure_event_id)
                                        ORDER BY s.id)
        FROM operations.operations_case_stages s
        JOIN operations.operations_origin_progress o ON o.case_stage_id = s.id
        WHERE s.case_id = c.id AND o.actual_departure_at_utc IS NOT NULL), '[]'::jsonb)
))
FROM operations.operations_cases c
WHERE c.idtra IN ('IDTRA13153', 'IDTRA999.12877', 'IDTRA13151');

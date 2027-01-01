BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

SELECT coalesce(jsonb_agg(jsonb_build_object(
    'caseId', c.id, 'apertureType', c.aperture_type, 'status', c.status, 'version', c.version,
    'legacy', r.plan_json IS NULL AND NOT EXISTS (
        SELECT FROM operations.operations_case_stages s WHERE s.case_id = c.id AND s.is_routing_stage
            AND s.status NOT IN ('SUPERSEDED', 'SKIPPED')),
    'incoterm', coalesce(c.opening_data_json#>>'{originDetails,incotermName}', c.opening_data_json->>'incotermName',
        c.opening_data_json#>>'{originDetails,incoterm}', c.opening_data_json->>'incoterm'),
    'equipmentLines', (SELECT count(*) FROM operations.operations_case_equipment_lines l WHERE l.case_id = c.id),
    'serviceLines', (SELECT count(*) FROM operations.operations_case_service_lines l WHERE l.case_id = c.id),
    'stages', coalesce((SELECT jsonb_agg(jsonb_build_object(
        'kind', s->>'Kind', 'location', s->>'LocationId', 'team', s->>'TeamId') ORDER BY (s->>'Sequence')::integer)
        FROM jsonb_array_elements(r.plan_json->'Stages') s), '[]'::jsonb)) ORDER BY c.id), '[]'::jsonb)
FROM operations.operations_cases c
LEFT JOIN operations.operations_routing_executions r ON r.case_id = c.id;

COMMIT;

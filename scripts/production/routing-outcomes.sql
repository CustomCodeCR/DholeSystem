BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

SELECT coalesce(jsonb_agg(jsonb_build_object(
    'caseId', c.id, 'idtra', c.idtra, 'routingState', r.state, 'apertureType', c.aperture_type, 'status', c.status, 'version', c.version,
    'legacy', r.plan_json IS NULL AND NOT EXISTS (
        SELECT FROM operations.operations_case_stages s WHERE s.case_id = c.id AND s.is_routing_stage
            AND s.status NOT IN ('SUPERSEDED', 'SKIPPED')),
    'incoterm', coalesce(c.opening_data_json#>>'{originDetails,incotermName}', c.opening_data_json->>'incotermName',
        c.opening_data_json#>>'{originDetails,incoterm}', c.opening_data_json->>'incoterm'),
    'equipmentLines', (SELECT count(*) FROM operations.operations_case_equipment_lines l WHERE l.case_id = c.id),
    'serviceLines', (SELECT count(*) FROM operations.operations_case_service_lines l WHERE l.case_id = c.id),
    'documents', (SELECT count(*) FROM operations.operations_documents d WHERE d.case_id = c.id),
    'tasks', (SELECT count(*) FROM operations.operations_case_tasks t WHERE t.case_id = c.id),
    'quoteLinks', (SELECT count(*) FROM operations.operations_case_quote_links q WHERE q.case_id = c.id),
    'quoteCosts', (SELECT count(*) FROM operations.operations_case_quote_costs q
        JOIN operations.operations_case_quote_links l ON l.id = q.quote_link_id WHERE l.case_id = c.id),
    'costChecks', (SELECT count(*) FROM operations.operations_cost_checks q WHERE q.case_id = c.id),
    'confirmedDepartures', coalesce((SELECT jsonb_object_agg(l.id, l.actual_departure_at_utc)
        FROM operations.operations_itinerary_legs l WHERE l.case_id = c.id AND l.actual_departure_at_utc IS NOT NULL), '{}'::jsonb),
    'publishedVersion', (SELECT max((o.payload_json->>'version')::bigint) FROM operations.outbox_messages o
        WHERE o.event_name = 'operations.case.updated.v1' AND o.processed_at IS NOT NULL
            AND o.payload_json->>'caseId' = c.id::text AND o.payload_json->>'version' ~ '^[0-9]{1,18}$'),
    'openingPolId', c.opening_data_json->>'polCatalogId',
    'openingPoeId', c.opening_data_json->>'poeCatalogId',
    'openingPodId', c.opening_data_json->>'podCatalogId',
    'normalizedPodId', r.plan_json->>'NormalizedPodId',
    'stageInstances', coalesce((SELECT jsonb_agg(jsonb_build_object(
        'stageId', s.id, 'dynamic', s.is_routing_stage, 'planStageId', s.plan_stage_id,
        'sequence', s.sequence, 'kind', s.kind, 'department', s.department_code, 'teamId', s.team_id,
        'assigneeId', s.assignee_id, 'status', s.status, 'startedAt', s.started_at_utc, 'completedAt', s.completed_at_utc,
        'checks', jsonb_array_length(coalesce(s.checklist_json, '[]'::jsonb))) ORDER BY s.sequence NULLS LAST, s.id)
        FROM operations.operations_case_stages s WHERE s.case_id = c.id
            AND s.status NOT IN ('SUPERSEDED', 'SKIPPED')), '[]'::jsonb),
    'directAssignments', coalesce((SELECT jsonb_agg(jsonb_build_object(
        'id', a.id, 'stageId', a.case_stage_id, 'teamId', a.team_id, 'userId', a.user_id, 'releasedAt', a.released_at_utc)
        ORDER BY a.id) FROM operations.operations_stage_assignments a
        JOIN operations.operations_case_stages s ON s.id = a.case_stage_id WHERE s.case_id = c.id), '[]'::jsonb),
    'stages', coalesce((SELECT jsonb_agg(jsonb_build_object(
        'kind', s->>'Kind', 'location', s->>'LocationId', 'team', s->>'TeamId') ORDER BY (s->>'Sequence')::integer)
        FROM jsonb_array_elements(r.plan_json->'Stages') s), '[]'::jsonb)) ORDER BY c.id), '[]'::jsonb)
FROM operations.operations_cases c
LEFT JOIN operations.operations_routing_executions r ON r.case_id = c.id;

COMMIT;

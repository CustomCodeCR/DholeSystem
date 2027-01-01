BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

WITH facts AS (
    SELECT c.id, c.idtra, c.aperture_type, c.status, c.modality_code,
           c.opening_data_json || coalesce(c.opening_data_json->'originDetails', '{}'::jsonb) AS opening,
           q.snapshot_json AS quote, q.commercial_revision, q.accepted_option_id, r.plan_json AS plan,
           EXISTS (SELECT FROM operations.operations_itinerary_legs i
                   WHERE i.case_id = c.id AND i.status <> 'CANCELLED') AS physical_route
    FROM operations.operations_cases c
    LEFT JOIN operations.operations_routing_executions r ON r.case_id = c.id
    LEFT JOIN LATERAL (
        SELECT snapshot_json, commercial_revision, accepted_option_id FROM operations.operations_accepted_quote_snapshots s
        WHERE s.case_id = c.id AND s.quote_id = c.source_quote_id AND s.accepted_option_id = c.source_quote_option_id
        ORDER BY s.commercial_revision DESC LIMIT 1
    ) q ON true
), evidence AS (
    SELECT facts.*,
           nullif(upper(btrim(quote->>'incoterm')), '') AS quoted_term,
           nullif(upper(btrim(opening->>'incoterm')), '') AS opening_term,
           substring(upper(concat_ws(' ', quote->'commercialRoutingScope'->>'incoterm', quote->>'incotermName', quote->>'incoterm'))
               FROM '\m(EXW|FCA|FAS|FOB|CFR|CIF|CPT|CIP|DAP|DPU|DDP)\M') AS quote_term_code,
           substring(upper(concat_ws(' ', opening->>'incotermName', opening->>'incoterm'))
               FROM '\m(EXW|FCA|FAS|FOB|CFR|CIF|CPT|CIP|DAP|DPU|DDP)\M') AS opening_term_code,
           nullif(btrim(quote#>>'{route,polName}'), '') AS quoted_pol
    FROM facts
)
SELECT jsonb_build_object(
    'total', count(*),
    'aperture_type', (SELECT jsonb_object_agg(key, total) FROM
        (SELECT coalesce(aperture_type, '(null)') AS key, count(*) AS total FROM facts GROUP BY 1) s),
    'without_live_routing_stage', count(*) FILTER (WHERE NOT EXISTS (
        SELECT FROM operations.operations_case_stages s WHERE s.case_id = evidence.id
            AND s.is_routing_stage AND s.status NOT IN ('SUPERSEDED', 'SKIPPED'))),
    'automatic_basic_opening_gaps', count(*) FILTER (WHERE aperture_type = 'AUTOMATIC' AND EXISTS (
        SELECT FROM unnest(ARRAY['pol', 'poe', 'incoterm', 'shipmentType']) field
        WHERE nullif(btrim(opening->>field), '') IS NULL)),
    'automatic_without_accepted_revision_link', count(*) FILTER (WHERE aperture_type = 'AUTOMATIC' AND NOT EXISTS (
        SELECT FROM operations.operations_case_quote_links l WHERE l.case_id = evidence.id
            AND l.status = 'ACCEPTED' AND l.is_primary AND l.quote_option_id = evidence.accepted_option_id
            AND l.snapshot_version = evidence.commercial_revision)),
    'fcl_without_persisted_equipment_lines', count(*) FILTER (WHERE modality_code = 'FCL' AND NOT EXISTS (
        SELECT FROM operations.operations_case_equipment_lines equipment WHERE equipment.case_id = evidence.id)),
    'quoted_equipment_without_matching_code', count(*) FILTER (WHERE EXISTS (
        SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(quote->'equipment') = 'array'
            THEN quote->'equipment' ELSE '[]'::jsonb END) item
        WHERE nullif(btrim(item->>'equipmentCode'), '') IS NOT NULL AND NOT EXISTS (
            SELECT FROM operations.operations_case_equipment_lines equipment WHERE equipment.case_id = evidence.id
                AND upper(btrim(equipment.equipment_code)) = upper(btrim(item->>'equipmentCode'))))),
    'incoterm_recognized_code_difference', count(*) FILTER (WHERE quote_term_code <> opening_term_code),
    'commercial_pol_difference_with_audit', count(*) FILTER (WHERE nullif(btrim(quote#>>'{route,polName}'), '') IS NOT NULL
        AND lower(btrim(quote#>>'{route,polName}')) IS DISTINCT FROM lower(btrim(opening->>'pol'))
        AND EXISTS (SELECT FROM operations.operations_case_audit_entries a
                    WHERE a.case_id = evidence.id AND a.action_code = 'operations.origin.pol.corrected')),
    'status', (SELECT jsonb_object_agg(key, total) FROM
        (SELECT coalesce(status, '(null)') AS key, count(*) AS total FROM facts GROUP BY 1) s),
    'without_execution_plan', count(*) FILTER (WHERE plan IS NULL),
    'plans_without_destination', count(*) FILTER (WHERE plan IS NOT NULL AND
        NOT jsonb_path_exists(plan, '$.Stages[*] ? (@.Kind == "DESTINATION")')),
    'plans_with_destination_at_entry_role_and_distinct_pod', count(*) FILTER (WHERE
        jsonb_path_exists(plan, '$.Stages[*] ? (@.Kind == "DESTINATION" && @.LocationRole == "POE")') AND
        nullif(coalesce(opening->>'podCatalogId', opening->>'pod'), '') IS NOT NULL AND
        coalesce(opening->>'podCatalogId', opening->>'pod') IS DISTINCT FROM coalesce(opening->>'poeCatalogId', opening->>'poe')),
    'plans_with_hub_review_reason', count(*) FILTER (WHERE EXISTS (
        SELECT FROM jsonb_array_elements_text(coalesce(plan->'ReviewReasons', '[]'::jsonb)) reason
        WHERE reason LIKE '%HUB%')),
    'commercial_pol_text_difference', count(*) FILTER (WHERE nullif(btrim(quote#>>'{route,polName}'), '') IS NOT NULL
        AND lower(btrim(quote#>>'{route,polName}')) IS DISTINCT FROM lower(btrim(opening->>'pol'))),
    'plans_marked_for_review', count(*) FILTER (WHERE jsonb_path_exists(plan, '$.ReviewReasons[0]')),
    'plans_with_unassigned_stage', count(*) FILTER (WHERE jsonb_path_exists(plan, '$.Stages[*] ? (@.TeamId == null)')),
    'incoterm_text_difference', count(*) FILTER (WHERE quote IS NOT NULL AND
        nullif(upper(btrim(quote->>'incoterm')), '') IS DISTINCT FROM nullif(upper(btrim(opening->>'incoterm')), '')),
    'accepted_service_missing', count(*) FILTER (WHERE EXISTS (
        SELECT FROM jsonb_array_elements(CASE WHEN jsonb_typeof(quote->'services') = 'array'
            THEN quote->'services' ELSE '[]'::jsonb END) s
        WHERE NOT EXISTS (SELECT FROM operations.operations_case_service_lines l
            WHERE l.case_id = evidence.id AND l.pricing_service_id::text = s->>'serviceId'))),
    'commercial_scope_unversioned', count(*) FILTER (WHERE quote IS NOT NULL AND
        nullif(quote->'commercialRoutingScope'->>'schemaVersion', '') IS NULL),
    'without_physical_legs', count(*) FILTER (WHERE NOT physical_route),
    'automatic_pending_validation', count(*) FILTER (WHERE aperture_type = 'AUTOMATIC' AND status = 'PENDING_VALIDATION'),
    'automatic_missing_snapshot', count(*) FILTER (WHERE aperture_type = 'AUTOMATIC' AND quote IS NULL)
) FROM evidence
UNION ALL
SELECT jsonb_build_object('commercial_comparison', jsonb_agg(jsonb_build_object(
    'idtra', idtra, 'case_status', status, 'aperture_type', aperture_type, 'quote_revision', commercial_revision,
    'commercial_scope_version', quote->'commercialRoutingScope'->>'schemaVersion',
    'incoterm_quo', quoted_term, 'incoterm_operations', opening_term,
    'incoterm_comparison', CASE
        WHEN quote_term_code <> opening_term_code THEN 'DISTINCT_RECOGNIZED_CODES'
        WHEN quoted_term IS NOT DISTINCT FROM opening_term THEN 'SAME_REFERENCE'
        WHEN quote_term_code = opening_term_code THEN 'EQUIVALENT_RECOGNIZED_CODE'
        ELSE 'CATALOG_OR_HISTORY_REVIEW_REQUIRED' END,
    'pol_quo', quoted_pol, 'pol_operations', opening->>'pol',
    'pol_comparison', CASE
        WHEN quoted_pol IS NULL THEN 'QUOTED_POL_MISSING'
        WHEN lower(quoted_pol) = lower(btrim(opening->>'pol')) THEN 'SAME_LABEL'
        WHEN EXISTS (SELECT FROM operations.operations_case_audit_entries a
                     WHERE a.case_id = evidence.id AND a.action_code = 'operations.origin.pol.corrected'
                     AND lower(btrim(a.after_json->>'label')) = lower(btrim(opening->>'pol')))
            THEN 'AUDITED_OPERATIONAL_CORRECTION'
        ELSE 'CATALOG_OR_HISTORY_REVIEW_REQUIRED' END,
    'missing_accepted_services', (
        SELECT coalesce(jsonb_agg(service->>'serviceCode'), '[]'::jsonb)
        FROM jsonb_array_elements(CASE WHEN jsonb_typeof(quote->'services') = 'array'
            THEN quote->'services' ELSE '[]'::jsonb END) service
        WHERE NOT EXISTS (SELECT FROM operations.operations_case_service_lines l
            WHERE l.case_id = evidence.id AND l.pricing_service_id::text = service->>'serviceId')),
    'has_physical_route', physical_route) ORDER BY idtra))
FROM evidence WHERE quote IS NOT NULL;

SELECT jsonb_build_object('idtra', c.idtra, 'status', c.status, 'case_version', c.version,
    'aperture_type', c.aperture_type,
    'opening_route', (SELECT jsonb_object_agg(key, value) FROM jsonb_each(c.opening_data_json)
        WHERE key ~* '^(pol|poe|pod|hub|incoterm|shipmentType)(catalog)?(id|name|label|code)?$'),
    'accepted_quote_route', q.snapshot_json->'route', 'accepted_incoterm', q.snapshot_json->>'incoterm',
    'accepted_operation_type', q.snapshot_json->>'operationType',
    'opening_direction', coalesce(c.opening_data_json#>>'{originDetails,operationDirection}',
        c.opening_data_json->>'operationDirection', c.opening_data_json->>'operationType'),
    'opening_transport', coalesce(c.opening_data_json#>>'{originDetails,transportType}', c.opening_data_json->>'transportType'),
    'accepted_scope', q.snapshot_json->'commercialRoutingScope',
    'commercial_revision', q.commercial_revision,
    'contracted_services', (SELECT jsonb_agg(jsonb_build_object(
        'code', l.service_code, 'review', l.review_status, 'requires_review', l.requires_pricing_review)
        ORDER BY l.service_code) FROM operations.operations_case_service_lines l WHERE l.case_id = c.id),
    'quoted_services', (SELECT jsonb_agg(DISTINCT service->>'serviceCode')
        FROM jsonb_array_elements(CASE WHEN jsonb_typeof(q.snapshot_json->'services') = 'array'
            THEN q.snapshot_json->'services' ELSE '[]'::jsonb END) service),
    'quoted_cost_types', (SELECT jsonb_agg(DISTINCT cost->>'costDetailType')
        FROM jsonb_array_elements(CASE WHEN jsonb_typeof(q.snapshot_json->'costLines') = 'array'
            THEN q.snapshot_json->'costLines' ELSE '[]'::jsonb END) cost),
    'physical_legs', (SELECT count(*) FROM operations.operations_itinerary_legs i
        WHERE i.case_id = c.id AND i.status <> 'CANCELLED'),
    'stages', (SELECT jsonb_agg(jsonb_build_object(
        'department', s.department_code, 'status', s.status, 'sequence', s.sequence, 'kind', s.kind,
        'stage', s.id, 'team', s.team_id, 'start', s.started_at_utc,
        'departure', o.actual_departure_at_utc, 'departureEvent', o.departure_event_id) ORDER BY s.sequence NULLS LAST)
        FROM operations.operations_case_stages s LEFT JOIN operations.operations_origin_progress o ON o.case_stage_id = s.id
        WHERE s.case_id = c.id AND s.status NOT IN ('SUPERSEDED', 'SKIPPED')),
    'audit_actions', (SELECT jsonb_agg(jsonb_build_object('action', a.action_code, 'at', a.occurred_at_utc,
        'beforePol', coalesce(a.before_json#>>'{Opening,pol}', a.before_json->>'pol',
            CASE WHEN a.action_code = 'operations.origin.pol.corrected' THEN a.before_json->>'label' END),
        'afterPol', coalesce(a.after_json#>>'{Opening,pol}', a.after_json->>'pol',
            CASE WHEN a.action_code = 'operations.origin.pol.corrected' THEN a.after_json->>'label' END))
        ORDER BY a.occurred_at_utc) FROM operations.operations_case_audit_entries a WHERE a.case_id = c.id),
    'routing_state', r.state, 'persisted_plan', r.plan_json)
FROM operations.operations_cases c
LEFT JOIN operations.operations_routing_executions r ON r.case_id = c.id
LEFT JOIN LATERAL (
    SELECT snapshot_json, commercial_revision FROM operations.operations_accepted_quote_snapshots s
    WHERE s.case_id = c.id
    ORDER BY (s.accepted_option_id = c.source_quote_option_id) DESC NULLS LAST, s.commercial_revision DESC LIMIT 1
) q ON true
WHERE regexp_replace(upper(c.idtra), '[^A-Z0-9]', '', 'g') IN ('IDTRA13153', 'IDTRA99912877', 'IDTRA13088')
   OR (c.modality_code = 'FCL'
       AND concat_ws(' ', q.snapshot_json#>>'{route,polName}', c.opening_data_json->>'pol',
           c.opening_data_json#>>'{originDetails,pol}') ILIKE '%ningbo%'
       AND concat_ws(' ', q.snapshot_json#>>'{route,poeName}', c.opening_data_json->>'poe',
           c.opening_data_json#>>'{originDetails,poe}') ~* 'col[oó]n'
       AND concat_ws(' ', q.snapshot_json#>>'{route,podName}', c.opening_data_json->>'pod',
           c.opening_data_json#>>'{originDetails,pod}') ~* 'san jos[eé]')
ORDER BY c.idtra;

SELECT jsonb_build_object('regional_team_catalog', coalesce(jsonb_agg(
    jsonb_build_object('department', t.department_code, 'name', t.name, 'active', t.is_active)
    ORDER BY t.name), '[]'::jsonb))
FROM operations.operations_teams t
WHERE EXISTS (SELECT FROM operations.operations_cases c
    WHERE c.company_id = t.company_id AND c.idtra = 'IDTRA999.12877')
  AND (t.name ~* 'regional|centroam[eé]rica' OR t.department_code IN ('PANAMA', 'COSTA_RICA', 'DESTINO_HN'));

WITH release_audit AS (
    SELECT DISTINCT a.case_id, coalesce(a.after_json->>'Version', a.after_json->>'version') AS case_version
    FROM operations.operations_case_audit_entries a
    WHERE a.action_code = 'operations.routing.reconciled'
      AND a.occurred_at_utc BETWEEN '2027-01-01 03:03:57+00'::timestamptz AND '2027-01-01 03:06:10+00'::timestamptz
), message_counts AS (
    SELECT a.case_id, a.case_version, count(o.id) AS messages, count(o.processed_at) AS published
    FROM release_audit a
    LEFT JOIN operations.outbox_messages o ON o.event_name = 'operations.case.updated.v1'
        AND o.payload_json->>'caseId' = a.case_id::text AND o.payload_json->>'version' = a.case_version
    GROUP BY a.case_id, a.case_version
)
SELECT jsonb_build_object('routing_projection_outbox', jsonb_build_object(
    'audited', count(*), 'single_message', count(*) FILTER (WHERE messages = 1),
    'published', count(*) FILTER (WHERE messages = 1 AND published = 1),
    'missing', count(*) FILTER (WHERE messages = 0), 'duplicates', count(*) FILTER (WHERE messages > 1)))
FROM message_counts;

WITH release_audit AS (
    SELECT DISTINCT a.case_id, coalesce(a.after_json->>'Version', a.after_json->>'version') AS case_version
    FROM operations.operations_case_audit_entries a
    WHERE a.action_code = 'operations.routing.reconciled'
      AND a.occurred_at_utc BETWEEN '2027-01-01 04:59:03+00'::timestamptz AND '2027-01-01 05:01:30+00'::timestamptz
), messages AS (
    SELECT a.case_id, a.case_version, count(o.id) AS emitted, count(o.processed_at) AS published
    FROM release_audit a
    LEFT JOIN operations.outbox_messages o ON o.event_name = 'operations.case.updated.v1'
        AND o.payload_json->>'caseId' = a.case_id::text AND o.payload_json->>'version' = a.case_version
    GROUP BY a.case_id, a.case_version
)
SELECT jsonb_build_object('routing_projection_outbox_by_mode', jsonb_build_object(
    'events', count(*), 'cases', count(DISTINCT case_id),
    'published', count(*) FILTER (WHERE emitted = 1 AND published = 1),
    'missing', count(*) FILTER (WHERE emitted = 0),
    'duplicates', count(*) FILTER (WHERE emitted > 1))) FROM messages;

COMMIT;

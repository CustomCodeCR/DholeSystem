BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

WITH facts AS (
    SELECT c.id, c.aperture_type, c.status, c.opening_data_json AS opening,
           q.snapshot_json AS quote, r.plan_json AS plan, r.state AS routing_state,
           EXISTS (SELECT FROM operations.operations_itinerary_legs i
                   WHERE i.case_id = c.id AND i.status <> 'CANCELLED') AS physical_route
    FROM operations.operations_cases c
    LEFT JOIN operations.operations_routing_executions r ON r.case_id = c.id
    LEFT JOIN LATERAL (
        SELECT snapshot_json FROM operations.operations_accepted_quote_snapshots s
        WHERE s.case_id = c.id AND s.quote_id = c.source_quote_id AND s.accepted_option_id = c.source_quote_option_id
        ORDER BY s.commercial_revision DESC LIMIT 1
    ) q ON true
)
SELECT jsonb_build_object(
    'total', count(*),
    'aperture_type', (SELECT jsonb_object_agg(key, total) FROM
        (SELECT coalesce(aperture_type, '(null)') AS key, count(*) AS total FROM facts GROUP BY 1) s),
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
            WHERE l.case_id = facts.id AND l.pricing_service_id::text = s->>'serviceId'))),
    'commercial_scope_unversioned', count(*) FILTER (WHERE quote IS NOT NULL AND
        nullif(quote->'commercialRoutingScope'->>'schemaVersion', '') IS NULL),
    'without_physical_legs', count(*) FILTER (WHERE NOT physical_route),
    'automatic_pending_validation', count(*) FILTER (WHERE aperture_type = 'AUTOMATIC' AND status = 'PENDING_VALIDATION'),
    'automatic_missing_snapshot', count(*) FILTER (WHERE aperture_type = 'AUTOMATIC' AND quote IS NULL)
) FROM facts;

SELECT jsonb_build_object('idtra', c.idtra, 'status', c.status, 'case_version', c.version,
    'aperture_type', c.aperture_type,
    'opening_route', (SELECT jsonb_object_agg(key, value) FROM jsonb_each(c.opening_data_json)
        WHERE key ~* '^(pol|poe|pod|hub|incoterm|shipmentType)(catalog)?(id|name|label|code)?$'),
    'accepted_quote_route', q.snapshot_json->'route', 'accepted_incoterm', q.snapshot_json->>'incoterm',
    'accepted_scope', q.snapshot_json->'commercialRoutingScope',
    'commercial_revision', q.commercial_revision,
    'physical_legs', (SELECT count(*) FROM operations.operations_itinerary_legs i
        WHERE i.case_id = c.id AND i.status <> 'CANCELLED'),
    'stages', (SELECT jsonb_agg(jsonb_build_object(
        'department', s.department_code, 'status', s.status, 'sequence', s.sequence, 'kind', s.kind,
        'stage', s.id, 'team', s.team_id, 'start', s.started_at_utc,
        'departure', o.actual_departure_at_utc, 'departureEvent', o.departure_event_id) ORDER BY s.sequence NULLS LAST)
        FROM operations.operations_case_stages s LEFT JOIN operations.operations_origin_progress o ON o.case_stage_id = s.id
        WHERE s.case_id = c.id AND s.status NOT IN ('SUPERSEDED', 'SKIPPED')),
    'audit_actions', (SELECT jsonb_agg(jsonb_build_object('action', a.action_code, 'at', a.occurred_at_utc,
        'beforePol', coalesce(a.before_json#>>'{Opening,pol}', a.before_json->>'pol'),
        'afterPol', coalesce(a.after_json#>>'{Opening,pol}', a.after_json->>'pol'))
        ORDER BY a.occurred_at_utc) FROM operations.operations_case_audit_entries a WHERE a.case_id = c.id),
    'routing_state', r.state, 'persisted_plan', r.plan_json)
FROM operations.operations_cases c
LEFT JOIN operations.operations_routing_executions r ON r.case_id = c.id
LEFT JOIN LATERAL (
    SELECT snapshot_json, commercial_revision FROM operations.operations_accepted_quote_snapshots s
    WHERE s.case_id = c.id
    ORDER BY (s.accepted_option_id = c.source_quote_option_id) DESC NULLS LAST, s.commercial_revision DESC LIMIT 1
) q ON true
WHERE regexp_replace(upper(c.idtra), '[^A-Z0-9]', '', 'g') IN ('IDTRA13153', 'IDTRA99912877')
   OR (upper(coalesce(q.snapshot_json->>'incoterm', c.opening_data_json->>'incoterm')) = 'CIF'
       AND coalesce(q.snapshot_json#>>'{route,polName}', c.opening_data_json->>'pol') ILIKE '%ningbo%'
       AND coalesce(q.snapshot_json#>>'{route,poeName}', c.opening_data_json->>'poe') ~* 'col[oó]n'
       AND coalesce(q.snapshot_json#>>'{route,podName}', c.opening_data_json->>'pod') ~* 'san jos[eé]')
ORDER BY c.idtra;

COMMIT;

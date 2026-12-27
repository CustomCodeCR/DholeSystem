BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '20s';

DO $$
DECLARE
    target_id constant uuid := 'edb8ea1b-0833-45f0-9355-ff3bacca418b';
    option_id constant uuid := '563dc8e1-e2a1-4357-8b8b-623b9216d840';
    reason constant text := 'Distribución confirmada por Maurice para QUO-00000-000660, revisión 1, exclusivamente a IDTRA12971.';
    target operations.operations_cases%ROWTYPE;
    linked_ids uuid[];
    line_ids uuid[];
    line_id uuid;
    assigned integer;
BEGIN
    PERFORM pg_advisory_xact_lock(hashtextextended('accepted-quote:' || replace(option_id::text, '-', ''), 0));
    PERFORM pg_advisory_xact_lock(hashtextextended('accepted-quote-option:' || replace(option_id::text, '-', ''), 0));
    PERFORM pg_advisory_xact_lock(hashtextextended('operations-collaboration:' || replace(target_id::text, '-', ''), 0));
    PERFORM pg_advisory_xact_lock(hashtextextended('operations-quote-discrepancy:' || replace(target_id::text, '-', ''), 0));
    SELECT * INTO STRICT target FROM operations.operations_cases WHERE id = target_id FOR UPDATE;
    IF target.idtra <> 'IDTRA12971' OR target.source_quote_id IS DISTINCT FROM option_id
        OR target.source_quote_option_id IS DISTINCT FROM option_id OR target.status IN ('CANCELLED', 'COMPLETED') THEN
        RAISE EXCEPTION 'El expediente cambió desde la confirmación comercial';
    END IF;

    SELECT array_agg(c.id ORDER BY c.id = target_id) INTO linked_ids
    FROM operations.operations_cases c
    JOIN operations.operations_case_quote_links l ON l.case_id = c.id
    WHERE c.source_quote_id = option_id AND c.source_quote_option_id = option_id
        AND c.company_id = target.company_id AND c.account_id = target.account_id
        AND l.quote_id = option_id AND l.quote_option_id = option_id
        AND l.quote_number = 'QUO-00000-000660' AND l.is_primary AND l.status = 'ACCEPTED';
    IF cardinality(linked_ids) IS DISTINCT FROM 2 OR linked_ids[2] IS DISTINCT FROM target_id
        OR NOT EXISTS (SELECT 1 FROM operations.operations_cases WHERE id = linked_ids[1] AND idtra = 'IDTRA999.12660')
        OR EXISTS (SELECT 1 FROM operations.operations_quote_discrepancy_reviews
            WHERE case_id = ANY(linked_ids) AND reconciled_snapshot_json IS NOT NULL) THEN
        RAISE EXCEPTION 'Cambió el vínculo o la referencia comercial de la QUO';
    END IF;

    SELECT array_agg((line->>'rateDetailId')::uuid ORDER BY (line->>'rateDetailId')::uuid)
    INTO line_ids
    FROM operations.operations_accepted_quote_snapshots s
    CROSS JOIN LATERAL jsonb_array_elements(s.snapshot_json::jsonb->'costLines') AS items(line)
    WHERE s.case_id = target_id AND s.quote_id = option_id AND s.accepted_option_id = option_id AND s.commercial_revision = 1;
    IF line_ids IS NULL OR array_position(line_ids, NULL) IS NOT NULL
        OR cardinality(line_ids) <> (SELECT count(DISTINCT line_key) FROM unnest(line_ids) AS lines(line_key))
        OR line_ids IS DISTINCT FROM (
            SELECT array_agg((line->>'rateDetailId')::uuid ORDER BY (line->>'rateDetailId')::uuid)
            FROM operations.operations_accepted_quote_snapshots s
            CROSS JOIN LATERAL jsonb_array_elements(s.snapshot_json::jsonb->'costLines') AS items(line)
            WHERE s.case_id = linked_ids[1] AND s.quote_id = option_id AND s.accepted_option_id = option_id AND s.commercial_revision = 1
        ) THEN
        RAISE EXCEPTION 'Los identificadores comerciales cambiaron desde la confirmación';
    END IF;

    FOREACH line_id IN ARRAY line_ids LOOP
        PERFORM pg_advisory_xact_lock(hashtextextended(
            'operations-cost:' || replace(option_id::text, '-', '') || ':' || replace(line_id::text, '-', ''), 0));
    END LOOP;

    IF EXISTS (SELECT 1 FROM operations.operations_case_audit_entries
        WHERE case_id <> target_id AND action_code = 'operations.cost.idtra-assigned'
            AND after_json->>'QuoteOptionId' = option_id::text
            AND (after_json->>'LineId')::uuid = ANY(line_ids))
        OR EXISTS (SELECT 1 FROM operations.operations_cost_checks k
            JOIN operations.operations_accepted_quote_snapshots s ON s.id = k.snapshot_id
            WHERE k.case_id <> target_id AND s.quote_id = option_id AND s.accepted_option_id = option_id
                AND lower(k.line_id) IN (SELECT line_key::text FROM unnest(line_ids) AS lines(line_key))) THEN
        RAISE EXCEPTION 'Existe una asignación o validación previa en otro expediente';
    END IF;

    WITH inserted AS (
        INSERT INTO operations.operations_case_audit_entries
            (id, event_id, case_id, action_code, after_json, occurred_at_utc)
        SELECT gen_random_uuid(), gen_random_uuid(), target_id, 'operations.cost.idtra-assigned',
            jsonb_build_object('QuoteId', option_id, 'QuoteOptionId', option_id, 'LineId', lines.line_key, 'Reason', reason), now()
        FROM unnest(line_ids) AS lines(line_key)
        WHERE NOT EXISTS (
            SELECT 1 FROM operations.operations_case_audit_entries a
            WHERE a.case_id = target_id AND a.action_code = 'operations.cost.idtra-assigned'
                AND a.after_json->>'QuoteOptionId' = option_id::text AND (a.after_json->>'LineId')::uuid = lines.line_key)
        RETURNING event_id, action_code, after_json
    )
    INSERT INTO operations.outbox_messages
        (id, event_id, event_name, event_type, source_service, correlation_id, payload_json, created_at, retry_count, status)
    SELECT gen_random_uuid(), gen_random_uuid(), 'audit.event.registered', 'audit.event.registered', 'DholeOperationsService',
        event_id::text, jsonb_build_object('eventId', event_id, 'correlationId', event_id,
            'sourceService', 'DholeOperationsService', 'entityType', 'OperationsCase', 'entityId', target_id,
            'action', action_code, 'eventType', 'operations.audit.v1', 'occurredAt', now(), 'afterJson', after_json::text),
        now(), 0, 'Pending'
    FROM inserted;
    GET DIAGNOSTICS assigned = ROW_COUNT;

    IF assigned > 0 THEN
        UPDATE operations.operations_cases SET version = version + 1, updated_at_utc = now()
        WHERE id = target_id RETURNING version INTO target.version;
        INSERT INTO operations.outbox_messages
            (id, event_id, event_name, event_type, source_service, payload_json, created_at, retry_count, status)
        SELECT gen_random_uuid(), gen_random_uuid(), 'operations.case.updated.v1', 'operations.case.updated.v1',
            'DholeOperationsService', jsonb_build_object('caseId', id, 'costOnly', true,
                'version', CASE WHEN id = target_id THEN target.version ELSE NULL END), now(), 0, 'Pending'
        FROM unnest(linked_ids) AS id;
    END IF;
    RAISE NOTICE 'Rubros verificados: %. Asignaciones nuevas: %.', cardinality(line_ids), assigned;
END $$;

COMMIT;

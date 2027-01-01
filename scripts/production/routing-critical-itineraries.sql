WITH verified_route AS (
    SELECT c.id, c.opening_data_json->>'polCatalogId' AS pol,
           c.opening_data_json->>'poeCatalogId' AS poe,
           manual.opening_data_json->>'podCatalogId' AS hub,
           c.opening_data_json->>'podCatalogId' AS pod,
           r.plan_json#>>'{Segments,0,Id}' AS main_leg
    FROM operations.operations_cases c
    JOIN operations.operations_routing_executions r ON r.case_id = c.id
    JOIN operations.operations_cases manual ON manual.idtra = 'IDTRA13153' AND manual.company_id = c.company_id
    WHERE c.idtra = 'IDTRA999.12877'
      AND c.opening_data_json->>'incotermName' = 'FOB' AND c.modality_code = 'LCL'
      AND c.opening_data_json->>'pol' ILIKE 'Shanghai%'
      AND c.opening_data_json->>'poe' ILIKE 'Balboa%'
      AND c.opening_data_json->>'pod' ILIKE 'San Pedro Sula%'
      AND manual.opening_data_json->>'pod' ILIKE 'San Jos%'
      AND r.plan_json->'Input' = 'null'::jsonb
      AND jsonb_array_length(r.plan_json->'Segments') = 1
      AND r.plan_json#>>'{Segments,0,Transport}' = 'MARITIME'
      AND r.plan_json#>>'{Segments,0,FromLocationId}' = c.opening_data_json->>'polCatalogId'
      AND r.plan_json#>>'{Segments,0,ToLocationId}' = c.opening_data_json->>'poeCatalogId'
      AND EXISTS (SELECT FROM operations.operations_case_audit_entries a
          WHERE a.case_id = c.id AND a.action_code = 'operations.origin.pol.corrected'
            AND a.after_json->>'id' = c.opening_data_json->>'polCatalogId')
), verified_legs AS (
    SELECT id, jsonb_agg(jsonb_build_object('id', leg_id, 'fromLocationId', start_point, 'toLocationId', end_point,
                                         'transport', transport, 'shipment', shipment, 'destinationKind', destination)
                        ORDER BY sequence) AS legs
    FROM verified_route
    CROSS JOIN LATERAL (VALUES
        (1, main_leg, pol, poe, 'MARITIME', 'LCL', 'NONE'),
        (2, encode(substring(sha256(convert_to(concat(id, ':', poe, ':', hub), 'UTF8')) FOR 16), 'hex')::uuid::text,
         poe, hub, 'ROAD', 'LTL', 'NONE'),
        (3, encode(substring(sha256(convert_to(concat(id, ':', hub, ':', pod), 'UTF8')) FOR 16), 'hex')::uuid::text,
         hub, pod, 'ROAD', 'LTL', 'FINAL')
    ) AS ordered(sequence, leg_id, start_point, end_point, transport, shipment, destination)
    WHERE pol IS NOT NULL AND poe IS NOT NULL AND hub IS NOT NULL AND pod IS NOT NULL AND main_leg IS NOT NULL
    GROUP BY id
)
SELECT coalesce(jsonb_object_agg(id, jsonb_build_object('legs', legs)), '{}'::jsonb) FROM verified_legs;

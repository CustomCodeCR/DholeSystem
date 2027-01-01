BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;

WITH tables AS (
    SELECT c.oid, c.relname
    FROM pg_class c
    WHERE c.relnamespace = 'operations'::regnamespace AND c.relkind IN ('r', 'p')
      AND (c.relname ~ '(case|routing|stage|itinerary|checklist|projection|outbox|quote)' OR EXISTS (
          SELECT FROM pg_constraint f
          WHERE f.conrelid = c.oid AND f.contype = 'f' AND f.confrelid IN (
              'operations.operations_cases'::regclass, 'operations.operations_case_stages'::regclass)
      ))
)
SELECT jsonb_object_agg(t.relname, jsonb_build_object(
    'columns', (SELECT jsonb_object_agg(a.attname, jsonb_build_object('type', format_type(a.atttypid,a.atttypmod), 'required', a.attnotnull))
                FROM pg_attribute a WHERE a.attrelid=t.oid AND a.attnum>0 AND NOT a.attisdropped),
    'constraints', (SELECT jsonb_object_agg(c.conname, jsonb_build_object('definition', pg_get_constraintdef(c.oid), 'validated', c.convalidated))
                    FROM pg_constraint c WHERE c.conrelid=t.oid),
    'indexes', (SELECT jsonb_object_agg(c.relname, pg_get_indexdef(i.indexrelid))
                FROM pg_index i JOIN pg_class c ON c.oid=i.indexrelid WHERE i.indrelid=t.oid),
    'triggers', (SELECT jsonb_object_agg(g.tgname, pg_get_triggerdef(g.oid))
                 FROM pg_trigger g WHERE g.tgrelid=t.oid AND NOT g.tgisinternal)
))
FROM tables t;

COMMIT;

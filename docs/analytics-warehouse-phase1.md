# Analytics Warehouse — Phase 1, task 1

Status: partial candidate, not accepted. Operations case producer only. All seven phase-1 tasks remain open.

- Source owns company, case, account and version; only the fourteen contract fields are serialized. Event IDs are deterministic per company/case/version. No opening JSON, contact details or financial amounts.
- `Analytics__CaseSnapshotProducer__Enabled` is opt-in and must remain false/unset until owner write-path validation, Redis ACL, consumer integration and acceptance. `Redis__AnalyticsIngestion__StreamName` defaults to `dhole.analytics.ingestion.events`; never route to a user-facing stream.
- Tests added in Operations: contract/identity validation and PostgreSQL transaction rollback/version behavior. Execution pending.
- Next: verify all owner case mutation paths (including direct SQL and deletes), then implement owner-verified Pricing sale identity/version and the remaining source contracts. Do not infer missing company or sale versions from other services. Dedicated consumer group, ACK after durable commit, reclaim, retry and poison-event quarantine are task 2; historical backfill, incremental checkpoints, deletions, reconciliation and effective ACL are tasks 3–7.
- Candidate branches only; no production authorization, no develop or master merge. Existing manifest discrepancies remain unresolved.

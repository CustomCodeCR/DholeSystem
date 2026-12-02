# Analytics Warehouse — Phase 1, task 1

Status: partial candidate, not accepted. Operations case producer only. All seven phase-1 tasks remain open.

- Source owns company, case, account and version; only the fourteen contract fields are serialized. Event IDs are deterministic per company/case/version. No opening JSON, contact details or financial amounts.
- `Analytics__CaseSnapshotProducer__Enabled` is opt-in and must remain false/unset until owner write-path validation, Redis ACL, consumer integration and acceptance. `Redis__AnalyticsIngestion__StreamName` defaults to `dhole.analytics.ingestion.events`; never route to a user-facing stream.
- Tests added in Operations: contract/identity validation and PostgreSQL transaction rollback/version behavior. Execution pending.
- Next: verify all owner case mutation paths (including direct SQL and deletes), then implement owner-verified Pricing sale identity/version and the remaining source contracts. Do not infer missing company or sale versions from other services. Dedicated consumer group, ACK after durable commit, reclaim, retry and poison-event quarantine are task 2; historical backfill, incremental checkpoints, deletions, reconciliation and effective ACL are tasks 3–7.
- Candidate branches only; no production authorization, no develop or master merge. Existing manifest discrepancies remain unresolved.

## Pricing follow-up — 1.173.0

Pricing 1.36.0 emits internal dirty-record signals for tracked rate/cost changes in the existing transactional Outbox. `Analytics__ChangeProducer__Enabled` remains false/unset. The dedicated stream is shared with the candidate Operations producer. No tenant, amounts or synthetic aggregate versions are emitted; the signals must not be treated as financial facts. The authoritative company association, canonical alternative identity and monotonic financial revision remain unresolved. PR #428 is draft. Task 1 remains partial; tasks 2–7 not accepted.

## CRM follow-up — 1.174.0

CRM 1.48.0 migration adds row-level INSERT/UPDATE/DELETE triggers on 12 owner tables. No raw records or company inference. Capture is disabled by default; PostgreSQL session setting `dhole.analytics_crm_capture=on` is required, and the existing CRM realtime outbox publisher still requires its original release flags. The fixed destination is `dhole.analytics.ingestion.events`. Rollback removes triggers but retains committed outbox history. PR #211 is draft. Pricing candidate CI passed; CRM CI and staging pending. No activation authorized.

## Config/SRM follow-up — 1.175.0

SRM is owned by DholeConfigService, not a standalone service. Config 1.14.0 captures tracked catalog group/item changes (including suppliers), route, followup and route-audit changes using the existing transactional Outbox. Supplier bank records are excluded. `Analytics__ChangeProducer__Enabled` defaults to false; the default ingestion destination is `dhole.analytics.ingestion.events`. Bounded retries do not prove recovery or idempotent application. PR #54 is draft; direct SQL coverage, owner-side reads/ACL, consumer, CI and staging remain pending. Task 1 is partial.

## Consumer foundation — 1.176.0

Analytics 0.18.0 adds opt-in warehouse Redis consumer and durable change receipts. Operations and Pricing typed snapshots use existing projection stores; Pricing/CRM/Config dirty hints are queued for owner reconciliation, not published as business facts. ACK follows committed effect, invalid/conflicting entries stay pending, abandoned entries can be reclaimed. `Analytics__WarehouseIngestion__Enabled=false` by default. No end-to-end stream or authorization acceptance yet. Config 1.14.1 fixes MSTEST0037; new CI pending. Tasks 1 and 2 are partial.

## Dynamics follow-up — 1.177.0

Dynamics 1.6.0 adds a connection-level dirty hint only when a delta page inserts new sync_changes, in the same transaction as its checkpoint. It reuses the job outbox and protects pending rows from ordinary job purge. Analytics 0.19.0 accepts only the sync-connection hint; actual business data must come through owner-authorized connection/entity feeds. Both analytics and existing realtime flags are required. PR #37 is draft. Prior Analytics 0.18.0 and Config 1.14.1 CI passed; current CI and staging pending. No merge or deployment.

## Scope correction — 1.185.1

DHOLE has 15 existing logical source modules in this Analytics scope (SRM owned by Config). There is no standalone Finance module, and no new accounting ledger or independent Finance service is required. CRM credit and contract datasets remain CRM-owned, and Pricing commercial amounts remain Pricing-owned. Dynamics coverage is limited to existing owner-authorized business data; no accounting facts may be inferred. This scope correction does not mark warehouse tasks complete or waive CI, permissions, or staging validation.

## CI remediation — 1.185.2

Analytics 0.25.0 passed CI runs 46929649956, 46929650092 and 46928418739. CRM, Operations and Web fixes are candidate-only pending new CI. No warehouse acceptance or deployment is implied.

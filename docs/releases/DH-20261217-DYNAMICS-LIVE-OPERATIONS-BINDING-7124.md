# Dynamics live Operations binding — candidate 7.12.4 (DO NOT MERGE)

## Reconciliation
The prior 7.12.3 Dynamics candidate is superseded because the CRM/Pricing Inbox hotfix already occupies 7.12.3 on both branches. The same functional changes are merged with that baseline and new PATCH versions; previous validation evidence is not proof of the new candidate.

## Verified static findings
- Pricing `SearchEligibleRatesAsync` at develop c7b486f used only `ConfirmedOperationsIdtras`; the UI claimed confirmation without a live Operations request.
- The delivery worker used the same projection immediately before the external POST. An outbox row is not proof that Pricing consumed its event.
- Operations historical replay selected only missing outbox correlation rows; a lost/already emitted event could leave a stale projection indefinitely.
- Pricing payload builder and Dynamics Connector already normalize the new and historical IDTRA forms; the connector's template orchestrator applies the existing normalizer. Do not rename cases.
- These are source-code observations, not evidence of the exact production failure of QUO-00000-000950.

## Candidate behavior and rollout dependency
Operations resolves persisted primary accepted links under the option advisory lock, verifies client/account and unambiguous company, and refuses pending/inconsistent bindings. It can re-emit an ordered snapshot via existing Outbox with auto-enqueue disabled; no Operations case is created. Pricing verifies live links for search, enqueue, validation, retry and immediately before sending. The bounded background sweep requests reconciliations; no Dynamics post is initiated by the sweep. Existing job IDs/ledger guards remain in use.

Provision a **distinct random secret of at least 32 characters** as `DHOLE_PRICING_OPERATIONS_BINDING_KEY` in the staging deployment environment; inject only into the designated Pricing and Operations APIs. Do not reuse the generic ecosystem secret. No secret belongs in Git. The dedicated internal endpoint must not be exposed by Gateway. Missing or invalid credentials fail closed. Roll out Operations before Pricing. Validate the route and authorization from the staging service network; do not promote if unavailable.

## Required evidence before release
1. Read-only Pricing lookup for QUO-00000-000950: confirm permanent RateId, client account, revision, historical reference and confirmed projection.
2. Read-only Operations lookup by the same UUID/account: verify primary accepted case link and source option, case ID and exact stored IDTRA13073. Distinguish missing, pending, inconsistent and service authorization failures; collect correlation IDs for event and worker.
3. Reconcile via the candidate, observe fresh outbox event and Pricing inbox application. Verify unchanged case count and IDs.
4. With an authorized staging Dynamics connection, examine the anonymized actual payload and exact normalized lookup IDTRA999.13073; verify actual header and total line once, and the same ledger identity on repeat. Do not use production Dynamics credentials.
5. Audit all 37 reported jobs, including revision, ledger status and pre-write proof. Preserve ambiguous, partial and completed jobs; verify remote state before any resend. Record actual counts rather than assuming 37 recoverable.
6. Run .NET unit/integration/E2E suites; Web typecheck, lint, responsive/visual, reconnect and version gates; verify both new and existing quote links and multi-case/replace/unlink. Determine whether legacy links require a verified source-option repair.
7. Validate deployed component SHAs separately from branch metadata; only after staging evidence may master PRs be prepared. No production authorization.

## Limits
No staging/production Database, Redis or Dynamics connection was accessible from the development environment. .NET SDK unavailable; Web dependency installation failed offline, so only focused Node tests and SemVer checks executed. Historical ledger-only routes intentionally retain their revision-specific evidence. No live job classified, replayed or sent. This is a coordinated incomplete draft, not a deployable fix.

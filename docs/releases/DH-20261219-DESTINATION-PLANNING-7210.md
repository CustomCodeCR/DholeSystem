# Destination planning 7.21.0

Reference: 5b84aa23-ff35-43b5-9f86-de1a264302a7.

- Operations creates the final WAITING_ARRIVAL stage and applicable checklist during case creation.
- Preview and execution use the same scope policy. Explicit contracted transfer legs remain independently scoped. No port call alone activates a stage.
- Team selection uses the existing tenant assignment rules; ambiguous pools stay unassigned. No operator is allocated before the normal handoff.
- Historical reconciliation defaults to diagnostic-only. In staging, set `OPERATIONS_DESTINATION_RECOVERY_CASE_ID=5b84aa23-ff35-43b5-9f86-de1a264302a7` and `OPERATIONS_DESTINATION_RECOVERY_APPLY=false` for the Operations workers. Inspect the destination recovery log. Only after verifying the diagnostic, set APPLY=true and repeat; the subsequent scan should return zero missing rows. Remove the case filter only after verifying staging and approved rollout.
- No schema migration. Do not delete planned rows when rolling back. Disable APPLY and revert coordinated Operations and Web application versions.
- Auth and Gateway retain their current versions: no new permissions or routes were introduced.
- Actual authenticated case verification remains pending until staging deployment.

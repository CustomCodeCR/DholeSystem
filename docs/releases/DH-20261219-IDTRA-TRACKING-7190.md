# IDTRA tracking — 7.19.0 candidate

- Web 7.19.0; Operations 1.19.0; System 7.19.0.
- The existing USA team is part of Origin. USA navigation reuses the authorized Origin workspace for US cases, with the same IDTRA value and no separate routing stage.
- The nullable case column is the authoritative value; existing opening-data tracking is synchronized in the same transaction for compatibility with older APIs and existing evidence. Legacy nested tracking takes precedence during migration.
- PUT /api/operations/cases/{id}/collaboration/tracking-number is permission checked, versioned, audited, transactional and manually invoked. Empty value removes the number. Existing Origin planning clients continue to synchronize their historical tracking field.
- No new mandatory tracking rule; the existing FTL departure fact now requires the loading date, not a tracking number. Existing USA PRO/BOL/tracking evidence continues to work.
- Migration is additive and retains history; do not drop the new columns on application rollback.

## Staging acceptance gate

1. Confirm the previous 7.18.1 release (including Auth 3.55.2) is validated before promotion to master.
2. Apply migrations in staging and validate legacy nested/root tracking preservation; test an existing expedition without tracking.
3. Use disposable cases in all five modalities. In each applicable US case save a value like `0000-#A/9` from Origin and from USA, reload and verify both views plus Summary, Transit and Destination. Delete and confirm null.
4. Verify unauthorized roles cannot write through REST; isolated companies cannot read. Assigned Origin and USA operators, supervisors, heads and SuperAdmin must pass according to existing stage and company access.
5. Verify concurrent edits (HTTP 409), audit actor/time/old/new values, realtime on two sessions, reconnect, no changes to routing or teams and no requests while typing.
6. Validate existing checklists (including FTL departure without tracking and USA alternative evidence), standard Glass appearance/light/dark and configurable blur.
7. Full CI and staged migration/stack health must pass before promotion; no actual customer case is modified for QA.

Rollback: revert application release in coordinated service order while retaining the compatible database columns and existing audit history. Verify the previous release can still read its opening-data reference.

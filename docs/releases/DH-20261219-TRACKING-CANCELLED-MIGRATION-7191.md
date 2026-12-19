# DH-20261219-TRACKING-CANCELLED-MIGRATION-7191

Production 7.19.0 failed on cancelled-case backfill. Rollback of application images (not Git history) requested. The corrected migration holds an exclusive table lock and temporarily disables only the named cancellation trigger in the same SQL transaction; guard is re-enabled prior to commit. No operational fields or status are changed, and previously applied tracking migration is not rerun. Regression test requires disposable PostgreSQL with a cancelled historical case.

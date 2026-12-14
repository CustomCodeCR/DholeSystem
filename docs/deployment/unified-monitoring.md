# Unified service monitoring

The observer runs on the existing deployment runner host, independently of browser and Gateway. It inspects the expected worker inventory via Docker CLI (no Docker socket in Gateway), probes APIs and public pages, stores incidents/outbox atomically and publishes to the existing Notifications stream with stable idempotency keys.

Worker process-only evidence does not prove queue pump or dependency health. Courier also has its functional readiness endpoint. Workers with native Docker healthchecks use those checks.

Gateway reads a sanitized, environment-bound, freshness-checked snapshot from a read-only bind mount. The monitoring scope is required. No protected environment values, recipients or Docker credentials are returned.

Users with monitoring access may subscribe to their own system alerts. Configured email and system recipients may be provided in protected environment files: DHOLE_MONITOR_ALERT_USER_IDS (comma-separated Auth user UUIDs), DHOLE_MONITOR_ALERT_EMAILS (comma-separated approved addresses). No recipients are hardcoded.

The observer uses a persistent systemd user manager if available, otherwise the existing active crond service. Different runner accounts share only a dedicated /opt/dhole/monitoring environment directory owned by the existing Docker group. Shared locking and minimum sampling intervals prevent duplicates. Deployment fails if scheduling, Redis or fresh snapshot cannot be verified. DHOLE_MONITOR_REDIS_CONTAINER can override the environment's Redis container name; its network must match. ERP and API/worker checks remain environment-specific. Galago and Pangolin are production-only public sites, explicitly monitored from staging using anonymous read-only HTTPS requests.

Two consecutive failures create an incident, two successes recover it; unknown does not resolve a pending incident. Failed publications remain queued; delivery depends on Redis/Notifications availability. Full host loss requires a monitor outside that host.

Pangolin uses https://logisticacastrofallas.com and Galago uses https://courier.logisticacastrofallas.com. Both are production-only public sites. The existing production F10 gate must be satisfied before observer installation; an unavailable observer is not evidence that its workers are stopped or healthy.

The staging overlay and observer explicitly use these two public origins; this does not route staging business traffic or credentials into production. Production overrides remain configurable.

### Independent observer deployment

The observer-only workflow validates the existing observer and historical F10 guard, runs the same code in staging, and requires an identical successful staging revision before production. It uses the existing host deployment lock, verifies the Gateway read-only mount, installs only the dedicated host monitor, and requires two fresh snapshots through the actual Gateway container plus Redis subscription access. No service restarts, Compose changes, database operations, or F10 approval changes are performed. The general infrastructure deployment still requires the historical F10 preflight. Alert delivery is not inferred from subscription access; actual recipients must be configured. No separate observer application or port is necessary.

The promotion gate reads the explicit staging run ID and SHA from the release manifest, verifies the exact run and successful staging job using direct GitHub Actions endpoints, and compares observer files and modes. This is required on a master PR as well as before production installation; the workflow never relies on search indexing or bypasses F10.

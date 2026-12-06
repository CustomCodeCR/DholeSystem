# Integrations environment candidate

Not included in existing deployment workflows. Do not start this overlay before CI, migrations, staging authorization and realtime gates. No gateway routes enabled yet.

Production source /opt/dhole/.env:
```dotenv
INTEGRATIONS_DB=dhole_webhooks
INTEGRATIONS_HTTP_URL=http://integrations-api:8080
INTEGRATIONS_WEBHOOKS_ENABLED=false
INTEGRATIONS_WEBHOOKS_ISSUER=DholeAuthService
INTEGRATIONS_WEBHOOKS_AUDIENCE=DholeWebhooks
INTEGRATIONS_WEBHOOKS_SIGNING_KEY_BASE64=
```

Staging source /opt/dhole/.env.staging must also use INTEGRATIONS_DB=dhole_webhooks, with a separately generated key and its own PostgreSQL instance, Redis, Docker network and persistent volumes. The database name is identical in both environments; the instances are distinct. The staging preflight checks exact Docker project, DNS, network and volume identities; it rejects conflicting aliases and every noncanonical database name. Both Compose services explicitly use Database=dhole_webhooks. Generate each secret locally with `openssl rand -base64 48` (single line). Never reuse the employee JWT signing secret. Keep existing THIRDPARTY_DB=dhole_integrations untouched.

The overlay explicitly maps the integration database, existing Postgres and Redis parameters, and independent webhook options. INTEGRATIONS_HTTP_URL is reserved for future Gateway routing, not consumed by the API. Database creation and sql/001_initial.sql must be applied by an authorized migration operator against the correct isolated database; no auto DDL. The existing Postgres user/password convention is used for initial candidate configuration; provision a least-privilege integration role before production. No env_file passes unrelated secrets into the new containers.

For configuration inspection, use docker compose --env-file <correct-runtime-copy> -f deploy/docker-compose.integrations.yml --profile integrations config --quiet (no output of secrets). Images are built locally in CI, not published or deployed. Never run this with a production env to start services until release gates pass.

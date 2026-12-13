# Independent environment recovery credentials — batch 74

This candidate replaces the generic shared internal service key for two recovery endpoints. No actual secret values belong in Git.

| Environment variable | Consumer and receiver |
| --- | --- |
| `Storage__Internal__EnvironmentReseedKey` | Auth and Storage |
| `DataExtraction__Internal__EnvironmentReseedKey` | Auth and DataExtraction |

Use two independently generated high-entropy printable secrets (at least 32 characters), different from all existing internal, upload and download secrets, and distinct for staging and production. Inject the exact same value into each listed pair of services via the deployment secret mechanism. Do not assign these capabilities to user roles. The endpoints deny missing, incorrect or duplicate headers, shared legacy header and mixed bearer identity. Existing Auth superuser scope and confirmation remain mandatory.

Coordinate the three candidate services together; check HTTPS or secured private transport, ensure internal routes are not exposed by public proxy, and test authorization/revocation without invoking reseed against production. Validate recovery on a disposable staging database with backups and confirm expected provider/email restoration. The local Auth preflight is not a distributed transaction: an unavailable or misconfigured remote service can still leave a partial recovery. Provisioning and real deployment configuration are pending. Do not promote or execute production recovery without explicit authorization.

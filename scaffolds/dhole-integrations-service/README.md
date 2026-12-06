# DholeIntegrationsService — draft foundation

This isolated scaffold is not a deployed service. No routes, credentials, public ingress, production workflows or existing Agent automations are changed. Move it into the dedicated repository once provisioned. Build on the official F8 scaffold, not a second design system.

## First product and boundaries
Maersk Ocean Booking Status Webhook (DCSA); the provider portal requires separate staging/production callback URL and OAuth 2.0 or HMAC configuration. Client credentials are issued by Dhole for incoming calls, not Maersk API consumer keys. Actual signature headers, signing input, response/handshake contract and delivery identifiers require the official subscription specification and a real staging connectivity test. Do not guess these from a generic HMAC implementation. Maersk customer-code provisioning limits which events can be received (https://developer.maersk.com/support/faqs).

## Implemented candidate
- Bounded raw JSON acceptance behind a trusted subscription identity; disabled and wrong subscription rejected.
- SHA-256 raw payload fingerprint, trusted adapter delivery ID when available, per-subscription deduplication, conflict detection.
- Constant-time HMAC-SHA256 primitive (not a provider authentication implementation).
- PostgreSQL candidate schema with unique receipt key, transactional receipt/outbox insert, consumer inbox and retry/dead-letter metadata.
- Dependency-free .NET 10 smoke test harness (synthetic payload, not Maersk evidence).

## Proposed public contract (not enabled)
POST /api/auth/oauth/token — OAuth client_credentials, integration-specific audience and scope; isolated principals, short token lifetime and revocation policy. Separate secrets and data by environment; hash OAuth secrets, encrypt HMAC keys with managed key outside DB. No anonymous delivery routes.
POST /api/webhooks/{provider}/{product} — authenticate per subscription and product before reading bounded raw bytes, reject invalid JSON/signature, acknowledge only after durable receipt/outbox commit. Exact success and error codes must match provider contract.
Admin routes under /api/integrations/webhooks — list paginated, create disabled, rotate/revoke, connectivity test without touching IDTRA, event history, reprocess with explicit scope. Never expose raw secrets; raw bodies restricted and retention controlled.
- staging: https://dhole-api.customcodecr.com
- production: https://api.logisticacastrofallas.com

## Realtime and Operations requirements before merge
Use Redis Streams and the existing envelope/routing/realtime manifest conventions. Publish only receipt/event identifiers and authorized safe metadata, never raw body or secrets. Worker must retry with bounded backoff, reclaim abandoned deliveries and dead-letter; consumers acknowledge only after commit and deduplicate per consumer/event. Map provider-specific events to canonical booking/shipment events (DCSA where applicable); no synthetic booking state mapping. Match tenant/company + provider + reference to exactly one IDTRA; unmatched or ambiguous events remain pending. Apply version/order checks; never regress state on stale messages. Operations owns writes; notifications and AuditLogs consume safe metadata. SignalR invalidates authorized paginated REST snapshots and reconciles after reconnect. Extend existing Web integrations view using DH components, with staging and production visible separately, i18n/responsive/light/dark.

## Validation
Run: dotnet run --project tests/Dhole.Integrations.Core.SmokeTests
Still required: PostgreSQL concurrent duplicate/rollback tests, production-grade repository and worker, official provider authentication contract, Auth/Gateway/Web/Operations integration, authorization scopes, F8 realtime evidence, CI required checks, staging connectivity from Maersk portal and same-release promotion. No merge or activation before these pass.

# Operations: functional parity with legacy Dynamics workspace

Reference: screenshots supplied 2026-12-14; DHOLE Origin is the visual and interaction baseline, not the Dynamics layout. This is an inventory of business capabilities, not a regulatory determination or an instruction to duplicate legacy data.

## Ownership and presentation

- One canonical IDTRA, route, parties (CRM), cargo, equipment and quote linkage. All authorized areas can consult the appropriate projections; changes to canonical facts remain with their authorized owning team and are audited.
- Use existing DhCard, DhInput, DhSelect, DhMultiSelect, DhDataTable, DhButton and shared checklist. Same read/edit layout as Origin, responsive light/dark. No second independent form or duplicated fields by numbered equipment slot.
- Distinguish real date/time from estimates and document issuance dates; use DH date/datetime controls. Persist structured facts, not UI-only text.
- Document references point to existing protected Storage-backed document/version records. Approved evidence is scoped to the relevant case/stage/type, not guessed from a filename.
- Retain scope, country, assigned-stage ACLs and concurrency. Completion gates remain unchanged unless explicitly reviewed. No new blanket write permission.

## Cross-tab and cross-service canonical field contract

Verified implementation anchors: OperationsOriginDetails.ReadShared/ProjectDetails/PreserveSharedFields and OperationsDestinationCommonPolicy.Scopes; DholeWeb originOperationalFields canonicalCaseKeys; SrmApi uses /api/config/srm and CRM uses /api/crm. The following contract defines required acceptance, not a claim that all integrations already satisfy it.

| Repeated field or aggregate | Authoritative owner | Consumers and edit behavior |
|---|---|---|
| Client, shipper, consignee, notify, BL recipient, contacts, legal identification and addresses | CRM for master data; Operations for role assignments and shipment-specific address selection | All tabs and document generation read the same party IDs; edit master in CRM, shipment assignment in the authorized operational area. Issued document snapshots remain immutable. |
| POL, POE, POD, country, terminal, Incoterm, shipment/transport type, currency, equipment type | Config for catalogs; Operations for live case choices; Pricing for original accepted quote choices | Use catalog identifiers, labels as display projections, never a name as an identity. Changes with commercial impact require existing Pricing review. |
| Naviera, airline, agent, customs agency, warehouse and transport provider | Config/SRM for supplier master and catalog references; Operations for provider assignment by leg/service; Pricing for negotiated offer | Reuse existing catalogs and SRM (/api/config/srm); no new supplier store. One provider can have different roles/legs. |
| QUO, tariffs, agreed costs/sales, negotiated days, services, currency and approvals | Pricing for commercial truth; Operations for accepted immutable snapshot, execution and discrepancies | Never overwrite accepted quotation from operational edits. Record actual costs/extra charges separately with currency, service and provider references; preserve scope on cost disclosure. |
| IDTRA, GCF, booking, PO, invoice, HBL/MBL/HAWB/MAWB, waybill references | Operations case / consolidation / applicable leg or document identity; Storage for file bytes | Reuse existing canonical shared keys (bookingNumber, clientPoReference, invoiceReference, hblNumber, mblNumber, hawb, mawb, etc.). Confirm distinct internal/carrier booking and actual separate documents before introducing new keys. GCF belongs to existing consolidation hierarchy. |
| Container/furgon, expected seal, package count, weight, volume, description, IMO | Operations shared cargo and equipmentUnits; quoted values remain in Pricing snapshot | Use unit identities and structured measurement rows. Origin records actuals; destination records observed seal, receipt discrepancies or damage as independent events, without overwriting departure evidence. Totals and conversions derived from canonical measurements. |
| ETD/ETA, vessel/voyage/flight, planned and real departure/arrival | Operations itinerary/leg and tracking; Integrations supplies carrier events, not unrestricted writes | Origin planning, Transit tracking and Destination receipt use the same applicable leg and timestamps; distinguish initial planned, revised estimated and actual values. Historical actuals are not rewritten by carrier estimates. |
| DMC, TI, DUCA, DUA, release certificate number/date and supporting document | Operations country/leg-specific execution; protected document registry for evidence | Documentation and country tabs reference the same record for the same declaration; separate entry, transfer and exit events, different countries or legal documents remain separate. |
| Files, approval, draft/final, document issue and delivery | Storage for content/metadata; Operations document registry for associations, business approval and version; Reports for generation | No duplicated binary upload or independent status flag; generated document uses canonical facts and records exact version/snapshot. |
| Stage, assigned team, responsible user, checklist, operational state and notifications | Operations workflow, Auth for identity/scopes, Notifications for delivery, AuditLogs for trace | State transitions and checklist completion come from authorized commands and facts, not independently editable copies. Distinguish customer-visible status from private notes. |
| Analytics and dashboards | Analytics read models | Consume events and reconstruct derived metrics, never serve as an operational write source. |

### Shared write and synchronization acceptance

- Reuse existing owner endpoints, typed identifiers, canonical shared key mapping and DH components; do not expose arbitrary JSON PATCH or blanket cross-team writes. A field visible in another tab uses the same authorized command if that team owns the field; otherwise show its authoritative owner and route to the appropriate correction flow.
- Separate business facts that only look identical: quoted vs actual weight, planned vs actual ETA, origin vs destination seal, booking internal vs carrier, master vs house BL, document vs financial release. No last-write-wins merges between different meanings or stages.
- Owner mutation, optimistic version and transactional Outbox must be committed together where supported; Redis Streams/Inbox consumers deduplicate event IDs, reject stale aggregate versions, and refresh affected projections via SignalR. Preserve REST read/recovery on reconnection; no full-page reload for a simple field update. Verify existing event contract before adding one.
- Preserve unsaved drafts on concurrent updates; show conflict and require reconciliation rather than silently overwriting canonical data. Enforce permissions and stage/leg applicability in backend, not solely the UI.
- Migration from Dynamics maps each repeated legacy field to one canonical owner/key per semantic fact, retains source provenance and reports contradictory values for reconciliation. No blind last-column-wins migration.
- Acceptance: edit a shared booking/party/route reference in its authorized area, verify all other permitted tabs and generated draft projections reflect it; reject unauthorized edits. Verify changes to quoted vs actual values, multiple legs/equipment, approved historical documents, replay/reconnection and two concurrent sessions. Compare CRM/SRM/Config IDs and commercial snapshot preservation. Full cross-service acceptance remains pending.

## Coverage matrix

| Legacy block | Canonical DHOLE area | Coverage/acceptance |
|---|---|---|
| Booking confirmation/amendment/cancellation, internal and carrier booking, dates, party and service contract | Origin + Documentation | Verify full lifecycle and historical mapping; reuse booking, protected documents and QUO linkage. |
| HBL/HAWB, MBL/AWB, drafts, release and original delivery, GCF | Documentation + Origin | Verify versioned draft/final references, issuance and delivery chronology; no duplicate identifiers. |
| Equipment, seals, VGM, loading dates, measurements and units | Origin | Verify per-unit rows, total derivation and VGM document handling, not container1/container2 columns. |
| Shipping Order, invoice, PO, packing list, translations and shipper records | Documentation + Origin + CRM | Verify all document classifications and reference fields; inherit CRM master data. |
| Origin certificate, traceability letter and other supporting documents | Documentation | Verify applicability, number, draft/final and delivery status without forcing all cases. |
| Arrival notice, client instructions, carrier instructions, ETA, free days and demurrage | Transit + Documentation + Destination | Verify existing notice and tracking workflow, inherited facts, separate local actions and charge handling. |
| Panama TI, DMC entry, ZLC and transfer | Panama | Existing scoped common policy; verify exact document evidence and authorized service. |
| Panama DMC exit, DUCA-T/F, reexport certificate | Panama + Documentation | Candidate 7.5.6 adds optional typed references/dates/evidence, only for authorized exit/transfer; DUCA fields for verified outbound road. No new legal mandatory gate. Existing manifest and Carta Porte retained. |
| Costa Rica DUA anticipado/redestino/national, receipt, permits, exemption, inventory movement, aforo, customs broker, tax draft and release | Costa Rica + Documentation + Finance | Candidate 7.5.6 adds optional anticipado/redestino references/dates/evidence, receipt/permit/exemption/inventory references. Generic declaration remains canonical for national DUA; aforo, broker identity, tax draft and other legacy field semantics require catalog and ownership reconciliation. |
| Origin documentary release, carrier release, GCF documentary/financial release, payment | Documentation + Finance | Verify each independent approved event; never synthesize payment or release from a local checkbox. |
| Booking route plan / transshipments | Origin + Transit | Verify dynamic itinerary legs (no fixed five slots), each estimate/actual, vessel/voyage as appropriate. |
| BL shipper/consignee/notify/recipient, cargo, freight and movement | Documentation + CRM + Origin + QUO | Verify document generation and derived facts; preserve approved commercial amounts. |
| Carta Porte driver, plates, carrier code, loading/unloading places, customs, cargo lines, freight, parties | Documentation + Origin/Destination owner | Verify existing road-document template and linked canonical facts; no independent duplicate template. |
| Panama status/client update, entry/exit, warehouse, free days, empty return and local costs | Panama | Verify operative status, internal note, per-unit free days, provider and local evidence; use existing cost workflow. |
| Regional border, delivery, local agents and taxes | Regional + Finance | Reuse country-scoped stages and corresponding service coverage; no assumption that Panama/CR documents apply region-wide. |

## Pending acceptance

- Compare all field-level permissions and editable controls in authenticated staging for each assigned team, including reassignment and completed-stage access.
- Verify old data remains readable, all supported inputs persist, and missing historical fields are mapped explicitly before migration.
- Verify document attachment and approval workflows (including new classifications), no unauthorized cross-stage association.
- Verify two-session SignalR refresh, optimistic conflict protection, checklist gate, responsive light/dark.
- Candidate is incomplete for full Dynamics parity. No production authorization.

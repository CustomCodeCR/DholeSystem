# Operations: functional parity with legacy Dynamics workspace

Reference: screenshots supplied 2026-12-14; DHOLE Origin is the visual and interaction baseline, not the Dynamics layout. This is an inventory of business capabilities, not a regulatory determination or an instruction to duplicate legacy data.

## Ownership and presentation

- One canonical IDTRA, route, parties (CRM), cargo, equipment and quote linkage. All authorized areas can consult the appropriate projections; changes to canonical facts remain with their authorized owning team and are audited.
- Use existing DhCard, DhInput, DhSelect, DhMultiSelect, DhDataTable, DhButton and shared checklist. Same read/edit layout as Origin, responsive light/dark. No second independent form or duplicated fields by numbered equipment slot.
- Distinguish real date/time from estimates and document issuance dates; use DH date/datetime controls. Persist structured facts, not UI-only text.
- Document references point to existing protected Storage-backed document/version records. Approved evidence is scoped to the relevant case/stage/type, not guessed from a filename.
- Retain scope, country, assigned-stage ACLs and concurrency. Completion gates remain unchanged unless explicitly reviewed. No new blanket write permission.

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
| Panama DMC exit, DUCA-T/F, reexport certificate | Panama + Documentation | Candidate 7.5.5 adds optional typed references/dates/evidence, only for authorized exit/transfer; DUCA fields for verified outbound road. No new legal mandatory gate. Existing manifest and Carta Porte retained. |
| Costa Rica DUA anticipado/redestino/national, receipt, permits, exemption, inventory movement, aforo, customs broker, tax draft and release | Costa Rica + Documentation + Finance | Candidate 7.5.5 adds optional anticipado/redestino references/dates/evidence, receipt/permit/exemption/inventory references. Generic declaration remains canonical for national DUA; aforo, broker identity, tax draft and other legacy field semantics require catalog and ownership reconciliation. |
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

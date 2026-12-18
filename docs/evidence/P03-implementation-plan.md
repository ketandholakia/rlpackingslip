# Phase 3 Dispatch implementation plan

Branch `phase-03-dispatch` starts at the reviewed Phase 2 commit `96def70`. The operator explicitly approved source-only Phase 3 with [Phase 2 qualification](P02-exit-review.md) still open. Delphi builds, DUnitX execution and live qualification remain pending.

1. Implement the application-layer packing planner and validation for a single dispatch item. Use checked Int64 arithmetic, explicit allocation limits, per-item box sequences and explicit confirmation for partial rolls. Validate ordered mixed components and reconcile box and item totals.
2. Build the draft service and editor around stable line identities. Reuse qualified Masters contracts for customer, delivery address and product lookup, carry the loaded revision, and save the complete draft in one transaction.
3. Add the protected issue and correction transactions. Revalidate the locked draft and its references, persist the idempotent issue token and immutable snapshots together, and retain supersession and correction reasons. Plan backup, rehearsals and rollback before any migration can be applied.
4. Complete T03 sources and collect actual build, transaction and concurrency evidence after authorization. Keep Phase 4 outside the current scope.

The operator approved allowing absent PO details on drafts, requiring both PO number and date at issue, automatic dispatch numbering and partial rolls with explicit confirmation. The planner follows the provisional per-item numbering rule in specification 05. The initial planner takes caller-supplied limits and assigns no production defaults.

## Draft persistence and issue implementation

The application draft contract, editor controller, protected persistence, database-backed VCL editor and filtered dispatch list are now in source. Migrations 005 and 006 address the gaps in migration 001 with the operator-approved PO, sequence numbering and partial-roll rules. Migration 007 adds the list, cancellation and closure workflows. See [ADR-010](../../adr/ADR-010-dispatch-persistence.md), [ADR-011](../../adr/ADR-011-issue-validation-boundary.md) and [ADR-012](../../adr/ADR-012-dispatch-list-and-lifecycle.md).

| Existing schema | Required dispatch behavior |
|---|---|
| `DISPATCH.REQUEST_UUID`, `REVISION`, `DISPATCH_NO`; `PO_DATE NOT NULL` | Use the request UUID as stable draft identity and a compare-and-set revision for complete saves. Match PO nullability and dispatch number assignment to the operator decision. |
| `DISPATCH_ITEM.ID`, unique `(DISPATCH_ID, LINE_NO)` | Retain stable line identity across reordering and repeated product selections. Store product revision and code, label name and unit snapshots; store the per-line partial-roll confirmation. Preserve original IDs and relationships on upgrade. |
| `DISPATCH_BOX` and `BOX_PACK_COMPONENT` | Store ordered components, their description and explicit partial-roll marker. Preserve verified source packing text separately if required later for import. Validate positive counts, contiguous numbering and exact totals. |
| `DISPATCH.SUPERSEDES_ID`, `ISSUE_OPERATION.OP_UUID`, immutable `ISSUED_LABEL` | Store correction reason alongside the new dispatch and retain the original. Use a separate issue token and immutable snapshots with the version and asset references. |
| `RL_UPDATE_DRAFT_HEADER`, `RL_CANCEL_DRAFT` and named actor procedures from 002 | Reuse the operator/supervisor role boundary. Audit every accepted state change in the same transaction. All durable table writes remain procedure-mediated. |

### Complete draft transaction

Use a verified, named FireDAC attachment. Stage the submitted lines, boxes and components in transaction-scoped temporary relations, with unique keys, caller-bound values and no durable business-table DML privileges. Only the protected save procedure can copy the staged aggregate into durable dispatch tables. This lets a native caller abandon or commit the staging transaction without persisting an incomplete dispatch.

The protected save checks the named actor, required fields, configured limits, exact identity and revision, and DRAFT state. Lock customer and address ownership and product revisions before persisting snapshots. Check stage ownership, duplicate or missing line, box and component numbers, partial confirmations and aggregate arithmetic before durable writes. Reject identifiers belonging to another dispatch. Preserve the stable line ID when reordering and keep the original committed draft if any part of the save fails. Commit once with a single save audit event and return the committed revision. A lost acknowledgement requires reconciliation by draft UUID.

The protected load returns a consistent complete draft with its header revision, lines, boxes and components in defined order. The store must distinguish a missing/non-editable draft from an unavailable database and enforce limits before allocation. Load by exact UUID. The editor retains local edits after conflicts or an uncertain commit until the operator confirms reload. A failed reload keeps the unresolved state. Non-draft records require a separate authorized history/state lookup to reconcile an uncertain outcome.

### Issue and correction transaction

The issue request carries the stable draft identity, expected revision and a unique issue token. Lock and revalidate the persisted draft and current master references, every component and total, approved template version and asset mapping, and required fields. The renderer's field-fit and stock checks must be supplied through a versioned validation interface when available. Freeze all resolved label values and template references, one snapshot per distinct box, and transition the dispatch only if the entire transaction succeeds. A repeated token for the identical issue returns the existing result. The same token for another draft or parameters is a conflict. A different token cannot issue the same draft again. On an ambiguous commit, query the token and exact dispatch state before any further action.

Corrections create a new draft identity and new line identities linked to the original issued dispatch. Require a nonblank correction reason, preserve the original issue and snapshots, and make cancellation and closure explicit audited transitions. Do not reuse original box or label identities in the new issue.

### Migrations 005–007 preparation and recovery

Migration 005 defines the draft and correction schema and protected procedures. Migration 006 adds the issue context, proof validation boundary, candidate/issue/token lookup procedures and immutable context snapshots. Migration 007 adds the protected bounded dispatch search and the immutable supervisor lifecycle operation. All seven checksums are pinned in the current manifest. Migrations 001–006 retain their earlier reviewed bytes. The migration runner supports `--through` to rehearse an earlier prefix, and T01 and T02 retain their exact baseline manifests. Rehearse 001–007 on a fresh disposable database, 005–007 on a verified 004 restore seeded with existing DRAFT, ISSUED, CLOSED and CANCELLED dispatches and historical references, 006–007 on a verified 005 restore and 007 separately on a verified 006 restore. Existing issued snapshots, template hashes, identities, references, cancellation reasons, and audit events must compare unchanged. Test rollback and record the before/after ledger, SQLSTATE, native metadata and restored records. Use the [migration recovery runbook](../../database/README.md), named recovery owner, verified backup and recovery by restore to a new database. None of the Phase 3 migrations has been executed.

Migration 006 deliberately withholds application issue grants and creates no active stock/template context. The real qualified rendering/stock publication adapter belongs to P04. For source-only T03, the dedicated disposable fixture grants test roles and provisions an explicitly synthetic context. The injected validator supplies synthetic proof bytes, exercising the protected issue transaction without representing physical or layout acceptance.

### T03 evidence still required

| Case | Required observation from separate approved disposable attachments |
|---|---|
| Complete draft create/edit/rollback | Text PO and Unicode survive a round-trip, repeated products keep separate line identities through reorder, and any invalid line leaves header, children, revision and audit unchanged. |
| Concurrent draft save | Only one edit at the same revision commits. Master deactivation or revision changes during save cannot persist an invalid active reference. |
| Native authorization | Operator and supervisor positive operations, wrong/disabled role denial, direct durable table DML denial, foreign line ownership and orphan/duplicate staging rejection. |
| Issue validation | Unpacked items, mismatched sums, sequence gaps, unapproved template/stock, unavailable master and invalid fields cause no issue/snapshot/audit rows. |
| Concurrent issue and token reconciliation | One committed issue and one label per box after overlapping calls. Repeated identical token returns existing identities, wrong token parameters and another token for the same issued draft conflict. Test injected lost acknowledgement through approved disposable infrastructure. |
| Snapshot freeze and correction | Later master or template changes do not affect the original resolved values, hashes or box identities. A corrected draft has new identities, supersession and a reason, with original history intact. |
| Dispatch list and terminal lifecycle | Inclusive dates, customer/PO/product/state filters and descending pagination return each dispatch once. Supervisor draft and issued cancellation require a reason; issued closure is explicit. Native operator denial, stale revisions, overlapping transitions, exact-token lookup/replay and mismatched tokens preserve one immutable outcome. Original issued JSON, proof hashes and synthetic terminal print facts remain unchanged. |

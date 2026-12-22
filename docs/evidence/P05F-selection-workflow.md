# P05-F selection, copy and confirmation workflow

Date: 2026-12-22. Source-only; deterministic source tests unexecuted.

## Authoritative selection

`TPrintCenterController` loads issued catalog rows via protected
`IIssuedLabelCatalog.ReadCatalog` and validates them with
`ValidateIssuedCatalog`. Selection is stored as stable issued LabelIDs in
catalog line/box order; every UI row exposes ItemID/BoxID/LabelID and an item
label. Grid row indices and displayed box numbers are never used as identity.
Repeated product IDs across distinct items and duplicate box numbers across
items remain distinct because box operations resolve `(ItemID, BoxID)` and
direct preview navigation resolves `(ItemID, BoxNumber)` within an item.

All final selection validation delegates to existing
`RL.PrintSelection.ResolvePrintSelection`. Controller operations are:

- `SelectAll`: `psDispatch`, all eligible issued labels; rejects historical/
  cancelled/superseded catalogs through existing resolver.
- `SetItemSelected(ItemID, Selected)`: all boxes of one stable item.
- `SetProductSelected(ProductID, Selected)`: all matching issued items for a
  product ID; repeated product occurrences remain separate items but share the
  product selection action.
- `SetBoxSelected(ItemID, BoxID, Selected)`: individual stable box identity.
- `SelectBoxRange(ItemID, FirstBox, LastBox)`: inclusive range within one item
  through `psRange`; overlaps with existing selection are rejected rather than
  silently deduplicated; gaps/foreign items/reversed endpoints fail explicitly.
- `ClearSelection`: clears selected labels; navigation falls back to catalog
  order.

Product rows derive `None`/`Partial`/`All` checkbox state from selected box
count vs total boxes; repeated products across items are shown as separate
product rows with their item identity. No selection action uses current master
data or draft previews.

## Refresh and invalidation

`ReadDispatchSnapshot` performs catalog/proof reads without mutating controller
state; `ApplyDispatchSnapshot(Token,...)` applies only the current generation
token. A harmless refresh of the same dispatch preserves selected LabelIDs that
still exist and remain print-eligible; removed/superseded/ineligible labels are
dropped and a bounded warning is recorded. A different dispatch clears
selection, copies, preview cache and navigation. Historical catalog rows are
read-only and cannot be selected for print.

## Copy policy and summary

Defaults: one copy per label. Existing bounds are reused through
`ResolvePrintSelection`: 1-100 per label, maximum 10,000 expanded physical
labels, overflow-safe arithmetic. `SetCopies` validates bounds and existing
selection expansion before storing; additional copies return
`pcoConfirmationRequired` and clear `CopiesConfirmed` until explicit
`ConfirmAdditionalCopies(True)` (UI confirmation action). Summary uses
`BuildSummary` to distinguish product packaging quantity inside boxes from
physical packing-slip labels: each selected box is one physical packing slip
at one copy; 100500 product labels packed into 17 boxes are 17 packing slips
at one copy, not 100500 slips. Summary reports selected products/boxes, copies,
total physical labels, queue/profile/stock dimensions, warnings, gate code and
confirmation requirement.

## Deliberate confirmation and submission safety

`BuildConfirmation` composes dispatch/customer/PO, product summary, box scope,
printer/profile, approved stock, original print history and reprint warning.
`TPrintCenterConfirmForm` shows these fields with explicit Confirm and Cancel
buttons; Confirm is not a default Enter target and is disabled when
`CanConfirm` is false. `SubmitSelected`:

1. Refuses without explicit confirmation, refuses when copies require
   confirmation, and refuses while a submission/action is in progress.
2. Re-evaluates the production qualification gate including approved binding
   profile/revision match, backend availability, renderer/profile/stock
   qualification; gate failure maps to explicit
   `poProductionPrintingDisabled`/`poBackendUnavailable`/
   `poQualificationRequired`/`poBindingUnavailable` and makes zero enqueue calls.
3. Revalidates selection against the latest immutable catalog using existing
   resolver before calling `TPrintRequestService.Prepare`/`SubmitPending`.
4. Uses the service's stable UUID/fingerprint/journal/database idempotency. A
   re-entrant or repeated click while `Submitting=True` returns
   `poOperationInProgress` without a second enqueue attempt. Unknown/ambiguous
   outcomes set recovery-required and block automatic retry; no automatic retry
   or second UUID is created. Cancellation of the confirmation dialog leaves
   selection and journal untouched.

Production `RadheLabels.dpr` uses default disabled production policy and an
unavailable binding, so confirmation remains disabled until separately
approved and qualified; test code may inject qualified synthetic policy/binding
only through qualification fixtures.

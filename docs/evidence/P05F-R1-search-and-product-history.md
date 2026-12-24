# P05-F-R1 server-side dispatch search and historical product display

Date: 2026-12-22. Source/static and isolated Firebird 5.0.4 qualification only.

## Dispatch-number search

- `RL_SEARCH_DISPATCHES_V2(P_FROM_DATE,P_TO_DATE,P_CUSTOMER,P_PO,P_PRODUCT,
  P_STATE,P_BEFORE_ID,P_UUID,P_DISPATCH_NO)` preserves V1 behavior and adds a
  bound `P_DISPATCH_NO VARCHAR(60)` condition inside SQL
  (`UPPER(TRIM(D.DISPATCH_NO)) CONTAINING UPPER(TRIM(P_DISPATCH_NO))`).
- Semantics: trim surrounding whitespace; case-insensitive partial substring
  match; full value matches exact too; `%` and `_` are literal, not wildcards;
  empty/blank number means no number filter. Values are parameterized; no SQL
  interpolation.
- Pagination remains bounded first 100 and deterministic `D.ID DESC` with
  `P_BEFORE_ID` keyset; historical state filtering and supersession/eligibility
  fields are unchanged. V1 signature remains compatible.
- Delphi `TDispatchSearchCriteria.DispatchNumber` is trimmed/validated
  (<=60 chars, control-character validation) in `TDispatchWorkflowService`;
  `RL.FireDACDispatchWorkflowStore` calls V2 with bound `P_DISPATCH_NO`; Print Center
  passes the field into criteria and no longer client-filters the returned
  page.
- Native outcomes: exact/partial/case-insensitive matches, record beyond the
  first 100-row page, empty search bounded to 100, literal `%`/`_`, historical
  closed dispatch, `before_id` next page (no overlap/order stable), invalid
  length/date/cursor/state rejected, agent unauthorized denied, superseded
  dispatch still searchable historically while claim remains rejected.

## Historical product code/name

Inspection established that draft save captures
`PRODUCT_CODE_SNAPSHOT`, `LABEL_NAME_SNAPSHOT`, `UNIT_NAME_SNAPSHOT` on
`DISPATCH_ITEM`; issue validates the current master revision/snapshots and
freezes issued items via `RL_ISSUED_ITEM_FIXED`. Issued proof JSON also
contains immutable `labelName`. The schema has no separate mutable
`PRODUCT_NAME` column; label name is the product display label.

- `RL_READ_ISSUED_CATALOG_V2` adds those frozen snapshot columns plus
  `HISTORICAL_PRODUCT_CAPTURED=1` only when code and label name are both
  nonblank. It never joins current `PRODUCT` for labels/codes.
- Delphi `TIssuedLabelRow` carries snapshot fields; `FireDACPrintRequests`
  calls V2; Print Center product/box displays use snapshot code/name when
  present, otherwise stable `ProductID` plus explicit `Unavailable
  (historical ... not captured)` marker while retaining immutable proof label
  name.
- Native outcomes: after issued snapshots, renaming `PRODUCT.PRODUCT_CODE` and
  `LABEL_NAME` did not change catalog V2 outputs; product IDs and repeated
  product rows preserved; proof hashes/bytes unchanged; legacy T05A fixture
  (null snapshots) returned null code/name and captured flag 0; a row with
  missing code but present label snapshot was distinguishable.

## Prospective snapshot limitation

Existing rows predating snapshot capture cannot be reconstructed from mutable
masters and are shown unavailable. Adding new issuance snapshot fields or
changing the issuance write contract is outside this reader remediation and
requires separate review.

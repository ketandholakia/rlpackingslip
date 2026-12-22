# P05-F-R1 contract mapping

Date: 2026-12-22. Migration 014 reuses existing protected write contracts and
adds only read-only, versioned, invoker-rights readers. No caller-supplied
approval flag or client-side authorization decision is trusted.

## GAP 1 — Protected queue job index, headers, aggregates, reasons

| Contract item | Mapping |
|---|---|
| Existing capability | `RL_PRINT_STATUS(P_JOB,P_AFTER)` known-job attempt rows; `RL_PRINT_JOB`, `PRINT_JOB_ITEM`, `PRINT_ATTEMPT`, `PRINT_OBSERVATION`, `RL_PRINT_DECISION`, `RL_QUEUE_GATE`, `PRINT_APPROVAL`, `ISSUED_LABEL`, `ISSUE_OPERATION`, `DISPATCH`, `APP_USER`, `CUSTOMER` stored data |
| Missing capability | Operator/supervisor bounded job index/header/aggregate/error-reason reader and visible-job attempt history with separate observations |
| Required inputs | `RL_PRINT_QUEUE_LIST_V1`: job ID, dispatch number, request UUID, from/to UTC, derived queue state, recovery-only flag, requester, after-job keyset cursor, max rows (1-100). `RL_PRINT_JOB_ATTEMPTS_V1`: positive job ID, after-attempt cursor, max rows (1-100) |
| Required outputs | Job/request/dispatch/customer/requester/timestamp/type/replacement identity; requested labels, expanded copies, prepared/processing/submitted/failed-safe/UNKNOWN/cancelled counts; distinct physically-confirmed count; recovery flag; hold; failure code/reason; last activity; derived queue state. Attempt rows: job item/label/copy/attempt/prior identity, state/decision/reason/error, separate confirmed/waste flags, observation count/latest observation, recovery flag, document/spool/queue/updated |
| Authorized principal | `RL_OPERATOR` (own requested jobs only) and `RL_SUPERVISOR` (all visible jobs) via server `RL_REQUIRE_DISPATCH_ACTOR`/`RL_REQUIRE_ACTOR`; no admin/agent/PUBLIC grant |
| Ownership restrictions | Base `WHERE` filter `J.REQUESTED_BY = actor OR CURRENT_ROLE = 'RL_SUPERVISOR'`; filter values cannot expand visibility; hidden/missing job detail returns zero rows (no existence leak through counts/errors) |
| Data source | Queue/job/item/attempt/decision/observation/gate/approval/dispatch/customer/app-user tables only through procedure-scoped invoker grants; no direct role table SELECT |
| Historical integrity | Does not rewrite issued snapshots, proofs, attempts or observations; attempt history includes all attempts; aggregate uses latest attempt per `PRINT_JOB_ITEM` so historical/transition rows do not double count; physical confirmation is an explicit `PRINT_OBSERVATION` event, never inferred from spool `SUBMITTED` |
| Pagination | Bounded max 100, descending unique `JOB_ID` keyset (`J.ID < P_AFTER_JOB`, cursor `P_AFTER_JOB=0` first page); attempt history ascending unique `A.ID` keyset |
| Error behavior | Invalid/oversized arguments raise `RL_INVALID_INPUT`; hidden/missing job returns zero rows; direct unauthorized execution raises SQLSTATE 28000 no permission; aggregate/response inconsistency fails closed in Delphi reader |
| Required database change | Forward migration 014 procedures `RL_PRINT_QUEUE_LIST_V1`, `RL_PRINT_JOB_ATTEMPTS_V1`; no table/column/role/DML changes |
| Delphi integration points | `RL.PrintCenterModels` DTOs/filter/status helpers; `RL.PrintCenterQueue` repository/reader/controller; `RL.FireDACPrintCenterReaders` FireDAC implementation; `RL.PrintCenterForm` Queue & Recovery tab filters/grids/attempts/pagination/status; `RadheLabels.dpr` production composition |

### Aggregate definition used by SQL

- `REQUESTED_LABEL_COUNT = COUNT(DISTINCT I.LABEL_ID)`.
- `EXPANDED_COPY_COUNT = COUNT(PRINT_JOB_ITEM)` (one row per label/copy).
- Counts per state use the latest attempt per job item
  (`MAX(ATTEMPT_NO, ID)`), preventing historical transitions from double
  counting.
- `UNKNOWN_COUNT` includes latest `UNKNOWN` attempts; `RECOVERY_REQUIRED=1`
  only for an unresolved `UNKNOWN` (no `RL_PRINT_DECISION`).
- `CONFIRMED_PHYSICAL_COUNT` counts each latest attempt at most once when a
  `CONFIRMED_PHYSICAL` observation exists; duplicate observations do not
  increment it. `SUBMITTED` spool state alone leaves it zero.
- Replacement relation: `REQUEST_TYPE` from `PURPOSE_CODE`, `IS_REPLACEMENT`,
  `REPLACEMENT_COUNT`, `FIRST_PRIOR_ATTEMPT_ID`; attempt rows expose
  `PRIOR_ATTEMPT_ID`, `IS_REPLACEMENT`, `LINKED_REPRINT`.
- Failure classification is derived from latest attempt state and nonblank
  `ERROR_TEXT`: `FAILED_SAFE`, `UNKNOWN_UNRESOLVED`, `UNKNOWN`, `CANCELLED`,
  `ATTEMPT_ERROR`; schema has no separate structured error-code column.

## GAP 2 — Complete server-side dispatch-number search

| Contract item | Mapping |
|---|---|
| Existing capability | `RL_SEARCH_DISPATCHES` bounded 100 rows, `ID DESC` keyset (`P_BEFORE_ID`), date/customer/PO/product/state/UUID filters; V1 preserved |
| Missing capability | Dispatch-number filter applied server-side across authorized dataset rather than client page |
| Required inputs | V2 same arguments plus `P_DISPATCH_NO VARCHAR(60)`; trimmed length <=60; invalid state/date/cursor raises `RL_INVALID_INPUT` |
| Required outputs | Same columns as V1: dispatch ID/UUID/number/revision/state/date/customer/PO/PO date/has-issue/cancellation reason |
| Matching semantics | Trim outer whitespace; case-insensitive substring (`UPPER(TRIM(D.DISPATCH_NO)) CONTAINING UPPER(TRIM(P_DISPATCH_NO))`); full value matches exact too; no `%`/`_` wildcard expansion; empty/blank matches all |
| Authorized principal | `RL_OPERATOR`, `RL_SUPERVISOR`; existing `RL_REQUIRE_DISPATCH_ACTOR`; agent/admin/ordinary denied no permission |
| Ownership restrictions | Existing dispatch-list visibility policy unchanged (operators/supervisors authorized); no row-level ownership restriction introduced |
| Data source | `DISPATCH`, `CUSTOMER`, `PRODUCT`, `DISPATCH_ITEM`, `ISSUE_OPERATION`, `RL_DRAFT_CANCELLATION`, `RL_DISPATCH_TRANSITION` via procedure-scoped grants |
| Historical integrity | Historical states remain searchable only under explicit state criteria; issue eligibility/supersession fields unchanged; V2 does not mutate dispatch |
| Pagination | Existing `P_BEFORE_ID` keyset, `ORDER BY D.ID DESC`, first 100; matching record beyond first page is still found because filter is inside SQL |
| Error behavior | Overlong value rejected by schema/parameter or procedure (`RL_INVALID_INPUT`/22001 at driver); reversed date, negative cursor, invalid state -> `RL_INVALID_INPUT` |
| Required database change | Procedure `RL_SEARCH_DISPATCHES_V2`; legacy V1 untouched |
| Delphi integration points | `TDispatchSearchCriteria.DispatchNumber` and validation in `RL.DispatchWorkflow`; `RL.FireDACDispatchDrafts.Search` calls V2 with bound `P_DISPATCH_NO`; `RL.PrintCenterController.SearchDispatches`; `RL.PrintCenterForm.SearchClick` removes page-only filtering |

## GAP 3 — Historical product code/name presentation

| Contract item | Mapping |
|---|---|
| Existing capability | `DISPATCH_ITEM.PRODUCT_CODE_SNAPSHOT`, `LABEL_NAME_SNAPSHOT`, `UNIT_NAME_SNAPSHOT` captured at draft save from the product master and verified at issue; `RL_ISSUED_ITEM_FIXED` trigger freezes issued items; issued proof snapshot has immutable `labelName`; `PRODUCT_ID` stable identity |
| Missing capability | Issued catalog reader exposed only `PRODUCT_ID`, not the frozen code/label-name snapshots; legacy rows predating snapshot columns have nulls |
| Required inputs | V2 same as catalog V1: dispatch UUID, optional item/product, after-line/box keyset; dispatch must be issued/closed/cancelled |
| Required outputs | Existing issued catalog columns plus `PRODUCT_CODE_SNAPSHOT`, `LABEL_NAME_SNAPSHOT`, `UNIT_NAME_SNAPSHOT`, `HISTORICAL_PRODUCT_CAPTURED` (1 only when code and label name snapshots are nonblank) |
| Authorized principal | `RL_OPERATOR`, `RL_SUPERVISOR`; existing `RL_REQUIRE_DISPATCH_ACTOR`; agent/admin/ordinary denied |
| Ownership restrictions | Existing dispatched issued catalog actor rules; no current master rewrite; no direct table grants |
| Data source | Frozen `DISPATCH_ITEM` snapshots only; never joins mutable `PRODUCT` for labels/codes. Legacy null remains null/unavailable; proof label name remains immutable fallback display |
| Historical integrity | Master rename after issue does not alter V2 output; proof/content hashes unchanged; snapshot fields not written by readers |
| Pagination | Existing deterministic `LINE_NO, BOX_NO` keyset, bounded 100 per call |
| Error behavior | Invalid UUID/identifiers -> `RL_INVALID_INPUT`; missing historical fields returned null with flag 0; Delphi shows explicit `Unavailable` and stable `ProductID` |
| Required database change | Procedure `RL_READ_ISSUED_CATALOG_V2`; no new snapshot columns (prospective issuance snapshot changes require separate review) |
| Delphi integration points | `TIssuedLabelRow` snapshot fields; `RL.FireDACPrintRequests.ReadCatalog` calls V2; `RL.PrintCenterController` product/box projection and confirmation text; `RL.PrintCenterForm` grids show historical code/name or unavailable marker |

## GAP 4 — Protected approved printer binding discovery

| Contract item | Mapping |
|---|---|
| Existing capability | `RL_PRINT_APPROVAL` (binding hash, context ID, profile hash, queue, BMP approval, approver/time, revoked), `RL_ISSUE_CONTEXT` (profile ID/revision, active, approval hash), `PRINTER_PROFILE` (name/revision/config hash), existing `RL_READ_PRINT_BINDING_V1(dispatch,binding)` and write validation in `RL_PRINT_VALIDATE` |
| Missing capability | Protected operator/supervisor read-only discovery/list and exact binding metadata reader; previous production composition had unavailable default binding |
| Required inputs | `RL_LIST_PRINT_BINDINGS_V1(include_inactive, after_hash, max_rows)`; `RL_READ_PRINT_BINDING_V2(binding_hash)` exact lowercase 64-hex validation |
| Required outputs | Binding hash, context ID, profile ID/revision/name/hash, queue display name, stock identity (issue context ID) and stock revision (issued profile revision), active/revoked flags, qualification state (`APPROVED_ACTIVE`, `REVOKED`, `CONTEXT_MISSING`, `CONTEXT_INACTIVE`, `PROFILE_MISSING`, `PROFILE_REVISION_MISMATCH`, `PROFILE_HASH_MISMATCH`), approval status (`APPROVED`, `REVOKED`, `STALE`), approved UTC |
| Authorized principal | `RL_OPERATOR`, `RL_SUPERVISOR` only; `RL_REQUIRE_DISPATCH_ACTOR`; agent/admin/ordinary denied no permission |
| Ownership restrictions | Binding is owned by its immutable approval/context/profile relationship; caller-supplied flags are never accepted by procedure; no binding data from agent/private host configuration; no credentials/profile config exposed |
| Data source | `RL_PRINT_APPROVAL` joined to `RL_ISSUE_CONTEXT` and `PRINTER_PROFILE`; active state requires not revoked, active context, matching profile revision and matching SHA-256 profile config hash |
| Historical integrity | Approval and related rows not mutated by readers; revoked/stale rows remain visible only when include-inactive is requested; no silent substitution of another binding |
| Pagination | Ordered by unique `BINDING_HASH`, after-hash keyset, bounded max 100 |
| Error behavior | Invalid/oversized/invalid hash -> `RL_INVALID_INPUT`; missing exact binding returns no row; inactive/stale/revoked returned with flags and blocked by UI/controller/submit validation; DB write validation still rejects revoked in enqueue |
| Required database change | Procedures `RL_LIST_PRINT_BINDINGS_V1`, `RL_READ_PRINT_BINDING_V2`; no table changes |
| Delphi integration points | `TPrintCenterBindingRecord`/`IPrintCenterBindingReader` in Models; `RL.FireDACPrintCenterReaders`; controller `RefreshBindings`/`SelectBinding`/`RevalidateSelectedBinding` and pre-submit/replacement revalidation; explicit binding combo in `RL.PrintCenterForm`; production DPR still uses disabled policy/default unavailable binding |

## Safety and non-goals

- Dispatching, binding discovery and queue reads never submit print jobs,
  activate production policy, call printers/spooler or expose agent-only
  procedures/data.
- No direct business-table grants were added to roles/users/PUBLIC.
- No historical values were fabricated from mutable masters; no issued
  snapshot bytes were rewritten.

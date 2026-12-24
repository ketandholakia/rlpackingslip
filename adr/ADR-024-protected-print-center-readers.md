# ADR-024: Versioned protected Print Center readers and binding discovery

- Date: 2026-12-22 (P05-F-R1 remediation)
- Status: Accepted source contract; isolated Firebird 5.0.4 qualification passed;
  Delphi/FireDAC and VCL runtime qualification deferred; production printing
  remains disabled.

## Context

P05-F implemented the Print Center using existing protected contracts and
documented four missing read contracts: no operator/supervisor queue job index
with headers/aggregates/error reasons, no server-side dispatch-number filter,
no immutable historical product code/name exposure in the issued catalog, and
no protected approved-binding discovery. P05-F returned `CONTRACT_GAP` for the
global queue list and filtered dispatch numbers client-side over one bounded
page. Direct table grants or fabricated data were rejected because they would
violate least privilege and historical integrity.

## Decision

1. Add forward-only migration **014**
   (`database/014_protected_print_center_readers.sql`) without modifying
   migrations 001-013. Add only read-only `SQL SECURITY INVOKER` procedures with
   procedure-scoped table/helper/exception grants and `EXECUTE` grants to
   `RL_OPERATOR` and `RL_SUPERVISOR` only:
   - `RL_SEARCH_DISPATCHES_V2` adds a trimmed case-insensitive, literal
     substring dispatch-number filter to the existing bounded, keyset
     (`P_BEFORE_ID`) dispatch search. The legacy `RL_SEARCH_DISPATCHES` remains
     unchanged.
   - `RL_READ_ISSUED_CATALOG_V2` adds immutable `PRODUCT_CODE_SNAPSHOT`,
     `LABEL_NAME_SNAPSHOT`, `UNIT_NAME_SNAPSHOT` and
     `HISTORICAL_PRODUCT_CAPTURED` from frozen `DISPATCH_ITEM` columns,
     preserving `PRODUCT_ID` as the stable selection identity. It never falls
     back to the mutable `PRODUCT` master. Legacy rows without snapshots return
     null/unavailable fields.
   - `RL_PRINT_QUEUE_LIST_V1` returns bounded job headers and aggregates for
     visible jobs (`REQUESTED_BY = actor` or supervisor), using the latest
     attempt per job item, distinct label count, copy count, per-state counts,
     distinct physical-confirmation count from separate observations, linked
     replacement relation and permitted error state/reason. It supports
     dispatch-number, job, UUID, date range, derived queue state,
     recovery-required and requester filters plus descending `JOB_ID` keyset
     pagination (max 100 rows).
   - `RL_PRINT_JOB_ATTEMPTS_V1` returns bounded attempt history for a visible
     job with immutable attempt/label/copy/prior identity, decision/error
     reason text, separate physical/waste observation flags and latest
     observation, and per-attempt recovery indication. Hidden/missing jobs
     return zero rows so existence is not leaked.
   - `RL_LIST_PRINT_BINDINGS_V1` and `RL_READ_PRINT_BINDING_V2` expose minimal
     approval/binding/profile/queue/stock-context metadata with explicit
     active, revoked, stale reason and approval status. They validate active
     context, matching profile revision and profile hash, and never expose
     credentials, profile configuration or agent-private data. They do not
     enable submission; existing protected write validation remains
     authoritative.
2. Extend the Delphi application/infrastructure:
   - `IPrintCenterQueueRepository` and `TPrintCenterProtectedQueueReader` use
     the newest read procedures through `TPrintCenterFireDACReaders`; old
     `CONTRACT_GAP` list fallback is removed from the implemented path.
   - `TDispatchSearchCriteria.DispatchNumber` and the FireDAC dispatch store
     call `RL_SEARCH_DISPATCHES_V2`; the VCL client-page filter is removed.
   - `TIssuedLabelRow` carries historical product snapshot fields; the
     FireDAC request repository calls `RL_READ_ISSUED_CATALOG_V2`, and the Print
     Center displays snapshots or explicit `Unavailable` markers.
   - `IPrintCenterBindingReader` plus FireDAC discovery adapter feed explicit
     binding selection in the controller/form. Selection never auto-picks an
     arbitrary binding; chosen bindings are revalidated before
     submit/replacement and fail closed on revocation/stale metadata.
3. Keep production composition disabled: `DefaultPrintCenterProductionPolicy`
   remains all false and the production binding starts unavailable; discovery
   metadata does not authorize printing. Qualifying fixtures and test doubles
   remain under `tests/qualification/` only.

## Consequences

Isolated Firebird 5.0.4 qualification passed fresh 001-014, genuine 013-to-014
upgrade/rollback/failure, ledger/checksum checks, grants/denials, cross-user
isolation, queue aggregates/observations/replacements/pagination, server-side
search including beyond page one, historical product snapshots after master
rename, binding revocation/staleness, concurrent visibility and affected
P05-B/P05-D regressions. Delphi/VCL/FireDAC execution, physical printers and
production printing remain deferred/disabled.

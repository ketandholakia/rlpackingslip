# P05-F-R1 forward migration 014

Date: 2026-12-22. File:
`database/014_protected_print_center_readers.sql`. SHA-256:
`b1c1be79e9fedd7a16a710b881afd5f2b8676d02e4d5e0e2990d6dd719ee7433`.
Catalog: `database/baseline-p05f-r1.json` (14 entries, preserving the 13-entry
`baseline-p05d-r1.json` prefix byte-for-byte). Migrations 001-013 were not
modified. `RL.MigrationManifest.pas` and `RL.PackagedMigrationSource.pas`
include version 14 with the same checksum; previous constants/mappings remain.

## Added protected procedures (all SQL SECURITY INVOKER, read-only)

| Procedure | Purpose / key behavior |
|---|---|
| `RL_SEARCH_DISPATCHES_V2(P_FROM_DATE,P_TO_DATE,P_CUSTOMER,P_PO,P_PRODUCT,P_STATE,P_BEFORE_ID,P_UUID,P_DISPATCH_NO)` | Same bounded 100-row/`P_BEFORE_ID` search as V1 plus trimmed case-insensitive literal substring dispatch-number filter; preserves history state behavior and V1 signature |
| `RL_READ_ISSUED_CATALOG_V2(P_UUID,P_ITEM,P_PRODUCT,P_AFTER_LINE,P_AFTER_BOX)` | Same issued catalog paging plus frozen `PRODUCT_CODE_SNAPSHOT`, `LABEL_NAME_SNAPSHOT`, `UNIT_NAME_SNAPSHOT` and `HISTORICAL_PRODUCT_CAPTURED` from immutable `DISPATCH_ITEM`; no mutable `PRODUCT` fallback |
| `RL_PRINT_QUEUE_LIST_V1(P_JOB,P_DISPATCH_NO,P_REQUEST_UUID,P_FROM_UTC,P_TO_UTC,P_STATE,P_RECOVERY,P_REQUESTER,P_AFTER_JOB,P_MAX_ROWS)` | Bounded (1-100) visible-job queue list with headers, replacement relation, state/copy/observation aggregates, failure code/reason, hold/recovery/last activity, derived queue state, filters and `JOB_ID DESC` keyset cursor |
| `RL_PRINT_JOB_ATTEMPTS_V1(P_JOB,P_AFTER_ATTEMPT,P_MAX_ROWS)` | Bounded (1-100) visible-job attempt history with prior/replacement identity, decision/error reasons, separate physical/waste observation fields, latest observation and recovery flag; hidden/missing job returns no rows |
| `RL_LIST_PRINT_BINDINGS_V1(P_INCLUDE_INACTIVE,P_AFTER_HASH,P_MAX_ROWS)` | Bounded (1-100) approved-binding metadata discovery ordered by unique `BINDING_HASH`; active rows or all rows with explicit active/revoked/stale flags |
| `RL_READ_PRINT_BINDING_V2(P_BINDING)` | Exact protected binding metadata read with live context/profile-revision/profile-hash/revocation validation |

## Grants and privileges

- Procedure-scoped `EXECUTE` on `RL_REQUIRE_DISPATCH_ACTOR`, `USAGE` on
  `RL_INVALID_INPUT`, and `SELECT` on only the tables each reader joins
  (`DISPATCH`, `DISPATCH_ITEM`, `DISPATCH_BOX`, `CUSTOMER`, `PRODUCT`,
  `ISSUE_OPERATION`, `ISSUED_LABEL`, `RL_ISSUE_CONTEXT_SNAPSHOT`,
  `RL_DRAFT_CANCELLATION`, `RL_DISPATCH_TRANSITION`, `PRINT_JOB`,
  `PRINT_JOB_ITEM`, `PRINT_ATTEMPT`, `PRINT_OBSERVATION`, `RL_PRINT_DECISION`,
  `RL_PRINT_APPROVAL`, `RL_SUBMISSION`, `RL_QUEUE_GATE`, `RL_ISSUE_CONTEXT`,
  `PRINTER_PROFILE`, `APP_USER` as applicable).
- Role `EXECUTE` grants only to `RL_OPERATOR` and `RL_SUPERVISOR` for all six
  procedures. No grants to `RL_AGENT`, `RL_ADMIN`, `PUBLIC`, users, or any
  direct table DML/SELECT. No agent-only procedure exposure.
- No revocations, no table/column/index changes, no historical data
  backfill/rewrite, no production activation. All procedures are read-only
  (no `INSERT`/`UPDATE`/`DELETE`) and tested with invoker actor checks.

## Migration packaging and recovery conventions

- Uses one `-- @statement` per DSQL command, existing packaged migration
  parser conventions, ordinary transaction/ledger registration, SHA-256
  manifest pinning and no ledger bypass.
- Preserves backup/dry-run-on-copy/recovery workflow from
  `database/README.md`; no production or shared database operation performed by
  this phase. Production migration remains an operator action.

## Isolated native qualification summary

Command:
`python -X utf8 -B tests/integration/qualify_p05f_r1.py "<verified Firebird 5.0.4 ZIP>"`
(exit 0; 97 new014 outcomes + 9 separately counted affected regressions).
Fresh 001-014 ledger=14 and checksum match; 013-to-014 backup/restore
upgrade; precommit rollback and injected `1/0` failure leave ledger 13 and
zero new procedures; upgrade preserves issued snapshots/proofs, queue,
observations, gate, approval and dispatch-item snapshots; all six procedures
valid BLR; legacy procedures callable. See
[P05F-R1 native qualification](P05F-R1-native-qualification.md).

# P05-F-R1 protected queue reader

Date: 2026-12-22. Native isolation evidence: 97 new014 outcomes (including
queue-specific outcomes) + 9 regressions, exit 0. Delphi controller/form source
is authored but unexecuted.

## Implemented contracts

- `RL_PRINT_QUEUE_LIST_V1` (bounded 100 rows, `JOB_ID DESC` keyset) returns:
  job/request UUID, dispatch ID/number/revision, customer ID/code/name,
  requested/requester ID/login, request type and replacement relation
  (`IS_REPLACEMENT`, count, first prior attempt), requested label count,
  expanded copy count, prepared/processing/submitted/failed-safe/UNKNOWN/
  cancelled counts, distinct physically-confirmed count, recovery flag, hold,
  permitted failure code/reason, last activity, derived queue state.
- `RL_PRINT_JOB_ATTEMPTS_V1` (bounded 100 rows, ascending attempt ID) returns
  job/item/label/copy/attempt/prior identity, replacement/linked-reprint
  flags, decision disposition/reason, attempt `ERROR_TEXT`, separate
  `CONFIRMED_PHYSICAL`/`VOID_WASTE` flags, observation count and latest
  observation, recovery flag, document tag/spool/bytes/queue/updated UTC.
- Delphi `RL.PrintCenterModels` extends queue job/attempt/filter DTOs;
  `IPrintCenterQueueRepository` plus `TPrintCenterProtectedQueueReader`
  validate bounds/identity/order and remove the old implemented-list
  `CONTRACT_GAP` fallback. `RL.FireDACPrintCenterReaders` uses explicit
  read-only FireDAC transactions, parameterized selectable procedure calls,
  null timestamp binding, BIGINT-safe IDs, UTF-8 strings and typed error-code
  classification (no message-based authorization decisions).
- `RL.PrintCenterForm` Queue & Recovery tab loads bounded pages, supports
  job/dispatch/UUID/customer/requester/date/state/recovery filters, next-page
  keyset cursor, shows all header/aggregate/recovery/failure columns and
  attempt/error/observation columns; empty/denied/disconnected/unavailable/
  stale states are explicit. It never treats spool acceptance as physical
  confirmation.

## Aggregate and visibility validation

- Latest attempt per `PRINT_JOB_ITEM` is aggregated once, avoiding
  double-counting historical attempt transitions.
- Multiple `CONFIRMED_PHYSICAL` observations on one attempt counted once;
  `SUBMITTED` without observation yields `CONFIRMED_PHYSICAL_COUNT=0`.
- Linked replacement job reports `REQUEST_TYPE='REPRINT'`,
  `IS_REPLACEMENT=1`, prior attempt link; attempt history preserves
  `PRIOR_ATTEMPT_ID`/`LINKED_REPRINT`.
- `UNKNOWN` without decision yields `RECOVERY_REQUIRED=1` and queue state
  `RECOVERY_REQUIRED`; after supervisor reconcile decision it remains
  `UNKNOWN` count but recovery flag clears and queue state becomes `UNKNOWN`.
- Equal request timestamps paginate deterministically by unique `JOB_ID`;
  page boundaries, page 1 repeatability, end-empty page, date range, state and
  requester filters passed native checks.
- Operator sees only own jobs; supervisor sees all; requester filter cannot
  expand visibility; hidden/missing job detail returns zero rows.
- Invalid filter/UUID/state/range/oversized page -> typed validation failure;
  unauthorized roles -> no permission; disabled actor -> `RL_ACCESS_DENIED`.
- Concurrent owner transaction inserting an uncommitted job was not visible to
  the reader; after commit it became visible (read committed isolation).

## Remaining limitation

Live agent heartbeat/designated-host/queue-gate summary/live hardware status
still has no operator/supervisor protected reader; UI keeps explicit
unavailable/contract-gap text and never fabricates Ready/Online. Production
printing remains disabled.

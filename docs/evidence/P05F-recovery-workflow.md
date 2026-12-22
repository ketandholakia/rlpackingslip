# P05-F recovery, cancellation and reprint workflow

Date: 2026-12-22. Source-only; no live DB/runtime operation.

## Reused P05-B contracts

The Print Center reuses `TPrintRequestService`/`IPrintRequestRepository`/
`IPrintRequestJournal` and existing protected procedures without adding a
migration:
- `SubmitPending`/`RecoverPending` preserve durable intent and readback-only
  reconciliation; no automatic retry/replay of ambiguous outcomes.
- `Cancel` calls existing supervisor-gated `RL_PRINT_CANCEL` to stop remaining
  PREPARED copies; already submitted copies are not recalled.
- `Reconcile` calls existing supervisor-gated `RL_PRINT_RECONCILE` with
  `NO_REPRINT` or `REPLACE` and bounded reason; no forced generic reset.
- `SupervisorResolveUnresolved` / new `ResolvePendingRecovery` verifies
  supervisor, exact UUID/fingerprint, same database scope, bounded evidence and
  fresh protected lookup before clearing the local journal with evidence.
- `Prepare` with `PriorAttempts` enforces existing supervisor/reprint rules:
  confirmed replacement, one copy per selected label, bounded reason,
  same-label prior attempt links, fingerprint/UUID and database uniqueness;
  `RL_PRINT_ENQUEUE` additionally enforces prior-attempt uniqueness/state.
- New `TPrintRequestService.Observe` maps the existing protected
  `RL_PRINT_OBSERVE(P_ATTEMPT,P_EVENT,P_REASON)` (migration 009 grant to
  operator/supervisor) with event whitelist `CONFIRMED_PHYSICAL`/`VOID_WASTE`
  and bounded reason. Adapter uses `TFDStoredProc` on existing connection
  factories, no base-table SQL and no migration/grant change.

## UI workflows

1. **Confirmed physical output / Void waste**: attempt detail grid selects an
   attempt; operator (own requester ownership enforced by database) or
   supervisor enters bounded reason/evidence and invokes `Confirm physical` or
   `Void waste`. Controller requires `CanObservePhysical`, validates event/
   reason, calls service/repository; result is an observation separate from
   spool status. No physical inference from queue status exists.
2. **Supervisor cancellation**: `Cancel remaining` requires supervisor
   authorization and positive known job ID + bounded reason; calls
   `TPrintRequestService.Cancel`; UI states cancellation affects only remaining
   prepared copies and does not recall submitted/printed output.
3. **Unknown attempt reconciliation**: select attempt row, choose
   `NO_REPRINT`/`REPLACE`, enter bounded reason; `Reconcile UNKNOWN` requires
   supervisor, calls existing reconcile service; no automatic replacement job
   is created by reconcile alone.
4. **Recovery journal resolution**: `Resolve journal` requires supervisor,
   action `resolve verified receipt`/`resolve verified absent` and bounded
   evidence; controller calls `ResolvePendingRecovery` which loads exact pending
   UUID/fingerprint and delegates to `SupervisorResolveUnresolved`; result
   records action/evidence/audit and clears only through existing journal.
5. **Damaged/missing label replacement**: supervisor selects exactly one issued
   box in Print Center, enters category (`DAMAGED_LABEL`/`MISSING_LABEL`),
   bounded reason, bounded evidence and positive prior attempt ID. Controller
   requires supervisor/explicit confirmation, forces one copy, composes a
   bounded `CATEGORY: reason | Evidence: evidence` reason, validates selection
   with existing resolver, builds one same-label `PriorID` selection, checks
   production qualification gate and calls `TPrintRequestService.Prepare`.
   Success prepares a linked REPRINT journal request; no enqueue occurs until a
   separate explicit `Submit prepared` confirmation invokes `SubmitPending`.
   Duplicate prior replacement attempts are blocked by existing service/database
   uniqueness and controller reentrancy guard; no replay occurs.
6. **Unknown result handling**: if Prepare/Submit throws or returns
   `poCommitOutcomeUnknown`/`poRecoveryRequired`, controller sets
   `RecoveryRequired`; further submission attempts are refused until
   `RecoverPending`/supervisor journal resolution clears it. This prevents an
   accidental second submission.

## Honest limitations / exact gaps

- Global queue/recovery list and attempt error/reason text are not exposed by
  current operator/supervisor protected readers (exact gap in
  `P05F-queue-monitor.md`); UI does not fabricate them.
- `RL_PRINT_STATUS` does not return observation/confirmed-physical counts or
  replacement prior reason; UI shows unavailable rather than inventing values.
- Production composition uses default disabled qualification policy and no
  approved binding; replacement/recovery write actions that require policy gate
  remain disabled until separately approved deployment qualification. Readback
  inspection UI remains available and honest.

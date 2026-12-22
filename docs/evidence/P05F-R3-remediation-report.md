# P05-F-R3 remediation report

**P05-F-R3 CONSOLIDATED SOURCE HARDENING - SOURCE READY FOR CHECKPOINT REVIEW - DELPHI RUNTIME QUALIFICATION DEFERRED**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05f-r3-consolidated-source-audit`.
Base P05-F-R2 checkpoint: `5798144`.
No R3 commit/push/merge occurred; all R3 changes remain uncommitted for operator
review. No migration was added or modified; migrations 001-015 remain
byte-identical to `database/baseline-p05f-r2.json` and migration 015 keeps
SHA-256 `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.

## Remediation groups

### 1. Print Center async/UI and ownership

- `src/presentation/RL.PrintCenterForm.pas`: `RunAsync` starts `FWorker` after
  timer/control setup with exception cleanup; configuration without controller
  now disables status refresh/details buttons; `Configure` releases a replaced
  status controller; existing teardown waits for active worker before freeing
  form-owned controllers/services.
- `src/app/RadheLabels.dpr`: startup database-check `Worker.WaitFor` before free;
  production Print Center composition remains `DefaultPrintCenterProductionPolicy`
  and unavailable default binding (production disabled).
- `src/presentation/RL.SlipPreviewForm.pas`, `RL.DispatchForm.pas`,
  `RL.DispatchListForm.pas`, `RL.MastersForm.pas`: `FWorker.WaitFor` before
  worker free in destructors, preserving close-query guards.

### 2. Agent runtime, diagnostics and shutdown safety

- `src/application/RL.PrintAgentRuntime.pas`: `Stop` waits only the configured
  shutdown timeout and returns leaving thread/runtime state owned on timeout;
  a later `Stop` joins after the completion event. Destructor avoids freeing
  runtime state if timed out thread remains; no forced termination. Cancellation
  is checked before new iteration processing; `StartBackground` refuses while
  stopping.
- `src/application/RL.PrintAgentDiagnostics.pas`: thread-safe ring buffer with
  critical section and destructor.
- `tests/unit/RL.PrintAgentRuntimeTests.pas`: new deterministic blocking-delay
  regression verifies timeout return, lease retention, safe retry join, cleanup
  and unclean-shutdown status.

### 3. Print Center controller prepared-submission and authorization gates

- `src/application/RL.PrintCenterController.pas`:
  - Authorization change cancels request tokens and invalidates prepared state,
    requiring recovery.
  - Binding selection change while prepared is refused as busy.
  - `SubmitPrepared` revalidates authorization, prior recovery, prepared handle,
    approved binding, production gate, dispatch binding match and queue hold
    before calling `SubmitPending`.
  - Binding revalidation failure clears prepared handle and enters recovery
    required while leaving durable pending for readback.
  - Success and idempotent replay clear prepared state/UUID and recovery flags;
    unresolved outcomes retain fail-closed recovery.
  - `RecoverPending` clears prepared handle on completed evidence/safe none.
  - `SubmitSelected` also treats idempotent replay as clearing prepared state.

### 4. Queue controller authorization and token handling

- `src/application/RL.PrintCenterQueue.pas`: list/detail refresh require
  `CanSearch` or `CanPreview`; authorization changes cancel requests and clear
  cached page/detail; resolution action is allowlisted with bounded evidence.

### 5. FireDAC mapping and read-only sessions

- `src/infrastructure/RL.FireDACPrintAgentQueue.pas`: exact
  `P_AFTER_ATTEMPT`/`P_MAX_ROWS` recovery-list mapping.
- `src/infrastructure/RL.FireDACDispatchDrafts.pas`: exact 006/008 procedure
  parameter names.
- `src/infrastructure/RL.FireDACPrintCenterReaders.pas`: verified read-only
  transport and `TxOptions.ReadOnly := True`.
- `src/infrastructure/RL.FireDACPrintRequests.pas`: request session read-only
  flag mirrors operation type.

## Test and validator changes

- New fixture `tests/unit/RL.PrintCenterRemediationTests.pas` with 7 methods:
  queue refresh role denial, queue authorization token invalidation, prepared
  binding revalidation/recovery, prepared queue-hold block, authorization
  invalidation, binding-change rejection while prepared, and same-authorization
  successful submission.
- `tests/unit/RL.PrintAgentRuntimeTests.pas` adds 1 method (34 total).
- `tests/unit/RadheFoundationTests.dpr` registers the new fixture and updates
  pass guard from 723 to 731.
- Cumulative validators, `tools/qualify_p05a_r4.py` and R2/R3 validators use
  the updated authored counts **731 unit / 57 integration = 788 total**,
  preserving all 780 prior methods and zero Delphi executions.
- New `tools/validate_p05f_r3.py` performs static-only checks for all R3
  remediations, migration integrity, no production mocks/bypass, test counts
  and evidence/register updates.

## Safeguards preserved

No migration 001-015 changes, no new grants, no credentials/customer files/logs/
binaries in Git, no production qualification bypass (`SubmissionQualified :=
True` absent), no production database or shared Firebird operation, no real
printer/spooler/USB/physical printing, no service/startup change, no Delphi
compiler/DUnitX/toolchain discovery and no push/merge/commit. Production policy
remains disabled.

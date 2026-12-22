# P05-F-R3 consolidated source audit findings

**P05-F-R3 SOURCE-AUDIT FINDINGS AND REMEDIATION SCOPE - SOURCE ONLY - DELPHI RUNTIME QUALIFICATION DEFERRED**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05f-r3-consolidated-source-audit`.
Base P05-F-R2 checkpoint: `5798144` (`feat(p05f-r2): add protected operational
status and readiness`).

Scope was a consolidated source audit of the existing P05-F Print Center UI,
controllers, queues, FireDAC adapters, agent runtime/ports/status/queue
adapters, journal/recovery, Windows printer backend/API, database profile/
startup and SQL procedure mappings. No new business feature, migration,
production database operation, printer/spooler/USB access, physical print,
Delphi compilation, DUnitX execution, toolchain discovery, service/startup
change, production enablement, commit, push or merge occurred. Production
policy remains disabled. Migrations 001-015 remain byte-identical to
`database/baseline-p05f-r2.json`; migration 015 retains SHA-256
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.

## Priority 1 - Delphi 12 Win64 compile compatibility

- `TPrintAgentRuntime.Stop` used an unbounded `FThread.WaitFor` after the
  bounded completion-event timeout, defeating the approved shutdown window.
- `TPrintCenterForm.RunAsync` created the background worker and timer but did
  not call `FWorker.Start`; async Print Center work and status refresh never
  started. Status buttons also remained enabled before configuration.
- A DUnitX assertion compared `Int64(1)` with an `Integer` call counter
  (`FReader.ReadCalls`); corrected to an integer assertion.
- `TPrintAgentDiagnostics` exposed an unsynchronized shared ring buffer between
  agent worker and observer threads; added critical-section protection and a
  destructor.

## Priority 2 - worker cancellation and shutdown deadlocks

- Agent runtime timeout now returns inside the approved window without forcing
  thread termination or freeing worker-owned runtime state. A later `Stop`
  joins after the completion event; destructor avoids freeing state while a
  timed-out worker still exists.
- Cancellation requested before an iteration is now observed before any new
  attempt processing; `StartBackground` refuses to start while stopping.
- VCL worker teardown now waits for the worker before freeing form/startup
  state in `RL.SlipPreviewForm`, `RL.DispatchForm`, `RL.DispatchListForm`,
  `RL.MastersForm` and `RadheLabels.RunFoundation`. Existing close-query
  guards remain in place; no `Terminate` calls were introduced.

## Priority 3 - FireDAC procedure and parameter mappings

- `RL.FireDACPrintAgentQueue` recovery-list query now maps the exact migration
  013 parameters `P_AFTER_ATTEMPT` / `P_MAX_ROWS` (not `P_AFTER` / `P_MAX`).
- `RL.FireDACDispatchDrafts` mappings now match existing procedure declarations:
  `RL_ISSUE_CANDIDATES` uses `P_DRAFT_UUID`, `P_REVISION`, `P_CONTEXT_ID`;
  `RL_LIST_ISSUED_SLIP_ITEMS` uses `P_UUID`; `RL_READ_ISSUED_SLIP` uses
  `P_UUID`, `P_ITEM_ID`, `P_BOX_NO`.
- Print Center read sessions and operational-status readers open verified
  read-only transports and set `TxOptions.ReadOnly := True`; Print Request
  read operations set `TxOptions.ReadOnly := not WriteOperation`.

## Priority 4 - memory and resource ownership

- `TPrintCenterForm.Configure` releases a replaced status controller to avoid
  leaking previous ownership when reconfigured.
- Worker waits precede destruction of form-owned services/state so anonymous
  workers cannot access freed form fields.
- Agent diagnostics locking and destructor close the concurrent buffer risk.
- Timeout destructor deliberately retains runtime resources while a thread
  still owns them rather than freeing memory/handles in use; this is documented
  and never forcibly terminates the thread.

## Priority 5 - end-to-end workflow connectivity

- `TPrintCenterForm.RunAsync` now actually starts workers, with failure cleanup
  (`FTimer` disabled, worker freed, completion cleared, status text updated).
- Prepared replacement final submission now performs authorization, recovery,
  prepared-existence, binding revalidation, production policy gate, dispatch
  binding match and queue-hold checks before calling `SubmitPending`.
- Binding revalidation failure during final submission invalidates the local
  prepared handle and enters recovery-required state; durable pending remains
  for explicit readback rather than repeated blind submission.
- Queue controller list/detail refresh now enforces authorization before
  calling the protected reader.

## Priority 6 - duplicate printing prevention

- Prepared submission remains one-shot: success and idempotent replay clear
  prepared state/UUID; unresolved/commit-unknown/transaction-conflict outcomes
  set recovery-required; recovery readback clears prepared state only after
  completed evidence or safe none result. No automatic retry/replay was added.
- Binding change attempts while prepared are rejected as busy; authorization
  changes clear prepared state and invalidate request tokens.
- Existing idempotent request fingerprint/journal and protected queue behavior
  was preserved; no production printing authority was added.

## Priority 7 - security and authorization enforcement

- `TPrintCenterQueueController.RefreshJobs`/`RefreshJobDetail` reject roles
  without search/preview capability (including admin/unknown roles) with zero
  reader calls.
- Queue authorization changes invalidate request generation and clear cached
  page/detail; controller authorization changes cancel requests and invalidate
  prepared requests.
- `ResolveRecoveryJournal` validates supported recovery action as well as
  bounded evidence text before service calls.
- Read-only FireDAC transport/transactions and existing procedure-scoped grants
  remain; no new grants, credentials, live data, spooler or printer calls.

## Priority 8 - test and validator quality

- Eight deterministic authored regression methods were added (7 Print Center
  remediation + 1 agent shutdown timeout/retry), preserving all 780 existing
  methods: **788 authored (731 unit + 57 integration), zero executed**.
- Existing cumulative validators and foundation pass-count guards were updated
  consistently from 723 -> 731 unit and 780 -> 788 total. Prior migration,
  authorization, boundary, no-migration and evidence checks remain intact.
- New R3 static validator `tools/validate_p05f_r3.py` verifies mappings,
  shutdown/cancellation ordering, authorization/prepared-state checks, test
  registration/counts, migration 001-015 integrity and evidence/register links.

## Priority 9 - runtime qualification preparation

Runtime qualification remains deferred and preparation is documentation of
the exact pending matrix: Delphi 12 Win64 Debug/Release compile, DUnitX
execution of all 788 methods, FireDAC parameter/read-only/runtime mapping,
VCL async/status/visual/DPI/theme/keyboard accessibility, worker/timer runtime,
real LAN/restore rehearsal, Windows TSC TTP-384MT backend/spooler/USB/physical
output, P05-G hardware and P06 import. No skipped, simulated or static evidence
is claimed as compiled or physical PASS.

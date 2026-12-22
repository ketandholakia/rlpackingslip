# P05-D implementation report

## P05-D-R1 remediation update (2026-12-21)

**P05-D-R1 PROTECTED AGENT CONTRACT REMEDIATED - SOURCE READY FOR CHECKPOINT
REVIEW - DELPHI RUNTIME QUALIFICATION DEFERRED.** Forward migration 013 adds
`RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2`, `RL_PRINT_ATTEMPT_STATE` and
`RL_PRINT_RECOVERY_LIST`, preserving 001-012 byte-for-byte and retaining legacy
signatures/guards for compatible consumers. `RL.FireDACPrintAgentQueue` now
maps the new protected procedures, verifies migration 013 checksum/capability
before advertising complete capability, validates complete claim/read identity
before commit, exposes observation-only attempt state and bounded startup
recovery inspection, and keeps `qekContractGap` for missing schema/capability/
response inconsistencies. Runtime startup consumes the new inspection result
(clean/held/recovery/contract-gap/disconnected); production `--agent` still
passes nil backend and reports `BackendUnavailable`.
New Delphi source fixtures: `RL.PrintAgentV2ContractTests` (22) and
`RL.PrintAgentStartupV2Tests` (10) = **32 new methods**, preserving prior 448
= **480 authored (423 unit/57 integration), zero executed**. Isolated native
Firebird 5.0.4 qualification: **76 new013 outcomes + 9 separately counted
regression outcomes PASS, 0 failed/skipped**; fresh 001-013, genuine 012->013
upgrade/rollback/injected-failure, grant/security, identity/read/state/recovery/
supersession/race outcomes recorded in R1 evidence. No P05-E backend, physical
printing, shared DB or Delphi execution occurred. Historical P05-D baseline
below is retained.

---

Date: 2026-12-21. Branch: `codex/phase-05d-background-print-agent`.
Base checkpoint: `037d97189896cc5fc907870f9e0d54d193d038f7`
(`feat(p05c): add deterministic mock printer backend and recovery tests`).
Source-only implementation; no P05-D commit/push/merge, compiler/DUnitX,
shared Firebird, production activation, physical printer/spooler/USB, service
registration, UI or P05-E backend work.

## New/modified source

Application (no VCL/Windows/FireDAC/USB references):
- `src/application/RL.PrintAgentConfig.pas` - validated agent configuration,
  profile/role/epoch/identity/generation/profile/interval/timeout bounds and
  heartbeat window compatibility.
- `src/application/RL.PrintAgentLifecycle.pas` - explicit 16-state lifecycle,
  permitted transitions, `CanProcess`/`IsTerminal` and stable state codes.
- `src/application/RL.PrintAgentDiagnostics.pas` - bounded diagnostic event ring,
  kind codes, sequence assignment and sanitized bounded text.
- `src/application/RL.PrintAgentStatus.pas` - thread-safe status snapshot tracker
  and attempt-outcome code mapping.
- `src/application/RL.PrintAgentPorts.pas` - queue connection capability/startup
  inspection ports, injectable cancellation/delay, `TEventAgentDelay` (OS event
  wait, no `Sleep`), production `TSystemUtcClock`.
- `src/application/RL.PrintAgentQueueContract.pas` - exact 009/012 procedure
  descriptors/signatures/transactions, capabilities, numeric Firebird error
  mapping, stock geometry helper and protected-read hash/proof/profile parser
  that reports missing identity rather than inventing it.
- `src/application/RL.PrintAgentRuntime.pas` - lifecycle/startup/heartbeat/
  single-iteration/background loop/graceful shutdown orchestration, nil-backend
  `BackendUnavailable`, contract-gap/recovery fail-closed states, diagnostics,
  status and no automatic replay.
- `src/application/RL.PrintRecovery.pas` - added `qekContractGap` and propagation
  of queue error kind into `TPrintAttemptResult`; preserved P05-C behavior/tests.

Infrastructure/production:
- `src/infrastructure/RL.FireDACPrintAgentQueue.pas` - preserved diagnostic
  factory and added connection/factory implementing `IPrintAgentQueueConnection`
  against real 009/012 procedures with short explicit transactions, numeric
  error mapping, metadata/BLOB fetch and fail-closed contract-gap Claim refusal.
- `src/infrastructure/RL.PrintAgentConfigFile.pas` - local INI agent config reader
  combining existing `[Database]` profile with `[Agent]` keys and validation.
- `src/printagent/RadhePrintAgent.dpr` - preserved `--check-database`,
  `--heartbeat`, `--probe-claim`; added `--agent` composing runtime with nil
  backend and explicit `BackendUnavailable`/`ContractGap` reporting; replaced
  diagnostic `Sleep` with injectable delay; no mock/qualification references.

Tests/qualification (authored, unexecuted):
- `tests/qualification/RL.AgentTestDoubles.pas` - deterministic host lock,
  queue connection/factory wrapper, injected failures, startup inspection and
  deterministic/blocking delay using events (no Sleep).
- Five unit fixtures: `RL.PrintAgentConfigTests.pas` (15),
  `RL.PrintAgentLifecycleTests.pas` (14),
  `RL.PrintAgentQueueContractTests.pas` (16),
  `RL.PrintAgentDiagnosticsStatusTests.pas` (14),
  `RL.PrintAgentRuntimeTests.pas` (33) = **92 new authored methods**.
- Registered in `tests/unit/RadheFoundationTests.dpr` with guard
  `Results.PassCount <> 391`. Total authored now **448** = 391 unit +57
  integration; zero Delphi methods executed/discovered.

## Protected adapter gap

`docs/evidence/P05D-queue-adapter-mapping.md` records exact real 009/012
procedure mappings and the blocking gaps: missing job/dispatch/copy/revision
identity outputs, no attempt-state-by-ID procedure for agent role, and no
direct stale-in-flight inspection projection. Claim is refused before mutation
with `qekContractGap`; `AttemptState` raises `qekContractGap`; FireDAC
capabilities omit `aqcSubmissionIdentity`/`aqcAttemptStatus`; production nil
backend separately yields `BackendUnavailable`. No schema/migration workaround
was invented.

## Static verification executed

All commands/validators are source/static only; no Delphi/FireDAC/native/runtime
execution in P05-D. Results and exact file inventory are recorded in
[P05D exit review](P05D-exit-review.md). Prior P05-C 28 native outcomes and R2
168 native outcomes remain historical evidence and are not counted as P05-D
runtime passes.

## Deferred runtime qualification

See [P05D deferred runtime register](P05D-deferred-runtime-register.md). Full
protected queue processing remains blocked pending separately approved contract
resolution; Delphi 12 Win64/DUnitX (448 authored methods), real FireDAC adapter,
Windows mutex, background thread/event behavior, P05-E Windows backend, LAN,
restore rehearsal and physical printing remain deferred or outside scope.

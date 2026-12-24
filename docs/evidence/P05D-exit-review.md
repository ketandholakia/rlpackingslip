# P05-D exit review

**P05-D BLOCKED — PROTECTED AGENT QUEUE IDENTITY/STATE CONTRACT GAP; SOURCE ORCHESTRATION COMPLETE — AWAITING OPERATOR REVIEW AND RUNTIME QUALIFICATION**

Date: 2026-12-21. Branch: `codex/phase-05d-background-print-agent`.
Base checkpoint: `037d97189896cc5fc907870f9e0d54d193d038f7`
(`feat(p05c): add deterministic mock printer backend and recovery tests`).
P05-D changes remain uncommitted for operator review; no push/merge.
No toolchain discovery, Delphi compiler/DUnitX, shared Firebird, production
database/spooler/printer/USB access, service/startup registration, production
activation, P05-E UI or Windows backend implementation occurred.

## Status and blocker

Source lifecycle/configuration/ownership/worker/heartbeat/startup/shutdown/
diagnostics/status and FireDAC procedure mapping are authored and statically
checked. **Full protected queue processing is blocked** because existing
009/012 role-permitted procedures do not expose immutable
`JOB_ID/DISPATCH_ID/COPY_NUMBER/DISPATCH_REVISION`, attempt state by attempt ID,
or stale in-flight inspection to `RL_AGENT`. The adapter advertises missing
capabilities and refuses `Claim` with `qekContractGap` before calling
`RL_PRINT_CLAIM` (no orphan `SUBMITTING` row, no fabricated values). Production
`RadhePrintAgent.dpr --agent` independently passes a nil backend because the
P05-E Windows printer backend does not exist and reports explicit
`BackendUnavailable`; no mock is linked into production. Resolving the protected
gap requires separate operator approval for a protected contract/migration and
runtime qualification; no workaround was added.

## Delivered outcomes

1. Explicit 16-state lifecycle with guarded transitions and stable outcome codes.
2. Validated agent configuration/profile/epoch/identity/generation/profile/
   intervals/timeouts/downloaded INI reader; invalid config fails before host
   ownership.
3. Preserved host-mutex lease acquired before queue connection and released
   after worker/connection shutdown; busy host and failed open release/deny
   correctly.
4. Extended FireDAC adapter and connection factory mapping real 009/012
   procedures for heartbeat/probe/next/read/arm/finish/receipt with short
   read/write transactions, numeric error mapping and fail-closed gap refusal;
   existing diagnostic heartbeat/probe factory preserved.
5. Cancellable runtime with callable deterministic `RunSingleIteration`, optional
   background `RunLoop`/`StartBackground`, injectable clock/cancellation/delay,
   OS-event delay (no Sleep loop), heartbeat scheduling/stale-window ownership
   check and no auto retry/replay/failover.
6. Startup capability/startup inspection gates, queue-held/recovery-required/
   contract-gap/disconnected states, graceful idempotent `Stop`, bounded
   shutdown wait without forced worker termination and reverse resource release.
7. Bounded diagnostics ring and locked status snapshot with lifecycle, backend/
   contract/queue/recovery flags, heartbeats/iterations/attempt outcomes and
   clean-shutdown marker.
8. 92 new meaningful deterministic unit methods across five fixtures (15 config,
   14 lifecycle, 16 queue contract, 14 diagnostics/status, 33 runtime), all
   registered; prior 356 methods preserved -> **448 authored (391 unit/57
   integration), zero executed**. No Sleep in new code/tests/qualification/DPR.
9. Required evidence, risk register, ADR-020, backlog, compatibility matrix,
   implementation plan/test matrix/architecture/risk/deferred updates authored.

## Runtime debt (not claimed PASS)

- Protected 009/012 agent contract gap requires separately approved forward
  contract/migration and native/Delphi qualification.
- Delphi 12 Win64 clean Debug/Release builds and discovery/execution of all 448
  authored methods remain unexecuted; no compiler verification or RTTI count.
- Real FireDAC adapter parameter/BLOB/metadata/NOWAIT/commit-loss/error behavior
  and real 009/012 procedure outcomes unexecuted.
- Windows mutex cross-session/ACL/thread ownership, background thread/event
  lifetime, shutdown timeout/join behavior and destructor ordering unexecuted.
- Real startup stale-SUBMITTING inspection unavailable through 009/012.
- P05-E Windows driver/spooler backend, actual LAN interruption, restore
  rehearsal, VCL Print Center and approved physical printer/fiducial/proof
  qualification remain deferred/outside P05-D.

## Static verification results

All executed commands reported **EXIT 0** (static inspection only; no Delphi,
DUnitX, FireDAC/native or physical runtime execution):

- `tools/validate_bundle.py` - 5 schemas, 5 fixtures, 15 negative controls, 6
  packing fixtures, 39 backlog rows/prompt/spec coverage.
- `tools/validate_p05d.py` - migrations 001-012 unchanged; new application
  units independent of VCL/Windows/FireDAC/USB; lifecycle/config/heartbeat/
  worker/shutdown/status/diagnostics markers; FireDAC adapter maps all seven
  permitted 009/012 procedures and contains fail-closed `qekContractGap` Claim
  refusal/no direct SQL/no supervisor calls; no mock/qualification in `src/` or
  production DPR; nil-backend production explicit `BackendUnavailable`; no
  `Sleep(` in new app/qualification/tests/production DPR; 92 new fixture methods
  exact/registered/unique; 448 total (391 unit/57 integration); deliverables and
  class method definitions checked.
- `tools/validate_p05c.py`, `tools/validate_p05b_r1.py`,
  `validate_p05b_r2.py`, `validate_p05b_contract_review.py` - historical
  contracts/migrations preserved; cumulative authored count updated to 448.
- `tools/validate_p05a.py`, `validate_p05a_r2.py`, `validate_p05a_r2b.py`,
  `validate_p05a_r3.py` - preserved baselines/grants.
- `tools/qualify_p05a_r4.py source` - 10 DPR targets; 448 authored tests;
  67 P05-A.
- Python verifier tests (`tools/test_qualify_p05a_r4.py`) - 6/6 pass (Python
  report-safety tests only, not Delphi).
- Evidence-link check - 4 relative links in P05D docs/ADR-020 checked, 0
  missing; AST parsing all Python tools/integration.
- `git diff --check` - clean; working tree inventory = 44 paths (16 modified
  tracked + 28 untracked new).

## Changed-file inventory (44 paths)

Modified tracked paths (16):
- `backlog.csv`
- `docs/evidence/P00-compatibility-matrix.md`
- `docs/evidence/P05-implementation-plan.md`
- `docs/evidence/P05-print-agent-architecture.md`
- `docs/evidence/P05-test-matrix.md`
- `docs/evidence/P05B-deferred-runtime-register.md`
- `docs/evidence/P05B-risk-register.md`
- `src/application/RL.PrintRecovery.pas`
- `src/infrastructure/RL.FireDACPrintAgentQueue.pas`
- `src/printagent/RadhePrintAgent.dpr`
- `tests/unit/RadheFoundationTests.dpr`
- `tools/qualify_p05a_r4.py`
- `tools/validate_p05b_contract_review.py`
- `tools/validate_p05b_r1.py`
- `tools/validate_p05b_r2.py`
- `tools/validate_p05c.py`
(Note: the 16 tracked modifications above plus 28 new paths = 44 total; exact
list is recorded in the static capture.)

Untracked new paths (28):
- `adr/ADR-020-background-agent-lifecycle-and-queue-contract-gap.md`
- `docs/evidence/P05D-agent-architecture.md`
- `docs/evidence/P05D-baseline-review.md`
- `docs/evidence/P05D-deferred-runtime-register.md`
- `docs/evidence/P05D-exit-review.md`
- `docs/evidence/P05D-heartbeat-and-ownership.md`
- `docs/evidence/P05D-implementation-plan.md`
- `docs/evidence/P05D-implementation-report.md`
- `docs/evidence/P05D-lifecycle-state-machine.md`
- `docs/evidence/P05D-queue-adapter-mapping.md`
- `docs/evidence/P05D-risk-register.md`
- `docs/evidence/P05D-shutdown-and-recovery.md`
- `docs/evidence/P05D-test-matrix.md`
- `src/application/RL.PrintAgentConfig.pas`
- `src/application/RL.PrintAgentDiagnostics.pas`
- `src/application/RL.PrintAgentLifecycle.pas`
- `src/application/RL.PrintAgentPorts.pas`
- `src/application/RL.PrintAgentQueueContract.pas`
- `src/application/RL.PrintAgentRuntime.pas`
- `src/application/RL.PrintAgentStatus.pas`
- `src/infrastructure/RL.PrintAgentConfigFile.pas`
- `tests/qualification/RL.AgentTestDoubles.pas`
- `tests/unit/RL.PrintAgentConfigTests.pas`
- `tests/unit/RL.PrintAgentDiagnosticsStatusTests.pas`
- `tests/unit/RL.PrintAgentLifecycleTests.pas`
- `tests/unit/RL.PrintAgentQueueContractTests.pas`
- `tests/unit/RL.PrintAgentRuntimeTests.pas`
- `tools/validate_p05d.py`

No migrations 001-012, generated executables/DB/backup/logs/credentials,
production mock references or `.venv` are changed/tracked.

## Proposed P05-D checkpoint (not executed)

No commit is made or requested while the protected contract gap remains open.
If the operator accepts this blocked source checkpoint, proposed message:
`feat(p05d): add background print agent lifecycle and fail-closed queue adapter`
(subject to operator decision on contract-gap remediation).

## Exit stop

Stop after this exit review for operator review; do not activate production
submission, modify migrations, call supervisor-only procedures from the agent,
bind mocks to production, or begin P05-E without separate authorization.

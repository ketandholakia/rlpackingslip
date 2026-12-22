# P05-D risk register

## P05-F update (2026-12-22)

P05-F adds the Print Center VCL UI and UI-independent controller/queue/recovery
layers reusing P05-B services and existing protected reads/observation. Current
authored inventory is **684 methods (627 unit/57 integration), zero executed**.
Production composition uses default disabled policy and unavailable binding;
queue job-index/dispatch-number/product-code/binding/heartbeat graceful gaps are
documented honestly; no migration, table grant, mock production path or
printing activation. See `P05F-risk-register.md` and `P05F-exit-review.md`.

## P05-E update (2026-12-22)

P05-E adds the source-only Windows driver/GDI backend behind injectable
`IWindowsPrintApi`/`IWindowsPrintJobSession` ports, with a qualification-only
fake API under `tests/qualification/`. Production `RadhePrintAgent.dpr` still
passes nil backend and reports `BackendUnavailable`; unqualified backend
construction defaults to `QualificationRequired` with no Windows API calls.
Production printing remains disabled; 109 new authored tests (589 total =
532 unit/57 integration) remain unexecuted. See
`P05E-risk-register.md`, `P05E-deferred-runtime-register.md` and
`P05E-exit-review.md`; no hardware/runtime PASS is claimed.

## P05-D-R1 update (2026-12-21)

| ID | Updated disposition | Required handling |
|---|---|---|
| D-RISK-01 / R1-01 | **REMEDIATED in source by forward migration 013** (`RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2`, `RL_PRINT_ATTEMPT_STATE`, `RL_PRINT_RECOVERY_LIST`); isolated native fresh/upgrade/contract/grant/recovery/race checks passed (76 new + 9 regression separate) | Delphi/FireDAC runtime qualification remains deferred; keep 001-012 unchanged; preserve no-fabrication/no-base-grant guards |
| D-RISK-03 | Claim now validates complete identity outputs before commit; V2 procedure fails statement/transaction before orphan; adapter validates before commit; `missing_identity_*_rollback` native checks show zero submission/fence/audit rows | Runtime must still fail closed on incomplete/mismatched responses; `qekContractGap` retained for general protection |
| D-RISK-07 | Updated inventory **480 authored (423 unit/57 integration), zero executed**; 32 new R1 unit methods preserve prior 448 | No Delphi/runtime PASS claim; `P05D-R1-deferred-runtime-register`/native evidence separate |
| D-RISK-08 | Startup recovery now inspects 013 recovery list; stale claimed-unarmed/armed/UNKNOWN/hold/cross-agent/historical ownership native checks passed; no auto-replay | Real adapter/runtime startup and P05-E backend still deferred |
| D-RISK-09 | No production mock; static validators check isolation and new contract mapping | P05-E readiness still blocked by missing qualified Windows backend and runtime qualification |

Historical P05-D pre-remediation table preserved below:

Date: 2026-12-21. Branch: `codex/phase-05d-background-print-agent`.

| ID | Risk / evidence | Required handling |
|---|---|---|
| D-RISK-01 | **Protected agent queue contract gap**: 009/012 procedures available to `RL_AGENT` do not expose job/dispatch/copy/revision identity, attempt state by ID or stale-in-flight inspection. | Adapter fails closed with `qekContractGap` before claim mutation; runtime enters `CONTRACT_GAP`; no fabricated IDs/base-table grants/migration. Requires separate operator-approved forward contract change and native/runtime qualification. |
| D-RISK-02 | Production agent could appear capable without a qualified Windows backend. | Runtime requires non-nil backend; production DPR passes nil and reports explicit `BackendUnavailable`; P05-E Windows backend remains absent. |
| D-RISK-03 | Claim could be committed before missing identity is discovered, leaving an orphan SUBMITTING row. | `Claim` refuses before `RL_PRINT_CLAIM` when required outputs are unavailable; `ProbeClaim` remains rollback-only diagnostic; static validator checks fail-closed marker and procedure mapping. |
| D-RISK-04 | Heartbeat/probe could be retried or treated as ownership/failover authority. | Heartbeat failure is not retried in-iteration; no failover/release/replay; tests cover disconnected/recovery/held outcomes; server generation/epoch remains authoritative. |
| D-RISK-05 | Background thread or shutdown timeout could force-terminate during I/O or leak host lease/connection. | Cancellation is cooperative via event/delay; Stop waits for settlement, joins worker and releases processor/connection/lease in order; no `TThread.Terminate` or Sleep loop; runtime remains uncompiled/unexecuted. |
| D-RISK-06 | Tests depend on real timing or mock-only behavior. | Injectable clock/delay/cancellation, explicit TEvent and deterministic doubles; no Sleep; deadline waits only as deadlock safety. Real Windows/FireDAC/LAN/physical behavior remains deferred. |
| D-RISK-07 | All 92 new tests and 448 total authored methods remain unexecuted. | Report authored vs executed separately; no PASS claim for Delphi/runtime; toolchain/runtime qualification deferred. |
| D-RISK-08 | Startup recovery probe reports clean while stale SUBMITTING exists in edge cases if capabilities were later extended without inspection contract. | `InspectStartup` explicitly reports contract gap while required capabilities missing; any future capability addition must supply protected inspection semantics and tests before enabling processing. |
| D-RISK-09 | Production/qualification mock isolation could regress. | Mock/doubles only under `tests/qualification/`; `tools/validate_p05d.py` rejects mock/qualification references in `src/` and production DPRs. |

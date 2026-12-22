# P05-F-R3 test matrix

**P05-F-R3 AUTHORED TESTS: 788 TOTAL (731 UNIT + 57 INTEGRATION), ZERO DELPHI EXECUTIONS**

Date: 2026-12-22. All 780 prior authored methods are preserved. Eight new
deterministic methods were added; no Delphi compiler, DUnitX runner, FireDAC
connection, Firebird database, spooler or printer was executed for this table.

## New R3 regression methods

| Fixture / file | Method | Requirement covered |
|---|---|---|
| `TPrintCenterRemediationTests` / `RL.PrintCenterRemediationTests.pas` | `QueueRefreshDeniedForUnsupportedRole` | Queue list/detail require search/preview authority; admin/unknown denied with zero reader calls |
| same | `QueueAuthorizationChangeInvalidatesToken` | Queue auth change cancels token, rejects stale apply, clears cached page |
| same | `PreparedReplacementRevalidatesBinding` | Final prepared submission revalidates binding; revocation blocks enqueue, clears prepared handle and requires recovery readback |
| same | `PreparedReplacementBlockedByQueueHold` | Final prepared submission re-reads queue hold; held queue blocks enqueue while preserving pending |
| same | `AuthorizationChangeInvalidatesPreparedRequest` | Controller auth change clears prepared UUID and requires recovery; no enqueue |
| same | `BindingChangeRejectedWhilePrepared` | Binding substitution while prepared returns busy; original binding and prepared handle retained |
| same | `SameAuthorizationKeepsPreparedRequest` | Same authorization retains prepared state and submits once successfully |
| `TPrintAgentRuntimeTests` / `RL.PrintAgentRuntimeTests.pas` | `StopReturnsOnTimeoutAndJoinsAfterRelease` | Bounded timeout returns, lease retained, later join releases lease, unclean shutdown reported |

## Preserved coverage relevant to R3

- Existing Print Center selection/preview/queue/recovery/binding/status tests
  remain unchanged in count and names (all 780 prior methods).
- Existing agent runtime/queue contract/status/config/lifecycle/hardware mock
  tests remain preserved (runtime fixture increases 33 -> 34 methods).
- Existing migration/lease/idempotency/unknown/no-replay tests remain intact.

## Static validation coverage (no Delphi execution)

`tools/validate_p05f_r3.py` verifies:
- baseline 001-015 catalog entries/checksums and migration 015 SHA-256;
- `RunAsync` starts worker and cleans up failure;
- bounded agent timeout returns before join, destructor skips unsafe free,
  iteration checks cancellation, diagnostics use lock, no forced `Terminate`;
- controller prepared-submission revalidation/ordering/invalidation/replay and
  auth/binding prepared-state guards;
- queue refresh authorization and token invalidation, recovery action allowlist;
- exact FireDAC 013/006/008 parameter names and read-only transport/transaction
  flags;
- VCL/startup worker `WaitFor` ordering;
- test registration, 7 + 1 new methods, 731 unit/57 integration/788 total and
  731 foundation pass guard, prior 780 methods retained;
- no production mock/fake/qualification bypass, no `SubmissionQualified :=
  True`, production policy disabled composition, evidence/register/backlog
  presence.

## Deferred execution matrix (not PASS)

| Area | Status |
|---|---|
| Delphi 12 Win64 Debug/Release compile | **DEFERRED** |
| DUnitX execution of 788 authored methods | **DEFERRED** (zero executed) |
| FireDAC parameter/read-only/runtime adapters | **DEFERRED** |
| VCL async/status/visual/DPI/theme/keyboard/accessibility | **DEFERRED** |
| Real LAN/restore rehearsal | **DEFERRED** |
| TSC TTP-384MT Windows backend/spooler/USB/physical output | **DEFERRED** |
| Physical printer acceptance | **NOT RUN / NOT AUTHORIZED** |

Static source validation is not a substitute for compiled, runtime, database
or physical acceptance.

## P05-F-R3B follow-up mutation (2026-12-22)

The 8 R3 methods above are preserved. R3B adds 2 focused methods (total 790 =
733 unit + 57 integration, zero executed): `PreparedReplacementInvalidatedAfterSupersededDispatch`
in `TPrintCenterRemediationTests` (now 8 methods) and
`DestructorJoinsTimedOutWorkerAfterRelease` in `TPrintAgentRuntimeTests` (now
35 methods). Negative controls and runtime-package synthetic checks are
documented in [P05F-R3B negative controls](P05F-R3B-validator-negative-controls.md).

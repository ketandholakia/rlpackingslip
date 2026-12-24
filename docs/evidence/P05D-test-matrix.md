# P05-D test matrix and authored inventory

Date: 2026-12-21. All P05-D tests are authored source and **unexecuted**. No
Delphi compiler/DUnitX execution, FireDAC runtime, shared Firebird, physical
printer/spooler/USB or P05-E operation occurred. No new native P05-D script was
executed; prior P05-C 28 and R2 168 native outcomes remain historical evidence.

## New authored Delphi methods

| Fixture | New methods | Focus |
|---|---:|---|
| `RL.PrintAgentConfigTests.pas` (`TPrintAgentConfigTests`) | 15 | deterministic defaults, RL_AGENT profile, canonical epoch, agent/host identity bounds/chars, positive generation/profile, poll/heartbeat/reconnect/timeout/diagnostic bounds, three-interval heartbeat window |
| `RL.PrintAgentLifecycleTests.pas` (`TPrintAgentLifecycleTests`) | 14 | stopped start, startup path, polling/processing cycle, invalid transitions, try-transition, gating, terminal states, backend unavailable, contract gap, recovery/disconnected/paused/faulted paths, stable codes |
| `RL.PrintAgentQueueContractTests.pas` (`TPrintAgentQueueContractTests`) | 16 | exact 009/012 procedure descriptors/signatures/transactions, supported/required capabilities, numeric error mapping, stock geometry orientation/rotation, snapshot/proof/profile parser and hash/proof/label/profile/queue mismatch rejection, explicit missing-identity report, withheld supervisor procedures |
| `RL.PrintAgentDiagnosticsStatusTests.pas` (`TPrintAgentDiagnosticsStatusTests`) | 14 | stable diagnostic codes, monotonic sequence, bounded ring, safe text sanitization, clear/range/capacity guards, status lifecycle/backend/contract/queue/heartbeat/iteration/shutdown/attempt counters, attempt outcome codes |
| `RL.PrintAgentRuntimeTests.pas` (`TPrintAgentRuntimeTests`) | 33 | nil backend `BackendUnavailable`, invalid config, busy host, failed open lease release, missing capability/startup recovery/held/unavailable/disconnected paths, successful ownership start, no-candidate, submission, failed-safe, unknown no-replay, two-attempt serial processing, claim/authorization/heartbeat failures, injected-clock heartbeat schedule, background cancellation, graceful/idempotent stop, diagnostics, status counters, immediate cancellation/no-Sleep event delay |
| **P05-D new/authored** | **92** | all registered in `RadheFoundationTests.dpr` |

Total authored after P05-D: **448** = **391 unit** + **57 integration**
(previous 356 preserved; P05-D adds 92 unit methods). Foundation runner guard
is now `Results.PassCount <> 391`. Executed Delphi count remains **0**.

## Deterministic safeguards

- Test-only doubles live in `tests/qualification/RL.AgentTestDoubles.pas` and
  reuse P05-C `TMockPrintQueue`/`TMockPrinterBackend`/`RL.PrintTestFixtures`.
- No `Sleep(` in P05-D application units, qualification doubles, tests or
  production DPR; background cancellation uses explicit `TEvent` and injectable
  `IPrintAgentDelay`/`IPrintAgentCancellation`; clock is `TMockPrinterClock`.
- Static validator `tools/validate_p05d.py` checks fixture registration, exact
  method counts/uniqueness/implementations, production mock isolation, required
  procedure mapping, no-Sleep, migrations 001-012 unchanged and deliverables.
- P05-D runtime tests use only deterministic mock queue/backend; they do not
  qualify real FireDAC procedure parameter/BLOB behavior, Windows mutex or
  physical output and are not executed here.

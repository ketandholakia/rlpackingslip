# P05-D implementation plan

Date: 2026-12-21. Branch: `codex/phase-05d-background-print-agent`.
Approved scope: source-only background print agent, protected FireDAC agent
queue adapter mapping, lifecycle/recovery/shutdown orchestration, deterministic
tests and static verification. No migration, schema/shared Firebird change,
compiler/DUnitX execution, real printer/spooler/USB access, service/startup
registration, UI or P05-E Windows backend work.

## Stages

1. **Baseline and contract review** - verify the P05-C checkpoint commit, inspect
   P05-C contracts/mock infrastructure, the existing agent skeleton, host mutex,
   FireDAC connector and protected 009/012 signatures/grants; record the
   protected-surface identity/state gaps (`P05D-baseline-review.md`).
2. **Application models and ports** - add validated `TAgentConfiguration`, explicit
   `TPrintAgentLifecycle`, diagnostic event model, status snapshot tracker,
   injectable cancellation/delay/UTC clock ports, protected procedure descriptor
   and read-parsing contract helper, and `TPrintAgentRuntime` with startup
   inspection, heartbeat scheduling, single-iteration worker and graceful stop.
3. **FireDAC adapter mapping** - extend `RL.FireDACPrintAgentQueue` to implement
   the new connection/factory seam over real 009/012 stored procedures with
   explicit short read/write transactions, numeric error mapping and fail-closed
   `qekContractGap` refusal for unavailable identity/state outputs. Preserve the
   existing diagnostic heartbeat/probe interfaces.
4. **Production composition isolation** - add agent INI reader, wire
   `RadhePrintAgent.dpr` `--agent` runtime path with `nil` backend (explicit
   `BackendUnavailable`), remove the diagnostic `Sleep` loop, keep production
   roots free of mock/qualification references, preserve existing diagnostic
   commands.
5. **Deterministic tests** - add at least 60 meaningful authored DUnitX methods.
   Actual addition: **92** methods across five unit fixtures (config 15,
   lifecycle 14, queue contract 16, diagnostics/status 14, runtime 33), using
   P05-C mock printer/queue plus test-only qualification doubles. No `Sleep`
   synchronization; explicit events/deterministic delay/clock.
6. **Static verification and exit review** - add `tools/validate_p05d.py`,
   update cumulative validators/counts, update backlog/risk/architecture and
   required evidence; run static checks only and stop for operator review.
   Because the protected 009-012 surface lacks required identity/state outputs,
   the exit status is blocked for production/full queue processing rather than
   claiming complete runtime integration.

## Non-goals and safeguards

No new migration or schema change; no production backend; no mock inside `src/`
or production DPR; no claim mutation before a valid identity contract; no
automatic retry/replay/failover; no physical printer/spooler access; no P05-E
UI/backend implementation; no P05-D commit/push/merge.

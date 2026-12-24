# P05-C implementation plan

Date: 2026-12-21. Branch: `codex/phase-05c-mock-printer-recovery`.
Approved scope: mock printer backend, failure injection, recovery test
infrastructure, applicable static and isolated native verification. Delphi runtime
qualification remains deferred. No P05-D implementation, UI, migration, shared
Firebird or physical printer work.

## Stages

1. **Contract review** — read P05 state machine, failure matrix, backend plan,
   queue procedures 009-012, agent skeleton, immutable proof stack and T05 tests;
   reuse existing contracts and record baseline (`P05C-baseline-review.md`).
2. **Hardware-independent backend contracts** — add `RL.PrintFailureInjection`
   (13 named failure points, injector/barrier interfaces), `RL.PrintBackend`
   (availability/capability, immutable submission request, receipt/outcome,
   observation, cancellation, clock/backend interfaces, validation) and
   `RL.PrintRecovery` (existing-queue agent/supervisor ports, attempt processor,
   recovery coordinator). No VCL/Windows/FireDAC/Firebird/USB dependency.
3. **Test-only qualification infrastructure** — implement deterministic mock
   clock/injector/barrier/printer backend and deterministic queue port double in
   `tests/qualification/`; record logical/label/copy/attempt/dispatch/correlation/
   proof/profile/sequence/acceptance/returned outcome without customer fields.
4. **Failure injection and recovery orchestration** — cover all 13 named points
   with explicit barriers (no Sleep-based timing), handle rollback/interruption/
   commit uncertainty, conservative UNKNOWN/FAILED_SAFE rules, elite stale
   fence/generation/epoch rejection, hold/reconcile/release, restore rotation,
   cancellation, supersession and replacement linkage.
5. **DUnitX source** — author 77 new methods across backend (27), recovery (40)
   and batch (10) fixtures; register in foundation runner; preserve prior 279;
   no Delphi execution.
6. **Native contract verification** — add optional `tests/integration/qualify_p05c.py`
   using only verified disposable R3 Firebird infrastructure and active 001-012;
   execute 28 focused native queue/recovery outcomes (no Delphi mock execution
   claimed).
7. **Static verification and exit review** — run bundle/migration/P05-A/P05-B/
   P05-C validators, source inventory, isolation, link, diff and evidence checks;
   record remaining runtime debt and stop for operator review.

## Non-goals / guards

No production mock selection, no Windows/TSPL backend, no real spooler/USB,
no printer calibration/print, no queue claim loop wiring in production agent, no
new schema migration, no P05-D work, no P05-C commit until operator review.

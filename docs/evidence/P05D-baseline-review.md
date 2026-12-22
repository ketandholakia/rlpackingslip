# P05-D baseline review

Date: 2026-12-21. Repository: `D:\github\RLpackingslip`. Branch:
`codex/phase-05d-background-print-agent`. Base HEAD:
`037d97189896cc5fc907870f9e0d54d193d038f7` (`feat(p05c): add deterministic mock printer backend and recovery tests`).
The prior 35-path P05-C checkpoint was staged and committed only as authorized;
no push or merge occurred. No unrelated repository, toolchain discovery, Delphi
compiler/DUnitX execution, shared Firebird change, production database access,
Windows spooler/printer/USB operation or P05-E work was performed.

## Accepted baseline reused

- Active migrations **001-012** are preserved byte-for-byte against
  `database/baseline-p05b-r2.json`; no migration is added by P05-D.
- P05-A/P05-B/P05-C evidence, source and test methods remain historical baseline.
  The authored inventory before P05-D is 356 methods: 299 unit + 57 integration.
- P05-C supplies hardware-neutral `IPrinterBackend`, `IPrinterClock`, failure
  injection, `IPrintAgentQueuePort`, `IPrintQueueSupervisorPort`,
  `TPrintAttemptProcessor`, `TPrintRecoveryCoordinator` and test-only mock
  printer/queue/fixtures under `tests/qualification/`.
- P05-A agent skeleton supplies `IPrintAgentHostLock`/`IPrintAgentLease`,
  `RL.WindowsPrintAgentLock` (machine-wide host mutex), verified FireDAC
  connection factory and diagnostic heartbeat/probe commands in
  `RadhePrintAgent.dpr`.
- Protected 009/012 procedures available to `RL_AGENT`:
  `RL_PRINT_HEARTBEAT(P_GENERATION, P_EPOCH)`,
  `RL_NEXT_ATTEMPT(P_GENERATION)`,
  `RL_PRINT_CLAIM(P_ATTEMPT_ID, P_GENERATION, P_EPOCH)`,
  `RL_PRINT_READ(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE)`,
  `RL_PRINT_ARM(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE, P_BINDING)`,
  `RL_PRINT_FINISH(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE, P_STATE,
  P_QUEUE, P_TAG, P_SPOOL, P_BYTES, P_ERROR)` and
  `RL_PRINT_RECEIPT(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE)`.
  No base-table DML/SELECT grant exists for `RL_AGENT` beyond
  `SCHEMA_MIGRATION`.
- Supervisor-controlled procedures (`RL_PRINT_CANCEL`, `RL_PRINT_RECOVER`,
  `RL_PRINT_RECONCILE`, `RL_PRINT_RELEASE`, `RL_PRINT_ROTATE`) are not exposed
  to the agent role and must not be called by the background agent.

## Contract review findings

The P05-C queue contract requires immutable job/dispatch/label/copy/profile
identity and attempt-state readback. The existing 009/012 agent surface has
three material gaps:

1. `RL_PRINT_CLAIM` returns only `FENCE_TOKEN`, `BINDING_HASH`, `QUEUE_NAME`;
   `RL_PRINT_READ` returns snapshot/proof/profile JSON and content/proof hashes
   but no `JOB_ID`, `DISPATCH_ID`, `COPY_NUMBER` or `DISPATCH_REVISION`.
   `TQueueClaim`/`TQueuedPrintMaterial` and `TPrintSubmissionRequest` require
   those positive identities; fabricating them would violate traceability.
2. No role-permitted procedure returns attempt state by attempt identity alone.
   `RL_PRINT_RECEIPT` requires the original owner fence/generation/epoch and
   `RL_NEXT_ATTEMPT` returns only an eligible `PREPARED` attempt ID.
3. No agent-readable protected projection reports a stale/in-flight
   `SUBMITTING` attempt independently of heartbeat/next-attempt behavior, so a
   clean startup recovery inspection cannot be proven solely from existing
   procedures.

P05-D therefore implements the full agent lifecycle, validated configuration,
host-lock ownership, cancellable background worker, heartbeat scheduler,
single-iteration seam, startup inspection gate, graceful shutdown, diagnostics
and status models, plus a real FireDAC adapter mapping every permitted procedure
it can call. The adapter **fails closed with `qekContractGap` before mutating a
claim** and reports missing capabilities; the production agent remains
unavailable for submission without P05-E backend and without resolving this
protected contract gap by separate approval. No invented database contract,
migration, mock production backend or silent retry is introduced.

## P05-D scope and guards

- Source only; deterministic unit tests authored and unexecuted; no Delphi
  compile/test execution, no shared/production Firebird, no physical spooler.
- Production `RadhePrintAgent.dpr` receives no mock and no production printer
  backend; explicit `BackendUnavailable` outcome/state/diagnostic is required.
- No VCL calls from worker code; no database transaction spans backend I/O;
  no automatic replay, failover, queue purge, calibration or startup service
  registration.

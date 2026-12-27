# ADR-032: Supervised test backend composition — connecting --test-agent to the real Windows print backend
Status: Proposed — awaiting operator approval (Stage 2B-2, fakes only)

## Context

ADR-030/ADR-031 built the supervised physical test path: the session file
binding, the hash-verified frozen printer profile, the protected queue
contract, the physical test gate (reservations, label limits, ledger, expiry,
host, profile, binding) and the direct-network port rules. The composition still
wired no backend, so `--test-agent` could never send a physical job: the
production composition deliberately stays backend-absent (RL-130). Stage 2B-2
(RL-132) connects the one supervised test label to the real Windows print
backend for the first time through a composition-only unit, without
weakening any production gate. No real printer, driver, Windows queue,
spooler or network access is exercised in this stage; all proof is
fake-based tests plus disposable private-Firebird database suites. Physical
printing remains a separate operator approval.

## Decision

1. **Composition-only provider.** New unit
   `src/infrastructure/RL.PhysicalTestPrintBackend.pas` defines
   `TPhysicalTestBackendProvider` (implements `IPhysicalTestBackendProvider`
   declared in `RL.PrintRecovery`) and `TPhysicalTestDiscoveryRunner`
   (implements `IDiscoveryRunner` declared in `RL.WindowsPrintBackend`).
   Only the supervised `--test-agent` start wires the provider; the
   production composition (`--agent`, normal app start) wires no backend and
   no provider and stays unable to print. The processor constructor accepts
   an optional `BackendProvider` only together with the gate; the provider
   constructor requires the gate, an injectable clock, and a discovery
   runner whenever any budget is positive — every misconfiguration fails
   closed. The provider derives the printer connection approval from the test
   session snapshot, so a USB test session builds the same real backend under
   the session's USB rules (the shared Windows queue named by the frozen
   profile, no direct-address recheck), exactly as a direct-network session
   builds it under the approved-address rules. The approved plan had refused
   USB sessions; this ADR corrects that — a USB test session is approved for
   the same supervised single attempt through the same gate, ledger and
   fail-closed path.
2. **Per-attempt resolution after the gate, before preflight.** Inside
   `TPrintRecoveryProcessor.ProcessNext` the backend is resolved after
   `CheckClaimedAttempt` and `ReadMaterial` succeed and before the
   authorization preflight. The provider reads the frozen printer profile
   from the protected queue read's `ProfileJSON` with `ReadPrinterProfile`
   (strict flat JSON: exact field set, scalars only, duplicates, unknown,
   nested and oversize input refused), checks `ProfileID`, `Revision` and
   `QueueName` against the claim, requires backend `WINDOWS` and
   `Qualified`, and derives the printer connection approval from the test
   session snapshot. On refusal the attempt is finished `FAILED_SAFE`
   (`paoTestModeRefused`) before any capabilities/`OpenJob` call — a safe
   pre-authorization failure with zero backend calls. The backend is used
   only for that attempt's preflight and submit.
3. **Bounded discovery.** `TWindowsPrintBackendOptions` gains
   `PreOpenJobBudgetMs`, `RecheckBudgetMs` and `Runner: IDiscoveryRunner`;
   the backend constructor raises when any budget is positive without a
   runner (fail closed). `DiscoverLive` runs its read-only discovery chain
   under one shared per-attempt pre-OpenJob deadline: expiry before or
   during the runner operation is the safe failure
   `TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED` before `OpenJob` is ever called.
   `RecheckDirectNetworkAfterOpen` (direct-network sessions only, after
   `OpenJob`, before `StartDocument`, per ADR-031) is bounded separately by
   `RecheckBudgetMs`; expiry is the safe refusal
   `TEST_RECHECK_BUDGET_EXHAUSTED` and the opened session is closed safely.
   Budget 0 keeps the previous inline, unbounded behaviour (used by tests
   and any caller that does not opt into bounding).
4. **Detached runner, abandoned operations never joined.**
   `TPhysicalTestDiscoveryRunner.Run` executes the operation on a detached
   anonymous thread when a budget is positive; a result that misses its
   budget is abandoned and never joined (it finishes or dies with the
   process). Closures hold counted interface references (runner, backend,
   API, shared result, completion event), so an abandoned worker can settle
   after the caller released everything without touching freed memory.
   `WaitForIdle` observes pending operations for tests and teardown. Budget
   0 runs the operation inline on the caller thread.
5. **Agent configuration bounds.** `TestPreOpenJobBudgetMs` (default
   12000), `TestRecheckBudgetMs` (default 3000) and `TestAttemptWaitMs`
   (default 60000) are added to the agent configuration, read from the INI
   section. Bounds: budgets 100..120000 ms, wait window 1000..3600000 ms;
   the pre-OpenJob budget must be shorter than
   `HeartbeatStaleMs − TestRecheckBudgetMs` so a bounded attempt can never
   expire the agent's own freshness while it waits for discovery. Zero
   budgets disable bounding (fakes-only tests and the base stage behaviour).
6. **Runtime presence.** `TPrintAgentRuntime.BackendPresent` is true when
   either a backend or a provider is wired; a provider is stored only when
   the gate is also wired (fail closed). The provider is created only in the
   `--test-agent` DPR branch together with the gate and runner.
7. **Exit mapping for the supervised run (testable unit, fail closed on the
   test ledger).** The result-to-exit-code and message mapping lives in the
   application unit `RL.SupervisedTestExit` (`SupervisedTestSettledVerdict`,
   `SupervisedTestWaitExpiredVerdict`); the DPR only prints the verdict and
   assigns its exit code. The test ledger is written before the physical
   send, so it is the witness for every outcome — including outcomes whose
   attempt record was lost to the same database failure (for example
   `AttemptState` failing inside the processor's error handler after the
   backend accepted, which leaves the runtime with a default attempt record).
   The settled rule, applied to every outcome: exit 0 **only when the
   persisted attempt state is `qasSubmitted`**; exit 9 **only when the
   persisted state is `qasFailedSafe` AND the ledger is ready, shows no send
   and is not unresolved**; exit 8 whenever the backend was invoked, the
   ledger shows a send or an unresolved entry, or the ledger is not readable
   — never described as safe and never suggesting a reprint (this includes
   the processed post-receipt interruptions `paoInterruptedAfterReceipt` and
   `paoInterruptedPersistence`, the real `EPrintQueueError` path after
   `Submit`, not only injected failures); exit 1 for a condition with no
   possible send (the ledger proves no send), with no reprint wording;
   `aioContractGap` exits 5; backend unavailability exits 4; the whole
   approved wait window without a settled attempt exits 7, and when the
   window expires while the queue is held the message says the queue is held
   instead of "no attempt was offered". Every settled message carries the
   attempt id, the persisted attempt state and the test ledger
   sent/max/unresolved figures.
8. **No schema, ledger or binding change.** No migration, no ledger-format
   or binding-hash change is made. If one had turned out necessary, the
   stage would have stopped and reported. None was necessary.
9. **Resubmission idempotency (unchanged by this stage, now test-proven).**
   Resubmitting the same request identity returns the existing job and
   creates no new attempt; the unsent reservation keeps counting toward the
   session allowance until a supervisor-linked reprint in a new test
   session. Proven at the database level by a new T06 integration scenario
   and at the unit level by an idempotency test on the gate/queue.

## Consequences and accepted risks

- **First real prints require three independent approvals.** A physical job
  can be sent only when the operator-issued test session is valid and
  unexpired on the exact host, the frozen profile on the queue read matches
  the claimed binding and is qualified, and the session approves the
  connection (USB queue or the exact approved direct-network address).
  Production starts still cannot print at all.
- **Bounded discovery abandons, does not cancel.** A discovery operation
  that misses its budget keeps running on its detached thread; its result
  is discarded, the Windows calls it makes are read-only, and a late
  `StartDocument`-free failure cannot send anything. The budget therefore
  bounds waiting, not the underlying call. A blocked Windows API call still
  pauses heartbeats on the worker thread until it returns (the accepted
  ADR-031 risk, unchanged).
- **The recheck budget is spent after `OpenJob`.** A recheck expiry happens
  between `OpenJob` and `StartDocument`; the opened session is closed with
  exactly one abort and nothing is drawn or sent.
- **An abandoned pre-OpenJob discovery can still hold spooler handles.**
  The pre-OpenJob chain opens nothing (`OpenJob` is not reached), so an
  abandoned discovery cannot leave a spool job; it may hold enumeration
  handles until the call returns, which Windows releases on completion.
- **Session expiry mid-run is safe by construction.** The provider resolves
  per attempt, so an expired or re-bound session is re-checked on the next
  attempt; there is no cached approval to reuse.

## Verification

Fake-based tests only (1001 unit tests total: 913 Stage 2B-1 + 31 Stage
2B-2 tests + 56 supervised-test exit-mapping tests + 1 runtime end-to-end
test; 69 integration tests: 68 unchanged + 1 new T06 scenario): the provider
requires the
gate/clock/runner (fail-closed constructor) and refuses
unqualified, non-Windows or mismatched frozen profiles before any backend
call; the processor resolves the provider only after the claim and material
read, refusing into `FAILED_SAFE` before preflight with zero backend
invocations, and uses the provider backend for preflight and submit when
accepted; a nil backend with a provider is accepted and a provider without
a gate is refused at the runtime; the backend constructor fails closed on a
positive budget without a runner and stays inline with budgets 0; bounded
discovery runs on the runner, accepts when it completes inside the budget,
fails safely with `TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED` when it expires (both
before-start and mid-run expiry), shares one per-attempt deadline across
repeated discovery passes, bounds the recheck separately with
`TEST_RECHECK_BUDGET_EXHAUSTED` (zero `StartDoc` calls, one abort) or
completes the recheck inside its budget with the expected port reads, and
keeps abandoned operations and deferred closures alive through
`WaitForIdle` and post-release settlement; the configuration bounds the
budgets and the wait window and enforces heartbeat headroom; the supervised
exit mapping covers every agent iteration outcome and every print attempt
outcome across all six persisted queue attempt states under the fail-closed
ledger rule (exit 0 only for a persisted SUBMITTED attempt, 9 only for a
ledger-proven FAILED_SAFE stop, 8 whenever a send may have happened, 1 with
no reprint wording for a proven pre-send condition), the ledger
sent/max/unresolved summary line and the held-queue wording; an end-to-end
runtime test drives the processor and runtime with a database that fails
after the backend accepted the label and requires exit 8 with no reprint
wording; the real
discovery runner completes inline for budget 0 and settles abandoned
operations without joining; normal and `--agent` starts remain
backend-absent (`asoBackendUnavailable`, zero backend calls); the T06
database scenario proves the resubmission idempotency and the unsent
reservation accounting. Debug and Release builds, unit suites, disposable
private-Firebird database suites and all project checks are recorded in the
Stage 2B-2 review. Physical printing, driver, spooler and network access
are not tested in this stage. Any deviation requires a superseding ADR.

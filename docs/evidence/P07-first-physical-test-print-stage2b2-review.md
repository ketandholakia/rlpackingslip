# P07 - First physical test printing, Stage 2B-2 review: supervised test backend composition (fakes only)

- Date: 2026-12-27
- Status: IMPLEMENTED, ALL CHANGES UNCOMMITTED - awaiting operator approval. No commit, no push, no merge. The work sits on branch `codex/phase-07-stage-2b2-test-backend` at HEAD `f19ee0d` (the merge of PR #4 into main); 38 modified files and 7 new files are uncommitted (correction round 1 added the exit-mapping unit, its test unit and the result-record template, and deleted the 8 generated `.res` build artifacts that had previously inflated the new-file count - Correction 5; `git status` shows no `.res` file).
- Scope honored: source changes and tests with fakes only. No printer, driver, Windows queue, spooler or network access of any kind; no connection to 192.168.1.122 or any real address; no migration, ledger-format or binding change; production issue/printing not activated; P05-C readiness not implied. The real backend is built only inside the composition unit and only for the supervised `--test-agent` start; nothing in this stage ever executes a real Windows print call.
- Corrections 1-5 from the operator's stage instruction are applied and verified as described below.
- **Operator correction round 1 (applied on top of the verified stage):** (1) the supervised-test exit-code mapping was fixed and extracted - `paoCompletedAfterCommit` (and `paoSubmitted`) exit 0 only when the persisted attempt state is `qasSubmitted`; persisted `qasFailedSafe` exits 9; `qasUnknown` or anything else exits 8 - and the result-to-exit-code AND message mapping now lives in the new testable unit `src/application/RL.SupervisedTestExit.pas`, with new unit tests covering every attempt and iteration outcome across all persisted states; (2) every operator message now carries the attempt id, the persisted state and the test ledger sent/max/unresolved figures, and a held queue says the queue is held instead of "no attempt was offered"; (3) review §6 was rewritten as the ordered operator runbook (below) and the result record template added at `docs/evidence/P07-supervised-test-result-record-template.md`; (4) ADR-032 now states that a USB session also builds the real backend through the session's USB rules; (5) the 8 generated `.res` files were deleted and `git status` shows none.
- **Operator correction round 2 (this revision, duplicate-print fail-closed corrections):** (1) the settled exit mapping now fails closed on the test ledger for **every** outcome — exit 0 only when the persisted state is `qasSubmitted`; exit 9 only when the state is `qasFailedSafe` AND the ledger is ready, shows no send and is not unresolved; exit 8 whenever the backend was invoked, the ledger shows a send or an unresolved entry, or the ledger is not readable (never described as safe, never suggesting a reprint — including `paoInterruptedAfterReceipt`/`paoInterruptedPersistence`, the real `EPrintQueueError` path after `Submit`, not only injected failures); exit 1 for a condition with no possible send, with no reprint wording; (2) the same ledger rule covers `aioDisconnected`/`aioFaulted`/`aioQueueHeld`/every other path — an error after `Submit` (for example `AttemptState` failing inside the processor's error handler) can no longer be reported as "before any attempt"; the new end-to-end runtime test `DatabaseFailureAfterBackendAcceptRequiresUnclearExit` drives the processor and runtime with a database that fails after the backend accepted and requires exit 8 with no reprint wording; (3) runbook step 2 now creates four Firebird users with their own names (`P07_ADMIN`/`P07_SUPERVISOR`/`P07_OPERATOR`/`P07_AGENT`), grants the matching `RL_` roles and inserts the active `APP_USER` rows with the matching `ROLE_CODE` (checked against migration `002_authorization.sql` and the integration fixtures) — without them every action is refused; (4) the runbook safe-stop rules forbid closing/killing/Ctrl+Break of the agent or a spooler restart while a send may be in progress and state that the RL-130 clearing procedure does not exist yet, so after exit 8 or 9 testing stops. All counts, pins, builds, suites and checks were re-run from the corrected tree - see §2 and §7.

Operator corrections applied in this stage:

1. **Correction 1 (idempotency, test-proven).** Resubmitting the same RequestUUID returns the existing job and creates NO new attempt; the ledger still counts the unsent reservation toward the session allowance; a safe refusal is terminal and requires a supervisor-linked reprint in a new test session. Proven at the unit level (`TPhysicalTestModeTests.ResubmissionReusesReservationAndJob`) and at the database level (`RadheT06Integration` scenario 9 `ResubmissionReplaysExistingJobWithoutNewAttempt`).
2. **Correction 2 (operator steps, documented).** The supervised test procedure now names the full role path: label-setup publication requires the `RL_ADMIN` role, issue requires the `RL_SUPERVISOR` role, and the operator steps include the test customer/product/dispatch, the issued slip and the binding hash that the test session must carry. See §6.
3. **Correction 3 (test database by RadheMigrate).** Every disposable test database in the DB-suite evidence is created by the built RadheMigrate tool itself: the empty database is provisioned with only the migration ledger, the tool is invoked as `RadheMigrate.exe --apply <owner-profile.ini> <recovery-evidence.ini> <package-root> [--through N]` with a real backup and rehearsal-restore behind the evidence, and it runs as a private client against the private Firebird process on a random non-3050 port. Hand-run migration SQL no longer appears anywhere in the harness; the only remaining SQL outside RadheMigrate is ledger provisioning, test fixture data, role grants and `gfix` lifecycle. See §2.
4. **Correction 4 (no-print proof).** Normal starts and `--agent` starts remain backend-absent and unable to print: pinned by the runtime tests (`asoBackendUnavailable`, zero backend calls) and by the validator (the DPR's production branch never references a backend or provider; only `--test-agent` wires one). See §1 and §7.
5. **Correction 5 (no forbidden changes).** No migration, no ledger-format change and no binding change was needed; had one turned out necessary the stage would have stopped and reported. The migration baseline stays 001-018, byte-identical (validator-pinned).

## 1. What changed (source, all uncommitted)

### Production source
- `src/infrastructure/RL.PhysicalTestPrintBackend.pas` (new, composition only) - the only production code that builds the real Windows print backend:
  - `TPhysicalTestBackendProvider` implements `IPhysicalTestBackendProvider` (declared in `RL.PrintRecovery`). Its constructor requires the gate (`EPhysicalTestRefused` otherwise), an injectable clock, and a discovery runner whenever any budget is positive - every misconfiguration fails closed. `ResolveBackend` reads the frozen printer profile from the protected queue read's `ProfileJSON` with `ReadPrinterProfile` (strict flat JSON: exact field set, scalars only, duplicates, unknown, nested and oversize input refused), checks `ProfileID`, `Revision` and `QueueName` against the claim, requires backend `WINDOWS` and `Qualified`, derives the printer connection approval from the test session snapshot, and builds `TWindowsPrintBackend` with `TWin32PrintApi` for exactly one attempt. Any refusal returns `False` with a detail string and builds no backend.
  - `TPhysicalTestDiscoveryRunner` implements `IDiscoveryRunner` (declared in `RL.WindowsPrintBackend`). `Run` executes the operation inline for `BudgetMs <= 0`; otherwise on a detached anonymous thread. A result that misses its budget is abandoned and never joined (it finishes or dies with the process); closures hold counted interface references (runner, backend, API, shared result, completion event), so an abandoned worker can settle after the caller released everything without touching freed memory. `WaitForIdle` observes pending operations for tests and teardown. `TRunnerCompletion` owns the shared completion event.
  - The interface section exposes only the alias `IPhysicalTestDiscoveryRunner = IDiscoveryRunner` plus the two classes; `RL.WindowsPrintApi` is referenced only in the implementation section. Only the supervised `--test-agent` start wires this provider; the production composition wires no backend and stays disabled.
- `src/application/RL.PrintRecovery.pas` - the per-attempt seam:
  - `IPhysicalTestBackendProvider` interface (`ResolveBackend(const Claim; const Material; out Backend; out Detail): Boolean`) declared next to the processor; the processor constructor gains trailing optional `PhysicalTestGate` and `BackendProvider` parameters (provider accepted only with a gate, stored fail-closed).
  - In `ProcessNext`, after `CheckClaimedAttempt` and `ReadMaterial` succeed and before the authorization preflight, the local `AttemptBackend` is resolved: with a provider wired, `ResolveBackend` decides the backend; on refusal the attempt finishes `FAILED_SAFE` (`paoTestModeRefused`, `FinishFailedSafe`, detail `TEST PRINTING refused before authorization: ...`) with zero backend calls - a safe pre-authorization failure. Production attempts keep the configured backend and never consult the provider.
- `src/infrastructure/RL.WindowsPrintBackend.pas` - bounded discovery:
  - `TWindowsPrintBackendOptions` gains `PreOpenJobBudgetMs`, `RecheckBudgetMs`, `Runner: IDiscoveryRunner`; the constructor raises `EPrintBackendError` when any budget is positive without a runner (fail closed).
  - `DiscoverLive` computes one shared per-attempt pre-OpenJob deadline (`RemainingPreOpenMs`): expiry before the run is the safe failure `TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED` before the runner is called; expiry during the run is the same safe failure. With a positive budget the discovery chain runs on the runner; with zero budgets the previous inline behaviour is kept (`DiscoverLiveNow`).
  - `RecheckDirectNetworkAfterOpen` (direct-network sessions only, per ADR-031) is bounded separately by `RecheckBudgetMs`: expiry is the safe refusal `TEST_RECHECK_BUDGET_EXHAUSTED` after `OpenJob` and before `StartDocument` (the opened session is closed safely by the existing submit flow); completion inside the budget returns the recheck outcome. The `StartDocument` call itself stays in the `Submit` flow and is never threaded.
- `src/printagent/RadhePrintAgent.dpr` - the supervised start:
  - `--test-agent <config.ini> <session.json>`: reads the configuration, builds the expected identity from the configuration, creates the gate from the issued session file, builds `TPhysicalTestDiscoveryRunner` and `TPhysicalTestBackendProvider` (with the configured budgets), and starts the runtime with no production backend but the gate+provider. One supervised attempt only: poll until the first claim settles or the approved wait window expires; no background worker; the first non-idle outcome ends the run. Exit mapping and operator messages: `RL.SupervisedTestExit` (below) computes them; the DPR only prints the verdict and assigns `Verdict.ExitCode` (0 accepted with persisted `SUBMITTED`; 9 ledger-proven failed-safe stop with the supervisor-linked-reprint instruction; 8 unclear result whenever a send may have happened; 1 condition with no possible send; 5 contract gap; 4 backend unavailable; 7 wait window expired - explicitly "the queue is held" when it expires while held). The production branch (`--agent`) and the normal app start never reference a backend or provider unit and never wire one.
- `src/application/RL.SupervisedTestExit.pas` (new, correction round) - the supervised-test exit-code/message mapping as a pure, unit-testable application unit: `SupervisedTestSettledVerdict` maps a settled iteration + ledger status to exit code, summary line (attempt id, persisted attempt state, test ledger sent/max/unresolved) and operator guidance; `SupervisedTestWaitExpiredVerdict` maps wait-window expiry (exit 7, with the explicit held-queue wording when the last wait outcome was `aioQueueHeld`). Fail-closed rule (correction round 2), applied to **every** settled outcome - the test ledger is written before the physical send, so it is the witness: exit 0 only when the persisted attempt state is `qasSubmitted`; exit 9 only when the state is `qasFailedSafe` AND the ledger is ready, shows no send and is not unresolved; exit 8 whenever the backend was invoked, the ledger shows a send or an unresolved entry, or the ledger is not readable - never described as safe, never suggesting a reprint; exit 1 for a condition with no possible send, with no reprint wording. This covers the processed post-receipt interruptions (`paoInterruptedAfterReceipt`/`paoInterruptedPersistence`, the real `EPrintQueueError` path after `Submit`) and every outcome whose attempt record was lost to the same database failure.
- `src/application/RL.PrintAgentRuntime.pas` - `BackendPresent := (FBackend <> nil) or (FBackendProvider <> nil)`; the provider is stored only when the gate is also wired (fail closed). Normal and `--agent` starts stay backend-absent (`asoBackendUnavailable`, zero backend calls).
- `src/application/RL.PrintAgentConfig.pas` - `TestPreOpenJobBudgetMs` (default 12000), `TestRecheckBudgetMs` (default 3000), `TestAttemptWaitMs` (default 60000) in `TAgentConfiguration` and `DefaultAgentConfiguration`; bounds budgets 100..120000 ms, wait window 1000..3600000 ms; the pre-OpenJob budget must be shorter than `HeartbeatStaleMs - TestRecheckBudgetMs` so a bounded attempt can never expire the agent's own freshness while it waits for discovery; zero budgets disable bounding.
- `src/infrastructure/RL.PrintAgentConfigFile.pas` - INI readers for the three new keys; `DiagnosticsEnabled` switched to `ReadBool`.
- `src/application/RL.PrinterProfile.pas` - `ReadPrinterProfile` (strict flat-JSON profile reader used by the provider) + `System.Generics.Collections` in the interface uses so the JSON pair accessor expands without hints.
- `src/application/RL.PrintAgentQueueContract.pas` - the protected queue read now carries `ProfileJSON` through `ParseProtectedQueueRead` into `TQueuedPrintMaterial.ProfileJSON` so the provider can read the frozen profile without a second database read.
- `tests/unit/RadheFoundationTests.dpr` - runner pin `Results.PassCount <> 913` → `<> 944` (Stage 2B-2), → `<> 982` (correction round 1), → `<> 1001` (correction round 2); `RL.PhysicalTestPrintBackend` and (correction round) `RL.SupervisedTestExit`/`RL.SupervisedTestExitTests` added to the uses; `TSupervisedTestExitTests` registered.

### Test doubles and tests (fakes only)
- `tests/qualification/RL.AgentTestDoubles.pas` - `TFakePhysicalTestGate` (pass-through gate with counters; correction round 2 adds an optional ledger model - `ModelLedger` makes `BeginSend` count the send and mark it unresolved before the physical output and `Status` report it, mirroring the real file guard) and `TFakeTestBackendProvider` (refuse flag, shared backend, resolve counter); `RL.PrintBackend` and `RL.PhysicalTestMode` added to uses.
- `tests/unit/RL.PrinterProfileTests.pas` - 6 new tests (20 → 26): `ReadPrinterProfile` accepts an approved profile and refuses unknown/nested fields, wrong value types, oversize/incomplete JSON, duplicate fields and invalid profile values (orientation 45, media `VINYL`, dotsPerMmX 0, |offset| ≥ stock).
- `tests/unit/RL.WindowsPrintBackendTests.pas` - 10 new tests (55 → 65): `BudgetWithoutRunnerFailsClosed`; `ZeroBudgetWithRunnerStaysInline`; `BoundedDiscoveryRunsOnRunnerAndAccepts`; `BoundedDiscoveryExpiryIsSafeFailure` (deferred runner, `RunCount = 2` proves expiry before any API call); `SharedAttemptDeadlineExpiresOnSecondPass` (one shared per-attempt deadline, clock advanced 1500 ms); `RecheckExpiryIsSafeFailureBeforeStartDocument` (once-runner, `TEST_RECHECK_BUDGET_EXHAUSTED`, OpenJob 1 / StartDoc 0, exactly one abort); `RecheckWithinBudgetAcceptsBeforeStartDocument` (recheck completes, 2 port reads, submission accepted); `RealRunnerCompletesInlineForZeroBudget`; `RealRunnerAbandonedOperationStillSettles` (the real runner settles an abandoned operation via the completion event and `WaitForIdle`, no join, no Sleep); `DeferredOperationKeepsBackendAliveAfterCallerRelease` (the deferred closure runs after the backend variable is released and still settles safely). Added `System.SyncObjs` and `RL.PhysicalTestPrintBackend` uses plus the bounded-backend/once-runner/deferred-runner helpers.
- `tests/unit/RL.PrintAgentConfigTests.pas` - 4 new tests (15 → 19): defaults+validation, heartbeat headroom (pre-OpenJob budget must stay below stale-minus-recheck; 16999 valid / 17000 invalid at the 20000 ms stale default), bounds enforcement (negative/oversize budgets, zero budgets bypass the headroom rule), wait-window bounds (999/3600001 invalid; 1000/3600000 valid).
- `tests/unit/RL.PrintAgentQueueContractTests.pas` - 2 new tests (16 → 18): the protected queue read carries `ProfileJSON`, and the carried JSON parses as a printer profile.
- `tests/unit/RL.PrintAgentRuntimeTests.pas` - 3 new tests (36 → 39): `ProviderSatisfiesBackendPresenceUnderGate` (provider alone passes `Start` under the gate, attempt resolves through the provider, both the runtime's pre-claim refusal and the processor's before-claim gate check consult the gate), `ProviderWithoutGateStaysUnavailable` (provider ignored, `asoBackendUnavailable`, zero backend calls) and (correction round 2) `DatabaseFailureAfterBackendAcceptRequiresUnclearExit` - end to end through the processor and runtime: the mock queue raises a real `EPrintQueueError` from `Finish` after the backend accepted and `AttemptState` fails inside the processor's error handler, so the iteration leaves the runtime with a default attempt record; the ledger (written before the send) is the only witness and the verdict must exit 8 with no reprint wording and no "before any attempt" claim. `RL.SupervisedTestExit` added to uses; `TMockPrintQueue` gains the `FailFinishWithQueueError`/`FailAttemptStateAfterFinishFailure` fault flags (real `EPrintQueueError`, not injected failures).
- `tests/unit/RL.PrintRecoveryTests.pas` - 4 new tests (40 → 44): provider refusal → `paoTestModeRefused` + `FAILED_SAFE` + `ATTENTION` job state + single attempt + zero backend invocations; provider backend used for preflight and submit; gate fail-closed (provider without gate refused); nil backend accepted only with a provider under the gate. New `TPassThroughPhysicalTestGate`, `TRefusingTestProvider`, `TProvidingTestProvider` doubles; `RL.PhysicalTestMode` added to uses.
- `tests/unit/RL.PhysicalTestModeTests.pas` - 3 new tests (53 → 56): the provider resolves a backend from the frozen profile (`ProviderResolvesBackendFromFrozenProfile`); the provider refuses a profile outside the session (`ProviderRefusesProfileOutsideSession`); `ResubmissionReusesReservationAndJob` (re-reserve is a no-op on the ledger, the identical enqueue replays the bound job receipt with the same JobID/attempt IDs, exactly one attempt, and the unsent reservation still counts toward the allowance with 0 sent).
- `tests/unit/RL.SupervisedTestExitTests.pas` (new, correction round; 56 tests after correction round 2) - the pure exit mapping under the fail-closed ledger rule: both success-candidate outcomes × all six persisted states (0 only for `qasSubmitted`, 8 for every other state once the backend was invoked and the ledger recorded the send); persisted-`SUBMITTED` authority over ledger anomalies (not ready, unresolved); exit 9 exactly for the ledger-proven `FAILED_SAFE` stops (`paoFailedSafe`, `paoAuthorizationRejected` with a clean ledger) and exit 8 for a `FAILED_SAFE`-looking state after the backend was invoked; the processed post-send interruptions (`paoInterruptedAfterReceipt`, `paoInterruptedPersistence` with `SUBMITTING` → 8, with committed `SUBMITTED` → 0, `paoUnknown` after the backend → 8); the default-attempt ledger-witness paths (unresolved / sent / not-ready → 8) and every iteration outcome after a send (`aioDisconnected`/`aioQueueHeld`/`aioFaulted`/`aioRecoveryRequired` → 8); all proven pre-send conditions (claim rejected, no candidate, test-mode refused as outcome and as iteration, interrupted before claim/after claim/after authorization, pre-send unknown, disconnected/held/faulted/idle with a clean ledger → 1); contract gap → 5; backend unavailable → 4; wait-window expiry (held/idle/no-candidate → 7); and the message contract (summary carries attempt id + persisted state + ledger sent/max/unresolved; ledger-not-ready wording; no attempt identity when there is none; the held-queue wording never says "no attempt was offered"; the exit-8 guidance never says safe or reprint and never claims "before any attempt"; the exit-9 guidance keeps the supervisor-linked reprint wording; the exit-1 guidance has no reprint wording).
- `tests/integration/RL.T06PhysicalTestTests.pas` - 1 new scenario (8 → 9): `ResubmissionReplaysExistingJobWithoutNewAttempt` (see §2).

### Documentation
- `adr/ADR-032-supervised-test-backend-composition.md` - new ADR (Proposed, awaiting operator approval): composition-only provider, per-attempt resolution placement, bounded discovery and the detached runner, configuration bounds, exit mapping, and the accepted risks (abandon-not-cancel, recheck budget spent after `OpenJob`, session expiry safety by construction). Correction round: records that a **USB test session also builds the real backend through the session's USB rules** (the approved plan had refused USB sessions), and the exit-mapping decision now states the persisted-state rule and the testable `RL.SupervisedTestExit` unit.
- `backlog.csv` - new row RL-132 (P07 Stage 2B-2) describing the composition, budgets, fail-closed rules, idempotency and the test evidence; 43 rows total; status IMPLEMENTED - FAKES ONLY - UNCOMMITTED - AWAITING OPERATOR APPROVAL; PHYSICAL PRINTING NOT TESTED. Correction rounds: counts 1001 unit / 69 integration = 1070 authored and the fail-closed ledger exit rule recorded in the row.
- `docs/evidence/P00-compatibility-matrix.md` - dated note + new row "Supervised test backend composition (ADR-032)" with status SOURCE ONLY - FAKES; physical acceptance row stays BLOCKED. Correction round: counts and the USB-session/exit-rule notes added to the row.
- `docs/evidence/P07-supervised-test-result-record-template.md` (new, correction round) - the result record template the operator fills for every supervised physical test run (review §6 step 12).
- `tools/validate_p07_s2b2.py` - new stage validator (static inspection only) pinning the composition unit, the per-attempt seam, the bounded backend, the configuration bounds, the DPR wiring, the exit-mapping unit (fail-closed ledger rule: exit-code literals 0/1/9/8/5/4/7, the pre-send ledger witness, the ambiguous-send decision, the no-safe/no-reprint guidance and the pre-send condition wording), the test inventory (1001 unit / 69 integration = 1070 authored), the RL-132/matrix records and the historical validator count updates.

## 2. Verification results (exact)

Toolchain: Delphi 12 (Athens), dcc64 36.0, `C:\Program Files (x86)\Embarcadero\Studio\23.0`, Win64. Evidence folder: `C:\Users\ketan\AppData\Local\Temp\RL_P07_stage2b2_20261227`. All evidence below was produced from the final correction-round-2 tree (38 modified + 7 new uncommitted files on branch `codex/phase-07-stage-2b2-test-backend`, HEAD `f19ee0d`; `git status --porcelain` = 45 lines; no `.res` files present).

**Builds.** `build_all_stage2b2.ps1` on the final tree: 8 msbuild targets (RadheLabels, RadheMigrate, RadhePrintAgent, RadheT01/T02/T03/T05A/T06Integration) × Debug/Release = 16, plus dcc64 RadheFoundationTests × Debug/Release = 2 → **18/18 exit 0, 0 warnings, 0 errors** (`build_results.json` has 18 rows, all clean; per-target `build.log` files kept; the 18 exe SHA-256 hashes are in `build\exe_sha256.json`, regenerated for the final binaries). The only source units compiled exclusively into RadheFoundationTests are the test units; `RL.SupervisedTestExit` is also compiled into RadhePrintAgent.dpr and is unchanged since the previous round's build.

**Unit suites.** `RadheFoundationTests.exe <new-report.xml>` from each config's build folder, fresh report per run (the runner refuses to overwrite an existing report path — one rerun hit that guard and exited 2 before reports were regenerated):

| Config | Found | Passed | Failed | Errored | Leaked | Exit | Report SHA-256 |
|---|---|---|---|---|---|---|---|
| Debug | 1001 | 1001 | 0 | 0 | 0 | 0 | `58C010F1D4DA75E75D7BA11CC712AA479BD85BF36CD836E8348CBA1E86DDC7FE` |
| Release (initial run) | 1001 | 1000 | 1 | 0 | 0 | 1 | `6A59742D9F05524D6637E0BF07DA31F4A6E229EC03E46DFD1D01D60452DE6228` |
| Release (isolated rerun) | 1001 | 1001 | 0 | 0 | 0 | 0 | `8FBD654D0204E9992CE400E1E794D79C27A56CF949F1FDA666EC7C433061DB8E` |

The one Release failure is `TWindowsPrintBackendTests.RealRunnerAbandonedOperationStillSettles` — its `WaitForIdle(5000)` timed out in the run executed immediately after two heavy full builds; the same test passed in both earlier Release runs of this round and in a clean isolated rerun (1001/1001, exit 0). This is wall-clock scheduling sensitivity, not a logic defect; it is flagged to the operator in §7 and the failed run is kept as evidence rather than discarded.

**Database suites.** `run_integration.py <Debug|Release>`: each suite runs against fresh disposable Firebird 5.0.4 databases served by a private firebird process on a random high port (never 3050), with per-suite credentials written through Windows Credential Manager and removed afterwards. **Every disposable database's schema is created by the built RadheMigrate tool itself** (`RadheMigrate.exe --apply <owner-profile.ini> <recovery-evidence.ini> <package-root> [--through N]` — T01 runtime through 2, T05A upgrade input through 8, all other runtime databases through 18): the tool runs with the qualified vendored client, a real `gbak` backup plus a rehearsal restore provide the recovery evidence, and the ledger-only precondition is the documented provisioning step (`000_migration_ledger.sql`). RadheMigrate's own console output for every invocation is kept as `integration\fixtures\<Suite>\<tag>-migrate.log` (7 tool invocations per pass, each ending `Migrations committed.`). After migration the harness only adds test fixture data (actors, limits, labels), role grants and `gfix` lifecycle; no migration SQL is ever hand-run. Reports and console logs under `integration\<Config>\`:

| Config | Suite | Cases | Failed | Exit | Report SHA-256 |
|---|---|---|---|---|---|
| Debug | T01 | 6 | 0 | 0 | `ED844567829FFD41ECCC9A51B8F7262E12C13AB9A6860F1B8A748CD3BACFD3CE` |
| Debug | T02 | 6 | 0 | 0 | `F4B7F23FBE7557266B37688E3DD468504888757DFA0EAE06521F45C7BB727133` |
| Debug | T03 | 12 | 0 | 0 | `A1023602FE595026B823016EEBF0E56A42F04EC6BEA4C608043BC928CA98A383` |
| Debug | T05A | 36 | 0 | 0 | `B6F07BB7AA04EEFA9EB1273123D41AF0901EA011686CE46D5D2FDB7EF5EC189A` |
| Debug | T06 | 9 | 0 | 0 | `DFC0C50D751A7077ADECAF316B87D0CC394D99AA86C75CC8DE4EF81DEAD4847F` |
| Release | T01 | 6 | 0 | 0 | `7285EE63B7A8BAE472280678EE0B686BF1CFB15E93AC62A276C00477712218EA` |
| Release | T02 | 6 | 0 | 0 | `B9EF52A70226845025A5AE236413A13FC36A0C12255F14E696D51DA1C39DAAE3` |
| Release | T03 | 12 | 0 | 0 | `3FF11C9CD751236FD7C0448BF239CB8BBE58AF79196198C9DFA28736751CCD4D` |
| Release | T05A | 36 | 0 | 0 | `9EB681C13423723BB1DDF4F3884F03B1B9FC2813B4B14AEE0B8DA0AE47BE2DC0` |
| Release | T06 | 9 | 0 | 0 | `D9693482C1AC31040B2A27B8022DEB953F51379130CD32F9E9C4D3967A8635EF` |

Integration total per config: 6+6+12+36+9 = **69**; combined with 1001 unit tests = **1070 authored tests**. T06 scenario names all Success in both configs, including scenario 9 `ResubmissionReplaysExistingJobWithoutNewAttempt` and the Correction-4 scenarios `NormalAgentWithoutBackendNeverClaimsOrPrints` and `NormalAgentWithoutGatePrintsOnlyQueuedWork`. (`integration\integration_results.json` holds all 10 rows; `integration_results_Debug.json`/`integration_results_Release.json` the per-pass copies; all 7 RadheMigrate invocations end `Migrations committed.` in `integration\fixtures\<Suite>\<tag>-migrate.log`.)

**Project checks.** All 21 checks pass on the final tree (`.res` files deleted before the run; 8 files verified gone): 18 `tools/validate_*.py` (including the updated `validate_p07_s2b2.py`) + 3 `tools/test_*.py`; `FAILURES: 0`. Log + SHA-256: `checks\all-checks-stage2b2-final.log` (`81D13BF6E505CBD70F0E6A569B8EA54FDAFCFE8A24528CFB76FAF9B892A0A19F`). The first check run of this round was 20/21: `validate_bundle.py` failed with `KeyError: 'ID'` because the pin-update script had rewritten `backlog.csv` with a UTF-8 BOM and LF line endings, breaking its plain-`open()` csv read; the file was restored to its original byte format (no BOM, CRLF, 43 rows; `git diff --numstat` back to a single changed line) and the clean run above followed.

**Verification history (failures found and fixed during this stage's verification).** Recorded for reproduction:
- Stage 2B-2 first unit-suite run (before the stage's test-code fixes): 4 failures/errored - `TPrintAgentRuntimeTests.ProviderSatisfiesBackendPresenceUnderGate` expected 1 gate consultation but the attempt path consults the gate twice (runtime pre-claim refusal check + processor before-claim check; expectation corrected to 2 with an explanatory comment); `TPhysicalTestModeTests.ResubmissionReusesReservationAndJob` errored on a hardcoded session maximum of 2 (replaced with `PhysicalTestMaxLabelsFirst`); `TPrintAgentConfigTests.TestBudgetsDefaultAndValidate` asserted defaults on `DefaultAgentConfiguration`, which carries no database profile (switched to `ExampleAgentConfiguration`); `TPrintAgentConfigTests.HeartbeatWindowRequiresThreeIntervals` tripped the new pre-OpenJob headroom rule (budgets zeroed in that test; headroom is covered by `TestPreOpenBudgetMustLeaveHeartbeatHeadroom`).
- Stage 2B-2 first T06 Debug run: the program exited 1 with all 9 tests passing because the runner pin `ExpectedPassCount = 8` was stale after adding scenario 9; corrected to 9, and `validate_p07_s2b2.py` pins the T06 runner constant so the mismatch is caught statically.
- Correction 3 surfaced two harness defects while wiring RadheMigrate into the DB-suite evidence, both fixed in the evidence harness only (no production source change): (1) the T06 runner's `ExpectedPassCount = 8` was stale after scenario 9 (fixed to 9 and pinned in `validate_p07_s2b2.py`); (2) the first RadheMigrate invocation failed with its generic error because the harness inherited the private server's `FIREBIRD` environment into the tool process, so the qualified 64-bit vendored client resolved the 32-bit server's `ChaCha` wire-crypt plugin and failed with Win32 error 193 (`ERROR_BAD_EXE_FORMAT`, diagnosed with an evidence-folder probe against the same connection parameters; the same probe passed profile reading, credential reading, package-root validation and, with the corrected environment, a full 18-migration apply). The fix launches `RadheMigrate.exe` with the ambient environment and its own working directory, exactly like the suite executables; the vendored client then resolves its own 64-bit plugin set.
- Correction round 1: no failure at all. The extracted `RL.SupervisedTestExit` unit and the rewired `RadhePrintAgent.dpr` compiled clean on the first build in both configs; both unit suites passed 982/982 on the first run; both integration passes passed 69/69 on the first run; all 21 checks passed on the first run of the final tree. The only rework inside the correction round was static: the new test unit initially self-registered its fixture in an `initialization` section, which would have double-registered it alongside the runner's explicit `RegisterTestFixture` and run the 38 tests twice - removed before compiling, matching the convention of every other test unit.
- Correction round 2 (this round, recorded in full): (1) first full build failed only at `RadheFoundationTests` Debug — `RL.PrintAgentRuntimeTests.pas(954) E2532` on `Assert.AreEqual(0, Iteration.Attempt.AttemptID)` (Integer vs Int64 generic inference); fixed with `Assert.AreEqual<Int64>(0, ...)`, then 18/18 clean. (2) First unit run: 1000/1001 in both configs — the new `SettledSummaryCarriesAttemptIDPersistedStateAndLedger` asserted `unresolved: no` against a fixture ledger built with `Unresolved = True`; the fixture was corrected to the resolved post-`ConfirmAccepted` ledger (`TestLedger(1, 1, False)`), complementing `SummaryFlagsUnresolvedLedger` which already covers the unresolved rendering. (3) One transient Release unit failure after the second full build: `RealRunnerAbandonedOperationStillSettles` timed out its `WaitForIdle(5000)` under post-build machine load; passed in both earlier Release runs of the round and in the isolated rerun (1001/1001, exit 0). The test's wall-clock dependence is flagged to the operator; no timing constant was changed. (4) First check run 20/21: `validate_bundle.py` failed `KeyError: 'ID'` because the validator-pin update script had rewritten `backlog.csv` with a UTF-8 BOM and LF endings, which its plain-`open()` csv reader cannot handle; the file was restored to the original byte format (no BOM, CRLF, 43 rows; `git diff --numstat` back to 1 changed line) and all 21 checks then passed. (5) The unit runner's refuse-existing-report guard exited 2 on a rerun that reused the first run's XML paths; reports were deleted and regenerated (no repo change).

## 3. Correction 1 in depth (idempotency and the unsent reservation)

- Unit level (`TPhysicalTestModeTests.ResubmissionReusesReservationAndJob`): reserve → enqueue → bind → re-reserve the identical reservation → re-enqueue the identical request. `ReserveSubmission` is idempotent per RequestUUID (identical reservation exits without ledger change; a mismatching reservation would refuse `TEST_RESERVATION_MISMATCH`), and the mock queue dedupes the same UUID+fingerprint, so the replay returns the same `JobID` and the same attempt IDs; the queue holds exactly one attempt; `Status.ReservedLabels = 1` (still counted), `Status.SentLabels = 0`, `Status.Unresolved = False`.
- Database level (T06 scenario 9): on the disposable private Firebird, one label (914) is reserved with a Delphi-computed fingerprint, enqueued directly through `RL_PRINT_ENQUEUE` with the reserved RequestUUID, and the job's single attempt is `PREPARED`. The identical resubmission (same RequestUUID, same fingerprint inputs) returns the same `JOB_ID`, there is exactly one `PRINT_JOB` row for that `REQUEST_UUID` and exactly one `PRINT_ATTEMPT` row for the job, the attempt stays `PREPARED`, no backend was ever involved (fake invocation count 0), and the gate still reports `ReservedLabels = 1` / `SentLabels = 0` / not unresolved. The unsent reservation keeps counting toward the session allowance until a supervisor-linked reprint in a new test session - exactly the Correction-1 semantics.

## 4. Accepted risks/limitations (also in ADR-032)

1. **Bounded discovery abandons, does not cancel.** A discovery operation that misses its budget keeps running on its detached thread; its result is discarded and the Windows calls it makes are read-only. The budget bounds waiting, not the underlying call. A blocked Windows API call still pauses heartbeats on the worker thread until it returns (the accepted ADR-031 risk, unchanged).
2. **The recheck budget is spent after `OpenJob`.** A recheck expiry happens between `OpenJob` and `StartDocument`; the opened session is closed with exactly one abort and nothing is drawn or sent.
3. **An abandoned pre-OpenJob discovery can still hold enumeration handles** until the call returns; `OpenJob` is never reached, so no spool job can exist from it.
4. **Session expiry mid-run is safe by construction:** the provider resolves per attempt, so an expired or re-bound session is re-checked on the next attempt; there is no cached approval to reuse.

## 5. Thread-lifetime review of the discovery runner

- The runner is created only inside the `--test-agent` DPR branch and passed to the provider and (through options) to the backend. Its only threads are the detached anonymous threads it starts for budgeted operations. Operations are never joined; the closure holds `KeepRunner` (a counted `IInterface` reference to the runner), `KeepBackend` (backend), `Shared` (result payload) and `Completion` (event) so any late settlement touches only live objects. The runner's destructor frees only the idle event; abandoned operations keep their own references alive and terminate with the process.
- `WaitForIdle` waits on a manual-reset event that the runner resets while any operation is pending and sets when the last one settles; it is used by tests (and available for teardown) and never blocks the worker.
- The backend's pre-OpenJob discovery and the direct-network recheck are the only callers. The recheck runs after `OpenJob` on the worker thread but the bounded wait happens in `Submit` on the same thread; the operation itself runs on the runner thread. If the recheck misses its budget the submit continues to the safe refusal path without touching `StartDocument`.
- The production `--agent` and normal starts never build a runner or provider; their behaviour is byte-identical to the base stage (zero budgets/no runner keep the inline paths).

## 6. Operator runbook for the supervised physical test (ordered; NOT executable in this stage)

Physical printing remains blocked until the operator approves the physical
run. When approved, execute the steps below **in this order** and stop at the
first step that does not end exactly as written. Nothing later in the runbook
may start until every earlier step is confirmed. The numbered commands are
the exact program surfaces implemented in this stage; no other entry point is
approved for the supervised test.

**Step 1 — Create the test database with RadheMigrate on a private Firebird process.**
Provision an empty database with only the migration ledger, put it in
single-user shutdown as its owner, provide the recovery evidence with a real
backup plus a rehearsal restore, and create the schema with the built tool:
`RadheMigrate.exe --apply <owner-profile.ini> <recovery-evidence.ini> <package-root>`.
The test database runs as a **private Firebird process on a port other than
3050**, isolated from every production or shared Firebird installation
(aliases in a private `databases.conf`). Never hand-run migration SQL.

**Step 2 — Create the four Firebird users, grant the matching `RL_` roles, insert the active `APP_USER` rows, and store the credentials in Windows Credential Manager.**
The database users must have **their own names** — the `RL_` names are
roles, not users. This step follows migration `002_authorization.sql` (the
roles `RL_ADMIN`, `RL_SUPERVISOR`, `RL_OPERATOR`, `RL_AGENT`; the actor
check requires `LOGIN_NAME = CURRENT_USER AND ACTIVE = 1 AND ROLE_CODE` to
match) and the integration fixtures (for example
`INSERT INTO APP_USER (LOGIN_NAME, ROLE_CODE, ACTIVE) VALUES ('T02_ADMIN_A', 'ADMIN', 1);`):

1. On the private Firebird server (isql as SYSDBA), create the four users
   with their own names and passwords:
   `CREATE USER P07_ADMIN PASSWORD '...';`,
   `CREATE USER P07_SUPERVISOR PASSWORD '...';`,
   `CREATE USER P07_OPERATOR PASSWORD '...';`,
   `CREATE USER P07_AGENT PASSWORD '...';`.
2. Connected to the **test database as its owner**, grant each user the
   matching role: `GRANT RL_ADMIN TO USER P07_ADMIN;`,
   `GRANT RL_SUPERVISOR TO USER P07_SUPERVISOR;`,
   `GRANT RL_OPERATOR TO USER P07_OPERATOR;`,
   `GRANT RL_AGENT TO USER P07_AGENT;`.
3. Still connected as the owner, insert the active `APP_USER` rows with the
   matching `ROLE_CODE` (the fixture pattern):
   `INSERT INTO APP_USER (LOGIN_NAME, ROLE_CODE, ACTIVE) VALUES ('P07_ADMIN', 'ADMIN', 1);`,
   `INSERT INTO APP_USER (LOGIN_NAME, ROLE_CODE, ACTIVE) VALUES ('P07_SUPERVISOR', 'SUPERVISOR', 1);`,
   `INSERT INTO APP_USER (LOGIN_NAME, ROLE_CODE, ACTIVE) VALUES ('P07_OPERATOR', 'OPERATOR', 1);`,
   `INSERT INTO APP_USER (LOGIN_NAME, ROLE_CODE, ACTIVE) VALUES ('P07_AGENT', 'AGENT', 1);`,
   then `COMMIT;`. Without the role grant the connection itself is refused;
   without the active `APP_USER` row whose `LOGIN_NAME` equals the connecting
   user and whose `ROLE_CODE` matches, **every action is refused**.
4. Store each password in **Windows Credential Manager** under the target
   names the profile files reference — never inside the INI files or on a
   command line. Screens are then used signed in as the matching `P07_*`
   user (`P07_ADMIN` for the label setup publication, `P07_SUPERVISOR` for
   issuing and the test print center, `P07_OPERATOR` for the masters and
   dispatch, `P07_AGENT` for the agent's queue role).

**Step 3 — Write the profile file and the agent configuration file.**
Write the local database profile INI (test database, private port, Credential
Manager target names) and the agent configuration INI for the supervised run
(the three test budgets `TestPreOpenJobBudgetMs`/`TestRecheckBudgetMs`/
`TestAttemptWaitMs` with heartbeat headroom, the idle poll and the queue
binding). Both files live on the approved test computer only.

**Step 4 — Publish the Label Setup (signed in as `P07_ADMIN`, granted `RL_ADMIN`).**
In the label setup screen publish the label setup for the test label:
**100 mm across × 150 mm feed, 3 mm gap, direction "Turned 90 degrees", for
queue `TSC TTP-384MT`**. The publication writes the frozen printer profile
carried by the protected queue read; any other role is refused.

**Step 4a — Insert the owner rows (no application screen exists for these).**
Connected as the database owner, insert: one `PRINT_AGENT` row for the agent
identity (active, the same host and generation as the agent configuration);
the `RL_QUEUE_GATE` row (not on hold, with a new `RESTORE_EPOCH` GUID); and
the `RL_DISPATCH_LIMITS` row. Without them the agent cannot claim work and
dispatch entry is refused.

**Step 5 — Create the test masters and dispatch (operator).**
Create the test customer and the test product through the masters screens,
then create a dispatch draft for that customer/product with the test label.

**Step 6 — Issue the slip (signed in as `P07_SUPERVISOR`, granted `RL_SUPERVISOR`).**
The supervisor reviews and issues the dispatch. Issuing creates the issued
labels and their stored proof; operators are refused.

**Step 6a — Register the print approval (database owner).**
Insert one `RL_PRINT_APPROVAL` row for the issued label and the published
label setup. No application screen does this. Record who approved it and how
the printer settings were confirmed.

**Step 7 — Read the binding hash.**
Read `BINDING_HASH` verbatim from that print approval, not from the issued
slip; it must go into the test session exactly as registered.

**Step 8 — Write the session file, then run `--prepare-test-session` (it creates the ledger, not the session file).**
Hand-write `local-test-session.json` on the approved computer: it binds the
exact test database GUID/alias, host, queue name `TSC TTP-384MT`, profile
id/revision, the binding hash from step 7, an expiry of at most 4 hours, the
connection type (USB queue or `DIRECT_NETWORK` with the exact approved
printer address) and `maxLabels` 1 for the first test (3 only for a
supervised second test). Then run
`RadhePrintAgent.exe --prepare-test-session <local-test-session.json>`:
this command **creates the test label ledger from the session file — it does
not create or modify the session file itself**. Exit 0 means the ledger is
ready; exit 6 with a `TEST PRINTING refused` reason means the session file
was rejected and testing stops here.

**Step 9 — Confirm the printer before the test.**
For a direct-network session, confirm the printer's own displayed address
matches the approved address in the issued session (DHCP reservation
mandatory; the port keeps its configured address). For a USB session, confirm
the Windows queue is shared/available on the exact host and queue name the
session binds. In both cases confirm the Windows queue has **no waiting
jobs** before the test.

**Step 10 — Submit the one label (signed in as `P07_SUPERVISOR` in `--test-print-center`).**
Start `RadheLabels.exe --test-print-center <local-profile.ini> <local-test-session.json>`
and submit exactly the one reserved label to the protected queue. The
submission creates the prepared attempt that the supervised agent will
process. If the submission refuses, stop — do not retry beyond the runbook.

**Step 11 — Only now run the supervised agent (`--test-agent`).**
`RadhePrintAgent.exe --test-agent <agent-config.ini> <local-test-session.json>`.
The run processes at most one attempt within the approved wait window and
exits: **0** accepted with the persisted attempt state `SUBMITTED`; **9**
the persisted state is `FAILED_SAFE` and the test ledger proves no send
(supervisor-linked reprint in a new test session required); **8** unclear
result — the backend was invoked, or the test ledger shows a send or an
unresolved entry, or the ledger is not readable (queue recovery; the label
may already have been printed; the message never says safe and never
suggests a reprint); **7** the wait window expired with no settled attempt
(the message says so explicitly when the queue is held); **1/4/5** a
condition with no possible send / backend unavailable / contract gap. Never
run the normal agent or `--agent` against the test database for the test.

**Safe stop rules.** Stop the whole test — and do not start any further
session — when: any step refuses or exits non-zero where the runbook says
exit 0; the session, profile, binding or ledger is rejected at any later
check; the printer state no longer matches step 9; the ledger reports an
unresolved or still-reserved label after a refusal; or the agent exits 8 or
9. While a send may be in progress — from the moment `--test-agent` is
started until it has exited and printed its verdict — **do not close the
agent window, do not kill or Ctrl+Break the agent process, and do not
restart the Windows spooler (Print Spooler service)**: interrupting a send
is exactly what creates the unclear outcome the exit codes exist to catch,
so always wait for the process to exit on its own. After exit 9 the attempt
stays failed-safe and the reservation keeps counting; after exit 8 the queue
attempt needs recovery. **The RL-130 clearing/reconciliation procedure does
not exist yet** (backlog only), so after exit 8 **or** 9 testing stops: no
new test session, no reprint, no resubmission and no recovery action from
this runbook until the operator has reconciled the queue and ledger manually
and a superseding approval exists.

**Unclear results stop all testing.** Any outcome that is not one of the
documented exit codes with its documented message — or a console line that
contradicts the ledger — stops all testing everywhere (no other queue, no
other computer, no other session) until the operator has reconciled the
queue and ledger manually.

**Step 12 — Record the result.**
Record the run with the template in
`docs/evidence/P07-supervised-test-result-record-template.md`: date/time,
operator and supervisor, host, session file and expiry, database and port,
queue and connection checks, the exact command lines, the console output,
the exit code with the persisted state and the ledger figures, and the
follow-up action taken.

## 7. Validator changes (every change: old rule → new rule → reason)

Reason common to all count pins: Stage 2B-2 adds 31 authored unit tests (6 profile reader + 10 backend budget/runner [including the real runner] + 4 config budgets/headroom/bounds + 2 queue-read `ProfileJSON` carry + 2 runtime provider presence + 4 processor provider seam + 3 physical-test provider/reservation tests) and 1 integration test (T06 scenario 9), so 913 unit / 981 total becomes 944 unit / 1013 total and integration 68 → 69.

| File | Old rule | New rule | Reason |
|---|---|---|---|
| `tools/validate_bundle.py` | backlog rows == 42 | == 43 | RL-132 row added |
| `tools/qualify_p05a_r4.py` | `unit_count==913`; dpr pin `<> 913`; `validate_report(report,913,expected)` | `944` / `<> 944` / `(report,944,expected)` | unit count grew 913→944 (31 new stage unit tests) |
| `tools/qualify_p05f_r3b_runtime.py` | `inv['authored'] != 981`; source-mode message "913 unit + 68 integration = 981 authored" | `!= 1013`; "944 unit + 69 integration = 1013 authored" | total grew 981→1013, integration 68→69 |
| `tools/test_qualify_p05f_r3b_runtime.py` | `assertEqual(inv['authored'], 981)` | `1013` | same |
| `tools/validate_p05b_contract_review.py` | `unit_count == 981` | `1013` | same |
| `tools/validate_p05b_r1.py` | `unit_count==981` | `1013` | same |
| `tools/validate_p05b_r2.py` | dpr pin `<> 913`; `unit_count==981`; `(913, 68, 981)` | `<> 944`; `1013`; `(944, 69, 1013)` | same |
| `tools/validate_p05c.py` | dpr pin `<> 913`; `(913, 68, 981)`; recovery map 40; `new_methods == 77` | `<> 944`; `(944, 69, 1013)`; `44`; `81` | unit count grew; PrintRecovery 40→44 (+4 provider-seam tests); `new_methods` 77→81 (+4) |
| `tools/validate_p05d.py` | dpr pin `<> 913`; totals `(913, 68, 981)`; maps config 15 / queue-contract 16 / runtime 36; `new_methods == 95` | `<> 944`; `(944, 69, 1013)`; `19 / 18 / 38`; `103` | unit count grew; config 15→19 (+4), queue-contract 16→18 (+2), runtime 36→38 (+2); `new_methods` 95→103 (+8) |
| `tools/validate_p05d_r1.py` | dpr pin `<> 913`; totals `(913, 68, 981)`; `expected_prior` config 15 / queue-contract 16 / runtime 36 | `<> 944`; `(944, 69, 1013)`; `19 / 18 / 38` | same |
| `tools/validate_p05e.py` | dpr pin `<> 913`; totals `(913, 68, 981)`; per-file map profile 20 / backend 55; `new_total == 136`; backlog 42 | `<> 944`; `(944, 69, 1013)`; `26 / 65`; `152`; `43` | unit count grew; profile 20→26 (+6), backend 55→65 (+10); `new_total` 136→152 (+16 = the same per-file additions); backlog row added |
| `tools/validate_p05f.py` | dpr pin `<> 913`; totals `(913, 68, 981)`; backlog 42 | `<> 944`; `(944, 69, 1013)`; `43` | same |
| `tools/validate_p05f_r1.py` | dpr pin `<> 913`; totals `(913, 68, 981)` | `<> 944`; `(944, 69, 1013)` | same |
| `tools/validate_p05f_r2.py` | dpr pin `<> 913`; totals `(913, 68, 981)`; backlog 42 | `<> 944`; `(944, 69, 1013)`; `43` | same |
| `tools/validate_p05f_r3.py` | dpr pin `<> 913`; totals `(913, 68, 981)`; backlog 42; runtime methods 36 | `<> 944`; `(944, 69, 1013)`; `43`; `38` | same |
| `tools/validate_p05f_r3b.py` | radhe dpr pin `<> 913`; totals `(913, 68, 981)`; backlog 42; runtime methods 36; PASS message "981 authored tests (913 unit/68 integration)" | `<> 944`; `(944, 69, 1013)`; `43`; `38`; "1013 authored tests (944 unit/69 integration)" | same |
| `tools/validate_p07_s2b2.py` | (new) | full Stage 2B-2 graph pinned | new stage validator |

Not changed: `tools/validate_p05a.py`, `validate_p05a_r2.py`, `validate_p05a_r2b.py`, `validate_p05a_r3.py`, `tools/test_qualify_p05a_r4.py`, `tools/test_validate_p05f_r3b_negative_controls.py` (no affected pins), migration SHA-256 pins, and historical evidence documents (their old counts are dated records of those phases). No pin was weakened; every change is a count/graph update for the added tests, and all 21 project checks re-ran green on the final tree.

### Correction-round validator changes (every change: old rule → new rule → reason)

Reason common to all count pins: the correction round adds 38 unit tests (the new `RL.SupervisedTestExitTests` fixture) and no integration tests, so 944 unit / 1013 total becomes 982 unit / 1051 total and integration stays 69. Reason common to the DPR pins: the result-to-exit-code and message mapping moved from `RadhePrintAgent.dpr` into `src/application/RL.SupervisedTestExit.pas`, so the exit-code literals and the supervisor-linked-reprint instruction now live in the mapping unit and the DPR is pinned for the verdict calls instead.

| File | Old rule | New rule | Reason |
|---|---|---|---|
| `tests/unit/RadheFoundationTests.dpr` | `Results.PassCount <> 944` | `<> 982` | 38 new exit-mapping tests; the runner must fail on any other count |
| `tools/validate_p05b_contract_review.py` | `unit_count == 1013` | `1051` | total grew 1013→1051 |
| `tools/validate_p05b_r1.py` | `unit_count==1013` | `1051` | same |
| `tools/validate_p05b_r2.py` | dpr pin `<> 944`; `unit_count==1013`; `(944, 69, 1013)` | `<> 982`; `1051`; `(982, 69, 1051)` | same |
| `tools/validate_p05c.py` | dpr pin `<> 944`; `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same |
| `tools/validate_p05d.py` | dpr pin `<> 944`; totals `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same (per-file map and `new_methods == 103` unchanged: the new tests are a new file) |
| `tools/validate_p05d_r1.py` | dpr pin `<> 944`; totals `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same |
| `tools/validate_p05e.py` | dpr pin `<> 944`; totals `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same |
| `tools/validate_p05f.py` | dpr pin `<> 944`; totals `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same |
| `tools/validate_p05f_r1.py` | dpr pin `<> 944`; totals `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same |
| `tools/validate_p05f_r2.py` | dpr pin `<> 944`; totals `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same |
| `tools/validate_p05f_r3.py` | dpr pin `<> 944`; totals `(944, 69, 1013)` | `<> 982`; `(982, 69, 1051)` | same |
| `tools/validate_p05f_r3b.py` | radhe dpr pin `<> 944`; totals `(944, 69, 1013)`; PASS message "1013 authored tests (944 unit/69 integration)" | `<> 982`; `(982, 69, 1051)`; "1051 authored tests (982 unit/69 integration)" | same |
| `tools/qualify_p05a_r4.py` | `unit_count==944`; dpr pin `<> 944`; `validate_report(report,944,expected)` | `982` / `<> 982` / `(report,982,expected)` | same |
| `tools/qualify_p05f_r3b_runtime.py` | `inv['authored'] != 1013`; message "944 unit + 69 integration = 1013 authored" | `!= 1051`; "982 unit + 69 integration = 1051 authored" | same |
| `tools/test_qualify_p05f_r3b_runtime.py` | `assertEqual(inv['authored'], 1013)` | `1051` | same |
| `tools/validate_p07_s2b2.py` | DPR pinned for `ExitCode := 0/9/8/5/4/7` literals and `supervisor-linked reprint`; expected map with 7 unit files; `<> 944`/`all_unit == 944`; RL-132 tokens `1013`/`944`; regression guard "contains 1013, no 913/981" | DPR pinned for the verdict wiring (`RL.SupervisedTestExit` in uses, `SupervisedTestSettledVerdict`/`SupervisedTestWaitExpiredVerdict`, exactly two `ExitCode := Verdict.ExitCode`, `LastWait := Iteration.Outcome`); mapping unit pinned for `Result.ExitCode := 0/9/8/5/4/7`, the supervisor-linked-reprint instruction, the persisted-state rule, the ledger summary tokens and the held-queue wording; expected map with 8 unit files (`RL.SupervisedTestExitTests.pas` 38); `<> 982`/`all_unit == 982`; RL-132 tokens `1051`/`982`; regression guard "contains 1051, no 913/981/944/1013" | the mapping moved from the DPR into a testable application unit (Correction 1/2); counts grew to 982/1051; the previous totals must no longer appear in any historical validator |

### Correction-round-2 validator changes (every change: old rule → new rule → reason)

Reason common to all count pins: correction round 2 rewrites the exit-mapping fixture to 56 tests (was 38) and adds 1 runtime end-to-end test (`DatabaseFailureAfterBackendAcceptRequiresUnclearExit`), so 982 unit / 1051 total becomes 1001 unit / 1070 total and integration stays 69. Reason common to the exit-mapping pins: the settled rule changed from "persisted-state gate on the success candidates" to the fail-closed pre-send-ledger rule applied to every outcome, so the validator now pins the ledger-witness decision instead of the success-candidate pair.

| File | Old rule | New rule | Reason |
|---|---|---|---|
| `src/application/RL.SupervisedTestExit.pas` (pinned by `validate_p07_s2b2.py`) | success-candidate gate: `paoSubmitted, paoCompletedAfterCommit` pair token, `Result.ExitCode := 0/9/8/5/4/7` | fail-closed ledger rule: `Result.ExitCode := 0/1/9/8/5/4/7`, the `AmbiguousSend` decision (backend invoked OR ledger unresolved OR sent > 0 OR ledger not ready), the `qasSubmitted`/`qasFailedSafe` persisted-state checks, the no-safe/no-reprint exit-8 guidance, the no-reprint exit-1 guidance and the pre-send-ledger header comment | duplicate-print correction: exit 9 was reachable for post-send interruptions (`paoInterruptedAfterReceipt`/`paoInterruptedPersistence`) and post-Submit errors were reported as "before any attempt"; the ledger written before the physical send is the witness for every outcome |
| `tests/unit/RadheFoundationTests.dpr` | `Results.PassCount <> 982` | `<> 1001` | exit-mapping fixture rewritten to 56 tests + 1 new runtime end-to-end test; the runner must fail on any other count |
| `tests/unit/RL.SupervisedTestExitTests.pas` (pinned map) | 38 tests | 56 unique tests | the matrix now covers every attempt/iteration outcome under both ledger proofs (post-send vs proven-clean), persisted-`SUBMITTED` authority over ledger anomalies, the default-attempt ledger-witness paths and the message-wording contracts |
| `tests/unit/RL.PrintAgentRuntimeTests.pas` (pinned map) | 38 tests | 39 tests | new end-to-end test through processor and runtime with a database that fails after the backend accepted |
| `tools/validate_p05b_contract_review.py` | `unit_count == 1051` | `1070` | total grew 1051→1070 |
| `tools/validate_p05b_r1.py` | `unit_count==1051` | `1070` | same |
| `tools/validate_p05b_r2.py` | dpr pin `<> 982`; `unit_count==1051`; `(982, 69, 1051)` | `<> 1001`; `1070`; `(1001, 69, 1070)` | same |
| `tools/validate_p05c.py` | dpr pin `<> 982`; `(982, 69, 1051)` | `<> 1001`; `(1001, 69, 1070)` | same |
| `tools/validate_p05d.py` | dpr pin `<> 982`; totals `(982, 69, 1051)`; runtime map 38; `new_methods == 103` | `<> 1001`; `(1001, 69, 1070)`; `39`; `104` | same; the runtime fixture gains the end-to-end test (38→39), so the historical per-file sum moves 103→104 |
| `tools/validate_p05d_r1.py` | dpr pin `<> 982`; totals `(982, 69, 1051)`; runtime map 38 | `<> 1001`; `(1001, 69, 1070)`; `39` | same |
| `tools/validate_p05e.py` | dpr pin `<> 982`; totals `(982, 69, 1051)` | `<> 1001`; `(1001, 69, 1070)` | same |
| `tools/validate_p05f.py` | dpr pin `<> 982`; totals `(982, 69, 1051)` | `<> 1001`; `(1001, 69, 1070)` | same |
| `tools/validate_p05f_r1.py` | dpr pin `<> 982`; totals `(982, 69, 1051)` | `<> 1001`; `(1001, 69, 1070)` | same |
| `tools/validate_p05f_r2.py` | dpr pin `<> 982`; totals `(982, 69, 1051)` | `<> 1001`; `(1001, 69, 1070)` | same |
| `tools/validate_p05f_r3.py` | dpr pin `<> 982`; totals `(982, 69, 1051)`; runtime methods 38 | `<> 1001`; `(1001, 69, 1070)`; `39` | same |
| `tools/validate_p05f_r3b.py` | radhe dpr pin `<> 982`; totals `(982, 69, 1051)`; runtime methods 38; PASS message "1051 authored tests (982 unit/69 integration)" | `<> 1001`; `(1001, 69, 1070)`; `39`; "1070 authored tests (1001 unit/69 integration)" | same |
| `tools/qualify_p05a_r4.py` | `unit_count==982`; dpr pin `<> 982`; `validate_report(report,982,expected)` | `1001` / `<> 1001` / `(report,1001,expected)` | same |
| `tools/qualify_p05f_r3b_runtime.py` | `inv['authored'] != 1051`; message "982 unit + 69 integration = 1051 authored" | `!= 1070`; "1001 unit + 69 integration = 1070 authored" | same |
| `tools/test_qualify_p05f_r3b_runtime.py` | `assertEqual(inv['authored'], 1051)` | `1070` | same |
| `tools/validate_p07_s2b2.py` | mapping pinned for the persisted-state rule and the success-candidate pair; expected map exit tests 38 / runtime tests 38; `<> 982`/`all_unit == 982`; RL-132 tokens `1051`/`982`; regression guard "contains 1051, no 913/981/944/1013" (bare substrings) | mapping pinned for the fail-closed ledger rule (`Result.ExitCode := 0/1/9/8/5/4/7`, `AmbiguousSend := Iteration.Attempt.BackendInvoked or`, `Ledger.Unresolved or (Ledger.SentLabels > 0) or`, `(not Ledger.LedgerReady)`, both persisted-state checks, the no-safe/no-reprint guidance and the pre-send condition wording); expected map exit tests 56 / runtime tests 39; `<> 1001`/`all_unit == 1001`; RL-132 tokens `1070`/`1001`; regression guard "contains 1070, no 913/981/944/1013/982/1051" matched with hex-aware word boundaries (the migration-015 SHA-256 contains the digit run 982 inside its digest, which is not a count) | the exit rule changed (round-2 correction 1/2); counts grew to 1001/1070; the previous totals must no longer appear in any historical validator |

Not changed in correction round 2: `tools/validate_p05a*.py`, `tools/validate_bundle.py` (backlog row count still 43), migration SHA-256 pins, and historical evidence documents (dated records). No pin was weakened; the `paoSubmitted, paoCompletedAfterCommit` pair token was removed from the mapping-unit pins because the fail-closed rule no longer branches on the success-candidate pair — the ledger rule covers every outcome.

## 8. Not tested in this stage

- Any physical print, real printer, driver, Windows queue/spooler, registry write, or any network traffic. The composition unit is compiled into the production agent EXE but the real `TWin32PrintApi` path is exercised only through the fake; no real print call is executed anywhere in the suites.
- The supervised operator procedure in §6 is documentation for the (separately approved) physical stage; no step was executed.
- Real long-duration budget expiry under load: budget tests use event-gated/deferred runners with bounded waits and no `Sleep` loops; real blocked Windows API behaviour is unchanged from ADR-031 and covered by the existing event-gate tests.
- P05-A runtime qualification (still deferred; its 67 authored tests remain unexecuted).
- Physical feed/tear behaviour, 0.5 mm tolerance acceptance and the RL-130 clearing decision remain open.

## 9. Stage 2B-1 reference

- Stage 2B-1 commits `7142eb2`, `3a2b073`, `7750ad0` were merged to main as PR #4 (merge commit `f19ee0d`, now the tip of `origin/main`). This stage's work branch `codex/phase-07-stage-2b2-test-backend` starts at that merge; all Stage 2B-2 changes (including the operator correction round) are uncommitted on top of it (37 modified files, 7 new files; the 8 generated `.res` artifacts were deleted per Correction 5).

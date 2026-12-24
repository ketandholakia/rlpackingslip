# P05-RT2 remediation report

**15 BASELINE FAILURE GROUPS REMEDIATED - 733 / 733 UNIT METHODS PASS**

Date: 2026-12-22. Branch: `codex/phase-05-rt2-dunitx-unit-tests`.
RT1 checkpoint: `267a4255caf8799c84be65ccd0c0903485d7a543`.
All RT2 changes remain uncommitted for operator review.

## Production source corrections

| File / method | RT2 defect | Correction | Priority area |
|---|---|---|---|
| `src/application/RL.PrintAgentRuntime.pas` (`RunSingleIteration`) | Startup queue-held path released connection/processor but iteration checked resource nil before `alsPaused`, returning `aioDisconnected` instead of `aioQueueHeld` | Return `aioQueueHeld` for `alsPaused` state before resource-nil check; no claim/backend invocation | Print agent lifecycle / context hold |
| `src/application/RL.PrintCenterController.pas` (`SelectBinding`) | Revoked/stale binding cleared `FBindingHash` but left `FBinding.BindingHash` populated | Clear `Candidate.BindingHash` before storing invalid candidate; no active binding remains and submit stays blocked | Print Center binding revocation/security |
| `src/application/RL.PrintCenterController.pas` (`SetItemSelected`) | Selecting/clearing an item added unrelated item rows to selection candidate | Preserve only currently selected labels belonging to other items; add target item rows only when selecting | Print Center selection preservation |
| `src/application/RL.PrintCenterController.pas` (`BuildPreview`) | Missing/invalid `widthUm`/`heightUm` stock dimensions were classified as unsupported profile | Classify dimension-field bounds failures as `PREVIEW_MISSING_STOCK_DIMENSIONS` | Rendering/preview validation |
| `src/application/RL.PrintCenterQueue.pas` (`ResolveRecoveryJournal`) | Blank/unsupported recovery evidence exited with default `poSuccess` instead of validation failure | Set `Result.Outcome := poValidationFailed` before Exit; pending journal remains preserved | Recovery evidence / authorization |
| `src/application/RL.PrinterSubmission.pas` (`TWindowsDocumentStateMachine.Advance`) | Reaching `wdsAccepted` did not mark terminal state | Set `FTerminal := True` when advancing to `wdsAccepted`; failed states remain terminal as before | Windows backend state machine |
| `src/application/RL.PrinterSpool.pas` (`ObserveSpoolState`) | Tag-only observation with `JobID=0` treated matching tag candidates as mismatches and never detected multiple matches | Count same-queue/tag matches when `JobID<=0`; multiple matches return inconclusive `pokUnknown`; known-ID mismatch behavior preserved | Windows backend spool observation / no replay |

These corrections do not enable production printing, change authorization
boundaries, add replay behavior, modify migrations or alter queue/write
contracts. All 57 integration tests were left untouched and unexecuted.

## Test and qualification-fixture corrections

- `tests/unit/RL.PrintAgentV2ContractTests.pas`: migration-013 invariant preserved
  while current active manifest baseline asserted as 15 entries, with explicit
  014/015 forward migration checks; no simple 13→15 replacement.
- `tests/qualification/RL.MockPrinterBackend.pas`: `WaitUntilArrived` now
  pre-creates/is obtained under lock before waiting on the arrival event,
  removing the barrier-arrival race.
- `tests/unit/RL.PrintBackendTests.pas`: set `Worker.FreeOnTerminate := False`
  before starting the disposable anonymous thread so teardown frees it once.
- `tests/unit/RL.PrintCenterQueueReaderTests.pas`: `FReader` changed to interface
  ownership and released after `FQueueController.Free`; removed double-free.
- `tests/unit/RL.PrintCenterQueueRecoveryTests.pas`: fixture header
  `SubmittedCount` made consistent with its single submitted attempt.
- `tests/unit/RL.PrintCenterSelectionTests.pas`: ProductID 200 row expected
  `pcssNone` with zero selected boxes; ProductID 100 rows asserted all-selected.
  Added assertions strengthen rather than weaken product isolation coverage.
- `tests/unit/RL.PrintRequestHardeningTests.pas`: fixed `Scope` parameter
  shadowing in `MakePending`; changed epoch-rejection fixture to include a
  lower-case hex letter so canonical validation is actually exercised.
- `tests/unit/RL.StagedMigrationTests.pas`: uncertain-commit scenario expects
  exact derived `EStageCommitUncertain`; other scenarios keep
  `EStageMigration`.
- `tests/unit/RL.WindowsPrintBackendTests.pas`: removed manual `FFake.Free`
  after backend interface release had already freed it.

No original method was removed or renamed; authored unit count remains **733**
and integration count remains **57**. Every baseline failure/error method has a
recorded root cause/correction/final result in
[failure register](P05-RT2-failure-register.md).

## Priority runtime area review

- **Print agent lifecycle:** queue-held startup iteration returns `aioQueueHeld`
  without claim; existing startup/stop/timeout/cancellation/destructor tests all
  pass, including across 10 final Debug full-suite runs.
- **Print Center:** revoked/stale binding hash clearing, item selection
  isolation, recovery evidence validation, preview dimension classification,
  supersession/stale-generation/recovery tests pass; no production enablement.
- **Print request services:** journal scope fixture corrected; journal
  round-trip/corruption/version/fingerprint/downgrade/wrong-UUID tests pass with
  isolated temp directories; no DB access.
- **Rendering:** geometry, bitmap, stock, preview and historical proof tests
  pass; missing stock-dimension classification corrected.
- **Windows backend:** qualification-only `TFakeWindowsPrintApi` tests pass after
  fixture lifetime fix; state-machine terminal and multiple-match observation
  corrected; no real spooler/printer/USB access.
- **Security:** role restriction, disabled actors, unauthorized operations,
  diagnostic sanitization, production-disabled policy and agent-only contract
  tests pass; no privilege or policy changes.

## Final clean rebuild after production changes

Because production source changed, the complete RT1 Debug/Release 10-target
build matrix was repeated from final source in a fresh root:

`C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01`

- Debug 10/10 PASS, Release 10/10 PASS (20/20).
- Compiler errors, warnings, hints, fatals: **0 / 0 / 0 / 0**.
- All 20 artifacts PE AMD64; hashes recorded in
  [P05-RT2-final-build-artifacts.json](P05-RT2-final-build-artifacts.json).
- Final unit-test executables:
  - Debug: `...\Debug\RadheFoundationTests\RadheFoundationTests.exe`, 5,779,968
    bytes, SHA-256 `1d1af25c79053c9f3e4e06a85c8c3b2647d2b716927765c04d7bf485172b4ced`.
  - Release: `...\Release\RadheFoundationTests\RadheFoundationTests.exe`,
    5,604,864 bytes, SHA-256
    `af623af44ca53f17e55b6fb060a5a11bfe142a0eac188ad8a919039c8406e18d`.

No compiler suppression flags were added; same authorized toolchain and
config-specific flags were used. Toolchain provenance remains **NOT QUALIFIED**.

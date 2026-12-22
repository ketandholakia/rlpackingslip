# P05-RT2 failure register

**77 BASELINE FAILURES/ERRORS CLASSIFIED - ALL REMEDIATED AND FINAL PASS**

Date: 2026-12-22. Branch: `codex/phase-05-rt2-dunitx-unit-tests`.
Baseline checkpoint: RT1 commit `267a4255caf8799c84be65ccd0c0903485d7a543`.
Complete per-method machine-readable records:
[P05-RT2-failure-register.json](P05-RT2-failure-register.json).

Classification key: **A** production source defect; **B** incorrect/obsolete
test expectation; **C** test fixture initialization defect; **D** shared-state
contamination; **E** timing/concurrency defect; **F** environment dependency;
**G** test-runner defect; **H** resource lifetime defect; **I** unresolved
architectural issue. No D/G/I unresolved defect remains in RT2.

## Baseline classification summary

| Classification | Groups | Baseline methods |
|---|---:|---:|
| A - Production source defect | 8 | 11 |
| B - Incorrect/obsolete test expectation | 3 | 3 |
| C - Test fixture initialization defect | 3 | 9 |
| E/H - Qualification fixture timing/lifetime defect | 1 | 1 |
| H - Test fixture resource lifetime defect | 2 | 53 |
| **Total** | **17** | **77** |

Supplementary issues observed during remediation/stability are recorded below
as F-04 follow-up and F-18; the three failed Release long-temp-root runs remain
visible in [stability results](P05-RT2-stability-results.md).

## Baseline failure records (all 77 methods covered)

| ID | Fixture | Method(s) | Expected / actual at baseline | Exception / diagnostic | Class | Source location | Root cause | Correction | Regression coverage | Final |
|---|---|---|---|---|---|---|---|---|---|---|
| F-01 | `TPrintAgentRuntimeTests` | `StartupQueueHeldPausesAgent` | Iteration outcome `aioQueueHeld` (3) / `aioDisconnected` (7) | `Expected [3] but got [7]` | A | `src/application/RL.PrintAgentRuntime.pas` (`RunSingleIteration`) | Paused/queue-held state checked after nil connection/backend/processor check; startup hold intentionally releases resources | Check `alsPaused` and return `aioQueueHeld` before resource-nil check | Existing lifecycle/startup tests; 10 final Debug runs | PASS |
| F-02 | `TPrintAgentStartupV2Tests` | `StartupHoldPausesWithoutClaim` | Iteration outcome `aioQueueHeld` (3) / `aioDisconnected` (7) | `Expected [3] but got [7]` | A | `src/application/RL.PrintAgentRuntime.pas` (`RunSingleIteration`) | Same ordering defect as F-01 | Same production correction | Existing V2 startup tests; 10 final Debug runs | PASS |
| F-03 | `TPrintAgentV2ContractTests` | `ManifestRequiresMigrationThirteen` | Manifest length 13 / 15 | `Expected [13] but got [15]` | B | `tests/unit/RL.PrintAgentV2ContractTests.pas` | Test retained obsolete exact length 13 while approved manifest includes 014/015; original invariant is migration-013 presence/order/checksum and compatibility with later forward migrations | Assert active baseline count 15; versions 1..13 in order; migration 013 checksum/file at index 12; explicit 014/015 versions/checksums; predecessor integrity stays in `ManifestPreservesPriorChecksums` | Same fixture + static migration validators | PASS |
| F-04 | `TPrintBackendTests` | `BarrierBlocksUntilExplicitRelease` | Worker blocks until explicit release and is freed once / raced arrival, then double-free after first fix | Condition failure; later `Invalid pointer operation` | E + follow-up H | `tests/qualification/RL.MockPrinterBackend.pas`; `tests/unit/RL.PrintBackendTests.pas` | `WaitUntilArrived` returned immediately if entry not yet created; anonymous thread had `FreeOnTerminate=True` and was manually freed | Pre-create/lookup barrier entry under lock before wait; set `Worker.FreeOnTerminate := False` before start and free once after WaitFor | Same test in all final runs | PASS |
| F-05 | `TPrintCenterBindingTests` | `BindingSelectionRejectsRevoked`, `BindingSelectionRejectsStaleApproval`, `BindingRevocationAfterSelectionBlocksSubmit` | No active `Binding.BindingHash` / retained `aaaa...` hash | `Expected [] but got [aaaaaaaa...]` | A | `src/application/RL.PrintCenterController.pas` (`SelectBinding`) | `FBindingHash` cleared but copied invalid record still carried `BindingHash` | Clear `Candidate.BindingHash := ''` before assigning invalid candidate | Same 3 tests + revalidation tests | PASS |
| F-06 | `TPrintCenterPreviewTests` | `PreviewMissingStockDimensionsError` | `PREVIEW_MISSING_STOCK_DIMENSIONS` / `PREVIEW_UNSUPPORTED_PROFILE` | String assertion failure | A | `src/application/RL.PrintCenterController.pas` (`BuildPreview`) | `ReadSlipStock` widthUm/heightUm bounds error text did not contain `DIMENSION`, so mapped to unsupported profile | Classify `WIDTHUM`/`HEIGHTUM` dimension-bound messages as missing stock dimensions | Same test + preview validation tests | PASS |
| F-07 | `TPrintCenterQueueReaderTests` | 18 reader/controller methods (see inventory JSON) | Tests execute and tear down once / all 18 errored in TearDown | `Invalid pointer operation` | H | `tests/unit/RL.PrintCenterQueueReaderTests.pas` | `FQueueController` held interface reference to `FReader`; TearDown called `FReader.Free` after interface already auto-freed it | Store `FReader` as interface field; release with `FReader := nil` after controller free; remove manual Free | All 18 fixture methods + final repeated runs | PASS |
| F-08 | `TPrintCenterQueueRecoveryTests` | `ProtectedQueueDetailUsesExistingProtectedStatus` | Header `SubmittedCount` 1 / 2 | `Expected [1] but got [2]` | C | `tests/unit/RL.PrintCenterQueueRecoveryTests.pas` | Fixture helper sets `SubmittedCount=2`; test adjusted other counts but not submitted count for its single submitted attempt | Set synthetic detail `SubmittedCount := 1` | Same test | PASS |
| F-09 | `TPrintCenterQueueRecoveryTests` | `QueueControllerResolveJournalRequiresEvidence` | `poValidationFailed` / `poSuccess` (0) | `Expected [1] but got [0]` | A | `src/application/RL.PrintCenterQueue.pas` (`ResolveRecoveryJournal`) | Early validation failure exited with default `poSuccess` outcome | Set `Result.Outcome := poValidationFailed` before Exit in invalid evidence/action branch | Same test + supervisor recovery success/denial tests | PASS |
| F-10 | `TPrintCenterSelectionTests` | `SetItemSelectedSelectsAllBoxes`, `SetItemSelectedFalseClearsItem` | Preserve only other-item selections / unrelated rows added | `Expected [2] got [5]`; `Expected [1] got [5]` | A | `src/application/RL.PrintCenterController.pas` (`SetItemSelected`) | Candidate loop added all rows outside target item rather than only selected labels from other items | Add only rows whose ItemID differs and label is selected; append target-item rows when Selected=True | Same 2 tests + selection/range/box tests | PASS |
| F-11 | `TPrintCenterSelectionTests` | `ProductAllSelectionIndicator` | All three rows `pcssAll` / ProductID 200 row `pcssNone` | `Expected [2] but got [0]` | B | `tests/unit/RL.PrintCenterSelectionTests.pas` | Stale fixture expectation treated ProductID 200 row as selected when selecting ProductID 100 | Assert ProductID 100 rows have 2 selected boxes and all state; explicitly assert ProductID 200 row is `pcssNone`/0 | Same test + partial/selection tests | PASS |
| F-12 | `TPrintRequestHardeningTests` | `JournalRoundTripAndEvidence`, `JournalRejectsCorruptTruncated`, `JournalRejectsUnsupportedVersionAndUuid`, `JournalFingerprintMismatchPreserved`, `JournalScopesIsolated`, `JournalRememberRejectsDowngrade`, `JournalClearWrongUuidPreserved` | Valid journal operations / all 7 errors | `EPrintRequest: The print request could not be completed.` (scope check) | C | `tests/unit/RL.PrintRequestHardeningTests.pas` (`MakePending`) | Parameter `Scope` shadowed `TPrintCommand.Scope` inside `with`, leaving command scope empty | Rename parameter to `ScopeName` and assign `Scope := ScopeName` | All 7 journal tests + missing directory/scope test | PASS |
| F-13 | `TPrintRequestHardeningTests` | `InvalidEpochRejected` | Lowercase canonical epoch rejected / fingerprint succeeded | `Expected [1] but got [0]` | C | `tests/unit/RL.PrintRequestHardeningTests.pas` | Fixture called `LowerCase` on all-decimal GUID with no hex letter, leaving canonical epoch unchanged | Set fixture epoch to lowercase invalid GUID containing hex letter | Same test + constructor canonical epoch checks | PASS |
| F-14 | `TWindowsPrintBackendTests` | 35 methods (see inventory JSON) | Fake-backend tests complete / all 35 errored in TearDown | `Invalid pointer operation` | H | `tests/unit/RL.WindowsPrintBackendTests.pas` (`TearDown`) | `FBackend` interface released and auto-freed `TFakeWindowsPrintApi`; TearDown then called `FFake.Free` | Remove manual `FFake.Free`; release `FBackend`/clock only | All 35 methods + repeated final runs | PASS |
| F-15 | `TPrinterSpoolTests` | `StateMachineAcceptedSequence` | `wdsAccepted` sets `Terminal=True` / Terminal false | Condition failure (Terminal true expected) | A | `src/application/RL.PrinterSubmission.pas` (`TWindowsDocumentStateMachine.Advance`) | Advance set spool boundary but never marked accepted stage terminal | Set `FTerminal := True` when `FStage = wdsAccepted` | Same test + state-machine ordering/terminal tests | PASS |
| F-16 | `TPrinterSpoolTests` | `ObservationMultipleMatchesIsUnknown` | Multiple tag matches with JobID=0 -> `pokUnknown` with multiple detail / mismatch detail | Condition failure (detail predicate) | A | `src/application/RL.PrinterSpool.pas` (`ObserveSpoolState`) | Match required `JobID > 0`; JobID=0 tag-only lookups were treated as mismatches | Count tag matches in queue when JobID<=0; preserve known-ID mismatch behavior | Same test + related observation tests | PASS |
| F-17 | `TStagedMigrationTests` | `UncertainCommitNeverRetries` | Base `EStageMigration` / derived `EStageCommitUncertain` | `Method raised [EStageCommitUncertain] was expecting [EStageMigration]` | B | `tests/unit/RL.StagedMigrationTests.pas` (`Scenario`) | DUnitX `WillRaise` checks exact class; production intentionally raises `EStageCommitUncertain` for uncertain commit | Expect `EStageCommitUncertain` specifically for `Failure='commit'`; retain `EStageMigration` for other scenarios | Same test + all staged migration scenarios | PASS |

## Supplementary observed issue (not baseline)

| ID | Fixture / method | Observed | Class | Root cause | Correction / result |
|---|---|---|---|---|---|
| F-18 | `TDispatchWorkflowTests.LocalJournalRoundTripAndExactClear` in Release stability runs 01-03 | Runs 01-03 exited 1 (732 passed, 1 error): `Cannot create file ...print-request...json.<guid>.tmp: system cannot find the path specified` | F - Environment dependency (qualification temp root path length) | Qualification run root name caused the hashed journal temp path to reach the Windows legacy 260-character path limit; shorter isolated temp roots pass deterministically | Original failed runs retained in stability evidence. Repeated 3 consecutive Release stability runs with dedicated short temp roots `%TEMP%\RL2T_RS1..3\temp`; all 733/733 passed. No automatic retry or production suppression added. |

## Classification notes

- Baseline failure/error counts reconcile exactly: 17 failures + 60 errors =
  77 records; all 77 are listed in [P05-RT2-failure-register.json](P05-RT2-failure-register.json)
  and all pass in final Debug/Release runs.
- Production source defects were corrected in production source; no
  business/security invariant was weakened.
- No fixture was disabled, skipped, removed, commented out or made to pass by
  removing meaningful assertions. The migration assertion retains exact
  historical migration-013 checks while adding explicit later-baseline checks.

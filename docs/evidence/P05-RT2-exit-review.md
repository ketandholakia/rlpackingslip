# P05-RT2 exit review

**P05-RT2 UNIT TEST QUALIFICATION PASSED - READY FOR ISOLATED FIREDAC INTEGRATION**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Current branch: `codex/phase-05-rt2-dunitx-unit-tests`.
Current HEAD: `267a4255caf8799c84be65ccd0c0903485d7a543` (RT1 checkpoint).
RT2 source/test corrections and RT2 evidence files remain **uncommitted** for
operator review; no push, merge or tag occurred. Changes are restricted to
`D:\github\RLpackingslip`; no unrelated repository was inspected.

## 1. RT1 checkpoint

Local RT1 checkpoint commit created as authorized:

`267a4255caf8799c84be65ccd0c0903485d7a543` -
`fix(p05-rt1): qualify Win64 Debug and Release builds` (56 reviewed RT1 files).
Working tree was clean after checkpoint; RT2 branch was created from it.

## 2. Current branch and HEAD

- Branch: `codex/phase-05-rt2-dunitx-unit-tests`
- HEAD: `267a4255caf8799c84be65ccd0c0903485d7a543`
- No RT2 commit/push/merge/tag; RT2 remediation changes uncommitted.

## 3. Original Debug unit results

Baseline RT1 Debug executable:
`C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02\Debug\RadheFoundationTests\RadheFoundationTests.exe`,
SHA-256 `4a578d8de68f51391b779c2615a387b2d2b0a1dda0e8a462e55522f358dececf`.
Run root:
`C:\Users\ketan\AppData\Local\Temp\RL_RT2_baseline_20261222_01\run`.

| Baseline metric | Result |
|---|---:|
| Exit code | 1 |
| Duration | 15.280 s |
| Fixtures discovered / expected | 40 / 40 |
| Unit methods discovered / expected / executed | 733 / 733 / 733 |
| Passed | 656 |
| Failed assertions | 17 |
| Errored exceptions | 60 |
| Ignored / skipped / not-run | 0 / 0 / 0 |
| Missing expected / unexpected extra | 0 / 0 |
| Console vs NUnit XML match | Yes |

Full baseline details: [baseline results](P05-RT2-baseline-results.md) and
[P05-RT2-baseline-results.json](P05-RT2-baseline-results.json).
Raw baseline XML SHA-256:
`40c344f61381d371eff02a2970e08014c6d26c4284972ddf83785f057a73b5bb`;
console log SHA-256:
`7980394239c7ff905edc324fc91a7b942f097feea4760d5dd6caff6b33b95a61`.

## 4. Original failure and error inventory

77 baseline failure/error methods (17 failures + 60 errors) were classified:

- **A production source defect:** 8 groups / 11 methods.
- **B incorrect or obsolete test expectation:** 3 groups / 3 methods.
- **C test fixture initialization defect:** 3 groups / 9 methods.
- **E/H qualification fixture timing/lifetime defect:** 1 group / 1 method.
- **H test fixture resource lifetime defect:** 2 groups / 53 methods.
- No unresolved D (shared contamination), G (runner defect) or I
  (architectural) item remains.

Per-method expected/actual/exception/location/root-cause/correction/final-result
records: [failure register](P05-RT2-failure-register.md) and
[P05-RT2-failure-register.json](P05-RT2-failure-register.json).
One supplementary environment issue (three Release long-temp-root stability
failures in `LocalJournalRoundTripAndExactClear`) was investigated and is
retained as F-18 in the failure register/stability evidence.

## 5. Root causes and corrections

Production source corrections (7 defects across 5 files):

1. `RL.PrintAgentRuntime.RunSingleIteration`: return `aioQueueHeld` for paused
   startup queue hold before requiring released connection/processor.
2. `RL.PrintCenterController.SelectBinding`: clear `Candidate.BindingHash` when
   revoked/stale so no active binding hash remains.
3. `RL.PrintCenterController.SetItemSelected`: preserve only selected labels of
   other items; do not add unrelated items.
4. `RL.PrintCenterController.BuildPreview`: classify width/height stock bounds
   failures as `PREVIEW_MISSING_STOCK_DIMENSIONS`.
5. `RL.PrintCenterQueue.ResolveRecoveryJournal`: invalid evidence/action returns
   `poValidationFailed`, not default `poSuccess`.
6. `RL.PrinterSubmission.Advance`: mark `wdsAccepted` terminal.
7. `RL.PrinterSpool.ObserveSpoolState`: detect multiple queues/tag matches when
   `JobID=0`; preserve mismatch behavior for known IDs.

Test/qualification fixture corrections are listed in
[remediation report](P05-RT2-remediation-report.md): shadowed scope, obsolete
manifest/product expectations, exact derived exception, barrier race/thread
lifetime, fake API/reader teardown double-free, inconsistent synthetic header
count, and invalid lowercase epoch fixture. No assertion was weakened; the
ProductAll test gained explicit unselected-product assertions.

## 6. Known migration assertion resolution

`RL.PrintAgentV2ContractTests.ManifestRequiresMigrationThirteen` original
invariant was migration 013 availability, identity, ordering and checksum.
Updated test now verifies:

- current approved active manifest count is exactly **15**;
- versions 1..13 remain in ascending order with migration 013 at index 12;
- migration 013 checksum equals `ProtectedAgentQueueContractSHA256` and file
  identity contains `013_protected_agent_queue_contract.sql`;
- forward migrations 014/015 extend the baseline with exact versions and
  checksums (`PrintCenterReadersMigrationSHA256`,
  `OperationalStatusMigrationSHA256`);
- predecessor checksum coverage remains in `ManifestPreservesPriorChecksums`.

No blanket replacement of 13 with 15 was made; historical 013 checks are
preserved. No migration file changed; migration 015 SHA-256 remains
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.

## 7. Final Debug test results

Final Debug executable:
`C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01\Debug\RadheFoundationTests\RadheFoundationTests.exe`,
size 5,779,968 bytes, PE AMD64, SHA-256
`1d1af25c79053c9f3e4e06a85c8c3b2647d2b716927765c04d7bf485172b4ced`.

- Exit 0; duration **17.695 s**; 733 discovered/executed/passed; 0 failed,
  0 errored, 0 ignored/skipped/not-run; 40/40 fixtures; 0 missing/extra named
  tests; console/XML totals match.
- Full result: [Debug results](P05-RT2-debug-results.md) and
  [P05-RT2-debug-results.json](P05-RT2-debug-results.json).

## 8. Final Release test results

Final Release executable:
`C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01\Release\RadheFoundationTests\RadheFoundationTests.exe`,
size 5,604,864 bytes, PE AMD64, SHA-256
`af623af44ca53f17e55b6fb060a5a11bfe142a0eac188ad8a919039c8406e18d`.

- Exit 0; duration **13.615 s**; 733 discovered/executed/passed; 0 failed,
  0 errored, 0 ignored/skipped/not-run; 40/40 fixtures; 0 missing/extra named
  tests; console/XML totals match; discovered/executed identities exactly
  equal to Debug and baseline.
- Full result: [Release results](P05-RT2-release-results.md) and
  [P05-RT2-release-results.json](P05-RT2-release-results.json).

## 9. Stability repetition results

- Debug: **10/10** final-build full-suite runs PASS (733/733 each), including
  3 consecutive stability runs; all timing-sensitive lifecycle, cancellation,
  timeout, journal, controller and backend fixtures exercised 10 times.
- Release: initial 3 stability runs failed 1 error each in
  `TDispatchWorkflowTests.LocalJournalRoundTripAndExactClear` due qualification
  run-root path reaching Windows 260-character limit (F-18). Original failures
  retained; corrected dedicated short isolated temp roots produced **3/3**
  consecutive Release runs PASS (733/733 each, exit 0). `final-release-01` also
  passed.
- No leftover temp files/directories, locked journal files, process hangs or
  cross-test contamination detected in 17 checked runs. No automatic retry or
  failure suppression was implemented.
- Details: [stability results](P05-RT2-stability-results.md) and
  [P05-RT2-stability-results.json](P05-RT2-stability-results.json).

## 10. Runner integrity results

Verified with actual active runner guards and controlled disposable DUnitX
fixtures outside repo: empty discovery fails nonzero, missing/wrong/failed/
errored/ignored reports are rejected, stale/missing report files rejected,
failed assertions and test/runner/fixture exceptions produce nonzero exit,
active runner rejects invalid/existing report paths (exit 2), and console
totals match NUnit XML for baseline, final Debug and final Release. Exact
count guard 733 unchanged. See
[runner integrity](P05-RT2-runner-integrity.md) and
[P05-RT2-runner-integrity.json](P05-RT2-runner-integrity.json).

## 11. Compiler results after remediation

Clean rebuild in fresh final root
`C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01`:
**Debug 10/10 + Release 10/10 = 20/20 PASS**; compiler errors **0**,
warnings **0**, hints **0**, fatals **0**. No suppression. All 20 artifacts are
PE AMD64; full hashes in
[P05-RT2-final-build-artifacts.json](P05-RT2-final-build-artifacts.json).
Toolchain provenance/licensing remains **NOT QUALIFIED**; no installation
integrity or licensing resolution is claimed.

## 12. Final authored unit inventory

**733 unit test methods across 40 registered fixtures**; all 733 discovered and
executed. Original 733 methods preserved (no method replacement/removal).
Source inventory: 10 DPR targets, 790 authored tests total.

## 13. Preserved integration inventory

**57 integration methods** preserved across T01 (6), T02 (6), T03 (9), T05A
(36). No integration executable was run; no Firebird connection, migration
execution, database operation, printer/spooler/USB access, production
application/agent launch or production enablement occurred.

## 14. Static validation results

- All **17/17** existing source validators exit 0.
- `qualify_p05a_r4.py source` and `qualify_p05f_r3b_runtime.py source`: 10 DPR
  targets, 790 authored tests, 67 P05-A; migrations 001-015 verified.
- Negative controls **8/8 PASS**; synthetic runtime package tests **8/8 OK**;
  `test_qualify_p05a_r4.py` 6 tests OK.
- Python AST parsed 22 tools with 0 errors; `git diff --check` clean.
- Migration 015 SHA-256:
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
- DUnitX fixture registration matches all 40 fixture classes; no missing/extra
  registrations.

## 15. Complete changed-file inventory (RT2, uncommitted)

Production source (5):
- `src/application/RL.PrintAgentRuntime.pas`
- `src/application/RL.PrintCenterController.pas`
- `src/application/RL.PrintCenterQueue.pas`
- `src/application/RL.PrinterSpool.pas`
- `src/application/RL.PrinterSubmission.pas`

Test/qualification source (9):
- `tests/qualification/RL.MockPrinterBackend.pas`
- `tests/unit/RL.PrintAgentV2ContractTests.pas`
- `tests/unit/RL.PrintBackendTests.pas`
- `tests/unit/RL.PrintCenterQueueReaderTests.pas`
- `tests/unit/RL.PrintCenterQueueRecoveryTests.pas`
- `tests/unit/RL.PrintCenterSelectionTests.pas`
- `tests/unit/RL.PrintRequestHardeningTests.pas`
- `tests/unit/RL.StagedMigrationTests.pas`
- `tests/unit/RL.WindowsPrintBackendTests.pas`

RT2 evidence markdown (8):
- `docs/evidence/P05-RT2-baseline-results.md`
- `docs/evidence/P05-RT2-failure-register.md`
- `docs/evidence/P05-RT2-remediation-report.md`
- `docs/evidence/P05-RT2-runner-integrity.md`
- `docs/evidence/P05-RT2-debug-results.md`
- `docs/evidence/P05-RT2-release-results.md`
- `docs/evidence/P05-RT2-stability-results.md`
- `docs/evidence/P05-RT2-exit-review.md`

RT2 machine-readable evidence JSON (7):
- `docs/evidence/P05-RT2-baseline-results.json`
- `docs/evidence/P05-RT2-failure-register.json`
- `docs/evidence/P05-RT2-debug-results.json`
- `docs/evidence/P05-RT2-release-results.json`
- `docs/evidence/P05-RT2-stability-results.json`
- `docs/evidence/P05-RT2-runner-integrity.json`
- `docs/evidence/P05-RT2-final-build-artifacts.json`

No migration, integration test, application DPR/project, credential or
generated executable/DCU/log is modified or staged.

## 16. Remaining runtime limitations

1. Toolchain provenance/licensing/integrity findings remain **NOT QUALIFIED**;
   operator direction covered use of existing toolchain only.
2. Integration tests remain unexecuted by RT2 boundary; Firebird/FireDAC,
   migration execution, physical printer/spooler/USB, VCL/runtime UI and
   production issue/printing remain unverified and must be separately
   authorized.
3. Qualification long temp-root paths can exceed Windows legacy path limits for
   deeply nested local journal filenames; short dedicated temp roots were used
   for successful stability qualification. Do not claim long temp-path support.
4. No production enablement or release readiness beyond the unit-test exit
   verdict is claimed.

## 17. Proposed RT2 checkpoint message

`fix(p05-rt2): execute and remediate Win64 unit tests`

STOP after operator review. Do not execute integration tests, connect to
Firebird, launch application/agent, access printers/spooler/USB, enable
production, start RT3/P05-G/P06, or commit/push/merge/tag without separate
operator approval.

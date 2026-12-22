# P05-RT2 baseline unit results

**BASELINE EXECUTED BEFORE REMEDIATION - 733/733 DISCOVERED AND EXECUTED**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05-rt2-dunitx-unit-tests`.
RT1 checkpoint commit: `267a4255caf8799c84be65ccd0c0903485d7a543` (`fix(p05-rt1): qualify Win64 Debug and Release builds`).
Toolchain provenance remains **NOT QUALIFIED** as disclosed in the RT1 evidence; RT2 execution used the operator-authorized existing Delphi toolchain.

## Preflight and isolation

- Inspected `tests/unit/RadheFoundationTests.dpr`, all 40 registered unit
  fixtures, the 733 authored unit methods, `tools/qualify_p05f_r3b_runtime.py`,
  the R3B runtime handover and the RT1 artifact inventory.
- `RadheFoundationTests.dpr` registers exactly 40 fixture classes; source
  inventory maps those classes to 40 unit files and 733 unique named methods.
  No missing/extra fixture registration was found.
- Verified RT1 Debug unit-test executable:
  `C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02\Debug\RadheFoundationTests\RadheFoundationTests.exe`,
  size 5,778,432 bytes, PE AMD64, SHA-256
  `4a578d8de68f51391b779c2615a387b2d2b0a1dda0e8a462e55522f358dececf`
  (matches RT1 `artifacts.json`).
- Verified RT1 Release unit-test executable hash for later use:
  `821843f19c8f745e63bdae30d6c2506d61525377affb48cb84e2bc4620256112`
  (matches RT1 `artifacts.json`).
- Static review confirmed unit fixtures use in-memory doubles
  (`TMockPrintQueue`, `TMockPrinterBackend`, `TFakeAgentQueueConnection`,
  `TPrintCenterTestDouble` types, `TFakeWindowsPrintApi`) and no real Firebird
  connection, production database, spooler, printer, USB device, queue agent or
  application entry point is invoked. Only disposable local test directories
  under the isolated TEMP/TMP are used.
- The baseline was run with a fresh run directory outside the repository:
  `C:\Users\ketan\AppData\Local\Temp\RL_RT2_baseline_20261222_01\run`.
  The helper set minimal process-local environment, cwd=`run\work`, dedicated
  `TEMP`/`TMP`=`run\temp`, bounded 300-second timeout, and captured stdout/stderr
  and NUnit XML. No integration test executable was run.

## Exact command and artifact identity

```powershell
.\.venv\Scripts\python.exe -X utf8 -B C:\Users\ketan\AppData\Local\Temp\opencode\rt2_run.py `
  --exe "C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02\Debug\RadheFoundationTests\RadheFoundationTests.exe" `
  --label baseline-debug-01 `
  --outdir "C:\Users\ketan\AppData\Local\Temp\RL_RT2_baseline_20261222_01\run" `
  --config Debug --timeout 300
```

Executable launched:

```text
C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02\Debug\RadheFoundationTests\RadheFoundationTests.exe
C:\Users\ketan\AppData\Local\Temp\RL_RT2_baseline_20261222_01\run\RadheFoundationTests.xml
```

- Exit code: **1** (expected for failing baseline; runner does not stop at first failure)
- Duration: **15.280 s**
- Report SHA-256: `40c344f61381d371eff02a2970e08014c6d26c4284972ddf83785f057a73b5bb`
- Console log SHA-256: `7980394239c7ff905edc324fc91a7b942f097feea4760d5dd6caff6b33b95a61`
- Machine-readable baseline summary: [P05-RT2-baseline-results.json](P05-RT2-baseline-results.json)
- Full raw baseline XML/log remain at the run path above with recorded hashes.

## Baseline counts and named inventory

| Metric | Result |
|---|---:|
| Expected fixtures / discovered fixtures | 40 / 40 |
| Expected methods / discovered tests | 733 / 733 |
| Missing expected named tests | 0 |
| Unexpected extra tests | 0 |
| Tests executed | 733 |
| Tests passed | 656 |
| Tests failed (assertion failures) | 17 |
| Tests errored (exceptions) | 60 |
| Tests ignored / skipped / not-run | 0 / 0 / 0 |
| Console vs NUnit XML totals | Match |

Console totals: Found 733, Ignored 0, Passed 656, Leaked 0, Failed 17,
Errored 60. NUnit root: total=733, errors=60, failures=17, ignored=0,
not-run=0, skipped=0, invalid=0, inconclusive=0.

## Baseline failure distribution

| Fixture | Failure/error methods | Failure | Error |
|---|---:|---:|---:|
| `TPrintAgentRuntimeTests` | 1 | 1 | 0 |
| `TPrintAgentStartupV2Tests` | 1 | 1 | 0 |
| `TPrintAgentV2ContractTests` | 1 | 1 | 0 |
| `TPrintBackendTests` | 1 | 1 | 0 |
| `TPrintCenterBindingTests` | 3 | 3 | 0 |
| `TPrintCenterPreviewTests` | 1 | 1 | 0 |
| `TPrintCenterQueueReaderTests` | 18 | 0 | 18 |
| `TPrintCenterQueueRecoveryTests` | 2 | 2 | 0 |
| `TPrintCenterSelectionTests` | 3 | 3 | 0 |
| `TPrintRequestHardeningTests` | 8 | 1 | 7 |
| `TPrinterSpoolTests` | 2 | 2 | 0 |
| `TStagedMigrationTests` | 1 | 1 | 0 |
| `TWindowsPrintBackendTests` | 35 | 0 | 35 |
| **Total** | **77** | **17** | **60** |

Complete per-method expected/actual/exception/root-cause/correction/final-result
records are in [failure register](P05-RT2-failure-register.md) and
[P05-RT2-failure-register.json](P05-RT2-failure-register.json).

The original baseline results were preserved before any test expectation or
source remediation. Integration tests (57 methods across T01/T02/T03/T05A)
were not executed.

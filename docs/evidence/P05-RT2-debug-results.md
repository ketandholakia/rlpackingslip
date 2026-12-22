# P05-RT2 Debug unit results

**FINAL DEBUG SUITE - 733 / 733 PASS - 40 / 40 FIXTURES**

Date: 2026-12-22. Branch: `codex/phase-05-rt2-dunitx-unit-tests`.
Machine-readable result:
[P05-RT2-debug-results.json](P05-RT2-debug-results.json).
Final clean build root:
`C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01`.
Build/artifact inventory:
[P05-RT2-final-build-artifacts.json](P05-RT2-final-build-artifacts.json).

## Build identity and configuration

- Debug unit executable:
  `C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01\Debug\RadheFoundationTests\RadheFoundationTests.exe`
- Size: **5,779,968 bytes**; PE machine: **AMD64 (0x8664)**
- SHA-256: `1d1af25c79053c9f3e4e06a85c8c3b2647d2b716927765c04d7bf485172b4ced`
- Build configuration: Debug; explicit DCC flags `-$D+ -$O-` for the direct
  compiler unit-runner target. Build log under
  `RL_RT2_final_build_20261222_01\Debug\RadheFoundationTests\build.log` has
  0 warnings / 0 hints / 0 errors / 0 fatals.
- The production-source remediation required a complete clean rebuild of all
  10 DPR targets in Debug and Release: **20/20 PASS**, 0 compiler
  errors/warnings/hints/fatals. No warnings were suppressed. Toolchain
  provenance remains **NOT QUALIFIED** per RT1 evidence.

## Execution and isolated environment

```powershell
.\.venv\Scripts\python.exe -X utf8 -B C:\Users\ketan\AppData\Local\Temp\opencode\rt2_run.py `
  --exe "C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01\Debug\RadheFoundationTests\RadheFoundationTests.exe" `
  --label final-debug-01 `
  --outdir "C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_debug_20261222_01" `
  --config Debug --timeout 300
```

- Fresh isolated output root:
  `C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_debug_20261222_01`
- Task directory `work\`, dedicated `temp\`, minimal process-local environment.
- Exit code: **0**
- Wall duration: **17.695 s** (NUnit runner time 17.589 s)
- Report: `...\RadheFoundationTests.xml`, SHA-256
  `fe0c603169a17b3a12e707f2b54e94a83a6ce83f35edf94c605ca734dacc8205`
- Console log: `...\RadheFoundationTests.log`, SHA-256
  `4bcee590f262cdc5e61f87d42dee5a0744edc80e2d79cf5cd7c682685be72278`

## Final Debug counts

| Metric | Result |
|---|---:|
| Expected / discovered fixtures | 40 / 40 |
| Expected / discovered methods | 733 / 733 |
| Executed | 733 |
| Passed | 733 |
| Failed | 0 |
| Errored | 0 |
| Ignored / skipped / not-run | 0 / 0 / 0 |
| Missing expected named tests | 0 |
| Unexpected extra tests | 0 |
| Console vs NUnit XML totals | Match |
| Process exit code | 0 |

The 733 discovered `(fixture, method)` identities are exactly equal to
baseline identities and to final Release identities. Baseline had 17 failures
and 60 errors; every one of those 77 methods now passes. No authored method was
removed, renamed, disabled or skipped.

## Repeat execution

Final Debug executable was run 10 independent times in total (1 final result
run + 3 consecutive stability runs + 6 timing-sensitive repetitions), all 733/733
PASS and exit 0. Details/hashes are in
[stability results](P05-RT2-stability-results.md).

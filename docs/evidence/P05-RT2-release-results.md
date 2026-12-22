# P05-RT2 Release unit results

**FINAL RELEASE SUITE - 733 / 733 PASS - 40 / 40 FIXTURES**

Date: 2026-12-22. Branch: `codex/phase-05-rt2-dunitx-unit-tests`.
Machine-readable result:
[P05-RT2-release-results.json](P05-RT2-release-results.json).

## Build identity and configuration

- Release unit executable:
  `C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01\Release\RadheFoundationTests\RadheFoundationTests.exe`
- Size: **5,604,864 bytes**; PE machine: **AMD64 (0x8664)**
- SHA-256: `af623af44ca53f17e55b6fb060a5a11bfe142a0eac188ad8a919039c8406e18d`
- Build configuration: Release; explicit DCC flags `-$D- -$O+` for the direct
  compiler unit-runner target. Build log under
  `RL_RT2_final_build_20261222_01\Release\RadheFoundationTests\build.log` has
  0 warnings / 0 hints / 0 errors / 0 fatals.
- Complete post-remediation clean build: Debug 10/10 + Release 10/10 = 20/20
  PASS, zero compiler diagnostics. Authorized existing toolchain provenance
  remains **NOT QUALIFIED** as disclosed in RT1 evidence.

## Execution and isolated environment

```powershell
.\.venv\Scripts\python.exe -X utf8 -B C:\Users\ketan\AppData\Local\Temp\opencode\rt2_run.py `
  --exe "C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01\Release\RadheFoundationTests\RadheFoundationTests.exe" `
  --label final-release-01 `
  --outdir "C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_release_20261222_01" `
  --config Release --timeout 300
```

- Fresh isolated output root:
  `C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_release_20261222_01`
- Task directory `work\`, dedicated `temp\`, minimal process-local environment.
- Exit code: **0**
- Wall duration: **13.615 s** (NUnit runner time 13.520 s)
- Report: `...\RadheFoundationTests.xml`, SHA-256
  `ebaeb0ecb876a5a6841a6a1772b3bb4172068a9171b0593d5598b86229c741b7`
- Console log: `...\RadheFoundationTests.log`, SHA-256
  `4bcee590f262cdc5e61f87d42dee5a0744edc80e2d79cf5cd7c682685be72278`

## Final Release counts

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

## Debug vs Release comparison

- Discovered identities: exactly equal 733 unique `(fixture, method)` pairs.
- Executed identities: exactly equal 733; all executed.
- Passed counts: Debug 733/733 and Release 733/733.
- Failure/error/skip behavior: both 0 failures, 0 errors, 0 ignored/skipped.
- Timing: Debug final 17.695 s; Release final 13.615 s. Timing-sensitive
  lifecycle/journal/controller fixtures passed in both configurations and in
  repeated stability runs.
- Configuration-specific difference observed only in normal Debug build
  metadata/size and timing; no behavioral difference or config-specific failure
  remained after remediation.

Release stability had three initial failures caused by the qualification run
root path length (not a production assertion difference); failed runs remain
visible and the corrected short isolated temp root produced 3 consecutive
733/733 Release runs. See [stability results](P05-RT2-stability-results.md).

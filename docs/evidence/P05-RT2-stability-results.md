# P05-RT2 stability results

**DEBUG 10/10 FULL-SUITE RUNS PASS; RELEASE 3/3 SHORT-TEMP STABILITY PASS; ORIGINAL 3 LONG-TEMP FAILURES RETAINED**

Date: 2026-12-22. Branch: `codex/phase-05-rt2-dunitx-unit-tests`.
Machine-readable results:
[P05-RT2-stability-results.json](P05-RT2-stability-results.json).

All runs used the final clean-build unit executables:

- Debug SHA-256 `1d1af25c79053c9f3e4e06a85c8c3b2647d2b716927765c04d7bf485172b4ced`
- Release SHA-256 `af623af44ca53f17e55b6fb060a5a11bfe142a0eac188ad8a919039c8406e18d`

Each run used a fresh output directory, isolated work/cwd and dedicated
TEMP/TMP, bounded 300-second timeout and independent NUnit XML/log capture.
The original failed Release stability runs were **not** overwritten, retried
silently or removed from the result set.

## Final Debug full-suite runs (10 independent runs)

These are: final Task 8 run, 3 consecutive stability runs, and 6 additional
timing-sensitive repetitions. Every run discovered/executed 733/733, passed
733/733, exit 0, zero failures/errors/skips.

| Run label | Exit | Wall s | Passed | Failed | Errored | Report SHA-256 (prefix) |
|---|---:|---:|---:|---:|---:|---|
| `final-debug-01` | 0 | 17.695 | 733 | 0 | 0 | `fe0c603169a1` |
| `debug-stability-01` | 0 | 16.955 | 733 | 0 | 0 | `4619107b822b` |
| `debug-stability-02` | 0 | 17.344 | 733 | 0 | 0 | `96cbeceb86bb` |
| `debug-stability-03` | 0 | 17.856 | 733 | 0 | 0 | `72b6e7d16501` |
| `debug-timing-05` | 0 | 15.027 | 733 | 0 | 0 | `255e4d4447eb` |
| `debug-timing-06` | 0 | 15.073 | 733 | 0 | 0 | `1011fdb0469c` |
| `debug-timing-07` | 0 | 16.028 | 733 | 0 | 0 | `ca3e1b8c7582` |
| `debug-timing-08` | 0 | 15.071 | 733 | 0 | 0 | `fb31b1e4d676` |
| `debug-timing-09` | 0 | 15.067 | 733 | 0 | 0 | `492f02d69555` |
| `debug-timing-10` | 0 | 17.231 | 733 | 0 | 0 | `212acaca6d12` |

## Final Release full-suite runs

### First stability attempt (retained failures)

| Run label | Exit | Wall s | Passed | Failed | Errored | Result |
|---|---:|---:|---:|---:|---:|---|
| `release-stability-01-longtemp-failed` | 1 | 13.211 | 732 | 0 | 1 | Error in `TDispatchWorkflowTests.LocalJournalRoundTripAndExactClear` |
| `release-stability-02-longtemp-failed` | 1 | 12.006 | 732 | 0 | 1 | Same error |
| `release-stability-03-longtemp-failed` | 1 | 12.700 | 732 | 0 | 1 | Same error |

Error message:

```text
Cannot create file "C:\Users\ketan\AppData\Local\Temp\RL_RT2_release_stability_0N_20261222\temp\
RLWorkflowTest-<guid>\RadheLabels\Lifecycle\<64hex>.json.<guid>.tmp". The system cannot find the path specified
```

Root cause: the long qualification run-root name caused the hashed journal temp
path to reach the Windows legacy 260-character path limit. This was an
environment/harness path-length dependency, not a test assertion regression;
shorter qualification roots passed the same fixture deterministically.

### Corrected short isolated temp root (3 consecutive runs)

Dedicated short temp roots `%TEMP%\RL2T_RS1..3\temp` were used for the required
stability qualification. No automatic retry occurred; these are separate runs
recorded with original failures above.

| Run label | Exit | Wall s | Passed | Failed | Errored | Report SHA-256 (prefix) |
|---|---:|---:|---:|---:|---:|---|
| `release-stability-01-shorttemp` | 0 | 12.987 | 733 | 0 | 0 | `db72130a4a74` |
| `release-stability-02-shorttemp` | 0 | 12.116 | 733 | 0 | 0 | `2ef0502ef19e` |
| `release-stability-03-shorttemp` | 0 | 12.315 | 733 | 0 | 0 | `52bcbb332d4d` |

Also `final-release-01` (Task 8) passed 733/733, exit 0, 13.615 s.

## Timing-sensitive fixture repetition

The 10 Debug full-suite runs each executed every timing-sensitive fixture at
least 10 times:

| Fixture | Samples | Per-fixture range | Average |
|---|---:|---|---:|
| `TPrintAgentRuntimeTests` (lifecycle/cancellation/timeout/destructor) | 10 | 0.164-0.191 s | 0.175 s |
| `TPrintAgentStartupV2Tests` | 10 | 0.005-0.007 s | 0.006 s |
| `TPrintBackendTests` (barrier/failure injection) | 10 | 0.061-0.074 s | 0.068 s |
| `TPrintRequestHardeningTests` (journal durability/scope/evidence) | 10 | 0.110-0.140 s | 0.122 s |
| `TDispatchWorkflowTests` (local lifecycle journal) | 10 | 0.011-0.018 s | 0.014 s |
| `TPrintCenterQueueReaderTests` | 10 | 0.000-0.003 s | 0.001 s |
| `TPrintCenterQueueRecoveryTests` | 10 | 0.166-0.256 s | 0.192 s |
| `TPrintCenterSelectionTests` (controller selection) | 10 | 1.951-3.088 s | 2.405 s |
| `TPrintCenterPreviewTests` (preview/render path) | 10 | 1.071-1.288 s | 1.149 s |
| `TPrintCenterBindingTests` | 10 | 0.093-0.146 s | 0.107 s |
| `TPrintCenterRemediationTests` | 10 | 0.069-0.126 s | 0.086 s |

## Cleanup / residual state checks

- Checked all 17 final-build run temp directories (including the three failed
  Release runs and all isolated short temp roots): no leftover
  `RLPrintJournalTest-*`, `RLWorkflowTest-*` or stale journal/temp files
  remained after test process exit.
- No process hang or timeout occurred; every invocation exited normally.
- No cross-test shared file contamination or leftover lock file was observed.
- Timings show normal scheduler variance, no intermittent assertion failure in
  Debug or final Release short-temp stability runs.
- The failed long-temp Release runs remain disclosed and were caused by the
  qualification harness root length; no production code suppression, retry
  loop or automatic replay was introduced.

# P05-RT2 runner integrity verification

**DUNITX RUNNER FAILURE, EMPTY DISCOVERY, SKIP, REPORT AND COUNT GUARDS VERIFIED**

Date: 2026-12-22. Branch: `codex/phase-05-rt2-dunitx-unit-tests`.
Machine-readable evidence:
[P05-RT2-runner-integrity.json](P05-RT2-runner-integrity.json).

The active production runner `RadheFoundationTests.dpr` was not modified and
its exact-count guard remains:

```pascal
if not Results.AllPassed or (Results.PassCount <> 733) then
  ExitCode := 1;
```

Its report-path guard requires exactly one new `<name>.xml` path on a fixed
drive in an existing directory. Controlled disposable DUnitX fixtures were
compiled **outside** the repository with the same explicit authorized compiler
and real DUnitX framework; they are not part of authored repository tests.
No production source was intentionally broken and no integration tests or
production agents were run.

## Active runner invocation guards

| Case | Invocation | Exit | Result |
|---|---|---:|---|
| Missing report argument | active Debug runner with no args | 2 | Usage guard; no tests executed |
| Wrong report extension | runner with existing `.txt` path | 2 | Usage guard |
| Pre-existing/stale report path | runner with existing `.xml` file | 2 | Refuses to overwrite; existing file untouched |
| Baseline failing suite | actual RT1 Debug runner, full suite | 1 | 733 discovered; 656 pass, 17 fail, 60 error; no stop at first failure |
| Final passing Debug suite | final rebuilt Debug runner | 0 | 733/733 pass |
| Final passing Release suite | final rebuilt Release runner | 0 | 733/733 pass |

## Disposable DUnitX fixture matrix

Fixture source/binary are outside the repository under
`C:\Users\ketan\AppData\Local\Temp\RL_RT2_runner_fixtures`; binary SHA-256 is
recorded in [P05-RT2-runner-integrity.json](P05-RT2-runner-integrity.json).

| Mode | Intended condition | Exit | Console totals | NUnit XML | Production wrapper result |
|---|---|---:|---|---|---|
| `pass` | one passing test | 0 | Found 1 / Passed 1 | total 1, 1 pass | Accepted (1 test) |
| `fail` | failed assertion | 1 | Found 1 / Failed 1 | failures=1, success=false | Rejected: `Nonzero NUnit failures` |
| `error` | test raises exception | 1 | Found 1 / Errored 1 | errors=1, success=false | Rejected: `Nonzero NUnit errors` |
| `ignored` | one pass + one `[Ignore]` | 1 | Found 2 / Ignored 1 / Passed 1 | ignored=1, ignored case retained | Rejected: `Nonzero NUnit ignored` |
| `missing` | expected 2, only 1 discovered | 1 | Found 1 / Passed 1 | total 1 | Rejected: `Expected 2 tests but found 1` |
| `empty` | no fixture registered | 2 | DUnitX `ENoTestsRegistered` | empty/malformed report (3-byte BOM only) | Rejected: malformed/zero report |
| `setupfail` | fixture setup exception | 1 | Found 2 / Errored 1 | errors=1 | Rejected: expected-count/error |
| `runnerfail` | controlled runner exception | 2 | `Exception: synthetic runner exception` | no report | Rejected: `Missing NUnit report` |

Empty discovery therefore fails nonzero (DUnitX raises
`ENoTestsRegistered`, caught by the runner exception guard giving exit 2), and
the production NUnit wrapper rejects zero/malformed reports independently.

## Report validation/rejection checks

Using `qualify_p05f_r3b_runtime.validate_nunit_report` against disposable
reports, all of the following were rejected:

| Check | Observed rejection |
|---|---|
| Missing report file | `Missing NUnit report` |
| Zero-case valid XML | `Zero discovered tests` |
| Malformed/zero-byte report | `Malformed NUnit report` |
| Stale/wrong expected test name | `Missing or unexpected named tests ... missing=['DifferentExpectedTest'] extra=['Passes']` |
| Stale/wrong expected count | `Expected 2 tests but found 1` |
| Ignored/skipped test | `Nonzero NUnit ignored` |
| Failure report | `Nonzero NUnit failures` |
| Error report | `Nonzero NUnit errors` |

## Machine-readable/console reconciliation

For baseline and final actual runs, console summary counts match NUnit XML:

| Run | Found | Ignored | Passed | Failed | Errored | XML total/errors/failures/ignored | Match |
|---|---:|---:|---:|---:|---:|---|---|
| Baseline Debug | 733 | 0 | 656 | 17 | 60 | 733 / 60 / 17 / 0 | Yes |
| Final Debug | 733 | 0 | 733 | 0 | 0 | 733 / 0 / 0 / 0 | Yes |
| Final Release | 733 | 0 | 733 | 0 | 0 | 733 / 0 / 0 / 0 | Yes |

Existing exact-count guard (`733`) is unchanged and was not weakened.

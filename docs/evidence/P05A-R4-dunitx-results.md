# R4 DUnitX inventory and results

| Scope | Authored / static registered | Runtime discovered | Executed | Passed | Failed | Errored | Skipped / excluded | Missing at runtime |
|---|---:|---|---:|---:|---:|---:|---|---|
| P05-A | 67 | Not measured | 0 | 0 | 0 | 0 | Not measured | Not measured |
| Earlier phases, separate | 109 | Not measured | 0 | 0 | 0 | 0 | Not measured | Not measured |
| Combined application tests | 176 | Not measured | 0 | 0 | 0 | 0 | Not measured | Not measured |

Zeros mean no runtime invocation and carry no passing/failing verdict. All 67 P05-A tests remain unexecuted. Static registration is not RTTI discovery. Source has 119 foundation/unit methods and 57 integration methods (T01=6, T02=6, T03=9, T05A=36). P05-A is 13 queue unit + 16 staged migration unit + two fixed-backfill parser + 36 integration methods. Remaining 88 unit and 21 integration methods form the 109 earlier-phase cases; no double counting. Legacy P00 spikes are outside these counts.

R4-02 corrected T03's pass expectation from eight to its nine authored methods. R4-03 gave the foundation runner mandatory new-local XML report output and exact 119 pass expectation, preventing an empty all-passed result from qualifying. No test was removed, disabled or weakened. The runners remain uncompiled. Integration runners already require new XML paths and fixed counts. The Python wrapper additionally checks named test-case inventory, actual execution/success flags, aggregate error/ignored/not-run counters and executable AMD64/hash binding.

`python -X utf8 -B tools/test_qualify_p05a_r4.py` exited 0: six Python report-guard tests passed (empty, failed, unexecuted, wrong-name and suite-error reports rejected; named executed success accepted). These synthetic XML checks test the verifier only; they do not simulate or replace Delphi test results. `qualify_p05a_r4.py source` exited 0 and independently counted 176/67, checked source registrations and runner guards. No DUnitX XML result report was fabricated.


R4 execution date: 2026-12-20. Repository D:/github/RLpackingslip, branch codex/phase-05a-protected-queue, HEAD 66de9d9500af0eb011767c051f43fa88909d608b unchanged. No compiler, MSBuild build, Delphi executable, server, printer or spooler was executed for qualification. Prior R2B/R3 native evidence remains accepted; it was not repeated or used as Delphi evidence.

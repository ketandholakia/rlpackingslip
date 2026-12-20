# R4 findings

| ID | Finding and root cause | Action / status |
|---|---|---|
| R4-01 | Current Studio 23.0 still has bin64 IDE HashMismatch, Lite/repack ReadMe and Keygen directory; edition/official provenance/entitlement unverified. PATH removal of 37.0 does not repair these. | Blocking. No questionable executable run. Reinstall/repair legitimately and independently verify provenance, licensed edition and hashes. |
| R4-02 | T03 runner required 8 passes while its fixture authors/registers 9 methods. | Source corrected to 9. Static inventory regression checks it; compilation/execution pending. |
| R4-03 | Foundation runner accepted AllPassed without a fixed nonzero inventory and lacked machine-readable report output. | Source adds required new-local NUnit XML report and exact 119 pass guard. Wrapper rejects empty/skipped/error/wrong-name reports. Six Python verifier checks passed; Delphi execution pending. |
| R4-04 | Authored mock stage tests and existing integration cases do not establish every required actual FireDAC migration failure/recovery scenario or explicit 009-to-010 upgrade. | Runtime coverage gap recorded in checklist. No assertion of adapter equivalence. Requires verified compiler and disposable fixtures. |
| R4-05 | Seven minimal DPROJs lack distinct Debug/Release compiler-option groups and use source-tree output directories. | Prepared wrapper sets explicit debug/optimization properties, forces rebuilds and fresh isolated DCUs/output. Build branch unexecuted, not claimed qualified. |

Affected source: tests/integration/RadheT03Integration.dpr, tests/unit/RadheFoundationTests.dpr; verification infrastructure tools/qualify_p05a_r4.py and tools/test_qualify_p05a_r4.py. No business component, accepted migration or dependency was changed. No defect is claimed fixed at runtime before rebuild/retest. The toolchain blocker takes precedence over executing additional runtime probes.


R4 execution date: 2026-12-20. Repository D:/github/RLpackingslip, branch codex/phase-05a-protected-queue, HEAD 66de9d9500af0eb011767c051f43fa88909d608b unchanged. No compiler, MSBuild build, Delphi executable, server, printer or spooler was executed for qualification. Prior R2B/R3 native evidence remains accepted; it was not repeated or used as Delphi evidence.

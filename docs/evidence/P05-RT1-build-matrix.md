# P05-RT1 build matrix

**BLOCKED BEFORE BUILD PREFLIGHT - ZERO COMPILER/BUILD EXECUTIONS**

Date: 2026-12-22. Branch `codex/phase-05-rt1-win64-build`, source checkpoint
`66489448ec6df3aa93be66185674ae8599fcdaa1`.
Toolchain verification result: **BLOCKED** (see
[P05-RT1 toolchain verification](P05-RT1-toolchain-verification.md)).
No clean build output directories were created and no compiler or MSBuild
command was executed because no verified legitimately licensed installation is
available. Source inventory only (static) confirmed all 10 DPR targets and
790 authored tests (733 unit + 57 integration); no Debug/Release build result
is claimed.

## Build summary

| Metric | Result |
|---|---:|
| Debug targets attempted | 0 / 10 |
| Debug builds succeeded | 0 / 10 |
| Release targets attempted | 0 / 10 |
| Release builds succeeded | 0 / 10 |
| Total successful builds | 0 / 20 |
| Compiler errors observed | Not measured (compiler not executed) |
| Compiler warnings/hints observed | Not measured (compiler not executed) |
| Executables produced | 0 |
| PE architecture/hash/size verification | Not applicable - no artifacts produced |

## Per-target matrix (planned configuration only)

| # | DPR target | Debug | Release | Intended configuration / notes |
|---:|---|---|---|---|
| 1 | `src/app/RadheLabels.dpr` | BLOCKED - not executed | BLOCKED - not executed | Win64 VCL application; main app first; production policy remains disabled |
| 2 | `src/migrate/RadheMigrate.dpr` | BLOCKED - not executed | BLOCKED - not executed | Operator migration console target |
| 3 | `src/printagent/RadhePrintAgent.dpr` | BLOCKED - not executed | BLOCKED - not executed | Print agent console target; backend remains unavailable/disabled |
| 4 | `tests/unit/RadheFoundationTests.dpr` | BLOCKED - not executed | BLOCKED - not executed | DUnitX unit runner; 733 authored methods; not executed |
| 5 | `tests/integration/RadheT01Integration.dpr` | BLOCKED - not executed | BLOCKED - not executed | Integration runner; 6 authored cases; not executed |
| 6 | `tests/integration/RadheT02Integration.dpr` | BLOCKED - not executed | BLOCKED - not executed | Integration runner; 6 authored cases; not executed |
| 7 | `tests/integration/RadheT03Integration.dpr` | BLOCKED - not executed | BLOCKED - not executed | Integration runner; 9 authored cases; not executed |
| 8 | `tests/integration/RadheT05AIntegration.dpr` | BLOCKED - not executed | BLOCKED - not executed | Integration runner; 36 authored cases; not executed |
| 9 | `spikes/p00/FireDACSpike.dpr` | BLOCKED - not executed | BLOCKED - not executed | Historical P00 spike build target only; no acceptance claim |
| 10 | `spikes/p00/P00Tests.dpr` | BLOCKED - not executed | BLOCKED - not executed | Historical P00 test spike build target only; no acceptance claim |

## Build preflight status

Task 3 build preflight was not performed because the prerequisite verified
toolchain gate failed before preflight/build. No Debug/Release EXE or DCU
output, resource output, per-project build log, or compiler diagnostics were
generated. No source-tree output was selected or reused. Existing user files
and historical evidence were not deleted or modified.

## What must occur next (separate authorization)

After an official verified/entitled Delphi 12 Win64 installation and reviewed
nonsecret toolchain JSON are provided, run the prepared package:

```powershell
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py build `
  --bds '<verified official Delphi 12 root>' `
  --review '<reviewed toolchain.json>' `
  --msbuild '<explicit verified MSBuild.exe>'
```

Only after toolchain acceptance should Debug main application and all remaining
targets be compiled, followed by clean Release all-target builds, warning
review, artifact verification and a final clean rebuild. Actual build matrix
evidence, exit codes, durations, diagnostics, hashes and architecture remain
**NOT MEASURED / BLOCKED**.

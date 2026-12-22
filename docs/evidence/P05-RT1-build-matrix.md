# P05-RT1 build matrix

**20 / 20 WINDOWS WIN64 BUILDS SUCCEEDED - ZERO COMPILER DIAGNOSTICS**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05-rt1-win64-build`.
Checkpoint HEAD at RT1 start: `5ada5d77fc12c3ce567c810727dbbcad723edb25`.
Source state: R3/R3B checkpoint `66489448ec6df3aa93be66185674ae8599fcdaa1` plus
uncommitted RT1 compiler corrections and the six RT1 evidence documents.

The earlier blocked-before-build state was superseded by the operator's explicit
instruction `use existing dephi to compile`. The existing installation
`C:\Program Files (x86)\Embarcadero\Studio\23.0` was used through explicit
paths under that direction; its provenance/licensing status remains
**NOT QUALIFIED** as documented in
[toolchain verification](P05-RT1-toolchain-verification.md).

## Build summary

| Metric | Result |
|---|---:|
| Debug targets attempted | 10 / 10 |
| Debug builds succeeded | 10 / 10 |
| Release targets attempted | 10 / 10 |
| Release builds succeeded | 10 / 10 |
| Total successful builds | 20 / 20 |
| Final compiler errors | 0 |
| Final compiler warnings | 0 |
| Final compiler hints | 0 |
| Final compiler fatals | 0 |
| Executables produced | 20 (10 Debug + 10 Release) |
| PE AMD64 machine verified | 20 / 20 |
| SHA-256 / size recorded | 20 / 20 |

## Final execution root and commands

Final clean root (outside the repository):

`C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02`

Commands (using the temporary explicit-path driver outside the repository; no
PATH fallback and no source-tree output):

```powershell
.\.venv\Scripts\python.exe -X utf8 -B C:\Users\ketan\AppData\Local\Temp\opencode\rt1_build.py C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02 --config Debug
.\.venv\Scripts\python.exe -X utf8 -B C:\Users\ketan\AppData\Local\Temp\opencode\rt1_build.py C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02 --config Release
```

Each target directory `Debug\<stem>` and `Release\<stem>` contains `build.log`
and freshly generated DCU/EXE outputs. Combined machine-readable results are
`results-Debug.json`, `results-Release.json` and `artifacts.json` in the root.
The 20 EXEs have AAC/console application types as authored; no DUnitX runner,
application, print agent, spike, migration target or test EXE was launched.

### Compiler and configuration flags

The explicit compiler was
`C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc64.exe`
(SHA-256 `a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03`),
banner `Embarcadero Delphi for Win64 compiler version 36.0`. MSBuild was the
explicit VS 2022 BuildTools executable (17.14.60.43110).

Seven DPR targets have `.dproj` files and were rebuilt with MSBuild
`/t:Rebuild /p:Platform=Win64 /p:Config=<Debug|Release> /p:DCC_BuildAllUnits=true`
with explicit output/DCU/search/include properties. Because the authored
minimal `.dproj` files do not define configuration-specific compiler options,
the driver supplied explicit properties to obtain real Debug/Release
differences:

| Configuration | MSBuild compiler properties | Observed DCC switches |
|---|---|---|
| Debug | `DCC_DebugInformation=1`, `DCC_LocalDebugSymbols=true`, `DCC_Optimize=false` | `-$O- -$D1 -VR` (MSBuild targets) |
| Release | `DCC_DebugInformation=0`, `DCC_LocalDebugSymbols=false`, `DCC_Optimize=true` | `-$D0 -$L-` (MSBuild targets) |

The three DPR targets without `.dproj` files (`RadheFoundationTests.dpr`,
`FireDACSpike.dpr`, `P00Tests.dpr`) were compiled directly with the explicit
compiler and the corresponding `-$D+ -$O-` (Debug) or `-$D- -$O+` (Release)
switches. No warning suppression switch was used.

## Per-target matrix

All rows were freshly rebuilt from source in the final clean root. `PASS`
means exit code 0, nonzero PE AMD64 executable, and zero warnings/errors/hints
in the per-project log.

| # | DPR target | Debug | Release | Notes |
|---:|---|---|---|---|
| 1 | `src/app/RadheLabels.dpr` | PASS | PASS | Win64 VCL app; production policy remains disabled; not launched |
| 2 | `src/migrate/RadheMigrate.dpr` | PASS | PASS | Operator migration console target; not launched |
| 3 | `src/printagent/RadhePrintAgent.dpr` | PASS | PASS | Print agent console target; backend remains unavailable/disabled; not launched |
| 4 | `tests/unit/RadheFoundationTests.dpr` | PASS | PASS | DUnitX unit runner; 733 authored methods; not executed |
| 5 | `tests/integration/RadheT01Integration.dpr` | PASS | PASS | Integration runner; 6 authored cases; not executed |
| 6 | `tests/integration/RadheT02Integration.dpr` | PASS | PASS | Integration runner; 6 authored cases; not executed |
| 7 | `tests/integration/RadheT03Integration.dpr` | PASS | PASS | Integration runner; 9 authored cases; not executed |
| 8 | `tests/integration/RadheT05AIntegration.dpr` | PASS | PASS | Integration runner; 36 authored cases; not executed |
| 9 | `spikes/p00/FireDACSpike.dpr` | PASS | PASS | Historical P00 spike build target only; not executed |
| 10 | `spikes/p00/P00Tests.dpr` | PASS | PASS | Historical P00 test spike build target only; not executed |

## Evidence and limits

- Full artifact paths, sizes, AMD64 checks and SHA-256 values are recorded in
  [artifact inventory](P05-RT1-artifact-inventory.md).
- Compiler-confirmed source corrections and warning cleanup are recorded in
  [compiler findings](P05-RT1-compiler-findings.md) and
  [warning register](P05-RT1-warning-register.md).
- No DUnitX test, application, print agent, Firebird connection, database
  migration, spooler/printer/USB operation, production enablement, P05-G or P06
  work occurred during the build. Compilation is **not** a claim that runtime
  tests pass or that the unverified toolchain installation is officially
  qualified.
- MSBuild generated seven untracked `.res` files next to the `.dpr` sources;
  these generated files were deleted after the final build and were not staged.

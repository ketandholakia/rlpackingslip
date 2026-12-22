# P05-RT1 toolchain verification

**PROVENANCE NOT QUALIFIED - OPERATOR-DIRECTED EXISTING DELPHI COMPILE EXECUTED**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05-rt1-win64-build`.
Source checkpoint: `66489448ec6df3aa93be66185674ae8599fcdaa1`
(`feat(p05f-r3): consolidate source hardening, stabilization and runtime handover`).

Targeted verification only; unrelated repositories were not inspected. No
compiler, MSBuild, Delphi executable, application or print agent was launched;
no installation or repair was performed; system PATH and machine configuration
were not modified. The modified bin64 IDE binary was not executed.

## 1. Intended installation and observed identity

Intended root: `C:\Program Files (x86)\Embarcadero\Studio\23.0`.
The installation is **not verified as a legitimate, clean, licensed official
Delphi 12 installation** on current evidence:

- `ReadMe.txt` identifies
  `Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5` and states the package
  is a personal repack from official Beta/RTM trial material; it is not an
  official licensed-distribution record.
- The `Keygen` directory remains present under the installation root. Its
  contents were not opened or executed. Only its listed `Readme.txt` size
  (1,578 bytes) was observed.
- Uninstall registry metadata reports `Embarcadero RAD Studio 12`,
  `29.0.55362.2017`, Publisher **`Lsuper`**, not an independently verified
  Embarcadero official installation/entitlement record.
- The installation `License` directory has **0 files**. ProgramData licensing
  artifacts and secrets were not read; their presence cannot establish
  entitlement.
- `bin64\bds.exe` is Authenticode **HashMismatch** (hash below), matching the
  prior integrity concern rather than a resolved installation.
- `bin\dcc64.exe`, `bin\dcc64290.dll`, `bin\bds.exe` and `bin\brcc32.exe`
  individually report valid signatures, but individual signed files do not
  qualify the repacked installation, edition, entitlement or complete
  distribution. They were not executed.

## 2. Current file/metadata inventory (read-only)

| Path relative to Studio 23.0 | Size | File version | Signature status | SHA-256 |
|---|---:|---|---|---|
| `bin\dcc64.exe` | 4,190,696 | 29.0.55362.2017 | Valid | `a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03` |
| `bin\bds.exe` | 1,856,488 | 29.0.55362.2017 | Valid | `7023f3c2f828ad0d710fae16981724a16cfea2737533e27911849aa2f09b6f33` |
| `bin64\bds.exe` | 3,394,024 | 29.0.55362.2017 | **HashMismatch** | `4828a1fb7fddc7d5e5549dab04b6cd92a22aa0dc8962cd7dbdce03cc6fc177f8` |
| `bin\dcc64290.dll` | 4,328,936 | 29.0.55362.2017 | Valid | `90ffa61748dd5c55bb900ed9fc6d428248d3bea0141a27af47d453aec4c926e5` |
| `bin\brcc32.exe` | 177,688 | 50.4.227.0 | Valid | `51af0e28b3d7d65104ff0368c38f079c5dd8c0022eb815bb9da7f3db1460eb2d` |
| `bin\CodeGear.Delphi.Targets` | 67,800 | none | UnknownError (not signed) | `edc08dfe51e80685d3f012dbb2f619ec04494778c6c76ce84bbb95468f3489eb` |
| `bin\rsvars.bat` | 576 | none | UnknownError (not signed) | `4e72cdc2a170fa059b253967d9744b9fb6147cf057076a704457be9adb65ef6f` |
| `ReadMe.txt` | 7,403 | none | UnknownError (not signed) | `5f7dafc9c9bf09b3d2b3af85c904279454c602e3d416b2da048511a5c36039c5` |

`bin\brcc64.exe` is absent; the installation provides `bin\brcc32.exe` as its
Borland resource compiler. This was verified as a file inventory item only;
it was not executed.

## 3. Win64 dependencies and environment initialization

Present on disk (existence/size only; no compiler execution):

- Win64 RTL/VCL/FireDAC/Xml DCUs: `lib\win64\release\System.dcu` (670,695),
  `Vcl.Forms.dcu` (807,581), `FireDAC.Comp.Client.dcu` (1,044,451),
  `Data.DB.dcu` (2,018,162), `Xml.XMLDoc.dcu` (203,344).
- Source: `source\data\firedac\FireDAC.Comp.Client.pas` (500,693),
  `source\vcl\Vcl.Forms.pas` (673,037), DUnitX source directory
  `source\DunitX` (75 files, 884,947 bytes including
  `DUnitX.TestFramework.pas` 31,737 and `DUnitX.Loggers.XML.NUnit.pas`
  14,497), `bin\default_app.manifest` (995).
- `bin\rsvars.bat` was read, not run; it initializes `BDS`, `BDSINCLUDE`,
  `BDSCOMMONDIR`, `FrameworkDir`, `FrameworkVersion`, `LANGDIR`, and adds
  Studio `bin`, `bin64`, `cmake` to a process-local PATH. It does not set a
  usable `PlatformSDK` value itself.
- Explicit MSBuild candidates: VS 2022 BuildTools MSBuild 17.14.60.43110
  (Valid, SHA-256 `9fb50c5bfd8ea1de1c66151b25e60b7d4f4f56873618da98abb54090fb21aa75`)
  and .NET Framework MSBuild 4.8.9221.0 (Valid, SHA-256
  `044e493f385dfcb5d5d65b0d36e07f7c76aada8d2b9ff2de0309cd277be9fb6b`).
  Windows SDK include directories `10.0.22621.0` and `10.0.26100.0` exist.
- No PATH-selected compiler was used. No Win32 fallback was attempted.

## 4. Qualification package gate results

The prepared runtime package was invoked only far enough to run its read-only
preflight gate; it correctly stopped before any build/compiler action.

| Command | Exit | Evidence / result |
|---|---:|---|
| `.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05a_r4.py inventory --bds 'C:\Program Files (x86)\Embarcadero\Studio\23.0'` | 3 | `RuntimeError: BLOCKED: installation retains Keygen directory; provenance review unresolved`; sanitized inventory in `C:\Users\ketan\AppData\Local\Temp\RL_R4_roly01a4` |
| `.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py build --bds 'C:\Program Files (x86)\Embarcadero\Studio\23.0' --review 'C:\Users\ketan\AppData\Local\Temp\missing-toolchain-review.json' --msbuild 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe'` | 3 | `RuntimeError: BLOCKED: installation retains Keygen directory; provenance review unresolved`; no compiler/MSBuild launched; evidence root `C:\Users\ketan\AppData\Local\Temp\RL_R3B_pq4fqrj1` |

The first blocker reported by the package is the retained `Keygen` directory;
the separate provenance, edition, entitlement and binary-integrity failures
above independently prevent acceptance. Supplying a review JSON would not
legitimately resolve them.

## 5. Operator prerequisites (exact)

Provide a clean official, legitimately licensed Delphi 12 Win64 installation
(resolve the repack/integrity concerns through legitimate official media and
licensed repair/reinstall, not by deleting indicators or using activation
bypasses). The operator must supply/confirm:

1. Official installation provenance and licensed edition/entitlement
   reference (including VCL, Win64, FireDAC and DUnitX entitlement), without
   recording license keys or credentials in the repository.
2. Clean installation root with **no** `Keygen`/repack/Lite indicators,
   consistent Authenticode signatures for all executable/toolchain components
   (including the IDE if present) and no `HashMismatch` or unknown modified
   component that would be executed.
3. Nonsecret independently reviewed toolchain JSON containing
   `official_installation_reference`, `licensed_edition`,
   `entitlement_review_reference`, `msbuild_sha256` and SHA-256 values for
   every binary listed by the inventory (including `bin\dcc64.exe`,
   compiler DLLs, IDE binaries, `rsvars.bat`, `CodeGear.Delphi.Targets` and
   explicit MSBuild).
4. Confirmed Win64 RTL/VCL/FireDAC/DUnitX/resource compiler/SDK/library search
   paths and environment initialization for the selected verified root.
5. Authorization to re-run the targeted inventory/build gate and, if it
   passes, proceed with RT1 builds. No automatic install/repair/activation was
   or will be performed.

**RT1 toolchain status: BLOCKED.** No Debug/Release compilation, compiler
diagnostics, warnings, or executable artifacts can be reported from this
session without an unverified toolchain execution, which is explicitly
forbidden.

## 6. Resumed targeted verification attempt (2026-12-22)

After the operator reported that the Delphi installation environment had been
updated, the same explicit intended root
`C:\Program Files (x86)\Embarcadero\Studio\23.0` was rechecked read-only and
through the prepared gates. No new installation root was present under
`C:\Program Files (x86)\Embarcadero`, `C:\Program Files\Embarcadero`, the
user program directories, or PATH environment variables; PATH still resolved
`dcc64.exe` to the old Studio 23.0 path. The existing installation still has
the `Keygen` directory, `ReadMe.txt` Lite/repack metadata, uninstall Publisher
`Lsuper`, empty License directory and `bin64\bds.exe` HashMismatch; `bin\dcc64.exe`
was not executed.

Fresh gate commands and results:

| Command | Exit | Result / evidence |
|---|---:|---|
| `.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05a_r4.py inventory --bds 'C:\Program Files (x86)\Embarcadero\Studio\23.0'` | 3 | `RuntimeError: BLOCKED: installation retains Keygen directory; provenance review unresolved`; `%TEMP%/RL_R4_r3_5hs8a` |
| `.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py build --bds 'C:\Program Files (x86)\Embarcadero\Studio\23.0' --review 'C:\Users\ketan\AppData\Local\Temp\missing-toolchain-review.json' --msbuild 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe'` | 3 | `RuntimeError: BLOCKED: installation retains Keygen directory; provenance review unresolved`; `%TEMP%/RL_R3B_r_rwkl1d` |

The reported environment update did not supply a verifiable installation at
the intended root or another targeted location. No compiler/MSBuild
execution, build, DUnitX, database or printer operation occurred. The operator
must provide the clean official licensed installation and reviewed toolchain
JSON before RT1 can proceed.

## 7. Operator-directed compile execution (2026-12-22)

After the blocker above was reported, the operator explicitly instructed:
`use existing dephi to compile`. This direction authorized using the existing
installation at `C:\Program Files (x86)\Embarcadero\Studio\23.0` to
compile the RT1 targets; it did not install, repair, license, replace or
re-qualify the installation. The historical provenance, entitlement and
integrity findings in sections 1-6 remain disclosed and unresolved; toolchain
provenance is still **NOT QUALIFIED**. No unrelated repository, credential,
Firebird/database, printer/spooler/USB or application/agent runtime operation
was performed.

Actual build tool identities and flags:

- Compiler: explicit
  `C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc64.exe`,
  SHA-256 `a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03`,
  file version 29.0.55362.2017, banner
  `Embarcadero Delphi for Win64 compiler version 36.0`
  (`Copyright (c) 1983,2025 Embarcadero Technologies, Inc.`). No PATH-selected
  compiler was used.
- Explicit MSBuild:
  `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe`
  (17.14.60.43110 / banner `17.14.60+43b635718 for .NET Framework`), with
  process-local environment only. No system PATH or machine configuration was
  changed.
- No Delphi IDE, `bin64\bds.exe`, keygen content, license secret or unrelated
  tool was opened or executed.
- The prepared package gate was not altered or staged into the repository.
  A temporary build driver outside the repository at
  `C:\Users\ketan\AppData\Local\Temp\opencode\rt1_build.py` invoked the
  explicit compiler/MSBuild paths and wrote fresh outputs outside the
  repository. No source tree output was reused.

The final clean evidence root is
`C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02` with
per-project logs, `results-Debug.json`, `results-Release.json` and
`artifacts.json`. Debug and Release builds of all 10 DPR targets succeeded
(20/20, exit code 0) with zero compiler errors, warnings, hints or fatals in
the final logs. Details are in [build matrix](P05-RT1-build-matrix.md),
[compiler findings](P05-RT1-compiler-findings.md),
[warning register](P05-RT1-warning-register.md),
[artifact inventory](P05-RT1-artifact-inventory.md) and
[exit review](P05-RT1-exit-review.md).

This compile result is a Win64 build qualification under the operator's
explicit direction, not an official licensed-installation qualification. The
provenance/licensing caveat must remain attached to any acceptance decision.

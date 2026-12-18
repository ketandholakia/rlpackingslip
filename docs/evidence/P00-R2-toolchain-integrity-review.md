# P00-R2 Delphi Installation Integrity Audit

- Date: 2026-12-17
- Phase: P00-R2 — Toolchain Integrity, Security and Qualification Planning (read-only audit)
- Scope: audit installed RAD Studio environments, compilers, signatures, hashes, MSBuild integration, PATH/env precedence, Studio 23.0/37.0 discrepancies and licensing/integrity anomalies.
- Restrictions observed: **no code was compiled in R2; no keygen, crack, activation-bypass or questionable executable was opened or executed; no software was installed, upgraded or removed.** Prior P00/R1 compiler execution evidence is referenced only as historical evidence and was not repeated in R2. The `Keygen` directory was only tested for existence/entry count; its contents were not opened.

## 1. Baseline preservation and accepted R1 decision

Phase 0-R1 is accepted within its authorized technical scope: the existing Firebird `5.0.4.1812` x86 server/service/port 3050/`ServerMode = Super` is retained, and the official Firebird `5.0.4.1812` x64 client runtime is isolated at `third_party/firebird/5.0.4.1812-x64-client/` and configured explicitly through FireDAC `VendorLib` (R1 Win64 `PASS=29 FAIL=0` loopback). R2 did not repeat the Firebird inventory or successful R1 tests; it recorded the accepted x86-server/x64-client decision in `adr/ADR-001-central-firebird.md`.

## 2. Installed RAD Studio environments — inventory

### Studio 23.0 (intended Delphi 12 Athens installation)

| Item | Observed |
|---|---|
| Installation directory | `C:\Program Files (x86)\Embarcadero\Studio\23.0` |
| Top-level notable entries | `bin`, `bin64`, `binlinux64`, `Imports`, `include`, `lib`, `Keygen`, `License`, `ObjRepos`, `OCX`, `Redist`, `schemas`, `source`, `x86_64-w64-mingw32`, `ReadMe.txt`, `unins000.exe` |
| `Keygen` directory | **Present**, 1 entry; not opened or executed |
| `License` directory | **Empty** (0 entries) |
| `ReadMe.txt` first line | `Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5` (followed by non-English/encoding-garbled text) |
| Uninstall entry | `Embarcadero RAD Studio 12`, DisplayVersion `29.0.55362.2017`, InstallLocation `C:\Program Files (x86)\Embarcadero\Studio\23.0\` |

Registry entries:
- `HKLM\SOFTWARE\WOW6432Node\Embarcadero\BDS\23.0`: `ProductVersion=29`, `RootDir=C:\Program Files (x86)\Embarcadero\Studio\23.0\`, `RegOwner=Ketan`, `RegCompany=RL1`, `RegMergeTimeStamp=11-23-2026 13|06|56`, `Compatible=-1`.
- `HKCU\SOFTWARE\Embarcadero\BDS\23.0`: same ProductVersion/RootDir/RegOwner/RegCompany, `RegMergeLevel=1`.
- `HKLM\SOFTWARE\WOW6432Node\Embarcadero\ProductIDs`: `8223`, `8224` entries present (values not interpreted as proof of entitlement).
- No registry key under Embarcadero matching `License`, `Licenses`, `Registration` or `Serial` was found in the read-only scan.

### Studio 37.0 (RAD Studio 13 Starter)

| Item | Observed |
|---|---|
| Installation directory | `C:\Program Files (x86)\Embarcadero\Studio\37.0` |
| Registry edition | `Edition=Starter` under HKLM/HKCU `BDS\37.0`; `ProductVersion=37`; `RegOwner=Ketan`; `RegCompany` blank |
| Uninstall entry | `RAD Studio 13`, DisplayVersion `37.0` |
| `bin\bds.exe` | FileVersion `37.0.60542.8024`, ProductVersion `37.0`, ProductName metadata says `Personal` (registry says `Starter`), size 2,813,512 |
| `dcc32.exe` / `dcc64.exe` (bin and bin64) | 23,040-byte stubs, blank file/product version, no company metadata, **NotSigned**; prior P00 probe showed they refuse command-line compiling |
| `License` directory | Empty (0 entries) |

## 3. Compiler locations, executable versions, digital signatures and SHA-256

All signatures/hashes below were read with `Get-AuthenticodeSignature` / `Get-FileHash` (read-only; no binary executed).

### Studio 23.0

| File | Size | FileVersion | Authenticode | Signer | SHA-256 |
|---|---:|---|---|---|---|
| `bin\bds.exe` | 1,856,488 | 29.0.55362.2017 | Valid | CN=`Idera, Inc.`, O=`Idera, Inc.`, L=Houston, S=Texas, US | `7023f3c2f828ad0d710fae16981724a16cfea2737533e27911849aa2f09b6f33` |
| `bin\dcc32.exe` | 3,276,264 | 29.0.55362.2017 | Valid | Idera, Inc. (Houston) | `bd301b7a6b56eb3d34c714545abf7d2044d17c6b7641c7fbdf4bdcecb90d2378` |
| `bin\dcc64.exe` | 4,190,696 | 29.0.55362.2017 | Valid | Idera, Inc. (Houston) | `a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03` |
| `bin\dcc32290.dll` | 3,400,168 | 29.0.55362.2017 | Valid | Idera, Inc. (Houston) | `47b94f620ce126795e5aba43feadeb0a2062c62cbb08439ecda4eeaf907835f5` |
| `bin\dcc64290.dll` | 4,328,936 | 29.0.55362.2017 | Valid | Idera, Inc. (Houston) | `90ffa61748dd5c55bb900ed9fc6d428248d3bea0141a27af47d453aec4c926e5` |
| `bin64\bds.exe` | 3,394,024 | 29.0.55362.2017 | **HashMismatch** | Idera, Inc. certificate embedded | `4828a1fb7fddc7d5e5549dab04b6cd92a22aa0dc8962cd7dbdce03cc6fc177f8` |
| `bin64\bds.exe.bak` | 3,394,024 | 29.0.55362.2017 | **HashMismatch** | Idera, Inc. certificate embedded | `4828a1fb7fddc7d5e5549dab04b6cd92a22aa0dc8962cd7dbdce03cc6fc177f8` |
| `bin64\dcc32.exe` | 3,730,408 | 29.0.55362.2017 | Valid | Idera, Inc. (Houston) | `7b746d2f234ac262014a3524cd6ca559860370c56d10ca43806e953a9cdea765` |
| `bin64\dcc64.exe` | 4,579,304 | 29.0.55362.2017 | Valid | Idera, Inc. (Houston) | `69ae66304e62b37ea7c2db59a563be2e416f5d6adf77fb5d42edfe5fa02fb7f9` |
| `bin64\dcc64290.dll` | 4,777,960 | 29.0.55362.2017 | Valid | Idera, Inc. (Houston) | `e50b50df829b0eebdb21a68d3f74ece8428a2b7964a1681c8c329ab78968f1d9` |

Notes:
- `bin64\bds.exe` and its identical `.bak` copy report **HashMismatch**: file contents do not match the embedded Authenticode signature. A `.bak` copy is not expected in a standard official installation.
- Signed `.exe`/`.dll` files prove only that those specific signed byte sequences came from the signer; they do not prove the installation is a genuine licensed official installation, nor that the complete installation set is unmodified. The presence of `Keygen`, `ReadMe` `Lite.v18.5` banner, empty `License` directory and HashMismatch `bin64\bds.exe` prevents declaring the installation untrusted-free.
- Historical P00/R1 observation (not re-executed in R2): invoking explicit Studio 23.0 `bin\dcc32.exe` / `bin\dcc64.exe` / `bin64\dcc64.exe` reported compiler banner `Embarcadero Delphi for Win64/Win32 compiler version 36.0` with `Copyright (c) 1983,2025`, despite file metadata `29.0.55362.2017` (Delphi 12 Athens generation). This metadata/banner discrepancy remains unexplained and is an integrity red flag.

### Studio 37.0

| File | Size | FileVersion | Authenticode | Signer | SHA-256 |
|---|---:|---|---|---|---|
| `bin\bds.exe` | 2,813,512 | 37.0.60542.8024 | Valid | Idera, Inc. (Austin; serial 2582771) | `8a9d44c4fe5a27c2111ec40c758761545f758519ecdb92b5302c1c993757e04e` |
| `bin64\bds.exe` | 3,625,544 | 37.0.60542.8024 | Valid | Idera, Inc. (Austin; serial 2582771) | `1cdf9c17597aae5255b857e0286046551f59f73d751661c447392b930b975653` |
| `bin\dcc32.exe` | 23,040 | blank | NotSigned | none | `0ab0624767648e7d98f553657bf73044b956493362073331506ef5b2aa135ef1` |
| `bin\dcc64.exe` | 23,040 | blank | NotSigned | none | `0ab0624767648e7d98f553657bf73044b956493362073331506ef5b2aa135ef1` |
| `bin64\dcc32.exe` | 23,040 | blank | NotSigned | none | `0ab0624767648e7d98f553657bf73044b956493362073331506ef5b2aa135ef1` |
| `bin64\dcc64.exe` | 23,040 | blank | NotSigned | none | `0ab0624767648e7d98f553657bf73044b956493362073331506ef5b2aa135ef1` |

Studio 37.0 is a Starter/Personal installation with command-line compiler stubs, not a usable Delphi 12 Win64 toolchain.

## 4. MSBuild integration, environment variables and PATH precedence

| Item | Observed |
|---|---|
| MSBuild executable | `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe`; `-version` reported `17.14.60.43110` |
| Delphi MSBuild targets | `CodeGear.Common.Targets`, `CodeGear.Cpp.Targets`, `CodeGear.Delphi.Targets`, `CodeGear.Deployment.Targets`, `CodeGear.Group.Targets`, `CodeGear.Profiles.Targets` present under Studio 23.0 `bin` (script files, unsigned/UnknownError signature — normal for targets) |
| Build performed in R2 | None; no `.dproj` exists and unverified toolchain must not be used for new compilation |
| Process environment | `BDS`, `BDSINCLUDE`, `BDSCOMMONDIR`, `FrameworkDir`, `FrameworkVersion`, `LANGDIR`, `PLATFORM`, `PlatformSDK` are blank in the current shell (rsvars.bat must be invoked or variables set explicitly) |
| Machine PATH — Embarcadero entries | Studio 37.0 `bin`, 37.0 `Bpl`, 37.0 `bin64`, 37.0 `Bpl\Win64` appear **before** Studio 23.0 `bin` and `Bpl` |
| User PATH | No Embarcadero entries |
| Effective current PATH | Resolves `dcc32`/`dcc64` to Studio 37.0 unsigned stubs (P00 evidence), not Studio 23.0 |
| Path-Before/After-Install 23.0 | After-install file shows 23.0 `bin`, 23.0 `Bpl`, 23.0 `bin64`, 23.0 `Bpl\Win64` prepended; does not explain current 37.0-first ordering |
| Path-Before/After-Install 37.0 | After-install file shows 37.0 entries prepended before the existing 23.0 entries — consistent with current machine PATH ordering |

Path/Bpl `C:\Users\Public\Documents\Embarcadero\Studio\23.0` and `...\37.0` are referenced in PATH; actual dependency/build-state files there were not modified or inspected beyond the build evidence.

## 5. Studio 23.0 / 37.0 discrepancies and integrity anomalies

1. **Third-party repack indicators in Studio 23.0:** `ReadMe.txt` says `Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5`; `Keygen` directory present (1 entry); `License` directory empty; no license/registration registry keys found.
2. **Signature mismatch:** Studio 23.0 `bin64\bds.exe` and `bin64\bds.exe.bak` both have Authenticode `HashMismatch`; `.bak` artifact presence indicates modification/backup outside a clean official installation. `bin\bds.exe` and compiler binaries show `Valid` signatures with Idera certificate, which does not establish licensing entitlement or an unmodified installation set.
3. **Compiler metadata/banner mismatch:** file version `29.0.55362.2017` / ProductVersion 29 vs historical compiler banner `36.0 (2025)`. Do not treat this as a verified Delphi 12 Athens compiler.
4. **Studio 37.0 confusion:** Studio 37.0 (RAD Studio 13, Starter/Personal) is installed and placed first on machine PATH; its `dcc32`/`dcc64` are unsigned 23,040-byte stubs that do not support command-line compiling. Default PATH is unsafe for builds.
5. **MSBuild ready but unverified:** VS 2022 Build Tools MSBuild and Delphi targets exist, but no Delphi `.dproj` MSBuild build has been verified, and MSBuild uses whichever Studio/toolchain paths/registry are configured — not yet tied to a verified licensed installation.
6. **No licensing evidence:** no certificate/license file/entitlement evidence was found in official Embarcadero licensing locations; ProductIDs/registry presence is not proof of valid license. No licensing PASS is declared.

## 6. Toolchain qualification determination

**Toolchain integrity / licensing qualification: BLOCKED.**

Sufficient evidence is **not** present to declare the current RAD Studio environment genuine, officially licensed, or integrity-clean. Studio 23.0 compiles console spikes in historical P00/R1 (feasibility evidence only), but the installation shows repack/Keygen/Lite artifacts, an empty License directory and a HashMismatch on `bin64\bds.exe`; Studio 37.0 has only non-compiling stubs. R2 did not compile new code with this toolchain. No production build, Phase 1 development, or release claim may rely on this toolchain until operator/IT verifies a genuine licensed Delphi 12 environment.

## 7. Requirements for a genuine, officially licensed Delphi 12 environment (operator/IT controlled)

1. **Entitlement verification:** sign in to the Embarcadero customer portal / license manager under the organisation's account and confirm a valid licensed RAD Studio/Delphi 12 Athens entitlement for this machine/user (edition/update and entitlement reference recorded). Do not use activation bypasses or keygens.
2. **Obtain official media:** download the official RAD Studio/Delphi 12 installer/ISO from the licensed Embarcadero account or approved official offline media; record file name, source, size, SHA-256 and verify installer Authenticode signature (Embarcadero/Idera) before running.
3. **Clean removal of unverified install:** per IT policy, remove/uninstall the Studio 23.0 repack/Lite installation and `Keygen` content (do not run the Keygen; do not copy its files). Preserve any unrelated projects under `D:\` untouched.
4. **Install genuine Delphi 12:** install officially licensed Delphi 12 Athens with required platform support (Win64 VCL, FireDAC Firebird driver, DUnitX, MSBuild integration). Record edition, update/build number, install directory, registered user/company and license activation status from official License Manager.
5. **Integrity verification after install:** verify `dcc32.exe`, `dcc64.exe`, `bds.exe`, `bin64\bds.exe`, FireDAC/DUnitX DCUs and MSBuild targets exist; verify Authenticode signatures are `Valid` for all signed product binaries and no `HashMismatch`/`.bak`/unexpected unsigned compiler stubs exist; verify file metadata and compiler `--version` banner match the official release documented by Embarcadero; record SHA-256 hashes. No `Keygen`/crack/repack artifacts present.
6. **PATH/build hygiene:** ensure PATH/build scripts explicitly select the verified installation (do not rely on Studio 37.0-first PATH); do not remove Studio 37.0 if other users need it, but document precedence and verify default `Get-Command dcc64` or enforce explicit absolute paths with version check. Verify MSBuild `.dproj` build using the verified installation only.
7. **Evidence and sign-off:** record operator name/date, entitlement reference, installer hash/signature, installed version/build, binary signature/hash audit and a small approved build/test run in P00 re-qualification/P01. If official media cannot be verified, stop and report; do not proceed with unverified toolchain.

No software was installed, upgraded, removed or activated in R2; no licensing/integrity PASS is claimed.

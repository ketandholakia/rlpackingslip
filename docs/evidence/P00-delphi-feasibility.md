# P00 Delphi and FireDAC Feasibility

- Date: 2026-12-17
- Scope: verify Delphi 12 Win64/Win32 command-line compilation, DUnitX, FireDAC availability and Win64 FireDAC behavior against a disposable Firebird 5.0.4 database.
- Restrictions observed: no production UI, no installer, no software installation or upgrade, no production DB, no commit/push.

## 1. Installed toolchain and integrity findings

| Item | Observed |
|---|---|
| Intended Delphi installation | `C:\Program Files (x86)\Embarcadero\Studio\23.0` |
| Product metadata | `bds.exe`: ProductName `Enterprise`, ProductVersion `29.0`, FileVersion `29.0.55362.2017`; uninstall entry `Embarcadero RAD Studio 12 29.0.55362.2017` |
| `dcc32.exe` / `dcc64.exe` metadata (bin and bin64) | FileVersion `29.0.55362.2017`, ProductName `Embarcadero Delphi/C++Builder (Enterprise)` |
| Actual compiler banner (all tested 23.0 binaries) | `Embarcadero Delphi for Win64/Win32 compiler version 36.0`, `Copyright (c) 1983,2025` |
| ReadMe first line | `Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5` |
| Non-standard content | `Keygen` directory present under Studio 23.0; not opened or executed |
| Studio 37.0 | RAD Studio 13 **Starter**; `dcc32.exe`/`dcc64.exe` are 23,040-byte stubs that report `This version of the product does not support command line compiling.` |
| PATH resolution | `Get-Command dcc32/dcc64` resolves to Studio 37.0 stubs, not Studio 23.0 |
| `rsvars.bat` | Present for both Studio 23.0 and 37.0 |
| MSBuild | VS 2022 Build Tools 17.14.37906.3 MSBuild found at `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe` |
| Delphi MSBuild targets | `CodeGear.Delphi.Targets`, `CodeGear.Common.Targets` present under Studio 23.0 `bin`; no `.dproj` exists in baseline so MSBuild Delphi build was not exercised |
| FireDAC | `FireDAC290.bpl`, `source\data\firedac`, Win32/Win64 release DCUs including `FireDAC.Phys.FB.dcu`; FireDAC Firebird driver compiled and ran in Win32 spike |
| DUnitX | `source\DunitX`, Win32/Win64 release DCUs including `DUnitX.TestFramework.dcu`; DUnitX console tests compiled and ran for Win32 and Win64 |

**Finding D-01 (blocker/operator verification):** the Studio 23.0 installation is not a verifiable genuine Delphi 12 Athens installation as found. Metadata claims Enterprise 12.3 build 29.0.55362.2017, while the ReadMe says `Lite.v18.5`, a `Keygen` folder is present, and the compiler reports version 36.0 (2025). The environment must not be treated as a licensed production toolchain until the operator confirms entitlement and replaces/reinstalls with a genuine licensed Delphi 12 Athens/RAD Studio 12.3 installation. Do not use the `Keygen` folder.

**Finding D-02 (tooling hazard):** the default PATH points to Studio 37.0 Starter stubs. Build scripts must explicitly select the verified Delphi 12 installation and must fail fast if `dcc64 --version` does not match the approved compiler build.

## 2. Win64/Win32 build evidence

Environment used for all builds:

```powershell
$env:BDS='C:\Program Files (x86)\Embarcadero\Studio\23.0'
$env:BDSCOMMONDIR='C:\Users\Public\Documents\Embarcadero\Studio\23.0'
$env:LANGDIR='EN'
```

### Minimal Win64 console probe

Source `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_probe\Probe.dpr`:

```pascal
program Probe;
{$APPTYPE CONSOLE}
begin
  Writeln('Hello Win64 Delphi');
end.
```

Command and observed output:

```text
& 'C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc64.exe' -B -Q -H10 Probe.dpr
Embarcadero Delphi for Win64 compiler version 36.0
Copyright (c) 1983,2025 Embarcadero Technologies, Inc.
7 lines, 0.06 seconds, 59680 bytes code, 33480 bytes data.
exit=0
run exit=0
Hello Win64 Delphi
```

### FireDAC spike compile

Source: `spikes/p00/FireDACSpike.dpr` (398 lines). Test-only tables created by the spike: `P00_TEST`, `P00_CLAIM`, `P00_CONC`, all inside the disposable database only.

```text
dcc32.exe ... FireDACSpike.dpr
Embarcadero Delphi for Win32 compiler version 36.0
398 lines, 0.12 seconds, 2571052 bytes code, 53476 bytes data.
win32 compile exit=0

dcc64.exe ... FireDACSpike.dpr
Embarcadero Delphi for Win64 compiler version 36.0
398 lines, 0.17 seconds, 3803124 bytes code, 406192 bytes data.
win64 compile exit=0
```

Both Win32 and Win64 targets **compile and link**.

### DUnitX spike compile and run

Sources: `spikes/p00/P00Tests.dpr`, `spikes/p00/uP00Tests.pas` (4 synthetic packing/PO smoke tests; these are framework smoke tests only and are not business acceptance evidence).

```text
dcc64.exe ... P00Tests.dpr
111 lines, 0.44 seconds, 2568356 bytes code, 365816 bytes data.
win64 compile exit=0

dcc32.exe ... P00Tests.dpr
111 lines, 0.12 seconds, 1798400 bytes code, 132992 bytes data.
win32 compile exit=0

Win64 run (exit 0):
DUnitX - [P00Tests.exe] - Starting Tests.
Tests Found   : 4
Tests Ignored : 0
Tests Passed  : 4
Tests Leaked  : 0
Tests Failed  : 0
Tests Errored : 0
DUNITX_ALL_PASSED=TRUE

Win32 run (exit 0):
DUnitX - [P00Tests.exe] - Starting Tests.
Tests Found   : 4
Tests Ignored : 0
Tests Passed  : 4
Tests Leaked  : 0
Tests Failed  : 0
Tests Errored : 0
DUNITX_ALL_PASSED=TRUE
```

## 3. FireDAC runtime connectivity evidence

### Win32 run against disposable Firebird 5.0.4 (loopback TCP)

Command:

```powershell
$build\win32\FireDACSpike.exe 'C:\Program Files (x86)\Firebird\Firebird_5_0\fbclient.dll' 'C:\Users\Ketan\AppData\Local\Temp\opencode\p00_fb\p00_disposable.fdb'
```

Observed output (exit 0, 22 pass / 0 fail):

```text
Spike compiled target: Win32
VendorLib: C:\Program Files (x86)\Firebird\Firebird_5_0\fbclient.dll
Database: C:\Users\Ketan\AppData\Local\Temp\opencode\p00_fb\p00_disposable.fdb
PASS connect-1
ENGINE_VERSION=5.0.4
PASS engine-version
PASS connect-2-simultaneous
PASS two-connections-visible
PASS parameterized-insert
PASS row-present-on-second-connection
PASS utf8-roundtrip bytes=32 hex=52414C4C495320E0A4B0E0A4BEE0A4A7E0A58720E282B920E282AC20C385C3B1
PASS date-roundtrip 2026-11-05
PASS bigint-roundtrip 5400094336
PASS blob-text-roundtrip len=70002
PASS blob-binary-roundtrip len=2048
PASS parameterized-select
PASS transaction-rollback
PASS transaction-commit
PASS optimistic-first-writer rows=1
PASS optimistic-stale-conflict rows=0
PASS optimistic-final-value
PASS claim-winner rows=1
PASS claim-loser-raced rows=0
PASS stale-token-rejected rows=0
PASS owner-token-finalises rows=1
PASS fence-final-state
RESULT PASS=22 FAIL=0
```

This verifies, for Win32 FireDAC + Firebird 5.0.4 on loopback TCP:
- FireDAC Firebird driver connects and reports engine version 5.0.4.
- Two simultaneous FireDAC connections see committed data.
- Parameterized insert/select with UTF-8 (Devanagari, rupee, euro, accented Latin) round-trips byte-for-byte (UTF-8 hex shown above).
- `DATE` round-trips exactly (`2026-11-05`).
- `BIGINT` round-trips `5400094336` (the source PO number value).
- `BLOB SUB_TYPE TEXT` (70,002 chars) and `BLOB SUB_TYPE BINARY` (2,048 bytes) round-trip.
- Explicit transaction rollback and commit behave as expected.
- Optimistic revision compare-and-swap returns `rows=1` for first writer and `rows=0` for stale writer.
- Atomic queue claim pattern with two connections and fence tokens: exactly one winner, racing loser 0 rows, stale token 0 rows, owner token 1 row.

### Win64 run — historical P00 failure resolved in R1

Historical P00 run against the installed x86 `fbclient.dll` failed (exit 3):

```text
FAIL connect-1 EFDException: [FireDAC][Phys][FB]-314. Cannot load vendor library [...fbclient.dll]. Library has unsupported architecture [x86]. Required [x64].
RESULT PASS=0 FAIL=1 (connection blocked)
```

**R1 remediation result (2026-12-17):** after obtaining the official Firebird 5.0.4.1812 windows x64 ZIP (SHA-256 verified), extracting client runtime to the isolated project-local directory `third_party/firebird/5.0.4.1812-x64-client/`, updating `FireDACSpike.dpr` to read credentials from environment variables (no literal password in source/logs) and explicitly setting `TFDPhysFBDriverLink.VendorLib` to that isolated `fbclient.dll`, the rebuilt Win64 spike passes:

```text
Spike compiled target: Win64
VendorLib: D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll
PASS connect-1
PASS client-library-loaded D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll
ENGINE_VERSION=5.0.4
PASS engine-version
CLIENT_VERSION=WI-V5.0.4.1812 Firebird 5.0
PASS client-version
ATTACHMENT=AUTH_METHOD=Srp256 WIRE_ENCRYPTED=True CRYPT_PLUGIN=ChaCha64 PROTOCOL=TCPv6 REMOTE_ADDR=::1/<port>
PASS auth-srp256 / wire-encrypted / crypt-plugin-chacha64 / tcp-protocol / loopback-remote-address
... parameterized / UTF8 / BIGINT / DATE / BLOB / rollback / commit / concurrency / claim checks ...
RESULT PASS=29 FAIL=0
win64 exit=0
```

**Finding D-03 status:** resolved for single-host loopback Win64 FireDAC feasibility (29/29 pass). Real two-client LAN test and production role/WireCrypt LAN qualification remain pending. Full R1 command/output/unchanged-server evidence: `docs/evidence/P00-R1-win64-client-remediation.md`.

## 4. Delphi/FireDAC feasibility verdict

| Check | Result |
|---|---|
| Delphi command-line Win64/Win32 compilation | **PASS (observed)** on Studio 23.0 binaries |
| DUnitX Win64/Win32 compile and run | **PASS (4/4 smoke tests each)** |
| Win64 VCL? | Not exercised in P00; FireDAC console spike proves Win64 compiler/RTL/FireDAC DCUs link |
| MSBuild Delphi build | Not exercised (no `.dproj` baseline); MSBuild executable and Delphi targets present |
| FireDAC Win32 Firebird 5 connectivity/types/transactions/concurrency/claim | **PASS (22/22)** on disposable DB, loopback (P00) |
| FireDAC Win64 Firebird 5 connectivity | **PASS (29/29)** in R1 using isolated official x64 `fbclient.dll`, loopback TCP 3050 |
| Genuine Delphi license/entitlement | **UNVERIFIED / BLOCKED** — anomalous `Lite` repack and compiler banner mismatch (R-02 remains) |
| Real two-client LAN FireDAC test | **NOT EXECUTED** — single host/loopback only; second host not identified (R-10 remains) |
| Physical printer test | Not applicable to this spike; none performed |

## 5. Manual prerequisite instructions (operator must perform)

1. **Validate/reinstall genuine Delphi:** confirm licensed RAD Studio/Delphi 12 entitlement in the Embarcadero customer portal; install a genuine licensed Delphi 12 Athens/RAD Studio build (or explicitly approve an existing verified installation). Ensure `dcc64 --version` reports the expected Delphi 12 compiler build, not 36.0. Remove unverified repack/`Keygen` content per IT policy. Do not use Studio 37.0 Starter stubs for production builds.
2. **Firebird 64-bit client (R1 update):** official Firebird 5.0.4.1812 x64 client runtime is already isolated at `third_party/firebird/5.0.4.1812-x64-client/` and Win64 FireDAC passes 29/29 loopback checks against the retained x86 server. For deployment/LAN qualification, operator must still approve placement/client packaging, run the real two-client LAN test, harden credentials/roles and verify WireCrypt from LAN clients. See `docs/evidence/P00-R1-win64-client-remediation.md` and `docs/evidence/P00-operator-checklist.md`.
3. **Rebuild/re-run the Win64 spike:** set `P00_FB_USER`/`P00_FB_PASSWORD` in the process environment, pass the isolated x64 `fbclient.dll` path and disposable DB to `FireDACSpike.exe`; require 29/29 pass in Win64 (achieved in R1 on loopback) and repeat from a second client host over LAN.
4. **LAN two-client test:** after client hosts are identified and the isolated x64 client runtime is deployed, run the same spike from two separate Windows client machines against the central server over TCP 3050 with WireCrypt qualified, using non-SYSDBA test accounts and roles.

No software was installed, upgraded or removed during P00.

# P00 Environment Audit

- Date: 2026-12-17
- Phase: P00 (environment and architecture feasibility only)
- Host inspected: `RL1`, user `rl1\ketan` (`IsAdmin=False`)
- Baseline: specification bundle Revision 1.0, 58 pre-existing files, aggregate baseline manifest SHA-256 `994f3f8a78356825b3c917f99a2726f2a0e9db99811245c1fc96348c0b8f2d54`
- Repository state: **no Git repository present** (`git rev-parse --is-inside-work-tree` failed from `D:\ketan\github\RLpackingslip`). No branch, commit, index or working-tree state exists to inspect. No Git repository was initialized or committed to during P00.

## 1. Host and operating system

| Item | Observed |
|---|---|
| OS | Microsoft Windows 11 Pro, 64-bit |
| Version / build | `10.0.26300` / Build `26300` |
| Computer name | `RL1` |
| Manufacturer / model | Dell Inc. XPS 8930 |
| CPU architecture | `AMD64` |
| Installed RAM | 16,973,471,744 bytes (approx. 16 GB) |
| Current user | `rl1\ketan`, not elevated/administrator |
| PowerShell | 7.7.1 |
| Git | `git version 2.56.1.windows.1` at `C:\Program Files\Git\cmd\git.exe` |
| Python (default) | Python 3.12.10 at `C:\Users\Ketan\AppData\Local\Programs\Python\Python312\python.exe`; `jsonschema 4.26.0` |
| Python launcher | `py` also reports Python 3.15.2 available |

## 2. Delphi / RAD Studio toolchain

Two Studio installations are present. This is a material environment finding, not just a version note.

### Studio 23.0 (intended Delphi 12 Athens installation)

| Item | Observed |
|---|---|
| Root | `C:\Program Files (x86)\Embarcadero\Studio\23.0` |
| `bds.exe` metadata | ProductName `Enterprise`; ProductVersion `29.0`; FileVersion `29.0.55362.2017` |
| Registered uninstall entry | `Embarcadero RAD Studio 12 29.0.55362.2017` |
| `bin\dcc32.exe` / `bin\dcc64.exe` metadata | FileVersion `29.0.55362.2017`, ProductName `Embarcadero Delphi/C++Builder (Enterprise)` |
| `bin64\dcc32.exe` / `bin64\dcc64.exe` metadata | FileVersion `29.0.55362.2017`, ProductName `Embarcadero Delphi/C++Builder (Enterprise)` |
| Actual compiler banner (all four binaries tested) | `Embarcadero Delphi for Win64/Win32 compiler version 36.0`, `Copyright (c) 1983,2025` |
| `ReadMe.txt` first line | `Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5` |
| Non-standard directory | `Keygen` directory exists under Studio 23.0 |
| `rsvars.bat` | Present at `...\Studio\23.0\bin\rsvars.bat`; sets `BDS` and adds `bin` and `bin64` to PATH |
| Delphi MSBuild targets | `CodeGear.Delphi.Targets` and `CodeGear.Common.Targets` present under `...\Studio\23.0\bin` |
| FireDAC | `bin\FireDAC290.bpl`, `source\data\firedac\FireDAC.inc`, Win64 release DCUs including `FireDAC.Phys.FB.dcu` and `FireDAC.Phys.FBDef.dcu` present |
| DUnitX | Source under `source\DunitX`; Win32 and Win64 release DCUs including `DUnitX.TestFramework.dcu` present |

**Integrity/licensing finding:** the installation identifies itself as an Enterprise Delphi 12.3 product in file metadata, but contains a third-party-looking `Lite.v18.5` ReadMe banner, a `Keygen` folder, and compiler binaries that report compiler version `36.0` (2025) rather than the expected Delphi 12 compiler generation. I did not inspect, run or validate any licensing/keygen component. Genuine licensed Delphi 12 entitlement and installation integrity cannot be certified from this host as found. This requires operator/IT action before Phase 1 build evidence can be accepted.

### Studio 37.0 (RAD Studio 13 Starter)

| Item | Observed |
|---|---|
| Root | `C:\Program Files (x86)\Embarcadero\Studio\37.0` |
| Registered edition | `Edition : Starter`, `ProductVersion : 37` |
| Uninstall entry | `RAD Studio 13 37.0` |
| `dcc32.exe` / `dcc64.exe` | 23,040-byte stub launchers with blank version metadata; `dcc64 --version` exits 0 with `This version of the product does not support command line compiling.` |

**PATH trap:** the machine PATH currently puts Studio 37.0 first, so `Get-Command dcc32/dcc64` resolves to the 37.0 stubs, not Delphi 12. All successful P00 compiles invoked `...\Studio\23.0\bin\dcc32.exe` or `dcc64.exe` explicitly with `BDS`, `BDSCOMMONDIR` and `LANGDIR` set. A normal developer shell must not rely on the default PATH.

### MSBuild and SDK

| Item | Observed |
|---|---|
| MSBuild | `C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe` (and `amd64\MSBuild.exe`) |
| Build Tools | Visual Studio Build Tools 2022, installation version `17.14.37906.3` |
| .NET SDK | `10.0.404` |
| Windows SDK bins | `10.0.14393.0`, `10.0.15063.0`, `10.0.16299.0`, `10.0.17134.0`, `10.0.26100.0`, `10.0.28000.0` |

MSBuild executable and Delphi targets exist, but a Delphi `.dproj` MSBuild build was not exercised in P00 because no `.dproj` exists in the baseline. Command-line `dcc32`/`dcc64` was exercised successfully.

## 3. Firebird environment summary

| Item | Observed |
|---|---|
| Installation | `C:\Program Files (x86)\Firebird\Firebird_5_0` (32-bit installation) |
| Engine / tools version | `WI-V5.0.4.1812` (server, `fbclient.dll`, `isql.exe`, `gbak.exe`, `gfix.exe` all same version) |
| Service | `FirebirdServerDefaultInstance`, DisplayName `Firebird Server - DefaultInstance`, State **Running**, StartMode **Auto** |
| Service binary | `"C:\Program Files (x86)\Firebird\Firebird_5_0\firebird.exe" -s DefaultInstance` |
| Listener | TCP port 3050 listening on `::` (IPv6 wildcard); server observed listening/accepting loopback connections |
| Server architecture | **x86 (32-bit)**; `firebird.exe`, `fbclient.dll`, `isql.exe`, `gbak.exe`, `engine13.dll` are x86 binaries |
| 64-bit `fbclient.dll` | **System-wide: absent** (`C:\Windows\System32\fbclient.dll` missing; installed Firebird DLLs are x86). **Project-local isolated client added in R1:** official Firebird `5.0.4.1812` x64 client runtime at `third_party/firebird/5.0.4.1812-x64-client/` (`fbclient.dll` PE AMD64/x64, SHA-256 `0b8b81b7...`); not copied to System32/SysWOW64 |
| Default config values | `firebird.conf` contains only override `ServerMode = Super`; WireCrypt/AuthServer/AuthClient are at Firebird defaults; `plugins.conf` includes UDR and ChaCha64 |
| Authentication observation | Local default Firebird admin credential (value redacted) accepted on this instance. This is a **default development credential and a production security risk**; it was used only for disposable local tests and never written to source/logs/evidence in R1. |
| Wire encryption observation | `MON$ATTACHMENTS` for a loopback connection showed `AUTH_METHOD=Srp256`, `WIRE_ENCRYPTED=true`, `WIRE_CRYPT_PLUGIN=ChaCha64`, `REMOTE_PROTOCOL=TCPv6`, `REMOTE_ADDRESS=::1/...` |
| Backup tooling | `gbak.exe` present (x86) and successfully backed up/restored the disposable database into new disposable files; see `P00-firebird-feasibility.md` |

The installed Firebird server/client architecture is x86-only; a Delphi Win64 FireDAC client cannot load the x86 `fbclient.dll`. **R1 remediation status:** operator approved retaining the existing x86 `5.0.4.1812` server/service/port/config and using an isolated project-local official x64 client. Official asset `Firebird-5.0.4.1812-0-windows-x64.zip` (SHA-256 verified `01e844fc...`) was downloaded from the official FirebirdSQL GitHub release and only client runtime dependencies were extracted to `third_party/firebird/5.0.4.1812-x64-client/`. Delphi Win64 FireDAC now passes 29/29 checks on loopback TCP 3050 using that explicit `VendorLib` path; see `P00-R1-win64-client-remediation.md`. The system-wide Firebird installation remains unchanged (x86, `System32` still has no `fbclient.dll`). No x64 Firebird binaries were found in standard installation paths; a broad search found only x86 third-party copies (`WI-V5.0.3.1683`/`WI-V5.0.4.1812`), which were not used.

## 4. Windows printing environment summary

Read-only inspection only. No print jobs were sent, no printer defaults were changed, no calibration was run and no driver was installed.

| Item | Observed |
|---|---|
| Spooler service | `Spooler` Running, Automatic; 0 files in `C:\Windows\System32\spool\PRINTERS` |
| Installed printer queues | 1) `Microsoft Print to PDF` (local, port `PORTPROMPT:`, driver `Microsoft Print To PDF`, status Normal); 2) `\\radhe1-pc\HP LaserJet Professional P1108 (Copy 1)` (Connection, shared, port `USB002`, driver `HP LaserJet Professional P1108`, status `ServerOffline`, currently **Default=True**) |
| Printer drivers | Universal Print Class Driver, Microsoft Virtual Print Class Driver, Microsoft Print To PDF, Microsoft IPP Class Driver, Remote Desktop Easy Print, Microsoft enhanced Point and Print compatibility driver (x64/x86), HP LaserJet Professional P1108 |
| Printer ports | `COM1:`–`COM4:`, `FILE:`, `LPT1:`–`LPT3:`, `PORTPROMPT:` only; **no local USB printer port** present |
| TSC hardware/driver/queue | **None found**: no TSC/TTP/384 queue, driver, PnP device or registry key match; no USB printer device in `Win32_PnPEntity` |
| WMI printer config | PDF queue: 600×600, Letter, color; HP queue: A4, monochrome, `ServerOffline` |
| Registry print queue | Only `Microsoft Print to PDF` is a local queue under `HKLM\SYSTEM\CurrentControlSet\Control\Print\Printers`; no TSC match |
| Physical TTP-384MT status | **Not verified**: no hardware connected/present on `RL1`; actual model, firmware, USB port, driver, capability and stock measurements remain unqualified |

The remote shared printer name contains `radhe1-pc`; the local host is `RL1`. The designated USB print host has not been confirmed as this machine or another machine. See `P00-printer-feasibility.md`.

## 5. Static specification bundle validation

Command run from repository root:

```text
python tools\validate_bundle.py
```

Observed output (exit code 0):

```text
PASS fixed-template.schema.json fixed-template.synthetic.json
PASS import-row.schema.json import-row.synthetic.json
PASS issued-label.schema.json issued-label.synthetic.json
PASS print-request.schema.json print-request.synthetic.json
PASS printer-profile.schema.json printer-profile.synthetic.json
PASS packing fixture full-remainder
PASS packing fixture exact
PASS packing fixture single-partial
PASS packing fixture invalid
PASS packing fixture mixed
PASS packing fixture duplicate
PASS backlog, prompt and spec coverage
Static bundle validation only; no Firebird/Delphi/hardware tests executed.
```

## 6. Environment readiness summary

| Area | Readiness | Reason |
|---|---|---|
| Windows 11 x64 host | Available | Build and test host usable |
| Delphi 12 intended toolchain | **Blocked / needs operator verification** | Compiles Win32/Win64 and DUnitX works, but installation shows `Lite` repack/`Keygen`/compiler banner 36.0 vs metadata 29.0; genuine licensed entitlement not verified; PATH points at unusable RAD Studio 13 Starter stubs |
| DUnitX | Available | Compiled and ran in Win32 and Win64 spikes; 4/4 tests passed each |
| FireDAC Win64 | **Pass (loopback) after R1** | Explicit `VendorLib` to isolated official x64 `fbclient.dll` 5.0.4.1812; R1 29/29 checks passed over TCP 3050 loopback; real two-client LAN still pending |
| FireDAC Win32 | Available for feasibility evidence | P00 22/22 checks passed against Firebird 5.0.4 disposable DB (loopback TCP) |
| Firebird 5 | Installed, x86 retained by decision | Service running, engine 5.0.4, SQL/FireDAC compatible; isolated x64 client prepared in R1; hardened auth/roles/LAN qualification pending |
| Printer / TSC TTP-384MT | **Blocked** | Hardware, vendor driver, USB queue and stock measurements absent; no physical print proof possible |
| LAN two-client topology | Not verified | Only loopback single-host test possible in this session; server host, USB print host and second client host not identified |
| Git repository | Not present | No branch/working tree; no commit performed |

## 7. Evidence paths

- Spike sources: `spikes/p00/README.md`, `spikes/p00/FireDACSpike.dpr`, `spikes/p00/P00Tests.dpr`, `spikes/p00/uP00Tests.pas`
- Isolated x64 client runtime: `third_party/firebird/5.0.4.1812-x64-client/` (provenance/hashes in `SOURCE.md`)
- Disposable Firebird DB and temp build outputs: `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_fb\`, `...\p00_build\`, `...\p00_r1\` (not production; not committed)
- Related reports: `docs/evidence/P00-R1-win64-client-remediation.md`, `docs/evidence/P00-compatibility-matrix.md`, `docs/evidence/P00-delphi-feasibility.md`, `docs/evidence/P00-firebird-feasibility.md`, `docs/evidence/P00-printer-feasibility.md`, `docs/evidence/P00-operator-checklist.md`

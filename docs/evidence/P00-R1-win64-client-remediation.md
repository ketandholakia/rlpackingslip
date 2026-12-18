# P00-R1 — Firebird Win64 Client Remediation

- Date: 2026-12-17
- Authorization: operator-authorized Phase 0 Firebird client feasibility remediation only.
- Approved architecture decisions:
  - Retain existing Firebird `5.0.4.1812` x86 server.
  - Retain existing Firebird service (`FirebirdServerDefaultInstance`) and port `3050`.
  - Retain `ServerMode = Super`.
  - Continue targeting Delphi 12 Win64.
  - Use isolated Firebird x64 client library (project-local).
  - Do not modify/disrupt existing applications.
- Baseline references: `AGENTS.md`, `docs/evidence/P00-*.md`, `docs/evidence/P00-exit-review.md`.

## 1. Result summary

**Outcome of remediation: Win64 FireDAC client feasibility PASS on loopback TCP against the retained Firebird 5.0.4.1812 x86 server using the isolated official x64 client library.**

| Check | Result |
|---|---|
| Official Firebird 5.0.4.1812 windows x64 ZIP obtained and SHA-256 verified | **PASS** |
| Isolated project-local x64 client directory prepared with runtime dependencies | **PASS** |
| `fbclient.dll` PE architecture AMD64/x64 | **PASS** |
| FireDAC Win64 explicit `VendorLib` loading from isolated directory | **PASS** (loaded module path confirmed) |
| TCP/IP connection to existing server on port 3050 | **PASS** |
| Server version (`5.0.4`) and client version (`WI-V5.0.4.1812 Firebird 5.0`) detection | **PASS** |
| Parameterized queries, BIGINT, UTF8, DATE, BLOB, transactions, simultaneous connections, optimistic concurrency, atomic queue claim | **PASS** (all checks) |
| Authentication and wire encryption on actual Win64 FireDAC attachment | **PASS** (`Srp256`, `WIRE_ENCRYPTED=True`, `ChaCha64`, `TCPv6` loopback) |
| Existing Firebird installation/service/port/config unchanged | **PASS** (read-only before/after checks) |
| Real two-client LAN test | **PENDING** — single host/loopback only |
| Physical printer/hardware/LAN/operator qualification | **PENDING / BLOCKED** — see §8 |

**Win64 feasibility test result: `PASS=29 FAIL=0`, exit code 0.**

## 2. Official distribution download and verification

Official release page: https://github.com/FirebirdSQL/firebird/releases/tag/v5.0.4

Downloaded asset (official FirebirdSQL/firebird release, tag `v5.0.4`, published 2026-04-17):

- Name: `Firebird-5.0.4.1812-0-windows-x64.zip`
- URL: `https://github.com/FirebirdSQL/firebird/releases/download/v5.0.4/Firebird-5.0.4.1812-0-windows-x64.zip`
- Size: `25,206,603` bytes
- Expected SHA-256 (GitHub release asset digest): `01e844fce4d5f53272a76205dbc3a1ba4b782ab8e8eadcd808cdbccd9ce13b72`
- Computed SHA-256: `01e844fce4d5f53272a76205dbc3a1ba4b782ab8e8eadcd808cdbccd9ce13b72`
- Match: **True**
- Download command used:

```powershell
curl.exe -sS -L --fail --retry 3 --max-time 180 -o "$work\Firebird-5.0.4.1812-0-windows-x64.zip" `
  'https://github.com/FirebirdSQL/firebird/releases/download/v5.0.4/Firebird-5.0.4.1812-0-windows-x64.zip'
# curl exit=0
```

The ZIP was kept outside the repository in `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\` and is not committed. If network download is unavailable in another environment, use the same official URL and follow the reproducible extraction steps in `third_party/firebird/5.0.4.1812-x64-client/SOURCE.md`.

## 3. Isolated project-local x64 client directory

Path: `third_party/firebird/5.0.4.1812-x64-client/`

Exactly 22 extracted runtime/license files from the official ZIP (plus `SOURCE.md` provenance document); only client runtime and dependencies were extracted:
- `fbclient.dll`, `ib_util.dll`, `firebird.msg`
- `msvcp140.dll`, `msvcp140_1.dll`, `vcruntime140.dll`, `vcruntime140_1.dll`
- `icuuc63.dll`, `icuin63.dll`, `icudt63.dll`, `icudt63l.dat`, `zlib1.dll`
- `intl/fbintl.dll`, `intl/fbintl.conf`
- `plugins/chacha.dll`, `plugins/srp.dll`, `plugins/legacy_auth.dll`, `plugins/legacy_usermanager.dll`, `plugins.conf`
- `IDPLicense.txt`, `IPLicense.txt`, `Readme.txt`

Intentionally not extracted: server executables (`firebird.exe`, `instsvc.exe`, `security5.fdb`, etc.) and embedded engine plugin `engine13.dll`. No service was installed or started from this directory. No DLL was placed in `C:\Windows\System32` or `C:\Windows\SysWOW64`.

### PE architecture verification

`fbclient.dll`:
- Path: `third_party/firebird/5.0.4.1812-x64-client/fbclient.dll`
- Size: `2,073,088` bytes
- Version: `WI-V5.0.4.1812`
- PE machine: `0x8664` → **AMD64/x64**
- SHA-256: `0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6`

All extracted DLLs (`fbclient.dll`, `ib_util.dll`, ICU DLLs, MSVC runtime DLLs, `zlib1.dll`, `intl/fbintl.dll`, `plugins/chacha.dll`, `plugins/srp.dll`, `plugins/legacy_auth.dll`, `plugins/legacy_usermanager.dll`) were verified as `AMD64/x64`. Full file manifest and hashes are in `third_party/firebird/5.0.4.1812-x64-client/SOURCE.md`.

## 4. Feasibility application credential hygiene update

`spikes/p00/FireDACSpike.dpr` was updated before R1 execution:
- Removed the literal credential from source. Credentials are now read from environment variables `P00_FB_USER` and `P00_FB_PASSWORD`; the password is never printed or written to logs/evidence.
- Output states only: `Credentials: supplied via environment (not logged)`.
- Explicit FireDAC client configuration remains `TFDPhysFBDriverLink.VendorLib := <fbclient.dll path>`.
- Added checks: loaded module path (`GetModuleHandle`/`GetModuleFileName` equals configured `VendorLib`), `ENGINE_VERSION`, `MON$CLIENT_VERSION`, and actual attachment `MON$ATTACHMENTS` authentication/wire-encryption properties.
- Existing Phase 0 evidence documents were cleaned of literal password text; no credential value is stored in repository source, logs or evidence.

## 5. Disposable database creation (authorized test DB only)

Fresh disposable DB created over TCP 3050 on existing server (not production):
`C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\r1_disposable.fdb`

Command shape (x86 `isql.exe`; credentials supplied through environment variables and not logged):

```powershell
$env:P00_FB_USER='<redacted user>'
$env:P00_FB_PASSWORD='<redacted>'
# CREATE DATABASE 'localhost:C:/Users/Ketan/AppData/Local/Temp/opencode/p00_r1/r1_disposable.fdb'
#   USER '<redacted user>' PASSWORD '<redacted>' PAGE_SIZE 8192 DEFAULT CHARACTER SET UTF8;
# isql exit=0
# ENGINE_VERSION = 5.0.4
# exists=True size=1835008 bytes
```

## 6. Win64 compile and runtime evidence

### Win64 compilation

Command (explicit Studio 23.0 compiler path; environment variables `BDS`, `BDSCOMMONDIR`, `LANGDIR` set as in P00):

```powershell
& 'C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc64.exe' -B -Q -H10 `
  -E"C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\build\win64" `
  -N"C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\build\win64" `
  'D:\ketan\github\RLpackingslip\spikes\p00\FireDACSpike.dpr'
```

Observed output:

```text
Embarcadero Delphi for Win64 compiler version 36.0
Copyright (c) 1983,2025 Embarcadero Technologies, Inc.
457 lines, 0.23 seconds, 3807244 bytes code, 414504 bytes data.
win64 compile exit=0
```

(Win32 rebuild was also performed for regression: 457 lines, 0.14 seconds, 2574700 bytes code, exit 0; not used for R1 acceptance.)

### Win64 FireDAC run against existing server over TCP 3050

Command shape (password only in process environment, never in command text/log):

```powershell
$env:P00_FB_USER='<redacted user>'
$env:P00_FB_PASSWORD='<redacted>'
& 'C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\build\win64\FireDACSpike.exe' `
  'D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll' `
  'C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\r1_disposable.fdb'
```

Observed output (exit code 0):

```text
Spike compiled target: Win64
VendorLib: D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll
Database: C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\r1_disposable.fdb
Credentials: supplied via environment (not logged)
PASS connect-1
PASS client-library-loaded D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll
ENGINE_VERSION=5.0.4
PASS engine-version
CLIENT_VERSION=WI-V5.0.4.1812 Firebird 5.0
PASS client-version WI-V5.0.4.1812 Firebird 5.0
ATTACHMENT=AUTH_METHOD=Srp256 WIRE_ENCRYPTED=True CRYPT_PLUGIN=ChaCha64 PROTOCOL=TCPv6 REMOTE_ADDR=::1/56048
PASS auth-srp256 Srp256
PASS wire-encrypted True
PASS crypt-plugin-chacha64 ChaCha64
PASS tcp-protocol TCPv6
PASS loopback-remote-address ::1/56048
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
RESULT PASS=29 FAIL=0
win64 exit=0
```

### Coverage of authorized R1 tests

| Task requirement | Evidence in R1 run |
|---|---|
| Win64 compilation | compile exit 0; `Spike compiled target: Win64` |
| FireDAC client library loading | `PASS client-library-loaded` exactly matches project-local isolated `fbclient.dll` path |
| Server connection over TCP/IP port 3050 | `PASS connect-1`; `PROTOCOL=TCPv6`, `REMOTE_ADDR=::1/...`; connection params `Protocol=TCP`, `Server=localhost`, `Port=3050` |
| Server and client version detection | `ENGINE_VERSION=5.0.4`; `CLIENT_VERSION=WI-V5.0.4.1812 Firebird 5.0`; checks passed |
| Parameterized queries | `PASS parameterized-insert`, `PASS parameterized-select` |
| BIGINT and UTF8 roundtrip | `PASS bigint-roundtrip 5400094336`; `PASS utf8-roundtrip bytes=32` exact hex |
| Transaction commit and rollback | `PASS transaction-rollback`, `PASS transaction-commit` |
| Simultaneous database connections | `PASS connect-2-simultaneous`, `PASS two-connections-visible`, row visible from connection 2 |
| Optimistic concurrency | `PASS optimistic-first-writer rows=1`, `PASS optimistic-stale-conflict rows=0`, final value confirmed |
| Atomic print queue claim | `PASS claim-winner rows=1`, `PASS claim-loser-raced rows=0`, stale token rejected, owner token finalised, final state confirmed |
| Authentication and wire encryption verification | Actual Win64 FireDAC attachment: `AUTH_METHOD=Srp256`, `WIRE_ENCRYPTED=True`, `CRYPT_PLUGIN=ChaCha64`; checks passed |
| Additional types | DATE roundtrip `2026-11-05`; BLOB text 70,002 chars; BLOB binary 2,048 bytes |

**Scope note:** this run used `localhost` loopback on one host with two FireDAC connections in one process. It does not substitute for a real two-client LAN test on separate Windows hosts, which remains pending (see §8).

## 7. Existing Firebird installation/service/port/config unchanged

Read-only before/after checks (no server stop/start, no service install, no `firebird.conf` edit, no firewall command, no System32/SysWOW64 changes, no user/account modifications):

| Check | Before | After | Status |
|---|---|---|---|
| Service | `FirebirdServerDefaultInstance`, Running, Auto, `"C:\Program Files (x86)\Firebird\Firebird_5_0\firebird.exe" -s DefaultInstance` | Identical | Unchanged |
| Listener | `::` port 3050, PID 4824 | `::` port 3050, PID 4824 | Unchanged |
| Server process | PID 4824, created 2026-12-14T07:15:43+05:30 | Identical | Unchanged |
| Firebird services count | 1 | 1 | No second service |
| `firebird.conf` SHA-256 | `FC9EEA73F1CDB44574CBF28DB37C0B424F264ACF681D1259438AE6427BBA12A9` | Same | Unchanged |
| `databases.conf` SHA-256 | `0E6D966E8523260FE6677572BF5481CD2284E942F45AAAE4211442CAF7A04E0B` | Same | Unchanged |
| Server `firebird.exe` SHA-256 | `67ED07869D96D07DE125C4A9E0729B8C51B270E5883D497DF6B845D284DE5F7E` | Same | Unchanged |
| Server `fbclient.dll` (x86) SHA-256 | `E9BA227123EC78C8599F27AC1AB6F4F39E90AD5ECF5B16F5A1EED3191B52FFFE` | Same | Unchanged |
| `C:\Windows\SysWOW64\fbclient.dll` SHA-256 | `E9BA227123EC78C8599F27AC1AB6F4F39E90AD5ECF5B16F5A1EED3191B52FFFE` | Same | Unchanged |
| `C:\Windows\System32\fbclient.dll` | Absent | Absent | Unchanged |
| `firebird.conf` non-comment overrides | `ServerMode = Super` | `ServerMode = Super` | Unchanged |

Note: `security5.fdb` is locked by the running service after the first authentication and could not be re-hashed while open; no user/account/security-database DDL was executed in R1 (attachments used only the existing local test principal; credentials were not logged). No production database was accessed.

## 8. Remaining failures, blockers and operator qualification actions

Resolved by R1:
- **R-01 single-host Win64 FireDAC connectivity**: no longer blocked. Official isolated x64 `fbclient.dll` 5.0.4.1812 loads explicitly via FireDAC `VendorLib`; Win64 connects to retained x86 server over TCP 3050; 29/29 checks pass.

Still open (not part of R1 authorization or requiring hardware/LAN/operator action):
1. **Real two-client LAN test (`R-10` / T00)**: must run the rebuilt Win64 spike from two separate Windows client hosts against the central server host over LAN with approved accounts/roles and WireCrypt confirmed on the LAN path. This R1 run is loopback only.
2. **Production credential/role hardening (`R-06`)**: local default credential still accepted by the dev service; operator must change it and provision least-privilege Firebird users/native roles/protected procedures and test negative SQL in P01. No secrets in source/logs/evidence.
3. **LAN WireCrypt/firewall qualification (`R-07`)**: x64 FireDAC loopback showed SRP256/ChaCha64 encrypted transport; operator must configure firewall restriction and verify encryption/auth from actual LAN clients. No firewall rules changed in R1.
4. **Delphi licensing/toolchain integrity (`R-02`)**: genuine licensed Delphi 12 entitlement still unverified; Studio 23.0 compilers report banner `36.0` vs metadata `29.0.55362.2017` (`Lite.v18.5`, `Keygen` present); default PATH still points to Studio 37 Starter stubs. Compilation evidence used explicit Studio 23.0 path as before.
5. **TSC printer/hardware/stock/physical proof (`R-03/R-04/R-05`)**: no TSC printer, USB driver/queue or local USB port on `RL1`; actual model/firmware, stock dimensions/gap/backing/thermal mode, resolutions/printable bounds and physical proof remain unqualified. No print job/calibration/settings change performed.
6. **Print host/agent mode/LAN topology (`R-11`)**: identify USB print host, client hosts, server host, firewall allowlist; decide interactive auto-start vs service agent mode.
7. **Backup/restore production qualification (`R-20`)**: retained x86 server uses x86 tools; R1 extracted client runtime only (no server upgrade/service install). Backup destination/retention, maintenance hold and restore tests remain P01/P09.
8. **Git baseline/repository layout (`R-08/R-09`)**: repository still not a Git repository; no commit/push performed.
9. **Open business decisions (`R-16/R-17`)**: unresolved Excel group 5 conflict, box numbering, PO mandatory, numbering, partial roll/packing text, backup retention, TSPL/PDF scope, clean logo/fonts, app name, etc.

## 9. Files created/modified in R1

Created:
- `docs/evidence/P00-R1-win64-client-remediation.md` (this report)
- `docs/evidence/P00-compatibility-matrix.md` (new compatibility matrix)
- `third_party/firebird/5.0.4.1812-x64-client/` — isolated official 5.0.4.1812 x64 client runtime (22 extracted files) + `SOURCE.md`

Modified:
- `spikes/p00/FireDACSpike.dpr` — env-var credentials (no literal password), explicit client library loaded-path check, client version and attachment auth/wire encryption checks.
- `spikes/p00/README.md` — R1 build/run and credential handling notes.
- `docs/evidence/P00-firebird-feasibility.md` — updated with R1 Win64 results and remaining LAN/auth notes; literal credential text removed.
- `docs/evidence/P00-environment-audit.md` — updated isolated x64 client status and credential redaction.
- `docs/evidence/P00-delphi-feasibility.md` — updated Win64 FireDAC result via R1 remediation.
- `docs/evidence/P00-lan-architecture-review.md` — updated approved architecture decision (retain x86 server; isolated x64 client on Win64 hosts) and redaction.
- `docs/evidence/P00-specification-review.md` — updated Firebird finding status and credential redaction.
- `docs/evidence/P00-risk-register.md` — R-01 mitigated for single-host Win64; R-07/R-21 updates; credential redaction.
- `docs/evidence/P00-operator-checklist.md` — updated Firebird/client status, manual extraction steps and remaining actions; credential redaction.
- `docs/evidence/P00-exit-review.md` — R1 evidence, changed files, current blockers and decision.
- `backlog.csv` — only P00 rows checked/updated if applicable (see exit review).

Not modified: existing Firebird installation/service/config/port, System32/SysWOW64, firewall rules, printer defaults/drivers, production databases, baseline specs/ADRs/schemas/database, source workbook. Temp DB/build/exe/log files remain outside the repository.

## 10. R1 exit status

The authorized Firebird Win64 client remediation is technically complete and its tests pass (`PASS=29 FAIL=0`), but Phase 0 overall remains **BLOCKED — OPERATOR ACTION REQUIRED** because the remaining printer/hardware qualification, real two-client LAN test, genuine Delphi 12 verification, production credential/role hardening and operator decisions are still outstanding. No physical print was performed and no Phase 1 development was started.

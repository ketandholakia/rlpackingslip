# P00 feasibility spikes

Phase 0 only. These are isolated feasibility spikes, not production code, not a production schema migration and not an installer.

## Files

- `FireDACSpike.dpr` — Win32/Win64 FireDAC Firebird connectivity/type/transaction/concurrency/claim probe. It uses test-only tables `P00_TEST`, `P00_CLAIM`, `P00_CONC` in a disposable database. Credentials are read only from environment variables `P00_FB_USER` and `P00_FB_PASSWORD`; no password is stored in source or logged.
- `P00Tests.dpr`, `uP00Tests.pas` — DUnitX smoke tests proving the DUnitX framework compiles and runs for Win32 and Win64. They do not replace business acceptance tests.
- Build outputs were written outside the repository to `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_build\` (P00) and `...\p00_r1\build\` (P00-R1).
- Isolated official Firebird 5.0.4.1812 x64 client runtime: `third_party/firebird/5.0.4.1812-x64-client/` (provenance in `SOURCE.md`).

## Exact build commands used (PowerShell)

```powershell
$env:BDS='C:\Program Files (x86)\Embarcadero\Studio\23.0'
$env:BDSCOMMONDIR='C:\Users\Public\Documents\Embarcadero\Studio\23.0'
$env:LANGDIR='EN'
$build='C:\Users\Ketan\AppData\Local\Temp\opencode\p00_build'
& 'C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc32.exe' -B -Q -H10 -E"$build\win32" -N"$build\win32" 'D:\ketan\github\RLpackingslip\spikes\p00\FireDACSpike.dpr'
& 'C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc64.exe' -B -Q -H10 -E"$build\win64" -N"$build\win64" 'D:\ketan\github\RLpackingslip\spikes\p00\FireDACSpike.dpr'
& 'C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc32.exe' -B -Q -H10 -E"$build\win32" -N"$build\win32" 'D:\ketan\github\RLpackingslip\spikes\p00\P00Tests.dpr'
& 'C:\Program Files (x86)\Embarcadero\Studio\23.0\bin\dcc64.exe' -B -Q -H10 -E"$build\win64" -N"$build\win64" 'D:\ketan\github\RLpackingslip\spikes\p00\P00Tests.dpr'
```

## Runtime notes

- Historical P00: Win32 run used the installed 32-bit `fbclient.dll` and passed 22/22 checks; Win64 run against that x86 library failed with `EFDException [FireDAC][Phys][FB]-314 ... unsupported architecture [x86]. Required [x64]`.
- Phase 0-R1: Win64 run used the isolated official x64 client at `third_party/firebird/5.0.4.1812-x64-client/fbclient.dll` through explicit FireDAC `VendorLib` configuration:

```powershell
$env:P00_FB_USER='<authorized test user>'
$env:P00_FB_PASSWORD='<supplied securely, not logged>'
& "$build\win64\FireDACSpike.exe" `
  'D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll' `
  'C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\r1_disposable.fdb'
```

Result: Win64 `PASS=29 FAIL=0`, exit 0 (including explicit loaded-module path, server/client versions, SRP256/ChaCha64 wire encryption, and all type/transaction/concurrency/claim checks) against the retained Firebird 5.0.4.1812 x86 server on TCP 3050 loopback. See `docs/evidence/P00-R1-win64-client-remediation.md`.

No production database, source workbook, printer setting or print job was created, changed or used by these spikes. No password is stored in this source tree or evidence.

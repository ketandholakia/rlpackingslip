# P05-F-R3B Windows runtime qualification handover

**PREPARED PACKAGE ONLY - NOT EXECUTED - READY FOR OPERATOR RUNTIME AUTHORIZATION**

Date: 2026-12-22. Repository `D:\github\RLpackingslip`, branch
`codex/phase-05f-r3-consolidated-source-audit`, base `5798144`.
No compiler was executed or discovered, no PATH fallback was used, no
machine configuration was changed, no Firebird database was initialized or
accessed, and no spooler/printer/USB operation occurred. Migrations 001-015
must remain byte-identical; migration 015 SHA-256 is
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.

## 1. Package capabilities

`tools/qualify_p05f_r3b_runtime.py` is the consolidated package and reuses
`qualify_p05a_r4.py` source inventory/verification helpers. It adds:

- explicit `--bds`/`--review`/`--msbuild` selection for runtime modes; no
  default installation path and no PATH compiler fallback; process-local PATH
  contains only verified BDS/bin, explicit MSBuild directory and Windows system
  directories; reviewed toolchain hashes/signatures are checked before build;
- clean `Debug` and `Release` builds for **all 10 DPR targets** with fresh
  output/DCU directories, `DCC_BuildAllUnits`, explicit `dcc64` direct
  compilation for targets without DPROJ, per-project logs, AMD64 PE validation,
  artifact SHA-256 manifest and `compiler-inventory.json` (warning/error/hint/
  fatal lines and counts; non-zero/error/fatal fails the build);
- unit and integration DUnitX runner orchestration with exact expected named
  case inventories, zero-test rejection, missing-fixture rejection and
  failure/error/skipped/ignored rejection from NUnit XML;
- disposable scenario/profile preflight: absolute scenario map outside the
  repository, four required runners, referenced profile files outside repo,
  no plaintext password keys, loopback-only host (`127.0.0.1`), non-3050
  isolated port, positive connect/command timeouts, named credential references
  and configured `fbclient.dll` AMD64 PE/hash check;
- migration 001-015 baseline/hash verification, explicit safe cleanup mode
  restricted to immediate `RL_R3B_*` directories under the platform temp root,
  and non-zero process exit codes for failures.

The Python orchestration tests (`tools/test_qualify_p05f_r3b_runtime.py`) pass
8 synthetic checks without invoking Delphi. Actual compile/run remains
operator-authorized work.

## 2. Exact future commands (not run in R3/R3B)

Run from repository root with project-local Python:

```powershell
# Static source/inventory only (safe, no compiler/database)
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py source
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py plan

# After operator supplies a verified Delphi 12 installation and independent
# nonsecret toolchain review JSON (hashes/signatures/edition/entitlement):
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py build `
  --bds '<verified Delphi 12 installation root>' `
  --review '<local reviewed toolchain.json>' `
  --msbuild '<explicit MSBuild.exe>'

.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py test `
  --bds '<verified Delphi 12 installation root>' `
  --review '<local reviewed toolchain.json>' `
  --artifacts '<build evidence>\artifacts.json'

.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py integration `
  --bds '<verified Delphi 12 installation root>' `
  --review '<local reviewed toolchain.json>' `
  --artifacts '<build evidence>\artifacts.json' `
  --scenarios '<absolute disposable scenario map.json>'

# Or one guarded build + unit + integration run:
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py combined `
  --bds '<verified Delphi 12 installation root>' `
  --review '<local reviewed toolchain.json>' `
  --msbuild '<explicit MSBuild.exe>' `
  --scenarios '<absolute disposable scenario map.json>'

# Only after explicit operator approval, remove a generated evidence root:
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py cleanup `
  --cleanup-target '<%TEMP%\RL_R3B_...>'
```

Native migration 001-015 qualification remains reusable separately via
`tests/integration/qualify_p05f_r2.py` with a verified pinned Firebird 5.0.4
archive under isolated disposable server controls; that command was not run
in R3B. Native SQL results are not Delphi/FireDAC/VCL acceptance.

## 3. Source inventory (complete repository DPR and implementation mapping)

### 3.1 All 10 DPR targets and purposes

| DPR target | Purpose |
|---|---|
| `src/app/RadheLabels.dpr` | Production VCL application (`--check-database`, `--masters`, `--dispatch`, `--print-center`), production composition with disabled policy/default unavailable binding |
| `src/migrate/RadheMigrate.dpr` | Operator-managed migration entry point; requires isolated owner profile and recovery evidence; no production activation here |
| `src/printagent/RadhePrintAgent.dpr` | Background agent/probe/heartbeat/check-database console entry point; no qualified production backend configured |
| `tests/unit/RadheFoundationTests.dpr` | DUnitX unit runner; 733 named unit methods; report guard 733 |
| `tests/integration/RadheT01Integration.dpr` | Migration 001/002 lifecycle, ownership and valid-receipt integration runner (6 methods) |
| `tests/integration/RadheT02Integration.dpr` | Masters/dispatch database authorization and concurrency integration runner (6 methods) |
| `tests/integration/RadheT03Integration.dpr` | Protected draft/issue/workflow integration runner (9 methods) |
| `tests/integration/RadheT05AIntegration.dpr` | Protected print queue/agent/recovery/restore integration runner (36 methods) |
| `spikes/p00/FireDACSpike.dpr` | Historical P00 FireDAC feasibility spike; build target only, not runtime acceptance |
| `spikes/p00/P00Tests.dpr` | Historical P00 DUnitX spike; build target only, not runtime acceptance |

The package expects all 10 targets in clean Debug/Release build orchestration;
spikes are included as build targets but never presented as production or
qualification acceptance.

### 3.2 Production entry points and layers

- **Application entry points:** `RadheLabels.dpr` (`RunFoundation`, `RunMasters`,
  `RunDispatch`, `RunPrintCenter`), `RadheMigrate.dpr`,
  `RadhePrintAgent.dpr` (`--check-database`, `--heartbeat`, `--probe-claim`,
  `--agent`).
- **Application/domain logic:** `src/application/RL.Dispatch*.pas`,
  `RL.Masters.pas`, `RL.PackingPlanner.pas`, `RL.PrintRequest*.pas`,
  `RL.PrintQueue.pas`, `RL.PrintAgent*.pas`, `RL.PrintRecovery.pas`,
  `RL.PrintCenter*.pas`, `RL.PrintOperationalStatus.pas`,
  `RL.PrintReadiness.pas`, `RL.PrintStatusController.pas`,
  `RL.IssuedLabelCatalog.pas`, `RL.Migration*.pas`, `RL.SchemaCompatibility.pas`,
  `RL.DatabaseConnections.pas`, `RL.Slip*.pas`, `RL.FixedSlip*.pas`,
  `RL.Printer*.pas`.
- **Database infrastructure:** migrations 001-015 under `database/` with
  `database/baseline-p05f-r2.json`; `RL.MigrationManifest.pas`,
  `RL.PackagedMigrationSource.pas`, `RL.FireDACConnector.pas`,
  `RL.FireDACMigrationTarget.pas`, `RL.FireDACMasters.pas`,
  `RL.FireDACDispatchDrafts.pas`, `RL.FireDACPrintRequests.pas`,
  `RL.FireDACPrintCenterReaders.pas`, `RL.FireDACPrintOperationalStatus.pas`,
  `RL.FireDACPrintAgentQueue.pas`, `RL.DatabaseProfileFile.pas`,
  `RL.DatabaseStartup.pas`, `RL.WindowsCredentials.pas`,
  `RL.PrintAgentConfigFile.pas`.
- **Presentation forms:** `RL.FoundationForm.pas`, `RL.MastersForm.pas`,
  `RL.DispatchForm.pas`, `RL.DispatchListForm.pas`, `RL.SlipPreviewForm.pas`,
  `RL.PrintCenterForm.pas`, plus view data helpers under `src/presentation/`.
- **Background workers:** `TDispatchForm`, `TDispatchListForm`, `TMastersForm`,
  `TSlipPreviewForm`, `TPrintCenterForm` async worker/timers,
  `TFoundationForm` database-check watcher, `TPrintAgentRuntime` background
  loop. Full ownership/shutdown table:
  [worker lifetime review](P05F-R3B-worker-lifetime-review.md).
- **Windows printing implementation:** `RL.WindowsPrintApi.pas`,
  `RL.WindowsPrintBackend.pas`, `RL.WindowsSlipProof.pas`,
  `RL.WindowsPrintAgentLock.pas`; mock/fake equivalents are restricted to
  `tests/qualification` and never production composition.
- **Test projects/fixtures:** 10 DPR targets above; `tests/unit/*Tests.pas`
  (733 methods) and `tests/qualification/*.pas` test doubles/fixtures;
  `tests/integration/*FirebirdTests.pas` (57 methods) with disposable scenario
  profiles required by runtime.
- **Qualification/validation scripts:** `tests/integration/qualify_p05a*.py`,
  `qualify_p05b*.py`, `qualify_p05c.py`, `qualify_p05d_r1.py`,
  `qualify_p05f_r1.py`, `qualify_p05f_r2.py`;
  `tools/validate_*.py` (16 validators), `tools/qualify_p05a_r4.py`,
  `tools/qualify_p05f_r3b_runtime.py`,
  `tools/test_qualify_p05f_r3b_runtime.py`,
  `tools/test_validate_p05f_r3b_negative_controls.py`.

### 3.3 Existing deferred runtime checks

- Delphi 12 Win64 clean Debug/Release compile of all 10 DPR targets and
  compiler warning/error review.
- DUnitX execution of all 790 authored methods (733 unit + 57 integration),
  exact named case reconciliation and zero-test/failure/error/skip checks.
- Actual x64 `fbclient.dll` loaded-module path/hash/architecture capture during
  Delphi process execution (not just configured VendorLib), FireDAC
  parameter/null/BLOB/UTF-8/timestamp/error/transaction cleanup, read-only
  read compatibility, and live migration 001-015 via `RadheMigrate`/fixtures.
- VCL visual/DPI/theme/keyboard/accessibility/async worker/close behavior;
  network interruption/timeout/close settlement scenarios; queued callback
  absence; no use-after-free during close.
- Real isolated LAN/restore rehearsal, TSC TTP-384MT Windows backend/spooler/
  USB/physical output, physical stock/renderer/backend qualification, P05-G
  hardware execution and P06 import. Production issue/printing remains
  disabled.

## 4. VCL smoke-test checklist (manual, after runtime authorization)

Use only disposable profiles/databases and a verified private Firebird fixture;
never point at shared/production data, never click production enablement.

1. **Foundation database check close guard:** launch
   `RadheLabels --check-database <disposable-profile.ini>` with a temporarily
   unreachable loopback port and small profile timeouts (for example connect/
   command <= 2s). Click Close while label says checking. Acceptance: close is
   refused with explanatory status; worker settles within documented timeout
   bound; window then closes; process exits nonzero/expected status without
   hang, crash or leaked credential text. Repeat with valid disposable profile
   and confirm dsVerified flow.
2. **Masters worker:** launch `--masters <disposable-profile.ini>`; perform
   search/save/open/reload; confirm controls disabled during pending work and
   no callback updates after close attempt; attempt close during a slow/unavailable
   read and verify close waits/refuses safely and no exception stack leaks DB
   credentials.
3. **Dispatch worker/list/modal:** launch `--dispatch <disposable-profile.ini>`;
   open draft, save/save again/reload/correction/transition, open dispatch list
   and next/search; close list during query and confirm safe wait; verify no
   double-submit or UI update after cancel/abandon.
4. **Slip preview worker:** open issued/draft preview, navigate boxes quickly,
   close while rendering; acceptance: no access violation, no stale proof
   applied to another box, picture/status correct after worker settle.
5. **Print Center async/status:** launch `--print-center <disposable-profile.ini>`
   (production policy disabled); trigger search, load dispatch, preview,
   binding refresh, queue refresh/detail, status refresh, recovery readback;
   confirm worker actually starts (spinner/status changes), controls disabled
   during work, close/Escape cancels and closes only after worker settles,
   stale callbacks cannot overwrite newer selections/status, status panel
   remains text-readable and does not mutate selection controls. Verify
   closed connection/session cleanup and no queued callback after destroy.
6. **Agent shutdown:** exercise `RadhePrintAgent --agent <disposable-profile.ini>`
   with no production backend => expected start outcome BackendUnavailable
   (exit 4) and safe teardown. For timeout/failure semantics run the DUnitX
   `TPrintAgentRuntimeTests.StopReturnsOnTimeoutAndJoinsAfterRelease` and
   `DestructorJoinsTimedOutWorkerAfterRelease`; acceptance: Stop returns within
   configured timeout, lease remains owned until release, later Stop/destructor
   joins safely, clean-shutdown false, no forced termination/automatic replay.
   If a future qualified backend is used, verify ambiguous submission settles
   as UNKNOWN/operator recovery and is never replayed automatically.
7. **Cleanup:** stop only the private fixture server PID verified from its
   private root; confirm listener gone and shared service/port 3050/security DB
   unchanged; remove credentials used by disposable scenarios; remove only
   explicitly verified immediate `%TEMP%/RL_R3B_*` roots, retaining sanitized
   logs/XML/hashes.

## 5. Runtime acceptance criteria and limitations

The package is **prepared, not executed**. Passing source checks/synthetic tests
does not establish Delphi compilation, DUnitX results, FireDAC behavior, VCL
behavior, LAN/restore or physical printer acceptance. Stop for operator review
before any runtime action, database initialization, printer/spooler contact,
production enablement, commit, push, merge or tag.

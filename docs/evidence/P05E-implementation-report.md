# P05-E implementation report

Date: 2026-12-22. Branch: `codex/phase-05e-windows-printer-backend`.
Base checkpoint: `6dab573` (`feat(p05d): add migration 013 protected agent queue
contract and FireDAC adapter`).
Status: **P05-E SOURCE IMPLEMENTATION COMPLETE — AWAITING OPERATOR REVIEW AND
RUNTIME QUALIFICATION**.

## Delivered source

- **Profile and qualification** (`src/application/RL.PrinterProfile.pas`):
  approved profile model matching `printer-profile.schema.json`, structural
  validation, stock/geometry conversion, nominal TSC TTP-384MT 300 DPI helper,
  Windows orientation support, profile/request mismatch and explicit
  `UNQUALIFIED`/`QUALIFICATION_REQUIRED`/`BACKEND_UNAVAILABLE`/`READY` decision.
- **Injectable platform boundary** (`src/application/RL.PrinterPlatform.pas`):
  queue/status/capability/DEVMODE/spool/result records; `IWindowsPrintApi` and
  `IWindowsPrintJobSession`; local USB port rules; availability precedence;
  queue selection; capability and per-job DEVMODE validation; native result
  helpers. No VCL/Winapi/FireDAC/Firebird calls.
- **Failure classification** (`src/application/RL.PrinterFailure.pas`): stable
  stages/classes/codes, spool-boundary safe/uncertain classification, bounded
  sanitized details, geometry/discovery/availability/observation mapping.
- **Physical geometry** (`src/application/RL.PrinterGeometry.pas`): canonical
  proof validation, profile/geometry equality, ink bounding-box measurement,
  exact one-for-one physical mapping, single `PHYSICALOFFSETX/Y` anchoring,
  blank-margin-only clipping and rejection of ink outside printable area.
- **Document submission lifecycle** (`src/application/RL.PrinterSubmission.pas`):
  explicit stage state machine and terminal mapping; `START_DOC_REQUESTED`
  crosses the spool boundary; pre-boundary failures safe, at/after boundary
  unknown.
- **Spool observation/cancellation** (`src/application/RL.PrinterSpool.pas`):
  bounded exact correlation, read-only observation kinds that never claim
  physical output, exact cancellation target verification.
- **Backend engine** (`src/infrastructure/RL.WindowsPrintBackend.pas`):
  `TWindowsPrintBackend` implementing P05-C `IPrinterBackend`; qualification gate
  defaults hardware disabled and returns explicit `QUALIFICATION_REQUIRED` or
  `BACKEND_UNAVAILABLE` with zero API calls; preflight/DEVMODE/geometry checks;
  isolated one-job submission; failure/exception classification; cleanup;
  read-only observation; best-effort verified cancellation.
- **Real Windows adapter** (`src/infrastructure/RL.WindowsPrintApi.pas`):
  qualification-only `TWin32PrintApi` using bounded `EnumPrintersW`,
  `OpenPrinterW`/`GetPrinterW`, isolated DC capability discovery, private
  `DocumentPropertiesW` DEVMODE construction/validation,
  `StartDocW`/`StartPage`/`StretchDIBits`/`EndPage`/`EndDoc`/`AbortDoc`/`DeleteDC`
  job session, read-only `EnumJobsW`/`GetJobW` and tag-verified `SetJobW` cancel.
  No VCL, no global mutable printer state, no production activation.
- **Qualification-only infrastructure**:
  `tests/qualification/RL.FakeWindowsPrintApi.pas` and
  `RL.WindowsPrinterTestFixtures.pas` (fake API/session, failure/queue/spool
  controls, call/session counters, nominal profile/geometry/proof/request
  helpers). Never referenced by `src/` or production DPRs.
- **Production isolation**: `src/printagent/RadhePrintAgent.dpr` remains nil
  backend and reports `BackendUnavailable`; no real backend, fake API,
  qualification fixture or mock reference enters production. No automatic
  activation, enumeration, `OpenPrinter`, DC creation, spool submission,
  calibration, service/startup registration or physical print.

## Tests authored (unexecuted)

Added **109 new unit source methods** in five fixtures:
`RL.PrinterProfileTests` 20, `RL.PrinterPlatformTests` 17,
`RL.PrinterGeometryTests` 18, `RL.PrinterSpoolTests` 19 and
`RL.WindowsPrintBackendTests` 35. Registered in
`tests/unit/RadheFoundationTests.dpr` with guard `Results.PassCount <> 532`.
Prior **480** methods preserved (423 unit + 57 integration) -> current authored
inventory **589 = 532 unit + 57 integration**, **zero Delphi methods executed or
discovered**. No `Sleep(` timing dependency in new tests.

## Static verification

All commands are source/static only; no Delphi/FireDAC/native/Windows
API/spooler/physical execution in P05-E. Final results were recorded after all
P05-E files were written; see [P05E exit review](P05E-exit-review.md) for exact
validator results, evidence link/AST checks and changed-file inventory.

## Deferred qualification

See [P05E deferred runtime register](P05E-deferred-runtime-register.md) and
[P05E hardware qualification plan](P05E-hardware-qualification-plan.md).
Delphi 12 Win64 build/DUnitX execution of all 589 methods, real Windows API/
spooler/driver behavior, actual TSC TTP-384MT model/firmware/300 DPI/stock/USB
measurement, physical fiducials/three-label output, LAN/restore, VCL Print
Center and TSPL remain deferred or out of scope. No P05-E commit, push or merge
was performed.

# P05-E Windows printer backend architecture

Date: 2026-12-22. Source-only; hardware/runtime qualification deferred.
See [ADR-022](../../adr/ADR-022-windows-driver-printer-backend.md).

## Layering and ownership

### Application units (no VCL, Winapi, FireDAC, Firebird or spool calls)

| Unit | Responsibility |
|---|---|
| `src/application/RL.PrinterProfile.pas` | Approved profile record matching `printer-profile.schema.json`; structural validation; conversion to `TSlipStock`/`TSlipGeometry`; nominal 300 DPI helper; Windows orientation capability; explicit qualification decision (`UNQUALIFIED`, `QUALIFICATION_REQUIRED`, `BACKEND_UNAVAILABLE`, `READY`) and profile/request mismatch. |
| `src/application/RL.PrinterPlatform.pas` | Hardware-neutral Windows queue/status/capability/DEVMODE/result/spool records, `IWindowsPrintApi` and `IWindowsPrintJobSession` ports, USB local port rules, queue availability precedence, queue selection and capability/DEVMODE validation helpers. |
| `src/application/RL.PrinterFailure.pas` | Stable failure stages/classes/codes; spool boundary classification; sanitized bounded detail; geometry/discovery/availability/observation mapping. |
| `src/application/RL.PrinterGeometry.pas` | Profile/geometry match, canonical proof validation, ink bounding box measurement from 1-bit BMP, one-for-one physical mapping, printable extent checks, single offset anchoring/clipping and off-origin ink rejection. |
| `src/application/RL.PrinterSubmission.pas` | Explicit document stage state machine, spool boundary marking, terminal failure mapping and receipt-state classification. |
| `src/application/RL.PrinterSpool.pas` | Read-only spool correlation/classification and exact cancellation target verification; never reports physical confirmation. |

These units reuse P05-C `RL.PrintBackend.pas`, `RL.FixedSlipModel.pas`,
`RL.SlipGeometry.pas`, `RL.SlipBitmap.pas` and `RL.SlipRender.pas`.

### Infrastructure (Windows adapter and backend engine)

- `src/infrastructure/RL.WindowsPrintApi.pas` — `TWin32PrintApi` implements
  `IWindowsPrintApi` using Winspool/GDI: bounded `EnumPrintersW`, `OpenPrinterW`/
  `GetPrinterW` queue metadata and status, isolated `CreateDCW` capability
  discovery (`GetDeviceCaps`/`DeviceCapabilitiesW`), private per-job
  `DocumentPropertiesW` DEVMODE construction/validation, isolated job session
  (`StartDocW`/`StartPage`/`StretchDIBits`/`EndPage`/`EndDoc`/`AbortDoc`/`DeleteDC`),
  read-only `EnumJobsW`/`GetJobW` and tag-verified `SetJobW` cancel.
- `src/infrastructure/RL.WindowsPrintBackend.pas` — `TWindowsPrintBackend`
  implements P05-C `IPrinterBackend` using only the injected API boundary and
  clock. It validates requests, requires an explicitly enabled qualified
  profile/host/approval binding, performs discovery/capability/DEVMODE/geometry
  preflight, drives the document state machine, and returns accepted/safe/
  unknown receipts plus read-only observation and best-effort cancellation.

### Qualification-only infrastructure

`tests/qualification/RL.FakeWindowsPrintApi.pas` and
`RL.WindowsPrinterTestFixtures.pas` implement the same injected interface with
deterministic queues, capacities, DEVMODE, job-session failures, spool states,
call counters and resource ownership counters. They are referenced only by unit
tests and never by `src/` or production DPRs.

## Composition and production isolation

- `src/printagent/RadhePrintAgent.dpr` still passes `Backend = nil` to
  `TPrintAgentRuntime`; it never references `TWindowsPrintBackend`,
  `TWin32PrintApi`, the fake API or qualification fixtures. Runtime therefore
  reports `BackendUnavailable` and disables submission.
- `TWindowsPrintBackend` defaults to `HardwareApisEnabled = False`; even if a
  caller provides the real API boundary, the qualification gate returns
  `QUALIFICATION_REQUIRED` unless explicitly approved/configured in a future
  operator-authorized composition. P05-E does not add that composition.
- There is no global mutable printer state, no VCL global `Printer`, no static
  handles and no automatic activation, enumeration, `OpenPrinter`, DC creation,
  spool submission, calibration or startup registration in production.
- `IWindowsPrintApi` is the only seam through which the backend can reach
  Windows APIs; real calls exist only in the infrastructure adapter and are
  never reached by unqualified production paths.

## Request/submission flow

1. Validate immutable request/proof/checksum before any Windows API call.
2. Qualification decision fails closed on missing backend API, disabled hardware
   API flag, unqualified profile, host/approval mismatch, deferred TSPL or
   non-nominal resolution.
3. Enumerate queues; require the approved local USB queue on the designated host
   with complete driver/port/provider identity and no blocking state flag.
4. Query queue status and effective device capabilities; validate monochrome
   one-bit target, resolution, physical/printable extents, offsets and bitmap
   capability.
5. Build and validate a private per-job DEVMODE; require exact paper dimensions,
   supported orientation, one copy, 100% scale, monochrome and matching DPI.
6. Validate proof/profile geometry and plan physical mapping/ink clip; reject
   before opening a job if any ink would fall outside the printable region.
7. Open an isolated job DC, drive `StartDoc` through `EndDoc`, retain the spool
   job ID and classify failures before/after the spool boundary.
8. Best-effort abort/cleanup on failure; read-only observation and exact-target
   best-effort cancellation after acceptance never claim physical output.

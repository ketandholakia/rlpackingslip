# ADR-022: Windows driver printer backend and qualification boundary

- Status: Accepted for P05-E source implementation; runtime/hardware
  qualification deferred.
- Date: 2026-12-22.
- Context: P05-C defined hardware-neutral `IPrinterBackend` and deterministic
  mock contracts; P05-D added the background agent runtime and protected queue
  adapter with production `Backend = nil` reporting `BackendUnavailable`.
  A Windows driver/GDI backend for the designated TSC TTP-384MT host was needed
  without introducing competing print pipelines, VCL global `Printer`, global
  mutable state or premature production activation.

## Decision

1. **Primary path only**: use the vendor-supported Windows driver through GDI
   for the designated local USB queue. TSPL/RAW direct protocol remains deferred
   and is explicitly rejected by the qualification gate (`BACKEND_DEFERRED`).
2. **Layering**: keep profile/validation, platform records/ports, failure
   classification, physical geometry, submission state machine and spool
   classification in hardware-independent application units. Put the real
   Win32/Winspool/GDI adapter in `RL.WindowsPrintApi.pas` and backend engine in
   `RL.WindowsPrintBackend.pas` behind injected `IWindowsPrintApi` and
   `IPrinterClock` interfaces. No VCL global `Printer`, global handle/state or
   backend-owned worker thread.
3. **Qualification-only fake**: deterministic fake API/session and fixtures live
   only under `tests/qualification/` and are never referenced by `src/` or
   production DPRs. Unit tests author all behavioral coverage without Delphi
   execution or real Windows calls.
4. **Per-job configuration**: build a private driver-validated DEVMODE for each
   job; require exact effective paper size, supported orientation, one copy,
   scale 100, monochrome and matching DPI before opening a job.
5. **Physical mapping**: validate immutable canonical 1-bit BMP proof against
   profile/device capabilities with exact one-pixel-per-dot dimensions; apply
   `PHYSICALOFFSETX/Y` once; reject any ink outside printable extents and clip
   only blank margin. No rotation, rescaling, regeneration or arbitrary crop.
6. **Boundary semantics**: treat the sequence from `StartDoc` as potentially
   external. Failures before it are safe rejections; failures at/after it are
   indeterminate (`pssUnknown`) with retained job ID where returned and
   best-effort abort/cleanup. One job contains one page/one copy.
7. **Observation/cancellation**: spool observation is read-only, correlated by
   exact queue, spool ID and document tag, bounded, and never proves physical
   output. Cancellation verifies exact target before best-effort request, never
   rewrites acceptance or claims physical outcome.
8. **Production disabled**: `RadhePrintAgent.dpr` continues to pass nil backend
   and report `BackendUnavailable`; backend options default hardware disabled
   and report `QualificationRequired`. No P05-E production composition activates
   enumeration, OpenPrinter, DC creation, spool submission, calibration or
   startup registration until explicit operator review and hardware/runtime
   qualification.

## Consequences

- Backend behavior is deterministic and testable without hardware; static
  inspection verifies separations, source inventory and production isolation.
- Real Win32/GDI behavior, 300 DPI/stock/offset measurements, spooler timing and
  physical proof remain unqualified and must pass the separate hardware plan.
- Future P05-F Print Center or agent composition must inject an explicitly
  qualified backend; no global activation or mock fallback is introduced.
- No schema migration is required; P05-E preserves migrations 001-013.

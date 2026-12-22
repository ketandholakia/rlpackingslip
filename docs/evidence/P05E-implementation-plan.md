# P05-E implementation plan

Date: 2026-12-22. Branch: `codex/phase-05e-windows-printer-backend`.
Scope: source-only Windows driver/GDI thermal printer backend for the designated
TSC TTP-384MT USB host, reusing P05-C contracts and P05-D agent runtime.
No runtime qualification, Delphi compilation/DUnitX execution, real Windows
API/spooler/USB/printer access, physical print, calibration, production
activation, migration, TSPL/RAW protocol, VCL Print Center or P05-F scope.

## Stages

1. **Baseline and contract review** - verify branch/HEAD, migrations 001-013,
   P05-C backend contract, P05-D runtime/queue contract, immutable proof stack,
   existing schema/fixture and prior evidence; record `P05E-baseline-review.md`.
2. **Hardware-independent application model** - add approved profile model and
   qualification decision (`RL.PrinterProfile.pas`), pure Windows platform
   records/ports and discovery/devmode validation (`RL.PrinterPlatform.pas`),
   failure classification (`RL.PrinterFailure.pas`), physical geometry and ink
   clip planning (`RL.PrinterGeometry.pas`), document state machine
   (`RL.PrinterSubmission.pas`) and spool observation/verification
   (`RL.PrinterSpool.pas`). These units contain no VCL, Winapi, FireDAC,
   Firebird or real printer calls.
3. **Injectable Windows API boundary and real adapter** - define
   `IWindowsPrintApi`/`IWindowsPrintJobSession` in the application port unit;
   implement the qualification-only real Win32/Winspool/GDI adapter in
   `src/infrastructure/RL.WindowsPrintApi.pas` behind that interface. No global
   mutable printer state or VCL global `Printer`.
4. **Backend engine** - implement `TWindowsPrintBackend` in
   `src/infrastructure/RL.WindowsPrintBackend.pas` consuming the injected API and
   clock: qualification/preflight, queue/capability discovery, private DEVMODE,
   geometry/ink validation, isolated per-job DC/document state machine,
   read-only observation and best-effort verified cancellation. Production gate
   defaults disabled and reports explicit `BACKEND_UNAVAILABLE` or
   `QUALIFICATION_REQUIRED`.
5. **Qualification-only fake and deterministic tests** - add
   `tests/qualification/RL.FakeWindowsPrintApi.pas` and
   `RL.WindowsPrinterTestFixtures.pas`; add 109 authored DUnitX source methods
   across five fixtures, register them in `RadheFoundationTests.dpr`, preserve
   prior 480 methods, and do not execute Delphi tests.
6. **Evidence and static verification** - write all required P05-E evidence,
   ADR-022, risk/deferred registers, test matrix, hardware qualification plan,
   implementation report and exit review; update backlog, compatibility matrix,
   P05 plan/test matrix and existing registers; add `tools/validate_p05e.py`;
   run all applicable static validators and record exact results.

## Non-goals and guards

- No automatic production backend activation, real enumeration/OpenPrinter/DC,
  spool submission, physical output, calibration or agent startup registration.
- No mock/fake/qualification reference in `src/` or production DPRs.
- No migrations 001-013 change and no new migration.
- No TSPL/RAW backend, no TSPL device commands, no P05-F Print Center.
- No commit, push or merge for P05-E before operator review; stop after exit
  review and report remaining runtime/hardware qualification.

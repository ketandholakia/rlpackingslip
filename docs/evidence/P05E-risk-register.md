# P05-E risk register

Date: 2026-12-22. Source-only status. P05-D risk items remain preserved in
`P05D-risk-register.md`.

## P05-F update (2026-12-22)

Print Center production composition still uses `DefaultPrintCenterProductionPolicy`
and no approved binding; no backend activation/printer call/mock fallback was
added. Queue/agent status gaps and UI/runtime qualification are tracked in
`P05F-risk-register.md`; P05-E backend hardware/runtime risks remain open.

| ID | Risk / evidence | Required handling / status |
|---|---|---|
| E-RISK-01 | **Production activation risk**: constructing/invoking real Windows APIs during normal agent startup could print unexpectedly. | `TWindowsPrintBackend` defaults `HardwareApisEnabled=False`; `DecidePrinterQualification` returns `BACKEND_UNAVAILABLE`/`QUALIFICATION_REQUIRED`; production DPR still passes nil backend and has no backend/fake references. Source guarded; runtime remains unexecuted. |
| E-RISK-02 | **Model/resolution assumption risk**: TSC TTP-384MT nominal 300 DPI and synthetic 150x100/12 dots/mm fixture are not measured production facts. | Profile model uses nominal 300 DPI only in helper/qualification; synthetic fixture stays `qualified:false`; actual model/serial/firmware/stock/driver/dot pitch deferred to H01 hardware plan. |
| E-RISK-03 | **Driver rescaling/copy/orientation risk**: Windows driver may override DEVMODE paper/orientation/scale/copies/DPI. | Private per-job DEVMODE construction uses driver validation and effective readback; backend rejects mismatch including `DRIVER_SCALING_ACTIVE`, `COPIES_NOT_ONE`, `ORIENTATION_UNSUPPORTED` before job open. Real driver behavior unexecuted. |
| E-RISK-04 | **Physical clipping/origin risk**: proof may misalign or clip ink if `PHYSICALOFFSETX/Y` applied incorrectly or printable extents differ. | Canonical proof validation, exact physical pixel match, single offset anchoring (`ProofOrigin=-Offset`, source clip starts at offset) and ink bounding-box rejection outside printable area; blank-margin-only clip authored tests. Hardware fiducial measurement pending. |
| E-RISK-05 | **Uncertain submission risk**: StartDoc/page/draw/end failures after spool boundary may leave external output. | Explicit state machine marks boundary at `START_DOC_REQUESTED`; all boundary-stage failures/zero job ID/API exceptions map to `pssUnknown`/indeterminate, retain known job ID and best-effort abort; no automatic replay. Runtime/hardware interruption evidence pending. |
| E-RISK-06 | **Spool observation false confidence**: Windows `JOB_STATUS_PRINTED` may be early and absence/query failure may be misread as no output. | Read-only bounded correlation; absent/query error/ambiguous/mismatch/bounded-limit are inconclusive; printed maps to `pokCompletedSpool` with explicit non-physical detail; no physical-confirmation field. Real spooler behavior pending H02. |
| E-RISK-07 | **Cancellation side effects/racing**: cancellation could target wrong job or imply physical cancellation. | Exact queue/ID/tag verification before cancel; already-printed/deleting rejected before API; native real adapter rechecks `GetJobW` tag before `SetJobW`; best-effort exception result never rewrites acceptance. Real queue behavior unexecuted. |
| E-RISK-08 | **Handle/resource leak or unsafe close**: printer/DC/DEVMODE/session handles or active documents could leak on exception. | Tight handle scopes with `try/finally`, managed DEVMODE bytes, isolated job session owning HDC and defensive abort/DeleteDC, backend always release/abort best effort; fake tracks active/destroyed/unsafe closes in tests. Runtime/unexecuted. |
| E-RISK-09 | **Unverified source claims**: Delphi/Windows code has not been compiled or executed; static checks can miss Pascal type/runtime issues. | Report authored vs executed separately; 589 methods (532 unit/57 integration) zero executed; Delphi 12 Win64 build/DUnitX and hardware qualification explicitly deferred; do not mark PASS for runtime/hardware. |
| E-RISK-10 | **Production boundary regression**: mock/fake/qualification code or real backend could enter production composition. | `tools/validate_p05e.py` checks no fake/mock/qualification references in `src/`/production DPR, no VCL/Winapi in application model units, production DPR nil backend and explicit unavailable path; manual review. |
| E-RISK-11 | **Non-USB/locally unapproved printer selection**: dispatch could target network/LPT/COM/wrong host. | Queue selection requires exact profile queue, local flag, USB port naming, host match, complete driver/provider/port and clear status; tests cover rejections. Actual host inventory deferred. |

No risk is closed by static source alone; all hardware/runtime items remain
open until separately approved evidence is recorded.

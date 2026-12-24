# P05-C printer backend contract

Source: `src/application/RL.PrintBackend.pas`.
Independent of VCL, Windows printer/spooler APIs, USB hardware and FireDAC; future
Windows/TSPL adapters implement the same `IPrinterBackend` contract.

## Types and interfaces

- `TPrinterAvailability`: available, offline, queue paused, paper exhausted,
  ribbon exhausted, head open, busy, invalid media, invalid profile, unsupported
  resolution, disconnected, spooler unavailable.
- `TPrinterCapabilitySnapshot`: profile ID/revision, backend/queue/model/media/
  thermal mode, stock dimensions/gap/dots/orientation, availability, available
  flag, captured clock time and bounded detail.
- `TPrintSubmissionRequest`: logical job/label/copy/attempt/dispatch identity,
  correlation tag, immutable proof bytes + SHA-256 + geometry, profile/queue/
  backend binding. No customer data.
- `TPrintSubmissionState`: rejected before external acceptance, accepted,
  partial submission, timeout, unknown, cancelled before acceptance, cancelled
  after acceptance.
- `TPrintSubmissionReceipt`: returned state, accepted-externally, call occurred,
  external job ID, bytes accepted, clock timestamp, correlation, queue, detail.
- `TPrinterObservation`: absent/present/completed-spool/cancelled-spool/unknown/
  error with external ID, correlation, queue, clock time, detail. It has no
  physical-confirmation field; observed spool state never equals physical proof.
- `TPrintCancellationRequest/Result`: best-effort spool cancellation request;
  never rewrites accepted external counts or physical outcome.
- `IPrinterClock.NowUtc`, `IPrinterBackend.Capabilities/Submit/Observe/Cancel`.

## Validation and classification

`ValidatePrintSubmissionRequest` requires positive identities, bounded safe
correlation tag, lowercase 64-char proof SHA-256 matching proof bytes, canonical
monochrome BMP validation (`ValidateMonochromeProof`), positive profile revision
and complete binding. Invalid proof/checksum raises `EPrintBackendError` before
external side effect.

`SubmissionIsSafeFailure` is true only for rejected-before-acceptance or
cancelled-before-acceptance with no external output possible.
`SubmissionMayHaveExternalOutput` is true for accepted, partial, timeout, unknown,
cancelled-after-acceptance or an externally-accepted flag. `SubmissionIsAccepted`
requires accepted-externally + accepted state.

## Database state mapping

| Backend/business condition | DB attempt result | Notes |
|---|---|---|
| A. Rejected before external acceptance | Pre-arm preflight -> `FAILED_SAFE` | Preflight capability/request checks occur before ARM. Post-ARM rejection cannot be recorded FAILED_SAFE because 009 forbids tag + FAILED_SAFE; conservatively UNKNOWN. |
| B. Accepted by simulated spooler | `SUBMITTED` | Spool acceptance only; `CONFIRMED_PHYSICAL` remains separate observation. |
| C. External acceptance possible but unconfirmed | `UNKNOWN` | Holds queue; supervisor reconciliation required; no replay. |
| D. DB result persistence failure | Leaves `SUBMITTING` or rolls back terminal | Recovery/readback; never auto resubmit for same attempt. |
| E. Cancellation before submission | PREPARED -> `CANCELLED`; never backend called | Claim/ARM rechecks prevent late submission. |
| F. Cancellation after external acceptance | Attempt remains active/accepted; spool cancel best effort only | No state downgrade or physical inference. |

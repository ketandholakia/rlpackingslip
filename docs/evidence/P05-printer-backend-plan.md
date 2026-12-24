# Phase 5 printer backend plan

## Shared interfaces

| Proposed contract | Responsibility |
|---|---|
| `IPrinterEnumerator` | List Windows queues and selected queue identity on the agent host. Restrict dispatch to the approved local USB queue. |
| `IPrinterCapabilities` | Read selected queue, driver/provider/port identity, effective per-job paper settings, orientation, printable extents, offsets, color/scale/copy capabilities and target axis resolution. Return explicit unavailable or unsupported outcomes. |
| `IPrinterQualification` | Compare a live capability snapshot and immutable job/issue profile to a trusted approval record, measured stock and renderer binding. Report reason and scope of invalidation. |
| `IPrintBackend.Submit` | Receive one verified proof, private per-job configuration and a unique correlation name. Return a `TPrintReceipt` with queue, known spool ID, timestamps, reliable byte count when available, stage and sanitized native status. Classify as accepted, definitively before side effect or indeterminate. |
| `ISpoolJobObserver` | Read one job by a known identity or run a bounded correlation search. Record observation with time, job ID, queue and exact document tag. Missing job and transient query errors are inconclusive. |
| `IPrintCancellation` | Keep business cancellation on the server for PREPARED copies. Optional supervisor-assisted spool cancellation may target one verified job after approval and qualification. Record the request and observation. Physical outcome stays unresolved unless independently established. |
| `TMockPrintBackend` | Implement the same contracts with deterministic receipts and configurable boundary faults, partial writes, lost acknowledgements and observation-only responses. Track external call count for concurrency tests. |

## P05-C implemented contract (2026-12-21)

Application interfaces are now in `src/application/RL.PrintBackend.pas`,
`RL.PrintFailureInjection.pas` and `RL.PrintRecovery.pas`: capability/availability
snapshot, immutable proof submission request/receipt/outcome, spool observation,
cancellation, injectable clock, 13 named failure points with explicit barriers,
and attempt/recovery orchestration over agent/supervisor queue ports. The
test-only mock backend/queue/fixtures reside under `tests/qualification/` and are
never referenced by production composition roots. See
[P05C backend contract](P05C-backend-contract.md),
[mock design](P05C-mock-printer-design.md), and
[failure matrix](P05C-failure-injection-matrix.md). Windows/TSPL implementations
remain future approved work.

## Primary path

Use the vendor-supported Windows driver. Build a private per-job DEVMODE through driver validation; compare its effective paper size, orientation, one-copy setting and scaling with the approved profile. Create a queue-specific DC, validate physical size, printable area and origin, and map device pixels one for one. Anchor the proof's physical origin relative to the printable origin using `PHYSICALOFFSETX/Y` exactly once; the stored bitmap already includes orientation and calibrated offsets. Verify all ink fits and clip only the blank margin proven to lie outside the printable area. Block mismatch, unsupported mapping or driver rescaling. Keep the approved record keyed by profile ID/revision, stock, approval, driver fingerprint and renderer geometry. Save proof format/hash and capability evidence with the job binding. Use exact frozen proofs, without on-agent regeneration. [Microsoft GetDeviceCaps](https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-getdevicecaps)

One Windows job contains one page for one expanded copy. Use a stable document tag with database/restore epoch, attempt and fence correlation and no customer data. Retain the Windows job ID when returned. Treat the required StartDoc/page/draw/end sequence as potentially external from its first spool-producing call; accepted means the qualified API path completed and the receipt is usable. A failed/aborted call at or after that boundary is UNKNOWN unless the qualified backend contract proves absence of a side effect. No cancellation or printer query alone establishes physical outcome. Correlate by queue, exact tag and time since spool IDs may be reused. A Windows printed flag can be reported early by a port monitor. [Microsoft StartDocW](https://learn.microsoft.com/en-us/windows/win32/api/wingdi/nf-wingdi-startdocw) · [Microsoft job status](https://learn.microsoft.com/en-us/windows/win32/printdocs/job-info-2)

## P05-E source implementation (2026-12-22)

The Windows driver/GDI path is now authored in source behind the injectable
`IWindowsPrintApi`/`IWindowsPrintJobSession` boundary: `RL.PrinterProfile.pas`,
`RL.PrinterPlatform.pas`, `RL.PrinterFailure.pas`, `RL.PrinterGeometry.pas`,
`RL.PrinterSubmission.pas`, `RL.PrinterSpool.pas`,
`src/infrastructure/RL.WindowsPrintBackend.pas` and
`src/infrastructure/RL.WindowsPrintApi.pas`. It reuses `IPrinterBackend` and
immutable proof contracts, uses private per-job DEVMODE, one-for-one geometry
with single-offset anchoring and blank-margin-only clip, an explicit spool
boundary state machine, read-only spool observation and best-effort verified
cancellation. The real adapter and fake API are not activated by production:
`RadhePrintAgent.dpr` still passes nil backend (`BackendUnavailable`), and the
backend gate defaults to `QualificationRequired`. 109 new authored tests bring
total to 589 (532 unit/57 integration), zero executed. Optional TSPL/RAW
remains deferred and is rejected by the qualification gate. See
[P05E architecture](P05E-windows-backend-architecture.md),
[DEVMODE contract](P05E-devmode-contract.md),
[geometry](P05E-physical-geometry.md), [submission lifecycle](P05E-submission-lifecycle.md),
[spool observation](P05E-spool-observation.md) and
[exit review](P05E-exit-review.md).

## Optional RAW path

Retain an adapter extension point. TSPL/TSPL2 requires its own approved model and firmware, verified transfer path and separate test evidence after Windows qualification. The future adapter would convert stored bitmap pixels into a bounded protocol raster and verify polarity, row stride, trailing bits, origin, media and one-copy semantics against the exact vendor documentation and measured stock. Submit one framed job with the RAW spooler, check actual byte counts and treat an uncertain or partial transfer as UNKNOWN. Exclude free-form protocol input, calibration and printer configuration writes. Neither a RAW implementation nor device commands are part of this plan. [Microsoft RAW write behavior](https://learn.microsoft.com/en-us/windows/win32/printdocs/writeprinter)

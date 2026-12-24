# P05-E document submission lifecycle

Date: 2026-12-22. Source-only; no spool submission executed.

## State machine

`RL.PrinterSubmission.pas` defines `TWindowsDocumentStateMachine` with explicit
stages:

`CREATED` -> `PREFLIGHT_VALIDATED` -> `DEVMODE_PREPARED` ->
`DEVICE_CONTEXT_OPENED` -> `GEOMETRY_VALIDATED` -> `START_DOC_REQUESTED` ->
`DOCUMENT_STARTED` -> `PAGE_STARTED` -> `BITMAP_DRAWN` -> `PAGE_ENDED` ->
`END_DOC_REQUESTED` -> `DOCUMENT_ENDED` -> `ACCEPTED`.

Terminal failure stages are `REJECTED_BEFORE_ACCEPTANCE` and `INDETERMINATE`.
Out-of-order transitions raise `EPrinterSubmissionStateError`; terminal states
are final. `START_DOC_REQUESTED` marks the spool boundary crossed immediately
before the first spool-producing `StartDocument` call.

## Backend sequence

1. `ValidatePrintSubmissionRequest` checks identity, correlation tag, proof
   checksum and canonical bitmap before any Windows API call. Invalid requests
   raise `EPrintBackendError` with zero API calls.
2. Qualification, queue discovery/status, capabilities, DEVMODE validation and
   geometry/ink planning complete before `OpenJob`. Any failure here returns a
   safe `pssRejectedBeforeAcceptance` receipt with no job open.
3. Open an isolated job session/DC. Failure is a safe preflight rejection.
4. Advance to `START_DOC_REQUESTED` and call `StartDocument(tag)`. A failed call
   or missing positive spool job ID is `pssUnknown`/indeterminate because a
   spool side effect cannot be excluded.
5. On `StartDocument` success retain the Windows job ID; run `StartPage`,
   `DrawBitmap` (one page, immutable proof, 1:1 clipped source), `EndPage` and
   `EndDocument`. Any failure after the boundary is indeterminate, preserves the
   returned job ID where known, and performs best-effort `AbortDocument`.
6. Only a fully completed sequence returns `pssAccepted` with
   `AcceptedExternally = True`, `CallOccurred = True`, retained job ID, proof
   byte count, UTC timestamp, correlation tag, queue name and a detail explicitly
   stating physical output remains separate.

One Windows job contains one page for one expanded copy; callers/P05-D expand
copy identity and attempt correlation. Document name is the bounded safe
correlation tag; no customer data is placed in the spool document name.

## Receipt classification

`SubmissionStateForFailure` maps safe failures before the spool boundary to
`pssRejectedBeforeAcceptance`; boundary-crossed/uncertain failures map to
`pssUnknown`. `SubmissionIsSafeFailure`, `SubmissionMayHaveExternalOutput` and
`SubmissionIsAccepted` (P05-C) remain authoritative. Cancellation of a spool job
never rewrites an accepted receipt or establishes physical outcome.

## Resource cleanup

The job session is an interface owned only for the call. The `finally` block
always calls `AbortDocument` for any non-accepted stage (best effort, exceptions
suppressed), releases the session and lets the real session delete its DC /
abort defensively. There are no backend worker threads, sleeps or retries; the
existing P05-D worker coordinates claim/arm/finish around this synchronous
`Submit` call.

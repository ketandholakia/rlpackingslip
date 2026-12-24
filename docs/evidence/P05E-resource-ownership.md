# P05-E resource ownership and exception safety

Date: 2026-12-22. Source-only; exception paths are authored and unexecuted.

## No shared/global resources

- No global mutable printer state, no VCL global `Printer`, no static DC/printer
  handles, no module-level caches and no background thread in the backend.
- `TWindowsPrintBackend` owns only its profile value, options value and injected
  interface references (`IWindowsPrintApi`, `IPrinterClock`); every submission
  uses local state and a fresh isolated job session.
- Real Windows API access is confined to `TWin32PrintApi`; the backend sees only
  the injectable `IWindowsPrintApi`/`IWindowsPrintJobSession` interfaces.

## Real adapter ownership

`TWin32PrintApi` opens and closes printer handles in tight scopes:

- `EnumerateQueues` uses bounded `TBytes` buffer with `GetMem`-free dynamic
  storage and no persisted handles.
- `QueryCapabilities` closes `CreateDCW` DC and `OpenPrinterW` handle in nested
  `finally` blocks, including on error exits.
- `BuildDevMode` allocates two raw DEVMODE buffers with `GetMem`, closes any
  temporary validation DC, frees both buffers and closes the printer handle in
  `finally`; managed `Data: TBytes` is the only value returned.
- `OpenJob` copies DEVMODE bytes to a temporary buffer for `CreateDCW`, frees
  it inside `finally`, closes the printer handle in the outer `finally`, and
  transfers the HDC to `TWinPrintJobSession` only on success.
- `TWinPrintJobSession` owns its HDC. It aborts an active un-ended document in
  `AbortDocument` and defensively in its destructor, then calls `DeleteDC`.
  `EndDocument` marks the document ended only after `EndDoc` succeeds; repeated
  abort is guarded.
- `QueryJobs` and `CancelJob` open/close handles in `finally`; cancel verifies
  job ID and exact document tag before `SetJobW`.

## Backend exception safety

- Request validation raises before API use; no handle exists yet.
- Each API call in `Submit` is wrapped so exceptions become classified failures
  at the current stage. Pre-boundary exceptions return safe rejection; post-
  boundary exceptions return unknown with retained job ID if already returned.
- The `finally` block around the submission always aborts a non-accepted
  session best-effort (cleanup exceptions suppressed), releases the session
  interface and frees the state machine.
- If `OpenJob` throws or returns nil/failure, no session is retained and no
  abort is called. If `StartDocument` fails before establishing a document, the
  session is still released cleanly.
- Observation/cancellation catch API exceptions and return classified
  inconclusive/best-effort results; no silent retry or failover occurs.
- P05-D worker shutdown remains cooperative/join-based outside this synchronous
  backend; P05-E adds no new worker thread or `Sleep` loop.

## Deterministic ownership evidence

The qualification fake tracks active sessions, destroyed sessions and unsafe
session closes (a started document ending without `EndDocument`/`AbortDocument`).
Authored tests cover successful, sequential, zero-job-ID, start/page/draw/end
failures, boundary exceptions, OpenJob exception and cancel exception paths,
asserting active session count returns to zero and unsafe closes remain zero
where cleanup is expected. All such tests are authored only and unexecuted.

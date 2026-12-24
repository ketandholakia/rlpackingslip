# P05-F-R2 Print Center operational-status UI integration

Date: 2026-12-22. Files:
`src/presentation/RL.PrintCenterForm.pas`,
`src/application/RL.PrintStatusController.pas`,
`src/application/RL.PrintReadiness.pas`,
`src/infrastructure/RL.FireDACPrintOperationalStatus.pas`,
`src/app/RadheLabels.dpr`.

## Compact operational status section

The Print Center form creates a code-created, DPI-scaled `StatusPanel` at the
top of the Print Center tab (no DFM/layout designer). It contains readable
text labels rather than color-only indication:

- Header: informational preflight statement that database submission checks
  remain authoritative.
- `StatusDatabaseLabel`: CONNECTED/UNAVAILABLE/UNKNOWN plus DB server UTC time.
- `StatusAgentLabel`: agent state and authorization flag.
- `StatusHeartbeatLabel`: heartbeat state plus age/timeout where known.
- `StatusQueueLabel`: queue state, hold category and recovery flag.
- `StatusBindingLabel`: approved/missing/revoked/stale/mismatched state with
  safe queue/profile metadata.
- `StatusProfileStockLabel` and `StatusBackendPrinterLabel`: separated profile,
  stock and backend/printer states, explicitly noting process-only/unknown and
  that heartbeat is not printer readiness.
- `StatusOverallLabel` and `StatusBlockingLabel`: preflight blocked/satisfied
  wording and primary blocker code/message (never a production-ready claim).
- `StatusLastRefreshLabel` and `StatusStaleLabel`: last DB-server observation,
  outcome, failure count/safe detail and explicit `STALE - refresh required` or
  fresh text.
- `StatusRefreshButton` (`&Refresh status`) manual refresh.
- `StatusDetailsButton` (`Show/Hide diagnostics`) expands/collapses a read-only
  scrollable `StatusDetailsMemo`; panel height changes with DPI scaling.
- Toolbar `AgentLabel`, `QueueStatusLabel` and `PrinterLabel` also reflect the
  latest safe state when the status controller is configured.

Diagnostics include bounded safe booleans/states, server reason/safe detail,
heartbeat timestamps/age, restore presence/valid/match booleans, binding
approval metadata, process-only qualification flags and all blocker
codes/messages. They exclude fence tokens, passwords/credentials, session IDs,
restore epoch values, raw binding hashes, profile JSON and raw exceptions.

## Async refresh, staleness and shutdown

- Production composition creates an independent
  `CreateFireDACPrintOperationalStatusReader` and injects a
  `TPrintStatusController` via the new three-argument `Configure` overload.
  The existing two-argument overload remains available for compatibility and
  displays explicit unavailable state when no status reader is configured.
- `RequestStatusRefresh` starts `pcakStatus` through the existing single-worker
  `RunAsync` helper. `FStatusController.RefreshStatus` executes on the worker
  thread only; the VCL thread performs no FireDAC/database work.
- The status reader opens read-only, independent worker connections through
  its own verified FireDAC factory, uses a parameterized select of
  `RL_PRINT_OPERATIONAL_STATUS_V1`, and rolls back every transaction.
- `TPrintStatusController.BeginRequest` returns a generation token.
  `CancelRequests`, `ApplyAuthorization`, `ApplyLocalBindingChange`, refresh
  start/session invalidation and close increment it. `RefreshStatus` and the
  success callback reject stale tokens; late results do not update status.
- `FStatusTimer` (started after configuration at a short initial delay, then
  base 5000 ms poll) calls `SuggestedPollIntervalMs`; consecutive failures back
  off 5s, 10s, 20s, 40s, up to 60s cap, and success resets to 5s. While another
  worker/timer operation is active the poll retries at a bounded delay instead
  of overlapping workers.
- `FStatusController.CancelRequests` and timer disable occur on close/cancel;
  destructor waits for the worker, frees the status controller, and releases
  the controller/timer resources. Closing refuses to destroy while a worker is
  in flight and settles safely.
- Status refresh updates only status labels/memo/toolbar text and control
  enabled states; it does not alter dispatch/product/box/queue selections or
  binding combo selection.

## Keyboard, DPI, theme and layout

- Uses existing `DpiValue`/`CurrentPPI`, `Scaled := True`, fixed constraints and
  anchors; no custom colors/fonts are required for status meaning (textual
  states are always present; VCL theme defaults remain).
- Manual refresh and diagnostics buttons have keyboard accelerators; details
  memo is read-only and scrollable with word wrap.
- Panel expansion changes its height and lets the docked main area resize;
  existing splitter/grids/preview are untouched.
- Diagnostics expansion preserves the operator's current selection and focus
  target (button remains clicked control).

## Production safety

`RadheLabels.dpr` passes `Auth`, `DefaultPrintCenterProductionPolicy` (all
false) and `Profile.RestoreEpoch` to the status controller, but leaves the
production submission policy disabled and default binding unavailable. The
status panel is informational only; `TPrintCenterConfirmForm` confirmation and
existing submission/agent procedures remain authoritative and unchanged.

Static qualification is recorded in
[test matrix](P05F-R2-test-matrix.md) and
[exit review](P05F-R2-exit-review.md); actual Delphi/VCL visual/DPI/theme
runtime acceptance remains deferred.

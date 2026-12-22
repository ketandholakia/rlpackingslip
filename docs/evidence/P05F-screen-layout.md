# P05-F Print Center screen layout

Date: 2026-12-22. Source-only design; no visual runtime acceptance. See
[wireframe](P05F-wireframe.html).

## Target and style

Radhe Labels Print Center is an original code-created VCL form using the
existing VCL/default theme, standard typography, `CurrentPPI`/`MulDiv` DPI
scaling, `Scaled := True`, anchors, alignment and layout constraints. Target
sizes: 1280 x 720, 1366 x 768, 1920 x 1080 at 100%, 125%, 150% and 200% Windows
scaling. Default window is 1360 x 840 DIP-capped by monitor work area; minimum
is 1040 x 660 DIP. No paid third-party controls or copied printer-vendor UI.

## Top toolbar

- Print Center title.
- Refresh status action.
- Agent connection status: honestly `Unavailable (no fabricated online
  status)` when protected reader does not expose heartbeat.
- Printer qualification/binding status: configured queue/profile/revision when
  an approved binding is supplied; otherwise `Unavailable (protected reader
  gap)`.
- Queue/backend status: explicit `BackendUnavailable / QualificationRequired`
  production-disabled explanation; never a fabricated Ready/Online indicator.
- Global status/validation line.

## Print Center tab

### Dispatch lookup and section

- Filters: dispatch number, customer, PO number, product, dispatch date range
  (`yyyy-mm-dd`), lifecycle status (`Eligible issued (default)`, Draft, Issued,
  Closed, Cancelled), explicit authorized historical inspection checkbox.
- Search dispatches / Historical page / Load selected actions; bounded
  `TListView` result page (dispatch, customer, PO, date, state, revision).
- Dispatch header shows dispatch number, state, revision, frozen customer, PO,
  delivery address and queue after loading an issued catalog.
- Dispatch-number filtering is explicitly labelled as client-side filtering of
  the bounded protected page because `RL_SEARCH_DISPATCHES` has no number
  parameter.
- Historical inspection is separate from print eligibility; superseded/closed/
  cancelled labels cannot be selected for print submission.

### Main content

- Left panel (resizable by vertical splitter):
  - Product selection grid: selection indicator (`[ ]`, `[x]`, `[-] partial`),
    product ID/code label, product/label name, total quantity, box count,
    selected box count. Space/click toggles product selection.
  - Box grid below horizontal splitter: selection indicator, box number/total,
    quantity, packing details, existing print/history status and label/product
    with item identity. Space/click toggles individual box.
- Right panel:
  - Preview toolbar: First, Previous, Next, Last, direct box number Go, Fit,
    Zoom out/in.
  - Scrollable `TImage` preview with centered fit/aspect and zoom only display
    scale (never changes proof geometry). Status/position line shows label,
    box, total and navigation count.
  - Stock qualification line shows dimensions, profile/revision, qualified flag,
    preview kind and printable flag; explicit proof errors are displayed.
- Splitters keep grids and preview resizable; tabs/sections do not lose
  controller selection.

### Bottom summary and actions

- Selected products, selected boxes, copies per label, total physical labels,
  queue, profile/revision and stock dimensions.
- Warnings/qualification/gate messages (lowercase inline; multi-line status).
- Copies field (1-100) with Set copies and explicit Confirm copies action;
  additional copies require confirmation.
- Print Selected action opens a deliberate confirmation dialog; it is never a
  default Enter target and repeated clicks are guarded. The dialog shows
  dispatch, customer, PO, selected products, box scope, total physical labels,
  copies, printer/profile, stock, original print history and reprint warnings,
  plus Confirm/Cancel actions. Confirm is disabled with reason when the
  production/qualification gate or requirements are not satisfied.

## Queue & Recovery tab

- Filter row: known job ID, dispatch number, customer, status, bounded history
  checkbox, Refresh queue and Lookup known job.
- Explicit contract-gap banner explains that no protected operator/supervisor
  job-index procedure exists; the queue grid supports full row rendering from a
  future qualified reader but production list returns `CONTRACT_GAP` with no
  fabricated rows.
- Queue grid columns: job, dispatch, customer, operator, requested UTC, labels,
  copies, submitted, pending, unknown, status, recovery indicator.
- Attempt detail grid for a known job ID (via existing protected
  `RL_PRINT_STATUS`): attempt, job, label, copy, outcome, disposition, mapped
  status, reason/evidence availability (unavailable reason reported honestly).
- Recovery panel: replacement category (`DAMAGED_LABEL`/`MISSING_LABEL`),
  bounded reason, bounded evidence, prior attempt ID, reconcile decision
  (`NO_REPRINT`/`REPLACE`), journal action (`resolve verified receipt/absent`),
  and action buttons: Cancel remaining (supervisor), Reconcile UNKNOWN
  (supervisor), Confirm physical, Void waste, Resolve journal (supervisor),
  Prepare replacement (supervisor), Submit prepared (explicit confirmation).
- Role-unauthorized actions are disabled and service/DB authorization remains
  authoritative; no force-reset/generic replay action exists.

## Keyboard, empty and error states

- Visible labels/label focus links for major fields; Tab traversal; Space
  toggles selected product/box row; Escape requests cancellation of an active
  worker without force-terminating I/O.
- Empty states: no dispatch selected, no issued catalog rows (draft/not
  issued), no boxes selected, queue list contract gap, no known-job attempts.
- Error states distinguish missing bitmap, invalid checksum, corrupted proof,
  unsupported profile, missing stock dimensions, unqualified printer profile,
  superseded dispatch, stale/cancelled worker result and production gate
  disabled.

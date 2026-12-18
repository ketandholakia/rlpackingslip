# P00-R4 Physical Printer Qualification Plan — TSC TTP-384MT

- Date: 2026-12-17
- Phase: P00-R2/R4 planning only.
- Restrictions observed: **no print job, self-test print, calibration, firmware/driver install, printer setting change or system default change was performed.** This plan is for operator-executed manual qualification with separate explicit approval for any physical printing.

## 1. Current read-only printer status on `RL1` (R2 confirmation)

| Item | Observed |
|---|---|
| Installed queues | `Microsoft Print to PDF` (Local, `PORTPROMPT:`, Normal); `\\radhe1-pc\HP LaserJet Professional P1108 (Copy 1)` (Connection, `USB002`, `ServerOffline`) |
| TSC printer / queue / driver / USB port | **None found** on `RL1` |
| Spooler | Running; no print jobs |
| Hardware calibration / print jobs / settings changes in R2 | None |

The prior detailed read-only inventory remains in `docs/evidence/P00-printer-feasibility.md`. Actual model/firmware/driver/stock/printable region are **unverified**; qualification is **BLOCKED/PENDING hardware**.

## 2. Manual operator procedure

All steps are performed by the operator on the designated print host unless noted. Stop at any failed check and record the blocker; never silently shrink/scale or modify a live printer configuration without approval.

### PR-01 — Verify actual printer model and identity
1. Inspect the physical printer nameplate/label: manufacturer, exact model (`TTP-384MT` expected; user reported "TSC 384MT" — verify), serial number, manufacture date, hardware revision.
2. Photograph nameplate and front/rear; record in qualification evidence outside repo (no customer data).
3. With separate explicit operator approval only, print the printer self-test/configuration label to capture firmware version, model, resolution, speed, media settings and installed options; record photo/data. Without approval, query vendor driver/device properties read-only and record "firmware not verified".
4. Confirm whether the model is TTP-384MT (3-inch/300 dpi class, nominal max print width 8.64 in ≈219.5 mm, nominal max speed 4 ips per TSC product guide) or a different TTP/TSC model; do not assume model from user description.
5. Record operator/date/model/firmware/revision. Update `printer-profile` metadata later in P04/P05; R2 does not publish a production profile.

### PR-02 — Identify USB-connected computer and port
1. Identify the designated USB print host computer name, user/session, OS/build, physical location and operator owner.
2. Connect/trace the printer USB cable to that computer; record USB port (`USB001`/`USB002`/etc.) and whether directly attached or through approved powered hub.
3. Confirm no other computer shares/owns the printer for Radhe jobs; record that LAN clients will never print directly.
4. Record printer/queue visibility in `Get-Printer` and PnP USB device instance; keep read-only evidence.

### PR-03 — Identify installed Windows printer driver and queue
1. Operator manually installs/selects the vendor-supported Windows USB driver for the exact model/OS architecture if not already installed (no automated installation, no default change unless approved).
2. Record exact queue name (case/spacing), driver name, driver provider, driver version/date, INF/source package, port name, print processor, datatype, shared/not-shared state, spooler status.
3. Verify the queue is local USB, not a shared remote queue/PDF/virtual queue; verify spooler service state.
4. Record driver settings/DEVMODE snapshot read-only; do not alter unrelated queues or system default unless operator approves and records it.

### PR-04 — Confirm resolution and dot pitch
1. Inspect vendor driver/documentation and printer self-test/config for actual head resolution. Nominal is 300 dpi / 12 dots/mm nominal per TSC guide, but do not assume generic conversion equals actual dot pitch.
2. Read driver-reported `LOGPIXELSX` / `LOGPIXELSY` for the selected queue/stock and `DEVMODE` fields; record both axes. Inspect `DeviceCapabilities` resolution list and selected `DEVMODE` resolution.
3. Compute/reconcile dots per mm per axis: 300 dpi = 11.811 dots/mm mathematically vs nominal 12 dots/mm; driver may report rounded values. Record exact qualified `dotsPerMmX`, `dotsPerMmY` and proof-rounding policy; never hardcode 12 from fixture.
4. Note firmware/head/DPI revision in qualification evidence; requalify if driver/media/firmware/critical rendering settings change.

### PR-05 — Measure label width, height, gap/backing and media type
Use a caliper/ruler with known resolution; measure and record method, units (mm), orientation and operator:
1. **Label width across print head** (cross-feed, left-to-right across head): measure 3 labels and average; record min/max and resolution.
2. **Label height along feed** (feed direction): measure 3 labels and average.
3. **Gap between labels** (or black-mark position/size/distance if mark media): measure gap height and verify sensor type; record continuous if continuous media.
4. **Backing/liner width** and total web width; note die-cut corner radius/shape if relevant.
5. **Media type**: thermal transfer (ribbon required) vs direct thermal; record ribbon/media part number, width, roll core, labels-per-roll, winding/feed direction (top-first/bottom-first) and roll-on-device orientation.
6. **Label stock count/lot**: record sample/roll identifier and date; compare against actual production stock to be used. Do not use synthetic 150×100 mm fixture or artwork pixel ratio as physical dimensions.
7. Record measurement table (fill in later):

| Measurement | Value (mm) / type | Method/instrument | Min–Max (3 readings) | Operator |
|---|---|---|---|---|
| Width across head | | | | |
| Height along feed | | | | |
| Gap / mark | | | | |
| Backing width | | | | |
| Web/roll total width | | | | |
| Thermal mode | transfer / direct | | | |
| Orientation/feed direction | | | | |

### PR-06 — Determine print direction, orientation and thermal mode settings
1. Determine feed direction relative to label artwork (top/bottom, landscape/portrait, 0/90/180/270 orientation mapping).
2. Confirm driver/queue thermal mode setting matches media (transfer/direct), print speed/density/heat settings, and media sensor mode (gap/black-mark/continuous).
3. Confirm `dmOrientation`, `dmPaperWidth`, `dmPaperLength`, `dmCopies` semantics in driver DEVMODE; plan to force copies=1 per app submission (copies expanded in app; P05).
4. Record orientation mapping and thermal settings in `printer-profile`/`fixed-template` qualification notes; do not calibrate printer automatically.

### PR-07 — Define printable region and custom stock
1. In vendor driver, read/record `DEVMODE` physical width/height, printable area, offsets (`PHYSICALOFFSETX/Y` or driver-reported non-printable margins), and `DeviceCapabilities` paper sizes/printable bounds after selecting stock.
2. Create/select a named custom stock matching measured width/height/gap; save and reopen to confirm round-trip exact dimensions/gap/orientation without automatic scaling/fit-to-page and without changing system default (unless approved/recorded).
3. Verify printable width/height contains full template content region and minimum font dimensions; if stock width exceeds verified printable bounds, **BLOCK**; never silently shrink/scale/rotate to fit.
4. Record qualified printable bounds in micrometers/dots and offsets for `printer-profile` revision; mark profile `qualified=false` until physical proof passes; operator approves profile revision.

### PR-08 — Measurement and alignment test cases (physical printing requires separate explicit approval)

Use synthetic test-only data; do not print live customer labels unless operator specifically approves. All measurements recorded with units, instrument, operator, date, profile revision and printer serial/firmware.

| Test ID | Test case | Method / expected |
|---|---|---|
| PR-T01 | Model/firmware/nameplate verification | Record exact model, serial, firmware, driver version/port; matches approved profile; no print needed for nameplate |
| PR-T02 | Stock measurement + custom stock round-trip | Measurements repeatable; saved custom stock reopens with same width/height/gap/orientation; no auto scaling |
| PR-T03 | Single alignment/fiducial label | Approved print: outer border, corner fiducials at known coordinates, 50 mm ruler each axis (or smaller fitting stock), reference text/lines/logo; measure absolute fiducial error in X/Y at all corners/edges; no clipping/cropping; verify no unintended scaling/rotation |
| PR-T04 | Fixed template content proof | All slots present and legible: company name/location/logo; customer; delivery multiline; product/label name; quantity; packing text including mixed roll example; dispatch date dd/MM/yyyy; large BOX # current/total with min 2 digits; PO No./PO date. Compare physical print to supplied artwork reference (layout only; sample text not source data) and operator-approved clean logo/fonts. |
| PR-T05 | Long text / overflow/wrap proof | Long customer/address/product/packing fitting region down to approved minimum; overflow must block issue/preview warning and never silently clip/truncate; verify missing glyph/font behavior |
| PR-T06 | Orientation / thermal / media sensor check | Correct feed direction, orientation 0/90/180/270 mapping, gap/mark detection, transfer/direct mode, no scaling; verify print is upright/readable |
| PR-T07 | Three distinct serial labels | Three different synthetic box labels (e.g., box 1/3, 2/3, 3/3 or distinct box numbers/content) printed in sequence; verify order/content/BOX numbering/copies exactly one each; no duplicate/missing |
| PR-T08 | Fault/pause/out-of-paper/restore (approved safe procedure) | Operator pauses/opens cover/removes media/restores per vendor safe procedure; record physical outcome vs Windows spooler state separately; verify no automatic blind retry/ambiguous resubmission; confirm recovery procedure documented |
| PR-T09 | Reprint/historical fidelity | Reprint same immutable snapshot/profile revision; compare physical output/layout; if target profile/driver/DPI changed, record disclosure/re-qualification requirement |
| PR-T10 | Optional TSPL RAW secondary (not initial acceptance) | Only after Windows driver path passes and separate written approval; validate exact firmware command set, bit polarity/stride/row width, media framing on synthetic proof; no calibration/config writes |

### Acceptance criteria (operator-approved)
- Actual printer model/identity/firmware verified by nameplate (+ self-test only if approved), recorded; driver/queue/USB port/provider/version recorded.
- Stock width/height/gap/backing/thermal mode/feed orientation measured with method and repeatable readings; custom stock round-trips without scaling.
- Resolution/dot pitch/printable region/offsets recorded per axis; template validated within printable bounds at approved minimum sizes; no clipping/silent shrink.
- PR-T03 fiducial measurement: **proposed acceptance ≤0.5 mm absolute error** at each fiducial with no clipping, no distortion, correct orientation; operator must explicitly approve final tolerance after measuring.
- All required fields visible/legible per PR-T04/PR-T05; logo crisp; clean logo/fonts approved; mixed packing text supported.
- PR-T07 three serial labels correct (content/order/one label per distinct box); copies expanded in app with driver copies=1 confirmed.
- PR-T08 fault/pause/out-of-paper behavior documented physically vs spooler; ambiguous outcomes never auto-retried; operator resolution documented.
- PR-T09 historical reprint unchanged on qualified profile or disclosed/re-qualified if different profile.
- Signed qualification record: date, operator, printer serial/firmware, driver/queue/port, stock/lot, measurements, proof results, approved tolerance, profile/template revision; requalification required on driver/queue/media/firmware/critical settings change.

## 3. Stop/block conditions
- Printer absent/unreachable or non-USB/queue incorrect; model does not match expected or firmware unsupported.
- Stock width exceeds verified printable bounds or custom stock scales automatically.
- Any required field clipped/missing/illegible, wrong orientation, wrong BOX numbering, or fiducial error exceeds operator-approved tolerance.
- Any unapproved print/calibration/default change; any physical fault/outcome uncertain and not recorded.
- Any attempt to use TSPL before Windows path qualified/approved.

## 4. Status

**Physical printer qualification: BLOCKED/PENDING — operator hardware measurement and approval required.** No TSC printer/hardware/driver/stock is present on `RL1`; no print job, self-test, calibration or settings change was performed in R2. Mock/simulated results do not substitute for physical acceptance.

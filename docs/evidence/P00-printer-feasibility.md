# P00 Thermal Printer Feasibility

- Date: 2026-12-17
- Scope: read-only inspection of installed Windows printers and assessment of Windows driver vs direct TSPL/TSPL2 through the Windows spooler.
- Restrictions observed: **no print job was sent, no printer setting was changed, no calibration was run, no firmware/driver was installed, and no system default was modified.**
- Target from specification: TSC TTP-384MT (user reports "TSC 384MT"), USB-connected to a designated print host; actual model/stock not yet verified.

## 1. Read-only printer inventory on host `RL1`

### Queues

Command: `Get-Printer` (read-only)

```text
Name                                                DriverName                             PortName    Shared Published PrinterStatus       Type
----                                                ----------                             --------    ------ --------- -------------       ----
Microsoft Print to PDF                              Microsoft Print To PDF                 PORTPROMPT: False  False     Normal              Local
\\radhe1-pc\HP LaserJet Professional P1108 (Copy 1) HP LaserJet Professional P1108       USB002      True   False     ServerOffline       Connection
```

### Drivers

Command: `Get-PrinterDriver` (read-only)

```text
Name                                                    Manufacturer  DriverVersion      PrinterEnvironment
----                                                    ------------  -------------      ------------------
Universal Print Class Driver                            Microsoft     2814751477605871   Windows x64
Microsoft Virtual Print Class Driver                    Microsoft     2814751477605871   Windows x64
Microsoft Print To PDF                                  Microsoft     2814751477600644   Windows x64
Microsoft IPP Class Driver                              Microsoft     2814751477605871   Windows x64
Remote Desktop Easy Print                               Microsoft     2814751477605438   Windows x64
Microsoft enhanced Point and Print compatibility driver Microsoft     2814751477605871   Windows x64
HP LaserJet Professional P1108                          HP            1407374883654064   Windows x64
Microsoft enhanced Point and Print compatibility driver Microsoft     2814751477605871   Windows NT x86
```

No TSC/TTP driver is installed. No driver registry entry matches `TSC`, `TTP` or `384`.

### Ports and devices

Command: `Get-PrinterPort` (read-only) — only `COM1:`–`COM4:`, `FILE:`, `LPT1:`–`LPT3:`, `PORTPROMPT:`. **No local USB printer port exists on `RL1`.** The HP queue's `USB002` is a remote/shared queue connection, not a local TSC USB queue.

PnP / registry inspection:
- `Get-PnpDevice -Class Printer` returned no printer-class devices on `RL1`.
- `Win32_PnPEntity` USB devices were host controllers, hubs, card reader, composite/HID devices; no TSC/TTP/384 device.
- `Win32_Printer` default: `\\radhe1-pc\HP LaserJet Professional P1108 (Copy 1)`, `Default=True`, status `ServerOffline`, driver `HP LaserJet Professional P1108`.
- Print queue registry (`HKLM\SYSTEM\CurrentControlSet\Control\Print\Printers`) contains only `Microsoft Print to PDF`.
- Spooler service is Running/Automatic; `C:\Windows\System32\spool\PRINTERS` contains 0 files.

### Configuration observed for present queues

| Queue | Configuration (read-only) |
|---|---|
| Microsoft Print to PDF | Letter, 600×600, Color=True, OneSided, Collate=True |
| `\\radhe1-pc\HP LaserJet Professional P1108 (Copy 1)` | Port `USB002`, shared, status `ServerOffline`, PaperSize A4 210×297 mm, Color=1 (monochrome), Orientation=1 |

These queues are unrelated to TSC packing-slip printing and must not be used as a production print target.

## 2. TSC printer inventory status

| Requested item | Observed status on `RL1` |
|---|---|
| Printer name | **Unknown / not installed on this host** |
| Actual model | **Not verified**; user reports "TSC 384MT"; specification says likely `TTP-384MT`; nameplate photo/self-test required |
| Firmware version | Not available |
| Driver name and version | **None installed** (no TSC driver in driver list/registry) |
| USB port | **None present**; no local USB printer port/device |
| Supported resolutions | **Not available**; cannot query absent hardware. Datasheet nominal 300 dpi / 12 dots/mm is not a substitute for actual driver `LOGPIXELSX/Y` or measured dot pitch |
| Paper sizes / forms | **Not available** for TSC; custom stock dimensions not yet measured |
| Printable area / bounds | **Not available**; driver DEVMODE/DeviceCapabilities must be inspected after actual driver/queue and paper size exist |
| Printer capabilities | **Not available**; cannot be claimed |
| Current printer configuration | **Not available** for TSC; no hardware present |
| Physical print proof | **Not performed** (no hardware, no operator approval) |

The remote shared queue name includes `radhe1-pc`, while this host is `RL1`. The operator must identify which computer is the designated USB print host and connect/install the TSC printer there. No printer was installed or connected during P00.

## 3. Backend investigation: Windows driver vs direct TSPL/TSPL2

### Option A — Windows printer driver backend (recommended primary, conditional on qualification)

How it works: the designated USB host has a vendor-supported Windows USB printer queue for the TSC model. The print agent renders the label per the fixed template/profile to the exact target media geometry, creates a per-job `DEVMODE` for the selected queue/stock (copies=1, no fit-to-page/scaling), and submits through the Windows spooler (`StartDoc`/`StartPage`/drawing/`EndPage`/`EndDoc` or `TPrinter`/Win32 print APIs) using a unique correlation document name. Possibilities for rendering include native GDI drawing or a 1bpp bitmap at exact dot size; either requires qualification of font rasterization, logo, offsets, printable origin and paper size round-trip.

Advantages:
- Uses vendor driver's USB transport, media/gap handling, thermal transfer settings and Windows spooler lifecycle.
- Aligns with specification `10-print.md`: default Windows queue via vendor driver; USB handled by Windows queue, not assumed COM/filesystem.
- Easier operator setup using vendor-supported driver/custom stock; no custom firmware protocol maintenance.
- Spooler errors/status and Windows job IDs can be observed through documented APIs (though spool completion is **not** physical proof).

Risks/qualification requirements:
- Vendor driver must support the exact OS/architecture, custom media dimensions and no-scaling behavior; must verify `DEVMODE` fields, `DeviceCapabilities`, driver `LOGPIXELSX/Y`, printable origin/offsets and media round-trip.
- Driver may apply default scaling/rotation or substitute paper; must disable fit-to-page, set copies=1, verify paper size/orientation per job.
- Driver printing from a Windows service session 0 may fail or behave differently; must test approved agent mode (recommended interactive per-user auto-start agent, service only if proven).
- DPI: nominal 300 dpi is not necessarily 12.000 dots/mm or equal to driver-reported DPI; profile requires qualified per-axis dot pitch and measured offsets.
- Physical status (pause/out-of-paper) depends on driver/queue capability and must not be presumed from `EndDoc` success.

### Option B — Direct TSPL/TSPL2 through Windows spooler RAW (optional secondary, not primary)

How it works: agent opens the Windows queue and writes TSPL/TSPL2 command bytes via `OpenPrinter` / `StartDocPrinter` / `WritePrinter` / `EndDocPrinter`; label raster is monochrome bit-packed with model/firmware-specific commands or whole-scene raster. No driver rendering/scaling is involved.

Advantages:
- Potentially deterministic dot output independent of driver scaling; smaller command stream if supported.
- Direct control of media/gap and logotype if command set is validated.

Risks/qualification requirements:
- Must validate exact model/firmware command support against official TSPL/TSPL2 manual; no assumptions from generic TSC documentation.
- Bit polarity, row stride, width bytes, height dots, trailing bits, raster orientation, media calibration and binary framing must be verified by physical test; wrong commands can produce blank/waste or printer configuration changes.
- Driver still handles USB/spooler; short writes/partial acceptance can still create uncertain outcomes.
- Must avoid arbitrary command interpolation; whitelist only bounded validated fields or whole-scene raster; no firmware/config writes/calibration.
- Specification makes TSPL optional only after Windows path passes and separate approval; not a v1 blocker.

### Recommendation

- **Primary backend: `WINDOWS` (vendor Windows USB printer driver through the spooler)**, conditional on actual hardware/model/firmware/driver/stock qualification. Reason: lowest operational risk for USB transport, vendor media handling and spooler lifecycle, consistent with ADR-004 and `10-print.md`.
- **`TSPL` RAW backend: optional secondary only**, to be qualified separately in P05 after the Windows path meets physical acceptance. Do not implement or rely on TSPL in v1 without explicit approval.
- Neither backend is qualified by P00 evidence; hardware qualification remains a blocker.

## 4. Required physical/operator qualification steps (not performed)

1. Confirm the actual printer model/nameplate/serial/firmware (TTP-384MT vs "384MT") and take a photo/model record. Connect printer USB to the designated print host only.
2. Manually install the vendor-supported Windows USB driver/queue if not present (operator/IT action; no automated installation). Record queue name, driver name/version, USB port and firmware.
3. Measure label stock with ruler/caliper: width across feed, height along feed, gap/mark size, backing width, thermal mode (transfer/direct), orientation and roll-on-device details; record measurement method and date. The 150×100 mm / 12 dots/mm fixture values are synthetic examples only and must not be used as production settings.
4. In driver, create/select a named custom stock matching measured dimensions; verify it round-trips without automatic scaling or changing system defaults. Inspect `DEVMODE`, `DeviceCapabilities`, printable bounds, `LOGPIXELSX/Y`, physical offsets after selecting that stock.
5. Operator-approved single test label: corner fiducials, 50 mm ruler in each axis (or smaller fitting the stock), text, lines and logo; compare to reference and measure. Proposed acceptance ≤0.5 mm absolute fiducial error and no clipping; operator must approve tolerance after measurement.
6. Print 3 distinct serial labels, then test pause/out-of-paper/restore using safe operator procedure; record spool observations separately from physical observations.
7. Only after Windows path passes, evaluate direct TSPL as optional secondary with separate approval; never claim USB status unless observed.
8. If stock width exceeds verified printable bounds, block; never silently shrink. Qualification is invalidated if driver/queue, media, firmware or critical rendering settings change.

Manual install instructions are also in `docs/evidence/P00-operator-checklist.md`.

## 5. Printer feasibility verdict

| Item | Result |
|---|---|
| Read-only Windows printer inventory | Completed on `RL1` |
| TSC hardware/model/nameplate verified | **No — not present** |
| TSC Windows driver/queue/USB port present | **No — not installed** |
| Stock dimensions/gap/backing/thermal mode measured | **No — pending operator** |
| Driver capabilities/resolutions/printable bounds | **No — cannot query absent driver/hardware** |
| Windows driver print proof | **Not performed** |
| Direct TSPL proof | **Not performed** |
| Recommended primary backend | **WINDOWS driver through spooler, pending qualification**; TSPL optional secondary |
| Physical acceptance | **BLOCKED / HARDWARE QUALIFICATION PENDING** |

No physical printer acceptance can be claimed from P00 evidence. Mock/simulated or loopback results would not substitute for physical acceptance.

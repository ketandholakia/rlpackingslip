# P05-E private per-job DEVMODE contract

Date: 2026-12-22. Source-only; no Windows driver call executed.

## Contract

The Windows driver path must never use a shared or global printer configuration.
For every submission, `RL.WindowsPrintBackend` requests a private
`TPrinterDevMode` from the injected API for the approved profile, validates it,
and passes that exact private copy to `OpenJob`. No mutable global printer state
or VCL global `Printer` is used.

`TWin32PrintApi.BuildDevMode` performs, inside a fresh `OpenPrinterW`/
`ClosePrinter` pair:

1. Query the driver DEVMODE size with `DocumentPropertiesW(..., 0)`; reject
   non-positive or unbounded (> 65536 bytes) sizes.
2. Allocate two private buffers with `GetMem` and clear them; obtain the driver
   default DEVMODE into the input buffer (`DM_OUT_BUFFER`).
3. Modify only the per-job buffer: paper orientation, custom paper width/length
   from profile micrometres (`Um div 100` tenths of mm), scale 100, copies 1,
   monochrome color, simplex duplex; set corresponding `dmFields` bits.
4. Validate/normalize through the driver using
   `DocumentPropertiesW(DM_IN_BUFFER or DM_OUT_BUFFER)` into the output buffer.
5. Copy the effective output bytes (including driver extra data) into managed
   `Data: TBytes`; read effective paper size/orientation/copies/scale/color and
   create a temporary isolated DC from that output DEVMODE to read effective
   axis DPI; close DC and free both buffers in `finally`.
6. Return `Built`/`DriverValidated` only when all steps succeed; otherwise
   return an explicit error code/detail and no data is accepted.

## Effective settings validation

`DevModeMismatchReason` must return empty before a job can open:

| Check | Failure code |
|---|---|
| Built flag true | `NOT_BUILT` |
| Driver-validated flag true | `NOT_DRIVER_VALIDATED` |
| Data length at least 156 bytes and native error code zero | `DEVMODE_BUFFER_INVALID` |
| Effective paper width/height equal profile stock dimensions | `EFFECTIVE_PAPER_SIZE` |
| Profile orientation is a supported Windows mapping | `ORIENTATION_UNSUPPORTED` |
| Effective orientation equals profile orientation | `EFFECTIVE_ORIENTATION` |
| Effective copies equals 1 | `COPIES_NOT_ONE` |
| Effective scale equals 100 | `DRIVER_SCALING_ACTIVE` |
| Effective color is monochrome | `NOT_MONOCHROME` |
| Effective X/Y DPI equal validated device capabilities | `EFFECTIVE_DPI_MISMATCH` |

Windows DEVMODE only distinguishes portrait/landscape. P05-E maps profile
orientation 0 -> portrait and 90 -> landscape, and explicitly blocks 180/270 as
unsupported mapping rather than applying a silent rotation. Effective output
readback, not merely requested input, is authoritative. A driver that changes
the paper size, orientation, copies, scale, color or DPI is rejected before the
spool boundary.

## Isolation and evidence

- Each submission receives its own fresh DEVMODE; tests verify sequential
  submissions create isolated sessions and never leave an active session.
- In the real adapter, `OpenJob` copies `DevMode.Data` into a temporary buffer
  for `CreateDCW`, then frees the temporary buffer even on failure; the DC
  retains its own driver configuration.
- The driver name, port, version and effective capability/DEVMODE state are
  retained in capability evidence by the backend/caller; P05-E does not persist
  customer data or alter printer defaults/calibration.
- Physical validation of actual effective paper/orientation/scale is deferred to
  the separately approved hardware qualification plan.

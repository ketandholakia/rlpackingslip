# P05-E physical geometry and immutable bitmap mapping

Date: 2026-12-22. Source-only; no physical measurement or print executed.

## Immutable proof input

`RL.PrinterGeometry.pas` consumes the P04/P05 immutable monochrome BMP proof and
`TSlipGeometry` without regenerating the proof on the agent. `ValidateMonochromeProof`
is reused to enforce canonical format, dimensions, one-bit palette, physical
dot density and byte count. Profile geometry must match exactly:
stock dimensions, physical dots/mm, orientation, physical dot dimensions
(`RoundDots`), calibrated offsets and rotated logical/physical axis
relationships. Any mismatch is rejected before a Windows job is opened.

## Device mapping rules

`TPrinterDeviceCaps` must satisfy capability validation relative to the profile
and geometry. In addition, the effective device physical pixels must equal the
proof physical dot dimensions exactly (`PHYSICAL_SIZE_MISMATCH` otherwise).
There is no scaling, resampling or driver resizing: mapping is one device pixel
per proof dot.

The proof bitmap already includes orientation and calibrated offsets. Therefore
`PHYSICALOFFSETX/Y` are applied exactly once:

- proof origin relative to printable origin is `(-OffsetXPx, -OffsetYPx)`;
- the printable region in proof/physical coordinates is
  `[OffsetXPx, OffsetYPx, OffsetXPx + PrintableWidthPx, OffsetYPx + PrintableHeightPx)`;
- destination printable area origin is `(0, 0)`;
- source clip delivered to the device is
  `(OffsetXPx, OffsetYPx, PrintableWidthPx, PrintableHeightPx)`.

The plan never applies the offset a second time and never changes the bitmap
orientation. The real adapter converts the top-down source rectangle to the
bottom-up DIB y coordinate and calls `StretchDIBits` with equal source and
destination widths/heights, one scan line for one dot row, failing if not all
rows are copied.

## Ink-fit and blank-margin clipping

`MeasureProofInk` scans the canonical 1-bit BMP palette-zero (black) pixels and
returns the exact top-left physical bounding box. The planner allows clipping
only when all ink lies within the printable region:

- if black pixels fall outside the printable region:
  `INK_OUTSIDE_PRINTABLE_AREA` is rejected before opening a job;
- if ink fits and blank margin lies outside the printable region, the source
  clip trims only that proven blank margin;
- an all-white proof has no ink bounds and may be clipped to the printable
  region when the profile/bitmap formats are otherwise valid.

Checks run in order: profile validation, profile/geometry match, canonical proof
validation, capability match, DEVMODE match, exact physical size, printable
extents inside physical raster, then ink fit. Any failure is a safe preflight
rejection with no external job submission. No arbitrary crop, rotation, scale,
resampling or off-origin clipping is allowed.

# ADR-033: Turned-label geometry and driver page

Status: Accepted for source; physical output not yet tested.

## Context

The first supervised test (2026-12-27) used 100 x 150 mm stock turned 90
degrees and stopped with STOCK_GEOMETRY before anything was sent. Reading the
path showed four separate faults for turned labels:

1. Slip geometry stores width and height as the slip is read (150 x 100),
   the printer profile stores the stock as it lies (100 x 150), and they were
   compared directly.
2. The stored proof is already turned, but the private DEVMODE also asked the
   driver for landscape, which would turn it again.
3. Page extents were read from the queue's default page (205.7 x 152.4 mm on
   the test host), not from the per-job DEVMODE.
4. The TSC driver reports the 100 mm axis as 1182 dots and the proof is 1181,
   while the plan demanded equality.

## Decision

- `TSlipGeometry.WidthUm/HeightUm` mean the slip as read. Every comparison
  with printer stock goes through `StockSizeUm`.
- The driver page is always portrait. Profile orientation only controls how
  the proof raster is turned.
- Planning uses the page extents of the device context opened with the per-job
  DEVMODE (`CapsForJobPage`). Missing extents fail closed.
- A page 0 or 1 dot larger than the proof on each axis is accepted and the
  extra dot is not drawn. A smaller page, or 2 or more dots larger, is still
  refused. Pixels are never scaled.

## Consequences

Profile orientation support is unchanged (0 and 90). Tests use a fake printer
whose default page differs from the job page. A read-only driver query on the
test host returned a 1182 x 1772 portrait page, printable 1152 x 1772, offset
15, 0. Only a physical print can show that the output direction, position and
size are correct.

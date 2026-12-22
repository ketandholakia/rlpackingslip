# P05-E failure classification

Date: 2026-12-22. Source-only.

`RL.PrinterFailure.pas` defines stable failure stages,
`TPrinterFailureClass` values, sanitized bounded detail (300 characters, control
characters replaced), safe-before-acceptance flag, spool-boundary flag and
availability. Native error codes become `NATIVE_<code>`; no raw driver detail is
used as an unbounded message.

## Stages and spool boundary

Stages: `CONFIGURATION`, `DISCOVERY`, `QUEUE_STATUS`, `DEVMODE`,
`DEVICE_CONTEXT`, `GEOMETRY`, `BEFORE_START_DOC`, `START_DOC`, `START_PAGE`,
`DRAW_BITMAP`, `END_PAGE`, `END_DOC`, `OBSERVATION`, `CANCELLATION`, `RESOURCE`.

`FailureStageCrossesSpoolBoundary` is true for `START_DOC` and all subsequent
document stages. Failures at/after that boundary are never classified as safe;
they produce `pssUnknown` unless a qualified contract proves absence of side
effect. Failures before it are safe rejections (`pssRejectedBeforeAcceptance`).
Exceptions from injected API calls are caught in the backend and classified at
the active stage; cleanup exceptions are suppressed best-effort.

## Classification map

| Condition | Class | Availability / receipt |
|---|---|---|
| Production gate disabled / unqualified | `pfcQualification` | `paInvalidProfile`, safe reject, code `QUALIFICATION_REQUIRED` |
| Missing API boundary | `pfcQualification` or queue unavailable | `paInvalidProfile`, safe reject, code `BACKEND_UNAVAILABLE` |
| Spooler unavailable | `pfcQueueUnavailable` | `paSpoolerUnavailable`, safe reject |
| Queue not found / not local / not USB / identity mismatch | `pfcDiscovery`/`pfcQueueUnavailable` | disconnected/invalid profile, safe reject |
| Queue paused/offline/paper/ribbon/head open/busy/error flags | mapped per availability | matching P05-C availability, safe reject |
| Resolution mismatch | `pfcUnsupportedResolution` | `paUnsupportedResolution`, safe reject |
| Non-monochrome target | `pfcInvalidMedia` | `paInvalidMedia`, safe reject |
| Capability/DEVMODE build or validation failure | `pfcDiscovery`/`pfcDevMode` | `paInvalidProfile`, safe reject |
| Geometry/bitmap/profile mismatch | `pfcGeometry`/`pfcBitmap` | safe reject before `OpenJob` |
| Device context open failure/exception | `pfcDeviceContext` | safe reject, session absent |
| StartDoc/StartPage/Draw/EndPage/EndDoc failure/exception | `pfcSubmissionAfterBoundary` | `pssUnknown`, job ID retained if known, abort best effort |
| Observe query failure/exception | `pfcObservation` | `pokError`, inconclusive, never proves physical output |
| Cancel API exception/failure | `pfcCancellation` | requested/accepted flags explicit, best effort, no acceptance rewrite |

Geometry reason codes include `INVALID_PROFILE`, `STOCK_DIMENSIONS`,
`RESOLUTION_DENSITY`, `ORIENTATION`, `CALIBRATION_OFFSET`, `PHYSICAL_DOT_DIMENSIONS`,
`ROTATED_GEOMETRY_INCONSISTENT`, `GEOMETRY_INCONSISTENT`, `INVALID_PROOF`,
`QUEUE_MISMATCH`, `HOST_MISMATCH`, `QUEUE_NOT_USB`, `PORT_NOT_USB`,
`DRIVER_IDENTITY_INCOMPLETE`, `RESOLUTION_MISMATCH`, `NOT_MONOCHROME`,
`COPIES_UNSUPPORTED`, `PHYSICAL_EXTENTS_INVALID`, `PRINTABLE_AREA_INVALID`,
`BITMAP_PATH_UNSUPPORTED`, `DEVMODE_MISMATCH:<reason>`,
`PHYSICAL_SIZE_MISMATCH`, `INK_OUTSIDE_PRINTABLE_AREA`. Native detail and test
evidence record exact behavior; no hardware failure acceptance is claimed.

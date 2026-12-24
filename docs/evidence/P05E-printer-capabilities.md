# P05-E printer profile, queue and capability discovery

Date: 2026-12-22. Source-only; no real queue/device discovery executed.

## Target and profile model

The initial target is a TSC TTP-384MT connected to the designated USB host
(`RL1` in the synthetic tests), using the vendor-supported Windows driver and
GDI path. Its nominal printhead resolution is **300 DPI**, represented as
`NominalTtp384mtDpi = 300` and `NominalTtp384mtDotsPerMm = 300 / 25.4`
(11.811023622... dots/mm). This is a nominal model only: actual model, firmware,
driver and measured dot pitch require separate hardware qualification.

`RL.PrinterProfile.pas` models every field of
`schemas/printer-profile.schema.json`: schema version 1, positive profile ID/
revision, host, queue name, model, backend (`WINDOWS`/`TSPL`), stock width/
height/gap in micrometres, media (`GAP`/`BLACK_MARK`/`CONTINUOUS`), thermal mode
(`TRANSFER`/`DIRECT`), X/Y dots per millimetre, offsets, orientation
(0/90/180/270) and `qualified` flag. Structural validation bounds text, rejects
control characters, requires finite positive dot density, keeps offsets inside
the stock and rejects unknown enum values. `TSPL` is structurally accepted by the
schema/profile model but `ProfileBackendSupported` and qualification defer/block
it; P05-E implements only the Windows driver path.

`DecidePrinterQualification` returns stable states/codes:

| Condition | State / code |
|---|---|
| No backend API boundary | `BACKEND_UNAVAILABLE` |
| Hardware APIs disabled (production default) | `QUALIFICATION_REQUIRED` |
| Invalid profile | `QUALIFICATION_REQUIRED` / `INVALID_PROFILE` |
| `qualified` false | `PROFILE_NOT_QUALIFIED` |
| Host differs from designated host | `HOST_MISMATCH` |
| Approved profile ID/revision differs | `PROFILE_NOT_APPROVED` |
| Backend is TSPL | `BACKEND_DEFERRED` |
| Resolution not nominal 300 DPI (within 0.001 dots/mm) | `RESOLUTION_NOT_QUALIFIED` |
| Qualified Windows nominal profile bound to host/approval | `READY` |

Even `READY` is only a source qualification decision; no production path
constructs it and test/hardware qualification remains separate.

## Queue enumeration and selection

`TWin32PrintApi.EnumerateQueues` uses bounded `EnumPrintersW` level 2 (local and
connection scopes, bounded 8 MB) and maps server/printer/port/driver/attributes/
status. Discovery maps provider as `WIN32_SPOOLER`. A queue is selectable only
when all checks pass (`ValidateQueueSelection`):

1. Exact queue name matches the profile.
2. Queue is local (network/server queue rejected).
3. Port name is a local USB port (`USB` prefix, no path or colon; `LPT`/`COM`/
   `PORTPROMPT:`/network paths rejected).
4. Queue host equals profile host; driver, provider and port are non-empty.
5. No blocking queue state flag is present.

Queue state flags map to P05-C `TPrinterAvailability` in deterministic precedence:
spooler unavailable, disconnected, offline, paused, paper exhausted, ribbon
exhausted, head open, busy, error/not-available, then available. These are
hardware-neutral classifications; Windows spooler status limitations (for
example head-open or ribbon status may surface only through driver/user
intervention/error) require hardware confirmation.

## Capability discovery

`TWin32PrintApi.QueryCapabilities` opens the queue, reads driver/port metadata,
creates a short-lived isolated DC and closes both DC and printer handle in
`finally` blocks. `TPrinterDeviceCaps` captures:

- queue/host/driver/port/provider/driver version
- local-USB identity
- `LOGPIXELSX/Y` effective axis DPI
- `PHYSICALWIDTH/HEIGHT` physical device pixels
- `HORZRES/VERTRES` printable pixels
- `PHYSICALOFFSETX/Y` printable origin offsets
- `BITSPIXEL`, `NUMCOLORS` and monochrome flag
- `DeviceCapabilitiesW(DC_COPIES)` maximum copies
- raster capability flags for stretch bitmap support

`CapabilitiesMismatchReason` rejects wrong queue/host/local-USB identity,
incomplete driver identity, non-USB port, DPI differing from profile dot density
(tolerance 0.05 DPI), non-monochrome or non-one-bit paths, zero copy capability,
zero physical/printable extents, negative or overflowing printable offsets, and
missing stretch-DIB bitmap support. Driver scaling is separately blocked by the
per-job DEVMODE contract (`Scale = 100`), not inferred from capability presence.

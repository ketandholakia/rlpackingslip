# P05-E hardware and runtime qualification plan

Date: 2026-12-22. **Not executed. Requires separate operator approval and a
named operator-selected test printer/session.** This plan is evidence planning
only; no real enumeration, OpenPrinter, DC, spool, USB, calibration or physical
print occurred in P05-E.

## Preconditions and safety

1. Operator names the designated USB host, Windows logon/account, exact TSC TTP-384MT
   nameplate/serial/firmware, Windows driver version, queue name and
   USB port. Do not assume the model or 300 DPI from the nominal profile.
2. Record backups/configuration baseline without changing system printer
   defaults or calibration. Use only the selected test queue and approved stock.
3. Confirm no production issue/printing is enabled; all qualification runs use
   approved synthetic proofs until artwork/stock approval. Keep real spooler/USB
   interruption procedures supervised and safe.
4. Do not claim physical success from spool `Printed` flag, mock results or
   static source checks. Physical output is independently observed and recorded.

## Test steps (after approval)

1. **Read-only discovery capture** — run approved diagnostic invocation that
   calls the boundary against the selected host; record `EnumerateQueues`,
   queue local/USB/port/driver/provider/version, host identity and raw status.
   Verify only approved local USB queue is eligible; network/LPT/COM/prompt
   queues are rejected.
2. **Capability measurement** — record effective `LOGPIXELSX/Y` (confirm actual
   resolution against measured dot pitch; nominal target 300 DPI), physical and
   printable pixels, `PHYSICALOFFSETX/Y`, bits/colors, copies and stretch-DIB
   capability. Compare against profile and record profile ID/revision/hash.
3. **Per-job DEVMODE** — capture driver-validated private DEVMODE effective
   paper width/height, orientation, copies=1, scale=100, monochrome and DPI.
   Confirm no shared/global printer setting changes before/after; reject any
   driver override and record exact settings.
4. **Geometry and ink** — measure stock width/height/gap/media/thermal mode and
   print a controlled fiducial proof with known black bounds. Verify origin
   mapping uses `PHYSICALOFFSETX/Y` once, no rescaling, all ink fits printable
   area and only proven blank margin is clipped. Record absolute error/tolerance
   against operator-approved measured criteria (P00 proposes up to 0.5 mm).
5. **Accepted submission and observation** — submit one page/job for one copy
   with unique safe correlation tag; record spool job ID, byte count, timestamp
   and `Accepted`. Observe present/completed spool states read-only and record
   that spool state is never physical confirmation. Compare independently
   observed physical output and sequence.
6. **Serial three-label proof** — submit three distinct serial copies with
   unique tags and one page/job each; compare artwork, stock, order, count,
   barcode/text fidelity (if approved), fiducials and physical condition.
7. **Interruption/fault cases** — under approved supervision: queue paused,
   offline/disconnected, paper out, ribbon/head-open if supported by driver,
   busy, wrong media/profile, StartDoc failure, StartPage/Draw/EndPage/EndDoc
   failure, lost acknowledgement, spooler restart during/after submit, cancel
   already printed vs verified pending target, and cross-target cancel rejection.
   Verify safe-before-boundary vs UNKNOWN-after-boundary classification and no
   automatic replay/duplicate call. Do not damage production stock; use approved
   margin/spare labels.
8. **Resource and cleanup** — verify printer/DC/DEVMODE/session handles return
   to baseline after success/exception/cancel/unavailable paths; verify no
   global printer state change; capture process/thread/handle evidence.

## Required evidence output

Record host/OS build, account/session, printer nameplate/serial/firmware, driver
version/hash, port/queue, stock measurements, profile/capability/DEVMODE hashes,
exact commands/options, UTC/time zone, spool observations, independent physical
images/measurements, failure reproduction, commands not executed and operator
approval/sign-off. Any failed step blocks production enablement; P05-E source
status remains qualification-pending until this evidence exists.

# P05-E test matrix

Date: 2026-12-22. Source-authored only; **zero Delphi methods executed or
discovered**. Static inspection records exact source inventory and validators;
no compiler/DUnitX, FireDAC/native, Windows spooler/USB or physical printer
operation occurred.

## Inventory

Prior **480** authored methods (423 unit + 57 integration) are preserved. P05-E
adds **109 new authored unit methods**:

| Fixture | Methods | Main coverage |
|---|---:|---|
| `RL.PrinterProfileTests.pas` | 20 | Nominal profile/model validation, bounds/enums/text/offsets, 300 DPI recognition, orientation mapping, stock/geometry conversion, profile/request mismatch, all qualification decisions |
| `RL.PrinterPlatformTests.pas` | 17 | USB port/local queue rules, availability precedence, queue selection, capability mismatch categories, DEVMODE validation fields, native result helpers |
| `RL.PrinterGeometryTests.pas` | 18 | Profile/geometry matching, proof validation, blank/full and offset/margin plans, ink bounds/fit/clipping rejection, physical size, DEVMODE/capability mismatch, invalid profile |
| `RL.PrinterSpoolTests.pas` | 19 | Explicit document state machine transitions/boundary/terminal mapping, safe tags, present/printed/deleting/error/absent/query-failure/ambiguous/limit observations, cancellation target validation and unique lookup |
| `RL.WindowsPrintBackendTests.pas` | 35 | Production gate/nil API no-call isolation, capability/queue/devmode failures, invalid request before API, profile/ink preflight, accepted job and margins clip, sequential isolation, StartDoc/StartPage/Draw/EndPage/EndDoc/boundary-exception/OpenJob-exception/zero-ID classification and cleanup, read-only observation variants, verified/mismatch/printed/exception/failed cancellation |
| **Total new** | **109** | All unnamed hardware/runtime qualification remains deferred |

Current unique authored inventory: **589 = 532 unit + 57 integration**.
`tests/unit/RadheFoundationTests.dpr` registers the five new fixtures and guards
`Results.PassCount <> 532`. Fake Windows APIs and fixtures live only under
`tests/qualification/`; no mock/fake/qualification reference enters production.

## Requirement traceability

| Requirement | Authored coverage | Evidence / qualification status |
|---|---|---|
| Profile model and TTP-384MT nominal 300 DPI subject to verification | Profile tests 1-13, qualification tests 14-20 | Source authored; actual nameplate/driver/measured dot pitch deferred H01 |
| Queue enumeration/local USB/port/driver/host/capability discovery | Platform 1-11, Backend capability tests | Source authored + static real API review; live queue capture deferred T05-L02/H01 |
| Safe per-job DEVMODE and no scaling/copies/orientation mismatch | Platform 12-16, Backend devmode/gate tests | Source authored; real DocumentProperties/DC effective capture deferred H01 |
| Physical geometry, one-for-one mapping, offset once, ink fit/blank clip | Geometry 1-18, Backend margin/draw tests | Source authored; physical fiducials/stock measurement deferred H01 |
| Immutable bitmap GDI submission/state machine | Geometry, Spool 1-6, Backend accepted/failure tests | Source authored; real GDI/spool behavior deferred H01 |
| Failure classification safe vs uncertain | Spool 4-6, Backend failure tests | Source authored; runtime classification unexecuted |
| Read-only spool observation/absence inconclusive | Spool 7-16, Backend observation tests | Source authored; live spool restart/early-printed behavior deferred T05-L02/H02 |
| Verified best-effort cancellation | Spool 17-19, Backend cancel tests | Source authored; real spool cancel exact-target behavior deferred H02 |
| Exception-safe resource/worker handling | Backend cleanup/isolation tests, Platform/API static review | Source authored; real handle/exception behavior unexecuted |
| Production disabled, no automatic activation/mock fallback | Backend production gate/nil API tests, static validator, DPR review | Statically verified; production remains `BackendUnavailable`, unqualified backend `QualificationRequired` |

## Explicit exclusions / remaining qualification

- Delphi 12 Win64 compile/execute of all 589 methods (532 unit/57 integration).
- Real Windows enumeration/OpenPrinter/CreateDCW/DocumentProperties/StartDoc/
  StretchDIBits/EnumJobs/SetJob/DeleteDC/ClosePrinter execution.
- Actual TSC TTP-384MT model/serial/firmware/300 DPI/stock/driver/USB queue and
  physical fiducial/three-label/pause/out-of-paper/ribbon/head-open validation.
- LAN, restore rehearsal, VCL Print Center and optional TSPL remain outside
  P05-E and unqualified.

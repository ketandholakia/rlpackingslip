# P05-E deferred runtime qualification register

Date: 2026-12-22. Source-only P05-E. No Delphi compiler/DUnitX, toolchain
discovery, database operation, real enumeration/OpenPrinter/DC/spool/USB/printer
access, physical print, calibration, service/startup registration or production
activation occurred.

| Qualification item | Status / required handling |
|---|---|
| Delphi 12 Win64 clean Debug/Release build and DUnitX discovery/execution | **DEFERRED**: **589 authored methods (532 unit + 57 integration), zero executed**; includes 109 new P05-E methods preserving 480 prior methods. Toolchain discovery remains paused/deferred. |
| Real Windows queue enumeration and local USB selection | **DEFERRED**: `TWin32PrintApi.EnumerateQueues`/`QueryQueueStatus`/`QueryCapabilities` compile/runtime behavior, exact queue identity, port mapping, driver/provider/version and status flags require approved host run. |
| Real TSC TTP-384MT model/firmware/300 DPI/stock/driver qualification | **DEFERRED**: nominal 300 DPI and synthetic profile are not measured production evidence; require nameplate/serial/firmware, driver hash, measured dot pitch, stock width/height/gap/media/thermal mode and operator approval. |
| Private per-job DEVMODE validation | **DEFERRED**: real `DocumentPropertiesW` buffer sizing, custom paper fields, effective readback, DPI DC behavior and rejection of driver scaling/orientation/copies require hardware qualification. |
| Physical geometry/fiducials/ink mapping | **DEFERRED**: actual printable extents, `PHYSICALOFFSETX/Y`, blank-margin clipping, absolute error/tolerance, logo/artwork fidelity and three serial copies require approved physical session. |
| Real GDI/spool submission and fault classification | **DEFERRED**: `StartDocW`/`StartPage`/`StretchDIBits`/`EndPage`/`EndDoc`/`AbortDoc`/`DeleteDC` success, partial transfer, timeout, lost acknowledgement, queue pause/offline/paper/ribbon/head-open and spooler restart behavior require approved runtime/hardware evidence. |
| Spool observation and cancellation | **DEFERRED**: `EnumJobsW`/`GetJobW` correlation, bounded paging, early `JOB_STATUS_PRINTED`, absent/query failure, exact target verification and `SetJobW` cancel acceptance require live test queue evidence. |
| Resource/worker/concurrency behavior | **DEFERRED**: real handle counts, exception cleanup, concurrent agent/thread behavior, P05-D worker integration and shutdown settlement remain unexecuted; P05-E backend adds no worker thread. |
| Production activation | **DISABLED / NOT AUTHORIZED**: production agent passes nil backend and reports `BackendUnavailable`; unqualified backend reports `QualificationRequired`; no automatic activation, mock fallback, calibration, service/startup registration or physical printing. |
| LAN, restore rehearsal, VCL Print Center, TSPL | **OUT OF SCOPE / DEFERRED**: no P05-E UI, TSPL/RAW implementation, database migration or native Firebird operation; remain future separately approved phases. |

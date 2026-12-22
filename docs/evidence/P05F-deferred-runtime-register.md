# P05-F deferred runtime qualification register

Date: 2026-12-22. Source-only P05-F. No Delphi compiler/DUnitX, toolchain
discovery, database/native operation, visual/GUI execution, real printer/
spooler/USB, physical printing, service/startup registration or production
activation occurred.

| Qualification item | Status / required handling |
|---|---|
| Delphi 12 Win64 clean Debug/Release build and DUnitX execution | **DEFERRED**: **684 authored methods (627 unit +57 integration), zero executed**; 95 new P05-F methods preserve 589 prior methods. Toolchain discovery remains paused. |
| Real VCL layout/visual acceptance | **DEFERRED**: code-created Print Center form, splitter/grid/preview/confirmation dialog, 100-200% DPI, 1280x720/1366x768/1920x1080 layouts, keyboard focus/Space/tab order, accessibility/high contrast and empty/error state visual verification require compiled UI run. |
| Real Print Center service integration | **DEFERRED**: FireDAC catalog/request/repository/journal adapter behavior, protected dispatch search/proof reads, request preparation/submission idempotency, recovery readback, cancellation/reconcile/observe/journal resolution require isolated approved runtime evidence. |
| Queue monitor protected contract | **BLOCKED / GAP**: no operator/supervisor protected job-index procedure or job header/aggregate/error reason reader; UI renders exact contract gap and known-job attempt detail via existing `RL_PRINT_STATUS` only. Future contract change requires separate approval/migration; UI was not fabricated. |
| Dispatch-number search and product code display | **GAP**: `RL_SEARCH_DISPATCHES` has no dispatch-number filter (bounded page client filter shown honestly); issued catalog exposes ProductID not mutable product code/name; UI uses stable IDs + immutable proof label name. |
| Approved binding/agent live status | **GAP/DEFERRED**: no protected binding catalog/live heartbeat/designated host/queue gate summary for operator/supervisor; production composition uses unavailable binding and disabled policy; UI shows Unavailable/contract gap, no fabricated Ready status and no client hardware query. |
| Production submission/printing | **DISABLED / NOT AUTHORIZED**: production DPR uses `DefaultPrintCenterProductionPolicy` (all false) and default unavailable binding; Confirm/Submit disabled with explicit production/qualification reason; no UI/config bypass or mock success path. |
| Real printer/agent/physical acceptance | **DEFERRED**: TSC TTP-384MT model/300 DPI/stock/driver/USB, real Windows backend, spool observation, cancellation, physical fiducials/3 labels, LAN/restore, P05-G hardware execution and P06 import remain out of scope. |
| Visual runtime test execution | **NOT CLAIMED**: static validators verify source registration/layout/event/async/security structure only; no visual or runtime PASS is claimed. |

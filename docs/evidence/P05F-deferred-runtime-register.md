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


## P05-F-R1 update (2026-12-22)

- Queue reader contract gap / dispatch-number product-code binding discovery
  gaps: **source remediated in migration 014 and Delphi/VCL integration**;
  isolated native SQL/lifecycle/permission/upgrade qualification PASS (97
  new014 + 9 regressions). Live agent heartbeat/host status remains explicit
  unavailable contract gap.
- Delphi authored inventory is now **732 methods (675 unit + 57 integration),
  zero executed**; all prior 684 preserved plus 48 new deterministic methods.
- **Still deferred:** Delphi 12 Win64 Debug/Release compile, DUnitX execution,
  FireDAC parameter/null/UTF8/runtime adapters, VCL visual/DPI/keyboard/
  accessibility, worker/timer runtime, real LAN/restore, TSC TTP-384MT Windows
  backend/spooler/USB/physical output, P05-G and P06. Production printing
  remains disabled; no runtime or hardware PASS is claimed.

## P05-F-R2 update (2026-12-22)

- Operational status source is now authored: migration 015 protected read-only
  status reader, typed snapshot/readiness controller and FireDAC adapter,
  compact Print Center status panel with manual/auto refresh diagnostics.
- Delphi authored inventory is **780 methods (723 unit + 57 integration), zero
  executed**; all prior 732 preserved plus 48 new deterministic methods.
  Isolated native SQL qualification passed 45 new015 + 9 separate regressions.
- **Still deferred:** Delphi 12 Win64 Debug/Release compile, DUnitX execution,
  FireDAC parameter/null/UTF8/timestamp/error runtime, actual VCL thread/timer/
  visual/DPI/theme/keyboard accessibility, real LAN/restore, TSC TTP-384MT
  Windows backend/spooler/USB/physical output, P05-G and P06. Process-only
  stock/backend/printer qualification remains unavailable/unknown and
  production policy remains disabled; no runtime or hardware PASS is claimed.


## P05-F-R3 update (2026-12-22)

- No migration or production authorization change; migrations 001-015 remain
  byte-identical and production policy remains disabled.
- Delphi authored inventory is now **788 methods (731 unit + 57 integration),
  zero executed**; all prior 780 preserved plus 8 R3 source-hardening
  regressions (7 Print Center remediation, 1 agent shutdown timeout/retry).
- **Still deferred:** Delphi 12 Win64 Debug/Release compile, DUnitX execution,
  FireDAC parameter/read-only/runtime adapter validation, VCL async/status/
  visual/DPI/theme/keyboard accessibility, worker/timer runtime, real LAN/
  restore, TSC TTP-384MT Windows backend/spooler/USB/physical output, P05-G and
  P06. No runtime or hardware PASS is claimed.

## P05-F-R3B update (2026-12-22)

- Authored inventory is **790 methods (733 unit + 57 integration), zero
  executed**; all 788 prior methods preserved plus 2 R3B regressions.
- `tools/qualify_p05f_r3b_runtime.py` prepared explicit verified Delphi 12
  Win64 clean Debug/Release builds for all 10 DPR targets, per-project logs,
  compiler warning/error inventory, unit/integration exact-case NUnit checks,
  disposable scenario/client safeguards, VCL smoke checklist and safe cleanup;
  `tools/test_qualify_p05f_r3b_runtime.py` 8 synthetic Python checks OK.
- **Still deferred by authorization:** Delphi compiler/build, DUnitX execution,
  actual x64 `fbclient.dll` loaded-module telemetry, FireDAC/null/BLOB/UTF8/
  timestamp/error/read-only runtime behavior, live migration 001-015 through
  Delphi, VCL visual/DPI/theme/accessibility/worker-close scenarios, real LAN/
  restore rehearsal, TSC TTP-384MT Windows backend/spooler/USB/physical output,
  P05-G hardware and P06 import. Production policy remains disabled; no
  physical/runtime PASS is claimed.

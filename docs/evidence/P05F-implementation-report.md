# P05-F implementation report

Date: 2026-12-22. Branch: `codex/phase-05f-print-center-ui`.
P05-E checkpoint base: `de1e73c6bffad37e75a662393160548b20f9c926`
(`feat(p05e): implement Windows thermal printer backend and spooler contracts`).
Status: **P05-F SOURCE IMPLEMENTATION COMPLETE — AWAITING OPERATOR REVIEW AND
RUNTIME QUALIFICATION**.

## Delivered source

- **Application model/controller layer:**
  - `src/application/RL.PrintCenterModels.pas` — outcomes, authorization
    matrix, default-disabled production policy/gate, approved binding and
    honest agent status records, queue/copy status mapping.
  - `src/application/RL.PrintCenterQueue.pas` — protected queue reader port,
    known-job detail through existing protected `RequestStatus` and explicit
    `CONTRACT_GAP` for global job list, generation/stale tokens, refresh guard,
    supervisor cancel/reconcile/journal/replacement support and physical
    observation mapping.
  - `src/application/RL.PrintCenterController.pas` — bounded dispatch search,
    immutable catalog header/products/boxes, selection via existing
    `ResolvePrintSelection`, partial product state, stable identities, refresh
    preservation/invalidation, copy limits/confirmation, summary/confirmation
    data, immutable proof preview validation/navigation/bounded cache/stale
    tokens, production/backend/qualification gates, reentrant submit guard,
    recovery readback, linked replacement preparation/submission.
- **Existing P05-B service/adapter mapping:** `RL.PrintRequestTypes.pas`,
  `RL.PrintRequests.pas` and `RL.FireDACPrintRequests.pas` add explicit
  production/backend/qualification/binding/busy outcomes,
  `TPrintRequestService.Observe` mapping existing protected `RL_PRINT_OBSERVE`
  (no migration/grant change), and `ResolvePendingRecovery` wrapper over
  existing `SupervisorResolveUnresolved`. Existing qualification mocks receive
  the new `RecordObservation` stub preserving all 589 prior methods.
- **VCL Print Center:** `src/presentation/RL.PrintCenterForm.pas` — code-created
  DPI-aware form with toolbar/status, bounded dispatch filters/results, product
  and box grids/splitters, immutable preview/navigation/zoom/fit/stock state,
  copies/summary/print action, deliberate confirmation dialog, Queue & Recovery
  tab/grids/actions, honest contract-gap/unavailable states, keyboard Space
  selection/Escape cancel, worker/TTimer polling, generation stale rejection,
  close cancellation/wait, bounded preview cache/resource release and
  role-dependent controls.
- **Navigation/composition:** `src/presentation/RL.DispatchForm.pas` and
  `RL.DispatchListForm.pas` add Print Center action/callback; `RL/app/RadheLabels.dpr`
  adds `--print-center`, dispatch-detail opening and composition with existing
  verified FireDAC factories/journal/service. Production uses
  `DefaultPrintCenterProductionPolicy` and unavailable default binding; no
  mock/fake/real printer activation, no UI/config bypass.
- **Tests (authored, unexecuted):** 95 new unit methods in
  `RL.PrintCenterSelectionTests.pas` (41), `RL.PrintCenterPreviewTests.pas` (19),
  `RL.PrintCenterQueueRecoveryTests.pas` (35), plus
  `tests/qualification/RL.PrintCenterTestDoubles.pas`; all registered in
  `RadheFoundationTests.dpr` with guard `Results.PassCount <> 627`. Total
  inventory **684 = 627 unit + 57 integration**, zero Delphi methods executed.
- **Documentation/validator:** required 13 P05-F evidence docs, risk/deferred
  registers, `P05F-wireframe.html`, ADR-023, updated backlog/compatibility/
  P05 plan/test matrix/prior risk registers, `tools/validate_p05f.py`.

## Contract gaps documented honestly

- No operator/supervisor protected job-index/header/aggregate/error-reason
  reader; global queue list returns `CONTRACT_GAP`, known-job detail uses
  existing protected `RL_PRINT_STATUS`.
- `RL_SEARCH_DISPATCHES` lacks dispatch-number filter; UI applies number filter
  only to the bounded protected page and labels that limitation.
- Issued catalog exposes ProductID not mutable product code/name; UI uses
  stable ProductID plus immutable proof label name and shows product-code gap.
- `RL_READ_PRINT_BINDING_V1` needs a caller-supplied binding hash and no
  protected binding catalog exists; production passes no approved binding.
- No protected operator/supervisor live agent heartbeat/designated-host/queue
  gate/profile qualification status; UI displays unavailable/contract gap and
  production-disabled state without fabricated Ready/Online.
- `RL_PRINT_STATUS` omits attempt error/reason text; UI marks unavailable.

## Static verification

All commands are source/static only; no Delphi/VCL compilation, DUnitX,
FireDAC/native, visual/DPI runtime, Windows API/spooler or physical printer
execution. Final validator, link, AST and diff results are recorded in
[P05F exit review](P05F-exit-review.md). No P05-F commit/push/merge was made.

## Deferred

See [P05F deferred runtime register](P05F-deferred-runtime-register.md) and
[P05F test matrix](P05F-ui-test-matrix.md): Delphi runtime/visual acceptance,
FireDAC/protected reader execution, queue contract completion, real binding/
agent status, P05-G hardware execution and P06 import remain deferred.

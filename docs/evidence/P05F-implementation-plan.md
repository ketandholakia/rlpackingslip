# P05-F implementation plan

Date: 2026-12-22. Branch: `codex/phase-05f-print-center-ui`.
Approved scope: Print Center VCL UI, application controller/presenter
boundaries, selection/copy confirmation workflow, immutable issued preview,
queue monitor with honest contract-gap presentation, recovery/reprint UI,
authorization-dependent controls, automated test source, static validation and
documentation. Production issue/printing remains disabled. No runtime/visual
or hardware acceptance is claimed.

## Stages

1. **Baseline and reuse review** - inspect P03 dispatch list/editor, P04 preview
   renderer, P05-B selection/fingerprint/request/journal/recovery services,
   P05-D agent status and P05-E backend contracts; record exact readable and
   missing protected contracts in `P05F-baseline-review.md`.
2. **Application service completion using existing protected contracts** -
   observe that `RL_PRINT_OBSERVE` already exists in migration 009 for operator/
   supervisor physical observations; add adapter mapping and
   `TPrintRequestService.Observe`/`ResolvePendingRecovery` plus repository hook
   without changing any migration/grant or existing table contract. Update
   qualification mocks without removing prior test methods.
3. **UI-independent models and controllers** - add `RL.PrintCenterModels.pas`
   (outcomes, authorization, production gate, approved binding/status models,
   queue status mapping) and `RL.PrintCenterQueue.pas` (queue reader port,
   protected known-job reader returning exact contract gap for job list,
   generation tokens, supervisor/action gating). Add
   `RL.PrintCenterController.pas` (bounded dispatch search, immutable catalog
   projection, selection using `ResolvePrintSelection`, partial product state,
   stable item+box identity, selection refresh invalidation, copy limits and
   explicit confirmation, summary/confirmation data, production-disabled gate,
   duplicate-submit guard, immutable proof inspection/preview cache/error
   states/navigation, replacement preparation/submission, recovery readback).
4. **VCL Print Center form** - add code-created `RL.PrintCenterForm.pas` with
   toolbar/dispatch lookup, split product/box grids and immutable preview,
   bottom summary/copies/print action, Print Queue & Recovery tab, deliberate
   confirmation dialog, keyboard/accessibility basics, DPI/size constraints,
   lazy background work with timer polling, generation-based stale rejection,
   close cancellation/worker joining and bounded preview resource release.
5. **Navigation integration** - add `--print-center <profile.ini>` mode,
   DispatchForm Print Center action and dispatch-list action, passing the
   selected dispatch UUID; preserve existing dispatch editor state and use the
   existing verified FireDAC factories. Production controller composition uses
   default disabled policy and no approved binding; no fake/mock links.
6. **Automated source tests** - add 95 deterministic unit methods in three
   fixtures covering selection/workflow, preview integrity/navigation/cache/
   stale results, queue status/contract gap, recovery/auth/observations,
   replacement preparation/submit, production gates and summary chains.
   Register all fixtures; preserve all 589 prior methods.
7. **Documentation and static verification** - write required P05-F evidence,
   risk/deferred registers, authorization matrix, test matrix, screen layout,
   wireframe, ADR-023, implementation report/exit review; update backlog,
   compatibility matrix and P05 plan/test matrix; add `tools/validate_p05f.py`;
   run bundle/migration/P05-A-E/P05-F validators, DPR/event-handler/DFM-PAS/
   test-source checks, Python verifier, links and diff checks; stop for review.

## Explicit boundaries

No production print activation, real queue submission, Windows printer/
spooler/USB call, direct table reads/grants, new migration, service install,
toolchain discovery, Delphi compilation/DUnitX, physical/GUI runtime
qualification, P05-G work or P05-F commit/push/merge.

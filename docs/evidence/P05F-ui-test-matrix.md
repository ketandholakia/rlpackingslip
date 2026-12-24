# P05-F test matrix

Date: 2026-12-22. Source-authored only. **Zero Delphi methods executed or
discovered**; no visual, runtime, database, printer or physical acceptance is
claimed.

## Inventory

Prior **589 authored methods** (532 unit + 57 integration; 480 pre-P05-E plus
109 P05-E) are preserved. P05-F adds **95 new authored unit methods**:

| Fixture | Methods | Main coverage |
|---|---:|---|
| `RL.PrintCenterSelectionTests.pas` | 41 | Bounded dispatch search/default/history/permissions, header/product/box projection, all/box/item/product selection, partial/all indicators, duplicate box numbers, ranges/gaps/overlap, foreign identity, clear, refresh preservation/invalidation, copies bounds/confirmation/overflow, summary quantities vs physical labels, production gate warning, confirmation contents/disabled states, submit gates/reentrant duplicate/unknown no-retry, binding mismatch, honest agent status, role authorization matrix |
| `RL.PrintCenterPreviewTests.pas` | 19 | Valid immutable issued proof, missing bitmap, invalid proof/fields checksums, corrupted proof/fields JSON, unsupported profile, missing stock dimensions, unqualified printer, superseded/closed historical states, selected-label navigation, item-scoped box navigation, invalid item/box, bounded preview cache, release resources, stale preview/dispatch rejection, dispatch change clearing selection/cache |
| `RL.PrintCenterQueueRecoveryTests.pas` | 35 | All queue status mappings/labels/predicates, exact protected queue list contract gap, known-job protected status detail/metadata gap/counts/database failure, queue controller refresh/detail/stale tokens, supervisor cancellation permissions/validation/success, reconcile permissions/decisions, physical observation allowed/denied/invalid, journal resolution supervisor/evidence/success, agent status gap, center outcome mapping, replacement supervisor/evidence/prior/prepare+submit/production block, submit-prepared guard, recovery readback only, synthetic queue job view |
| **Total new** | **95** | All runtime/visual/hardware qualification remains deferred |

Current unique authored inventory: **684 = 627 unit + 57 integration**.
`tests/unit/RadheFoundationTests.dpr` registers all three new fixtures and
guards `Results.PassCount <> 627`. Test doubles and fixtures live only under
`tests/qualification/` (`RL.PrintCenterTestDoubles.pas`); no fake/qualified
policy/binding is linked into `src/` or production.

## Requirement traceability

| Requirement | Authored coverage | Evidence / status |
|---|---|---|
| Dispatch lookup bounded/default/history separation | Selection 1-5 | Source authored; real protected reader/runtime pending; dispatch-number filter documented gap |
| Product/box selection, ranges, duplicates, partial state | Selection 6-20 | Source authored; `ResolvePrintSelection` reused; no display-row identity |
| Refresh preservation/invalidation | Selection 20-21 | Source authored; runtime pending |
| Copy limits/confirmation/summary | Selection 22-29 | Source authored; existing 1-100/10000 policy reused |
| Confirmation contents/disabled state | Selection 30-32, 39-40 | Source authored; visual dialog runtime pending |
| Production/backend/qualification gates | Selection 33-38, 40 | Source authored/static verified; production remains disabled; runtime pending |
| Immutable preview/errors/navigation/cache/stale | Preview 1-19 | Source authored; visual/bitmap runtime pending |
| Queue monitor/status/contract gap | Queue 1-13, 25, 34-35 | Source authored; global list protected contract gap documented |
| Recovery/cancel/reconcile/observation/journal/reprint | Queue 14-33 | Source authored; existing protected procedures/service reused; runtime/DB pending |
| VCL quality/keyboard/DPI/splitter | Form source static checks | Static only; no visual/DPI runtime acceptance |
| Async worker/stale/close cancellation/resource safety | Controller/form static checks + Preview/Queue stale tests + Selection 16/19/37 | Source authored; real threading/renderer runtime pending |
| Authorization matrix | Selection 38/41, Queue 14/16/18/20/24/26 | Source authored; UI gates + service/DB authority; runtime pending |
| Existing 589 methods preserved | 589 prior +95 =684 | Static inventory only; zero executed |

## Explicit exclusions / deferred acceptance

Delphi 12 Win64 build/DUnitX execution, actual VCL rendering/DPI/keyboard/
accessibility, live FireDAC/protected reads/writes, real TSC TTP-384MT USB/
spooler/physical output, LAN/restore rehearsal, P05-G hardware execution and
P06 import remain deferred/out of scope. Static validation proves source
registration/separation only; it is not visual or runtime PASS.

# P05-F Print Center UI architecture

Date: 2026-12-22. Source-only; no VCL/visual/runtime execution.

## Layers

| Unit | Layer | Responsibility |
|---|---|---|
| `src/application/RL.PrintCenterModels.pas` | Application, UI/Windows-free | UI outcomes/status enums, authorization record/matrix, production gate policy/decision, approved binding/agent status records, queue status mapping from protected `TPrintCopyStatus`. |
| `src/application/RL.PrintCenterQueue.pas` | Application | `IPrintCenterQueueReader` port, `TPrintCenterProtectedQueueReader` (known-job detail via existing protected `RequestStatus`; explicit gap for global job list), `TPrintCenterQueueController` with generation tokens, refresh guard, supervisor cancel/reconcile/recovery journal, physical observation, honest status projection. |
| `src/application/RL.PrintCenterController.pas` | Application | Bounded dispatch search; immutable catalog snapshot/header; reading/validating proof previews through existing `ReadHistoricalSlipProof`; selection via existing `ResolvePrintSelection`; copies/summary/confirmation; production gate; submit guard; replacement preparation/submit; recovery readback; bounded preview cache/navigation/stale tokens. |
| `src/presentation/RL.PrintCenterForm.pas` | VCL presentation | Code-created responsive form, confirmation dialog, presentation projection, keyboard focus, worker/TTimer polling, generation tokens and close cancellation. Holds no SQL, FireDAC, printer enumeration or renderer logic. |
| `src/presentation/RL.DispatchForm.pas`, `RL.DispatchListForm.pas` | VCL navigation | Add Print Center entry/button/callback and dispatch-row action; pass selected dispatch UUID without altering editor state. |
| `src/app/RadheLabels.dpr` | Composition | Add `--print-center` mode and dispatch-detail Print Center callback; compose existing FireDAC request/catalog/workflow factories, journal, `TPrintRequestService`, controllers and form. Uses default disabled production policy and unavailable binding. |

## Reuse, not duplication

- Selection/fingerprint/idempotency/limits: controller calls
  `ResolvePrintSelection`/`TPrintRequestService.Prepare`/`SubmitPending`;
  it never reimplements Q1 canonicalization, DB idempotency, selection modes or
  copy bounds. Selection state uses stable LabelID/LabelID resolved from
  ItemID+BoxID; grid rows/display box numbers are never authoritative.
- Immutable preview: `IIssuedLabelCatalog.ReadProof`, `ReadSlipFields`,
  `ReadSlipStock`, `ReadHistoricalSlipProof` and `SHA256Bytes` validate and
  supply stored proof bytes; no mutable master data or re-rendering is used.
- Request journal/recovery: controller calls existing
  `TPrintRequestService.RecoverPending`, `Cancel`, `Reconcile`,
  `SupervisorResolveUnresolved` (through new `ResolvePendingRecovery`) and
  `Observe` mapping the existing protected `RL_PRINT_OBSERVE`; no new queue or
  migration.
- Authorization: UI control gating uses a verified-role authorization record
  for presentation/confirmation; server/session services still independently
  enforce role/ownership/actor checks. Hiding/disabling controls is not the
  security boundary.

## Production safety gate

`DefaultPrintCenterProductionPolicy` has all qualification flags false.
`EvaluatePrintCenterProductionGate` requires submission, physical backend,
renderer, profile approval and measured stock to be explicitly true and an
approved binding whose profile/revision matches the dispatch. Production
`RadheLabels.dpr` composes `DefaultPrintCenterProductionPolicy` and default
unavailable `TPrintCenterApprovedBinding`; no config or UI switch can bypass.
The form can review summary and confirmation data, but Confirm/Submit is
disabled with explicit `PRODUCTION_PRINTING_DISABLED`/`BACKEND_UNAVAILABLE`/
`QUALIFICATION_REQUIRED`/`BINDING_UNAVAILABLE` reason. No mock/fake/qualified
fixture is referenced by production source. Test qualification only injects
synthetic approved binding/policy in test code.

## Async, lifecycle and resource safety

- Long operations run in a single anonymous worker thread; UI controls are
  disabled while a worker exists; a `TTimer` polls completion and invokes UI
  updates on the main thread. No overlapping worker is permitted.
- Controller generation tokens (`BeginRequest`/`CancelRequests`/
  `IsCurrentRequest`) reject stale dispatch/preview/queue results; worker
  results are applied only on the UI thread after completion. Closing the form
  while a worker runs sets cancel flags, calls both controllers' cancellation
  methods, refuses close until the worker settles, joins the worker and then
  closes, avoiding late callbacks to a destroyed form. `Terminate`/`Sleep` are
  not used.
- Preview cache is bounded (`PrintCenterMaxPreviewCacheEntries = 32`); oldest
  non-current bitmaps are released; changing dispatch or releasing resources
  clears cached bitmaps and current preview. Changing tabs/panels never clears
  selection because selection lives in the controller.
- FireDAC services are constructed through existing verified connection
  factories; worker calls open their own connections. The form never executes
  SQL, starts FireDAC directly, queries printer hardware or calls spool APIs.

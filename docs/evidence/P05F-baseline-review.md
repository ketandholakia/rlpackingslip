# P05-F baseline review

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch created after P05-E checkpoint:
`codex/phase-05f-print-center-ui`.
P05-E checkpoint commit: `de1e73c6bffad37e75a662393160548b20f9c926`
(`feat(p05e): implement Windows thermal printer backend and spooler contracts`).

## Accepted baseline reused

- Migrations 001-013 pinned unchanged; no migration was added or changed.
  Migration 013 SHA-256
  `4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039`.
- P05-C backend contracts `RL.PrintBackend.pas`; P05-D agent/runtime and
  migration-013 queue adapter; P05-E Windows backend source
  (`RL.PrinterProfile`, `RL.PrinterPlatform`, `RL.PrinterFailure`,
  `RL.PrinterGeometry`, `RL.PrinterSubmission`, `RL.PrinterSpool`,
  `RL.WindowsPrintBackend`, `RL.WindowsPrintApi`). Production remains
  `BackendUnavailable` / `QualificationRequired`; no real printer activation.
- P03 dispatch list/editor (`RL.DispatchForm`, `RL.DispatchListForm`,
  `RL.DispatchWorkflow`, `TDispatchWorkflowService`, bounded
  `RL_SEARCH_DISPATCHES`), P04 fixed-slip preview/renderer
  (`RL.SlipPreviewData`, `RL.SlipRender`, `RL.SlipPreviewForm`,
  `RL.ReadHistoricalSlipProof`, `RL.SlipBitmap`, `RL.SlipGeometry`), and P05-B
  print-request services (`RL.PrintSelection`, `RL.PrintQueue`,
  `RL.PrintRequestTypes`, `RL.PrintRequests`, `RL.PrintProofValidation`,
  `RL.IssuedLabelCatalog`, `RL.FireDACPrintRequests`).
- Existing VCL architecture is code-created (no `.dfm` files), DPI-aware via
  `CurrentPPI`/`MulDiv`, `Scaled := True`, anchored/constrained forms and
  worker threads polled by `TTimer`. Existing application theme is the default
  VCL theme with `clBtnFace`/standard controls and explicit labels/focus.
- Initial authored inventory: **684 methods = 627 unit + 57 integration**
  after P05-F test authoring; prior 589 methods preserved. All Delphi methods
  remain unexecuted; toolchain discovery remains paused.

## Exact gaps identified before implementation

1. **Queue job index/header gap:** no protected operator/supervisor procedure
   lists queue jobs or returns dispatch number, customer, requesting operator,
   request timestamp, job aggregate/status and attempt error text.
   `RL_PRINT_STATUS(P_JOB,P_AFTER)` requires a known job ID and returns attempt
   rows only; `RL_PRINT_ATTEMPT_STATE` and `RL_PRINT_RECOVERY_LIST` are
   agent-role only under migration 013. No direct table access/grants or
   fabricated rows are added. Protection for physical observations exists as
   `RL_PRINT_OBSERVE(P_ATTEMPT,P_EVENT,P_REASON)` granted to operator/
   supervisor in migration 009; the P05-B adapter/service was extended only to
   map that existing protected procedure.
2. **Dispatch-number search gap:** `RL_SEARCH_DISPATCHES` accepts date/customer/
   PO/product/state/BeforeID/ExactUUID parameters but not dispatch number;
   Print Center displays the dispatch-number filter as a bounded client-side
   filter over the returned protected page and labels that limitation.
3. **Issued product code/name gap:** `RL_READ_ISSUED_CATALOG_V1` exposes stable
   `PRODUCT_ID`, item/box/label identities and lifecycle/print eligibility but
   not mutable master product code or name. Print Center uses `Product ID <id>`
   plus immutable proof `labelName`/quantity/packing fields; no current masters
   are used to rewrite history.
4. **Approved binding discovery gap:** `RL_READ_PRINT_BINDING_V1` requires a
   caller-supplied `BINDING_HASH` and no protected procedure lists approved
   bindings/profiles for the UI. Production composition passes an unavailable
   default binding; qualification tests inject synthetic binding metadata only
   through test infrastructure.
5. **Agent/printer status gap:** no protected operator/supervisor reader
   exposes live heartbeat, designated host/gate summary, profile qualification
   or backend availability. UI displays `Unavailable`/contract-gap text and the
   explicit controller production-disabled state; it never fabricates Ready/
   Online or queries printer hardware from the client.
6. **Attempt error/reason gap:** `RL_PRINT_STATUS` omits attempt error/reason
   text. Queue attempt detail marks the reason unavailable; replacement and
   recovery reasons/evidence are explicitly entered and bounded.

## Scope guard

P05-F is source-only: no Delphi compiler/DUnitX execution, no compiler
discovery, no migration, no production/shared Firebird operation, no real
printer/spooler/USB, no physical print, no service/startup registration, no
production activation, no P06 import and no commit/push/merge before operator
review.

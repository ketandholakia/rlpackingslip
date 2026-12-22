# P05-F-R1 implementation report

Date: 2026-12-22. Branch: `codex/phase-05f-r1-protected-print-center-readers`.
Base checkpoint: `3481f64c39105cec00dedfbb6a9011c975cf1b95`
(`feat(p05f): add Print Center UI and operator workflow`).

## Delivered source

- **Forward migration 014**:
  `database/014_protected_print_center_readers.sql` (SHA-256
  `b1c1be79e9fedd7a16a710b881afd5f2b8676d02e4d5e0e2990d6dd719ee7433`) adds
  `RL_SEARCH_DISPATCHES_V2`, `RL_READ_ISSUED_CATALOG_V2`,
  `RL_PRINT_QUEUE_LIST_V1`, `RL_PRINT_JOB_ATTEMPTS_V1`,
  `RL_LIST_PRINT_BINDINGS_V1`, `RL_READ_PRINT_BINDING_V2` with selective
  invoker grants and operator/supervisor role execute only. Catalog
  `database/baseline-p05f-r1.json` preserves 001-013 prefix; compiled
  manifest/package include 014.
- **Delphi application/infrastructure/VCL**:
  - `RL.PrintCenterModels.pas`: expanded binding/queue/attempt/filter DTOs,
    binding reader interface, binding record mapping, queue state helpers.
  - `RL.PrintCenterQueue.pas`: repository port, protected reader with
    validation/ordering/bounds (old list contract gap removed), authorization
    update hook.
  - `RL.PrintCenterController.pas`: dispatch-number criteria support,
    historical product display with explicit unavailable markers, binding
    discovery/explicit selection/revalidation before submit/replacement,
    authorization update hook.
  - `RL.DispatchWorkflow.pas` + `RL.FireDACDispatchDrafts.pas`: dispatch
    number criteria validation and V2 server search call.
  - `RL.IssuedLabelCatalog.pas` + `RL.FireDACPrintRequests.pas`: historical
    product snapshot fields and catalog V2 call.
  - `RL.FireDACPrintCenterReaders.pas` (new): read-only FireDAC queue and
    binding discovery adapters with explicit short transactions, parameterized
    selectable procedure calls, null handling, bounded results and error-code
    classification.
  - `RL.PrintCenterForm.pas`: complete queue filters/pagination/headers/
    attempts/recovery display, server-side dispatch search, historical product
    display, explicit binding discovery/selection controls, honest states.
  - `RadheLabels.dpr`: composes FireDAC queue/binding readers while retaining
    `DefaultPrintCenterProductionPolicy` (all false) and default unavailable
    binding; production printing remains disabled.
- **Tests**: 48 new authored unit methods in
  `RL.PrintCenterQueueReaderTests.pas` (18),
  `RL.PrintCenterSearchProductTests.pas` (12),
  `RL.PrintCenterBindingTests.pas` (18), plus test-double repository/binding
  fakes; all registered in `RadheFoundationTests.dpr` with guard 675. Preserves
  all 684 prior methods -> **732 authored (675 unit + 57 integration), zero
  executed**.
- **Native harness**: `tests/integration/qualify_p05f_r1.py`; exit 0 on
  isolated disposable Firebird 5.0.4: **97 new014 outcomes + 9 separate
  regressions PASS**, cleanup verified. Existing `qualify_p05d_r1.py` rerun
  unchanged also exit 0 (**76 new013 + 9 regression outcomes**).
- **Evidence/validator**: 11 required P05F-R1 docs, ADR-024, updated registers,
  plan/test matrix/compatibility/backlog and `tools/validate_p05f_r1.py`;
  historical evidence preserved.

## Gap resolutions

1. Queue monitor: protected bounded list/attempt readers implemented and wired;
   aggregate/observation/replacement/pagination/visibility native-qualified.
2. Dispatch-number search: server-side V2 filter wired into workflow/form;
   page-only client filter removed; beyond-first-page native-qualified.
3. Historical product display: frozen dispatch-item snapshots exposed through
   catalog V2 and displayed; master rename does not rewrite; legacy missing
   fields explicitly unavailable; no new issuance write changes.
4. Binding discovery: protected list/exact read with safe metadata and
   revocation/staleness checks; explicit UI selection and pre-submit
   revalidation; production remains disabled.
- Live agent heartbeat/designated-host status remains an explicit unavailable
  contract limitation (not among the four requested gaps; not fabricated).

## Verification and deferred runtime

Static validation results, link checks and changed-file inventory are recorded
in [P05F-R1 exit review](P05F-R1-exit-review.md). No Delphi compiler/DUnitX,
production/shared Firebird, real printer/spooler/USB/physical print, service
registration, production enablement, P05-G or P06 work occurred. Production
printing remains disabled.

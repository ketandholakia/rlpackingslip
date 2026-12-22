# ADR-023: Print Center presenter/controller boundary and protected queue gap

- Status: Accepted for P05-F source implementation; runtime/visual
  qualification deferred.
- Date: 2026-12-22.
- Context: P03 dispatch workflows, P04 immutable preview stack, P05-B print
  request selection/fingerprint/journal/recovery services and P05-E printer
  backend source exist. A VCL Print Center must integrate them without
  duplicating business logic, blocking the UI thread, bypassing authorization
  or fabricating unavailable protected data.

## Decision

1. Keep all Print Center state/selection/copy/summary/confirmation/recovery
   decisions in UI-independent application units
   (`RL.PrintCenterModels`, `RL.PrintCenterQueue`, `RL.PrintCenterController`).
   The code-created VCL form is a presentation/worker boundary only: no SQL,
   FireDAC access, printer enumeration/spool calls or selection/fingerprint/
   preview-rendering business logic inside VCL event handlers.
2. Reuse existing `ResolvePrintSelection`, `TPrintRequestService`,
   `IPrintRequestJournal`, `IIssuedLabelCatalog`, `ReadHistoricalSlipProof`,
   `TDispatchWorkflowService` and protected procedures. Stable LabelID/
   ItemID/BoxID/LabelID identities are authoritative; grid rows/display box
   numbers are not.
3. Map existing protected `RL_PRINT_OBSERVE` through the P05-B repository/
   service for separate physical observation; add `ResolvePendingRecovery`
   wrapper over existing supervisor journal resolution. No migration or grant
   is added.
4. Treat unavailable protected information honestly:
   - queue list returns exact `pqoContractGap` because no operator/supervisor
     job-index/header/aggregate/error-reason reader exists;
   - dispatch-number filtering is explicitly bounded-page client filtering;
   - product code uses stable ProductID plus immutable proof label name;
   - approved binding/agent heartbeat/queue-gate status is unavailable unless
     composition supplies a verified binding; no fabricated online/Ready.
5. Keep production disabled with explicit composition: default production
   policy all false, unavailable default binding, confirmation/Confirm disabled
   until separate qualification; no UI/config bypass, mock/fake or hardware
   query. Test/qualification fixtures inject synthetic policy/binding only
   under `tests/qualification/`.
6. Use a single worker+TTimer boundary with generation tokens, stale-result
   rejection, close cancellation/wait and bounded preview cache; preserve
   selection across tabs/refresh when immutable identity remains valid.

## Consequences

- UI behavior is testable without VCL/hardware via controllers and qualification
  doubles; source tests cover deterministic behavior without executing Delphi.
- Real visual/DPI/keyboard behavior, FireDAC/protected readers and production
  printing remain deferred. Future queue-list/binding/status readers require
  separate approved protected contract work and evidence.
- Print Center never becomes an alternate print path and cannot claim physical
  delivery from spool status.

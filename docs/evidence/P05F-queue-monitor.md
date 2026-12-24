# P05-F central print queue monitor

Date: 2026-12-22. Source-only; no live database/queue execution.

## Protected contract review and exact gap

Existing protected procedures reviewed: `RL_PRINT_STATUS(P_JOB,P_AFTER)` in
migration 009 returns a bounded page (FIRST 100) of attempt rows for a known
job ID or `NULL`, visible to requester or supervisor, with job/label/copy/
attempt ID, state, prior ID, disposition, hold flag, fence (supervisor only),
generation, document tag, spool ID, queue name and updated UTC. It does not
expose dispatch number, customer, requesting operator, request timestamp, job
aggregate status/label/copy totals or attempt error/reason text. There is no
protected operator/supervisor job-index/list procedure; `RL_PRINT_ATTEMPT_STATE`
and `RL_PRINT_RECOVERY_LIST` are granted only to `RL_AGENT` in migration 013.
No direct table access, fabricated repository methods, synthetic rows or
permission expansion is added.

`TPrintCenterProtectedQueueReader.ListJobs` therefore returns
`pqoContractGap` (`CONTRACT_GAP`) with exact gap text and zero jobs. `ReadJobDetail(JobID,After)`
uses the existing protected `TPrintRequestService.RequestStatus` path for a
known positive JobID and maps returned attempt rows into the queue detail view,
explicitly marking job header metadata and attempt error/reason as unavailable.
`RL_PRINT_STATUS` counts derived from returned attempts (submitted, pending,
unknown/recovery, failed-safe, cancelled, physically-confirmed only if a future
reader supplies that separate status) are retained honestly; spool submission is
never labeled physical delivery.

## Queue view model and controller

`TPrintCenterQueueController` provides:
- `RefreshJobs(Filter)` / `RefreshJobDetail(JobID,AfterAttempt)` with a single
  refresh guard (returns `pqoBusy` if overlapping), generation token
  (`BeginRequest`/`CancelRequests`/`IsCurrentRequest`) and stale-result
  application (`ApplyJobs`/`ApplyJobDetail` reject superseded tokens with
  `pqoStaleResult`).
- Bounded filter/status/page fields (`PrintCenterMaxQueueRows = 100`), with a
  fake/test reader only under `tests/qualification/` to qualify full view
  rendering in tests.
- `BuildAgentStatus` composes available binding/policy/queue-hold/recovery
  facts with explicit contract-gap text; no fabricated Ready/Online heartbeat.

The VCL Queue & Recovery tab displays all required columns (job, dispatch,
customer, operator, requested UTC, label/copy/submitted/pending/unknown counts,
status, recovery) when a future/qualified reader supplies a page, and renders
`Unavailable` with the explicit gap when production known-job metadata is
absent. It includes Queue refresh, known job lookup, attempt detail grid with
attempt/label/copy/outcome/disposition/status/reason availability, and never
queries physical printer hardware from the client.

## Status mapping

`TPrintCenterModels.QueueStatusFromCopyStatus` maps actual protected attempt
states with a separate physical-confirmation state:
- `PREPARED` -> Prepared (held -> RecoveryRequired)
- `SUBMITTING` -> Processing (held -> RecoveryRequired)
- `SUBMITTED` -> Submitted (spool acceptance, not physical)
- `FAILED_SAFE` -> Failed safely
- `UNKNOWN` with no decision -> Recovery required; with decision -> Unknown
- `CANCELLED` -> Cancelled
- explicit `CONFIRMED_PHYSICAL` -> Physically confirmed (separate observation;
  never inferred from spool)
- `VOID_WASTE` -> Failed safely with separate observation/reason semantics
- unknown/unavailable -> Unavailable.

Physical confirmation is never inferred from queue/job status; observation is
recorded separately through existing `RL_PRINT_OBSERVE` (`CONFIRMED_PHYSICAL`/
`VOID_WASTE`), granted to operator/supervisor in migration 009 and now wired
through `TPrintRequestService.Observe`/`TPrintCenterQueueController.
RecordPhysicalObservation` with explicit evidence/reason and DB actor rules.

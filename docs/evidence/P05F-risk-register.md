# P05-F risk register

Date: 2026-12-22. Source-only. Previous P05-D/P05-E risk items remain preserved
in their registers; this register focuses on Print Center UI/controller risks.

| ID | Risk / evidence | Required handling / status |
|---|---|---|
| F-RISK-01 | **Protected queue monitor contract gap**: no operator/supervisor job-index/header/aggregate/error-reason reader; writing direct SQL or inventing rows would violate least privilege. | `TPrintCenterProtectedQueueReader.ListJobs` returns exact `CONTRACT_GAP`; known-job attempt detail uses existing `RL_PRINT_STATUS`; docs specify exact missing fields; no migration/grant/table access. Future protected contract needs separate approval. |
| F-RISK-02 | **Production bypass risk**: operator could accidentally submit despite disabled backend/qualification. | `DefaultPrintCenterProductionPolicy` all false; production DPR passes default policy/unavailable binding; `TPrintCenterConfirmForm` Confirm disabled unless `CanConfirm`; `SubmitSelected`/`PrepareReplacement` re-evaluate gate, binding profile/rev match, hold, explicit confirmation and recovery state before any service call; tests cover production/backend/qualification/binding blocks. Runtime UI verification pending. |
| F-RISK-03 | **Duplicate submission risk**: Enter/repeated click/reentrant call could enqueue twice. | Confirm button not Default; `FSubmitting` guard returns `poOperationInProgress`; controller revalidates selection; existing service UUID/fingerprint/journal/database idempotency used; unknown outcome sets `RecoveryRequired` and blocks retry; tests cover reentrant duplicate and no automatic retry. Real VCL/database timing pending. |
| F-RISK-04 | **Selection identity/scope risk**: grid row or duplicate box number could select wrong label/item. | Selection stored by stable LabelID resolved from ItemID+BoxID; product/item actions use stable IDs; direct preview navigation uses ItemID+BoxNumber; `ResolvePrintSelection` validates; tests cover repeated product, duplicate box numbers and foreign identity. |
| F-RISK-05 | **Historical content integrity risk**: regenerating from mutable masters or using current product code could alter issued meaning. | Preview reads stored snapshot and validates with `ReadHistoricalSlipProof`/checksum/stock/profile; no mutable master/text regeneration; product code omitted rather than invented; explicit preview error codes cover missing/corrupt/profile/stock/unqualified/superseded. |
| F-RISK-06 | **Async stale/late callback/worker lifetime risk**: switching dispatch or closing form while DB/preview read runs could mutate destroyed UI or show stale proof. | Single worker + timer; generation tokens `BeginRequest`/`CancelRequests`/`IsCurrentRequest`; `ApplyDispatchSnapshot`/`ApplyProofPreview`/queue `Apply...` reject stale; OnCloseQuery cancels and refuses close until worker settles; destructor joins worker; no `Terminate`/`Sleep`; tests cover stale dispatch/preview/queue. Real thread runtime unexecuted. |
| F-RISK-07 | **Unbounded bitmap/cache/resource risk**: navigating many previews could grow memory. | `PrintCenterMaxPreviewCacheEntries=32`; oldest non-current preview bytes cleared; metadata holds no bitmap; dispatch change/release/form destroy clears cache/current preview; tests cover bounded cache and resource release. |
| F-RISK-08 | **Authorization/UI security risk**: hiding buttons is not security; operator might call supervisor actions. | Controller `CanCancel/CanReconcile/CanReissue/CanResolveJournal` deny non-supervisors; existing service checks role; DB procedures enforce actor/ownership. Tests cover denied operator cancel/reconcile/replacement/journal and allowed operator physical observation; runtime DB pending. |
| F-RISK-09 | **Unverified runtime/visual quality**: source may have Delphi compile/layout/event issues or visual/DPI defects; no compiler/DUnitX/UI run. | Report source-only counts and static checks; explicitly defer Delphi build, DUnitX, visual/DPI/keyboard accessibility and runtime integration; do not claim PASS. |
| F-RISK-10 | **Incorrect status/physical inference risk**: queue/spool state could be mistaken for physical output; live agent status unavailable. | Status model separates Submitted, Unknown, RecoveryRequired, PhysicallyConfirmed; physical confirmation only via explicit existing `RL_PRINT_OBSERVE`; observation/status UI never infers delivery from spool; missing agent heartbeat/backend shows unavailable/disabled; no hardware query from UI. |
| F-RISK-11 | **Replacement misuse risk**: unauthorized/duplicate/incomplete reprint or clearing journal without evidence. | Replacement requires supervisor auth, explicit confirmation, category DAMAGED/MISSING evidence/reason bounds, one prior per selected label, production gate, existing service/DB prior uniqueness; journal resolution requires supervisor+evidence+exact UUID/fingerprint; no generic force reset/replay. Runtime pending. |
| F-RISK-12 | **Protocol/format/contract drift risk** from adding P05-B observe mapping without migration. | Adapter maps existing 009 `RL_PRINT_OBSERVE` only; no SQL/table grants changed; migrations 001-013 pinned; old mocks/tests preserve methods; P05-F validator checks adapter/source and absence of direct table SQL. |


## P05-F-R1 remediation update (2026-12-22)

- **F-RISK-01 resolved in source/native SQL:** migration 014 adds protected
  bounded queue list/attempt readers with operator/supervisor ownership,
  aggregates, reasons, filters and keyset pagination; old implemented-list
  CONTRACT_GAP fallback removed. Remaining live agent heartbeat/host status
  contract gap is retained as explicit unavailable display, not fabricated.
- **F-RISK-05 resolved for historical product fields:** immutable
  `DISPATCH_ITEM` code/label-name snapshots exposed by catalog V2; master rename
  does not alter output; legacy null fields display explicit unavailable while
  stable ProductID/proof label name remain.
- **F-RISK-10 hardened:** physical confirmation count uses explicit
  `PRINT_OBSERVATION` only; multiple observations counted once; spool
  `SUBMITTED` remains distinct in native and controller models.
- **New F-RISK-13 binding discovery/staleness:** reader/controller rejects
  revoked/stale/profile-revision/profile-hash mismatches, ignores caller
  approval flags, never auto-selects among multiple bindings and revalidates
  before submit/replacement; production policy remains disabled.
- **New F-RISK-14 migration/privilege drift:** 001-013 pinned unchanged; 014
  only read-only invoker procedures with procedure-scoped grants and
  operator/supervisor execute; no direct table grants to roles/PUBLIC and no
  agent-only procedure exposure; native fresh/upgrade/rollback/checksum/
  grant/denial checks passed.
- Runtime/visual/FireDAC/hardware risks remain deferred as documented.

## P05-F-R2 operational-status remediation update (2026-12-22)

- **F-RISK-10 further mitigated (status inference):** operational status is
  split into database, agent heartbeat/authorization, queue/recovery/restore,
  binding/profile, process-only stock/backend/printer and production policy
  dimensions. Heartbeat current cannot satisfy printer readiness; OPEN queue
  cannot satisfy binding approval; spool state cannot satisfy physical
  confirmation. Native checks prove heartbeat current leaves printer UNKNOWN.
- **New F-RISK-15 live agent/status contract gap resolved:** migration 015 adds
  read-only invoker `RL_PRINT_OPERATIONAL_STATUS_V1` with least privilege,
  DB-server UTC freshness, heartbeat stale/future/clock/unauthorized states,
  queue hold/recovery/restore and binding/profile approval; old fallback remains
  explicit unavailable when reader is not configured.
- **New F-RISK-16 status freshness/stale-result/session risk:** controller uses
  DB server observation time, generation tokens, session/auth/binding
  invalidation, failure-after-success stale retention and bounded retry
  backoff; reader exceptions are sanitized; incomplete observation fails closed.
- **New F-RISK-17 sensitive exposure/privilege drift:** output excludes fence
  tokens, credentials, raw sessions, profile/security config, epoch values and
  principal IDs; no direct table grants or agent/admin/PUBLIC execute; native
  fresh/upgrade/rollback/checksum/grant/denial/secret checks passed.
- **New F-RISK-18 UI concurrency/layout risk:** status refresh uses existing
  single background worker/timer, independent reader connection, stale-token
  checks, no selection mutation, text-readable labels, DPI scaling and safe
  close/cancel shutdown. Actual compiled VCL visual/DPI/theme/worker runtime
  remains deferred and is not claimed as PASS.
- Backend, measured stock and physical printer qualification remain
  process-only/unpersisted and are reported unavailable/unknown; production
  printing remains disabled until separately approved qualification.

# P05-F authorization matrix

Date: 2026-12-22. UI visibility/action gating is presentation defense in depth;
database/session/service authorization remains authoritative. No new role,
grant or procedure is introduced.

| Capability | Operator | Supervisor | Admin/Agent/other | Enforcement |
|---|---|---|---|---|
| Open Print Center / search dispatches (default eligible issued) | Yes | Yes | No | Verified profile role composition + `TDispatchWorkflowService.Search` protected actor; no hidden role override |
| Explicit historical dispatch inspection | Yes (explicit action) | Yes | No | Separate UI action; historical rows cannot print; protected reads enforce actor/role |
| Select boxes/products/ranges, preview immutable proof | Yes | Yes | No | Controller `CanSelect`/`CanPreview`; `RL_READ_ISSUED_CATALOG_V1`/issued proof reader actor checks |
| Prepare original print request | Yes | Yes | No | `TPrintRequestService.Prepare` + protected `RL_PRINT_ENQUEUE` actor roles; production gate still disabled |
| Submit prepared original request | Yes (explicit confirmation) | Yes | No | Confirmation dialog not default-Enter; production qualification gate; service UUID/fingerprint/journal/idempotency; protected DB |
| Cancel remaining prepared copies | No | Yes | No | Controller `CanCancel`/`IsSupervisor` + `TPrintRequestService.Cancel` + `RL_PRINT_CANCEL` supervisor actor check |
| Reconcile UNKNOWN (NO_REPRINT/REPLACE) | No | Yes | No | Controller `CanReconcile` + service supervisor check + protected `RL_PRINT_RECONCILE` |
| Prepare damaged/missing linked replacement | No | Yes | No | Controller `CanReissue`/`ExplicitlyConfirmed` + `Prepare(REPRINT)` supervisor requirement + DB `RL_PRINT_ENQUEUE` reprint/supervisor/prior checks |
| Submit prepared replacement | No | Yes | No | `SubmitPrepared` `CanSubmit` + production gate + service/database; duplicate/reentrancy guard |
| Record CONFIRMED_PHYSICAL / VOID_WASTE | Yes for own requested job (database) | Yes | No | Controller `CanObservePhysical` + `TPrintRequestService.Observe` + existing `RL_PRINT_OBSERVE` (`REQUESTED_BY` or supervisor) |
| Resolve recovery journal with evidence | No | Yes | No | Controller `CanResolveJournal` + service `SupervisorResolveUnresolved` supervisor/UUID/fingerprint/scope checks + journal clear with evidence |
| View known job attempt detail | Yes own visible jobs | Yes visible/supervisor scope | No | Protected `RL_PRINT_STATUS` actor/requester/supervisor filter; no direct table access |
| Configure production submission qualification/binding from UI | No | No | No | No UI/config bypass; production DPR uses default disabled policy and unavailable binding; tests only inject synthetic qualification under `tests/qualification/` |

Additional invariants:
- Unauthorized controls are disabled/absent from available navigation, but the
  service and protected procedures independently reject unauthorized calls.
- No role can force-reset, replay UNKNOWN automatically, purge a queue, or mark
  spool acceptance as physical delivery.
- Supervisor actions require explicit bounded reason/evidence and preserve
  original immutable attempt identity/history.
- Admin/agent roles are rejected at Print Center startup composition; no mock/
  test role substitution path exists in production.


## P05-F-R1 protected reader/binding authorization update (2026-12-22)

| Capability | Operator | Supervisor | Admin/Agent/other | Enforcement |
|---|---|---|---|---|
| Protected queue job list/header/aggregates and known visible job attempts | Own jobs only | All visible jobs | No | Migration 014 `RL_PRINT_QUEUE_LIST_V1`/`RL_PRINT_JOB_ATTEMPTS_V1` actor/ownership predicates; procedure execute only operator/supervisor; hidden detail returns zero rows |
| Server-side dispatch-number search | Yes | Yes | No | `RL_SEARCH_DISPATCHES_V2` existing actor check; no client page-only filter |
| Historical product snapshot display | Yes | Yes | No | `RL_READ_ISSUED_CATALOG_V2` actor check; frozen `DISPATCH_ITEM` snapshots only |
| Protected binding discovery/exact read | Yes | Yes | No | `RL_LIST_PRINT_BINDINGS_V1`/`RL_READ_PRINT_BINDING_V2` actor check; controller also checks `CanSearch/CanPreview`; no caller-supplied approval flags trusted |
| Explicit binding selection | Yes | Yes | No | Controller exact active/approved hash selection; revalidated before submit/replacement; revoked/stale/profile mismatch blocked; no arbitrary substitution |
| Production printing enablement | No | No | No | Default policy all false/unavailable default binding; discovery does not enable submission/printing |

Native authenticated qualification verified operator/supervisor allowed,
agent/admin/ordinary no permission, disabled actor `RL_ACCESS_DENIED`,
cross-requester hidden rows empty, requester filters not expanding visibility,
and revoked binding rejected by both discovery and existing enqueue validation.

## P05-F-R2 operational-status authorization update (2026-12-22)

| Capability | Operator | Supervisor | Admin/Agent/other | Enforcement |
|---|---|---|---|---|
| View protected operational status (DB observation, queue/recovery/restore, agent heartbeat/auth, binding/profile flags) | Yes | Yes | No | Migration 015 `RL_PRINT_OPERATIONAL_STATUS_V1` calls `RL_REQUIRE_DISPATCH_ACTOR`; procedure execute only operator/supervisor; active `APP_USER` required; disabled actor `RL_ACCESS_DENIED` |
| Direct base-table access for status | No | No | No | Procedure-scoped `SELECT` only; no role/user/PUBLIC table grants; native direct SELECT/DELETE denied |
| View sensitive fields (fence/credentials/session/security config/profile JSON/epoch value) | No | No | No | Not selected/returned; safe reason/details bounded and allowlisted |
| Configure status reader/session in production | Deployment profile only | Deployment profile only | No | `CreateFireDACPrintOperationalStatusReader` rejects non-operator/supervisor profile; read-only worker connection; UI cannot supply approval flags |
| Enable production printing via status/UI | No | No | No | Status is informational preflight only; production policy remains disabled, default binding unavailable, confirmation/submission gates unchanged |

Native authenticated qualification verified operator/supervisor allowed,
agent/admin/ordinary no permission, disabled actor denied, invalid input
rejected, direct table access denied and no secret/epoch/binding-hash exposure.


## P05-F-R3 authorization enforcement update (2026-12-22)

- Queue refresh/list/detail controller entry points now require
  `CanSearch` or `CanPreview` before invoking the protected reader; unsupported
  roles (including `RL_ADMIN`) return `pqoPermissionDenied` with zero reader
  calls.
- Queue authorization changes increment the request generation and clear cached
  page/detail state, so in-flight results are rejected as stale.
- Controller authorization changes cancel in-flight request tokens and
  invalidate any locally prepared replacement; binding selection changes are
  rejected while a prepared request exists; failed binding revalidation during
  final submission clears the prepared handle and forces recovery readback.
- FireDAC Print Center readers open a verified read-only transport/transaction;
  Print Request sessions set `ReadOnly` for read-only operations. No production
  enablement or physical printing authority was added.

## P05-F-R3B prepared-submission and worker-close authorization update (2026-12-22)

- `SubmitPrepared` now invalidates its local prepared handle and enters
  recovery-required for deterministic gate/binding/authorization/validation
  failures (including superseded dispatch, cancellation, duplicate-original,
  fingerprint conflict and permission denial), while preserving durable pending
  evidence for readback; only pre-submit database-unavailable/queue-hold
  outcomes may retry the same prepared token.
- Authorization changes still cancel tokens and invalidate prepared handles;
  binding changes while prepared are rejected; recovery allowlist and
  controller/queue role boundaries are unchanged and re-verified by R3B
  validators/negative controls.
- `TFoundationForm` refuses interactive close while the database-check worker
  is `dsChecking`; no worker can access destroyed form state. Production
  policy remains disabled and no physical/print authority was added.

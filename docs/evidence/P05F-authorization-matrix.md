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

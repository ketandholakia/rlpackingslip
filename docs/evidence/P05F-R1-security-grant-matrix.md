# P05-F-R1 security and effective grant matrix

Date: 2026-12-22. Migration:
`database/014_protected_print_center_readers.sql`. Qualified through isolated,
authenticated, loopback-only Firebird 5.0.4 (private security database and
server; no shared/production Firebird). These are native SQL outcomes only, not
Delphi runtime acceptance.

## Role / principal matrix

| Effective principal | Search V2 | Catalog V2 | Queue list V1 | Job attempts V1 | Bindings list V1 / Read V2 | Direct base-table DML/SELECT |
|---|---|---|---|---|---|---|
| Operator (`RL_OPERATOR`, active `APP_USER`) | Allowed | Allowed | Allowed, own jobs only | Allowed, own visible job only | Allowed | Denied (no grant) |
| Supervisor (`RL_SUPERVISOR`, active `APP_USER`) | Allowed | Allowed | Allowed, all visible jobs | Allowed, all visible jobs | Allowed | Denied (no grant) |
| Disabled operator | Denied `RL_ACCESS_DENIED` | Denied | Denied `RL_ACCESS_DENIED` | Denied | Denied | Denied |
| Agent (`RL_AGENT`) | No permission | No permission | No permission | No permission | No permission | Denied |
| Administrator (`RL_ADMIN`) | No permission | No permission | No permission | No permission | No permission | Denied |
| Ordinary/unmapped principal | No permission | No permission | No permission | No permission | No permission | Denied |
| PUBLIC / role inheritance | No grant | No grant | No grant | No grant | No grant | No grant |

Native authenticated checks recorded expected SQLSTATE `28000`/`no permission`
for agent/admin/ordinary/unmapped roles on all six readers, `RL_ACCESS_DENIED`
for disabled actor, cross-requester hidden rows returned empty without
existence leakage, and requester filter did not expand operator visibility.

## Grant additions in migration 014

- Role execute: `RL_OPERATOR`, `RL_SUPERVISOR` -> `RL_SEARCH_DISPATCHES_V2`,
  `RL_READ_ISSUED_CATALOG_V2`, `RL_PRINT_QUEUE_LIST_V1`,
  `RL_PRINT_JOB_ATTEMPTS_V1`, `RL_LIST_PRINT_BINDINGS_V1`,
  `RL_READ_PRINT_BINDING_V2`.
- Procedure-scoped helper/exception: `EXECUTE` on
  `RL_REQUIRE_DISPATCH_ACTOR`; `USAGE` on `RL_INVALID_INPUT`.
- Procedure-scoped `SELECT` on source tables per procedure (see
  [migration 014](P05F-R1-migration-014.md)); never granted to roles/users/
  PUBLIC. No table `INSERT`/`UPDATE`/`DELETE` grants in 014.
- No exposure of agent-only `RL_PRINT_ATTEMPT_STATE`,
  `RL_PRINT_RECOVERY_LIST`, `RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2` to client
  roles; existing grant policy from 009/013 preserved.

## Ownership, revocation and stale binding handling

- Queue header/attempt procedures enforce `REQUESTED_BY = actor OR
  CURRENT_ROLE='RL_SUPERVISOR'` inside SQL; filters are applied after that
  predicate. Missing/unauthorized details return no rows, so hidden job
  existence is not exposed through counts or errors.
- Binding discovery never accepts caller approval flags; it derives
  `ACTIVE`, `REVOKED`, `QUALIFICATION_STATE`, and `APPROVAL_STATUS` from live
  approval/context/profile rows and SHA-256 profile hash/revision checks.
  Revoked and stale bindings remain excluded from active lists and blocked by
  existing enqueue validation (`RL_CONFLICT`).
- Production composition does not enable printing: default policy remains all
  false and default binding unavailable. UI selection is explicit and
  revalidated before submission.

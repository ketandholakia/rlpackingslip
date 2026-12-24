# ADR-021: Versioned protected agent queue identity and recovery contract

- Date: 2026-12-21 (P05-D-R1 remediation)
- Status: Accepted source contract; native-isolated qualification passed;
  Delphi runtime qualification deferred

## Context

P05-D documented three protected agent queue gaps in existing 009/012:
`RL_PRINT_CLAIM`/`RL_PRINT_READ` did not expose immutable job/item/label/dispatch/
revision/copy/profile identity; there was no observation-only attempt-state
lookup by attempt identity; and no bounded protected recovery inspection existed
for restart with stale or uncertain attempts. P05-D refused claims with
`qekContractGap` before mutation and kept production submission disabled.

## Decision

1. Add forward-only migration **013** (`database/013_protected_agent_queue_contract.sql`)
   without modifying 001-012. It adds versioned protected procedures and only
   procedure-scoped/role-execute grants:
   - `RL_PRINT_CLAIM_V2(P_ATTEMPT_ID, P_GENERATION, P_EPOCH)` calls existing
     `RL_PRINT_CLAIM` in the same statement/transaction (preserving atomic claim,
     eligibility, supersession, hold, heartbeat/generation/fence and submission
     row) and returns authoritative job/job-item/attempt/issued-label/dispatch/
     revision/copy/agent/generation/fence/epoch/profile/binding/queue/submission
     state. Any missing or inconsistent identity raises and rolls back the claim
     statement before commit (no orphan `SUBMITTING`).
   - `RL_PRINT_READ_V2(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE)` calls existing
     `RL_PRINT_READ` and `RL_PRINT_ELIGIBLE` and validates immutable identity,
     content/proof/profile hashes, proof header/size approval and profile/queue
     binding before returning stored proof bytes/JSON plus identity. It never
     regenerates issued content or reads mutable masters.
   - `RL_PRINT_ATTEMPT_STATE(P_ATTEMPT_ID, P_GENERATION, P_EPOCH)` is an
     observation-only lookup for the designated active agent in the current
     epoch, returning state/submission/document/spool/error/identity/profile/queue
     and hold flag, explicitly excluding reusable fence credentials, proof
     bytes and customer fields. It never mutates state or authorizes takeover.
   - `RL_PRINT_RECOVERY_LIST(P_GENERATION, P_EPOCH, P_AFTER_ATTEMPT, P_MAX_ROWS)`
     returns bounded deterministic unresolved `SUBMITTING`/unreconciled `UNKNOWN`
     rows with recovery/ownership classes, plus a `QUEUE_HOLD` row when held with
     no unresolved attempts on the first page. It is read-only and never
     reclaims, submits or releases work.
2. Retain legacy `RL_PRINT_CLAIM`/`RL_PRINT_READ` signatures and existing role
   grants for accepted-consumer compatibility; they enforce the same existing
   claim/eligibility/fencing guards and do not bypass 013. P05-D-R1 adapter uses
   V2/read/state/recovery procedures only and advertises complete capabilities
   only after verifying migration 013 and its checksum on the verified session.
   Older databases missing 013 fail closed with `qekContractGap` /
   `MIGRATION_013_REQUIRED`.
3. `qekContractGap` remains a general fail-closed protection for capability,
   schema or response inconsistencies; Claim validates all identity outputs
   before transaction commit.
4. No supervisor-only procedures are exposed to the agent; no base-table grants
   are added to roles/users/PUBLIC.

## Consequences

Isolated Firebird qualification passed fresh 001-013, genuine 012-to-013
upgrade with rollback/injected-failure checks, authenticated grant denials,
identity/read/state/recovery/race/cross-agent outcomes and repeated applicable
P05-B-R2/P05-C regressions. Delphi compilation/DUnitX/FireDAC runtime,
production printer backend and physical acceptance remain deferred; production
submission stays disabled because the P05-E Windows backend does not exist.

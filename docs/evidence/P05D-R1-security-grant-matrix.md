# P05-D-R1 security and effective grant matrix

Date: 2026-12-21. Migration:
`database/013_protected_agent_queue_contract.sql`. Effective checks were run
through authenticated loopback Firebird 5.0.4 connections in the isolated
qualification (`tests/integration/qualify_p05d_r1.py`), not as Delphi runtime.

## Role / principal matrix

| Effective principal | `RL_PRINT_CLAIM_V2` | `RL_PRINT_READ_V2` | `RL_PRINT_ATTEMPT_STATE` | `RL_PRINT_RECOVERY_LIST` | Base table direct DML/SELECT |
|---|---|---|---|---|---|
| Designated agent (`RL_AGENT`, active principal/generation/epoch) | Execute allowed (atomic claim) | Execute allowed (owner/fence/epoch) | Execute allowed (observation, no fence/proof) | Execute allowed (bounded inspection) | Denied (no direct table grant) |
| Different/other agent principal with `RL_AGENT` role | Denied `RL_ACCESS_DENIED` | Denied | Denied `RL_ACCESS_DENIED` | Denied `RL_ACCESS_DENIED` | Denied |
| Operator `RL_OPERATOR` | No permission | No permission | No permission | No permission | Denied |
| Supervisor `RL_SUPERVISOR` | No permission | No permission | No permission | No permission | Denied |
| Admin `RL_ADMIN` | No permission | No permission | No permission | No permission | Denied |
| Ordinary/unauthorized principal | No permission | No permission | No permission | No permission | Denied |
| PUBLIC | No grant | No grant | No grant | No grant | No grant |

Native authenticated checks verified all execution denials (`no permission`),
other-agent `RL_ACCESS_DENIED`, direct SELECT denial for `RL_SUBMISSION`,
`PRINT_ATTEMPT`, `PRINT_JOB`, `RL_QUEUE_GATE`, `RL_ATTEMPT_FENCE`, internal
helper denial (`RL_PRINT_ELIGIBLE`, `RL_PRINT_AGENT_CHECK`,
`RL_PRINT_REFRESH`, `RL_PRINT_GATE`), and absence of broad base-table
SELECT/INSERT/UPDATE/DELETE role grants on protected tables.

## Grant additions in migration 013

- Role execute grants (`RL_AGENT` only): `RL_PRINT_CLAIM_V2`,
  `RL_PRINT_READ_V2`, `RL_PRINT_ATTEMPT_STATE`, `RL_PRINT_RECOVERY_LIST`.
- Procedure-to-procedure helper execute grants:
  `RL_PRINT_CLAIM` -> `RL_PRINT_CLAIM_V2`; `RL_PRINT_READ` and
  `RL_PRINT_ELIGIBLE` -> `RL_PRINT_READ_V2`; `RL_REQUIRE_AGENT` ->
  `RL_PRINT_ATTEMPT_STATE`, `RL_PRINT_RECOVERY_LIST`.
- Procedure-scoped exception usage: `RL_CONFLICT`, `RL_INVALID_INPUT` to all
  four new procedures; `RL_ACCESS_DENIED` to `RL_PRINT_ATTEMPT_STATE` and
  `RL_PRINT_RECOVERY_LIST`.
- Procedure-scoped SELECT grants (never to roles/users/PUBLIC): `PRINT_ATTEMPT`,
  `PRINT_JOB_ITEM`, `PRINT_JOB`, `ISSUED_LABEL`, `ISSUE_OPERATION`,
  `RL_ISSUE_CONTEXT_SNAPSHOT`, `RL_PRINT_APPROVAL`, `RL_ATTEMPT_FENCE`,
  `RL_SUBMISSION` to all four new procedures; `RL_QUEUE_GATE` to attempt-state/
  recovery-list; `RL_PRINT_DECISION` to recovery-list; `RL_ISSUE_CONTEXT` to
  read-V2.

## Compatibility, revocation and legacy policy

- No revocations are added in 013. Existing legacy `RL_PRINT_CLAIM` and
  `RL_PRINT_READ` signatures and `RL_AGENT` role execute grants remain for
  accepted-consumer compatibility; both retain original eligibility, hold,
  supersession, heartbeat/generation/fence and submission guards and cannot
  bypass 013 safeguards. Native `legacy_claim_signature_compatible` and
  `legacy_claim_read_compatible` verified old outputs/behavior.
- Migration 010 module-only lock privileges remain effective (native check
  confirms `RL_RESOLVE_DISPATCH_TRANSITION` DISPATCH UPDATE module grant).
- No broad UPDATE/INSERT/DELETE/ROLE/PUBLIC grants were added; existing role
  helper/table protections from 002/009/010/011/012 are preserved. Older
  databases missing 013 fail closed at verified connector capability check
  (`MIGRATION_013_REQUIRED`), and adapter Claim refuses with `qekContractGap`
  if complete required capabilities/responses are absent.

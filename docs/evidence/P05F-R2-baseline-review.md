# P05-F-R2 baseline review

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05f-r2-agent-operational-status`.
Base checkpoint: `2648c220ff2efafc410a3b88472ce089ebccb1f0`
(`feat(p05f-r1): add protected print center readers and migration 014`).

## Scope and boundaries

P05-F-R2 implements protected agent health, queue readiness and Print Center
operational status as informational preflight only. It does not change the
authoritative protected submission procedures, enable production printing,
invoke the Firebird/Delphi runtime against shared data, discover the Delphi
toolchain, compile, execute DUnitX, touch a real printer/spooler/USB device,
perform physical printing, register services/startup, or start P05-G/P06.
Delphi/Win64 and physical qualification remain deferred.

At the start of this phase the P05-F-R1 working tree was committed as the
checkpoint above and the branch was created from it with a clean tree. All
prior validators passed before R2 changes; migrations 001-014 were verified
byte-identical through the catalog chain.

## Operational-status capability matrix

| Signal | Stored/protected source | Available in R2 reader? | Honest semantics |
|---|---|---|---|
| Database observation time | `RL_REQUIRE_DISPATCH_ACTOR` UTC timestamp | Yes, `OBSERVED_UTC` | DB server time, never client wall clock |
| Queue gate availability, hold, restore epoch | `RL_QUEUE_GATE`, `AUDIT_EVENT` (`PRINT_EPOCH`/`PRINT_RELEASE`), `PRINT_ATTEMPT`, `RL_PRINT_DECISION` | Yes | OPEN does not imply binding/profile approval; unresolved UNKNOWN/in-flight hold is recovery |
| Designated agent identity/active/principal/role/generation | `RL_QUEUE_GATE.DESIGNATED_AGENT_ID`, `PRINT_AGENT`, `APP_USER` | Yes, safe flags and bounded host display | Authorization and heartbeat are separated; no credentials/session/principal ID returned |
| Agent heartbeat age/state | `PRINT_AGENT.HEARTBEAT_UTC` vs DB server UTC | Yes | Current (`<=20s`), stale (`>20s`), missing, future/negative clock anomaly, or unauthorized; stale generation fails authorization |
| Binding approval and profile approval | `RL_PRINT_APPROVAL`, `RL_ISSUE_CONTEXT`, `PRINTER_PROFILE` hash/revision | Yes | APPROVED, MISSING, REVOKED, STALE, or MISMATCHED; caller cannot assert approval |
| Measured stock qualification | Process-only/unpersisted in current schema | Explicit unavailable/unknown | Never inferred from heartbeat or queue state |
| Backend/renderer qualification | Process-only/unpersisted in current schema | Explicit unavailable/unknown | Never inferred from heartbeat or queue state |
| Physical printer availability | Process-only/operator-verified; not persisted | Explicit unknown | Heartbeat does not imply printer readiness; spool submission does not imply physical completion |
| Production policy | Application policy (`DefaultPrintCenterProductionPolicy`) | Independent policy state | Production printing remains disabled until separate qualification/approval |

## Existing live-agent gap resolved in source

P05-F-R1 readers exposed queue jobs/attempts, dispatch search, historical product
snapshots and approved binding discovery, but no operator/supervisor-readable
heartbeat, designated-host, queue-gate or binding-approval summary. The old
Print Center fallback honestly displayed an unavailable/contract-gap message.
R2 adds forward migration 015 with one read-only invoker procedure and wires a
typed reader, readiness evaluator, status controller and compact VCL panel.

## Forward migration decision

Migration 015 is justified because live status data in `PRINT_AGENT`,
`RL_QUEUE_GATE`, `AUDIT_EVENT` and approval tables cannot be read directly by
application roles. `database/baseline-p05f-r2.json` preserves the 14-entry
P05-F-R1 catalog as its prefix; migrations 001-014 remain byte-identical.

Migration 015 SHA-256:
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
It adds only `RL_PRINT_OPERATIONAL_STATUS_V1` with `SQL SECURITY INVOKER`,
procedure-scoped `SELECT`/helper grants, and role `EXECUTE` only for
`RL_OPERATOR`/`RL_SUPERVISOR`. There are no direct base-table grants, no agent
or admin exposure, and no DML in the procedure.

## Design constraints carried forward

- Existing protected submission procedures remain authoritative.
- The status snapshot is a preflight observation, not a submission approval.
- Freshness is derived from DB server time; failures, disconnects, missing
  fields, stale tokens, revoked sessions, restore-epoch mismatch and inconsistent
  observations fail closed for preflight eligibility.
- UI work runs through the existing background worker pattern; no database or
  printing work occurs on the VCL thread.
- Production composition keeps `DefaultPrintCenterProductionPolicy` (all false)
  and `Default(TPrintCenterApprovedBinding)` unavailable.

Details: [status contract](P05F-R2-status-contract.md),
[readiness semantics](P05F-R2-readiness-semantics.md),
[security matrix](P05F-R2-security-grant-matrix.md) and
[native qualification](P05F-R2-native-qualification.md).

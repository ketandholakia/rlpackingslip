# P05-F-R2 protected operational-status contract

Date: 2026-12-22. Migration:
`database/015_protected_print_operational_status.sql` (SHA-256
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`).
Public procedure: `RL_PRINT_OPERATIONAL_STATUS_V1`.

## Procedure contract

Inputs:

- `P_BINDING_HASH VARCHAR(64)`: optional lowercase hex SHA-256 binding hash;
  null/blank means no binding explicitly selected. Malformed non-blank values
  raise `RL_INVALID_INPUT`.
- `P_EXPECTED_EPOCH VARCHAR(36)`: optional canonical uppercase GUID restore
  epoch configured for the client; malformed non-blank values raise
  `RL_INVALID_INPUT`. The value is compared with the queue gate epoch and is
  never echoed in output.

Authorization: the procedure calls `RL_REQUIRE_DISPATCH_ACTOR`, which requires
`CURRENT_ROLE` `RL_OPERATOR` or `RL_SUPERVISOR` and an active `APP_USER` with
matching declared role. It is `SQL SECURITY INVOKER`, read-only, and has no
`INSERT`/`UPDATE`/`DELETE`/`MERGE`/`EXECUTE STATEMENT`.

Outputs:

- Observation and queue: `OBSERVED_UTC`, `QUEUE_GATE_AVAILABLE`,
  `QUEUE_STATE` (`OPEN`, `HELD`, `RECOVERY_REQUIRED`, `RESTORE_HOLD`,
  `UNAVAILABLE`), `QUEUE_ON_HOLD`, `QUEUE_HOLD_CATEGORY`
  (`NONE`, `ADMINISTRATIVE`, `RESTORE`, `RECOVERY`, `UNAVAILABLE`),
  `RECOVERY_REQUIRED`.
- Restore: `RESTORE_EPOCH_PRESENT`, `RESTORE_EPOCH_VALID`,
  `RESTORE_EPOCH_MATCH` (nullable when no expected epoch was supplied).
- Agent: `AGENT_CONFIGURED`, `AGENT_ACTIVE`, `AGENT_PRINCIPAL_ACTIVE`,
  `AGENT_ROLE_VALID`, `AGENT_GENERATION_VALID`, `AGENT_AUTHORIZATION_VALID`,
  `AGENT_HOST_DISPLAY` (bounded safe display name), `AGENT_HEARTBEAT_UTC`,
  `AGENT_HEARTBEAT_AGE_SECONDS`, `HEARTBEAT_TIMEOUT_SECONDS` (`20`),
  `AGENT_STATE` (`HEARTBEAT_CURRENT`, `HEARTBEAT_STALE`,
  `HEARTBEAT_NEVER_OBSERVED`, `UNAUTHORIZED`, `UNAVAILABLE`, `CLOCK_ANOMALY`).
- Binding/profile: `APPROVED_BINDING_COUNT`, `BINDING_SELECTED`,
  `BINDING_STATE` (`APPROVED`, `MISSING`, `REVOKED`, `STALE`, `MISMATCHED`),
  `BINDING_QUEUE_NAME`, `BINDING_PROFILE_ID`, `BINDING_PROFILE_REVISION`,
  `PROFILE_APPROVED`, `PROFILE_APPROVAL_STATE`.
- Process-only qualification: `STOCK_QUALIFICATION_AVAILABLE` = `0`,
  `STOCK_QUALIFIED` = null, `STOCK_QUALIFICATION_STATE` = `UNKNOWN`;
  `BACKEND_QUALIFICATION_AVAILABLE` = `0`, `BACKEND_QUALIFIED` = null,
  `BACKEND_STATE` = `UNKNOWN`; `PRINTER_AVAILABILITY_KNOWN` = `0`,
  `PRINTER_VERIFIED_AVAILABLE` = null, `PRINTER_STATE` = `UNKNOWN`.
- Safe diagnostics: `SAFE_REASON_CODE` (allowlisted uppercase code) and
  bounded `SAFE_DETAIL` stating that backend/printer/stock qualification are
  process-only/unpersisted and heartbeat does not imply printer readiness.

## Freshness, recovery and fail-closed rules

- `OBSERVED_UTC` comes from the protected DB server UTC computation in
  `RL_REQUIRE_DISPATCH_ACTOR`; the Delphi controller never substitutes the
  workstation clock.
- Heartbeat states are evaluated in SQL: future heartbeat is `CLOCK_ANOMALY`,
  negative age is `CLOCK_ANOMALY`, age `<= 20` is `HEARTBEAT_CURRENT`, age
  `> 20` is `HEARTBEAT_STALE`, null is `HEARTBEAT_NEVER_OBSERVED`.
- Queue state precedence: unavailable gate -> `UNAVAILABLE`; unresolved
  `UNKNOWN` attempt without `RL_PRINT_DECISION`, or in-flight `SUBMITTING`
  while held, -> `RECOVERY_REQUIRED`; restore epoch `PRINT_EPOCH` audit hold
  without `PRINT_RELEASE` -> `RESTORE_HOLD`; other hold -> `HELD`; otherwise
  `OPEN`.
- Binding/profile states are derived from live `RL_PRINT_APPROVAL`,
  `RL_ISSUE_CONTEXT`, `PRINTER_PROFILE` revision and `CRYPT_HASH(CONFIG_JSON)`
  comparison; a revoked context/profile or stale hash is never approved and no
  substitute binding is inferred.
- Restore epoch mismatch or missing/invalid canonical epoch yields
  `RESTORE_EPOCH_VALID = 0` and fails preflight in the application evaluator.
- A failed/missing snapshot, disconnect, server refusal, stale worker token,
  session/auth change, binding change during refresh, revoked session or
  incomplete observation (`OBSERVED_UTC` absent) cannot satisfy preflight.

## Delphi seam and type contract

- `src/application/RL.PrintOperationalStatus.pas`: typed snapshot, outcomes,
  state enums, safe text/code helpers, `IPrintOperationalStatusReader`.
- `src/application/RL.PrintReadiness.pas`: pure evaluator producing separated
  database/agent/queue/binding/profile/stock/backend/printer/policy states,
  heartbeat age computation, blocker codes/messages and
  `SubmissionPreflightAvailable` (informational only).
- `src/application/RL.PrintStatusController.pas`: generation/token stale-result
  rejection, authorization/session invalidation, binding change invalidation,
  failure-after-success stale retention, sanitized errors, bounded poll backoff
  (5s base to 60s cap).
- `src/infrastructure/RL.FireDACPrintOperationalStatus.pas`: operator/supervisor
  profile check, read-only explicit worker transaction, parameterized select
  from `RL_PRINT_OPERATIONAL_STATUS_V1`, null/timestamp/flag mapping, short
  error-code mapping (`335544352`/`335544517` -> permission denied), rollback
  on every path, no direct DML and no raw exception text in UI.

## Sensitive-data boundary

The SQL output does not select fence tokens, credentials, session IDs,
principal IDs, security configuration, agent-only procedure payloads, profile
JSON or raw error text. It exposes only bounded operational booleans/states,
the designated host display name, safe binding metadata and allowlisted safe
reason text. The UI diagnostics show bounded safe fields and booleans, not
tokens, passwords, restore epoch values or raw session identifiers.

Details: [readiness semantics](P05F-R2-readiness-semantics.md) and
[security grant matrix](P05F-R2-security-grant-matrix.md).

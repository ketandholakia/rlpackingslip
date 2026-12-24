# P05-F-R2 readiness and operational-status semantics

Date: 2026-12-22. This document defines the separation between informational
preflight status and authoritative print submission. No status, heartbeat,
queue state or UI label authorizes printing or changes production policy.

## Independent status dimensions

The evaluator (`RL.PrintReadiness.EvaluatePrintReadiness`) keeps these
dimensions separate and reports a readable state plus explicit blocker codes:

| Dimension | States | Sources | Does not imply |
|---|---|---|---|
| Database | CONNECTED, UNAVAILABLE, UNKNOWN | DB server `OBSERVED_UTC`, reader outcome | Database alone is not submission authority |
| Agent liveness | HEARTBEAT_CURRENT, HEARTBEAT_STALE, NEVER_OBSERVED, UNAUTHORIZED, UNAVAILABLE, CLOCK_ANOMALY, UNKNOWN | DB server UTC vs `PRINT_AGENT.HEARTBEAT_UTC`, authorization flags | Printer availability, print success or spool acceptance |
| Queue | OPEN, HELD, RECOVERY_REQUIRED, RESTORE_HOLD, UNAVAILABLE, UNKNOWN | `RL_QUEUE_GATE`, unresolved `UNKNOWN`, in-flight hold, restore audit events | Binding approval, profile approval or physical completion |
| Binding approval | APPROVED, MISSING, REVOKED, STALE, MISMATCHED, UNKNOWN | `RL_PRINT_APPROVAL`/context/profile live match; requested binding must match local selection | That submission preflight is otherwise satisfied |
| Profile approval | APPROVED, REVOKED, STALE, MISMATCHED, MISSING, UNKNOWN | Context/profile revision and config hash | Measured stock or backend qualification |
| Stock qualification | QUALIFIED, UNQUALIFIED, UNAVAILABLE, UNKNOWN | Currently process-only/unpersisted; reader returns unavailable/unknown | Never inferred from heartbeat or queue state |
| Backend qualification | QUALIFIED, UNQUALIFIED, UNAVAILABLE, UNKNOWN | Process-only/unpersisted | Never inferred from heartbeat or queue state |
| Printer availability | VERIFIED_AVAILABLE, VERIFIED_UNAVAILABLE, UNKNOWN | Not persisted; reader returns unknown | Heartbeat is not printer readiness |
| Production policy | DISABLED, QUALIFICATION_REQUIRED, ELIGIBLE_SUBJECT_TO_CHECKS | `TPrintCenterProductionPolicy` | Policy/gate changes require separate approval |
| Physical confirmation | Separate existing observation flow | `RL_PRINT_OBSERVE`/`PRINT_OBSERVATION` | Spool `SUBMITTED` is never physical confirmation |

## Preflight availability

`SubmissionPreflightAvailable` is purely informational and can be true only
when all of the following are true: fresh successful DB-observed snapshot;
database connected; agent heartbeat current; queue open; binding approved and
matching the requested/local selected hash; profile approved; stock qualified;
backend qualified; printer verified available; production policy in
`ELIGIBLE_SUBJECT_TO_CHECKS`; no blocking codes. With current production policy
and process-only qualification this will normally be blocked; that is the
correct fail-closed result, not a bug.

The existing `EvaluatePrintCenterProductionGate` and protected enqueue/agent
procedures remain authoritative. The confirmation dialog remains disabled by
default and production policy remains `DefaultPrintCenterProductionPolicy`
(all flags false) and unavailable default binding.

## Freshness and clock rules

- Freshness is measured against `OBSERVED_UTC` computed by the DB server; client
  wall-clock time is not used for age or freshness.
- Missing heartbeat -> `NEVER_OBSERVED` (`AGENT_HEARTBEAT_MISSING`).
- Heartbeat in the future -> `CLOCK_ANOMALY` (`AGENT_HEARTBEAT_CLOCK_ANOMALY`).
- Negative computed age or NaN/infinite difference -> `CLOCK_ANOMALY`.
- Boundary: age `<= 20` seconds is current; age `> 20` seconds is stale.
  SQL and Delphi tests both encode the same boundary.
- Timeout `<= 0` is invalid (`AGENT_HEARTBEAT_TIMEOUT_INVALID`).
- Server-reported heartbeat age conflicting with the DB timestamps beyond a
  one-second rounding tolerance -> `UNKNOWN` plus `AGENT_STATUS_INCONSISTENT`.
- Incomplete success response missing `OBSERVED_UTC` -> `CONTRACT_GAP`, stale
  snapshot and database `UNKNOWN`; no preflight eligibility.

## Stale, session and disconnect handling

- `TPrintStatusController` uses a generation token. Starting, cancelling,
  invalidating session/authorization, or changing local binding increments it;
  an old result is rejected as `STALE_RESULT` and cannot update status.
- On a refresh failure after a prior success, the prior snapshot is retained
  for display but marked stale and cannot satisfy preflight; the last outcome
  is `STALE_RESULT` and safe failure detail is shown. A failure without prior
  success exposes an explicit failure state with all preflight eligibility
  false.
- Authorization changes (any capability or role change) and binding changes
  immediately mark the snapshot stale and require refresh.
- Reader exceptions and database disconnects are sanitized to
  `UNAVAILABLE`/`DATABASE_UNAVAILABLE`/`PERMISSION_DENIED`; raw exception text
  is never displayed or persisted.
- Poll backoff is bounded: failures increase retry intervals up to 60 seconds;
  a successful refresh resets to the 5-second base and clears failure count.

## Non-inference rules (explicitly tested)

- Heartbeat current with printer state unknown still reports
  `PRINTER_VERIFICATION_REQUIRED` and cannot satisfy preflight.
- Queue OPEN with no/revoked/stale/mismatched binding still reports
  `BINDING_REQUIRED`/`BINDING_REVOKED`/`BINDING_STALE`/`BINDING_MISMATCHED`.
- Spool acceptance does not create physical confirmation; physical output only
  comes from explicit protected observation.
- Restore-epoch missing, invalid or mismatched blocks preflight; stale agent
  generation fails agent authorization server-side.

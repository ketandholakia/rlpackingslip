# ADR-025: Protected agent health, queue readiness and Print Center operational status

Date: 2026-12-22.
Status: Accepted for source implementation/review, pending operator approval.
Branch: `codex/phase-05f-r2-agent-operational-status`.
Related: [P05-F-R2 status contract](../docs/evidence/P05F-R2-status-contract.md),
[readiness semantics](../docs/evidence/P05F-R2-readiness-semantics.md),
[security matrix](../docs/evidence/P05F-R2-security-grant-matrix.md),
[migration 015](../docs/evidence/P05F-R2-migration-015.md).

## Context

Print Center operators/supervisors needed live agent heartbeat, queue gate,
restore/recovery and binding approval visibility without direct access to
business tables or privileged agent procedures. The existing P05-F-R1 reader
set left live agent host/heartbeat status as an explicit unavailable fallback.
Backend, measured stock and physical printer qualification are process-only or
operator-observed and are not persisted as authoritative status rows.

Simply presenting an operator-facing "ready" flag or inferring printer health
from a heartbeat would be unsafe: heartbeat proves process liveness only, queue
OPEN proves the gate is not held, and spool acceptance is not physical output
confirmation.

## Decision

1. Add forward migration 015 with one read-only, invoker-rights selectable
   procedure `RL_PRINT_OPERATIONAL_STATUS_V1`. It validates principal/role via
   `RL_REQUIRE_DISPATCH_ACTOR`, validates bounded binding/epoch input shapes,
   derives server-side queue/recovery/restore/agent/binding/profile states and
   returns explicit unavailable/unknown for process-only stock/backend/printer
   qualification. Grants are procedure-scoped only; role execute only for
   `RL_OPERATOR`/`RL_SUPERVISOR`.
2. Use DB-server UTC as the sole observation/freshness clock. Encode heartbeat
   boundary (`<=20s` current, `>20s` stale), missing, future/negative clock
   anomaly, timeout invalidity, inconsistent observations, revoked/invalid
   agent authorization, stale/revoked/mismatched binding/profile and restore
   epoch mismatch as fail-closed states.
3. Keep status semantics as independent dimensions (database, agent liveness,
   queue accessibility, binding approval, profile approval, backend
   qualification, stock qualification, printer availability, production policy,
   physical confirmation) in a pure readiness evaluator and a stale-aware
   controller. `SubmissionPreflightAvailable` is informational only; existing
   protected submission procedures and production gates remain authoritative.
4. Integrate a compact text status section into the VCL Print Center using the
   existing single-worker/timer async pattern, independent read-only FireDAC
   connections, generation-token stale-result rejection, bounded backoff,
   expandable safe diagnostics and safe shutdown. Keep default production
   policy disabled and default binding unavailable.
5. Never expose fence tokens, credentials, recovery epoch values, profile JSON,
   raw session IDs, privileged agent capabilities or unbounded/host-sensitive
   details; sanitize/bound text and classify database errors without raw
   exception messages.

## Alternatives considered

- **Direct client reads of `PRINT_AGENT`/`RL_QUEUE_GATE`**: rejected because it
  violates least privilege and exposes tables/columns to client roles.
- **Reuse agent-only `RL_PRINT_ATTEMPT_STATE`/`RL_PRINT_RECOVERY_LIST`**: rejected
  because those require agent generation/role and expose privileged payloads;
  operator/supervisor need safe summary only.
- **Infer printer readiness from heartbeat/OPEN queue**: rejected; would create
  false readiness and risk misleading operators; process-only qualification is
  intentionally reported unavailable/unknown.
- **Client/local clock freshness**: rejected; workstation clock skew is
  untrustworthy; DB server UTC is used and missing/invalid timestamps fail
  closed.
- **Persist backend/stock/printer status in this phase**: out of scope and
  would require validated runtime telemetry/measurement contract; not
  fabricated here.

## Consequences

- Operators/supervisors receive honest live agent/queue/restore/binding
  visibility while production printing stays disabled.
- Preflight is expected to show blockers for process-only printer/backend/stock
  qualification until a separately approved runtime qualification/telemetry
  phase supplies authoritative evidence.
- Migration 015 is a small forward extension preserving 001-014 byte-for-byte;
  rollback/failure recovery follows the existing verified backup/copy and
  atomic ledger workflow.
- Delphi/VCL/FireDAC runtime, visual/DPI/theme, LAN, and physical TSC
  TTP-384MT/USB qualification remain deferred and require separate approval.

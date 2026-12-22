# P05-D-R1 protected agent queue contract gap analysis

Date: 2026-12-21. Branch: `codex/phase-05d-background-print-agent`. HEAD:
`037d97189896cc5fc907870f9e0d54d193d038f7`. Baseline preserved: migrations
001-012, R2 native 168 PASS, P05-C native 28 PASS, 448 authored Delphi methods
(391 unit/57 integration), P05-D 44 working-tree paths. No Delphi toolchain
discovery/compilation/DUnitX, shared Firebird change, production DB access,
physical printer/spooler/USB or P05-E work.

## Capability gap matrix (before migration 013)

| Gap | Prior 009/012 protected surface | Application port requirement | P05-D-R1 resolution |
|---|---|---|---|
| Immutable claim identity | `RL_PRINT_CLAIM` returns only `FENCE_TOKEN`, `BINDING_HASH`, `QUEUE_NAME` | `TQueueClaim`/`TQueuedPrintMaterial`/`TPrintSubmissionRequest` require `JOB_ID`, `JOB_ITEM_ID`, `ATTEMPT_ID`, `ISSUED_LABEL_ID`, `DISPATCH_ID`, `DISPATCH_REVISION`, `COPY_NUMBER`, profile id/revision, agent/generation and submission state | `RL_PRINT_CLAIM_V2` executes existing `RL_PRINT_CLAIM` in the same transaction and joins authoritative `PRINT_JOB`/`PRINT_JOB_ITEM`/`PRINT_ATTEMPT`/`ISSUED_LABEL`/`ISSUE_OPERATION`/`RL_ISSUE_CONTEXT_SNAPSHOT`/`RL_PRINT_APPROVAL`/`RL_ATTEMPT_FENCE`/`RL_SUBMISSION`; validates every output before commit |
| Immutable print data identity | `RL_PRINT_READ` returns snapshot/proof/profile JSON and hashes only | Agent needs same identity aligned with claim plus hash/proof/integrity check | `RL_PRINT_READ_V2` calls existing `RL_PRINT_READ` and `RL_PRINT_ELIGIBLE`, joins identity, checks claim ownership/generation/fence/epoch/profile/binding/queue, snapshot/content hash, proof hash, proof header/size and max proof bytes; returns stored bytes/JSON plus identity; no regeneration |
| Attempt-state observation by ID | No agent-role procedure; `RL_PRINT_RECEIPT` requires original fence/generation/epoch | `IPrintAgentQueuePort.AttemptState(AttemptID)` and restart reconciliation | `RL_PRINT_ATTEMPT_STATE(attempt, generation, epoch)` authenticates active designated agent and current epoch; returns bounded state/submission/document/spool/error/identity/profile/queue/hold fields; excludes fence token/proof/customer; read-only; allows own historical attempts and unowned PREPARED observation |
| Startup stale/uncertain recovery inspection | No bounded protected projection; `RL_NEXT_ATTEMPT` null conflates empty/stale | `InspectStartup` must detect unresolved `SUBMITTING`/unreconciled `UNKNOWN` and pending holds without auto-replay | `RL_PRINT_RECOVERY_LIST(generation, epoch, after_attempt, max_rows)` returns deterministic bounded rows (`CLAIMED_UNARMED`, `ARMED_INFLIGHT`, `UNKNOWN_UNRESOLVED`, `CURRENT`/`HISTORICAL` owner, queue hold) for the designated agent/current epoch; read-only; supervisor recovery remains separate |
| Legacy entry point policy | Old `RL_PRINT_CLAIM` callable by `RL_AGENT` with limited output | Must not bypass new safeguards or break accepted consumers | Old signature/grant retained for compatibility; enforces the same guards; new adapter uses V2/read/state/recovery and verifies migration 013 before advertising capability; `qekContractGap` remains fail-closed for missing schema/capabilities/responses |

## Non-negotiable safeguards retained

No job/item/label/dispatch/copy identity is invented or derived from display
order; no base-table grants are added to roles/users/PUBLIC; no claim is
committed before identity validation; unavailable recovery data is never treated
as an empty/clear queue; `UNKNOWN`/missing receipts never authorize replay;
supervisor-only procedures remain unavailable to the agent; production agent
continues to report `BackendUnavailable` with no P05-E backend. Detailed
contract mapping is in [agent identity contract](P05D-R1-agent-identity-contract.md)
and [migration 013](P05D-R1-migration-013.md).

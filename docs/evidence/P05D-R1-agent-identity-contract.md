# P05-D-R1 agent identity and immutable read contract

Date: 2026-12-21. Sources:
`database/013_protected_agent_queue_contract.sql`,
`src/application/RL.PrintAgentQueueContract.pas`,
`src/application/RL.PrintRecovery.pas`,
`src/infrastructure/RL.FireDACPrintAgentQueue.pas`.

## Authoritative identity mapping

| Port/field | Authoritative source/procedure | Validation |
|---|---|---|
| `TQueueClaim.JobID` | `RL_PRINT_CLAIM_V2.JOB_ID` from `PRINT_JOB_ITEM.JOB_ID` | positive; matches V2 read; equality check in agent read |
| `JobItemID` | `PRINT_JOB_ITEM.ID` | positive; matches V2 read |
| `AttemptID` | `PRINT_ATTEMPT.ID` / input `P_ATTEMPT_ID` | positive; must equal requested attempt |
| `LabelID` | `ISSUED_LABEL.ID` via `PRINT_JOB_ITEM.LABEL_ID` (`ISSUED_LABEL_ID`) | positive; matches immutable snapshot field validation |
| `DispatchID` / `DispatchRevision` | `ISSUE_OPERATION.DISPATCH_ID`, `PRINT_JOB.DISPATCH_REV` | positive; matches V2 read; `RL_PRINT_VALIDATE` in eligibility rechecks ISSUED revision and supersession |
| `CopyNumber` | `PRINT_JOB_ITEM.COPY_NO` | positive; matches claim; multiple copies expand distinct job items/attempts |
| `ProfileID` / `ProfileRevision` | `RL_ISSUE_CONTEXT_SNAPSHOT.PROFILE_ID/REVISION` | positive; matches V2 read, `PROFILE_JSON` hash, approval and `RL_PRINT_ELIGIBLE` |
| `AgentID` / `AgentGeneration` | `PRINT_ATTEMPT.AGENT_ID` / `RL_ATTEMPT_FENCE.GENERATION_NO` | positive; matches requested generation/current agent |
| `FenceToken` / `Epoch` / `BindingHash` / `QueueName` | `PRINT_ATTEMPT.FENCE_TOKEN`, `PRINT_JOB.RESTORE_EPOCH/BINDING_HASH`, `RL_PRINT_APPROVAL.QUEUE_NAME` | GUID/trimmed validation; exact match to input claim and delegated `RL_PRINT_CLAIM` outputs |
| `SubmissionState` | `RL_SUBMISSION.ARM_TX`/`DOC_NAME` (`CLAIMED_UNARMED`/`ARMED`) | nonblank; claim returns `CLAIMED_UNARMED` after atomic claim |

## Claim and read transactions

`RL_PRINT_CLAIM_V2` invokes existing `RL_PRINT_CLAIM` in the same SQL statement;
the existing procedure performs `RL_PRINT_AGENT_CHECK`, `RL_PRINT_ELIGIBLE`
(including 012 supersession validation), `RL_CLAIM_ATTEMPT` and `RL_SUBMISSION`
insert. V2 then joins the authoritative identity rows and validates every output
and consistency with the delegated fence/binding/queue/epoch/generation. Any
missing/inconsistent identity raises `RL_CONFLICT`/`RL_INVALID_INPUT` inside the
statement, rolling back the claim statement so no orphan `SUBMITTING`, fence,
submission or claim audit row remains. The FireDAC adapter validates the same
identity outputs before committing its explicit write transaction and refuses
with `qekContractGap` on incomplete/mismatched responses.

`RL_PRINT_READ_V2` first calls existing `RL_PRINT_READ` (claim ownership,
generation/fence/epoch, arm-tx-null and agent heartbeat freshness) and
`RL_PRINT_ELIGIBLE` (dispatch ISSUED/revision, approval/profile/context,
supersession and immutable proof checks). It then joins identity and validates
hashes/proof header/size/max bytes and identity binding; it returns the stored
snapshot/proof/profile JSON and hashes, never regenerating content or querying
mutable masters. Agent `ReadMaterial` additionally requires exact match between
claim identity and read identity, validates content/proof hashes and canonical
bitmap, and rejects incomplete identity as `qekContractGap`.

## Attempt-state and recovery inspection contracts

`RL_PRINT_ATTEMPT_STATE` authenticates active `RL_AGENT`/principal/designated
agent/generation and current restore epoch; visible attempts are the agent's own
attempts in the current epoch (or unowned `PREPARED` attempts for claim-failure
observation). It returns no fence token, proof bytes or customer fields and never
mutates rows. Foreign-agent ownership returns `RL_CONFLICT`; wrong role is
denied by grants; wrong agent/epoch/generation returns `RL_ACCESS_DENIED`.

`RL_PRINT_RECOVERY_LIST` requires active designated agent/current epoch, bounded
`P_MAX_ROWS` 1..100, nonnegative cursor and deterministic ascending `A.ID`
ordering. It returns only `SUBMITTING` or unresolved `UNKNOWN` attempts owned by
the designated agent in the current epoch, with `CLAIMED_UNARMED`,
`ARMED_INFLIGHT`, `UNKNOWN_UNRESOLVED`, `CURRENT`/`HISTORICAL` ownership class,
submission/document/spool/error/updated fields and `QUEUE_HELD`; if no unresolved
attempt exists and the queue is held on the first page, it returns one
`QUEUE_HOLD` row. Resolved `UNKNOWN` (with decision) is excluded. No attempt is
reclaimed, submitted, released or finalized by either observation procedure.

## Application/runtime compatibility

`TQueueClaim` now carries `JobItemID`, `AgentID`, `AgentGeneration` and
`SubmissionState` while preserving prior fields. `MissingClaimIdentityFields`,
`ClaimIdentityComplete` and `ReadIdentityMatches` provide deterministic source
tests for missing/mismatched identity. The FireDAC connector verifies migration
013 version/checksum on the verified connection before exposing the agent
session; older databases raise `EPrintQueueError(qekContractGap,
'MIGRATION_013_REQUIRED')`, and runtime maps it to `CONTRACT_GAP`.
`qekContractGap` remains available for capability, compatibility and response
inconsistency failures.

# P05-D protected FireDAC queue adapter mapping

> **P05-D-R1 superseding note (2026-12-21):** The blocking gaps listed below were
> remediated by forward migration 013. Current adapter mapping is in
> [P05-D-R1 agent identity contract](P05D-R1-agent-identity-contract.md) and
> [migration 013](P05D-R1-migration-013.md): adapter uses
> `RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2`, `RL_PRINT_ATTEMPT_STATE` and
> `RL_PRINT_RECOVERY_LIST`, verifies migration 013 checksum/capabilities before
> advertising complete capability, and retains `qekContractGap` for missing
> schema/capabilities/inconsistent responses. The historical 009-012 gap
> analysis below is preserved.

Source: `src/infrastructure/RL.FireDACPrintAgentQueue.pas`,
`src/application/RL.PrintAgentQueueContract.pas`. Real 009/012 signatures are
used through `TFDStoredProc` with `fiMeta`/`fiBlobs`; no direct base-table DML or
SELECT is added for `RL_AGENT`, and no migration/schema change is made.

## Procedure mapping

| Adapter method | 009/012 procedure and inputs | Outputs consumed | Transaction |
|---|---|---|---|
| `PublishHeartbeat` | `RL_PRINT_HEARTBEAT(P_GENERATION, P_EPOCH)` | none | short READ COMMITTED write commit |
| `ProbeClaim` (diagnostic) | `RL_NEXT_ATTEMPT(P_GENERATION)` then `RL_PRINT_CLAIM(P_ATTEMPT_ID, P_GENERATION, P_EPOCH)` | `ATTEMPT_ID`; `FENCE_TOKEN` validated GUID | rollback-only |
| `NextAttempt` | `RL_NEXT_ATTEMPT(P_GENERATION)` | nullable `ATTEMPT_ID` | rollback-only read |
| `Claim` | `RL_PRINT_CLAIM(P_ATTEMPT_ID, P_GENERATION, P_EPOCH)` | `FENCE_TOKEN`, `BINDING_HASH`, `QUEUE_NAME` | **refused before mutation** due contract gap |
| `ReadMaterial` | `RL_PRINT_READ(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE)` | snapshot/proof/profile JSON, `CONTENT_HASH`, `PROOF_HASH`; parses label/profile/geometry/proof and hashes | rollback-only read |
| `Arm` | `RL_PRINT_ARM(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE, P_BINDING)` | `DOCUMENT_TAG` | short write commit |
| `Finish` | `RL_PRINT_FINISH(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE, P_STATE, P_QUEUE, P_TAG, P_SPOOL, P_BYTES, P_ERROR)` | none; `P_TAG`/`P_SPOOL` bind SQL NULL where contract requires | short write commit |
| `TryStoredReceipt` | `RL_PRINT_RECEIPT(P_ATTEMPT, P_GENERATION, P_EPOCH, P_FENCE)` | outcome/queue/tag/spool/bytes/error | rollback-only read |
| `AttemptState` | none available | — | **raises `qekContractGap`** |

Firebird driver errors are mapped numerically only: `335544352` to
`qekPermissionDenied`; `335544336`, `335544345`, `335544451`, `335544517` to
conservative `qekConflict`; all others to `qekUnavailable`. Commit
uncertainty maps to `qekCommitUnknown`. No localized `E.Message` substring
classification is used.

## Protected contract gaps (blocking full agent processing)

1. **Missing immutable identity outputs:** `RL_PRINT_CLAIM` returns only
   fence/binding/queue and `RL_PRINT_READ` returns snapshot/proof/profile JSON
   plus hashes. Neither exposes `JOB_ID`, `DISPATCH_ID`, `COPY_NUMBER` or
   `DISPATCH_REVISION`. These cannot be derived from `SNAPSHOT_JSON`
   (`labelId`, `templateVersionId`, fields) or `PROFILE_JSON` (profile
   id/revision/stock binding). The adapter therefore refuses `Claim` **before
   calling `RL_PRINT_CLAIM`** so no orphan `SUBMITTING` row is committed; the
   parser reports `JOB_ID;DISPATCH_ID;COPY_NUMBER;DISPATCH_REVISION` rather
   than inventing values.
2. **Missing state query:** `IPrintAgentQueuePort.AttemptState(AttemptID)` has
   no matching agent-role procedure. `RL_PRINT_RECEIPT` requires the original
   fence/generation/epoch; `RL_NEXT_ATTEMPT` returns only eligible PREPARED
   work. AttemptState raises `qekContractGap`.
3. **Missing stale in-flight inspection:** no protected projection reports a
   stale `SUBMITTING` attempt to `RL_AGENT` without relying on heartbeat/next
   attempt side conditions; startup inspection advertises `assContractGap` until
   the protected surface supplies the missing contract.

Supervisor-only procedures (`RL_PRINT_CANCEL`, `RL_PRINT_RECOVER`,
`RL_PRINT_RECONCILE`, `RL_PRINT_RELEASE`, `RL_PRINT_ROTATE`) are never called
by the agent adapter. Resolving the gaps requires separately approved protected
contract/migration work and native/Delphi qualification; no workaround is
claimed in P05-D.

# Current P05B-R2 disposition - 2026-12-21

R2 adds explicit typed recovery outcomes (`proFoundMatch`, `proFoundMismatch`, `proNotVisible`, `proDatabaseUnavailable`, `proExistenceUnknown`, `proSupervisorReconciliationRequired`, `proCompletedWithEvidence`) and a supervised auditable clear path (`SupervisorResolveUnresolved` + journal `ClearWithEvidence`). Missing/inaccessible receipt never proves enqueue failure; original UUID/fingerprint are preserved; no automatic new request/re-enqueue/replay. Journal loader now strictly validates typed JSON/size/version/GUID/fingerprint, uses unique exclusive temp file + flush + atomic write-through move + cleanup, rejects submitting downgrade, and never deletes corrupt/mismatched records. Evidence: [journal durability](P05B-R2-journal-durability.md), [recovery contract](P05B-R2-recovery-contract.md). Windows runtime crash/ACL/disk behavior still deferred; 8 journal tests +21 recovery/supervisor tests authored.

---

## Preserved P05B-R1 disposition (historical)

# Current P05B-R1 disposition - 2026-12-21

Implemented Q1 uses lower SHA256 of UTF8, numeric label-ID order, invariant IntToStr decimal and SQL U+0020-only outer reason trimming. The complete immutable parameters and copy/prior rows match 009; request UUID and volatile timestamps are excluded from fingerprint. A single UUID is generated only after successful validation and saved before any database write. Caller arrays are copied. The same pending UUID cannot be rebound to a different fingerprint.

The journal is keyed by database identity and actual principal, not role text or a caller identity. File storage uses a separate exclusive operation lease plus data lock, bounded versioned JSON, FlushFileBuffers and MoveFileEx replacement/write-through. Caller must provide an existing fixed local per-user directory with reviewed access control; no secret is stored. A READY record can enter one enqueue attempt. SUBMITTING is durably recorded before database entry and cannot regress to READY. On process restart, only requester/fingerprint/epoch-verified lookup may complete such a record. Missing/invisible/failed lookup is RecoveryRequired; no new UUID, automatic re-enqueue or automatic pending deletion follows.

A known database rollback maps to its typed failure. The conservative persisted intent can still require operator reconciliation when no receipt exists; no reset protocol is invented. Commit exceptions map CommitOutcomeUnknown internally and drive fresh lookup; unresolved readback returns RecoveryRequired. Successful replay returns IdempotentReplay. Cancel/reconcile have no idempotent receipt token, so uncertain outcomes return RecoveryRequired without blind retry. Filesystem crash/lock/flush, actual FireDAC commit-loss and multiple-process behavior remain runtime-unqualified.

---

## Preserved planning checkpoint record (historical)

# P05-B idempotency and recovery plan

Not implemented; protected catalog gate remains open. The algorithm below is the accepted 009 contract, not an alternative fingerprint design.

Q1 initial digest is lower-case SHA-256 of UTF8 `Q1|epoch|dispatchId|revision|profileId|profileRevision|binding|purpose|confirmed|reason`. All integer fields use invariant base-10 decimal without grouping. Purpose is the reviewed ORIGINAL/REPRINT value; confirmed is 0/1. Reason follows SQL TRIM semantics (outer U+0020 spaces), not a locale-dependent normalizer or Delphi Trim that could additionally strip control characters. REPRINT rejects tabs/newlines/carriage returns. For each increasing numeric label ID, hash the previous lower-case hex digest plus `|labelId|copies|priorId`; absent prior is 0. The request UUID is separate and upper-case. Do not add timestamps, localized strings, current master data or other volatile retry inputs. The server-computed digest is authoritative and must match the prepared command.

Generate the UUID once per deliberate logical request. Persist the complete immutable command with user/role, verified DB GUID and external restore epoch before mutation. Preserve that identity through known conflicts and ambiguous commits. Never generate a new UUID or automatically send a fresh enqueue to reconcile lost acknowledgements.

| Event | Planned handling |
|---|---|
| DB unavailable before transaction | DatabaseUnavailable; retain logical command if already prepared |
| Validation/auth failure | No mutation; typed sanitized failure only if evidence supports that classification |
| Known precommit error | Roll back current transaction, close session, report validation/permission/conflict conservatively |
| Successful enqueue/commit | Verify positive job ID and fingerprint, then return acknowledged success |
| Duplicate UUID | Matching same-actor command/digest/epoch may resolve to original receipt; different digest conflicts |
| Different UUID for original label | Database rejection authoritative; never query hidden base tables to infer a more specific reason |
| Commit exception/lost connection | CommitOutcomeUnknown; preserve command and journal; do not retry mutation |
| Fresh LOOKUP finds matching receipt | Verify fingerprint/epoch and original actor binding, then resolve original request |
| LOOKUP unavailable or null/invisible | RecoveryRequired, not proof of rollback or permission to create a new UUID |
| Hold/restore change | Receipt lookup remains allowed under hold; do not reauthorize an old epoch or infer an empty queue is unheld |
| Cancel/reconcile commit uncertainty | Report unresolved result and inspect protected status on a new attachment; these mutations have no request UUID, so no invented idempotent retry |

Enqueue owns one short READ COMMITTED NOWAIT transaction: parameterized GTT inserts, protected procedure, receipt verification, one commit. Close/rollback on every precommit failure. Each operation obtains an independently verified worker-owned connection; no mutable shared connection or automatic reconnect/retry. No transaction spans external I/O. STATUS uses nullable job filter and increasing exclusive attempt cursor with bounded pages; project DTOs omit fencing credentials even where supervisor SQL can return them.

LOOKUP's broader supervisor visibility does not transfer request ownership. A pending journal must be actor-bound; absent ownership evidence must remain recovery-required. Business reasons hidden behind RL_CONFLICT must not be relabeled as a precise UI outcome without a reviewed observable contract. See B-DB-02/03 and the separate forward proposal.

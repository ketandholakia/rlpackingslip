# P05B-R2 uncertain request recovery and conflict contract

Date: 2026-12-21. Source contract + authored tests; Delphi/FireDAC runtime deferred.
Related: [journal durability](P05B-R2-journal-durability.md),
[findings register](P05B-R2-findings-register.md).

## Core rule

An inaccessible, null or failed receipt lookup is never proof that enqueue failed.
The original UUID and fingerprint are preserved; no automatic re-enqueue, new UUID
or retry of an uncertain business/physical operation occurs. The durable journal
record remains until verified completion or explicit supervised audited action.

## Explicit typed recovery outcomes

`TPrintResult` now carries `Recovery:TPrintRecoveryOutcome`,
`RecoveryRequiresSupervisor:Boolean` and `RecoveryEvidence:string` alongside the
existing sanitized `Outcome`. Mapping:

| Typed recovery outcome | Trigger / legacy outcome | Action |
|---|---|---|
| `proFoundMatch` | Protected lookup found matching fingerprint/epoch but clearing journal failed | Keep record; retry/clear once access fixed; no enqueue (`poRecoveryRequired`). |
| `proFoundMismatch` | Local journal fingerprint invalid or receipt fingerprint/epoch differs (`poFingerprintConflict`) | Preserve UUID/fingerprint and record; no clear/replay; supervisor required. |
| `proNotVisible` | Pending scope differs from current principal/DB or receipt exists but `IS_REQUESTER=0` (`poPermissionDenied`) | Do not transfer ownership or replay; supervisor reconciliation required. |
| `proDatabaseUnavailable` | Verified DB connection/lookup unavailable (`poDatabaseUnavailable`) | No clear when DB inaccessible; retry lookup later; no new request. |
| `proExistenceUnknown` | Lookup succeeds with no visible receipt (`poRecoveryRequired`), or corrupt/missing journal read data | Existence not established; preserve record; supervisor investigation required. |
| `proSupervisorReconciliationRequired` | Non-supervisor attempts supervised action (`poSupervisorApprovalRequired`) | No state change; obtain authorized supervisor workflow. |
| `proCompletedWithEvidence` | Verified matching receipt resolved and cleared, or supervised action cleared after fresh lookup + evidence | Evidence string/audit log retained; original UUID/fingerprint never reused for a new request. |

`RecoverPending` with no journal record returns `poSuccess/proNone`. Successful
normal enqueue remains `poSuccess`; verified requester replay remains
`poIdempotentReplay` plus `proCompletedWithEvidence`. `poDispatchSuperseded` is a
distinct preflight outcome for an `ISSUED` dispatch whose catalog eligibility is 0.

## Supervised, auditable recovery workflow (no force-reset button)

`TPrintRequestService.SupervisorResolveUnresolved(UUID, Fingerprint, Evidence, Action)`
requires:

1. A currently loaded unresolved journal record; absent record is `ValidationFailed`.
2. Verified supervisor role/authorization (`IsSupervisor`, protected role/profile);
   non-supervisor -> `SupervisorApprovalRequired` with
   `proSupervisorReconciliationRequired`.
3. Exact original UUID + fingerprint match; mismatch -> `FingerprintConflict`,
   no clear.
4. Non-blank bounded evidence (<=500 chars, no tab/CR/LF).
5. Same database identity as the pending scope (`DB identity|principal`; current
   principal may be a supervisor for the database); different database ->
   `PermissionDenied/proNotVisible`.
6. Fresh protected receipt lookup:
   - `RESOLVE_VERIFIED_RECEIPT`: requires `JOB_ID>0` and matching fingerprint/epoch;
     missing receipt -> `RecoveryRequired/proExistenceUnknown`, mismatch ->
     `FingerprintConflict/proFoundMismatch`; no clear.
   - `RESOLVE_VERIFIED_ABSENT`: refuses if any receipt now exists
     (`ValidationFailed/proFoundMatch`); only after successful fresh lookup proving
     absence may supervisor attest investigation.
7. DB unavailable fails closed (`proDatabaseUnavailable`) without clearing.
8. `IPrintRequestJournal.ClearWithEvidence` appends a flushed JSON audit entry to
   `<journal>.resolution.log` (version, local timestamp, scope, UUID, fingerprint,
   action, trimmed evidence) before deleting the pending file. Audit failure leaves
   pending intact. This log is evidence of authorized investigation, not a reprint
   authorization.

## Conflict classification review

The adapter no longer infers specific business causes from localized error
message text. `MapPrintDatabaseErrorCode` maps numeric codes only:
`335544352` -> `PermissionDenied`; `335544336/335544345/335544451` ->
`TransactionConflict`; `335544517` (all Firebird user-defined exceptions) ->
conservative `TransactionConflict`; unknown -> `DatabaseUnavailable`.
Commit exceptions map `poCommitOutcomeUnknown` and drive readback only.

| Cause | Observable classification | Conservative mapping where DB cannot distinguish |
|---|---|---|
| Duplicate original request | Preflight catalog `HAS_PRINT_HISTORY=1` -> `poDuplicateOriginal` | Race RL_CONFLICT -> `poTransactionConflict`; no auto retry. |
| Existing UUID replay | Lookup matching requester/fingerprint/epoch -> `poIdempotentReplay`; DB enqueue existing row returns same receipt | Changed journal/receipt fingerprint -> `poFingerprintConflict`; ambiguous DB user exception -> `poTransactionConflict`. |
| UUID fingerprint mismatch | Journal/receipt recomputation -> `poFingerprintConflict/proFoundMismatch` | Ambiguous DB user exception -> `poTransactionConflict`. |
| Superseded dispatch | 011/012 catalog `ISSUED` + `PRINT_ELIGIBLE=0` -> `poDispatchSuperseded` | DB enqueue/eligibility conflict -> `poTransactionConflict`; never claim/arm after supersession. |
| Concurrent transaction conflict | Numeric lock/update codes -> `poTransactionConflict`; no automatic business retry | Bounded conflict; operator/application may reload/resolve. |
| Queue hold | Protected binding read `ON_HOLD=1` -> `poQueueHeld` | DB race RL_CONFLICT -> `poTransactionConflict`. |
| Lost authorization | Engine no-permission code or profile/scope mismatch -> `poPermissionDenied/proNotVisible`; actor failures are conservative | User exception code shared with business conflicts -> `poTransactionConflict`; no raw message matching. |
| Uncertain commit | Commit exception -> `poCommitOutcomeUnknown`; journal stays SUBMITTING; resubmit routes to `Resolve` | Absent/inaccessible receipt -> `poRecoveryRequired/proExistenceUnknown`; no proof of failure. |
| Stale recovery identity | Scope/UUID/fingerprint mismatch -> permission/fingerprint outcomes; supervisor fresh-lookup + evidence required | Never clear unresolved record on identity mismatch. |

No automatic retry of uncertain enqueue or callable physical/business mutation is
introduced. `Cancel`/`Reconcile` uncertain outcomes still return conservative
`poRecoveryRequired` without blind replay.

# P05B-R2 supersession-versus-enqueue review

Date: 2026-12-21. Branch: `codex/phase-05b-print-request-services`.
Read-only review first; the confirmed database gap was then corrected only by forward migration 012.
Related evidence: [findings register](P05B-R2-findings-register.md),
[native results](P05B-R2-native-regression-results.md),
[journal durability](P05B-R2-journal-durability.md),
[recovery contract](P05B-R2-recovery-contract.md).

## Reviewed transaction paths (actual SQL)

| Path | Procedure / trigger | State and locking facts |
|---|---|---|
| Dispatch issue | 006 `RL_ISSUE_DISPATCH` / `RL_ISSUE_CANDIDATES` | Locks its dispatch row, validates draft/customer/address/context/profile/product/packing, writes immutable issue/labels/snapshot, sets `ISSUED` and increments revision. No application execution grant is installed in baseline 001-011. |
| Dispatch correction draft | 005 `RL_CREATE_DISPATCH_CORRECTION` | Locks source dispatch row, requires prior issue, clones items/boxes to a new `DRAFT` with `SUPERSEDES_ID=source`; source state/revision and historical labels are unchanged. |
| Superseding issuance | 006 `RL_ISSUE_DISPATCH` on successor | Locks successor dispatch row and creates `ISSUE_OPERATION` in the same transaction. 011 catalog defines old dispatch as ineligible when any successor has a committed `ISSUE_OPERATION`. |
| Dispatch cancellation/closure | 007 `RL_APPLY_DISPATCH_TRANSITION` -> `RL_RESOLVE_DISPATCH_TRANSITION` | Locks source dispatch row (`WITH LOCK`), verifies state/revision/token, writes immutable transition/audit, increments revision and sets `CANCELLED`/`CLOSED`. |
| Prepare request | Delphi `TPrintRequestService.Prepare` | Reads protected 011 catalog/binding, validates proofs/stock/copies, computes Q1, allocates UUID once, persists journal before any DB write. Catalog flags are observations only. |
| Protected enqueue | 009 `RL_PRINT_ENQUEUE` -> 012 `RL_PRINT_VALIDATE` | Locks queue gate, serializes UUID/owner/fingerprint, stages bounded copies, validates each label, inserts job/item/attempt/audit in one transaction. |
| Existing queue authorization | 009 `RL_PRINT_ELIGIBLE` used by CLAIM/ARM | Revalidates dispatch, approval, context, profile and now supersession inside the transaction before claim/arm authorization. |
| Claim / ARM / finish | 009 protected agent procedures | Claim/ARM re-run eligibility; FINISH completes an already-claimed/armed attempt and does not recall external I/O. |

## Confirmed gap before 012

009 `RL_PRINT_VALIDATE` checked `STATE_CODE='ISSUED'`, revision, approval, context,
profile and immutable label/proof hashes, but never checked whether a committed
successor issue existed. A successor issuance locks only its own dispatch row and
does not modify the old dispatch row. Therefore an old prepared request could
enqueue after a committed successor, including under overlapping independent
attachments. 011 only reported `PRINT_ELIGIBLE=0`; its documentation already
noted this was an observation, not a lock.

Reproduction on a disposable 011 database:
`NEW_OK baseline_011_stale_enqueue_succeeds` (a new UUID for old dispatch 900
committed after successor 5101 was issued). After applying 012 to the same
database, the same stale request returned `RL_CONFLICT` and created no job
(`upgrade_011_012_blocks_stale_enqueue`).

## Migration 012 correction

`database/012_print_request_supersession_guard.sql`:

1. `CREATE OR ALTER PROCEDURE RL_PRINT_VALIDATE` preserves the exact signature and
   `SQL SECURITY INVOKER`. It locks the source dispatch row, then existing
   successor rows with `ORDER BY ID WITH LOCK`, checks
   `EXISTS(SELECT 1 FROM DISPATCH X JOIN ISSUE_OPERATION XO ON XO.DISPATCH_ID=X.ID WHERE X.SUPERSEDES_ID=:P_DISPATCH)`,
   then continues original approval/context/profile/proof checks.
2. One module-only grant:
   `GRANT UPDATE (REVISION) ON DISPATCH TO PROCEDURE RL_RESOLVE_DISPATCH_TRANSITION;`
   closes the previously unqualified 007 `WITH LOCK` path (same pattern as 010).
   No role, user or PUBLIC privilege is added; 001-011 remain byte-identical.

Lock order is consistent: enqueue takes queue gate -> source dispatch -> successor
dispatch ascending -> approval -> context -> profile; correction creation locks
source dispatch before inserting a successor; issuance locks its own successor
dispatch. A new successor cannot be inserted while validation holds the source row;
issuance and validation serialize on the successor row. Later claim/arm re-run
validation, so a pending pre-existing job cannot be newly authorized after
supersession. This does not and cannot recall an already-authorized external
submission.

## Required scenario outcomes (native evidence)

All are isolated, authenticated/Srp256/ChaCha64 TCP loopback or trusted disposable
owner fixture transactions; no printer/spooler was invoked.

| Scenario | Expected database/business outcome | Observed |
|---|---|---|
| A. Enqueue commits before supersession | Job may exist as `PREPARED`; later catalog eligibility becomes 0; historical job retained. | Enqueue job committed `PREPARED`, 23 labels `PRINT_ELIGIBLE 0` after successor. |
| B. Supersession commits before enqueue | New stale enqueue rejects with `RL_CONFLICT`; no job/item created. | `scenario_b_supersession_before_enqueue`. |
| C. Overlap (two directions) | If issue transaction locks successor first, uncommitted issue op + row lock makes enqueue fail `40001`/lock conflict; if enqueue locks source/successor first, issuance conflicts and enqueue commits, then later supersession leaves pending job. | C1: enqueue lost `335544336/-913`, no job; C2: issuance lost, enqueue committed job, late supersession retained `1/PREPARED`. |
| D. Cancellation races with enqueue | Same dispatch row lock: whichever locks first wins. Cancel first -> no job and retried enqueue conflicts; enqueue first -> cancel conflicts, then commits and leaves pending job. | D1 `CANCELLED/0`; D2 `ISSUED/1` then retry -> `CANCELLED/PREPARED`. Auth supervisor path used. |
| E. Closure races with enqueue | Same as D using `CLOSE` (empty reason). | E1 `CLOSED/0`; E2 `ISSUED/1` then retry -> `CLOSED/PREPARED`. |
| F. Stale prepared following correction | Approved contract: correction **draft** alone does not supersede; committed successor **issuance** does. | F1 draft keeps 23 labels `PRINT_ELIGIBLE 1` and stale enqueue allowed; F2 successor issuance sets 0 and stale enqueue `RL_CONFLICT`, no job. |
| G. Previously queued pending at supersession | Job remains `PREPARED` (no automatic delete/cancel); claim is blocked by eligibility; supervisor may cancel remaining pending. | Job preserved; claim `RL_CONFLICT`, attempt stays `PREPARED`; supervisor cancel -> `CANCELLED`. |
| H. Supersession after ARM committed | Already-committed submission authorization cannot be recalled; finish remains accepted for that attempt. If supersession precedes ARM, ARM rejects. | H1 `SUBMITTING/1` armed survives supersession and finishes `SUBMITTED`; H2 claim then supersession then ARM -> `RL_CONFLICT` and `SUBMITTING/0`. |

## Policy requirement not resolved by existing specs

If the business wants merely creating a correction draft to block new printing of
the source immediately, that is a new policy requirement. Existing approved 011
eligibility and 012 enforce supersession only when a successor has committed
`ISSUE_OPERATION`. Scenario F documents this boundary; no automatic cancellation,
reprint or replay was added.

## Qualification limitation

Production 006 issue entry points remain ungranted and the T05A synthetic context
does not carry an approved production layout/logo. Superseding issuance tests
therefore create the committed successor state and locking transaction with the
same `DISPATCH` row lock plus `ISSUE_OPERATION`/state update shape as 006; scenario
F calls the actual protected `RL_CREATE_DISPATCH_CORRECTION`. This is native
database evidence, not Delphi runtime or physical acceptance.

# Current P05B-R2 disposition - 2026-12-21

Service result now includes `Recovery:TPrintRecoveryOutcome`, `RecoveryRequiresSupervisor` and `RecoveryEvidence`; `poDispatchSuperseded` distinguishes an ISSUED dispatch whose catalog eligibility is zero. `RecoverPending` returns typed outcomes without automatic retry/new UUID; no pending record returns `poSuccess/proNone`. `SupervisorResolveUnresolved(UUID,Fingerprint,Evidence,Action)` provides the only clearing workflow: verified supervisor, exact identity match, same DB identity, bounded non-blank evidence, fresh protected lookup, explicit verified-receipt or verified-absent action, and journal audit log before delete. `SubmitPending` rechecks supersession (including DB 012), preserves durable SUBMITTING intent, checks positive job ID/fingerprint, and treats missing/inaccessible receipt as inconclusive. Fingerprint epoch is canonical uppercase raw-aligned with server; invalid epoch is typed validation failure. Adapter error classification is numeric/conservative (no localized message matching). Details: [recovery contract](P05B-R2-recovery-contract.md), [journal durability](P05B-R2-journal-durability.md).

---

## Preserved P05B-R1 disposition (historical)

# Current P05B-R1 disposition - 2026-12-21

Implemented source contract: TPrintRequestService.Prepare validates and records a logical request; SubmitPending performs fresh protected preflight, preserves identity and enqueues; RecoverPending only reconciles; RequestStatus returns a bounded job/copy page; Cancel and Reconcile require supervisor; replacements use Prepare with one matching positive prior per selected label, one copy, confirmation and reason. DefaultPrintSelection returns entire dispatch with one copy. There is no role override or physical submission/claim method.

Typed outcomes are the twenty po-prefixed TPrintOutcome members. Generic server conflicts remain TransactionConflict; observable preflight can return QueueHeld, DuplicateOriginal or unqualified profile. Missing receipt after an attempted submit remains RecoveryRequired. Exception text never becomes a DTO. An optional controlled diagnostic interface records categories and numeric error codes.

The summary contains frozen customer/PO/product name, dispatch number, stable item/product/box/label identities, physical box numbers/totals, copies/total labels, profile/revision, stock geometry, warnings, confirmation requirement, reprint reason and qualification status. No current master data or draft preview supplies historical content. Source is not runtime-qualified.

---

## Preserved planning checkpoint record (historical)

# P05-B proposed application service contract

**Not implemented: blocked by B-DB-01.** No executable interface or class is introduced to represent the missing database catalog. This document defines the intended review contract, not a functional service inventory.

Planned responsibilities: prepare a single logical request and UUID; validate role/lifecycle/selection/proof/profile/stock/production policy; resolve seven selections; calculate physical-copy totals; derive exact Q1 fingerprint; persist/reuse pending request identity; protected enqueue; UUID receipt lookup; bounded job/copy status; supervisor cancellation, linked replacement and reconciliation; UI-independent summary. Reuse RL.PrintQueue rather than creating another queue or claim path.

Proposed value records separate dispatch UUID and numeric ID/revision, item/product/box/issued-label identities, immutable profile/template/binding/epoch, requested copies/prior attempt, normalized reason/confirmation, request UUID/fingerprint and sanitized result. Mutable input arrays must be copied into the prepared command. Persist the complete command and principal/database identity before enqueue, not just the UUID. A changed selection, count, reason, profile or binding with the same UUID is a fingerprint conflict, not a new logical request.

Typed application outcomes required after implementation: Success, ValidationFailed, EmptySelection, InvalidRange, InvalidCopyCount, DuplicateOriginal, IdempotentReplay, FingerprintConflict, PermissionDenied, MissingImmutableProof, InvalidBitmap, UnqualifiedPrinterProfile, IncompatibleStock, DispatchCancelled, QueueHeld, DatabaseUnavailable, TransactionConflict, CommitOutcomeUnknown, SupervisorApprovalRequired and RecoveryRequired. Do not claim exact classifications where the current DB returns ambiguous RL_CONFLICT; B-DB-02 remains explicit. No raw SQL, parameter dump, credential or agent fence belongs in user-facing results. Controlled diagnostics must be injected, bounded and redacted.

Authorization is derived from the verified credential-bound session, never a caller role/actor override. Operator/supervisor may create originals and retrieve visible status. Supervisor alone may cancel remaining copies, authorize linked replacements and reconcile UNKNOWN. Administrator and agent do not become operators through this service. Enqueue is not claim or physical submission. A supervisor-visible receipt is not automatically the supervisor's idempotent replay.

Summary plan: frozen dispatch/customer/PO context, selected product/item identities and names, distinct physical boxes, copies per label and expanded total, bound printer profile/revision, stock dimensions, selection warnings, qualification known/unknown status, additional-copy confirmation requirement and replacement reason. Box quantities remain immutable. Use frozen issued fields; current customer/master text from dispatch searches cannot silently replace historical snapshot fields. No Print Center UI is included.

Production issue and printing remain disabled. Source authorization does not create approvals, activate publication, register an agent or permit role substitution. No mock return value may stand in for an absent production capability.

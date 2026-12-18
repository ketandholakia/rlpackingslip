# ADR-012 Dispatch list and terminal business transitions

Status: Phase 3 source implementation complete for the requested dispatch lifecycle workflows. Qualification remains pending.

## Decision

Migration 007 adds a bounded, protected dispatch query for operators and supervisors. It lists all four dispatch states, filters inclusively by dispatch date and by customer code/name, PO text, product code/name and state, and pages up to 100 rows newest ID first. The customer display uses the current master and the product filter uses saved item snapshots, with a master fallback for legacy items. Issued snapshots remain the historical content authority. Exact UUID lookup is available for a stable identity independent of the list's filters.

Supervisors alone can cancel a DRAFT or ISSUED dispatch with a nonblank reason, or close an ISSUED dispatch explicitly. The application prepares an operation token from the selected state and revision. The protected procedure locks the exact dispatch, checks the actor, expected state and revision, verifies issue existence for issued transitions, and commits the state, incremented revision, immutable transition record and audit event together. Exact token replay returns the original committed result. Mismatched parameters or another operation against a changed revision conflict. The resolver locks the same dispatch, so an absent token is accompanied by authoritative current state and revision. The desktop retains unresolved requests and offers explicit reconciliation before another lifecycle action.

The supervisor desktop publishes a bounded local recovery record under the Windows user's LocalAppData directory before starting a lifecycle operation. It retains the exact request and reason across a restart. A hashed database GUID and credential-target key isolate the file to its profile without exposing credentials. An exclusive operation lease prevents another desktop instance from clearing the record before the initiating instance completes submission. The journal uses a flushed, atomic file publication and clears only the exact acknowledged or resolved record. Loading or resolving the record never automatically resubmits an action.

Revoke the old 002 header-only cancellation execution grant from the supervisor role at 007. Retain the existing `RL_DRAFT_CANCELLATION` rows and show their historical cancellation reasons alongside the new immutable transition records. Cancellation and closure preserve the dispatch aggregate, issues, labels and print history. Queue cancellation, claim policy and physical submission remain in Phase 5's print workflow. Closure is a business action independent of printing status.

## Verification

T03 must verify list filtering, exact selection and bounded cursor pagination, roles, stale and overlapping lifecycle attempts, cancellation reason rules, allowed state transitions, token replay and reconciliation, legacy reason preservation and unchanged issued/print history. The tests use only the dedicated disposable fixture. Migration 007 requires the same verified backup and restore evidence, a fresh 001–007 rehearsal and upgrades through 007 from matching earlier inventories.

# ADR-010 Automatic dispatch numbering and transactional draft persistence

Status: Phase 3 source implementation authorized. Database and Delphi qualification remain pending.

## Decision

The operator confirmed that PO number and date may be absent on a draft, both are required at issue, dispatch numbering is automatic, and partial rolls require explicit confirmation. Use the existing Firebird `DISPATCH_NUMBER_SEQ` to assign a human number at first save in the form `D-<sequence>`. The sequence can have gaps after rollback or collision with legacy numbers. Keep the number unchanged on edits. The UUID remains the operation-independent draft identity.

Persist a complete draft using transaction-scoped staging relations and a protected save procedure that checks the active operator or supervisor, master ownership/revisions, draft revision, line identities, component totals and partial confirmation. Preserve existing line and box identifiers when their identities are retained. Assign UUIDs to pre-existing item records as part of the migration and leave historical issue snapshots untouched. Keep optional PO date as SQL NULL, and use an empty string for absent PO number. The issued snapshot schema continues to require both PO fields.

Migration 005 also introduces an owner-provisioned positive limits row and a protected correction operation. No default production limits are inserted. The correction operation uses its own UUID, clones an existing issued dispatch with independently assigned dispatch, item and box identities, stores the original link and required reason, and returns the existing draft for an exact replay. The source remains unchanged. The older header-only procedure's application grants are revoked at version 005 so native edits use the complete-save boundary.

The source-only application uses a per-attachment repository on the existing verified FireDAC connection factory. Native privileges permit staging rows and executing authorized procedures. Only protected operations can modify durable dispatch tables. Acknowledged saves return the database-generated dispatch number and committed revision. On uncertainty, reload the exact UUID and reconcile before any repeat operation.

## Verification

T03 must verify fresh and upgrade migrations, preserved legacy identities and issued content, concurrent automatic numbers, complete saves and rollback, native grants, missing PO drafts and issue denial, stable numbering across edits, partial confirmation, and correction/issue idempotency. No production migration or live printing is authorized by this decision.

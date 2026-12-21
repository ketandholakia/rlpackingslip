# Current P05B-R2 disposition - 2026-12-21

Forward 012 keeps the exact 011/009 signature of `RL_PRINT_VALIDATE(P_LABEL BIGINT, P_DISPATCH BIGINT, P_REV INTEGER, P_PROFILE BIGINT, P_VERSION INTEGER, P_BINDING CHAR(64)) RETURNS FROZEN_PROFILE BLOB SUB_TYPE TEXT`, `SQL SECURITY INVOKER`, now locking source + successor dispatches and rejecting committed supersession; existing grants are preserved byte-for-set. 012 also adds only `GRANT UPDATE (REVISION) ON DISPATCH TO PROCEDURE RL_RESOLVE_DISPATCH_TRANSITION;` (module-only `WITH LOCK` privilege; no role/user/PUBLIC expansion). Adapter error classification now uses numeric codes only: `335544352` permission, `335544336/335544345/335544451` transaction conflict, conservative `335544517` user-exception conflict, unknown database unavailable; no localized `E.Message` substring mapping. `RL_PRINT_ENQUEUE` requires positive returned `JOB_ID` and matching fingerprint before commit. Catalog/enqueue/claim eligibility all pass through 012 validation. See [supersession review](P05B-R2-supersession-review.md).

---

## Preserved P05B-R1 disposition (historical)

# Current P05B-R1 disposition - 2026-12-21

Implemented adapter: RL.FireDACPrintRequests. Catalog/filter/UUID scalars are parameterized; nullable filters/prior bind explicit SQL NULL with ftLargeint Clear/Bound, never magic negative identities. Existing 008 proof retrieval is reused. Procedures without SUSPEND (RL_READ_PRINT_BINDING_V1, RL_PRINT_LOOKUP_V1 and the 009 writable procedures) are invoked through one TFDStoredProc helper with fiMeta; nullable output parameters are checked before reading. 009 GTT inserts plus ENQUEUE are one explicit read-committed transaction. Receipt/job/copy reads are independent rollback-only transactions; cancellation and reconciliation are separate explicit transactions. Module helpers, fencing, claim and physical procedures are not exposed.

New 011 signatures:

- RL_READ_ISSUED_CATALOG_V1 inputs: `P_UUID CHAR(36), P_ITEM BIGINT, P_PRODUCT BIGINT, P_AFTER_LINE INTEGER, P_AFTER_BOX INTEGER`. Outputs: `DISPATCH_ID BIGINT, DISPATCH_UUID CHAR(36), DISPATCH_NUMBER VARCHAR(60), DISPATCH_REVISION INTEGER, DISPATCH_STATE VARCHAR(16), ITEM_ID BIGINT, LINE_NO INTEGER, PRODUCT_ID BIGINT, BOX_ID BIGINT, BOX_NO INTEGER, BOX_TOTAL INTEGER, LABEL_ID BIGINT, ISSUE_ID BIGINT, TEMPLATE_VERSION_ID BIGINT, PROFILE_ID BIGINT, PROFILE_REVISION INTEGER, PRINT_ELIGIBLE SMALLINT, HAS_PRINT_HISTORY SMALLINT`.
- RL_READ_PRINT_BINDING_V1 inputs: `P_UUID CHAR(36), P_BINDING CHAR(64)`. Outputs: `ON_HOLD SMALLINT, BINDING_APPROVED SMALLINT, BMP_HEADER CHAR(124), BMP_SIZE INTEGER`.
- RL_PRINT_LOOKUP_V1 inputs: `P_UUID CHAR(36)`. Outputs: `JOB_ID BIGINT, FINGERPRINT CHAR(64), JOB_STATE VARCHAR(20), JOB_EPOCH CHAR(36), IS_REQUESTER SMALLINT`.

All new readers grant EXECUTE only to RL_OPERATOR/RL_SUPERVISOR and validate active actor. Receipt null JOB_ID means no visible receipt, not proof of rollback. BIGINT maps Int64, INTEGER Integer, CHAR/VARCHAR string and SMALLINT flags Boolean. STATUS retains nullable prior/disposition/timestamps; the DTO omits fences, generations, spool IDs and queue routing. No migrations 001-010 changed. Historical signatures listed below remain exact.

---

## Preserved planning checkpoint record (historical)

# P05-B protected procedure mapping

Reviewed existing signatures only; no adapter is implemented and no new callable database surface is invented. Inputs/outputs below are extracted from immutable migration 009. 010 adds module locking grants to master/draft procedures and introduces no print-request entry point.

## RL_PRINT_ENQUEUE

Inputs: `P_UUID CHAR(36), P_EPOCH CHAR(36), P_DISPATCH BIGINT, P_REV INTEGER, P_PROFILE BIGINT, P_VERSION INTEGER, P_BINDING CHAR(64), P_PURPOSE VARCHAR(12), P_REASON VARCHAR(500), P_CONFIRMED SMALLINT DEFAULT 0`.

Outputs: `JOB_ID BIGINT, FINGERPRINT CHAR(64)`.

## RL_PRINT_LOOKUP

Inputs: `P_UUID CHAR(36)`.

Outputs: `JOB_ID BIGINT, FINGERPRINT CHAR(64), JOB_STATE VARCHAR(20), JOB_EPOCH CHAR(36)`.

## RL_PRINT_STATUS

Inputs: `P_JOB BIGINT, P_AFTER BIGINT`.

Outputs: `JOB_ID BIGINT, LABEL_ID BIGINT, COPY_NO INTEGER, ATTEMPT_ID BIGINT, OUTCOME VARCHAR(20), PRIOR_ID BIGINT, DISPOSITION VARCHAR(20), ON_HOLD SMALLINT, FENCE_TOKEN CHAR(36), GENERATION_NO BIGINT, DOCUMENT_TAG VARCHAR(255), SPOOL_ID BIGINT, QUEUE_NAME VARCHAR(255), UPDATED_UTC TIMESTAMP`.

## RL_PRINT_CANCEL

Inputs: `P_JOB BIGINT, P_EPOCH CHAR(36), P_REASON VARCHAR(500)`.

Outputs: `none`.

## RL_PRINT_RECONCILE

Inputs: `P_ATTEMPT BIGINT, P_EPOCH CHAR(36), P_DECISION VARCHAR(20), P_REASON VARCHAR(500)`.

Outputs: `none`.

## Roles, nulls and transaction semantics

ENQUEUE, LOOKUP and STATUS: RL_OPERATOR/RL_SUPERVISOR, active native actor. CANCEL and RECONCILE: RL_SUPERVISOR only. No role parameter exists. ENQUEUE's P_CONFIRMED defaults to 0; client should bind it explicitly. Stage each TPrintSelection in transaction-private RL_PRINT_SELECTION (LABEL_ID BIGINT, COPIES INTEGER, PRIOR_ID BIGINT nullable); missing prior binds SQL NULL, never a fabricated attempt. The application has INSERT on this GTT only, not persistent table DML or general DELETE staging rights.

ENQUEUE returns JOB_ID/FINGERPRINT and preserves server owner/fingerprint conflict rules. LOOKUP may return null fields when no visible row exists; test nullness explicitly and treat absence after uncertain commit as inconclusive. STATUS P_JOB may be SQL NULL (all visible jobs), P_AFTER is a nonnegative exclusive attempt ID cursor; at most 100 rows ordered by attempt. PRIOR_ID, DISPOSITION, FENCE_TOKEN and receipt fields can be null. A zero-row result does not reveal the queue hold. Do not expose FENCE_TOKEN to normal application DTOs. CANCEL/RECONCILE return no receipt record; business rejection is an exception, not an invented boolean success. RECONCILE decisions are NO_REPRINT/REPLACE with nonblank bounded reason, against UNKNOWN under hold. Cancellation affects remaining PREPARED only.

Every write is owned by the repository transaction, never UI event code. Parameter names/types must be checked when a real adapter is written, with explicit commit/rollback and no ambiguous retry. Physical claim/read/arm/finish/receipt, agent heartbeat, hold release and administrator rotate are outside these application service mutation responsibilities. No agent or Windows backend is implemented.

## Existing protected reads and blocker

008 RL_LIST_ISSUED_SLIP_ITEMS(P_UUID CHAR(36)) returns ITEM_ID BIGINT, LINE_NO INTEGER, BOX_COUNT INTEGER. RL_READ_ISSUED_SLIP(P_UUID CHAR(36), P_ITEM_ID BIGINT, P_BOX_NO INTEGER) returns LABEL_ID, TEMPLATE_VERSION_ID, PROFILE_ID BIGINT; PROFILE_REVISION INTEGER; FIELDS_JSON, TEMPLATE_JSON, PROFILE_JSON text BLOBs; FIELDS_HASH/PROOF_HASH CHAR(64); PROOF_BYTES binary BLOB. Both roles may read historical ISSUED/CLOSED/CANCELLED snapshots; this is not enqueue authorization. Neither returns PRODUCT_ID.

007 RL_SEARCH_DISPATCHES can resolve dispatch headers and filter product text; it cannot resolve per-item product identity. 005 RL_LOAD_DISPATCH_DRAFT exposes product identity only for DRAFT. Required issued-product catalog is missing. RL_PRINT_VALIDATE/ELIGIBLE/GATE/AGENT_CHECK/REFRESH are internal helpers, never a workaround for missing public reads. No base-table role grant or module-only procedure call may be added in the client.

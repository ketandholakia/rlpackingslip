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

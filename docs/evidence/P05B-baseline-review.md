# Current P05B-R1 disposition - 2026-12-21

The planning checkpoint is 659b45d5270129584aa51c218cc94fccb0010c6d (16 explicitly reviewed paths), following documentation scope checkpoint a99febb0d96e3770b814a818c3d5743cba99f02c. No unrelated changes were staged. Current source builds on protected migration 011, preserving all accepted 001-010 bytes and evidence. The former B-DB-01 gate is resolved; B-DB-02 retains conservative error classification and B-DB-03 now has a protected approval observation.

---

## Preserved planning checkpoint record (historical)

# P05-B baseline review

Source-only authorization accepted. Documentation correction commit: a99febb0d96e3770b814a818c3d5743cba99f02c (three reviewed documentation paths only). Development branch: codex/phase-05b-print-request-services. Parent preserved source checkpoint: fda4a25e69567f6df47d02d962f6e9a0e6dd82fc. No unrelated working-tree changes were present or staged. No P05-B implementation commit is authorized by this review.

Accepted evidence remains 88/88 native outcomes, 225/225 authenticated SQL outcomes (31 permitted, 194 denials), 10/10 concurrency and 3/3 ownership checks. Migrations 001–010 and historical/candidate hashes remain unchanged. All 67 P05-A Delphi tests and the 109 earlier-phase tests remain runtime-unexecuted. Production issue/printing remain disabled. Toolchain discovery was not repeated and is not the source-implementation blocker.

Read/reused: README and AGENTS; architecture, dispatch, data, rendering, printing, security, testing and acceptance specifications; ADR-002/013/014/015/016; P05 plan/state machine/failure matrix/security review; P05-A database/transaction/grant contracts; R2B/R3 exits and source checkpoint; active migrations and existing application/FireDAC interfaces. Actual source layers are application/infrastructure/presentation/app/printagent/migrate; src/domain does not currently exist.

## Confirmed blocker B-DB-01

Individual-product selection requires authoritative mapping from selected issued item/box/label to stable PRODUCT_ID. Migration 008's RL_LIST_ISSUED_SLIP_ITEMS returns ITEM_ID, LINE_NO, BOX_COUNT only. RL_READ_ISSUED_SLIP returns label/template/profile/frozen JSON/proof fields, but no PRODUCT_ID. Their existing Delphi IIssuedSlipReader/TIssuedSlipItem/TIssuedSlipSnapshot mirror those omissions (RL.DispatchWorkflow and RL.FireDACDispatchDrafts).

RL_LOAD_DISPATCH_DRAFT returns product identity but explicitly requires STATE_CODE='DRAFT'; it is not an issued-data reader. RL_SEARCH_DISPATCHES filters on product text and returns dispatch headers, not per-item product identity. The issued-label JSON schema stores labelName but no productId. A display name cannot identify a product: different products can share names, product masters can change, and one product can appear on several dispatch lines. Direct table SELECT grants are not available to ordinary application roles to fill the gap. No existing protected role-callable reader inspected provides the missing issued item-to-product relationship.

Implementing a product selection repository now would require invented outputs, trusting caller-supplied relationships, matching display names or unauthorized SQL. The operator explicitly prohibits hiding a missing capability behind an invented interface and prohibits modifying migrations. This is an architectural blocker under the implementation-plan gate, so services/adapters and their mock fixtures were not introduced. The [forward read proposal](P05B-protected-read-gap-proposal.md) is documentation only.

## Related gaps, separate from the decisive blocker

B-DB-02: 009 reports multiple distinct failures as RL_CONFLICT (held queue, duplicate original, changed binding/revision and others). LOOKUP disambiguates some UUID/fingerprint cases but STATUS cannot expose a held empty queue through zero result rows. Exact QueueHeld/DuplicateOriginal/UnqualifiedPrinterProfile classification cannot be invented from an ambiguous exception. Use conservative TransactionConflict/RecoveryRequired unless a reviewed structured read/denial contract is provided.

B-DB-03: 008 exposes frozen profile/template/proof bytes, not the owner-controlled RL_PRINT_APPROVAL binding/revocation/renderer evidence. Existing bitmap/stock validators are reusable; a JSON qualified flag is not independent approval. RL_PRINT_VALIDATE remains module-only and authoritative inside enqueue. Any separate client eligibility/qualification summary must state unknown or use an approved protected read contract; never grant access to the helper or synthesize approval.

The gate concerns required functionality and protected data access, not an authorization to change the qualified database or to proceed to P05-C.

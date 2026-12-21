# Current P05B-R1 disposition - 2026-12-21

Proposal disposition: reviewed independently and implemented as forward migration 011 with versioned outputs. Product identity comes from issued label/box/item relationships; new item/box guards prevent reassignment after issuance. No current product master name or active flag supplies historical evidence. Existing 008 consumers are preserved. The actual implemented contract and native results supersede this planning proposal; see P05B-R1-reader-contract.md and P05B-R1-native-qualification.md.

---

## Preserved planning checkpoint record (historical)

# P05-B separate forward read-contract proposal

Status: proposal only, not approved schema, not executable SQL, not a new repository capability. No migration file, version reservation, checksum change, grant or database operation is introduced. Accepted 001–010 stay immutable.

A future separately reviewed forward migration (011 is only a possible next identifier) should supply a bounded invoker-secured issued selection catalog. Final names/signatures must be reviewed against the database package before any Delphi interface is implemented. It should bind every row to one requested dispatch UUID/ID and expected revision and expose stable item ID/line UUID, product ID, frozen product code/name, stable box ID/number, issued label ID and matching template/profile revisions. Return an explicit continuation/truncation indication and deterministic item-line/box/label ordering. Preserve duplicate product appearances as separate items. Never resolve a box by display number alone. Return no live master substitution for frozen text and no proof token/agent fence.

Require the existing active operator/supervisor checks; procedure-scoped SELECT only, with no new base-table user/role grants. Recheck lifecycle eligibility during enqueue; a read cannot authorize later printing. Caller-selected item/product/box identities must be server-scoped to that dispatch; rows for closed/cancelled historical preview must not imply enqueue eligibility.

Consider a separate narrowly scoped qualification/queue readiness projection that reports actual binding/active-revocation/profile/renderer evidence and an explicit held empty queue. It must never register approvals or alter holds. If structured denial outcomes are added, use stable reviewed reason codes without exposing credentials, internal SQL or fencing material. Enqueue remains authoritative under races, and generic failures remain conservative when no exact reason is observable.

LOOKUP permits supervisor visibility of other users' receipts; visibility alone is not proof that an enqueue was originally owned by the current actor. Preserve journal actor/database/epoch binding during reconciliation; consider an explicit requester-match result in any reviewed receipt extension rather than guessing ownership. Existing server ownership checks must remain intact.

Before adoption: architecture/security/compatibility review, migration ID and checksum, verified backup and copy rehearsal, fresh/upgrade and rollback/recovery tests, exact grant/dependency inspection, authenticated negative product/foreign-dispatch/role/empty-hold cases, immutable snapshot checks and affected concurrency tests. These executions are not authorized in current P05-B. After a real protected contract is available, implement the adapter against its exact signature and resume source-only service work. Do not mock a proposed API into apparent completion.

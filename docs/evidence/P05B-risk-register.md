# Current P05-C disposition - 2026-12-21

P05-C adds hardware-neutral printer backend/clock/failure/barrier/recovery ports
and test-only deterministic mock printer/queue infrastructure; no production
composition root selects the mock and no migration changes. See
[P05C risk register](P05C-risk-register.md), [backend contract](P05C-backend-contract.md)
and [recovery contract](P05C-recovery-contract.md). Prior P05-B risks remain
historical; runtime qualifications remain open.

---

## Preserved P05B-R2 disposition (historical)

# Current P05B-R2 disposition - 2026-12-21

B-DB-01 remains resolved by 011. **R2-01 supersession-versus-enqueue gap is closed by forward 012**: `RL_PRINT_VALIDATE` now locks source plus successor dispatches and rejects committed successor issuance for enqueue and later claim/ARM eligibility; native 011 baseline defect reproduced and 012 scenarios A-H/6 overlaps passed. **R2-02 pre-existing authenticated lifecycle lock gap** (`RL_RESOLVE_DISPATCH_TRANSITION` `WITH LOCK`) is closed by one module-only grant in 012; no role/user/PUBLIC expansion. B-DB-02 keeps conservative numeric error mapping (`MapPrintDatabaseErrorCode`; no localized message matching). B-ID-01/self-requester and journal scope binding preserved. **B-REC-01 hardened**: typed recovery outcomes + supervised, evidence-audited `SupervisorResolveUnresolved`/`ClearWithEvidence`; inaccessible receipt is never proof of failure; no automatic reprint/replay/new UUID. R2-03/09 journal strict typed loader, unique temp, flush/move, cleanup and audit log; Windows runtime durability still pending. Supersession cannot recall already-committed ARM/external printer operations. B-QUAL-01 remains open for all Delphi/runtime work.

---

## Preserved P05B-R1 disposition (historical)

# Current P05B-R1 disposition - 2026-12-21

Current disposition: B-DB-01 resolved by 011 stable product/item/box catalog and identity guards; B-DB-03 protected preflight now observes owner-controlled approval/profile binding; B-ID-01 resolved in source and native receipt tests by IS_REQUESTER. B-DB-02 remains conservative for ambiguous RL_CONFLICT. B-REC-01 is fail-closed pending recovery, never a reason for automatic replay. B-SUM-01 uses frozen content. B-QUAL-01 remains open for all Delphi runtime work.

Additional risks: filesystem journal durability/ACL/concurrent-process qualification pending; credential-provider principal changes are checked inside enqueue; empty/invisible readback may require manual reconciliation and block future logical requests; concurrent supersession versus enqueue has no new server lock in this reader migration and needs qualification/decision before production. Catalog flags are preflight observations. Native loopback qualification is not LAN. No production activation follows source completion.

---

## Preserved planning checkpoint record (historical)

# P05-B risk register

| ID | Risk / evidence | Required handling |
|---|---|---|
| B-DB-01 | Protected issued readers lack PRODUCT_ID; draft product reader refuses issued state | Blocking architecture gate. Review forward protected issued catalog; do not invent port/results, use names as IDs, or read base tables without grants. |
| B-DB-02 | Generic RL_CONFLICT conflates held queue/duplicate original/revision/binding failures | Keep error classification conservative; review structured readiness/denial capability before promising precise outcomes. |
| B-DB-03 | Independent approval binding/renderer state not exposed to request preflight | Do not treat JSON qualified bit or caller evidence as authority. Preserve server ENQUEUE validation and default production restrictions. |
| B-ID-01 | Supervisor LOOKUP can see another user's receipt | Visibility is not requester ownership; bind pending journal to actual principal/database/epoch; do not claim replay without evidence. |
| B-REC-01 | Ambiguous commit plus invisible/missing receipt | Retain UUID/immutable command and return recovery-required; no automatic retry or replacement UUID. |
| B-SUM-01 | Dispatch header searches can include current customer data | Build historical content/summary from frozen issue snapshots; no current-master substitution. |
| B-QUAL-01 | Toolchain/runtime acceptance deferred | No discovery, compilation, DUnitX/database/server execution. Static source facts are not runtime evidence. |

No existing qualification result is withdrawn. New application code/tests are not authored while the architecture gate is open. Production issue/printing remain disabled; no P05-C or backend/UI work is authorized.

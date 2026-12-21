# Current P05B-R2 disposition - 2026-12-21

Current inventory: **279 authored Delphi methods, zero executed** = previous 250 preserved (109 earlier +67 P05-A +49 application +25 reader) + **29 new** `RL.PrintRequestHardeningTests` methods. Unit 222 / integration 57; P05 total 170 (67 P05-A +103 P05-B); foundation guard updated to 222. New methods cover superseded preflight/submit, proof classification, epoch/fingerprint, numeric error mapping, typed recovery outcomes, supervisor authorization/evidence/actions/fresh lookup/cross-DB/DB-unavailable, and 8 real file-journal corruption/version/UUID/fingerprint/isolation/evidence/clear/downgrade tests. Native final: existing 134 + new 34 =168 PASS/0 FAIL/0 SKIPPED. See [native results](P05B-R2-native-regression-results.md) and [exit review](P05B-R2-exit-review.md). Delphi execution remains deferred.

---

## Preserved P05B-R1 disposition (historical)

# Current P05B-R1 disposition - 2026-12-21

Current inventory: 49 application methods in RL.PrintRequestTests and 25 reader methods in RL.IssuedLabelCatalogTests, registered in RadheFoundationTests. Each of the 49 case names in the historical table below now has one corresponding application test method (the rows are no longer merely planned). Existing P05-A 67 preserved; new application 49; new reader 25; P05 total 141. Entire application 250 = 193 unit + 57 integration, including 109 earlier-phase methods. All Delphi execution is deferred; no discovered or passed count is claimed.

Native 011 qualification: 54 reader/migration + 71 queue + nine race outcomes = 134 passed, zero failed/skipped. See P05B-R1-regression-results.md for cohort boundaries and P05B-R1-native-results.json for every reader outcome. Deferred Delphi execution must verify exact named inventory, not just a positive count.

---

## Preserved planning checkpoint record (historical)

# P05-B test matrix — planned, not authored

Architectural gate B-DB-01 stopped implementation. **No new Delphi test source or fixture exists.** The 49 cases below are a meaningful implementation backlog, not executed or authored tests and not a claim to satisfy the requested >=40 new test-source target.

Previous P05-A: 67 authored, zero executed (preserved). New P05-B: 0 authored, 0 executed. Current P05-scoped authored total: 67. Complete application inventory remains 176 = 119 unit + 57 integration, with 109 earlier-phase methods separate. Runtime discovery is unmeasured. No DUnitX fixture registration was modified. After the protected contract is approved, implement/register >=49 new cases and then update runner guards/inventories; do not pre-count these rows.

| Planned case | Behavior / expected assertion |
|---|---|
| Selection-01 CompleteDispatch | All eligible issued labels included; reject truncation |
| Selection-02 SelectedItems | Verify each item belongs to dispatch |
| Selection-03 SingleProduct | Stable product ID resolves matching distinct items; blocked contract required |
| Selection-04 SingleBox | Resolve item-qualified box to issued label |
| Selection-05 MultipleBoxes | Deterministic unique selection |
| Selection-06 ValidRange | Inclusive bounded range within explicit item |
| Selection-07 ReversedRange | InvalidRange without mutation |
| Selection-08 EmptySelection | EmptySelection without allocation |
| Selection-09 DuplicateSelection | Reject duplicate label identity |
| Selection-10 SameBoxNumberDifferentItems | Keep item A/01 and item B/01 separate |
| Selection-11 ForeignDispatchBox | Reject cross-dispatch identity |
| Selection-12 MissingBoxIdentity | Reject missing identity |
| Selection-13 RangeGap | Reject absent box inside range |
| Selection-14 OverlappingModes | Reject repeated label selected through two modes |
| Copies-01 DefaultCopies | One physical copy per selected label |
| Copies-02 ConfirmedAdditionalCopies | Count copies without changing box quantity |
| Copies-03 MissingCopyConfirmation | Reject copies above one |
| Copies-04 ZeroCopies | InvalidCopyCount |
| Copies-05 NegativeCopies | InvalidCopyCount |
| Copies-06 MaximumCopies | 100 allowed with confirmation |
| Copies-07 ExcessiveCopies | 101 rejected |
| Copies-08 ExpandedAtLimit | 10000 allowed before bounded allocation |
| Copies-09 ExpandedOverLimit | 10001 rejected before allocation |
| Copies-10 IntegerOverflowInput | Reject overflowing/unrepresentable input without multiplication/allocation |
| Immutable-01 ValidIssuedProof | Verify label/template/profile/field/proof hashes |
| Immutable-02 MissingProof | MissingImmutableProof |
| Immutable-03 CorruptedBitmap | InvalidBitmap |
| Immutable-04 BadProofChecksum | Reject altered bytes/hash |
| Immutable-05 IncompatibleStock | Reject geometry/profile mismatch |
| Immutable-06 UnqualifiedRenderer | Independent renderer evidence required |
| Immutable-07 UnqualifiedPrinter | No authority from caller qualified flag |
| Immutable-08 CancelledDispatch | DispatchCancelled before enqueue |
| Immutable-09 ClosedDispatch | Historical preview does not authorize enqueue |
| IdentityRecovery-01 IdenticalUUIDFingerprint | Same original receipt for proven replay |
| IdentityRecovery-02 UUIDFingerprintMismatch | FingerprintConflict |
| IdentityRecovery-03 NumericLabelOrdering | Equal Q1 for equivalent reordered selections |
| IdentityRecovery-04 RegionalInvariantUTF8 | Same decimal/UTF8/space-trim serialization across locales |
| IdentityRecovery-05 DuplicateOriginalUUIDs | Authoritative rejection despite different UUID |
| IdentityRecovery-06 UnavailableBeforeEnqueue | DatabaseUnavailable; no request mutation |
| IdentityRecovery-07 ConnectionLostDuringCommit | Preserve UUID and command; no automatic retry |
| IdentityRecovery-08 ExistingReceiptReconciled | Verify fingerprint/epoch and actor binding |
| IdentityRecovery-09 LookupUnavailable | RecoveryRequired; no new UUID |
| IdentityRecovery-10 LookupAbsentOrInvisible | Absence is inconclusive; no replay |
| Authorization-01 UnauthorizedReprint | Operator denied before mutation and server authoritative |
| Authorization-02 AuthorizedReplacement | Supervisor reason/prior link/confirmation preserved |
| Authorization-03 MissingReplacementReason | Reject blank/control-character reason |
| Authorization-04 QueueHeld | No enqueue authority; precise outcome only with observable contract |
| Authorization-05 SupervisorReconciliation | Separate bounded transaction, no auto replacement |
| Authorization-06 RoleSubstitution | No caller-selected role/actor; admin/agent cannot impersonate operator |

Mocks must model real approved procedure/repository contracts, transactional rollback and durable commit uncertainty, not a proposed catalog presented as implemented. Test pending command immutability and same UUID after reconnect, no role substitution or print/claim calls, bounded allocation and error redaction. Actual FireDAC parameter/nullable/error behavior and race effects remain separate future runtime tests. Original 67 cases may not be disabled or renamed away to compensate for missing new coverage.

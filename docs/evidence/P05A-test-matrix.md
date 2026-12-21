# T05-A automated source inventory

> [R1 exit review](P05A-R1-exit-review.md)
> The 49 Delphi methods remain unexecuted. Separate R1 diagnostic coverage includes 71 native contract checks (19 positive and 52 expected denials), nine overlapping races, catalog/grant checks, backup, upgrade, injected failure and restore. The exact chain is blocked. See [native cases](P05A-R1-authorization-results.md) and [races](P05A-R1-concurrency-results.md).

All 49 methods are authored and unexecuted. The [unit fixture](../../tests/unit/RL.PrintQueueTests.pas) tests selection limits without Firebird. The [integration fixture](../../tests/integration/RL.T05AFirebirdTests.pas) uses real FireDAC attachments when separately authorized. No spooler API is linked into this fixture.

| Scope | Cases |
|---|---|
| RL-115 pure, 13 | OneByDefault, ExplicitCopies, Empty, Duplicate, ZeroID, NegativeCopies, ExcessCopies, Unconfirmed, MissingLink, UnexpectedLink, BlankReason, Replacement, ExpandedLimit |
| I01 migration, 2 | FreshThroughNine, UpgradeEightPreservesProof |
| I02 request, 8 | DefaultCopy, EmptySelection, InvalidUUID, SameUUID, ChangedFingerprint, DuplicateOriginal, ConcurrentOriginals, ConcurrentMatchingToken |
| I02 bounds and immutable inputs, 8 | ZeroCopies, TooManyCopies, ExtraCopiesNeedConsent, ConfirmedExpansion, MissingBitmap, MalformedMatchingHash, TamperedProof, UnknownProfileBinding |
| I01/I05 rollback and privilege, 6 | ForeignLabelRollsBackBatch, ExplicitRollback, DisabledPrincipal, UnassignedAgent, ForbiddenMutations, LegacyBypassDenied |
| I03/I04 claim and cancellation, 7 | WrongGeneration, WrongEpoch, OverlappingClaims, CancelWins, ClaimWins, HeldArmDenied, StaleFenceAndGeneration |
| RL-117 I04–I07 evidence and recovery, 5 | ArmOnceAndSeparatePhysical, UnknownNoReplay, SupervisorReplacement, RestoreRotationHoldsOldWork, ExpiredHeartbeatRequiresIsolation |

## Disposable rehearsal setup for a later authorization

Use the existing T01 verified client, local profiles, Credential Manager and maintenance evidence conventions. Use five distinct GUIDs on isolated loopback aliases with a nondefault port, no production identities, and new local XML output. Configure a UTF8 INI section [T05A]. Each profile key points to a local profile with the correct GUID and role. Owner profiles use a named non-SYSDBA owner without a role. Set PackageRoot, FreshOwnerRecovery and UpgradeOwnerRecovery to the approved local package and matching evidence files.

| Alias | Profile keys and starting point |
|---|---|
| RL_T05A_FRESH | FreshOwner. Empty migration ledger and no application schema. |
| RL_T05A_UPGRADE | UpgradeOwner. Verified restored 008 with T05A-issue.sql sentinel and open gate. Record and verify backup before upgrade. |
| RL_T05A_RUNTIME | RuntimeOwner, Operator, Supervisor, Agent, Admin, Disabled, OtherAgent. Isolated 009 with T05A-issue.sql then T05A-ready.sql. |
| RL_T05A_RESTORE | RestoreOwner, RestoreSupervisor, RestoreAgent, RestoreAdmin. Independent 009 copy of initial ready fixture. Keep inaccessible to real agents. |
| RL_T05A_STALE | StaleOwner, StaleSupervisor, StaleAgent. Independent 009 ready fixture followed by T05A-stale.sql. |

Each SQL fixture in tests/integration is a single synthetic DSQL block for an owner transaction, outside the migration package. Commit fixtures separately. Provision only synthetic logins T05_OPERATOR, T05_SUPERVISOR, T05_ADMIN, T05_AGENT, T05_OTHER and T05_DISABLED with corresponding roles. OtherAgent shares the agent role without designation. Disabled has the operator role with inactive application mapping. The miniature BMP and empty JSON are database-only test data. They confer no real approval.

After toolchain and database approval, run RadheFoundationTests and RadheT05AIntegration --disposable <local-scenario.ini> <new-local-report.xml> on Win64. Run serially against reset fixtures. Several tests commit durable changes. Restore a clean verified set before repeating. Capture XML, exact commands, build paths, native exceptions and SQLSTATE, ledger, effective permissions and before/after proof and audit comparisons. The overlapping-transaction cases use independent no-wait attachments with the winner held open. They do not cover real LAN loss. The restore test exercises the interlock on a historical fixture. Actual native backup/restore, process termination, network and hardware tests remain separate.

## R2 candidate regression evidence

The separately pinned correction candidate repeated all 71 native checks and nine races, and added 005 interruption recovery. These runs use exact repository candidate sources. The active package and all 49 Delphi cases remain unqualified. Baseline governance is unresolved. See [R2 exit](P05A-R2-exit-review.md).

## P05-A-R2B activation

All 49 prior P05-A methods remain. Added 16 stage migration and two parser methods, bringing this scoped inventory to 67 authored and unexecuted Delphi tests. Active native qualification completed 71 contracts, nine overlaps and eight stage outcomes. See [regressions](P05A-R2B-regression-results.md).


## R3 current inventory

The historical 49-method inventory above is preserved. R2B added 16 staged-migration and two parser methods: 67 scoped Delphi tests remain authored, zero executed, 67 unexecuted. R3 adds reusable native authenticated qualification in tests/integration/qualify_p05a_r3.py, with 225 SQL outcomes (31 permitted, 194 denials), ten synchronized overlaps and three separately executed ownership outcomes. Nine explicit principal telemetry reports and invalid-password/nonexistent-database checks are recorded separately. These are not Delphi/DUnitX results or LAN acceptance.

Forward 010 traceability: R3-01 product lock and R3-02 draft lock findings map to native r10_admin_delivery_address/profile/product, r10_operator_draft_save/load/correction, 25 direct-update denials, precommit rollback, atomic ledger, new-database extension and backup recovery tests. The original 71 queue contracts remain in the final run, covering original/additional requests, immutable proofs, claim/arm/finish, disabled and wrong actors, helper/legacy denials, stale heartbeat, ownership, restoration fences and immutable history. See [effective permissions](P05A-R3-effective-permissions.md) and [concurrency](P05A-R3-concurrency-results.md).


## P05-A-R4 runtime checkpoint

Fresh source inventory: 119 unit/foundation + 57 integration = 176 authored/registered methods. P05-A remains 67 (31 unit including two parser regressions, 36 integration); earlier phases are 109 (88 unit, 21 integration). Runtime discovery was not measured; 0 tests executed and no Delphi pass verdict. Do not count these as runtime skips or missing RTTI cases without running the verified toolchain. T03 pass guard now matches its nine methods; foundation requires a new XML report and exactly 119 passes. See [R4 DUnitX results](P05A-R4-dunitx-results.md) and [coverage/manual checklist](P05A-R4-runtime-qualification-checklist.md). Six Python report-verifier checks passed separately and do not count toward 67 or 176.


## P05-B source-only review

The P05-B protected-catalog architectural gate is blocked (B-DB-01). No P05-B fixture or Delphi method was authored or registered: existing P05-A 67 and total application 176 remain unchanged and unexecuted. The [P05-B matrix](P05B-test-matrix.md) contains 49 planned cases only; it must not be counted as new test source or runtime passes. See [P05-B exit review](P05B-exit-review.md).

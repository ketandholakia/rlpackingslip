# P05B-R2 exit review

**P05-B-R2 SOURCE HARDENING COMPLETE — READY FOR SOURCE CHECKPOINT REVIEW**

Date: 2026-12-21. Branch: `codex/phase-05b-print-request-services`.
Starting state observed: HEAD `a13c274` (R1 implementation committed at `ddd48bf`
on top of planning checkpoint `659b45d`, plus remote GPL license commit). The 49
R1 paths were already committed; three working-tree edits present at start
(`.gitignore` `.venv/`, AGENTS.md scope clarification, `tools/validate_bundle.py`
negative controls) were preserved and completed. No unrelated edit overwritten.
Production issue and printing remain disabled. No Delphi compiler/DUnitX/FireDAC
execution, shared Firebird change, production database operation, physical
printer/spooler access, Git commit/push/merge or P05-C implementation occurred.

## Outcome summary

1. **Database gap confirmed and fixed by necessary forward migration 012.**
   `RL_PRINT_VALIDATE` lacked the committed-supersession check; baseline 011 native
   reproduction showed a stale enqueue committing. 012 adds source/successor row
   locks + `ISSUE_OPERATION` supersession check and one module-only
   `UPDATE(REVISION)` lock grant for existing 007 `RL_RESOLVE_DISPATCH_TRANSITION`
   (authenticated supervisor cancel/close previously failed no permission).
   001-011 preserved byte-for-byte; no role/user/PUBLIC privilege expansion.
2. **Delphi hardening completed in source** (29 new regression methods): canonical
   epoch/fingerprint alignment, `poDispatchSuperseded`, typed missing-proof
   classification, numeric conservative DB error mapping (no localized message
   matching), strict typed journal loader + unique temp/flush/atomic replace/
   cleanup, typed recovery outcomes, supervisor fresh-lookup/evidence/audited
   resolution (no generic force reset, no automatic new request/replay).
3. **JSON Schema validation completed**, not manually substituted:
   project-local isolated `.venv` with `jsonschema==4.26.0` and pinned
   requirements; complete bundle validator passed 5 schemas/5 fixtures/15
   negative controls/6 packing fixtures/backlog+prompt+spec coverage.
4. **Native qualification through 012**: existing 134 outcomes re-executed
   (54 reader/migration +71 contract +9 races) + **34 new** outcomes (28 checks
   +6 controlled overlaps) = **168 PASS, 0 FAIL, 0 SKIPPED**. Scenarios A-H
   covered including real independent attachments; cleanup verified; shared
   Firebird unchanged.
5. **All static checks exited 0** (bundle, R1/R2/contract validators, P05-A
   validators, source inventory 279/67, 6 Python verifier tests, evidence links,
   checksum/order, changed inventory, diff check). Delphi 279 authored / zero
   executed; Python/native/SQL evidence is not Delphi runtime acceptance.

## Migration inventory (final)

| Version | File | SHA-256 | Status |
|---:|---|---|---|
| 001-010 | preserved active files | baseline-p05b-r1.json hashes unchanged | PASS native / untouched |
| 011 | `database/011_protected_issued_label_catalog.sql` | `f77b011bbeaf83224c1fc6d3580c3a038b64180776d16569ed2feaca01534f3f` | preserved exact |
| 012 | `database/012_print_request_supersession_guard.sql` | `be35ae1fabbe2d0cb61615124c7c7b54f8a65df2a2b24e711f4253575631f20a` | active, fresh/upgrade/rollback/recovery native PASS |

`database/baseline-p05b-r1.json` remains historical prefix; new
`database/baseline-p05b-r2.json` appends 012. `RL.MigrationManifest` length 12 and
`RL.PackagedMigrationSource` version 12 mapping updated. Recommended rollback:
restore verified 011 backup to a new isolated target; uncertain commit requires
fresh ledger attachment, never blind retry or ledger deletion.

## Supersession results and external-operation boundary

- A enqueue-before-supersession: job PREPARED persists, catalog eligibility 0.
- B supersession-before-enqueue: `RL_CONFLICT`, no job.
- C overlap both directions: issue-first loser enqueue conflict `335544336/-913`;
  enqueue-first issuance conflict, job commits then late supersession preserves
  pending.
- D/E cancel/close races both directions through authenticated supervisor path:
  winner state persisted (`CANCELLED/0`, `CLOSED/0` or `ISSUED/1` then retry
  `CANCELLED/PREPARED` / `CLOSED/PREPARED`).
- F correction draft alone keeps old eligibility (approved 011/012 policy);
  successor issuance makes old ineligible and rejects stale prepared enqueue.
- G pending job survives supersession; claim rejected, attempt stays PREPARED;
  supervisor may cancel remaining pending.
- H committed ARM survives supersession and finish remains accepted; supersession
  before ARM rejects. Database fencing cannot recall already-authorized external
  printer operations.

Any business requirement that correction draft alone must block printing is a
new policy change not implied by approved specs; documented in
[findings](P05B-R2-findings-register.md) and [review](P05B-R2-supersession-review.md).

## Journal and recovery safeguards

Exclusive locks, strict bounded typed JSON (version/GUID/fingerprint/rows),
unique temp + exclusive create + `FlushFileBuffers` + atomic
`MoveFileEx(GG/MOVEFILE_WRITE_THROUGH)` + cleanup, no silent delete/reset of
unresolved records, submitting downgrade rejection, scope/database/principal
isolation, no credentials stored. Explicit typed outcomes:
`proFoundMatch`, `proFoundMismatch`, `proNotVisible`, `proDatabaseUnavailable`,
`proExistenceUnknown`, `proSupervisorReconciliationRequired`,
`proCompletedWithEvidence`. Inaccessible receipt is never proof of failure;
original UUID/fingerprint preserved; auto re-enqueue/new request prohibited.
Supervisor resolution requires authority, exact match, same DB identity, bounded
evidence, fresh lookup, explicit action, audit log flush before delete. Windows
runtime durability remains deferred.

## Test source inventory

- Previous 250 methods preserved: 109 earlier phases +67 P05-A +49 R1
  application +25 R1 reader (0 executed).
- Additional 29 methods: `tests/unit/RL.PrintRequestHardeningTests.pas`
  (registered in `RadheFoundationTests.dpr`; guard 222 unit methods).
- Total **279 authored** = 222 unit +57 integration; P05-scoped 170 =67 P05-A
  +103 P05-B; zero Delphi execution/discovery claimed.

## Static verification summary

All exited 0: `tools/validate_bundle.py` (actual JSON Schema), `validate_p05b_r1.py`,
`validate_p05b_r2.py`, `validate_p05b_contract_review.py`, `validate_p05a.py`,
`validate_p05a_r2.py`, `validate_p05a_r2b.py`, `validate_p05a_r3.py`,
`qualify_p05a_r4.py source` (10 DPR, 279 authored, 67 P05-A), Python
`test_qualify_p05a_r4.py` 6/6, migration checksum/order, evidence-link check,
changed-file inventory, `git diff --check`. Full detail:
[static verification](P05B-R2-static-verification.md).

## Remaining deferred qualifications

Verified licensed Delphi 12 Win64 clean Debug/Release builds; 279-method discovery
and execution; actual FireDAC nullable/Meta/UTF8/BIGINT/error/commit-loss behavior;
Delphi migration adapter through 012; Windows journal lock/flush/ACL/read-only/
disk-full/crash/multi-process/multi-user runtime; service recovery + supervisor
audit workflow against real DB/UI integration (no force-reset button); actual
supersession concurrency via Delphi adapters; VCL inspection; LAN; separately
approved physical printer/spooler qualification. No production activation or
P05-C source readiness follows from this source checkpoint.

## Complete changed-file inventory (51 paths)

Modified tracked paths (35):

| # | Path | Purpose |
|---:|---|---|
| 1 | `.gitignore` | Ignore project-local `.venv/` (pre-existing edit preserved). |
| 2 | `AGENTS.md` | Clarify RLpackingslip-only development, paused discovery, historical scope checkpoint, later phase safeguards. |
| 3 | `backlog.csv` | Record P05B-R2/012 status, 134 existing+34 new native, 279 Delphi authored/0 executed. |
| 4 | `database/queue-contract.md` | Document transaction-time supersession invariant and no recall of authorized external work. |
| 5 | `database/README.md` | Document 012 package/catalog/mapping/grants and governance (001-011 preserved). |
| 6 | `docs/evidence/P00-compatibility-matrix.md` | Append P05B-R2 compatibility/qualification status. |
| 7 | `docs/evidence/P05A-R4-runtime-qualification-checklist.md` | Add P05B-R2 runtime delta (279/222, 012, journal/recovery/FireDAC). |
| 8 | `docs/evidence/P05A-security-grant-matrix.md` | Record 012 module-only lifecycle lock grant and preserved prior grants. |
| 9 | `docs/evidence/P05B-application-service-contract.md` | Prepend R2 typed recovery/supersession/adapter contract delta. |
| 10 | `docs/evidence/P05B-deferred-runtime-register.md` | Prepend R2 168-native/279-authored disposition and extended pending runtime tests. |
| 11 | `docs/evidence/P05B-exit-review.md` | Prepend R2 source-complete summary pointing to R2 exit review. |
| 12 | `docs/evidence/P05B-idempotency-and-recovery.md` | Prepend R2 typed recovery/journal hardening delta. |
| 13 | `docs/evidence/P05B-implementation-report.md` | Prepend R2 implementation/native/static summary. |
| 14 | `docs/evidence/P05B-procedure-mapping.md` | Prepend 012 signature/grant/adapter numeric classification delta. |
| 15 | `docs/evidence/P05B-risk-register.md` | Prepend R2 risk closures/remaining runtime risks. |
| 16 | `docs/evidence/P05B-selection-and-copy-rules.md` | Prepend superseded outcome/policy delta. |
| 17 | `docs/evidence/P05B-test-matrix.md` | Prepend 279 authored/222 unit/29 new hardening test inventory. |
| 18 | `src/application/RL.DispatchWorkflow.pas` | Add `EIssuedSlipMissingProof` typed subclass. |
| 19 | `src/application/RL.MigrationManifest.pas` | Add 012 file/hash; manifest length 12. |
| 20 | `src/application/RL.PrintRequestFingerprint.pas` | Canonical uppercase epoch validation, raw epoch/binding server alignment, typed failures. |
| 21 | `src/application/RL.PrintRequests.pas` | Superseded outcome, typed recovery/supervised audited resolution, receipt job check/evidence. |
| 22 | `src/application/RL.PrintRequestTypes.pas` | Add recovery enums/result fields/journal method/numeric error map/action codes. |
| 23 | `src/application/RL.PrintSelection.pas` | Map ISSUED ineligible catalog to `poDispatchSuperseded`. |
| 24 | `src/infrastructure/RL.FireDACDispatchDrafts.pas` | Raise `EIssuedSlipMissingProof` on absent stored proof. |
| 25 | `src/infrastructure/RL.FireDACPrintRequests.pas` | Numeric conservative error map (no localized matching), epoch validation, positive job requirement. |
| 26 | `src/infrastructure/RL.PackagedMigrationSource.pas` | Map version 12 to 012 file. |
| 27 | `src/infrastructure/RL.PrintRequestJournalFile.pas` | Strict typed loader, unique exclusive temp/flush/atomic replace/cleanup, audited clear, evidence log. |
| 28 | `tests/unit/RadheFoundationTests.dpr` | Register new hardening fixture; expected pass count 222. |
| 29 | `tests/unit/RL.PrintRequestTests.pas` | Implement journal evidence method on mock; correct `LookupUnavailable` typed DB outcome (same 49 methods). |
| 30 | `tools/qualify_p05a_r4.py` | Update source inventory/guard to 222 unit methods (279 total). |
| 31 | `tools/validate_bundle.py` | Add explicit negative schema controls (pre-existing edit preserved/completed). |
| 32 | `tools/validate_p05a.py` | Expect manifest length 12 retaining 001-009 prefix checks. |
| 33 | `tools/validate_p05a_r3.py` | Expect manifest length 12 retaining 010 checks. |
| 34 | `tools/validate_p05b_contract_review.py` | Update preserved+new test accounting to 279 / P05-B 103. |
| 35 | `tools/validate_p05b_r1.py` | Retain R1 checks while accounting previous 250 +29 =279. |

Untracked new paths (16):

| # | Path | Purpose |
|---:|---|---|
| 1 | `adr/ADR-018-print-request-supersession-and-recovery-harden.md` | Architecture decision for 012/supersession/recovery hardening. |
| 2 | `database/012_print_request_supersession_guard.sql` | Forward supersession fence + module-only lifecycle lock grant. |
| 3 | `database/baseline-p05b-r2.json` | Preserved 001-011 prefix + 012 pinned catalog. |
| 4 | `docs/evidence/P05B-R2-findings-register.md` | Independent findings/severity/dispositions. |
| 5 | `docs/evidence/P05B-R2-supersession-review.md` | Transaction/lock path review + A-H outcomes + policy note. |
| 6 | `docs/evidence/P05B-R2-journal-durability.md` | Journal safeguards/durability review and deferred runtime gates. |
| 7 | `docs/evidence/P05B-R2-recovery-contract.md` | Typed recovery/supervised audited workflow/conflict classification. |
| 8 | `docs/evidence/P05B-R2-native-regression-results.md` | Existing 134 + new 34 native evidence. |
| 9 | `docs/evidence/P05B-R2-native-results.json` | Machine-readable native outcome names/meta/cleanup. |
| 10 | `docs/evidence/P05B-R2-static-verification.md` | Commands/results/dependency/schema/static evidence. |
| 11 | `docs/evidence/P05B-R2-exit-review.md` | This exit review and stop point. |
| 12 | `docs/evidence/P05B-R2-changed-files.md` | This inventory (separate convenience record). |
| 13 | `tests/integration/qualify_p05b_r2.py` | Disposable 001-012 native qualification + supersession overlaps. |
| 14 | `tests/unit/RL.PrintRequestHardeningTests.pas` | 29 new hardening regression test methods. |
| 15 | `tools/requirements-validation.txt` | Pinned project-local validation dependencies. |
| 16 | `tools/validate_p05b_r2.py` | Static R2 contract/package/source validator. |

R1 historical evidence files and `database/baseline-p05b-r1.json` remain
untouched; no `.venv`, database, backup, log, credential or executable is tracked.

## Proposed implementation checkpoint (not executed)

`fix(p05b): harden print request supersession and recovery contracts`

Stop after this exit review for operator source checkpoint approval. P05-C is
NOT READY and not authorized; runtime qualification remains separately gated.

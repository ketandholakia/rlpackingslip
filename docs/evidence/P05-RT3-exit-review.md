# P05-RT3 FireDAC integration qualification exit review

**P05-RT3 FIREDAC INTEGRATION QUALIFICATION PASSED — READY FOR OPERATOR REVIEW (RT3 CORRECTIONS UNCOMMITTED)**

Date: 2026-12-23. Repository: `D:\github\RLpackingslip`. Branch:
`codex/phase-05-rt3-firedac-integration`. HEAD:
`3560171fec77b3233270e955429c2aa40cb69ba7` (RT2 checkpoint). No RT3
commit, push, merge or tag occurred; all RT3 source/test/evidence changes
remain uncommitted for operator review. Work was restricted to this repository.
Machine-readable evidence:
[P05-RT3-results.json](P05-RT3-results.json). Mapping matrix:
[P05-RT3-firedac-contract-qualification.md](P05-RT3-firedac-contract-qualification.md).

## 1. Scope, isolated environment and safeguards

- Executed all **57 existing integration methods**: T01 (6), T02 (6), T03 (9),
  T05A (36), in **Debug and Release** (`57/57` each).
- Qualified all **44 production FireDAC mappings** against active migrations
  001–015: 10 Masters + 12 Dispatch/Issue/Workflow mappings through the existing
  T02/T03 integration implementations, and the remaining 22 through a
  temporary external production-adapter probe linked to the repository
  `RL.FireDAC*.pas` units. Debug and Release probe results: **22/22 each**.
- Used fresh private Firebird 5.0.4 private roots copied from the installed x86
  runtime, private `SECURITY5.FDB`, loopback-only private ports `43050`–`43054`,
  per-run database GUIDs and locked temporary Windows Credential Manager entries.
  No shared service, port 3050, shared security database/config, production
  database, customer data, printer, spooler, USB device or desktop/agent/
  migration executable was used or changed. Every run removed private `.fdb`,
  `.fbk`, security DB, server root and credentials and confirmed the shared
  Firebird snapshot was unchanged.
- Client was the pinned project-local AMD64 Firebird 5.0.4.1812
  `third_party/firebird/5.0.4.1812-x64-client/fbclient.dll`
  (SHA-256 `0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6`).
  Process module sampling observed that exact path loaded in all 8 final
  integration runs and both probe runs. Production connector transport checks
  (`MON$WIRE_ENCRYPTED=TRUE`, `MON$AUTH_METHOD=Srp256`, requested current role)
  passed under private server settings (`Srp256`, `ChaCha64`, required wire
  encryption).
- Toolchain provenance/licensing remains **NOT QUALIFIED**; the
  operator-authorized project compiler was used without claiming provenance or
  entitlement resolution. No physical printing or production enablement was
  authorized or attempted.
- Raw XML, console logs, temp roots, probe source/executables and private
  harness artifacts remain operator-only outside Git; repository evidence
  contains sanitized results, hashes, commands and summaries only.

## 2. Baseline result before RT3 corrections

Baseline used the RT2 final Debug integration executables
(`C:\Users\ketan\AppData\Local\Temp\RL_RT2_final_build_20261222_01\Debug`).
Each baseline suite returned exit 1; every method errored before connecting with
`Could not open a verified Firebird session.` — **57 failed/errored out of 57**.

| Suite | Total | Passed | Errors | Failures | Baseline executable SHA-256 | Baseline report SHA-256 |
|---|---:|---:|---:|---:|---|---|
| T01 | 6 | 0 | 6 | 0 | `24364e4a0147171add1591c223e0f0eb5550848722fba2ee77d1aee3a0f4a8c0` | `3bced1e7e779ce7f3cd753fa28364a28d0419da8d58e712f6a9f6d933ac22f84` |
| T02 | 6 | 0 | 6 | 0 | `b720092cfd0ed8850a9e08e556256f193abb940468e9b2626d273f12242b5154` | `9586577d9ee005f59f53d05cf0ec85581ec6934ea41e4ba731512a62d29e8704` |
| T03 | 9 | 0 | 9 | 0 | `79a147ffc56ab779fe05695869f94d985d49f40b57d42fb8a351ef4937d306cc` | `f010df9ebc6b04bafc00eead9eb4f773f7e29108fe7b88364db7376f1d3c9530` |
| T05A | 36 | 0 | 36 | 0 | `ef8a68555fb815e23478b9b43772552b1947a3bd878d38b6be406c2b0aedb522` | `8216270f28f8aa1af4c5436b7412870002d2e29a4d019076da3cc057b00a6047` |

Raw baseline evidence:
`C:\Users\ketan\AppData\Local\Temp\RL_RT3_debug_baseline_evidence_20261223_01`.

## 3. Confirmed defects and corrections

| ID | Defect / evidence | Correction | Verification |
|---|---|---|---|
| RT3-F01 | All 57 methods failed at `TFDQuery.Open` inside verified connector: missing FireDAC object factory (`FireDAC.Stan.Async`/`Stan.Def` etc.) because DPR roots linked only `FireDAC.ConsoleUI.Wait`. | Added standard FireDAC runtime unit set to `RadheLabels.dpr`, `RadheMigrate.dpr`, `RadhePrintAgent.dpr` and all four integration DPRs. | All 57 methods connect; final Debug/Release 57/57. |
| RT3-F02 | Firebird 5 rejected read-only transactions calling invoker `RL_REQUIRE_ACTOR`/`RL_REQUIRE_AGENT` (`SELECT ... WITH LOCK`): `attempted update during read-only transaction`, breaking P05-B/P05-F read mappings (PrintRequests 4, PrintCenterReaders 4, OperationalStatus 1). | Read sessions in `RL.FireDACPrintRequests`, `RL.FireDACPrintCenterReaders`, `RL.FireDACPrintOperationalStatus` now use explicit read-write transactions that always rollback and never commit; comments and source validators record the Firebird constraint. | All 9 read mappings plus the probe pass Debug/Release; validators updated and pass. |
| RT3-F03 | T01 exact 001–002 runtime fixture lacked forward module-only `WITH LOCK` update grants introduced by migration 009; `RL_UPDATE_DRAFT_HEADER` and `RL_CLAIM_ATTEMPT` failed with permission/update errors. | Added only the three forward module-only grant statements to `tests/integration/fixtures/t01-roles-and-claims.sql`; migrations 001–015 remain byte-identical. | T01 6/6 Debug and Release. |
| RT3-F04 | T01 overlap test accepted only native `335544345`/`335544451`; Firebird 5 returned `335544336` transaction conflict (already accepted by other adapters/tests). | Added `TransactionConflict = 335544336` to the two expected conflict-code sets; no assertion removed. | T01 overlap race passes Debug/Release. |
| RT3-F05 | T02 test required obsolete exact 001–004 manifest while schema 001–004 lacks forward 009 actor lock fix; saved customer/address operations returned native update-permission error. | T02 integration test uses `CurrentMigrationManifest`; T02 fixture provisioned through 001–015. Existing six methods preserved. | T02 6/6 Debug and Release. |
| RT3-F06 | T03 synthetic issue grants lacked module-only `UPDATE` lock privileges for `RL_ISSUE_CANDIDATES` on DISPATCH, CUSTOMER, DELIVERY_ADDRESS, RL_ISSUE_CONTEXT, PRINTER_PROFILE and PRODUCT; four T03 cases failed. | Added those synthetic-fixture module grants to `tests/integration/fixtures/t03-actors-and-limits.sql`; no user/role/PUBLIC durable DML grant added. | T03 9/9 Debug and Release. |
| RT3-F07 | T03 `IssuedProofReadIsScopedAndReadOnly` used DUnitX exact-class `WillRaise` for base `EDispatchDraftError`/`EFDDBEngineException`; production raises derived `EIssuedSlipMissingProof`/`EIBNativeException`. | Expect production derived `EIssuedSlipMissingProof` and use `WillRaiseDescendant(..., EFDDBEngineException)`. | T03 9/9 Debug and Release. |
| RT3-F08 | Delphi packaged migration parser rejected migration 012 `CREATE OR ALTER PROCEDURE RL_PRINT_VALIDATE` with `Packaged migration contains unsupported SQL.`, failing T05A `FreshThroughNine` and `UpgradeEightPreservesProof`. | `RL.PackagedMigrationSql.pas` accepts optional `OR ALTER` for supported CREATE objects; existing parser test extended with an `OR ALTER` assertion (method count stays 733). | Actual Delphi migration passes Fresh 001→015 and Upgrade 008→015; T05A 36/36 Debug/Release. |
| RT3-F09 / F-18 | Journal temp filenames appended `.<36-char GUID>.tmp` to 69/78-character journal paths, exceeding the Windows legacy 260-character limit under long qualification roots (old temp path measured 262 chars). | Both `RL.DispatchTransitionJournalFile.pas` and `RL.PrintRequestJournalFile.pas` use a short sibling `.tmp` name under the existing lock and Win32 extended-length `\\?\` paths for file APIs. | Full 733/733 unit suites pass in Debug and Release under both normal and old long qualification temp roots. |

## 4. Final clean build

Fresh root
`C:\Users\ketan\AppData\Local\Temp\RL_RT3_final_build_20261223_01`:
**10 targets × Debug/Release = 20/20 PASS**, exit 0, all PE AMD64; compiler
errors/warnings/hints/fatals **0/0/0/0**. Full artifact list/hashes:
[P05-RT3-results.json](P05-RT3-results.json). Integration executable hashes:

| Config | T01 | T02 | T03 | T05A |
|---|---|---|---|---|
| Debug | `cfb9be9f…acf408` | `e58ae4ee…a1414` | `b81a38d7…30f41` | `a34407ca…1ee949` |
| Release | `891cd744…d1f5` | `1d2ca2e9…f29aa4` | `35494171…c62f` | `80ed4db4…6b0fae` |

Full hashes are in the machine-readable results file.

## 5. Final integration qualification

Clean root
`C:\Users\ketan\AppData\Local\Temp\RL_RT3_final_integration_evidence_20261223_01`
with separate Debug/Release fixture roots; each report had exact expected
method names/count and zero errors/failures/ignored/skipped/not-run/invalid.

| Config | Suite | Exit | Methods | Duration s | Report SHA-256 |
|---|---|---:|---:|---:|---|
| Debug | T01 | 0 | 6/6 | 2.188 | `ac939f847b3ec9833cd6e3e4abafd5a4cbd99eeee5a34abc52771df01118cda3` |
| Debug | T02 | 0 | 6/6 | 5.463 | `5c67ec7d2947df92b1aae39e2e2db2c0ed4218fd6066788f505df2bff4fae03a` |
| Debug | T03 | 0 | 9/9 | 12.771 | `1342e20748c120f56fcaec88deb95a5486d3586382626061aaeeeba00e513a0d` |
| Debug | T05A | 0 | 36/36 | 13.496 | `d320246262bd2e576948eaf7ee060dfe8c9f9a65b7eb1f676cd0c32586973e9d` |
| Release | T01 | 0 | 6/6 | 2.166 | `d6615c9de3080873b11e2e1e34c757d1fab6c8afca7200770e644dc10256e681` |
| Release | T02 | 0 | 6/6 | 5.090 | `154b2e63ac7b8135a5dbb5fa9dcdbca5a8552655a601db69fa26f1e8277db2c5` |
| Release | T03 | 0 | 9/9 | 11.944 | `9734f113c9e30e79114a5c4bfc40c245d886630b451c117797dc6d308ddc8616` |
| Release | T05A | 0 | 36/36 | 13.317 | `beb1fafe1fe886ba590e1531762e5ea7abdf7316b1dab682fe7bd330e2e7f5c6` |

Key observed runtime results:

- T01 Fresh/Upgrade executed real Delphi migration target applying 001–002 and
  001→002, preserving the upgrade sentinel; both retained ledger 2 and
  shutdown mode 2. Runtime fixture retained exact ledger 2 and shutdown mode 0.
  Three distinct GUIDs per run. Roles, disabled/agent denials, immutable issued
  snapshot and overlapping claim/fence race passed.
- T02 all six methods passed against current 001–015 ledger, with seven
  independent credentials/roles, UTF-8 text, Int64 packing limits, role denials,
  inactive references, ownership and overlapping revision conflicts.
- T03 all nine methods passed against current 001–015 ledger: draft round trip,
  issue atomicity/idempotency/freeze, overlapping draft/lifecycle, correction
  token replay, proof-scoped read, filters/cursor, cancellation/closure and
  role/procedure denials.
- T05A all 36 methods passed. Fresh executed real Delphi staged migration 001→015
  and Upgrade executed real Delphi migration 008→015 preserving frozen proof
  sentinel; both ended with ledger 15, valid stage COMPLETE and shutdown mode 2.
  Runtime/Restore/Stale all had ledger 15, mode 0, distinct GUIDs (five distinct
  GUIDs total per run). All copy/repacking, idempotency, concurrency, proof
  validation, agent role/claim/arm/finish/receipt/state, recovery/journal,
  restore rotation and stale heartbeat cases passed.
- Every run's cleanup removed its private root/DB/security/credentials; shared
  service/port/config snapshot remained unchanged.

## 6. All 44 production FireDAC mappings

Full traceable table:
[P05-RT3-firedac-contract-qualification.md](P05-RT3-firedac-contract-qualification.md).
Summary: 44/44 **PASS** in Debug and Release. 10 `RL.FireDACMasters` rows
through T02; 12 `RL.FireDACDispatchDrafts` rows through T03; 22
`RL.FireDACPrintRequests` / `RL.FireDACPrintCenterReaders` /
`RL.FireDACPrintOperationalStatus` / `RL.FireDACPrintAgentQueue` rows through
the production-adapter probe.

Probe Debug/Release: exit 0, 22/22 passed, zero failed; loaded module
`D:\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll`
observed in both processes; stdout SHA-256
`74e63e130756d33cfda2da65d3d3c0f26604af9c33dc9242f5eee050e1ce11cd`.
Raw probe root:
`C:\Users\ketan\AppData\Local\Temp\RL_RT3_probe_run_20261223_03` (Debug) and
`C:\Users\ketan\AppData\Local\Temp\RL_RT3_probe_release_20261223_01` (Release).

## 7. F-18 journal path-length investigation and verification

RT2's three failed Release stability runs used a 152-character directory prefix
plus journal key `.<64hex>.json.<36char GUID>.tmp` producing a 262-character temp
path; Windows legacy API rejected creation of the temp file. RT3 measured the
same geometry and changed both journal adapters to use `ChangeFileExt(FPath,
'.tmp')` under the existing exclusive lock plus extended-length `\\?\` Win32
paths for `CreateFile`/`TFileStream`/`MoveFileEx`/`FileExists`/`DeleteFile`
operations. No test was weakened; the old long qualification temp root
(`C:\Users\ketan\AppData\Local\Temp\RL_RT2_release_stability_01_20261222\temp`,
152-char prefix) now passes **733/733** in both Debug and Release, while fresh
normal roots also pass 733/733.

## 8. Final unit-test results

No unit method was removed or replaced; **733** unit methods remain. Reports
under `C:\Users\ketan\AppData\Local\Temp\RL_RT3_final_unit_20261223_01`.

| Config / root | Exit | Passed | Failed | Errored | Report SHA-256 |
|---|---:|---:|---:|---:|---|
| Debug normal | 0 | 733/733 | 0 | 0 | `ee55472eb93430a346e71b31ba684224a53b8dee594330db7b9b853303345596` |
| Debug long (F-18 root) | 0 | 733/733 | 0 | 0 | `78bee9a662cdf636c64e69d20e1d0fd64bb8caf0786185d2d3ee24f1010a216f` |
| Release normal | 0 | 733/733 | 0 | 0 | `57c81b05f48c68f229b7200f3c85bad8811969c9789c5ee9abf446dd8473dbb8` |
| Release long (F-18 root) | 0 | 733/733 | 0 | 0 | `d0d5612ecded1cd4f81c9ed7ff509e5d58a409ccfff443cda17d8fbe2d96b13f` |

Final unit executable SHA-256: Debug
`b441baf9f22f11474b7f522d73a7ba810c4d385ff1f69206425d2395f6de4007`,
Release `b881c53b98d77d020423c8a2e2f922bf2feefb25c95e22f83277f52057b74945`.

## 9. Static validation, migration identity and hygiene

- All **17/17** existing source validators exit 0 after updating
  `validate_p05f_r2.py`/`validate_p05f_r3.py` to assert the corrected
  rollback-only read-session contract (and no reader commits).
- `qualify_p05a_r4.py source` and `qualify_p05f_r3b_runtime.py source`: exit 0;
  10 DPR targets, 790 authored tests (733 unit + 57 integration), 67 P05-A.
- `test_qualify_p05a_r4.py`: 6 tests OK; `test_qualify_p05f_r3b_runtime.py`:
  8 tests OK; negative controls: 8/8 PASS.
- Migrations 001–015 remain byte-identical to
  `database/baseline-p05f-r2.json`; migration 015 SHA-256 remains
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
- `git diff --check` clean; Python AST parse of all 22 tools files passed with
  0 errors; no live `.fdb`/`.fbk`, customer files, logs, generated executables,
  `.res` files, secrets or credentials in Git.

## 10. Complete changed-file inventory (RT3, uncommitted)

Production/tool/test source (22 tracked files):

- `src/app/RadheLabels.dpr`
- `src/application/RL.PackagedMigrationSql.pas`
- `src/infrastructure/RL.DispatchTransitionJournalFile.pas`
- `src/infrastructure/RL.FireDACPrintCenterReaders.pas`
- `src/infrastructure/RL.FireDACPrintOperationalStatus.pas`
- `src/infrastructure/RL.FireDACPrintRequests.pas`
- `src/infrastructure/RL.PrintRequestJournalFile.pas`
- `src/migrate/RadheMigrate.dpr`
- `src/printagent/RadhePrintAgent.dpr`
- `tests/integration/README.md`
- `tests/integration/RL.T01FirebirdTests.pas`
- `tests/integration/RL.T02FirebirdTests.pas`
- `tests/integration/RL.T03FirebirdTests.pas`
- `tests/integration/RadheT01Integration.dpr`
- `tests/integration/RadheT02Integration.dpr`
- `tests/integration/RadheT03Integration.dpr`
- `tests/integration/RadheT05AIntegration.dpr`
- `tests/integration/fixtures/t01-roles-and-claims.sql`
- `tests/integration/fixtures/t03-actors-and-limits.sql`
- `tests/unit/RL.PackagedMigrationSqlTests.pas`
- `tools/validate_p05f_r2.py`
- `tools/validate_p05f_r3.py`

RT3 evidence files (new, uncommitted):

- `docs/evidence/P05-RT3-exit-review.md`
- `docs/evidence/P05-RT3-firedac-contract-qualification.md`
- `docs/evidence/P05-RT3-results.json`

No integration/unit test method was removed, renamed, disabled or skipped;
authored counts remain **733 unit + 57 integration = 790** and all 733 unit +
57 integration methods execute and pass in the final Debug/Release runs.

## 11. Exit verdict and operator gates

**P05-RT3 FIREDAC INTEGRATION QUALIFICATION PASSED — READY FOR OPERATOR REVIEW**

All RT3 acceptance evidence is recorded for the approved isolated disposable
loopback scope: 57/57 integration methods Debug and Release, 44/44 production
FireDAC mappings Debug/Release, actual Delphi migrations 001→015 and 008→015,
733/733 unit methods Debug/Release including the former F-18 long-root case,
clean 20/20 Debug/Release Win64 builds, and all static/negative/diff checks.
These results do **not** qualify toolchain provenance/licensing, real LAN,
VCL visual/DPI interaction, physical printer/spooler/USB/stock, or production
enablement. RT3 work stopped here for operator review; no commit, push, merge,
tag, application launch, production database operation or physical printing
was performed.

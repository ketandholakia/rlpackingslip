# R2B exit review

**P05-A-R2B ACTIVE BASELINE QUALIFIED — AWAITING AUTHENTICATED SERVER AND DELPHI RUNTIME TESTS**

The operator confirmed pre-release status with no installations dependent on original checksums and authorized activation. Branch codex/phase-05a-protected-queue remains at 66de9d9500af0eb011767c051f43fa88909d608b. All incoming implementation and historical evidence paths were preserved. No commit, push or merge.

Promoted 002, 003 and 005 match the qualified candidate bytes. The active manifest and catalog enforce their corrected hashes. Original hashes remain recorded in the historical catalog, ADR and evidence. 001, 004, 006, 007 and 008 are byte-identical to HEAD. 009 was preserved. See [activation and hashes](P05A-R2B-baseline-activation.md).

The Delphi migration runner, packaged source/parser, maintenance adapter and shared connection inventory now implement staged 005 recovery, hash verification, exclusive maintenance ownership, verified prefix commits and incomplete-stage startup rejection. Ordinary versions commit atomically. Bootstrap, metadata and backfill stages have explicit recovery behavior. Commit uncertainty stops progression. Source implementation and the matching native contract are described in the [adapter report](P05A-R2B-delphi-adapter.md).

| Qualification | Passed | Failed | Skipped or unexecuted |
|---|---|---|---|
| Native contract cases | 71 expected outcomes | 0 | 0 |
| Overlapping queue scenarios | 9 | 0 | 0 |
| Native stage guards | 8 | 0 | 0 |
| Exact active fresh installation | Completed | 0 | 0 |
| Corrected 008 upgrade and proof preservation | Completed | 0 | 0 |
| Process interruption, resume, backup recovery and checksum rejection | Completed | 0 | 0 |
| Grants, four legacy revocations and restore isolation controls | Completed | 0 | 0 |
| Scoped Delphi tests | 0 runtime passes | No runtime verdict | 67 unexecuted |
| Authenticated server and FireDAC qualification | No verdict | No verdict | Blocked pending isolated server authorization and verified toolchain |

The final active-file harness command exited 0. Native results apply to embedded Firebird 5.0.4.1812 with isolated disposable files. No candidate source substitution, diagnostic ledger, shared-server configuration change or production database operation was used. See [active native evidence](P05A-R2B-active-migration-qualification.md) and [test inventory](P05A-R2B-regression-results.md). Native results do not establish compiled Delphi runtime equivalence.

Static commands python -B tools/validate_p05a_r2b.py, tools/validate_p05a.py and tools/validate_p05a_r2.py returned 0. Bundle validation returned 0 using the existing temporary jsonschema 4.26.0 environment. git diff --check passed after a README whitespace correction. Source references, Delphi declaration/definition pairs, package mappings and native Python syntax were inspected. No compiler was invoked.

The [R3 plan](P05A-R3-authenticated-server-plan.md) now specifies isolated runtime, alias/GUID, security database, credential references, encryption, account memberships, ownership tests and cleanup requirements for separate authorization. The [risk register](P05A-R2B-risk-register.md) records remaining runtime, authentication, uncertain-commit and external-I/O gates. The ignored local P00 risk register was updated with a link to this tracked phase register.

Remaining qualification includes verified Delphi compilation, DUnitX, FireDAC maintenance and transport faults, authenticated role inheritance and actual exclusive-owner attachment denial. An older unrelated T03 runner still expects eight passes while declaring nine fixture methods, as recorded in the earlier report. Resolve that expectation before its runtime rehearsal. Windows startup, driver, spooler, artwork and physical acceptance remain outside this phase. Production issue is still disabled. No printer, spooler, calibration or P05-B work occurred.

Stop after this exit review. No implementation checkpoint commit or subsequent phase is authorized.

## Working tree inventory

86 individual Git-visible paths remain unstaged, including work inherited from prior checkpoints. The local ignored P00 risk register is additional.

| State | Path |
|---|---|
| M | .gitattributes |
| M | backlog.csv |
| M | database/002_authorization.sql |
| M | database/003_customer_masters.sql |
| M | database/005_dispatch_drafts.sql |
| M | database/README.md |
| M | docs/evidence/P00-compatibility-matrix.md |
| M | src/app/RadheLabels.dpr |
| M | src/application/RL.DatabaseConnections.pas |
| M | src/application/RL.MigrationManifest.pas |
| M | src/application/RL.MigrationRunner.pas |
| M | src/application/RL.PackagedMigrationSql.pas |
| M | src/infrastructure/RL.DatabaseProfileFile.pas |
| M | src/infrastructure/RL.FireDACConnector.pas |
| M | src/infrastructure/RL.FireDACMigrationTarget.pas |
| M | src/infrastructure/RL.FireDACPrintAgentQueue.pas |
| M | src/infrastructure/RL.PackagedMigrationSource.pas |
| M | src/migrate/RadheMigrate.dpr |
| M | src/printagent/RadhePrintAgent.dpr |
| M | tests/integration/RadheT01Integration.dpr |
| M | tests/integration/RadheT02Integration.dpr |
| M | tests/integration/RadheT03Integration.dpr |
| M | tests/integration/fixtures/t03-actors-and-limits.sql |
| M | tests/unit/RL.PackagedMigrationSqlTests.pas |
| M | tests/unit/RadheFoundationTests.dpr |
| ?? | adr/ADR-015-controlled-migration-baseline-correction.md |
| ?? | database/009_protected_queue.sql |
| ?? | database/baseline-active.json |
| ?? | database/baseline-r2.json |
| ?? | database/candidate-r2/000_stage_ledger.sql |
| ?? | database/candidate-r2/002_authorization.sql |
| ?? | database/candidate-r2/003_customer_masters.sql |
| ?? | database/candidate-r2/005_backfill.sql |
| ?? | database/candidate-r2/005_dispatch_drafts.sql |
| ?? | database/stages/000_stage_ledger.sql |
| ?? | database/stages/005_backfill.sql |
| ?? | database/stages/005_stage_access.sql |
| ?? | docs/evidence/P05A-R1-authorization-results.md |
| ?? | docs/evidence/P05A-R1-concurrency-results.md |
| ?? | docs/evidence/P05A-R1-exit-review.md |
| ?? | docs/evidence/P05A-R1-findings-register.md |
| ?? | docs/evidence/P05A-R1-fresh-install.md |
| ?? | docs/evidence/P05A-R1-native-sql-review.md |
| ?? | docs/evidence/P05A-R1-recovery-review.md |
| ?? | docs/evidence/P05A-R1-upgrade-rehearsal.md |
| ?? | docs/evidence/P05A-R2-baseline-governance.md |
| ?? | docs/evidence/P05A-R2-exit-review.md |
| ?? | docs/evidence/P05A-R2-fresh-install.md |
| ?? | docs/evidence/P05A-R2-interruption-recovery.md |
| ?? | docs/evidence/P05A-R2-native-regressions.md |
| ?? | docs/evidence/P05A-R2-remediation.md |
| ?? | docs/evidence/P05A-R2-restore-safety.md |
| ?? | docs/evidence/P05A-R2-transaction-strategy.md |
| ?? | docs/evidence/P05A-R2-upgrade.md |
| ?? | docs/evidence/P05A-R2B-active-migration-qualification.md |
| ?? | docs/evidence/P05A-R2B-baseline-activation.md |
| ?? | docs/evidence/P05A-R2B-delphi-adapter.md |
| ?? | docs/evidence/P05A-R2B-exit-review.md |
| ?? | docs/evidence/P05A-R2B-regression-results.md |
| ?? | docs/evidence/P05A-R2B-risk-register.md |
| ?? | docs/evidence/P05A-R3-authenticated-server-plan.md |
| ?? | docs/evidence/P05A-baseline-gap-analysis.md |
| ?? | docs/evidence/P05A-database-contract.md |
| ?? | docs/evidence/P05A-exit-review.md |
| ?? | docs/evidence/P05A-implementation-report.md |
| ?? | docs/evidence/P05A-security-grant-matrix.md |
| ?? | docs/evidence/P05A-test-matrix.md |
| ?? | docs/evidence/P05A-transaction-boundaries.md |
| ?? | src/application/RL.PrintQueue.pas |
| ?? | src/application/RL.StagedMigrations.pas |
| ?? | tests/integration/RL.T05AFirebirdTests.pas |
| ?? | tests/integration/RadheT05AIntegration.dpr |
| ?? | tests/integration/RadheT05AIntegration.dproj |
| ?? | tests/integration/T05A-issue.sql |
| ?? | tests/integration/T05A-ready.sql |
| ?? | tests/integration/T05A-stale.sql |
| ?? | tests/integration/fixtures/t05a-r1-catalog.sql |
| ?? | tests/integration/fixtures/t05a-r2-legacy.sql |
| ?? | tests/integration/qualify_p05a.py |
| ?? | tests/integration/qualify_p05a_r2.py |
| ?? | tests/integration/qualify_p05a_r2b.py |
| ?? | tests/unit/RL.PrintQueueTests.pas |
| ?? | tests/unit/RL.StagedMigrationTests.pas |
| ?? | tools/validate_p05a.py |
| ?? | tools/validate_p05a_r2.py |
| ?? | tools/validate_p05a_r2b.py |


## Independent repeat qualification — 2026-12-20

The incoming working tree already contained the R2B implementation and reports. They were preserved and reviewed; no implementation rewrite was necessary. Repeated the exact full active-file command above with console redirection to `%TEMP%/r2b-revalidation-20261220.txt`. Process exit 0. Python 3.13.17, PowerShell 7.7.1; pinned Firebird archive verified by the harness. No compiler or shared service was invoked.

Disposable run root: `C:\Users\ketan\AppData\Local\Temp\RLqueue_R2B_mzi949av`. Console SHA-256: `e40fbe5dc0e2db93d841eff27445c28178a0d8464e9871c70d00ff884352475e`. Numbered SQL, commands and native output remain in that root's run.log. This repeat passed 71 contract outcomes, nine overlapping scenarios and eight stage guards: **88 passed, 0 failed, 0 skipped**. Fresh 001–009, corrected 008–009 upgrade, sentinel preservation, backup recovery, process interruption/recovery, three checksum rejections, grants/revocations and restore hold/epoch rotation also completed. Sentinel digest for this repeat: `6333ec392a310350c7053b57e186e352ba858029b0ada6273ec56d3d68bfe0f3`.

Static R2B, P05-A and R2 validators passed. Bundle validation initially failed with ModuleNotFoundError for jsonschema in default Python; rerunning with PYTHONPATH set to the existing `%TEMP%/rl-p04-static-20901b1f16b948c69af49907a0348ba3` passed without installation. git diff --check passed. These are source checks, not Delphi execution. The scoped Delphi inventory remains 67 authored / 0 executed / 67 unexecuted. Authenticated server and Delphi runtime equivalence remain pending.

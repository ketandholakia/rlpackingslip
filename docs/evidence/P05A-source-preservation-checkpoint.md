# P05-A source preservation checkpoint through R4

**SOURCE PRESERVATION ONLY**

**RUNTIME QUALIFICATION BLOCKED**

**PRODUCTION ISSUE DISABLED**

**P05-B NOT AUTHORIZED**

Operator authorization covers a local source-only preservation commit after static verification and explicit staged review. This is neither runtime nor production acceptance. Repository D:/github/RLpackingslip, branch codex/phase-05a-protected-queue. Parent/planning checkpoint: 66de9d9500af0eb011767c051f43fa88909d608b. The checkpoint commit is the first descendant of that parent with the exact subject below; its hash is reported after commit, not embedded recursively in its own contents.

Commit subject: `wip: preserve protected print queue and database qualification through P05-A-R4`.

## Qualification preserved

| Scope | Exact recorded outcomes | Boundary |
|---|---|---|
| R2B active native package | 88 PASS: 71 contracts (19 permitted, 52 required denials), nine overlapping scenarios, eight stage guards; 0 failures, 0 skipped | Exact active 001–009 fresh/upgrade, proof preservation, checksum rejection, interruption/recovery, grants/revocations and restore controls also completed. Not Delphi execution. |
| R3 authenticated SQL | 225 PASS: 31 permitted, 194 expected denials; 0 final failures, 0 skipped | Corrected package through 010; original baseline failures and harness development aborts remain documented. |
| R3 authenticated concurrency | 10 PASS, 0 failures, 0 skipped | Independent synchronized loopback TCP attachments and persisted effects. |
| R3 native ownership | 3 PASS, 0 failures, 0 skipped | Single-user native server exclusion; not FireDAC adapter execution. |
| R3 authentication telemetry | Nine principal reports plus two authentication/database negative checks passed | Srp256, ChaCha64, TCPv4 loopback; no LAN acceptance. |
| R4 Delphi | 67 authored/static registered P05-A methods, all 67 unexecuted | Runtime discovery unmeasured, 0 executed, no Delphi pass verdict. |
| Earlier phases | 109 authored methods, unexecuted | Separately counted from P05-A: total 176 = 119 unit + 57 integration. |

R1 diagnostic evidence and R2 candidate qualification are preserved in their historical context; they are not relabeled as qualification of the then-broken active baseline. R2B activation preserved old hashes/remediation history. R3 added ordinary forward 010 instead of rewriting accepted 001–009. Current runtime package is database/baseline-r3.json and the ten-version compiled manifest; baseline-active.json remains the accepted nine-version R2B prefix. All active/stage/candidate hashes are retained. See [R2B exit](P05A-R2B-exit-review.md), [R3 exit](P05A-R3-exit-review.md) and [R4 exit](P05A-R4-exit-review.md).

## Outstanding qualification

The changed Windows installation was freshly inventoried in R4. Studio 37.0 is absent and PATH selects 23.0, but the identical bin64/bds.exe Authenticode HashMismatch, Lite/repack ReadMe and Keygen directory remain. Official installation provenance, licensed edition and entitlement were not established. Signed individual compiler files do not resolve installation integrity. No suspect compiler, IDE or licensing executable was run for R4 or this checkpoint.

Two runner corrections remain uncompiled/unexecuted: T03 expects its nine authored tests rather than eight; foundation requires a new-local NUnit XML report and exactly 119 passing named cases. No test was disabled or removed. Six Python verifier checks exercise report rejection only and are not Delphi passes.

Outstanding work includes actual x64 FireDAC loaded-module/authentication/transaction/error/cleanup evidence; actual Delphi migration fresh/008/009 upgrades through 010, 005 interruption/backfill/restart/uncertain-commit and concurrent ownership; real Delphi queue operations and 010 permission regressions; application/VCL builds, UI/DPI/preview inspection and earlier-phase runtime regressions. Real multi-computer LAN, secure deployment credentials/host controls and separately authorized driver/spooler/physical printer acceptance remain open. No production issue activation or P05-B follows from this source checkpoint.

## Static verification and checkpoint-only maintenance

Successful static commands, each exit 0:

- `python -B tools/validate_bundle.py` with child-only PYTHONPATH pointing to the existing `%TEMP%/rl-p04-static-20901b1f16b948c69af49907a0348ba3` jsonschema directory: five schema/fixture pairs, six packing fixtures and backlog/prompt/spec coverage.
- `python -B tools/validate_p05a.py`: migration pins, 116 SQL blocks, 23 procedure/trigger bodies, 195 grant edges/dependencies and original 49 registrations.
- `python -B tools/validate_p05a_r2.py`: historical original hashes, candidate bytes and stage pins.
- `python -B tools/validate_p05a_r2b.py`: promoted/protected bytes, staged adapter wiring, 16 stage cases and 67-case scope.
- `python -B tools/validate_p05a_r3.py`: exact ordered 001–010 package, preserved nine-version prefix, seven module-only forward grant edges and source/manifest mapping.
- `python -X utf8 -B tools/qualify_p05a_r4.py source`: ten DPRs, referenced units, matching DPROJ MainSource, fixture registration and 176/67 authored inventories. Latest source evidence `%TEMP%/RL_R4_glsph8by/source.json`.
- `python -X utf8 -B tools/test_qualify_p05a_r4.py`: six Python report guards passed, zero failures.
- Python AST/JSON parsing, local documentation target checks and Git whitespace validation also passed. Staged SQL blobs and LF attributes are checked against catalogs before commit; the index is reviewed explicitly. These are source checks, not compiler or database execution.

Two narrowly scoped preservation fixes are included. R2/R2B validators now compare historical bytes with the catalog's immutable baseline_commit rather than moving HEAD, so they continue to work after this commit. Explicit LF rules cover candidate-r2/candidate-r3/stages SQL as well as top-level migrations, preventing Windows checkout conversion from invalidating qualified hashes. No SQL byte or runtime behavior was changed by these preservation fixes.

## Hygiene and scope review

113 incoming Git-visible paths were reviewed: 26 tracked modifications and 87 untracked source/evidence files. They are all attributable to the requested phases; no unrelated Git-visible change was identified. This document and the resumption prompt add two paths, producing 115 explicitly reviewed paths for the checkpoint. The complete per-path primary classifications follow below; shared files contain cumulative changes from several phases.

Every selected file is text with an allowed source/document/catalog extension. Filename/content scans found no selected FDB/security database/backup, credential/private key, executable/DLL/DCU/build output, temporary qualification environment, customer spreadsheet or sensitive diagnostic log. No private-key/access-token/literal-password pattern was found. The scripts' generated credentials exist only in future execution paths, not as committed secrets; SQL actor/fence fixtures use documented synthetic identities.

27 ignored local paths are excluded, including 15 third-party DLLs, runtime data/configuration and local/private notes. The ignored local P00 risk register is not staged. No database was opened or queried. Metadata-only inventory of ignored paths was used to confirm exclusion; no ignored customer/credential contents were copied. Existing third-party SOURCE.md and distribution license texts were reviewed: they document the official hash-pinned Firebird archive and local extraction. No third-party binary is staged or redistributed by this checkpoint. Deployment redistribution (including transitive ICU/MSVC/zlib notices and terms) remains a separate release review; this source commit is not that approval.

Review metadata is retained outside Git in `%TEMP%/RL_source_checkpoint_g444s01b/review.json`; it records selected path sizes/hashes/classification and hygiene results. Unstaged/ignored material remains untouched. No blanket staging, compiler invocation, database/server/account operation, printer/spooler operation, push or merge is authorized or performed here.

## Reviewed path inventory

### Evidence, compatibility and backlog documentation

- backlog.csv
- database/README.md
- docs/evidence/P00-compatibility-matrix.md
- docs/evidence/P04-runtime-qualification-checklist.md
- docs/evidence/P05A-baseline-gap-analysis.md
- docs/evidence/P05A-database-contract.md
- docs/evidence/P05A-exit-review.md
- docs/evidence/P05A-implementation-report.md
- docs/evidence/P05A-security-grant-matrix.md
- docs/evidence/P05A-test-matrix.md
- docs/evidence/P05A-transaction-boundaries.md

### P05-A implementation, tests and adapter wiring

- database/009_protected_queue.sql
- src/application/RL.DatabaseConnections.pas
- src/application/RL.PrintQueue.pas
- src/infrastructure/RL.DatabaseProfileFile.pas
- src/infrastructure/RL.FireDACPrintAgentQueue.pas
- tests/integration/RL.T05AFirebirdTests.pas
- tests/integration/RadheT05AIntegration.dpr
- tests/integration/RadheT05AIntegration.dproj
- tests/integration/T05A-issue.sql
- tests/integration/T05A-ready.sql
- tests/integration/T05A-stale.sql
- tests/integration/fixtures/t05a-r2-legacy.sql
- tests/unit/RL.PrintQueueTests.pas
- tools/validate_p05a.py

### R1 native qualification

- docs/evidence/P05A-R1-authorization-results.md
- docs/evidence/P05A-R1-concurrency-results.md
- docs/evidence/P05A-R1-exit-review.md
- docs/evidence/P05A-R1-findings-register.md
- docs/evidence/P05A-R1-fresh-install.md
- docs/evidence/P05A-R1-native-sql-review.md
- docs/evidence/P05A-R1-recovery-review.md
- docs/evidence/P05A-R1-upgrade-rehearsal.md
- tests/integration/fixtures/t05a-r1-catalog.sql
- tests/integration/qualify_p05a.py

### R2 migration remediation

- adr/ADR-015-controlled-migration-baseline-correction.md
- database/baseline-r2.json
- database/candidate-r2/000_stage_ledger.sql
- database/candidate-r2/002_authorization.sql
- database/candidate-r2/003_customer_masters.sql
- database/candidate-r2/005_backfill.sql
- database/candidate-r2/005_dispatch_drafts.sql
- docs/evidence/P05A-R2-baseline-governance.md
- docs/evidence/P05A-R2-exit-review.md
- docs/evidence/P05A-R2-fresh-install.md
- docs/evidence/P05A-R2-interruption-recovery.md
- docs/evidence/P05A-R2-native-regressions.md
- docs/evidence/P05A-R2-remediation.md
- docs/evidence/P05A-R2-restore-safety.md
- docs/evidence/P05A-R2-transaction-strategy.md
- docs/evidence/P05A-R2-upgrade.md
- tests/integration/qualify_p05a_r2.py
- tools/validate_p05a_r2.py

### R2 remediation promoted by R2B

- database/002_authorization.sql
- database/003_customer_masters.sql
- database/005_dispatch_drafts.sql

### R2B activation and R3 ten-version package

- src/application/RL.MigrationManifest.pas

### R2B active baseline and staged adapter

- database/baseline-active.json
- database/stages/000_stage_ledger.sql
- database/stages/005_backfill.sql
- database/stages/005_stage_access.sql
- docs/evidence/P05A-R2B-active-migration-qualification.md
- docs/evidence/P05A-R2B-baseline-activation.md
- docs/evidence/P05A-R2B-delphi-adapter.md
- docs/evidence/P05A-R2B-exit-review.md
- docs/evidence/P05A-R2B-regression-results.md
- docs/evidence/P05A-R2B-risk-register.md
- src/app/RadheLabels.dpr
- src/application/RL.MigrationRunner.pas
- src/application/RL.PackagedMigrationSql.pas
- src/application/RL.StagedMigrations.pas
- src/infrastructure/RL.FireDACConnector.pas
- src/infrastructure/RL.FireDACMigrationTarget.pas
- src/infrastructure/RL.PackagedMigrationSource.pas
- src/migrate/RadheMigrate.dpr
- src/printagent/RadhePrintAgent.dpr
- tests/integration/RadheT01Integration.dpr
- tests/integration/RadheT02Integration.dpr
- tests/integration/fixtures/t03-actors-and-limits.sql
- tests/integration/qualify_p05a_r2b.py
- tests/unit/RL.PackagedMigrationSqlTests.pas
- tests/unit/RL.StagedMigrationTests.pas
- tools/validate_p05a_r2b.py

### R3 authenticated server and forward correction

- adr/ADR-016-forward-module-lock-privileges.md
- database/010_module_lock_privileges.sql
- database/baseline-r3.json
- database/candidate-r3/010_module_lock_privileges.sql
- database/candidate-r3/manifest.json
- docs/evidence/P05A-R3-authenticated-server-plan.md
- docs/evidence/P05A-R3-authentication-results.md
- docs/evidence/P05A-R3-cleanup-verification.md
- docs/evidence/P05A-R3-concurrency-results.md
- docs/evidence/P05A-R3-effective-permissions.md
- docs/evidence/P05A-R3-environment-isolation.md
- docs/evidence/P05A-R3-exit-review.md
- docs/evidence/P05A-R3-risk-register.md
- docs/evidence/P05A-R3-security-findings.md
- tests/integration/qualify_p05a_r3.py
- tools/validate_p05a_r3.py

### R4 runtime qualification preparation

- docs/evidence/P05A-R4-build-results.md
- docs/evidence/P05A-R4-dunitx-results.md
- docs/evidence/P05A-R4-exit-review.md
- docs/evidence/P05A-R4-findings-register.md
- docs/evidence/P05A-R4-firedac-runtime.md
- docs/evidence/P05A-R4-migration-adapter.md
- docs/evidence/P05A-R4-regression-results.md
- docs/evidence/P05A-R4-runtime-qualification-checklist.md
- docs/evidence/P05A-R4-toolchain-verification.md
- tools/qualify_p05a_r4.py
- tools/test_qualify_p05a_r4.py

### Repository hygiene and byte preservation

- .gitattributes

### Runner corrections (R4) and R2B registrations

- tests/integration/RadheT03Integration.dpr
- tests/unit/RadheFoundationTests.dpr

### Source checkpoint and future resumption specification

- docs/evidence/P05A-source-preservation-checkpoint.md
- docs/prompts/P05A-R4R-runtime-resumption.md

## Runtime resumption

Use [P05-A-R4R resumption prompt](../prompts/P05A-R4R-runtime-resumption.md) and the [R4 exact command/fixture checklist](P05A-R4-runtime-qualification-checklist.md). First establish verified official licensed Delphi 12 Win64. Then run guarded clean Debug/Release builds for the eight real application/test targets, execute and reconcile all 67 named P05-A tests plus the separate earlier-phase cases, keep isolated R3-style fixtures alive through actual FireDAC/adapter/queue tests, finish missing failure/recovery probes, inspect VCL behavior and record cleanup. Stop at runtime exit review. No automatic P05-B, production issue, printing or push follows.

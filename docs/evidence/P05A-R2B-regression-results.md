# R2B regression inventory and results

All 49 prior P05-A methods remain authored and registered. Added 16 staged migration methods and two fixed-backfill parser methods. The scoped inventory is 67 authored Delphi tests, with zero executed, zero runtime passes and 67 unexecuted. Across the repository there are 176 Test method declarations, comprising 119 unit and 57 integration methods. That declaration count is not an execution result.

| New source method | Behavior under test |
|---|---|
| FreshInstallation | One transaction per version and staged 005 progression |
| SequentialUpgrade | Only missing versions applied |
| MetadataCompletion | Marker committed while ledger remains 004 |
| BeforeMetadataCommit | Failed metadata validation rolls back |
| AfterMetadataCommit | Restart detects committed metadata |
| DuringBackfill | Interrupted backfill retains prior durable state |
| BackfillRollback | Failed coverage verification rolls back |
| RecoverAfterRestart | Resume without repeating DDL |
| RepeatedRecovery | Completed backfill is not repeated |
| InvalidChecksum | Persisted binding rejects a wrong hash |
| UnexpectedStage | Unknown state rejected |
| ConcurrentAttempt | Exclusive owner conflict stops work |
| IncompleteStartup | Metadata state rejects application startup |
| IncompleteAgentStartup | Provisioned state rejects agent startup |
| LedgerConsistency | COMPLETE without the ledger rejected |
| UncertainCommitNeverRetries | Failed acknowledgement stops progression |
| AcceptsFixedBackfill | Parser accepts the pinned DSQL operation |
| RejectsArbitraryUpdate | Parser rejects unrelated durable mutations |

The stage fixture uses transactional in-memory state to retain only committed effects and inject interruption boundaries. Existing runner tests cover invalid script bytes before transactions, missing backup evidence, schema rollback and uncertain commits. These tests remain unexecuted pending a verified Delphi toolchain.

The final native run completed 71 contract checks, nine overlap scenarios and eight additional stage checks, for **88 named native outcomes passed, zero failed and zero skipped**. Expected denials are included. The 71 contracts comprise 19 permitted outcomes and 52 required denials. Fresh installation, upgrade, catalog inspection, interruption recovery, three tampered-source rejections and restore controls also completed. These scenario-level assertions are reported separately rather than inflating the 88 named count.

Static validation passed for the bundle, active migration package, candidate-to-active comparison, adapter wiring, new test registration and git diff --check. The first whitespace check found an extra space in the migration README, which was removed. No Delphi test outcome is inferred from native execution or static checks.


## Independent repeat qualification — 2026-12-20

The incoming working tree already contained the R2B implementation and reports. They were preserved and reviewed; no implementation rewrite was necessary. Repeated the exact full active-file command above with console redirection to `%TEMP%/r2b-revalidation-20261220.txt`. Process exit 0. Python 3.13.17, PowerShell 7.7.1; pinned Firebird archive verified by the harness. No compiler or shared service was invoked.

Disposable run root: `C:\Users\ketan\AppData\Local\Temp\RLqueue_R2B_mzi949av`. Console SHA-256: `e40fbe5dc0e2db93d841eff27445c28178a0d8464e9871c70d00ff884352475e`. Numbered SQL, commands and native output remain in that root's run.log. This repeat passed 71 contract outcomes, nine overlapping scenarios and eight stage guards: **88 passed, 0 failed, 0 skipped**. Fresh 001–009, corrected 008–009 upgrade, sentinel preservation, backup recovery, process interruption/recovery, three checksum rejections, grants/revocations and restore hold/epoch rotation also completed. Sentinel digest for this repeat: `6333ec392a310350c7053b57e186e352ba858029b0ada6273ec56d3d68bfe0f3`.

Static R2B, P05-A and R2 validators passed. Bundle validation initially failed with ModuleNotFoundError for jsonschema in default Python; rerunning with PYTHONPATH set to the existing `%TEMP%/rl-p04-static-20901b1f16b948c69af49907a0348ba3` passed without installation. git diff --check passed. These are source checks, not Delphi execution. The scoped Delphi inventory remains 67 authored / 0 executed / 67 unexecuted. Authenticated server and Delphi runtime equivalence remain pending.

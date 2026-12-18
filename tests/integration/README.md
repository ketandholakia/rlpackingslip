# Phase 1 T01 Firebird integration tests

The Win64 integration suite is separate from the unit runner. Use it only after toolchain approval and explicit authorization to run against an isolated disposable Firebird environment. It connects through the project FireDAC adapter and uses the same migration runner, packaged migrations and recovery-evidence verifier as the operator tool. It does not invoke a print agent, spooler, or physical printer.

## Disposable fixtures

Use three databases with distinct, independently verified database GUIDs on an approved loopback Firebird instance at `127.0.0.1` on a port other than 3050. Configure each required alias exactly as shown.

| Alias | Setup |
|---|---|
| `RL_T01_FRESH` | UTF8 dialect 3 database in single-user shutdown, with only the committed migration 000 ledger and no rows in it. Prepare rehearsal, backup and restore evidence for applying 001 and 002. |
| `RL_T01_UPGRADE` | UTF8 dialect 3 database in single-user shutdown, with the exact version 001 checksum in the ledger. Apply [t01-upgrade.sql](fixtures/t01-upgrade.sql) as its owner and commit the sentinel before capturing backup and recovery evidence for 002. |
| `RL_T01_RUNTIME` | Separate online fixture with current migrations. As the owner, provision the named fixture logins `T01_OPERATOR`, `T01_DISABLED`, and `T01_AGENT`. Grant only `RL_OPERATOR` to the first two and only `RL_AGENT` to the last. Apply and commit [t01-roles-and-claims.sql](fixtures/t01-roles-and-claims.sql) on this fixture only. The script creates synthetic data and an open queue gate for generation 7. Keep this fixture disconnected from all print hosts and agents. |

Keep scenario and profile INIs, backups, verified recovery evidence, credentials and NUnit XML outside Git. Configure owner profiles with blank `RoleName`, operator profiles with `RL_OPERATOR` and the agent profile with `RL_AGENT`. Use distinct Windows Credential Manager entries for each fixture login. See the [Phase 1 profile format](../../docs/evidence/P01-implementation-plan.md#firedac-connection-adapter-and-startup) and [recovery evidence format](../../database/README.md#operator-migration-tool).

The scenario file supplies absolute local paths.

```ini
[T01]
PackageRoot=C:\T01\package
FreshOwner=C:\T01\fresh-owner.ini
FreshRecovery=C:\T01\fresh-evidence.ini
UpgradeOwner=C:\T01\upgrade-owner.ini
UpgradeRecovery=C:\T01\upgrade-evidence.ini
RuntimeOwner=C:\T01\runtime-owner.ini
Operator=C:\T01\operator.ini
DisabledOperator=C:\T01\disabled-operator.ini
Agent=C:\T01\agent.ini
```

After approval, from the qualified Athens command environment run `msbuild tests\integration\RadheT01Integration.dproj /t:Build /p:Config=Debug /p:Platform=Win64`. Run the resulting `RadheT01Integration.exe --disposable "<scenario.ini>" "<new-report.xml>"` once per prepared set of fixtures. Capture the exact commands, versions, console and NUnit XML outputs, and exit codes. The runner returns 0 only when all six cases pass, 1 for an incomplete or failed suite, or 2 for usage or runner failure.

The race case first closes an uncommitted claim and verifies that it left the job, attempts, fence and audit unchanged. It then interleaves two simultaneously open attachments with explicit NOWAIT transactions. It holds the first claim uncommitted while the contender attempts the same row and a different row. After committing the winner it verifies the remaining attempt is blocked, a stale fence cannot finalize the winner, and only one claim, fence, and audit event persisted. The test intentionally leaves the winning synthetic attempt in `SUBMITTING`. Restore or reprovision the disposable runtime fixture before rerunning. Reprepare the fresh and version-001 databases as well. The suite does not automatically drop, reset, restore, or bring any database online.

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

## Phase 2 T02 Masters integration tests

Use an approved disposable UTF8 dialect 3 database owned by `T02_OWNER` at `127.0.0.1:43050` under alias `RL_T02_MASTERS`. Prepare the database through [migration 004](../../database/README.md) with the reviewed recovery evidence and bring it online separately. Use the dedicated alias only for this fixture and keep concurrent writers out during the suite. Run once on a fresh migration path and again on a verified upgraded copy, each with its own known database GUID and recovery evidence. The runner checks the exact ledger and live GUID. It expects seven distinct credentials and the same verified x64 client in every profile.

Create the seven named fixture logins in the isolated security database using the approved credential workflow. Apply [t02-actors.sql](fixtures/t02-actors.sql) once as the named database owner on each prepared copy. This sets the native role grants and the six application actor rows. The disabled admin retains the native role so the test exercises the application account check in Firebird. Use separate Windows Credential Manager entries. Keep scenario files, profiles, credentials, databases, backup evidence and reports outside Git.

| Scenario key | Login | Profile role |
|---|---|---|
| Owner | `T02_OWNER` | Blank |
| Admin | `T02_ADMIN_A` | `RL_ADMIN` |
| SecondAdmin | `T02_ADMIN_B` | `RL_ADMIN` |
| Operator | `T02_OPERATOR` | `RL_OPERATOR` |
| Supervisor | `T02_SUPERVISOR` | `RL_SUPERVISOR` |
| DisabledAdmin | `T02_DISABLED_ADMIN` | `RL_ADMIN` |
| Agent | `T02_AGENT` | `RL_AGENT` |

Each scenario value is an absolute local profile path.

```ini
[T02]
Owner=C:\T02\owner.ini
Admin=C:\T02\admin.ini
SecondAdmin=C:\T02\second-admin.ini
Operator=C:\T02\operator.ini
Supervisor=C:\T02\supervisor.ini
DisabledAdmin=C:\T02\disabled-admin.ini
Agent=C:\T02\agent.ini
```

After explicit build and qualification approval, use the verified Delphi 12 Athens command environment. From the repository root run:

```powershell
msbuild tests\integration\RadheT02Integration.dproj /t:Build /p:Config=Debug /p:Platform=Win64
.\tests\integration\Win64\Debug\RadheT02Integration.exe --disposable "C:\T02\scenario.ini" "C:\T02\evidence\t02-nunit.xml"
```

Create the approved evidence directory before execution and use a new report name for each run. Exit 0 requires all six passing cases. Exit 1 indicates a failed or incomplete suite and exit 2 indicates invalid invocation or runner failure. Capture command lines, versions, exact exit codes, the six per-case results, console output and NUnit XML. Keep raw artifacts operator-only. The suite commits synthetic rows and audit records and rolls back the explicit denial and rollback probes. Verify retained rows as evidence, then restore or reprovision the disposable database separately before rerunning. The runner does not install a service, create users, run migrations, or reset databases.

## Phase 3 T03 dispatch integration tests

Use a dedicated, approved disposable UTF8 dialect 3 database owned by `T03_OWNER`, at `127.0.0.1:43051` under alias `RL_T03_DISPATCH`. Rehearse the full 001–008 migration path on a fresh database, 005–007 on a verified 004 restore seeded using [t03-upgrade-seed.sql](fixtures/t03-upgrade-seed.sql), 006–007 on a verified matching 005 restore, and 007 on a verified 006 restore. Run [t03-upgrade-verify.sql](fixtures/t03-upgrade-verify.sql) against the upgraded copy before fixture privileges. Use the [migration recovery process](../../database/README.md) for each rehearsal and use a distinct new NUnit report name. Also apply 008 to a verified 007 restore per the [issued proof rehearsal](../../database/README.md#issued-proof-preview-migration-008). Run the suite on both the fresh and upgraded 008 databases. Verify the exact database GUID and eight-version manifest before fixture setup.

Create the named logins separately in the isolated security database. Run [t03-actors-and-limits.sql](fixtures/t03-actors-and-limits.sql) as the named disposable owner after bringing the verified target online. The fixture seeds synthetic limits, a synthetic template/logo/profile context, and **test-only issue grants**. Migration 006 itself withholds application issue grants until P04. Never apply the synthetic context or proof fixture to a production database.

```ini
[T03]
Owner=C:\T03\owner.ini
Admin=C:\T03\admin.ini
Operator=C:\T03\operator.ini
Supervisor=C:\T03\supervisor.ini
```

Use independent Windows Credential Manager entries for `T03_OWNER` with blank role, `T03_ADMIN` with `RL_ADMIN`, `T03_OPERATOR` with `RL_OPERATOR` and `T03_SUPERVISOR` with `RL_SUPERVISOR`. All profiles use the same qualified client and database GUID. After build and live qualification approval, use the genuine licensed Delphi 12 Athens command environment.

```powershell
msbuild tests\integration\RadheT03Integration.dproj /t:Build /p:Config=Debug /p:Platform=Win64
.\tests\integration\Win64\Debug\RadheT03Integration.exe --disposable "C:\T03\scenario.ini" "C:\T03\evidence\t03-nunit.xml"
```

Exit 0 requires eight passing cases. Exit 1 indicates failed or incomplete execution and exit 2 invalid invocation or runner failure. Record tool versions, console output, exact exit code, NUnit report, database ledger and observer results. The first six cases check complete round-trip and stable numeric line/box IDs, automatic numbers and missing PO issue denial, overlapping draft revision, direct durable-write denial and rollback after a late invalid component, correction identity/reason/token replay, and issue late-proof rollback, overlapping issue, exact replay, mismatched tokens, JSON escaping, content/proof hashes and frozen snapshots. The two lifecycle cases check combined list filters, descending cursor, supervisor authorization, overlapping/stale transition attempts, exact-token resolution and replay, cancellation reason, issued closure and cancellation, and unchanged issued snapshots and synthetic terminal print facts. The layout validator returns synthetic proof bytes only. P04 layout and physical printer qualification remain separate. No migration, service install, physical print or production data is performed by the test runner. Keep fixture data and reports local and restore the disposable backup before reruns.

For VCL qualification after approval, use `RadheLabels.exe --dispatch "<operator-profile.ini>"` against the same disposable schema. Verify active master lookup, date format, optional draft PO fields, automatic numbering, repeated products, generated and mixed packing, partial/replace confirmation, line reorder, Ctrl+S, exact UUID load and conflict reload, correction from an issued fixture and close/discard prompts. Open Dispatch list and test each filter alone and combined, oldest/newest page behavior, selected draft opening, cancellation reason display, and role/state-specific actions. Repeat with the supervisor profile for cancellation and closure, confirmation, stale selections, and reconciliation of an uncertain lifecycle acknowledgement using the original token. Confirm the editor retains unrelated unsaved edits and clears the affected terminal draft after acknowledgement. Check 100%, 150% and 200% display scaling, keyboard and text legibility. Production issue controls remain dependent on a qualified P04 validator and stock context.

For the supervisor lifecycle recovery path, test a lost acknowledgement through approved disposable infrastructure. Verify a saved original request under the Windows user's LocalAppData `RadheLabels\Lifecycle` directory, keyed by the target database GUID and credential-target hash. Restart the desktop and confirm Resolve action remains available and another terminal action stays disabled until reconciliation. Open a second instance with the same profile during an in-flight action and verify its exclusive operation lease prevents premature reconciliation. Authored unit cases exercise the file journal using a uniquely created temporary directory and exact record clearing. The direct integration store tests inject no desktop journal.

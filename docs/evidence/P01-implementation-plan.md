# P01 Foundation implementation plan

The operator approved conditional Phase 1 for source-only development and authorized the local baseline commit. Phase 0 baseline `e975050` is the starting point for `phase-01-foundation`. Delphi builds and live Firebird, LAN, and printer qualification remain pending.

| Backlog item | Source work | T01 acceptance evidence to collect |
|---|---|---|
| RL-001 Foundation | Establish the application and print-agent composition roots and enforce the domain, application, infrastructure and presentation dependency boundaries from specification 04. Keep SQL outside VCL forms and printer submission outside the desktop application. | Build both Win64 projects with qualified Athens and run the foundation DUnitX suite. |
| RL-102 Migrations | Review the draft `001_initial.sql` and keep the existing migration path. Add a version and checksum inventory, a compatibility check, and an explicit upgrade entry point. Document backup, dry run on a copy, and recovery for each migration. | Apply migrations to fresh and upgrade fixtures, check schema versions and checksums, and exercise rejection, rollback and restore paths on disposable copies. |
| RL-103 Authorization and concurrency | After the role contract is approved, implement protected writes, least-privilege grants, immutable issue/history boundaries, optimistic revisions and atomic queue claim with owner and fence checks. | Test positive and denied SQL, competing draft saves, competing claims, stale completion and immutable record protection. |
| RL-104 Connections | Add a FireDAC factory with explicit vendor library, configured alias, bounded connection options, schema identity checks and injected credential retrieval. Keep the session local to its worker. | Verify two-client connection, timeout, reconnect and identity/version checks on the approved test environment. |
| RL-105 Print-agent foundation | Add a separate composition root with singleton ownership, heartbeat and queue interfaces. Exercise the claim/fence flow without submitting a physical job. | Run DUnitX ownership and heartbeat tests using a mock queue, then qualify the mutex and fenced claim against disposable Firebird fixtures. |

## First source increment

- RL-001 adds the Win64 VCL desktop entry point and a presentation form showing setup status. RL-105 adds a separate Win64 console entry point that exits with code 2 until queue access is configured.
- RL-102 adds a pure compatibility check for the ordered migration version and SHA-256 inventory. Exact matches are compatible, a matching prefix requires explicit upgrade, and divergent or invalid inventories are incompatible. The database reader, compiled migration manifest, and startup integration are pending.
- T01 has five DUnitX source cases in `tests/unit/RL.SchemaCompatibilityTests.pas`, with no execution results yet. Build the desktop and agent projects with qualified Athens, then compile the unit test program with DUnitX to collect actual results.

Static evidence for this increment used Git 2.56.1.windows.1 and Python 3.12.10. `git -c core.whitespace=cr-at-eol diff --check` and `python -B tools/validate_bundle.py` both exited 0. A Python check parsed both project XML files, verified their Win64 defaults and main source paths, and resolved the local units in all three entry points. T01 remains pending.

## Migration and connection source increment

- RL-102 adds an explicit migration runner that acquires exclusive maintenance, checks target inventory and packaged SHA-256 values, requires recovery evidence, and executes pending DDL and ledger writes in one transaction. It rolls back failures before commit and raises a separate error if commit cannot be confirmed.
- Provisioning step 000 creates and commits the migration ledger before the runner starts. Version 001 retains the baseline application DDL with client-level transaction statements removed. The backup, copy rehearsal and recovery procedure is recorded in `database/README.md`.
- RL-104 adds an injected connector and credential store contract, with alias and local vendor-library checks, timeouts, and per-open database identity and schema validation. The connector contract requires encrypted transport and disables automatic reconnect and command retry.
- T01 source cases now cover fresh and prefix upgrades, idempotent current-schema handling, checksum mismatch, missing recovery evidence, rollback, uncertain commit, repeated connection verification, identity mismatch, older schema, and administrator login rejection. No cases were executed.

Static validation used Python 3.12.10 and Git 2.56.1.windows.1. `python -B tools/validate_bundle.py` and `git -c core.whitespace=cr-at-eol diff --check` exited 0. A Python source check verified the two LF script hashes, their DDL-only content and all 30 preserved baseline definitions in order. It also resolved the DUnitX project units and fixture registrations. The initial DDL check omitted `CREATE SEQUENCE`; the corrected check included the baseline dispatch sequence and exited 0.

## FireDAC connection adapter and startup

The desktop and print agent now compose the verified connection factory, the FireDAC connector and the Windows Credential Manager provider. Both accept an explicit `--check-database "<absolute local profile path>"`. The desktop performs the check on a worker thread and displays only the outcome. The agent returns 0 for a verified database, 1 for an unsuccessful check, and 2 for usage. A check opens a read-only, worker-owned session and closes it before returning. The applications do not start a check without the explicit argument.

The operator can prepare a UTF-8 INI on an approved local drive for later qualification. Store the INI and runtime in access-controlled directories. The following values illustrate the format with a synthetic host and identity.

```ini
[Database]
Host=radhe-test.invalid
Port=3050
Alias=radhe_test
DatabaseGuid={A25AA009-1F41-4D43-A51D-D8515D62B19E}
VendorLib=C:\RadheLabels\Firebird\fbclient.dll
CredentialKey=RadheLabels/Test/Desktop
RoleName=RL_OPERATOR
ConnectTimeoutSeconds=5
CommandTimeoutSeconds=15
```

Use an approved DNS name or IPv4 address and the GUID obtained independently from the intended Firebird database. Reverify the GUID and profile during a supervised restore or alias change. Provision a generic Windows credential for the current Windows account using a named Firebird principal and a UTF-16LE password blob without a terminator. Use separate credential targets for the desktop and the agent. The INI holds the credential target name only. [Firebird database context variables](https://www.firebirdsql.org/file/documentation/html/en/refdocs/fblangref50/firebird-50-language-reference.html) · [Windows generic credentials](https://learn.microsoft.com/en-us/windows/win32/api/wincred/ns-wincred-credentialw)

The connector pins the accepted R1 x64 `fbclient.dll` hash, uses TCP/IP and UTF-8, requests `WireCrypt=Required`, and verifies the current attachment reports encryption and SRP256 before querying the database GUID and ordered migration ledger. Pooling, automatic reconnect, login prompts and application SQL tracing are disabled. T01 qualification must verify that the Athens FireDAC build honors the DPB connect timeout and encryption setting, applies the command timeout, and permits the monitoring and ledger reads for the approved least-privilege accounts. Exercise a wrong GUID, an outdated ledger, a rejected transport/authentication policy, and reconnect using a fresh session. [Embarcadero Firebird connection parameters](https://docwiki.embarcadero.com/RADStudio/Alexandria/en/Connect_to_Firebird_%28FireDAC%29) · [Firebird wire encryption](https://firebirdsql.org/docs/html/en/refdocs/fbconf/firebird-configuration-reference.html)

Static validation used Python 3.12.10 and Git 2.56.1.windows.1. `python -B tools/validate_bundle.py` and `git -c core.whitespace=cr-at-eol diff --check` exited 0. An inline Python check verified both entry points' local unit references, the runtime client hash against the pin and provenance, the presence of read-only startup guards, the INI example against the parser keys, and the absence of a FireDAC dependency in the VCL form. Delphi compilation, DUnitX and live qualification were deferred.

## Operator migration source increment

RL-102 adds the Win64 `RadheMigrate` entry point, a FireDAC migration target and a recovery-evidence file provider. The tool requires a named database owner, an identity match and server-enforced single-user shutdown. It leaves shutdown under operator control. The adapter shares the encrypted FireDAC connection setup with the app but uses its own write-capable maintenance attachment. It records and verifies migrations inside one explicit transaction.

The file provider matches the target GUID and migration inventories to the operator's evidence, requires a distinct rehearsal GUID and named approval and recovery references, and checks the actual backup checksum. The backup stays open without write sharing through the migration. The [migration README](../../database/README.md) describes the evidence format, remaining manual provisioning and approval steps, and the recovery path.

Four T01 DUnitX source cases cover valid evidence with a held backup, a changed backup, the wrong target or inventory, and a missing restore record. The tests were left unexecuted. Adapter compilation, verified disposable fresh and upgrade runs, and actual restore and replay checks remain pending.

Static validation used Python 3.12.10 and Git 2.56.1.windows.1. `python -B tools/validate_bundle.py` and `git -c core.whitespace=cr-at-eol diff --check` exited 0. Inline Python checks passed for all three Win64 project XML files and entry points, Pascal unit references, recovery fixture registration, documented INI fields, the pinned migration hash and supported DDL shape, and separation of the operator tool from the desktop and print-agent entry points.

## Authorization source increment

RL-103 adds version 002 with operator, supervisor, administrator and print-agent roles. It adds revision-checked draft edits, cancellation with reason, account activation controls, queue hold, and protected heartbeat, claim, snapshot read and completion. Business writes use invoker-security procedures with individual grants. Immutable snapshot and audit records, cancellation reasons, generation fences and terminal attempts have update/delete guards.

The operator tool can read version 002 as explicit DSQL blocks, and the startup adapter requests and verifies the configured application role. Three DUnitX parser cases and the [SQL authorization qualification matrix](../../database/README.md#authorization-and-t01-verification) cover the changed contracts. Compilation and Firebird execution, including grant enforcement and claim races, remain pending.

Static validation used Python 3.12.10 and Git 2.56.1.windows.1. `python -B tools/validate_bundle.py` and `git -c core.whitespace=cr-at-eol diff --check` exited 0. Inline Python checks verified both manifest hashes, all 68 DSQL blocks, the direct role grant and procedure-execute allowlists, the presence of fence and history guards, local unit references, test registration, and the startup profile example. These are source checks only.

## Print-agent source increment

RL-105 adds a machine-wide Windows mutex, a leased worker connection, and a FireDAC queue adapter. The agent requires the `RL_AGENT` role, verifies the connection using the existing schema and identity factory, and forwards the approved generation to all queue procedures. It commits heartbeats independently and runs the explicit fenced claim probe inside a rollback-only transaction. The agent closes its queue connection before releasing the host lock.

Five DUnitX source cases use an injected lock and queue to cover acquisition/cleanup order, a competing owner, queue-open failure, generation forwarding and no heartbeat retry. The [qualification entry points](../../database/README.md#print-agent-qualification-entry-points) give the pending Windows and disposable Firebird checks. The Windows backend, durable claim-to-submission flow, and physical output remain outside this increment.

Static validation used Python 3.12.10 and Git 2.56.1.windows.1. `python -B tools/validate_bundle.py` and `git -c core.whitespace=cr-at-eol diff --check` exited 0. Inline Python source checks verified the Win64 project, local unit references, fixture registration, the unchanged authorization migration hash, procedure bindings, ownership order, the rollback-only probe, and the absence of spooler submission calls.

## T01 integration source

The [Win64 T01 suite](../../tests/integration/README.md) exercises the same packaged migration loader and recovery evidence path as the operator tool. Six authored cases cover fresh and upgrade migrations, role and active-account denials, immutable issued history, and overlapping fenced claims on distinct attachments. Execution and acceptance remain pending in the [Phase 1 exit review](P01-exit-review.md).

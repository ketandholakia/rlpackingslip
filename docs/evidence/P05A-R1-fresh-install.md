# R1 fresh installation and isolation

**Blocked on the exact baseline.** Tested 2026-12-20 from 66de9d9500af0eb011767c051f43fa88909d608b with the original 26 uncommitted paths preserved. PowerShell 7.7.1, Git 2.56.1.windows.2, Python 3.13.17. No compiler invocation.

## Revalidated environment

Get-CimInstance Win32_Service found FirebirdServerDefaultInstance running from C:\Program Files (x86)\Firebird\Firebird_5_0. Get-NetTCPConnection showed PID 4080 listening on :: port 3050. A bounded TcpClient connection to 127.0.0.1:3050 succeeded and closed without opening a database. The existing service and related users, files and configuration were excluded from qualification.

isql and gbak were absent from PATH but present in that installation. PE headers showed x86 (014C) for server, client, isql, gbak and engine13. File versions were WI-V5.0.4.1812. These unsigned files matched the corresponding official release archive bytes. The project-local third_party/firebird/5.0.4.1812-x64-client/fbclient.dll was AMD64 (8664), same version, SHA-256 0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6. Its package lacks the embedded engine. The repository provided Delphi fixture runners and synthetic SQL, no active disposable instance with verified login credentials.

Verified the [official release](https://github.com/FirebirdSQL/firebird/releases/tag/v5.0.4) asset digest via the GitHub API. The x86 ZIP SHA-256 was e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a. Downloaded reference bytes to temporary storage only. No installation, service registration, TCP server startup, security database extraction or shared config change.

## Reproduction and exit codes

The [qualification driver](../../tests/integration/qualify_p05a.py) accepts the pinned ZIP, never an existing target database. Commands below use the original directory names. For a repeat, allocate a new empty temporary directory for the reference ZIP.

```powershell
$d = Join-Path $env:TEMP 'rl-r1-f51de7064c09489c80a5c8f56e3d0248'
curl.exe -fsSL --max-time 90 -o "$d\ref.zip" https://github.com/FirebirdSQL/firebird/releases/download/v5.0.4/Firebird-5.0.4.1812-0-windows-x86.zip
python -X utf8 -B tests/integration/qualify_p05a.py "$d\ref.zip" | Tee-Object -FilePath "$d\qualification.txt"
python -X utf8 -B tests/integration/qualify_p05a.py "$d\ref.zip" --restore-only
```

Download exit 0. Main run exit 2 deliberately indicates the broken accepted chain after completing diagnostics. Restore-only exit 0 covers the separate diagnostic restore. Temporary run directories RLqueue_w8er5ca7 and RLqueue_n3hqk7ef contain run.log, numbered DSQL inputs and barrier outputs outside Git. The following command form is expanded by the driver for each local attachment. It records exact process arguments and return codes. No password arguments or server connections.

```text
isql.exe -bail -m -q -n -ch UTF8 -user R1_OWNER <absolute-temporary-fdb> -i <numbered-file.sql>
isql.exe -bail -m -q -n -ch UTF8 -user T05_OPERATOR -role RL_OPERATOR <absolute-temporary-fdb> -i <numbered-file.sql>
```

Only the embedded Engine13 provider is enabled. DatabaseAccess is restricted to the random run directory. Classic mode permits overlapping processes. No host/alias syntax. Each create requires a nonexistent path. Registration verifies engine 5.0.4, database path, owner, GUID, UTF8 and dialect 3. Subsequent SQL verifies GUID, actor, role and null remote protocol on that attachment before work. File inputs use bail, explicit transactions and no automatic DDL commits. The runner checks process status, SQLSTATE and expected error markers. Interactive winner sessions additionally verify the probe before sending DML and check the transcript before commit.

## Exact results

| Input | GUID | Native result |
|---|---|---|
| fresh.fdb, 001 through 009 | ED1F5400-2B95-4369-A532-2B030E919BFF | 004.sql exit 1, SQLSTATE 42000, SQLCODE -104, unexpected WITH in 002.013. Reconnect showed zero ledger rows and no APP_USER. |
| exact8.fdb, 001 through 008 | 054812C6-BAD7-4490-92FC-E7E252FAB5A1 | 010.sql exit 1, same parser error and zero ledger rows. |

Both started with a committed empty 000 ledger and used one pending-migrations transaction. Errors stopped execution before 009. The separate [diagnostic rehearsal](P05A-R1-upgrade-rehearsal.md) cannot qualify either original target.

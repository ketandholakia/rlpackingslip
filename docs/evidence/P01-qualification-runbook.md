# Phase 1 qualification runbook

**Prepared for operator review. Nothing in this runbook has been executed.** Qualify source revision `94eba84` from `phase-01-foundation` after the operator authorizes the builds and the disposable Firebird run. Use a separate clean checkout at that exact revision. The documentation commit containing this runbook is outside the build input. Phase 1 acceptance remains blocked. Phase 2 stays on hold.

## 1. Confirm the qualification environment

- Use a trusted Windows x64 workstation or VM with officially licensed Delphi 12.3 Athens, Win64 VCL, FireDAC and the matching DUnitX sources. Record the edition, build, redacted license confirmation and approved compiler path. The previous toolchain blocker must be cleared before invoking any build.
- Use a separately approved Firebird 5 test instance on the qualification VM with its own security database. The example uses `127.0.0.1:43050`. Verify the listener PID, installation root, test-only aliases and data paths. Keep the shared `RL1:3050` instance outside this procedure.
- Use an operator-approved named owner `T01_OWNER` on that test instance, with database creation rights for the fixtures. Provision separate named fixture logins `T01_OPERATOR`, `T01_DISABLED` and `T01_AGENT` in the isolated security database. Handle initial login creation in the approved administration tool with credential values kept out of SQL files, shell history and evidence.
- The examples use `C:\T01\package` for a clean local checkout of the approved revision and `C:\T01` for private profiles, backups and run output. Use an access-controlled test volume and a distinct run directory per attempt. Keep Firebird backups, owner password files, output XML and logs outside Git.
- Keep the runtime fixture isolated from any physical printer and production print agent. These commands exercise loopback database and host-lock behavior. Two-computer LAN, printer proof and the Phase 0 exit decision remain separate gates.

## 2. Build the Win64 artifacts

Open the **verified Athens RAD Studio Command Prompt**. Start `pwsh -NoProfile` from that prompt so PowerShell 7 inherits the Athens build environment. Use the full approved MSBuild path. The example uses the locally reviewed Visual Studio 2022 Build Tools location. Check the approved DUnitX source directory contains `DUnitX.TestFramework.pas` and `DUnitX.Loggers.Xml.NUnit.pas`. Replace the directory with the approved bundled location if the install differs. [Athens MSBuild documentation](https://docwiki.embarcadero.com/RADStudio/Athens/en/MSBuild) · [Athens Win64 compiler](https://docwiki.embarcadero.com/RADStudio/Athens/en/DCC64.EXE%2C_the_Delphi_64-bit_Command_Line_Compiler)

```powershell
$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$Root = 'C:\T01\package'
$Run = 'C:\T01\runs\P01-001'
$Build = Join-Path $Run 'bin'
$UnitOut = Join-Path $Build 'unit'
$MSBuild = 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe'
$ApprovedBDS = Read-Host 'Verified Delphi 12.3 Athens installation root'
if (-not $env:BDS -or -not $ApprovedBDS -or
    (Resolve-Path -LiteralPath $env:BDS).Path -ne (Resolve-Path -LiteralPath $ApprovedBDS).Path) {
    throw 'The shell must inherit the approved Athens environment.'
}
$Dcc64 = Join-Path $env:BDS 'bin\dcc64.exe'
$DUnitX = Join-Path $env:BDS 'source\DUnitX'
$DelphiLib = Join-Path $env:BDS 'lib\Win64\release'
$ResolvedDcc64 = (Get-Command dcc64.exe -CommandType Application).Source
if ($ResolvedDcc64 -notin @($Dcc64, (Join-Path $env:BDS 'bin64\dcc64.exe'))) {
    throw 'The approved Athens compiler must resolve first on PATH.'
}

if (Test-Path -LiteralPath $Run) { throw 'Choose a new run directory.' }
Set-Location -LiteralPath $Root
$Revision = git rev-parse HEAD
if ($LASTEXITCODE -ne 0 -or $Revision -ne '94eba846478523ac830df07fb6c1f5a4610eb54a') {
    throw 'Unexpected qualification revision.'
}
$Worktree = @(git status --porcelain)
if ($LASTEXITCODE -ne 0 -or $Worktree.Count) { throw 'Qualification requires a clean checkout.' }
foreach ($Required in @($MSBuild, $Dcc64, "$env:BDS\bin\CodeGear.Delphi.Targets",
    "$DUnitX\DUnitX.TestFramework.pas", "$DUnitX\DUnitX.Loggers.Xml.NUnit.pas")) {
    if (-not (Test-Path -LiteralPath $Required -PathType Leaf)) { throw "Missing approved build input: $Required" }
}
New-Item -ItemType Directory -Path $Run, $Build, $UnitOut | Out-Null

function Invoke-Q {
    param([string]$Name, [string]$Tool, [string[]]$Arguments, [int]$ExpectedExit = 0)
    $Log = Join-Path $Run "$Name.log"
    if (Test-Path -LiteralPath $Log) { throw "Use a unique evidence log name: $Name" }
    @("StartUtc=$([DateTime]::UtcNow.ToString('o'))", "Tool=$Tool",
      "Arguments=$(ConvertTo-Json -InputObject $Arguments -Compress)") |
        Set-Content -LiteralPath $Log -Encoding utf8
    & $Tool @Arguments 2>&1 | Tee-Object -FilePath $Log -Append
    $Code = $LASTEXITCODE
    @("Exit=$Code", "EndUtc=$([DateTime]::UtcNow.ToString('o'))") |
        Add-Content -LiteralPath $Log -Encoding utf8
    if ($Code -ne $ExpectedExit) { throw "$Name exited $Code (expected $ExpectedExit)." }
}

@("Revision=$Revision", "BDS=$env:BDS", "PathDcc64=$ResolvedDcc64", "Host=$env:COMPUTERNAME") |
    Set-Content -LiteralPath "$Run\baseline.txt" -Encoding utf8
Get-Item -LiteralPath $Dcc64,$MSBuild |
    Select-Object FullName,@{Name='Version'; Expression={$_.VersionInfo.FileVersion}} |
    Format-List | Out-File "$Run\versions.txt" -Encoding utf8
Get-FileHash -LiteralPath $Dcc64,$MSBuild -Algorithm SHA256 |
    Format-List | Out-File "$Run\tool-hashes.txt" -Encoding utf8
Get-FileHash -LiteralPath "$DUnitX\DUnitX.TestFramework.pas","$DUnitX\DUnitX.Loggers.Xml.NUnit.pas" -Algorithm SHA256 |
    Format-List | Out-File "$Run\dunitx-source-hashes.txt" -Encoding utf8
Invoke-Q msbuild-version $MSBuild @('-version', '-nologo')

$Projects = [ordered]@{
    desktop = 'src\app\RadheLabels.dproj'
    agent = 'src\printagent\RadhePrintAgent.dproj'
    migrate = 'src\migrate\RadheMigrate.dproj'
    t01 = 'tests\integration\RadheT01Integration.dproj'
}
foreach ($Item in $Projects.GetEnumerator()) {
    $Output = Join-Path $Build $Item.Key
    New-Item -ItemType Directory -Path $Output | Out-Null
    $Flags = @($Item.Value, '/t:Build', '/p:Config=Debug', '/p:Platform=Win64',
      "/p:DCC_ExeOutput=$Output", "/p:DCC_DcuOutput=$Output", '/v:normal', '/nologo')
    if ($Item.Key -eq 't01') { $Flags += "/p:DCC_UnitSearchPath=$DUnitX" }
    Invoke-Q "build-$($Item.Key)" $MSBuild $Flags
}

Push-Location -LiteralPath "$Root\tests\unit"
try {
    Invoke-Q build-unit $Dcc64 @('-B', "-E$UnitOut", "-N0$UnitOut",
      "-U$DelphiLib;$DUnitX", 'RadheFoundationTests.dpr')
} finally { Pop-Location }

$Executables = @("$Build\desktop\RadheLabels.exe", "$Build\agent\RadhePrintAgent.exe",
    "$Build\migrate\RadheMigrate.exe", "$Build\t01\RadheT01Integration.exe",
    "$UnitOut\RadheFoundationTests.exe")
Get-FileHash -LiteralPath $Executables -Algorithm SHA256 |
    Format-List | Out-File "$Run\executable-hashes.txt" -Encoding utf8
Invoke-Q run-unit "$UnitOut\RadheFoundationTests.exe" @()
```

Verify the output paths and Win64 build logs for `RadheLabels.exe`, `RadhePrintAgent.exe`, `RadheMigrate.exe` and `RadheT01Integration.exe`. Capture executable SHA-256 values and the full build banners. Stop on a build or unit failure. Preserve the log and the exact failing command before adjusting the environment.

## 3. Prepare the disposable server and aliases

On the isolated Firebird instance only, verify `RemoteBindAddress = 127.0.0.1`, `RemoteServicePort = 43050`, `WireCrypt = Required` and `AuthServer = Srp256`. Have the environment owner verify the effective configuration, named-owner access and service-account permissions on the local fixture folder. This runbook assumes a preapproved test instance. It does not install a service or modify firewall rules. [Firebird wire-encryption configuration](https://firebirdsql.org/docs/html/en/refdocs/fbconf/firebird-configuration-reference.html) · [Firebird database aliases](https://www.firebirdsql.org/file/documentation/chunk/en/refdocs/fbconf/fbconf-databases.html)

Put these aliases in the isolated instance's `databases.conf`. Prepare the directory through the approved test environment and verify that the paths are new. The runtime alias must not point at any physical print host or production client.

```ini
RL_T01_FRESH = C:\T01\data\fresh.fdb
RL_T01_UPGRADE = C:\T01\data\upgrade.fdb
RL_T01_RUNTIME = C:\T01\data\runtime.fdb
RL_T01_EMPTY_COPY = C:\T01\data\empty-copy.fdb
RL_T01_UPGRADE_EMPTY_COPY = C:\T01\data\upgrade-empty-copy.fdb
RL_T01_FRESH_COPY = C:\T01\data\fresh-copy.fdb
RL_T01_PREFIX_COPY = C:\T01\data\prefix-copy.fdb
RL_T01_UPGRADE_COPY = C:\T01\data\upgrade-copy.fdb
```

Use the isolated instance's verified tools and the approved temporary owner password file. The commands log the file path, never its contents. Access it through `-fetch_password`. Use an ACL-restricted file outside the run evidence and remove it under the operator's credential-handling procedure after the run. Use separate Windows Credential Manager targets for the Delphi executables. [Firebird password-file switch](https://www.firebirdsql.org/rlsnotes/html/rfb25-util-password.html) · [Firebird CREATE DATABASE](https://www.firebirdsql.org/file/documentation/html/en/refdocs/fblangref50/firebird-50-language-reference.html)

```powershell
$Fb = 'C:\T01\Firebird'
$Isql = Join-Path $Fb 'isql.exe'
$Gbak = Join-Path $Fb 'gbak.exe'
$Gfix = Join-Path $Fb 'gfix.exe'
$OwnerFile = 'C:\T01\private\owner.pw'
$Auth = @('-user', 'T01_OWNER', '-fetch_password', $OwnerFile)
$Endpoint = '127.0.0.1/43050:'
$Fresh = $Endpoint + 'RL_T01_FRESH'
$Upgrade = $Endpoint + 'RL_T01_UPGRADE'
$Runtime = $Endpoint + 'RL_T01_RUNTIME'
$EmptyCopy = $Endpoint + 'RL_T01_EMPTY_COPY'
$UpgradeEmptyCopy = $Endpoint + 'RL_T01_UPGRADE_EMPTY_COPY'
$FreshCopy = $Endpoint + 'RL_T01_FRESH_COPY'
$PrefixCopy = $Endpoint + 'RL_T01_PREFIX_COPY'
$UpgradeCopy = $Endpoint + 'RL_T01_UPGRADE_COPY'

foreach ($Path in @($Isql,$Gbak,$Gfix,$OwnerFile)) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) { throw "Missing test input: $Path" }
}
$Listeners = @(Get-NetTCPConnection -LocalPort 43050 -State Listen)
if ($Listeners.Count -ne 1 -or $Listeners[0].LocalAddress -ne '127.0.0.1') {
    throw 'Port 43050 must have exactly one listener bound to IPv4 loopback.'
}
$Listener = Get-Process -Id $Listeners[0].OwningProcess
if ($Listener.Path -ne (Join-Path $Fb 'firebird.exe')) { throw 'Unexpected listener binary.' }
$Listeners | Select-Object LocalAddress,LocalPort,OwningProcess | Format-List |
    Out-File "$Run\listener.txt" -Encoding utf8
$Listener | Select-Object Id,Path | Format-List |
    Out-File "$Run\listener.txt" -Append -Encoding utf8
# Review the effective configuration and alias paths before continuing.
Get-FileHash -Algorithm SHA256 -LiteralPath $Isql,$Gbak,$Gfix,
    "$Root\database\000_migration_ledger.sql","$Root\database\001_initial.sql",
    "$Root\database\002_authorization.sql" | Format-List |
    Out-File "$Run\firebird-and-sql-hashes.txt" -Encoding utf8

function Invoke-Sql {
    param([string]$Name, [string]$Db, [string]$Script)
    Invoke-Q $Name $Isql (@('-bail','-charset','UTF8') + $Auth + @('-input',$Script,$Db))
}
function Backup-T01 {
    param([string]$Name, [string]$Db, [string]$Backup)
    if (Test-Path -LiteralPath $Backup) { throw "Backup path exists: $Backup" }
    Invoke-Q $Name $Gbak (@('-backup_database','-verbose') + $Auth + @($Db,$Backup))
    Get-FileHash -LiteralPath $Backup -Algorithm SHA256 |
        Format-List | Out-File "$Run\$Name.sha256.txt" -Encoding utf8
}
function Restore-T01 {
    param([string]$Name, [string]$Backup, [string]$Db)
    Invoke-Q $Name $Gbak (@('-create_database','-verbose') + $Auth + @($Backup,$Db))
}
```

Compare the recorded listener and isolated configuration to the approval before creating databases. Confirm that every alias maps to its intended new path under `C:\T01\data` and that no destination file exists.

```powershell
foreach ($Db in @($Fresh,$Upgrade)) {
    $Alias = $Db.Split(':')[-1]
    $Create = "$Run\create-$Alias.sql"
    @('SET SQL DIALECT 3;', "CREATE DATABASE '$Db' DEFAULT CHARACTER SET UTF8;", 'COMMIT;', 'QUIT;') |
        Set-Content -LiteralPath $Create -Encoding ascii
    Invoke-Q "create-$Alias" $Isql (@('-bail','-charset','UTF8') + $Auth + @('-input',$Create))
}
```

For the new databases, verify the GUID, owner, dialect, character set and attachment before provisioning the ledger. Use the following inspection SQL for all fixtures as owner. Append the ledger query only after migration 000 exists. Record Firebird engine version, ODS, shutdown mode and GUID. Use the GUID from this query in the applicable profile and evidence INIs.

```sql
SET LIST ON;
SELECT RDB$GET_CONTEXT('SYSTEM','ENGINE_VERSION') AS ENGINE_VERSION,
       MON$GUID, MON$OWNER, MON$SQL_DIALECT, MON$ODS_MAJOR, MON$ODS_MINOR, MON$SHUTDOWN_MODE,
       (SELECT RDB$CHARACTER_SET_NAME FROM RDB$DATABASE) AS CHARSET
FROM MON$DATABASE;
SELECT MON$REMOTE_PROTOCOL, MON$WIRE_ENCRYPTED, MON$AUTH_METHOD, MON$WIRE_CRYPT_PLUGIN
FROM MON$ATTACHMENTS WHERE MON$ATTACHMENT_ID = CURRENT_CONNECTION;
SELECT TRIM(RDB$RELATION_NAME) AS USER_RELATION FROM RDB$RELATIONS
WHERE COALESCE(RDB$SYSTEM_FLAG, 0) = 0 ORDER BY RDB$RELATION_NAME;
COMMIT;
QUIT;
```

Save this as `$Run\inspect.sql`. For a ledger inspection, save a second copy as `$Run\inspect-ledger.sql` and insert `SELECT VERSION_NO, CHECKSUM, APPLIED_UTC FROM SCHEMA_MIGRATION ORDER BY VERSION_NO;` before `COMMIT;`. Apply with `Invoke-Sql inspect-fresh $Fresh "$Run\inspect.sql"` and `Invoke-Sql inspect-upgrade $Upgrade "$Run\inspect.sql"`. Expect owner `T01_OWNER`, dialect 3, UTF8, SRP256 and an encrypted TCP connection. Stop if any target, owner or configuration differs.

## 4. Rehearse, back up and seed the fixtures

The covered source migration hashes are pinned in the [migration README](../../database/README.md). The following commands prepare fixture databases. The independent isql rehearsal does not replace execution through the actual migration runner in T01. For every backup, retain its hash, completion log, source GUID and a successful restore to a distinct copy. Keep each target free of intervening application writes between its captured baseline and migration. [Firebird isql](https://firebirdsql.org/file/documentation/html/en/firebirddocs/isql/firebird-isql.html) · [Firebird backup and restore](https://firebirdsql.org/file/documentation/html/en/firebirddocs/gbak/firebird-gbak.html)

Create the private SQL inputs below. The two direct ledger inserts are for fixture bootstrap and rehearsal only. The T01 tests must apply the pending migrations themselves and record their own ledger rows.

```powershell
$Ledger = "$Root\database\000_migration_ledger.sql"
$Initial = "$Root\database\001_initial.sql"
$Authorization = "$Root\database\002_authorization.sql"
$UpgradeSeed = "$Root\tests\integration\fixtures\t01-upgrade.sql"
$RuntimeSeed = "$Root\tests\integration\fixtures\t01-roles-and-claims.sql"
$Sha1 = (Get-FileHash -LiteralPath $Initial -Algorithm SHA256).Hash.ToLowerInvariant()
$Sha2 = (Get-FileHash -LiteralPath $Authorization -Algorithm SHA256).Hash.ToLowerInvariant()
if ($Sha1 -ne '4e9ef8ac18f2a3ed86d6941eb689fe8e8caaa1ec42337fd892a7a6f37fc3c8aa' -or
    $Sha2 -ne '185be0c4fbba77a604e94c8b87beb16d32309d7bf7652246a1f80466129bcef1') {
    throw 'SQL does not match the Phase 1 manifest.'
}
$Preamble = @('SET AUTODDL OFF;', "SET TIME ZONE 'UTC';")
$End = @('COMMIT;', 'QUIT;')
$Record1 = "INSERT INTO SCHEMA_MIGRATION VALUES (1, '$Sha1', LOCALTIMESTAMP);"
$Record2 = "INSERT INTO SCHEMA_MIGRATION VALUES (2, '$Sha2', LOCALTIMESTAMP);"
$Chunks = @(((Get-Content -LiteralPath $Authorization -Raw) -split '(?m)^-- @statement\r?\n') |
    Select-Object -Skip 1 | ForEach-Object { $_.Trim() })
if ($Chunks.Count -ne 68) { throw 'Unexpected migration 002 block count.' }
$RoleSql = @('SET TERM ^ ;')
foreach ($Chunk in $Chunks) {
    if (-not $Chunk.EndsWith(';') -or $Chunk.Contains('^')) { throw 'Unexpected DSQL terminator.' }
    $RoleSql += $Chunk.Substring(0,$Chunk.Length - 1) + '^'
}
$RoleSql += 'SET TERM ; ^'
$InitialSql = Get-Content -LiteralPath $Initial -Raw

($Preamble + (Get-Content -LiteralPath $Ledger -Raw) + $End) |
    Set-Content -LiteralPath "$Run\step-000.sql" -Encoding ascii
($Preamble + $InitialSql + $Record1 + (Get-Content -LiteralPath $UpgradeSeed -Raw) + $End) |
    Set-Content -LiteralPath "$Run\seed-001.sql" -Encoding ascii
($Preamble + $InitialSql + $Record1 + $RoleSql + $Record2 + $End) |
    Set-Content -LiteralPath "$Run\rehearse-001-002.sql" -Encoding ascii
($Preamble + $RoleSql + $Record2 + $End) |
    Set-Content -LiteralPath "$Run\rehearse-002.sql" -Encoding ascii

Backup-T01 fresh-before-000 $Fresh "$Run\fresh-before-000.fbk"
Restore-T01 restore-empty-copy "$Run\fresh-before-000.fbk" $EmptyCopy
Invoke-Sql inspect-empty-copy $EmptyCopy "$Run\inspect.sql"
Invoke-Sql rehearse-000 $EmptyCopy "$Run\step-000.sql"
Invoke-Sql verify-000-copy $EmptyCopy "$Run\inspect-ledger.sql"

Backup-T01 upgrade-before-000 $Upgrade "$Run\upgrade-before-000.fbk"
Restore-T01 restore-upgrade-empty-copy "$Run\upgrade-before-000.fbk" $UpgradeEmptyCopy
Invoke-Sql inspect-upgrade-empty-copy $UpgradeEmptyCopy "$Run\inspect.sql"
Invoke-Sql rehearse-upgrade-000 $UpgradeEmptyCopy "$Run\step-000.sql"
Invoke-Sql verify-upgrade-000-copy $UpgradeEmptyCopy "$Run\inspect-ledger.sql"
```

Verify the restored empty copies match their intended baselines and each rehearsal leaves only an empty committed ledger. Then provision the two test targets and rehearse the full fresh sequence.

```powershell
Invoke-Sql provision-fresh-ledger $Fresh "$Run\step-000.sql"
Invoke-Sql provision-upgrade-ledger $Upgrade "$Run\step-000.sql"

Backup-T01 fresh-before-migrations $Fresh "$Run\fresh-before.fbk"
Restore-T01 restore-fresh-copy "$Run\fresh-before.fbk" $FreshCopy
Invoke-Sql inspect-fresh-copy-before $FreshCopy "$Run\inspect-ledger.sql"
Invoke-Sql rehearse-fresh $FreshCopy "$Run\rehearse-001-002.sql"
Invoke-Sql inspect-fresh-copy-after $FreshCopy "$Run\inspect-ledger.sql"

Backup-T01 upgrade-before-001 $Upgrade "$Run\upgrade-before-001.fbk"
Restore-T01 restore-prefix-copy "$Run\upgrade-before-001.fbk" $PrefixCopy
Invoke-Sql inspect-prefix-copy-before $PrefixCopy "$Run\inspect-ledger.sql"
Invoke-Sql rehearse-prefix $PrefixCopy "$Run\seed-001.sql"
Invoke-Sql inspect-prefix-copy-after $PrefixCopy "$Run\inspect-ledger.sql"
```

Verify the prefix rehearsal has exactly version 001 and the expected sentinel before bootstrapping the upgrade target.

```powershell
Invoke-Sql prepare-version-one $Upgrade "$Run\seed-001.sql"
Invoke-Sql inspect-version-one $Upgrade "$Run\inspect-ledger.sql"
Backup-T01 upgrade-before-migration-002 $Upgrade "$Run\upgrade-before.fbk"
Restore-T01 restore-upgrade-copy "$Run\upgrade-before.fbk" $UpgradeCopy
Invoke-Sql inspect-upgrade-copy-before $UpgradeCopy "$Run\inspect-ledger.sql"
Invoke-Sql rehearse-upgrade $UpgradeCopy "$Run\rehearse-002.sql"
Invoke-Sql inspect-upgrade-copy-after $UpgradeCopy "$Run\inspect-ledger.sql"
```

Review each group before proceeding. Confirm the step-000 copy has only an empty committed ledger. Confirm the fresh rehearsal starts empty and ends with versions 1 and 2. Confirm the upgrade target and restored copy start with exactly version 1 and its checksum. On `RL_T01_UPGRADE` and `RL_T01_UPGRADE_COPY`, query `SELECT COMPANY_NAME, REVISION FROM COMPANY WHERE ID = 71001;` and record `T01 upgrade sentinel` and revision `7`. Verify the restored copy's GUID is distinct from its target. Stop on a failed or uncertain command. Preserve the faulty fixture and outputs for analysis.

Use the verified fresh rehearsal to prepare the separate runtime fixture. As the named owner, grant the already-provisioned fixture users their intended native roles only on `RL_T01_RUNTIME`.

```powershell
Backup-T01 runtime-template $FreshCopy "$Run\runtime-template.fbk"
Restore-T01 restore-runtime "$Run\runtime-template.fbk" $Runtime
Invoke-Sql inspect-runtime $Runtime "$Run\inspect-ledger.sql"
```

Verify the runtime GUID is distinct from the other fixture GUIDs, its ledger contains versions 001 and 002, and the owner and encrypted attachment are correct before seeding it.

```powershell
@('SET AUTODDL OFF;',
  'GRANT RL_OPERATOR TO USER T01_OPERATOR;',
  'GRANT RL_OPERATOR TO USER T01_DISABLED;',
  'GRANT RL_AGENT TO USER T01_AGENT;',
  (Get-Content -LiteralPath $RuntimeSeed -Raw),
  'COMMIT;', 'QUIT;') | Set-Content -LiteralPath "$Run\seed-runtime.sql" -Encoding ascii
Invoke-Sql seed-runtime $Runtime "$Run\seed-runtime.sql"

Invoke-Q fresh-single $Gfix (@('-shut','single','-attach','0') + $Auth + @($Fresh))
Invoke-Q upgrade-single $Gfix (@('-shut','single','-attach','0') + $Auth + @($Upgrade))
Invoke-Sql verify-fresh-single $Fresh "$Run\inspect-ledger.sql"
Invoke-Sql verify-upgrade-single $Upgrade "$Run\inspect-ledger.sql"
```

Verify shutdown mode `2` for fresh and upgrade, mode `0` for runtime, and three distinct target GUIDs. Mode and ledger queries are required evidence even if `gfix` reports exit 0. Leave the two migration targets in single-user shutdown through result review. [Firebird single-user shutdown](https://firebirdsql.org/file/documentation/html/en/firebirddocs/gfix/firebird-gfix.html) · [MON$DATABASE](https://www.firebirdsql.org/file/documentation/chunk/en/refdocs/fblangref50/fblangref-appx05-mondb.html)

## 5. Prepare profiles and execute the approved T01 checks

Prepare the [scenario and six database profiles](../../tests/integration/README.md) under `C:\T01`. Use `Host=127.0.0.1`, `Port=43050`, the exact fixture alias and actual database GUID for each profile, and the verified R1 x64 `fbclient.dll`. Point `CredentialKey` to the relevant Windows Credential Manager target. Keep `RoleName` blank for the three owner profiles, set `RL_OPERATOR` for the two operator profiles and `RL_AGENT` for the agent. Confirm owners and users are named fixture accounts. [Phase 1 profile keys](P01-implementation-plan.md#firedac-connection-adapter-and-startup)

| Profile file | Alias | Credential login | RoleName |
|---|---|---|---|
| `fresh-owner.ini` | `RL_T01_FRESH` | `T01_OWNER` | Blank |
| `upgrade-owner.ini` | `RL_T01_UPGRADE` | `T01_OWNER` | Blank |
| `runtime-owner.ini` | `RL_T01_RUNTIME` | `T01_OWNER` | Blank |
| `operator.ini` | `RL_T01_RUNTIME` | `T01_OPERATOR` | `RL_OPERATOR` |
| `disabled-operator.ini` | `RL_T01_RUNTIME` | `T01_DISABLED` | `RL_OPERATOR` |
| `agent.ini` | `RL_T01_RUNTIME` | `T01_AGENT` | `RL_AGENT` |

Prepare two [recovery INIs](../../database/README.md#operator-migration-tool) with real approval and verification references. Both use the full expected manifest from the migration README.

| Evidence file | Target and rehearsal GUIDs | Applied inventory | Verified backup |
|---|---|---|---|
| `C:\T01\fresh-evidence.ini` | Fresh and fresh copy | Empty `Applied=` key | `$Run\fresh-before.fbk` |
| `C:\T01\upgrade-evidence.ini` | Upgrade and upgrade copy | `Applied=1:4e9ef8ac18f2a3ed86d6941eb689fe8e8caaa1ec42337fd892a7a6f37fc3c8aa` | `$Run\upgrade-before.fbk` |

The standalone `RadheMigrate.exe` is built for review, but **leave the two T01 targets unmigrated**. The T01 executable applies the pending versions and verifies the persisted ledger.

On the approved runtime fixture, run the database checks and rollback-only probe before the integration race changes the fixture. Capture the runtime snapshot before and after the probe using the owner profile. Expect the desktop to display **Database identity and schema verified**. Capture that status and close the desktop to complete the logged command. Expect a normal probe of the seeded fixture to report a fenced claim rolled back.

```powershell
$Agent = "$Build\agent\RadhePrintAgent.exe"
Invoke-Q runtime-desktop-check "$Build\desktop\RadheLabels.exe" @('--check-database','C:\T01\operator.ini')
Invoke-Q runtime-database-check $Agent @('--check-database','C:\T01\agent.ini')
Invoke-Q runtime-claim-probe $Agent @('--probe-claim','C:\T01\agent.ini','7')
```

For the singleton test, start this command in Shell A. Record its Windows session ID.

```powershell
Invoke-Q runtime-heartbeat $Agent @('--heartbeat','C:\T01\agent.ini','7','12')
```

While Shell A is still running, use the same approved run variables and `Invoke-Q` definition in Shell B without rerunning setup. A competing process under the same authorized Windows account should exit 3. Record both exit codes and confirm the second process opens no queue connection.

```powershell
Invoke-Q runtime-singleton-second $Agent @('--heartbeat','C:\T01\agent.ini','7','1') -ExpectedExit 3
```

After both sessions close, invoke T01 once with a new XML path.

```powershell
Invoke-Q run-t01 "$Build\t01\RadheT01Integration.exe" @(
    '--disposable','C:\T01\scenario.ini',"$Run\t01-results.xml")
```

After the preflight probe, expect no committed claim, fence or claim-audit row. After the heartbeat, expect a recorded UTC heartbeat for fixture agent `71121`. After T01, expect all six cases to pass and a single synthetic `SUBMITTING` attempt `71125` with generation `7` and one claim audit entry. Attempt `71126` must remain `PREPARED` and unfenced. Capture these state facts without copying the raw fence token.

```sql
SET LIST ON;
SELECT ID, STATE_CODE, AGENT_ID, CASE WHEN FENCE_TOKEN IS NULL THEN 0 ELSE 1 END AS HAS_FENCE
FROM PRINT_ATTEMPT WHERE ID IN (71125,71126) ORDER BY ID;
SELECT ID, STATE_CODE FROM PRINT_JOB WHERE ID = 71122;
SELECT ID, DESIGNATED_AGENT_ID, ON_HOLD FROM RL_QUEUE_GATE WHERE ID = 1;
SELECT ATTEMPT_ID, GENERATION_NO FROM RL_ATTEMPT_FENCE ORDER BY ATTEMPT_ID;
SELECT CORRELATION_ID, COUNT(*) AS CLAIM_COUNT FROM AUDIT_EVENT
WHERE EVENT_CODE = 'PRINT_ATTEMPT_CLAIMED' GROUP BY CORRELATION_ID;
SELECT ID, HEARTBEAT_UTC FROM PRINT_AGENT WHERE ID = 71121;
COMMIT;
QUIT;
```

Save this as `$Run\inspect-queue.sql`. Use unique evidence names such as `Invoke-Sql runtime-before-probe $Runtime "$Run\inspect-queue.sql"`, `runtime-after-probe`, `runtime-after-heartbeat` and `runtime-after-t01`. After T01, run `Invoke-Sql fresh-after-t01 $Fresh "$Run\inspect-ledger.sql"` and `Invoke-Sql upgrade-after-t01 $Upgrade "$Run\inspect-ledger.sql"`. For upgrade preservation, also record the `COMPANY` sentinel query again. Exit 0 without six passing NUnit records is incomplete evidence.

## 6. Evidence and decision

| Evidence | Capture |
|---|---|
| Authorization and baseline | Operator, date and UTC window, approved scope, revision, clean checkout, workstation Windows build, verified Athens entitlement and file hashes, MSBuild/DUnitX versions, and Firebird executable and client library hashes. |
| Build and unit results | Full command arguments, UTC timings, exit codes, text logs, binary paths and hashes, and unit test counts for passed, failed and ignored cases. |
| Firebird isolation and recovery | Listener PID/image, bind address and port, alias paths, target and rehearsal GUIDs, dialect/charset/ODS and shutdown mode, effective authentication and encryption, migration SHA-256 values, backup hashes, restore and rehearsal logs, and approved recovery references. |
| T01 and queue | Exact command and exit, NUnit XML and console log, six per-case outcomes, native Firebird errors/SQLSTATE for expected denials and contention, pre/post ledgers, sentinel revision, queue/heartbeat snapshots and evidence of the competing agent's rejection. |
| Pending acceptance | List unexercised SQL authorization cases from the migration qualification matrix, two-computer LAN qualification from the [Phase 0 LAN plan](P00-R3-LAN-qualification-plan.md), and printer qualification from the [Phase 0 printer plan](P00-R4-printer-qualification-plan.md). Record any operator-approved exception explicitly. |

Keep passwords and credential files outside evidence. Treat raw console and XML artifacts as operator-only because a failed assertion may include a fence value. Share redacted copies with the counts, result and error codes intact. Link the private evidence locations from the [Phase 1 exit review](P01-exit-review.md). Record skipped and failed checks separately. On an uncertain migration commit, keep the database in maintenance and reconcile the ledger and metadata before any retry. On a failed or interrupted race, preserve the fixture and inspect the committed queue state. Use a newly prepared or verified restored fixture for repeat runs. Do not automatically clear pending work or release the queue.

A green disposable T01 run provides evidence for its exercised cases. It leaves unexecuted acceptance gates pending. Record the operator's Phase 1 exit decision before any Phase 2 work.

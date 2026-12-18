# P00-R2 Firebird Security Remediation Plan

- Date: 2026-12-17
- Phase: P00-R2 — planning and read-only inspection only.
- Restrictions observed: **no shared Firebird credential changed; no production user created; no server configuration/`firebird.conf`/`databases.conf` changed; no existing application privileges altered; no production database accessed; no secret values displayed in this plan.**

## 1. Current state (read-only audit)

| Item | Observed |
|---|---|
| Firebird service | `FirebirdServerDefaultInstance`, Running, StartMode Auto, StartName `LocalSystem`, binary `"C:\Program Files (x86)\Firebird\Firebird_5_0\firebird.exe" -s DefaultInstance` |
| Firebird version/arch | `WI-V5.0.4.1812`, x86 (retained by operator decision; R1 accepted) |
| Port / config | TCP listener `::`:3050 PID 4824; `ServerMode = Super`; service/config hashes unchanged from R1 baseline |
| Registered instances | `HKLM\SOFTWARE\WOW6432Node\Firebird Project\Firebird Server\Instances\DefaultInstance` → `C:\Program Files (x86)\Firebird\Firebird_5_0\` |
| `databases.conf` aliases | Only `employee.fdb`, `employee` and `security.db` → `$(dir_secDb)/security5.fdb`; no Radhe Labels application alias exists yet |
| ODBC DSNs (read-only registry names) | None found under HKLM/WOW6432Node/HKCU ODBC.INI |
| Firebird processes | Only `firebird` PID 4824 |
| Security database | `security5.fdb` present under Firebird install directory; default local administrator credential (value redacted) was accepted in P00/R1 disposable tests; no users/roles changed in R1/R2; R1 disposable tests created a role only in a disposable database, not in the shared security database |
| Other local Firebird client dependency candidates (paths only; not opened/inspected) | `D:\delphi\HeidiSQL_12.13_64_Portable\fbclient.dll` (x86 `WI-V5.0.3.1683`); `D:\ketan\github\AWM\fbclient.dll` (x86 5.0.3.1683); `D:\ketan\github\VittixChequePrinting\fbclient.dll` (x86 5.0.3.1683); `D:\vittix-f4-disposable-20261016\fbclient.dll` (x86 5.0.3.1683); `D:\ketan\Accounting-master\Deploy\fbclient.dll` (x86 `WI-V1.5.1.4481`) |

### Repository credential exposure scan (no values displayed)

- Repository is **not a Git repository** (`.git` absent; `git rev-parse`/`git status` exit 128), so no tracked-file list or Git history is available.
- Text-file scan across `.md`, `.txt`, `.json`, `.csv`, `.sql`, `.dpr`, `.pas`, `.inc`, `.ini`, `.config`, `.yaml`, `.yml`, `.cmd`, `.bat`, `.ps1`:
  - No `.env`, `*.pem`, `*.key`, `*.pfx`, `*.p12`, `*.kdbx` credential files found.
  - No literal password values detected. Pattern matches were limited to variable names/placeholder/redaction text in:
    - `spikes/p00/FireDACSpike.dpr` (`DbPassword` variable/env-var usage only)
    - `spikes/p00/README.md` and R1/P00 evidence documents (placeholder `<redacted>` / env-var instruction text)
  - R1 removed the earlier literal default credential from the spike source and Phase 0 documents.
- **Conclusion:** no credential value exposed in repository text found in the current working tree; **Git history is unavailable and cannot be audited until a repository baseline exists**; production credential storage remains to be designed (see §7).

## 2. Security implications of current development admin credential

The current local Firebird instance accepts the product's well-known default administrator credential for `SYSDBA` (value intentionally redacted). Using the built-in `SYSDBA` principal with a default/static password is a **critical production risk** because:
- Anyone able to reach TCP 3050 (or run locally on the server) could obtain full instance administration: create/drop/attach databases, read and modify all application data, alter security database/users, change roles/grants, run backup/restore and service operations.
- The shared `security5.fdb` is instance-wide: changing/rotating this credential affects every application or script on this host that uses the default `SYSDBA` credential; conversely leaving it unchanged leaves all future Radhe databases vulnerable.
- Firewall profiles are enabled on `RL1` but no firewall rule specifically referencing port 3050 was found in the R2 read-only scan; the server listens on `::` (all interfaces). Whether LAN hosts can currently reach 3050 must be verified by the operator before and after any firewall allowlist deployment.
- Default credentials in source/logs/evidence are prohibited by `AGENTS.md` and `specs/12`; R1/R2 cleaned repository text, but existing external applications/scripts on this machine may still store or use the old credential.
- No production Radhe database exists yet; this is the right time to design least-privilege accounts and a dedicated database **before** creating production data, rather than retrofitting after deployment.

## 3. Existing application dependency inventory (required before any rotation)

Because credentials cannot be changed safely without knowing which other applications depend on the shared instance, the operator must complete an inventory before implementation. Read-only discovery performed in R2 found:
- One Firebird service/instance (`FirebirdServerDefaultInstance`, DefaultInstance).
- No ODBC DSNs configured.
- Other local project directories containing older Firebird `fbclient.dll` copies (listed in §1) — **presence does not prove they use this service**; none was opened, attached to, or inspected for credentials.
- No source-controlled credentials or Git history in the Radhe Labels repository.

Operator inventory checklist (read-only, no credential values in evidence):
1. List Windows services, scheduled tasks, startup applications and interactive tools that use Firebird on this host and on any other host pointing at `RL1:3050`.
2. Interview/check owners of the candidate local applications (`AWM`, `VittixChequePrinting`, `Accounting`, HeidiSQL/portable tools, any others) for Firebird connection host/port/database/account usage; do not expose passwords.
3. Search approved application configuration locations for Firebird connection strings/usernames with operator approval and secret-safe tooling; record dependency, owner, account, database, criticality, contact and planned migration.
4. Identify all `SYSDBA` usages (human DBAs, scripts, backup jobs, applications) and whether any rely on the current default credential.
5. Record whether any production/business Firebird databases exist on this instance outside the Radhe Labels project; **do not open or modify them**; only note their existence/owners if known from operator.
6. Produce dependency matrix with `Keep/Rotate/Migrate/Retire` decision and rollback contact per consumer.

### Credential rotation dependency matrix

This matrix summarizes the 2026-12-18 observations on RL1 and the prior Phase 0 spike evidence. Loopback endpoints refer to the machine running the application. The `SYSDBA` username alone leaves password reuse unverified.

| Consumer | RL1:3050 status | Firebird login and target evidence | Verify before rotation | Proposed disposition |
|---|---|---|---|---|
| Vittix desktop on RL1 | **Observed live** | Two local TCP connections from `vittix`. The executable-adjacent `RL1_settings.ini` specifies `SYSDBA` and `VITTIX_AI_TEST.FDB` at `localhost:3050`. | Confirm the database and login of the live sessions. The INI was written after process start. Identify the owner, credential source and restart or reconnection impact. | Migrate routine access to a dedicated least-privilege account with the owner. |
| AWM | **Configured on RL1** | Project-root `AWM.ini` beside `AWM.exe` specifies `SYSDBA`, `AWM.fdb` and `localhost:3050`. Source defaults to `AWM_APP` if the user setting is absent. | Confirm which build and executable-adjacent INI are deployed, whether it relies on the shared password, and who can validate and roll back a change. | Evaluate migration to `AWM_APP` with the owner and verify its grants. |
| HeidiSQL Portable | **Saved session on RL1** | The Firebird session in `portable_settings.txt` specifies `SYSDBA` at `127.0.0.1:3050`. No running HeidiSQL process was observed. | Identify the session owner and purpose. Confirm whether it relies on the shared credential and who will update or retire the saved profile. | Keep an approved DBA profile for administration or retire it if unused. |
| VittixChequePrinting | **Unverified** | FireDAC code specifies `SYSDBA` and local `vittix.fdb`. The server, port and transport are unspecified. | Have the owner confirm whether the deployed copy attaches through RL1, an embedded engine, or another arrangement. Confirm credential source and recovery contact. | Defer disposition until the runtime target is confirmed. |
| Accounting | **Another address in inspected deployment** | `Deploy/SENCILLE.INI` targets `192.168.0.200`. Source uses `SYSDBA` for the control database and its design-time form references `localhost`. | Verify the deployed INI and actual backend for each installation, including any local override. Confirm the owner and credential reuse. | Treat as a separate target unless the deployment is traced back to RL1. |
| Disposable Vittix | **Separate test ports in inspected settings** | Desktop settings use `SYSDBA` at `127.0.0.1:55740`; the bundled Firebird configuration uses that port and historical records also reference `55739`. Neither port had a listener during inspection. | Confirm any retained launch profiles or tools that override the endpoint, and whether test credentials are independently managed. | Keep isolated if retained. Include any profile that targets RL1:3050 in the rotation plan. |
| Phase 0 Radhe Labels feasibility tools | **Historical loopback use** | P00/R1 disposable FireDAC checks used the shared listener. Earlier feasibility evidence records administrator access; the production database and accounts remain planned. | Identify retained manual scripts or profiles that still carry the old login. Confirm the approved test account before rerunning. | Migrate retained tools to a scoped disposable-test account. |
| AWM backup feature and build scripts | **Configured or referenced on RL1** | `common/uBackup.pas` builds a `gbak` operation from the application's FireDAC host, port, database and username. The inspected AWM INI specifies `localhost:3050` and `SYSDBA`. `build/fixed/masters-upgrade.ps1` and `masters-regression.ps1` reference the same endpoint and username. | Confirm whether the backup feature or either script is still used, who runs it, and which deployed configuration and account it takes. | Include retained workflows in AWM's migration and post-rotation backup verification. |
| VittixBackup integration and recovery scripts | **RL1:3050 referenced in test and recovery scripts** | `Start-DriveRoundTrip.ps1`, `Start-ScheduleVerification.ps1`, `Test-ScheduleReliability.ps1` and the evidence copy `run-recovery.ps1` reference `localhost/3050`, `SYSDBA` and `gbak`. A repository helper can register a Windows scheduled task. | Confirm whether any script is retained for operational use, where it runs, and who owns the job and credential reference. | Include retained scripts in rotation planning. Treat the repository helper as evidence of a task definition until deployment is confirmed. |
| Disposable Vittix maintenance scripts | **Separate test port in inspected scripts** | `query_flag.py` and `set_flag_off.py` specify `127.0.0.1/55740` and `SYSDBA`. | Confirm whether retained wrappers override the endpoint and whether the disposable environment has its own credential. | Keep retained tools isolated with the disposable environment. |
| RL1 Windows scheduled tasks and backup services | **No direct match observed** | Reviewed action metadata of 148 readable scheduled tasks. No action matched the Firebird tooling, `SYSDBA`, port 3050, or named app/backup filters. The service scan found the Firebird server and no service entry referencing the identified Firebird backup tools. The socket snapshot showed only the previously identified Vittix desktop client on port 3050. | Check indirect executable and wrapper configurations, application-managed schedules, NAS and remote jobs. Confirm ownership and last run with the operators. | Keep scheduled backup coverage open pending operator confirmation. |
| Other LAN clients, backup jobs, scripts and DBA workflows | **Inventory open** | The point-in-time socket and startup/task/service checks cover the observed machine and keyword matches. | Confirm owners, target instance, login, credential source, criticality, maintenance window and rollback contacts for active and intermittent consumers. | Keep the rotation decision pending until owners and recovery responsibilities are confirmed. |

Stage 0 approval remains pending. Before rotation, confirm the consumer dispositions and rollback contacts, and validate the approved break-glass and recovery procedure. Scheduled task and service checks used `Get-ScheduledTask` and `Get-CimInstance Win32_Service`. Script discovery used `rg` in the project and identified application trees. Findings came from allowlisted script indicators and a Windows process/socket snapshot. No database was opened, no script or backup job was run, no password was displayed or tested, and no credentials or settings were changed. Phase 1 remains on hold.

### 2026-12-18 dependency discovery on RL1

- `Get-Service -Name '*Firebird*'` reported `FirebirdServerDefaultInstance` running.
- `Get-NetTCPConnection -LocalPort 3050` showed the listener and two established IPv6 loopback sessions. Matching the client ports with `Get-NetTCPConnection -RemotePort 3050` and resolving the owning process with `Get-Process` identified both connections as the running `vittix` process (PID 8204 at observation). This confirms a dependency on the local listener at the time of the check.
- Follow-up inspected `RL1_settings.ini` beside the running executable, using an allowlist for the database endpoint, path and database user. The desktop source registers `TDatabaseConnectionService`, whose settings resolver prefers this host-specific file. It configures `localhost:3050`, database `VITTIX_AI_TEST.FDB` and Firebird login `SYSDBA`. The full machine-specific database path is omitted here. The INI was last written after the process started, so this verifies the configured values. The live attachment identities, owner and rotation impact remain unverified.
- A name/path keyword filter over `Win32_Service`, `Get-ScheduledTask` and `Win32_StartupCommand` identified only the Firebird server service. Intermittent clients, indirect launchers and remote consumers remain unverified.
- No database was opened. No password was displayed, decrypted or tested. Complete the inventory and obtain Stage 0 approval before rotating credentials.

### 2026-12-18 follow-up on AWM, VittixChequePrinting and Accounting

| Application | Read-only evidence | Rotation inventory |
|---|---|---|
| AWM | The project-root `AWM.ini` beside `AWM.exe` configures `localhost:3050`, `AWM.fdb` and `SYSDBA`. `datamodules/dmDB.pas` reads the executable-adjacent INI and sets TCP/IP; its fallback login is `AWM_APP`. | The inspected executable/config pair targets RL1's listener when run on RL1. Other builds and password usage remain unverified. |
| VittixChequePrinting | `src/data/connection/FDConnectionManager.pas` configures Firebird with `SYSDBA` and a local file path from `src/core/App.Config.pas` (`vittix.fdb`). The connection setup specifies no server, port or protocol. The project root contains `fbclient.dll`. | Uses the `SYSDBA` name in source. Whether it attaches through RL1's server or uses an embedded engine remains unverified. |
| Accounting | `Source/DMControl.pas` reads the executable-adjacent `SENCILLE.INI` server and sets `SYSDBA` for its control database. The inspected `Deploy/SENCILLE.INI` points to `192.168.0.200`, which was absent from RL1's IPv4 address list. The design-time control form references `localhost`. | The inspected deployment configuration targets another address. Other deployments and whether the remote address reaches the same backend remain unverified. |

Checked with allowlisted file reads, `Get-Process`, `Get-NetTCPConnection` and `Get-NetIPAddress`. No matching app process or local client connection was observed for these three apps at the time of inspection. No database was opened, no remote host was contacted, and no password value was displayed or tested.

### 2026-12-18 follow-up on HeidiSQL and the disposable Vittix copy

| Application | Read-only evidence | Rotation inventory |
|---|---|---|
| HeidiSQL Portable | Of five saved sessions parsed from `portable_settings.txt`, the Firebird session selects `fbclient-4.0.dll`, `127.0.0.1:3050` and `SYSDBA`. No running HeidiSQL process was observed. | The saved session targets the shared RL1 listener. Include it in the rotation inventory. Password reuse and successful login were not tested. |
| Disposable Vittix (`vittix-f4-disposable-20261016`) | Ten desktop settings files and the bundled Firebird server configuration point to loopback port `55740`. The desktop settings specify `SYSDBA`. `host-port.txt` and the README also record `55739` for disposable work. No listener on either port or process from the disposable tree was observed. | The inspected desktop configurations target separate test ports. Other launch configurations and credential reuse remain unverified. |

Checked with allowlisted settings reads and Windows process/socket metadata. No database was opened, no application was launched, and no password value was displayed or tested. Credential files in the disposable tree were left unopened. Protected licensing subdirectories were outside the inspection.

## 4. Non-destructive remediation plan (future implementation - requires explicit approval)

### Stage 0 — Approval and safety gate
- Operator reviews and signs `docs/evidence/P00-R2-operator-action-checklist.md` before any credential/security change.
- Schedule maintenance window; notify dependent-application owners; identify backup/restore procedure.
- Capture current Firebird state (service config, `firebird.conf`, `security5.fdb` metadata/backup) and store credentials only in the approved secure vault; never in repo/logs/evidence.
- Verify ability to create/restore test databases on a disposable/staging location; do not test on business databases.
- Define go/no-go and rollback criteria (restore security database/backup or revert credential change with operator present).

### Stage 1 — Dedicated Radhe Labels database
- Create a dedicated Firebird database (e.g., UTF8, SQL dialect 3, page size approved) on central server **local disk**, not SMB/network share, under a dedicated data directory with restricted OS ACL.
- Define an alias (e.g., `radhe_labels`) in `databases.conf` through an operator-approved server config change (not performed in R2); clients connect via alias/TCP; no embedded/SMB database for production.
- Separate Radhe data from any existing application databases; do not reuse/branch an existing business `.fdb`.
- Apply schema/migrations through versioned migration runner in P01 with backup/dry-run/checksum/upgrade tests; preserve immutable issued snapshots.
- Backup destination off live DB disk, restricted ACL; test `gbak` backup/restore and checksum verification; restore queue held for review (P09).

### Stage 2 — Account model (no shared DBA account in application)

| Principal / account | Intended role / purpose | Permission outline (to be implemented via roles/procedures) |
|---|---|---|
| `RL_OPERATOR` (Firebird login; one per operator or mapped to named account) | Day-to-day operator | Read masters/drafts, create/edit drafts, preview, enqueue print request through protected procedure; no issue/reprint/resolve unknown/user admin |
| `RL_SUPERVISOR` | Supervisor | Issue/correct dispatch, reprint with reason, resolve `UNKNOWN`, cancel/close/approve; read history/audit; no user/DB administration |
| `RL_ADMIN` | Application administrator | Users/roles/settings/templates/profiles/stock publication; maintenance/restore workflow; no routine data editing unless also granted operator/supervisor |
| `RL_AGENT` | Dedicated print-agent principal / service account | Read immutable issue snapshot data needed for submission; claim queue attempt; finalize only own attempt with fence token; heartbeat; no issue/master modification, no user admin |
| `SYSDBA` / dedicated break-glass DBA | Instance administration only | Not used by any Radhe client/agent; password rotated to strong vaulted secret after dependency migration; limited to approved maintenance/incident use |

Notes:
- Prefer **one named Firebird login per human operator** mapped to `APP_USER.LOGIN_NAME` and granted the appropriate native role, rather than a single shared `RL_OPERATOR` login; account naming above represents role/permission bundles. For agent, use a dedicated named principal (`RL_AGENT_<host>` or approved equivalent).
- Enforce password/account policy (strong passwords, expiry/disable per operator decision, no shared passwords, lock/disable leavers); never store passwords in application config/source/logs.
- Account creation/rotation/disable is operator/IT-approved, audited, and not performed in R2.

### Stage 3 — Least-privilege Firebird roles, grants and protected procedures
- Create native Firebird roles corresponding to `OPERATOR`, `SUPERVISOR`, `ADMIN`, `AGENT` (names finalized in P01/ADR-009); grant only the minimum object/procedure privileges; revoke default/public elevated privileges on Radhe objects.
- Protect writes through **server-side stored procedures/functions/or triggers** (not UI-only controls):
  - `SP_ISSUE_DISPATCH`: validates role, revision, contiguous box numbering, packing totals, immutable snapshot creation; all-or-nothing transaction.
  - `SP_ENQUEUE_PRINT`: validates operator role, immutable label IDs, profile/stock qualification, bounded copies, unique `REQUEST_UUID`/fingerprint; inserts job/items/attempts in one transaction; returns existing job on duplicate request.
  - `SP_CLAIM_ATTEMPT`: validates active authorized agent/agent identity/generation, job state not held/cancelled, qualified profile; conditional `UPDATE ... WHERE STATE='PREPARED'` to `SUBMITTING` with new fence token; returns exactly one row; commit before external I/O.
  - `SP_FINALIZE_ATTEMPT`: validates attempt ID + fence token + agent + `SUBMITTING`; transitions to `SUBMITTED`/`FAILED_SAFE`/`UNKNOWN`; rejects stale token/late callbacks/terminal overwrite.
  - `SP_RECORD_OBSERVATION` / `SP_REQUEST_REPRINT`: supervisor only; reason required; links prior attempt; immutable history.
  - `SP_CANCEL_DISPATCH` / close / correction procedures with role/reason/revision checks.
  - `SP_MARK_MAINTENANCE` / `SP_RELEASE_HOLD`: admin/supervisor controlled; blocks issue/enqueue/claim during restore; restored queue held.
  - Master/settings/template publication procedures with audit event append.
- Revoke direct `INSERT/UPDATE/DELETE` on sensitive tables from application roles:
  `ISSUED_LABEL`, `ISSUE_OPERATION`, `TEMPLATE_VERSION`, `LABEL_ASSET`, `PRINT_JOB`, `PRINT_JOB_ITEM`, `PRINT_ATTEMPT`, `PRINT_OBSERVATION`, `AUDIT_EVENT`, `DISPATCH` issue state fields, `SCHEMA_MIGRATION`; restrict reads of history/audit by role; append-only audit enforced by grants/triggers.
- No dynamic SQL built from strings/parameters; parameterized statements only; whitelist controlled transitions; `EXECUTE` grants on procedures instead of broad table grants.
- Open a proposed ADR (`adr/ADR-009-identity-authorization.md`) and implement/test in P01; R2 makes no DB/role/procedure changes.

### Stage 4 — Encrypted LAN connections and server-side authorization
- Retain/verify Firebird 5 SRP256 authentication and encrypted wire transport; target `AuthServer = Srp256` (or verified secure default) and approved `WireCrypt = Required` policy after LAN testing; avoid legacy auth for app clients; confirm via `MON$ATTACHMENTS` (`AUTH_METHOD=Srp256`, `WIRE_ENCRYPTED=True`, `WIRE_CRYPT_PLUGIN=ChaCha64` or approved equivalent) from each real LAN client.
- Server-side authorization must be enforceable independently of UI: test direct SQL from each role using `isql`/FireDAC against a disposable test DB, then staging.
- Restrict Windows Firewall TCP 3050 to approved client IPs/subnet only after operator approval; no WAN/public exposure; no SMB `.fdb` access; no firewall change in R2.
- Keep x86 server/`ServerMode = Super` as approved; use isolated official x64 client runtime on Win64 hosts; no System32/SysWOW64 replacement.

### Stage 5 — Credential rotation and impact management
- Do not rotate the shared `SYSDBA`/default credential until dependency inventory and migration plan are complete and approved.
- Sequence proposal:
  1. Create/inventory dedicated Radhe database and least-privilege accounts/roles; test in disposable/staging; grant only required procs/reads.
  2. Migrate Radhe apps/agent to dedicated accounts and vaulted credentials; verify login/role/negative tests.
  3. Address all other dependent apps/scripts from dependency matrix (rotate their credentials/migrate to named accounts).
  4. With operator present, rotate `SYSDBA`/administrator credential to strong secret in vault; update approved break-glass procedures; verify old credential rejected; verify dependent apps using new approved accounts; keep rollback plan (restore security DB backup or revert with approval).
  5. Record audit event/operator sign-off; never log/echo passwords.
- Impact assessment includes lockout risk (ensure at least one vaulted admin break-glass before rotation), service account changes, backup/restore jobs, scheduled scripts, other local projects with Firebird clients (candidates in §1), and any external workstations pointing at this server.
- Rollback: restore `security5.fdb` backup under maintenance/controlled procedure or revert credential per approved plan, verify service health and dependent app access; retain audit notes.

### Stage 6 — Unauthorized SQL negative tests (to run in P01/staging, not R2)

| Test ID | Actor/role | Attempted operation | Expected result |
|---|---|---|---|
| SEC-NEG-01 | No credentials / wrong password | Attach to Radhe DB | Authentication failure; no DB access |
| SEC-NEG-02 | Operator | Direct `UPDATE ISSUED_LABEL` / `INSERT INTO AUDIT_EVENT` | SQL privilege denied |
| SEC-NEG-03 | Operator | Direct `EXECUTE PROCEDURE SP_ISSUE_DISPATCH` or claim queue | Denied by role check |
| SEC-NEG-04 | Operator | Execute enqueue procedure for unqualified profile/over limit | Rejected transaction; no partial rows |
| SEC-NEG-05 | Supervisor | Reprint without reason / overwrite terminal attempt | Rejected; history unchanged |
| SEC-NEG-06 | Agent | Create/edit dispatch, issue label, modify template/master | Denied |
| SEC-NEG-07 | Agent with stale fence token | Finalize another worker's attempt | 0 rows/rejected; attempt untouched |
| SEC-NEG-08 | Agent after restore/hold | Claim held queue job | Denied/0 rows; queue remains held |
| SEC-NEG-09 | Any app role | Direct DDL (`CREATE/ALTER/DROP TABLE`, create user, backup/restore) | Denied (only admin/owner grants) |
| SEC-NEG-10 | Any client | Attempt unencrypted legacy attach / inspect server config | Rejected or blocked by server policy; no plaintext fallback allowed |
| SEC-NEG-11 | Admin without required role/reason | Publish template/restore without approval marker | Denied by procedure/dual control per spec |
| SEC-NEG-12 | Concurrent two agents | Claim same PREPARED attempt | Exactly one succeeds; one 0 rows; no duplicate dispatch |
| SEC-NEG-13 | Operator/supervisor with stale revision | Save/issue conflicting revision | Conflict/0 rows; reload required |
| SEC-NEG-14 | Service account compromise | Try access outside minimum grants (masters, audit, other DBs) | Denied; least-privilege boundary holds |

Also include positive tests for authorized paths, audit event append, and role-specific read filtering; run on disposable/test DB first then staging with operator approval.

### Stage 7 — Credential storage and operational hygiene
- Store database passwords only in Windows Credential Manager / DPAPI-protected credential store or approved secrets vault, with OS ACL restricting access to the app/agent service account; never in source, build scripts, config files, logs, evidence or Git.
- App/agent configuration stores only server alias/host, port, database alias, user name/role, profile settings; password retrieved at runtime from secure store and cleared from memory/logs; redact connection strings and exceptions; no password in command line/process list where avoidable.
- Separate OS accounts for print agent service/interactive agent and administrative operations as approved; least OS privilege; screen/file/share ACLs restrict `.fdb` and backup paths.
- Credential rotation runbook with owner, schedule, vault procedure, break-glass, audit and post-rotation smoke tests; disabled/leaver handling; no shared accounts.
- Logging: actor ID, server timestamp, correlation ID, event code; redact secrets and unnecessary customer data; retention approved.

### Stage 8 — Backup/recovery considerations
- Back up the shared security database/config and each dependent app state before credential/role changes, using approved Firebird maintenance/backup tooling (do not copy active `.fdb` from network share); test restore of backups on a disposable copy.
- Back up dedicated Radhe DB with documented schedule/retention/off-machine policy; embed required assets in DB; manifest DB/schema/app version/checksum/UTC; atomic temp→final backup; restricted ACL.
- Restore is supervised maintenance: maintenance/hold state blocks issue/enqueue; stop agent after in-flight resolution/UNKNOWN; restore to new DB on local disk; verify schema/snapshot hashes; retain prior DB untouched; switch alias atomically/controlled restart; held queue requires operator reconciliation; never auto-replay old print jobs.
- Credential rotation and restore/rollback steps must be tested in P01/P09 before production cutover; backup destination/retention decisions operator-owned.

## 5. Operator approval checklist before security implementation (summary)

Full actionable checklist is in `docs/evidence/P00-R2-operator-action-checklist.md`. Before any security implementation, operator must approve:
1. Dependency inventory complete for all apps/scripts/services using this Firebird instance; no production DBs opened/modified during discovery.
2. Dedicated Radhe database name/path/alias, local-disk location, backup destination/retention and maintenance window.
3. Account/role naming model, human named accounts vs role logins, print-agent principal, OS service/interactive account and password policy.
4. Protected procedures/grants design (P01) and negative/positive test plan.
5. Credential rotation/break-glass/rollback procedure and vault storage; explicit authorization to rotate default admin credential only after dependencies migrated.
6. WireCrypt/SRP256 policy and firewall allowlist (with LAN qualification results); no firewall change until approved.
7. Backup/restore verification plan; restoration of security/config backups; queue hold procedure.
8. Final go/no-go sign-off with operator name/date; no production changes before sign-off.

## 6. Status

- Repo credential exposure scan: **no literal credential values found in current working tree; no Git history available; production credential storage not yet implemented**.
- Shared database security implementation: **PENDING — operator approval and P01 implementation required**.
- Existing credentials/config/privileges: **unchanged in R2**.

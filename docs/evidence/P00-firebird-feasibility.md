# P00 Firebird Feasibility

- Date: 2026-12-17 (updated after Phase 0-R1 Firebird Win64 client remediation)
- Scope: verify Firebird 5 compatibility, disposable database creation, connection, parameterized SQL, transactions, types, concurrent connections, optimistic concurrency, authentication/roles/encrypted LAN configuration and atomic queue claim pattern.
- Disposable database only: P00 `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_fb\p00_disposable.fdb`; R1 `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\r1_disposable.fdb` (not production; no existing production database was opened or modified).
- R1 update: Win64 FireDAC connectivity blocker resolved using the isolated official Firebird x64 client runtime; see `docs/evidence/P00-R1-win64-client-remediation.md` for full R1 evidence, download provenance and existing-server unchanged checks.

## 1. Installed Firebird and tool versions

| Item | Observed |
|---|---|
| Installation | `C:\Program Files (x86)\Firebird\Firebird_5_0` (32-bit installation) |
| Engine / server / client / tools version | `WI-V5.0.4.1812` (`firebird.exe`, `fbclient.dll`, `isql.exe`, `gbak.exe`, `gfix.exe`, engine plugin `engine13.dll`) |
| Architecture | x86 (32-bit) for `firebird.exe`, `fbclient.dll`, `isql.exe`, `gbak.exe` |
| Service | `FirebirdServerDefaultInstance`, Running / Automatic, LocalSystem; binary `"C:\Program Files (x86)\Firebird\Firebird_5_0\firebird.exe" -s DefaultInstance` |
| TCP listener | `::` port 3050 |
| `firebird.conf` non-comment overrides | `ServerMode = Super` only; auth/wire config left at default |
| `plugins.conf` | UDR plugin and `ChaCha64` wire-crypt plugin configured; `plugins\chacha.dll`, `srp.dll`, `legacy_auth.dll`, `engine13.dll` present |
| 64-bit client | **Prepared in R1 (isolated project-local)**: official Firebird `5.0.4.1812` x64 ZIP verified (SHA-256 `01e844fc...`) and client runtime extracted to `third_party/firebird/5.0.4.1812-x64-client/` (`fbclient.dll` PE AMD64/x64, SHA-256 `0b8b81b7...`). `C:\Windows\System32\fbclient.dll` remains absent (not installed/modified); installed server/client remains x86 as approved |
| Default credentials | Firebird default local admin credential (value redacted) accepted on the local default instance (disposable tests only); production must change/remove this and create least-privilege users |

Disposable DBs were created via x86 `isql.exe` against `localhost` TCP with credentials supplied from environment variables (values redacted; not written to source/logs/evidence). Result: created successfully, `ENGINE_VERSION=5.0.4`; P00 file `p00_disposable.fdb`, R1 file `r1_disposable.fdb` (fresh, 1,835,008 bytes) at temp paths.

## 2. Draft DDL baseline execution (disposable DB)

Source: `database/001_initial.sql` SHA-256 `696be7477f1d41a7c34cb37e9563c8e7a79820aaf3a7698686196cb349f7478a` (unmodified).

Command shape (credential supplied via environment variable, not logged):

```powershell
& 'C:\Program Files (x86)\Firebird\Firebird_5_0\isql.exe' -q -user $env:P00_FB_USER -password $env:P00_FB_PASSWORD -i 'D:\ketan\github\RLpackingslip\database\001_initial.sql' 'localhost:C:/Users/Ketan/AppData/Local/Temp/opencode/p00_fb/p00_disposable.fdb'
exit=0
```

Observed disposable-DB metadata after execution:

```text
TABLE_COUNT                     25
USER_TABLES (list): APP_USER, AUDIT_EVENT, BOX_PACK_COMPONENT, COMPANY, CUSTOMER,
DELIVERY_ADDRESS, DISPATCH, DISPATCH_BOX, DISPATCH_ITEM, IMPORT_BATCH, IMPORT_ROW,
ISSUED_LABEL, ISSUE_OPERATION, LABEL_ASSET, LABEL_TEMPLATE, PACKING_PROFILE,
PRINTER_PROFILE, PRINT_AGENT, PRINT_ATTEMPT, PRINT_JOB, PRINT_JOB_ITEM,
PRINT_OBSERVATION, PRODUCT, SCHEMA_MIGRATION, TEMPLATE_VERSION
MIGRATION_ROWS                  0
```

**Finding F-01:** `001_initial.sql` executes cleanly on Firebird 5.0.4 (25 user tables created) when run directly via `isql` on a disposable UTF8 DB. This does **not** mean the schema is acceptance-ready:
- It records no `SCHEMA_MIGRATION` row/checksum (migration runner is P01).
- There are no protected stored procedures, role grants, immutability triggers, queue claim/result procedures or guard constraints (comments in the file explicitly defer these to P01; DO NOT treat the draft as secure production schema).
- Cross-row constraints (contiguous box sequence 1..BOX_TOTAL, component sum = box quantity, sum boxes = item quantity, one active print attempt per job item, fence token required while `SUBMITTING`, terminal print history immutability, audit append-only, maintenance/hold) are not enforced by the baseline DDL.

## 3. Delphi FireDAC verification results

Full command/version/compile evidence is in `docs/evidence/P00-delphi-feasibility.md`. Summary of runtime results against the disposable DB:

### Win32 FireDAC + Firebird 5.0.4 (loopback TCP) — PASS 22/22

Exact runtime output:

```text
Spike compiled target: Win32
VendorLib: C:\Program Files (x86)\Firebird\Firebird_5_0\fbclient.dll
Database: C:\Users\Ketan\AppData\Local\Temp\opencode\p00_fb\p00_disposable.fdb
PASS connect-1
ENGINE_VERSION=5.0.4
PASS engine-version
PASS connect-2-simultaneous
PASS two-connections-visible
PASS parameterized-insert
PASS row-present-on-second-connection
PASS utf8-roundtrip bytes=32 hex=52414C4C495320E0A4B0E0A4BEE0A4A7E0A58720E282B920E282AC20C385C3B1
PASS date-roundtrip 2026-11-05
PASS bigint-roundtrip 5400094336
PASS blob-text-roundtrip len=70002
PASS blob-binary-roundtrip len=2048
PASS parameterized-select
PASS transaction-rollback
PASS transaction-commit
PASS optimistic-first-writer rows=1
PASS optimistic-stale-conflict rows=0
PASS optimistic-final-value
PASS claim-winner rows=1
PASS claim-loser-raced rows=0
PASS stale-token-rejected rows=0
PASS owner-token-finalises rows=1
PASS fence-final-state
RESULT PASS=22 FAIL=0
```

What was actually verified:
| Requirement | Result / evidence |
|---|---|
| Firebird 5 server compatibility with FireDAC | FireDAC connected to 5.0.4, `ENGINE_VERSION=5.0.4` |
| Database creation | Created via `isql` on localhost; FireDAC connected to created DB |
| Connection | Win32 FireDAC connected over TCP loopback |
| Parameterized queries | Insert/select with bound parameters; no string interpolation for values |
| Transactions commit/rollback | Rollback left 0 rows; commit visible to second connection |
| `BIGINT` | `5400094336` round-tripped exactly |
| UTF8 | Devanagari/₹/€/Å/ñ string round-tripped with exact UTF-8 bytes; DB created `DEFAULT CHARACTER SET UTF8` |
| `DATE` | `2026-11-05` round-tripped exactly |
| `BLOB` | `BLOB SUB_TYPE TEXT` 70,002 chars and `BLOB SUB_TYPE BINARY` 2,048 bytes round-tripped |
| Simultaneous connections | Two `TFDConnection` objects connected at once; committed row visible to connection 2 |
| Optimistic concurrency | Conditional `UPDATE ... WHERE ID AND REV` gave rows=1 for first writer, rows=0 for stale writer |
| Atomic queue claim pattern | Conditional claim produced one winner/one loser across two connections; stale fence token update 0 rows; owner token update 1 row; final state correct |

### Win64 FireDAC + Firebird 5.0.4 — RESOLVED IN R1: PASS 29/29

Prior P00 state (historical): Win64 failed with `EFDException [FireDAC][Phys][FB]-314 ... unsupported architecture [x86]. Required [x64]` because no x64 `fbclient.dll` existed.

R1 remediation (2026-12-17): official Firebird `5.0.4.1812` windows x64 ZIP downloaded from the official FirebirdSQL GitHub release (SHA-256 verified against asset digest `01e844fce4d5f53272a76205dbc3a1ba4b782ab8e8eadcd808cdbccd9ce13b72`) and client runtime extracted to the isolated project-local directory `third_party/firebird/5.0.4.1812-x64-client/`. `FireDACSpike.dpr` now reads credentials from environment variables (no literal password in source/logs) and explicitly sets `TFDPhysFBDriverLink.VendorLib` to the isolated library.

R1 Win64 observed summary (exit 0):

```text
Spike compiled target: Win64
VendorLib: D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll
PASS connect-1
PASS client-library-loaded D:\ketan\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll
ENGINE_VERSION=5.0.4
PASS engine-version
CLIENT_VERSION=WI-V5.0.4.1812 Firebird 5.0
PASS client-version
ATTACHMENT=AUTH_METHOD=Srp256 WIRE_ENCRYPTED=True CRYPT_PLUGIN=ChaCha64 PROTOCOL=TCPv6 REMOTE_ADDR=::1/<port>
PASS auth-srp256 / wire-encrypted / crypt-plugin-chacha64 / tcp-protocol / loopback-remote-address
... all parameterized, UTF8, BIGINT, DATE, BLOB, transaction, simultaneous connection, optimistic concurrency and atomic claim checks ...
RESULT PASS=29 FAIL=0
```

R1 verified: Win64 compilation, FireDAC load of exactly the configured isolated x64 `fbclient.dll`, TCP connection to the retained x86 server on port 3050, server version `5.0.4` and client version `WI-V5.0.4.1812 Firebird 5.0`, parameterized queries, BIGINT `5400094336`, UTF8 exact bytes, DATE, BLOB text/binary, commit/rollback, two simultaneous connections, optimistic CAS rows=1/0, atomic claim winner/loser/stale-token/owner-token, and authentication/wire encryption (`Srp256`, `WIRE_ENCRYPTED=True`, `ChaCha64`) from the actual Win64 FireDAC attachment. Full commands, hashes and outputs: `P00-R1-win64-client-remediation.md`.

**Finding F-02 status:** resolved for single-host loopback Win64 client feasibility using the isolated x64 client runtime. The existing x86 server was retained unchanged by operator decision. Not yet qualified: real two-client LAN connectivity and non-SYSDBA role/least-privilege behavior.

### Scope limitation

Both P00 Win32 and R1 Win64 spikes exercised two simultaneous connections **inside one process on one host via loopback**, not two separate client machines over the LAN. A real two-client LAN CRUD/rollback/claim test remains pending until a second client host and approved LAN topology are available.

## 4. Authentication, roles and LAN encryption investigation

P00 query on disposable DB via x86 `isql.exe` over `localhost` (TCP):

```text
MON$ATTACHMENTS for CURRENT_CONNECTION:
USER_NAME       <test principal>
ROLE_NAME       NONE
AUTH_METHOD     Srp256
WIRE_COMPRESSED false
WIRE_ENCRYPTED  true
CRYPT_PLUGIN    ChaCha64
PROTOCOL        TCPv6
ADDRESS         ::1/...
```

R1 query from the actual **Win64 FireDAC** attachment (`FireDACSpike.exe`) over loopback TCP 3050:

```text
ATTACHMENT=AUTH_METHOD=Srp256 WIRE_ENCRYPTED=True CRYPT_PLUGIN=ChaCha64 PROTOCOL=TCPv6 REMOTE_ADDR=::1/<port>
```

`firebird.conf` leaves auth/wire settings at Firebird 5 defaults; `ServerMode = Super` (retained). Observed defaults therefore use SRP256 authentication and encrypted wire transport (ChaCha64) on both x86 isql and Win64 FireDAC loopback connections. **LAN qualification remains pending**:
- Real LAN client hosts must confirm `MON$ATTACHMENTS` shows `Srp256`, `WIRE_ENCRYPTED=True`, approved crypt plugin from both Win64 clients.
- Firewall restriction to approved LAN clients/subnet, TCP 3050 (or chosen port), no WAN exposure must be configured by operator; R1 changed no firewall rules.
- The default local credential is a critical security defect for production; operator must change it and not use SYSDBA as application runtime account. Literal credential values are redacted from source/logs/evidence.
- In the disposable DB, `CREATE ROLE P00_OPERATOR_ROLE;` and `GRANT SELECT ON P00_TEST TO P00_OPERATOR_ROLE;` succeeded and appeared in `RDB$USER_PRIVILEGES`. However, an `isql` attach as SYSDBA with `-role P00_OPERATOR_ROLE` still reported `CURRENT_ROLE=NONE`; therefore **non-SYSDBA per-user role enforcement was not demonstrated**. Creating/modifying users in the shared local `security5.fdb` was intentionally avoided without operator approval.

Recommended P00/P01 architecture to qualify:
- Per-user Firebird accounts in the central server security database mapped to `APP_USER.LOGIN_NAME`; no shared DBA account in clients.
- Native Firebird roles matching `OPERATOR`, `SUPERVISOR`, `ADMIN`, `AGENT`; least-privilege object grants and `EXECUTE` on protected procedures; revoke direct `UPDATE/DELETE` on issued labels, attempts, audit, template versions and issue operations.
- Protected procedures for issue, enqueue, claim, result finalization, observation/reprint and maintenance hold with state/token/role checks performed server-side.
- `WireCrypt`/SRP settings explicitly documented and tested from real LAN clients; credential storage via OS credential store or secure configuration, no plaintext secrets in code/logs.
- These procedures/grants/negative tests are P01 work; P00 only investigated and validated the SQL primitives.

## 5. Atomic queue claim investigation

The validated SQL pattern (tested in `P00_CLAIM`, disposable only; re-verified in R1 under Win64 FireDAC) is:

```sql
UPDATE P00_CLAIM
   SET STATE = 'SUBMITTING', FENCE = :new_token
 WHERE ID = :id AND STATE = 'PREPARED';
```

Observed across two connections:
- First connection affected 1 row and committed before any external action.
- Second racing connection affected 0 rows.
- `UPDATE ... SET STATE='SUBMITTED' WHERE ID=:id AND STATE='SUBMITTING' AND FENCE=:wrong_token` affected 0 rows.
- Same update with owner token affected 1 row and final state was correct.

Assessment:
- Firebird conditional `UPDATE` + `ROWS_AFFECTED` with commit before external I/O provides a sound primitive for single-winner claim and owner fencing.
- Claim/finalization must be wrapped in server-side procedures or restricted grants so clients cannot bypass; procedure must validate role/agent active/job not held-cancelled/profile match.
- Heartbeat lease expiry must not auto-requeue; a stale `SUBMITTING` becomes `UNKNOWN` only under controlled supervisor recovery. That lifecycle and crash/network-failure behavior was **not** implemented or tested in P00 (P05).
- Need database constraints/procedures for: exactly one active attempt per job item, fence token non-null/format during `SUBMITTING`, terminal observations immutable, no late callback overwriting resolved history, unique request UUID idempotency/fingerprint verification.

## 6. Backup/restore tooling feasibility (disposable DB)

```text
gbak.exe -b <credentials via environment, redacted> localhost:.../p00_disposable.fdb p00_backup.fbk
backup exit=0, backup size=135168 bytes

gbak.exe -c <credentials via environment, redacted> p00_backup.fbk p00_restored.fdb
restore exit=0, restored size=3588096 bytes

isql verify restored DB:
USER_TABLES = 28 (25 baseline tables + 3 P00 probe tables)
P00_TEST_ROWS = 2
exit=0
```

**Finding F-03:** x86 `gbak` backup and restore to a new disposable DB path works for the disposable database. Production backup/restore still requires:
- x64 Firebird tools matching the x64 server installation.
- A real maintenance/restore procedure with a state table/procedure to block issue/enqueue, stop agent after in-flight resolution, hold restored queue, external journal/alias switch, checksum/snapshot verification, and interruption tests (P01/P09).
- Off-live-disk destination with restricted ACL; default credentials and secrets absent from scripts/logs.

## 7. Database design findings from P00 review

Detailed specification/schema gaps are in `docs/evidence/P00-specification-review.md`. Highest-impact database feasibility findings:

1. **Win64 client resolved in R1:** official isolated x64 `fbclient.dll` 5.0.4.1812 loads via FireDAC and passes 29/29 Win64 checks against the retained x86 server; real two-client LAN remains pending. Existing x86 server retained by operator decision.
2. **Default credentials (blocker for production):** default local admin credential still accepted (value redacted); no production account hardening yet.
3. **No authz enforcement in baseline DDL:** roles/users exist conceptually, but grants/procedures/triggers are deferred; direct SQL could modify immutable records if granted normal table rights. Must be implemented/tested P01.
4. **Schema gaps:** missing dispatch reference/notes, component description, item snapshot fields or explicit snapshot contract, printer-profile qualification metadata, maintenance/restore-hold structure, explicit queue state constraints; reporting indexes and snapshot JSON search strategy need design.
5. **Timestamps:** UTC convention is specified; Firebird `TIMESTAMP` has no timezone. P01 must define server-side UTC expression or explicit client conversion and test it (do not rely on implicit local timezone).
6. **Migration runner:** migration ID/checksum/inventory and fresh/upgrade tests are P01; P00 only ran draft DDL directly on disposable DB.
7. **No production database** was created, migrated or accessed.

## 8. Evidence paths

- Disposable DB files (not production): `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_fb\p00_disposable.fdb`, `p00_backup.fbk`, `p00_restored.fdb`; R1 `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\r1_disposable.fdb`
- Isolated official x64 client: `third_party/firebird/5.0.4.1812-x64-client/` (provenance/hashes in `SOURCE.md`)
- Spike source: `spikes/p00/FireDACSpike.dpr`, `spikes/p00/README.md`
- R1 evidence: `docs/evidence/P00-R1-win64-client-remediation.md`
- Temp run outputs: `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_build\win32_run.log`, `...\win64_run.log` (historical); `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\build\win64_run.log` (R1)
- Related reports: `P00-delphi-feasibility.md`, `P00-environment-audit.md`, `P00-operator-checklist.md`, `P00-compatibility-matrix.md`, `P00-risk-register.md`, `P00-exit-review.md`

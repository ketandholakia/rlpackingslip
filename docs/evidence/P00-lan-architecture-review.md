# P00 LAN Architecture Review

- Date: 2026-12-17
- Baseline reviewed: `specs/04-architecture.md`, `specs/06-database.md`, `specs/10-print.md`, `specs/12-security-operations.md`, `specs/13-backup-restore.md`, `database/queue-contract.md`, ADR-001..008, `database/001_initial.sql`
- Evidence basis: P00 host/printer/Firebird/Delphi audits in this folder; disposable-DB SQL/claim tests only; no production deployment.

## 1. Proposed architecture as supplied

- Central Firebird server (candidate Firebird 5) on local server disk, accessed by clients via alias/TCP, restricted to approved LAN clients.
- Multiple Delphi 12 VCL Win64 clients run dispatch/packing entry, validation, issuing, preview and print-request enqueue.
- Central durable print queue in Firebird stores immutable issue snapshots, print jobs/items/attempts and observations.
- One dedicated USB print host runs an authorized print agent that is the only process allowed to submit application jobs to the TSC printer; clients never print directly.
- Agent polls/claims queue with compare-and-swap and fence token, commits before external I/O, serializes physical submission; no automatic failover/retry of ambiguous submissions.

**Assessment:** the architecture is fundamentally sound and matches the requirements. The remaining work is to make the security/data constraints real at the database layer, resolve missing schema fields, define agent deployment mode, and qualify the environment/hardware. No architectural scope expansion is needed.

## 2. Recommended topology

```text
                         +--------------------------------------+
                         | Central Firebird 5 server host       |
                         | - retained 5.0.4.1812 x86 (approved) |
                         | - local disk database (not SMB)      |
                         | - UTF8 DB, alias radhe_labels        |
                         | - TCP 3050, firewall allowlist only  |
                         | - Srp256 auth + WireCrypt required   |
                         | - roles/procs least privilege        |
                         | - backup destination off live disk   |
                         +------------------+-------------------+
                                            ^  ^
                     encrypted TCP 3050      |  |      encrypted TCP 3050
              +-----------------------------+  +-----------------------------+
              v                                                               v
 +---------------------------+                                 +---------------------------+
 | Win64 VCL client host A   |                                 | Win64 VCL client host B   |
 | - per-user login/role     |                                 | - per-user login/role     |
 | - x64 FireDAC + isolated  |                                 | - x64 FireDAC + isolated  |
 |   official x64 fbclient   |                                 |   official x64 fbclient   |
 | - no printer access       |                                 | - no printer access       |
 | - enqueue/preview/history |                                 | - enqueue/preview/history |
 +---------------------------+                                 +---------------------------+
                                            ^
                                            | encrypted TCP 3050 (poll/claim/result only)
                                            |
                         +------------------+-------------------+
                         | Designated USB print host             |
                         | - x64 Windows, approved agent mode    |
                         | - single OS mutex + DB worker/fence   |
                         | - vendor USB driver queue -> TSC USB  |
                         | - serialized physical submission      |
                         | - heartbeat/last will; no clients     |
                         +---------------------------------------+

Restore maintenance path (P01/P09): backup manifest/journal outside DB; maintenance/hold state blocks
issue/enqueue; stop agent after in-flight resolution; restore new DB on server local disk; verify;
atomic alias switch; queue held for operator reconciliation; never auto-resume old jobs.
```

### Recommended host placement decisions

1. **Central Firebird 5 server:** dedicated server or operator-approved host; database on local disk only, never on an SMB share; alias e.g. `radhe_labels`; TCP port 3050 (or approved port) firewall-limited to approved client IP/subnet; no WAN/public exposure. Server and print host may be the same PC only if explicitly approved; separate hosts are operationally cleaner for backup/maintenance and USB stability. **Operator-approved R1 decision:** retain the existing Firebird `5.0.4.1812` x86 server/service/port/config (no x64 server or second service required); the server must still have hardened accounts/encryption and local-disk database.
2. **Win64 VCL clients:** at least two simultaneous client hosts; each uses the isolated official Firebird 5.0.4.1812 x64 client runtime (`third_party/firebird/5.0.4.1812-x64-client/` pattern; `fbclient.dll` + dependencies) explicitly configured through FireDAC `VendorLib`; R1 proved Win64 FireDAC 29/29 on loopback against the retained x86 server. Each user must have a named Firebird account and role; no client calls printer APIs for app jobs.
3. **USB print host:** the single designated Windows host physically connected to TSC printer by USB with vendor Windows driver/queue. **Recommended agent mode for v1:** interactive per-user auto-start agent (tray/background app) under an authorized Windows account, not a session-0 Windows service, unless service+driver+sessions are explicitly proven on this hardware. Windows printer drivers commonly behave differently in service session 0. Agent has OS mutex for singleton, durable worker identity/generation, and DB fencing; one active agent per physical printer; no automatic failover to another host without supervisor proof old worker stopped.
4. **Firewall/LAN:** allow only server port from approved clients/agent; no SMB access to `.fdb`; restrict admin/backup shares; no public internet exposure. Operator must provide hostnames/IPs, subnet and firewall allowlist.
5. **Timezone/clock:** all audit/lease timestamps stored UTC by explicit convention; lease/heartbeat decisions use DB server time or an audited common clock. Do not mix client local clock for lease ownership. Firebird `TIMESTAMP` has no timezone; P01 must choose and test an explicit UTC expression/conversion (do not assume implicit timezone).

## 3. Requirement review

| Requirement | Current design support | P00 assessment / required action |
|---|---|---|
| Central Firebird database server | ADR-001, specs 04/06/12; retained Firebird 5.0.4.1812 x86 service on dev host; draft DDL executes on disposable DB; isolated x64 client runtime prepared in R1 | Sound with approved x86-server + x64-client decision; **Win64 FireDAC now passes loopback 29/29 (R1)**; default credentials insecure, auth/grants/procedures and LAN qualification still pending; ADR-001 update needed |
| Multiple Delphi VCL clients | ADR-002, specs 01/04/07; Win32/Win64 compiler spikes work; VCL not built | Sound; Win64 FireDAC connectivity resolved via isolated x64 client (R1); genuine Delphi license/install still unverified; real two-client LAN pending |
| Central durable print queue | `PRINT_JOB`, `PRINT_JOB_ITEM`, `PRINT_ATTEMPT`, `PRINT_OBSERVATION`; `queue-contract.md`; atomic claim SQL tested with 2 connections | Sound primitive; procedures/grants/constraints/state lifecycle not implemented; state names between attempt and job need documented mapping and invariants |
| Dedicated print agent on USB host | ADR-004, specs 04/10; no agent code yet | Sound; agent host/mode/printer absent; recommend interactive auto-start v1; service conditional; single-instance + fencing required |
| Concurrent dispatch editing | Revision columns on editable tables; optimistic CAS tested in spike (`rows=1`/`rows=0`); dispatch number sequence in DDL | Sound; need server-side revision enforcement/procedures/UI conflict flow; unique dispatch number via sequence/generator not MAX+1 (not implemented) |
| Atomic queue claiming | Conditional `UPDATE ... WHERE ID AND STATE='PREPARED'` + `ROWS_AFFECTED`; tested winner 1 / loser 0; commit before external I/O specified | Verified at SQL primitive level; must be encapsulated in protected procedure and combined with job/profile/agent/held checks and fence token |
| Print request idempotency | `PRINT_JOB.REQUEST_UUID UNIQUE`; `DISPATCH.REQUEST_UUID UNIQUE`; `ISSUE_OPERATION.OP_UUID UNIQUE`; queue contract says query same token on uncertain commit | Schema has unique keys; procedure/fingerprint verification/idempotent response not implemented/tested; P01/P05 |
| Duplicate printing prevention | No blind retry; one active attempt rule; copy expansion in app; driver copies=1; unique `PRINT_JOB_ITEM (JOB_ID,LABEL_ID,COPY_NO)` | Needs DB constraint/procedure for one active attempt per job item; app-level driver `dmCopies=1`; physical duplicates still possible in ambiguous outcomes and must be handled explicitly, not guaranteed exactly-once |
| Network interruption recovery | Short transactions, per-thread connections, client queries request token on uncertain commit, agent rejects network loss after send as UNKNOWN | Sound design; failure injection tests not executed; no transaction across spooler I/O; P05 tests required |
| Printer disconnection recovery | Durable pending queue, Windows spooler queue offline/error handling, no automatic retry of ambiguous submission, operator resolution | Sound design; **printer absent so driver/spooler behavior unknown**; P05 physical tests required |
| Explicit uncertain outcomes | Attempt states include `UNKNOWN`; `PRINT_OBSERVATION` values `CONFIRMED_PHYSICAL`, `VOID_WASTE`, `REPRINT_REQUESTED`, `HOLD_RELEASED`; no auto replay; new attempt linked via `PRIOR_ATTEMPT_ID` | Semantics sound; DB guards for terminal immutability/late callback overwrite missing; operator UI/reporting P08; P05 tests required |
| Restore/backup hold | ADR-008, spec 13; `PRINT_JOB` has `HELD` state; disposable gbak backup/restore works | Missing persistent maintenance/restore-hold structure/procedure, external journal/alias switch, agent stop/reconcile flow; P01/P09; queue must never blindly resume |
| Security/least privilege | spec 12; Firebird roles/Srp256/WireCrypt supported; loopback `MON$ATTACHMENTS` showed `Srp256`, `WIRE_ENCRYPTED=true`, `ChaCha64`; R1 confirmed same from Win64 FireDAC attachment | **Not enforced yet**: default local credential (value redacted) still accepted, no procedures/grants; must change credentials, implement/test negative SQL; no hard-coded credentials (R1 spike uses env vars); ADR/security design needed |
| Multi-user LAN qualification | T00 requires real two-client LAN CRUD/rollback/approved print proof | **Not performed**: single host loopback only; second client host, central server host, USB print host, TSC unverified |

## 4. Recommended queue/state contract refinements

1. **Two-level state clarity:** document mapping between job aggregate state (`PREPARED`, `RUNNING`, `COMPLETE`, `HELD`, `CANCELLED`, `ATTENTION`) and per-attempt states (`PREPARED`, `SUBMITTING`, `SUBMITTED`, `FAILED_SAFE`, `UNKNOWN`, `CANCELLED`). Job aggregate is derived; never mark `COMPLETE` because only the last submission returned success. Include `HELD`/maintenance and `ATTENTION` for unresolved attempts.
2. **Transition guards (DB procedures/triggers):** only `PREPARED -> SUBMITTING` by active authorized agent with new random fence token; `SUBMITTING -> SUBMITTED|FAILED_SAFE|UNKNOWN` only by same attempt ID + fence token + agent + current state; no transitions from terminal observation; no rewrite of resolved attempt/observation history.
3. **Single active attempt:** unique/constraint or procedure prevents more than one nonterminal (`PREPARED`/`SUBMITTING`) attempt for a `PRINT_JOB_ITEM`; `ATTEMPT_NO` increments; `PRIOR_ATTEMPT_ID` links reprint to prior attempt; reprint requires reason and supervisor role.
4. **Idempotency fingerprint:** on duplicate `REQUEST_UUID`, query existing job, verify caller/request fingerprint/profile/label copies match, return existing result; never create second logical job/send second token.
5. **Prepared-before-I/O:** enqueue/finalize attempt state transactions committed before spooler call. If DB unavailable before send, do not send; if DB unavailable after send, mark/leave `SUBMITTING` and reconcile via read-only spooler correlation when DB returns; controller recovery converts stale `SUBMITTING` to `UNKNOWN` only under controlled process, never auto-requeue.
6. **Heartbeat/liveness:** heartbeat indicates agent liveness only; lease expiry cannot authorize resubmission or instant failover. Worker generation/agent active flag + OS mutex; supervisor must prove old host stopped before reassigning.
7. **Correlation:** stable document name includes job/item/attempt/correlation tag within driver name length limits; record queue name, spool ID (reuse risk noted), timestamps, byte counts, errors; do not rely solely on Windows job ID for deduplication.
8. **Copies:** expand copies in app into `PRINT_JOB_ITEM.COPY_NO` rows with bounded total request size; set driver copies=1; schema currently allows 10,000×100 = 1,000,000 copy rows in a request — add a server-side/configurable total cap and UI guard.
9. **Printer profile validation:** claim/procedure verifies job profile revision matches active qualified profile/stock/printer and queue still responds; unqualified profile blocks enqueue/submission (fixtures deliberately have `qualified=false`).
10. **Maintenance hold:** persistent maintenance/restore-hold control in DB with server-side procedure guard used by issue/enqueue/claim; restore holds all restored queue jobs pending operator reconciliation; agent stops after active I/O resolves/marks unknown.

## 5. Required ADR changes / new ADRs (proposed, not applied)

ADRs are currently `Proposed — approve P00`; none has recorded operator approval. Recommended amendments after P00:

- **ADR-001 (Central Firebird service):** amend to record the operator-approved architecture: retain Firebird `5.0.4.1812` x86 server/service/port/config; use the official isolated Firebird `5.0.4.1812` x64 client runtime (project-local/application deployment, never System32/SysWOW64) on Win64 clients/agent configured explicitly through FireDAC `VendorLib`. Keep UTF8 DB, alias, local disk, firewall allowlist, SRP256 authentication, WireCrypt required/qualified over LAN, default admin credential changed, least-privilege roles/procedures, backup/restore and no automatic failover. Approval blocked until LAN/two-client and security qualification.
- **ADR-002 (Delphi VCL architecture):** amend build prerequisites: genuine licensed Delphi 12 Athens verification, explicit compiler path/version check (do not inherit PATH Studio 37 stubs), per-thread FireDAC connections, Win64 target requirement, repository layout alignment (baseline root `specs/`, `adr/`, `evidence/` vs spec 04 `docs/...`; P00 deliverables live in `docs/evidence/` as instructed, decide canonical layout in P01).
- **ADR-004 (Designated USB print agent):** amend to record Windows vendor driver as primary backend conditional on hardware qualification; TSPL RAW optional secondary only after Windows path passes and separate approval; recommended v1 agent mode interactive per-user auto-start (service mode conditional on driver/session qualification); singleton OS mutex + DB worker/fencing; no automatic failover; printer qualification profile binding; physical vs spooler status distinction.
- **ADR-006 (Print ambiguity and idempotency):** amend with concrete attempt/job state machine, one-active-attempt constraint, fence-token conditional updates, stale-SUBMITTING recovery as `UNKNOWN` only under controlled supervisor process, no terminal history overwrite, correlation document name/queue/spool IDs, reprint reason/prior attempt links, server-side idempotency fingerprint check.
- **ADR-008 (Backup and recoverable restore):** amend with maintenance/hold control object and procedures, agent stop/reconcile, external manifest/journal with checksum and UTC, restore to new DB on local disk, alias pointer switch and rollback on failure, queue held and never auto-resumed, tested interruption matrix, backup destination/retention decisions (operator).
- **Proposed new ADR-009 (Identity, roles and database authorization):** per-user Firebird accounts mapped to `APP_USER`, native roles `OPERATOR`/`SUPERVISOR`/`ADMIN`/`AGENT`, protected procedures and grants, revocation of direct writes on immutable/issued/queue/audit objects, credential storage (OS credential store), negative SQL tests, lock/disable policy. This is necessary because spec 12 requires server-side enforcement rather than hidden UI.
- **Proposed new ADR-010 (Time and audit convention):** explicit UTC storage/derivation for `TIMESTAMP` columns (server-side UTC expression or explicit conversion) and DB-server time for lease/heartbeat; audit append-only enforcement; log redaction. Can be folded into ADR-001/009 if operator prefers fewer ADRs.

## 6. LAN architecture verdict

- Recommended topology: central retained Firebird `5.0.4.1812` x86 server + 2+ Win64 VCL clients each using the isolated official Firebird `5.0.4.1812` x64 client runtime + designated USB print host running a single authorized interactive auto-start agent with vendor Windows driver queue primary; Firebird WireCrypt on LAN; least-privilege roles/procedures; durable queue with CAS claim/fence/UNKNOWN handling; no automatic failover; backup/restore with queue hold.
- Architecture is **feasible in principle**, but **not yet deployable or approved**: R1 resolved single-host Win64 FireDAC client connectivity; genuine Delphi verification, real two-client LAN/WireCrypt/role qualification, auth/grants implementation, schema refinements and physical printer/hardware qualification are still outstanding.
- No architecture expansion into general label designer/barcode/cloud/WAN/multi-printer v1 is proposed; scope remains packing-slip printing only.

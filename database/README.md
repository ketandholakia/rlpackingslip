# Firebird migration baseline

Target Firebird 5, SQL dialect 3, UTF8. The Phase 1 runner and SQL remain source-only pending disposable qualification.

| ID | SQL | Purpose |
|---|---|---|
| 000 | `000_migration_ledger.sql` | Provision the empty migration ledger once on a positively identified fresh database. Commit provisioning before the runner starts. This step is outside the versioned ledger. |
| 001 | `001_initial.sql` | Create the initial application schema. The compiled manifest in `RL.MigrationManifest.pas` pins the SHA-256 of the LF SQL bytes. |
| 002 | `002_authorization.sql` | Add the application roles, procedure-scoped grants, immutable history guards and the single-agent queue controls. The compiled manifest pins its LF bytes. |
| 003 | `003_customer_masters.sql` | Add protected customer and delivery-address maintenance and lookup. The compiled manifest pins its LF bytes. |
| 004 | `004_catalog_masters.sql` | Add company and packing-profile active flags and protected company, product and packing-profile operations. The compiled manifest pins its LF bytes. |
| 005 | `005_dispatch_drafts.sql` | Allow a NULL draft PO date, sequence numbering, stable line UUIDs, transaction-scoped staging, protected complete save/load, owner-provisioned packing limits and correction creation. SHA-256 `41fc2610a16e19adccaa9c32164fd5f66468e15d2bbffa5c80bbc3c5d7eb4c88`. |
| 006 | `006_dispatch_issue.sql` | Add owner-controlled issue context, locked candidates, proof staging, atomic issue, token lookup and immutable issue context snapshot. SHA-256 `1121e569c8e667c23981ea768b14179738920fc4225a3878882cfb9dff3ad90c`. |
| 007 | `007_dispatch_lifecycle.sql` | Add filtered, paginated dispatch list and supervisor-only cancellation/closure with immutable operation and audit evidence. Retain legacy cancellation reasons and revoke the earlier cancellation grant. SHA-256 `245d774278611f4119b55929ac029ad1f30c6756b6429cf4ead32117339e6354`. |
| 008 | `008_issued_slip_preview.sql` | Read-only issued-slip item selection and one-box proof retrieval for dispatch operators and supervisors. SHA-256 `5392880c976d7479c588adcf2bd3cca3fadd25c75fbbb8d834ccbc4aa64dafdf`. |

The provisioning script SHA-256 is `f9d5b06556bea1351ebc929efa6afb7391d5449b0389de674a334b9eceaea0b3`. The runner requires a recognized target and its committed ledger. A database with application tables and a missing or empty ledger requires operator reconciliation. The runner must never infer a baseline from those tables.

Before applying either step, take and verify a supported backup of the approved target, rehearse on a disposable copy, and record the target identity, ordered versions and script hashes, backup and restore verification, and named recovery owner. For 000, verify that the intended database is empty before rehearsal and that only the ledger exists afterward. For 001, rehearse a fresh install from a committed empty ledger and an upgrade from a compatible prior inventory when one exists. Use disposable test migrations to exercise the matching-prefix upgrade and a rollback after DDL or validation fails.

## Operator migration tool

The Phase 2 package also requires `database/003_customer_masters.sql` and `database/004_catalog_masters.sql`. The Phase 1 qualification package at `94eba84` stays pinned to 001Ã¢â‚¬â€œ002. Rehearse 000 through 004 on a fresh database and 002 through 004 on a restored copy. Rehearse 003 through 004 separately when upgrading a database that already recorded 003. Compare IDs, revisions, customer and address ownership, product/profile links, and dispatch references before and after each upgrade. Verify that existing companies and packing profiles start active. Review any existing out-of-range packing capacities during rehearsal. Verify recovery by restoring the pre-upgrade backup to a separate database and checking its ledger and references. Record backup, rehearsal, recovery and restore-verification references in the approved change record before applying any migration.

`RadheMigrate --apply "<owner-profile.ini>" "<recovery-evidence.ini>" "<package-root>"` is the separate Win64 entry point. The profile uses the same format as the desktop check with a dedicated Windows credential for the named database owner and a blank `RoleName`. The package root contains the reviewed `database/001_initial.sql` and `database/002_authorization.sql`. Provisioning step 000 remains an operator action. The tool requires a database GUID match, dialect 3 and UTF8, and an attachment as the owner in Firebird single-user shutdown. It never changes the database shutdown mode. [Firebird shutdown modes](https://firebirdsql.org/rlsnotes/html/new-shutdown-modes.html) Ã‚Â· [Firebird database monitoring metadata](https://www.firebirdsql.org/file/documentation/chunk/en/refdocs/fblangref50/fblangref-appx05-mondb.html)

Supply a UTF-8 recovery INI from a local access-controlled directory. Record completed backup, rehearsal and restore verification in the operator change record before preparing the INI. The tool matches the two inventories and target GUID, requires a distinct rehearsal GUID and all approval references, and verifies the local backup's SHA-256. It holds the backup open through migration with writes denied. The approval references are operator attestations. The tool validates the references' presence and does not independently perform or verify the restore or rehearsal.

```ini
[Recovery]
TargetGuid={A25AA009-1F41-4D43-A51D-D8515D62B19E}
RehearsalGuid={E5472499-24E8-40B4-9607-4800B7899690}
Applied=
Expected=1:4e9ef8ac18f2a3ed86d6941eb689fe8e8caaa1ec42337fd892a7a6f37fc3c8aa,2:c7202f031574998ecf1b727ac00890eb4535166c1980f5bfd6d84bc394a25f89,3:2d7676b4ce937010313488f803d46b8c9094c21adad0eedc3efb77fedd0f186f,4:1937de92b283a4bc374d2892f0f51ddaf0caefb38c84a8b8310e662494605e56
ApprovedBy=Operator named in the change record
BackupRecord=Reference to the completed backup record
RehearsalRecord=Reference to the completed copy rehearsal
RestoreVerificationRecord=Reference to the completed restore verification
RecoveryPlan=Reference to the approved recovery procedure
RecoveryOwner=Contact responsible for recovery
BackupPath=C:\ApprovedBackups\radhe-before-001.fbk
BackupSHA256=<SHA-256 from the completed backup record>
```

The example GUIDs and references are illustrative. Use `version:sha256` pairs in ascending version order separated by commas. An empty `Applied` value represents an empty committed ledger. Capture the backup and prevent intervening writes before using its evidence.

Migration 001 uses one DDL statement per line. Migrations 002 through 008 use one DSQL command per `-- @statement` block so PSQL can retain its internal semicolons. The adapter sends the checksum-verified blocks without FireDAC macro or parameter expansion. It uses one explicit transaction for DDL and parameterized UTC ledger writes, then verifies the ledger, newly created objects and added columns. Exit 0 means the ledger was already current or the commit was acknowledged. Exit 1 reports failure, exit 2 reports usage, and exit 3 means commit was uncertain. [FireDAC transaction controls](https://docwiki.embarcadero.com/RADStudio/Athens/en/Managing_Transactions_%28FireDAC%29)

Keep single-user shutdown in effect after the tool exits until the operator reviews the result. After an uncertain commit, reconcile the ledger and metadata under that hold before any retry. If recovery is required, restore the verified backup to a new database on approved local storage, validate it, and switch the alias only after operator approval. Keep the queue held after restore.

Qualification still needs Delphi compilation, fresh and upgrade runs on disposable databases, a single-user shutdown and competing-attachment check, rollback and uncertain-commit exercises, and native grants and immutability tests after the role/procedure implementation. Ordinary application entry points do not call the migration tool.

### Dispatch migration qualification

The current package includes migrations 001Ã¢â‚¬â€œ008. The migration runner defaults to the full manifest. Append `--through 2`, `--through 4`, `--through 5`, `--through 6` or `--through 7` to rehearse an earlier prefix. The recovery file's `Expected` ledger must match the selected prefix exactly, and the runner refuses a target already ahead of it. Migrations 005Ã¢â‚¬â€œ007 use the same checksum-verified statement blocks. The migration target also verifies newly created temporary relations, functions and column nullability.

Before any 005Ã¢â‚¬â€œ007 application, verify backup, restore and approved recovery evidence for the exact target. Rehearse fresh 001Ã¢â‚¬â€œ007. On a disposable 004 database seed the [upgrade fixture](../tests/integration/fixtures/t03-upgrade-seed.sql), take and restore its backup, then rehearse 005Ã¢â‚¬â€œ007. Also rehearse 006Ã¢â‚¬â€œ007 on a verified 005 copy and 007 on a verified 006 copy. Run the [upgrade verifier](../tests/integration/fixtures/t03-upgrade-verify.sql) before applying fixture issue grants. Confirm legacy numbers, identities, states, cancellation reasons, snapshots and hashes, check nullable PO date and generated line UUIDs, and inspect new grants and temporary-table lifetimes. Reconcile the ledger and restore the verified prior backup on migration failure. The rehearsals, restore and schema metadata checks have not been run.

Migration 005 requires an owner-provisioned `RL_DISPATCH_LIMITS` row with positive operational limits. It revokes the application grants on `RL_UPDATE_DRAFT_HEADER` and grants the complete-save/load and correction procedures. Migration 006 creates neither an active issue context nor application issue grants. Future qualified layout and stock publication must bind the actual context. Only the guarded disposable T03 fixture provisions synthetic contexts and issue grants. Test proof bytes do not represent a physical print. [Firebird temporary tables](https://firebirdsql.org/file/documentation/chunk/en/refdocs/fblangref50/fblangref50-ddl-table.html), [Firebird string and cryptographic functions](https://firebirdsql.org/file/documentation/chunk/en/refdocs/fblangref50/fblangref50-functions-string.html)

Migration 007 grants bounded dispatch searches to operators and supervisors, and UUID/revision-checked cancellation, closure and reconciliation to supervisors. It revokes the application grant on `RL_CANCEL_DRAFT` while retaining its historical records. Before approval verify terminal audit and reason immutability, role denials, overlapping transitions, exact-token replay, and unchanged issue/print facts. Earlier T01 qualification still uses its exact 002 manifest.

## Authorization and T01 verification

The migration creates roles without assigning them to logins. Provision named Firebird users, grant exactly the intended native application role and populate matching active `APP_USER` rows only in the approved database. Review existing user, inherited-role and PUBLIC grants on any upgrade target before activation. Each application profile specifies its native `RoleName`. An account disabled through `RL_SET_ACCOUNT_ACTIVE` loses protected business access. Revoking its Firebird login or database role is separate administration. The only table read granted directly to application roles by this migration is the schema ledger required by startup. Procedures use invoker security and receive their own table, column, helper and exception privileges. [Firebird privilege grants](https://firebirdsql.org/file/documentation/chunk/en/refdocs/fblangref50/fblangref50-security-granting.html)

The queue gate has no automatically created row. The database owner must configure one designated active agent with a positive generation and keep `ON_HOLD=1` until a qualified operator approves release. Agent procedures lock the gate and verify the designated identity and generation. A unique index enforces a single `SUBMITTING` attempt. The runner records claim generation separately from the attempt token and checks both on read or completion. `UNKNOWN` places the queue on hold. The adapter and migration do not submit print jobs. Only first attempts can be claimed by this foundation increment. Issue, enqueue, job aggregation, supervised hold release and reprint workflows remain for their owning phases.

Use disposable fresh and 001-only databases with dedicated fixture logins and independently verified backups. Exercise each allowed operation and its denial case from separate short transactions using read committed isolation. Record the signed-in user and active role, SQL, returned values or SQLSTATE, row counts, and the post-transaction ledger and audit observations. Never reuse production credentials or a production database.

The [T01 integration project](../tests/integration/README.md) automates the fresh and 001-to-002 migration checks, selected role and trigger denials, and overlapping claim checks. The rest of the qualification matrix remains applicable during the approved live phase.

| Fixture | Authorized check | Denial or concurrency check |
|---|---|---|
| Operator with a valid draft | `EXECUTE PROCEDURE RL_UPDATE_DRAFT_HEADER` with the current revision and active delivery address for the same customer | Stale revision, inactive or foreign address, issued record, inactive account, wrong native role, direct `UPDATE DISPATCH`, and supervisor cancellation must fail. Two sessions starting from the same revision may make only one change. |
| Supervisor with a draft | `RL_CANCEL_DRAFT` with current revision and a nonblank reason stores the reason and audit event. `RL_HOLD_QUEUE` stops new claims. | Blank reason, stale revision, cancelled or issued state, direct DML and calls to agent procedures must fail. |
| Application administrator | `RL_SET_ACCOUNT_ACTIVE` changes a provisioned operator or supervisor's application state and writes audit. | The procedure cannot change administrator or agent accounts, assign native roles or grant itself direct DML. A disabled operator's next protected operation must fail. |
| Designated agent with an open gate | Heartbeat, find an eligible attempt, claim it, commit, then read the fenced snapshot from a new transaction. Finalize once with the correct generation and token. | Held/missing gate, other owner or generation, duplicate or parallel claim, stale token, direct attempt mutation, and direct snapshot read must fail. Uncertain result holds the queue and cannot be reset to prepared. |
| Owner testing immutable history | Read and compare the issued snapshot, version, asset, audit and terminal attempt fixtures. | Attempt update/delete of guarded rows and confirm unchanged contents. Rehearse rollback and verify a rejected edit or duplicate claim leaves no partial audit or fence row. |

### Print-agent qualification entry points

Use the approved disposable profile with `RoleName=RL_AGENT` and the generation assigned in `PRINT_AGENT.GENERATION_NO`. Both commands acquire `Global\RadheLabels.PrintAgent` on the print host before connecting. They verify the role, database identity and migration inventory on the same connection used for queue operations.

- `RadhePrintAgent --heartbeat "<local-profile.ini>" <generation> <count>` sends the first heartbeat immediately and subsequent heartbeats five seconds apart. Each acknowledged heartbeat is committed independently. The run stops on the first error without reopening the connection or replaying the failed operation.
- `RadhePrintAgent --probe-claim "<local-profile.ini>" <generation>` checks for one eligible first attempt and calls the fenced claim procedure in a rollback-only transaction. It validates the returned fence without logging it or fetching the printable snapshot. Neither the claim, audit event nor fence record should persist after rollback. A held queue, stale generation or conflicting owner is reported as a failed probe. No printer backend is connected.

For T01, hold a heartbeat run open and start a second agent on the same host, including from another Windows session. Confirm that the second agent never opens a queue connection. Compare the stored heartbeat before and after a successful run. On disposable data, exercise the probe against an empty queue, an eligible attempt, a held queue, a stale generation and a misassigned account. Verify that attempt state, job state, fence records and audit rows have the same committed values before and after the successful probe. Qualify committed race and stale-token behavior separately with disposable SQL fixtures. [Windows mutex ownership](https://learn.microsoft.com/windows/win32/sync/using-mutex-objects) Ã‚Â· [FireDAC stored procedure parameters](https://docwiki.embarcadero.com/RADStudio/Athens/en/Executing_Stored_Procedures_%28FireDAC%29)

## Issued proof preview migration 008

Migration 008 adds two read-only procedures and module grants. It requires the matching 007 ledger. It leaves the earlier migration bytes, rows, production issue permissions and active contexts untouched. Application roles receive procedure execution only. The preview reads the issue-time profile snapshot and a single proof bound to the dispatch UUID, item and box.

1. On a dedicated disposable Firebird 5 server, record exact server/client versions, alias and database GUID. Back up an isolated 007 database with the approved `gbak` process and restore to a second alias. Verify the backup, restore and 007 ledger. Include synthetic legacy rows from the 004-to-007 rehearsal and record immutable row identities and hashes.
2. Dry-run the migration package on the restored copy with the matching recovery evidence file and `RadheMigrate --apply <owner-profile.ini> <recovery-evidence.ini> <package-root>`. Capture exit code and before/after metadata, grants and ledger. Separately rehearse a fresh 001Ã¢â‚¬â€œ008 install with its own verified recovery evidence.
3. Before disposable test grants are installed, verify the two read grants and operator/supervisor denial for issue/preflight and direct snapshot-table access. Confirm no active context or issue rows were provisioned by 008. Verify upgrade rows and hashes match the recorded values and legacy proof without an issue context is unavailable.
4. Run the current T03 integration runner on both disposable databases after its synthetic fixture setup, including `IssuedProofReadIsScopedAndReadOnly`. Record native SQLSTATE, report counts and results. The fixture's three-byte proof is for database retrieval checks. T04 checks canonical bitmap and snapshot integrity separately.
5. If migration application fails, keep maintenance active and inspect the ledger using the recovery workflow above. On uncertain commit, reconcile the exact ledger using a newly verified attachment. Restore the verified 007 backup to a new alias if recovery requires rollback, verify the prior rows and use the matching application version. The source-only phase has not performed these operations.

## Activated R2B baseline and recovery stages

Operator confirmed pre-release status without dependent installations and approved activation. The original hashes remain in baseline-r2.json and the corrected active hashes are in baseline-active.json. 001, 004, 006, 007, 008 and 009 were preserved. See ../docs/evidence/P05A-R2B-baseline-activation.md.

The FireDAC maintenance adapter now commits one version and its ledger row together. For 005 it first provisions the stage relation and read grants under exclusive single-user maintenance. Then DDL and DDL_COMMITTED commit together. Backfill, verification, ledger 005 and COMPLETE commit together. The three stage SQL sources are hash-pinned in RL.MigrationManifest and read only from the verified local package.

Keep exclusive maintenance and a verified backup throughout. Application and agent startup reject incomplete or inconsistent stages. After a lost commit acknowledgement, reconnect under maintenance, verify the GUID, ledger, stage checksums and metadata, then resume only the missing stage. Never edit the ledger or replay an uncertain submission. An unexpected stage requires recovery from the verified backup to a separate alias.

Native embedded qualification does not qualify Delphi runtime, authenticated accounts, LAN transport or the printer. The historical single-pending-transaction and source-only statements above describe the earlier baseline and are superseded by this activation.


## P05-A-R3 current forward package

CurrentMigrationManifest now requires migrations 001–010. The accepted R2B nine-version catalog database/baseline-active.json is preserved as the immutable prefix; database/baseline-r3.json is the extended current catalog. Migration 010 corrects authenticated module locking rights without rewriting predecessors or granting durable DML to users/roles/PUBLIC. Apply 010 with its bound ledger row in one ordinary transaction under the existing verified owner/backup/maintenance contract. A 009 target is upgrade-required. Copy rehearsal covers rollback and restoration to a new 009 GUID. No automatic uncertain-commit retry or ledger deletion. See [R3 exit review](../docs/evidence/P05A-R3-exit-review.md) and [ADR-016](../adr/ADR-016-forward-module-lock-privileges.md).

## P05B-R1 current extension through 011

The current package catalog is baseline-p05b-r1.json, extending the preserved R3 ten-version prefix. 011_protected_issued_label_catalog.sql adds protected versioned issued identity, approval observation and requester receipt readers plus issued item/box guards. Exact SHA-256: f77b011bbeaf83224c1fc6d3580c3a038b64180776d16569ed2feaca01534f3f. Migrations 001-010 remain byte-identical. Apply 011 and ledger atomically after verified backup/copy rehearsal. Native fresh/upgrade/rollback/recovery and permissions passed; Delphi adapter through 011 remains deferred. See ../docs/evidence/P05B-R1-migration-011.md and P05B-R1-native-qualification.md.

## P05D-R1 current extension through 013

The current package catalog is `database/baseline-p05d-r1.json`, extending the
preserved twelve-entry `baseline-p05b-r2.json` prefix. `013_protected_agent_queue_contract.sql`
(SHA-256 `4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039`)
adds protected `RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2`,
`RL_PRINT_ATTEMPT_STATE` and bounded `RL_PRINT_RECOVERY_LIST`, with procedure-
scoped grants and agent-role execute grants only; migrations 001-012 are
byte-identical and legacy signatures/grants remain compatible.
`CurrentMigrationManifest` and `PackagedMigrationSource` now require/map
version 13. Apply 013 with its bound ledger row in one ordinary transaction
after verified backup and copy rehearsal; rollback/failure leaves ledger 12 and
prior procedures. Fresh 001-013, genuine 012->013 upgrade/rollback/injected-
failure, authenticated grants and 76 new013 +9 separate regression isolated
native outcomes passed on Firebird 5.0.4. Delphi adapter through 013 and
Windows/runtime/physical qualification remain deferred; production submission
is disabled. See `docs/evidence/P05D-R1-migration-013.md`,
`P05D-R1-native-qualification.md`, `P05D-R1-exit-review.md` and
`adr/ADR-021-protected-agent-queue-contract.md`.

## Historical P05B-R2 extension through 012

The current package catalog is `database/baseline-p05b-r2.json`, extending the preserved eleven-entry `baseline-p05b-r1.json` prefix. `012_print_request_supersession_guard.sql` (SHA-256 `be35ae1fabbe2d0cb61615124c7c7b54f8a65df2a2b24e711f4253575631f20a`) replaces only `RL_PRINT_VALIDATE` to lock source and successor dispatch rows and reject enqueue/claim/ARM after committed successor issuance, and adds one module-only `UPDATE (REVISION)` lock grant to `RL_RESOLVE_DISPATCH_TRANSITION` (closing the pre-existing 007 `WITH LOCK` authenticated lifecycle gap). No role/user/PUBLIC grant is added; migrations 001-011 are byte-identical. `CurrentMigrationManifest` and `PackagedMigrationSource` now require/map version 12. Apply 012 with its bound ledger row in one ordinary transaction after verified backup and copy rehearsal; rollback/failure leaves ledger 11 and the prior procedure body. Fresh/upgrade/rollback/recovery and 168 native outcomes (134 existing +34 new) passed on isolated Firebird 5.0.4; Delphi adapter through 012 and Windows/runtime qualification remain deferred. See ../docs/evidence/P05B-R2-supersession-review.md, P05B-R2-native-regression-results.md and [ADR-018](../adr/ADR-018-print-request-supersession-and-recovery-harden.md).


## P05F-R1 current extension through 014

The current package catalog is `database/baseline-p05f-r1.json`, extending the
preserved thirteen-entry `baseline-p05d-r1.json` prefix. `014_protected_print_center_readers.sql`
(SHA-256 `b1c1be79e9fedd7a16a710b881afd5f2b8676d02e4d5e0e2990d6dd719ee7433`)
adds read-only invoker readers `RL_SEARCH_DISPATCHES_V2`,
`RL_READ_ISSUED_CATALOG_V2`, `RL_PRINT_QUEUE_LIST_V1`,
`RL_PRINT_JOB_ATTEMPTS_V1`, `RL_LIST_PRINT_BINDINGS_V1` and
`RL_READ_PRINT_BINDING_V2` with procedure-scoped grants and operator/supervisor
execute only; migrations 001-013 remain byte-identical and no direct role
table DML/SELECT is granted. `CurrentMigrationManifest` and
`PackagedMigrationSource` require/map version 14. Apply 014 with its bound
ledger row in one ordinary transaction after verified backup and copy
rehearsal; rollback/failure leaves ledger 13 and prior procedures. Fresh
001-014, genuine 013-to-014 upgrade/rollback/injected-failure and 97 new014
outcomes (+9 separate P05-B/P05-D regressions) passed isolated Firebird 5.0.4
qualification. Delphi/FireDAC/VCL runtime and physical printer qualification
remain deferred; production printing is disabled. See
`docs/evidence/P05F-R1-migration-014.md` and `P05F-R1-native-qualification.md`.

## P05F-R2 current extension through 015

The current package catalog is `database/baseline-p05f-r2.json`, extending the
preserved fourteen-entry `baseline-p05f-r1.json` prefix. `015_protected_print_operational_status.sql`
(SHA-256 `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`)
adds read-only invoker `RL_PRINT_OPERATIONAL_STATUS_V1` with procedure-scoped
grants and operator/supervisor execute only; migrations 001-014 remain
byte-identical and no direct role table DML/SELECT is granted. It reports DB
server observation time, queue gate/recovery/restore, agent authorization and
heartbeat freshness, binding/profile approval and explicit unavailable/unknown
process-only stock/backend/printer qualification. `CurrentMigrationManifest`
and `PackagedMigrationSource` require/map version 15. Apply 015 with its bound
ledger row in one ordinary transaction after verified backup and copy
rehearsal; rollback/failure leaves ledger 14 and prior procedures. Fresh
001-015, genuine 014-to-015 upgrade/rollback/injected-failure and **45 new015
outcomes (+9 separate P05-B/P05-D regressions)** passed isolated Firebird
5.0.4 qualification. Delphi/FireDAC/VCL runtime and physical printer
qualification remain deferred; production printing is disabled. See
`docs/evidence/P05F-R2-migration-015.md` and
`P05F-R2-native-qualification.md`.


## P05F-R3 source-audit note (2026-12-22)

P05-F-R3 performed consolidated source hardening only and added no migration.
Migrations 001-015 remain byte-identical to `database/baseline-p05f-r2.json`;
migration 015 SHA-256 remains
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
FireDAC caller mappings now match the existing 013/006/008 procedure parameter
names and Print Center/Print Request sessions hold read-only flags for read
operations. Production policy remains disabled; no database or physical print
operation was performed. See `docs/evidence/P05F-R3-exit-review.md`.

## P05F-R3B stabilization note (2026-12-22)

R3B did not add or modify any migration. Migrations 001-015 remain
byte-identical to `database/baseline-p05f-r2.json`; migration 015 SHA-256 is
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
R3B reviewed all production FireDAC procedure mappings against 001-015 (44
mapped procedures in `docs/evidence/P05F-R3B-firedac-contract-matrix.md`), with
no additional static parameter mismatch confirmed. Database/printer/FireDAC
runtime operations were not executed; production remains disabled. See
`docs/evidence/P05F-R3B-exit-review.md`.

## P05-RT6 current extension through 016 (2026-12-24)

`baseline-p05-rt6.json` extends the preserved fifteen-entry
`baseline-p05f-r2.json` prefix. `016_protected_dispatch_issue.sql` lets
`RL_SUPERVISOR` list approved label setups and issue a dispatch; no other role
receives access, and no label setup is installed. SHA-256:
`36333e87ecd04e34e17405bf688b3e7e0876787cd97d077b5b83e0780a27ea50`.
Apply it with its ledger row only after a verified backup and a rehearsal on a
copy. A failure leaves ledger 15 and all earlier privileges. To go back after a
commit, restore the verified backup. The current application requires version 16.
See `docs/evidence/P05-RT6-exit-review.md` and `adr/ADR-027-supervisor-issue-of-reviewed-labels.md`.

## P05-RT7 current extension through 017 (2026-12-24)

`baseline-p05-rt7.json` extends the preserved sixteen-entry
`baseline-p05-rt6.json` prefix. `017_label_setup_publication.sql` lets
`RL_ADMIN` publish a label setup (logo, texts, measured label, printer) and stop
offering one; no other role receives access, and no setup is installed. SHA-256:
`0fa8f5af14958ad37867ecf45107a9aca57ced328ce2f098a0f908e847cb382a`.
Apply it with its ledger row only after a verified backup and a rehearsal on a
copy. A failure leaves ledger 16 and all earlier privileges. To go back after a
commit, restore the verified backup. The current application requires version 17.
See `docs/evidence/P05-RT7-exit-review.md` and `adr/ADR-028-administrator-label-setup-publication.md`.

## P06 current extension through 018 (2026-12-24)

`baseline-p06.json` extends the preserved seventeen-entry
`baseline-p05-rt7.json` prefix. `018_dispatch_import.sql` lets `RL_OPERATOR` and
`RL_SUPERVISOR` record an import together with its drafts, and makes import
records immutable. SHA-256:
`6559d52976f1eb31fcd3f3977d2fbb6664b3d3eddb939acaf308559f796f1bac`.
Apply it with its ledger row only after a verified backup and a rehearsal on a
copy. A failure leaves ledger 17 and all earlier privileges. To go back after a
commit, restore the verified backup. The current application requires version 18.
See `docs/evidence/P06-exit-review.md` and `adr/ADR-029-bounded-spreadsheet-import.md`.

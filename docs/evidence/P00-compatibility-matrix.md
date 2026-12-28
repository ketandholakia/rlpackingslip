# P00 Compatibility Matrix

- Date: 2026-12-17 (updated after Phase 0-R1 Firebird Win64 client remediation and P00-R2 toolchain/security/LAN/printer/repository planning; updated 2026-12-26 after P07 Stage 2B-1 direct-network test-printing rules, ADR-031; updated 2026-12-27 after P07 Stage 2B-2 supervised test backend composition, ADR-032)
- Legend: **PASS** = observed in P00/P00-R1 evidence within stated scope; **BLOCKED** = mandatory prerequisite/qualification missing; **PENDING** = not yet tested/qualified; **CONDITIONAL** = works but requires operator/licensing/hardware qualification.

| Component / combination | Version / identity | Status | Evidence / scope notes |
|---|---|---|---|
| Host OS | Windows 11 Pro 10.0.26300 Build 26300 x64, `RL1` | PASS | P00 environment audit |
| Delphi toolchain integrity / licensing (Studio 23.0) | File metadata 29.0.55362.2017; ReadMe `Lite.v18.5`; `Keygen` present; `License` empty; `bin64\bds.exe`/`.bak` `HashMismatch`; historical banner 36.0 | **BLOCKED** | P00-R1 spikes compiled historically, but R2 audit cannot certify genuine licensed/unmodified toolchain (R-02); no R2/new compilation performed |
| Delphi compiler Win32 | Studio 23.0 `dcc32.exe` (Valid Idera signature, hash recorded) | **BLOCKED** | Compiler binary itself signed Valid but installation integrity/licensing blocked per R2 toolchain review; do not use for new builds until verified |
| Delphi compiler Win64 | Studio 23.0 `dcc64.exe` (Valid Idera signature, hash recorded) | **BLOCKED** | Same as above; R1 Win64 feasibility results remain accepted historical evidence; no production build acceptance |
| RAD Studio 13 Starter | Studio 37.0 stubs (23040 bytes, NotSigned) | NOT USABLE | `dcc32`/`dcc64` do not support command-line compiling; first on default PATH; build must use explicit path |
| MSBuild | VS 2022 Build Tools MSBuild 17.14.60.43110 + Studio 23 `CodeGear.Delphi.Targets` | PENDING / BLOCKED by toolchain | Executable/targets present; no `.dproj` build exercised; must be tied to verified genuine licensed Delphi 12 |
| DUnitX Win32 | Studio 23.0 DUnitX DCUs | PASS | 4/4 smoke tests pass (not business acceptance) |
| DUnitX Win64 | Studio 23.0 DUnitX DCUs | PASS | 4/4 smoke tests pass (not business acceptance) |
| FireDAC Firebird driver Win32 | Studio 23.0 `FireDAC.Phys.FB` | PASS | P00: 22/22 checks on disposable DB loopback |
| FireDAC Win64 + Firebird x86 `fbclient.dll` | Installed Firebird 5.0.4.1812 x86 | FAIL (expected) | `EFDException -314 ... unsupported architecture [x86]. Required [x64]`; do not use x86 client with Win64 app |
| FireDAC Win64 + isolated Firebird x64 client | Official Firebird 5.0.4.1812 x64 `fbclient.dll` (`third_party/firebird/5.0.4.1812-x64-client/`) | **PASS** | P00-R1: 29/29 checks, exit 0; loaded module path explicitly confirmed via `TFDPhysFBDriverLink.VendorLib`; single-host loopback only |
| Firebird server (retained) | Firebird 5.0.4.1812 x86, service `FirebirdServerDefaultInstance`, port 3050, `ServerMode = Super` | PASS (retained by operator decision) | Service/hash/config unchanged in R1; SQL/DDL/types/transactions passed; production credential hardening pending |
| Firebird server SQL dialect 3 / UTF8 DB | Draft DDL `001_initial.sql` executed on disposable R1/P00 DB | PASS (draft only) | 25 baseline tables created; grants/procedures/immutability/migration runner are P01 work |
| Firebird x64 server | Not installed / not required under approved R1 architecture | N/A | Operator approved retaining x86 server; isolated x64 client used on Win64 client/agent |
| Firebird x64 client runtime | Official 5.0.4.1812 `fbclient.dll` PE AMD64/x64, SHA-256 `0b8b81b7...` | PASS | Official GitHub release ZIP SHA-256 verified; isolated project-local; no System32/SysWOW64/system install |
| Firebird authentication on Win64 FireDAC loopback | `Srp256` | PASS | `MON$ATTACHMENTS` from actual Win64 FireDAC attachment in R1 |
| Firebird wire encryption on Win64 FireDAC loopback | `ChaCha64`, `WIRE_ENCRYPTED=True`, TCPv6 | PASS | R1 loopback only; real LAN qualification pending |
| Firebird per-user accounts/native roles/protected procedures | Not implemented; plan in `P00-R2-database-security-plan.md`, ADR-009 proposed | **BLOCKED / PENDING** (operator approval + P01) | Default local admin credential still accepted (value redacted); no security5 account modifications; credential storage/dependency inventory/rotation approval outstanding |
| Firebird shared-instance dependency inventory | Vittix desktop observed on RL1:3050. AWM and HeidiSQL are configured for that listener. AWM and VittixBackup scripts reference it. No direct Firebird dependency was found in 148 readable Windows scheduled task definitions. See the [credential rotation dependency matrix](P00-R2-database-security-plan.md#credential-rotation-dependency-matrix). | **PENDING** | Confirm deployed backup jobs, indirect and remote jobs, consumer owners, rotation impact and rollback contacts. |
| Real two-client LAN deployment | Two separate Windows client hosts + central server host | **PENDING** | R1/P00 used loopback two connections in one process on one host; R2 found no firewall rule for 3050, firewall enabled profiles, no second host identified; plan in `P00-R3-LAN-qualification-plan.md`; no firewall changes made |
| Windows printing backend (vendor USB driver) | TSC TTP-384MT expected, actual model unverified | **BLOCKED** | R2 read-only check still shows no TSC printer/driver/queue/USB device on `RL1`; plan in `P00-R4-printer-qualification-plan.md`; no physical proof; recommendation conditional |
| Supervised direct-network test print path (ADR-031) | LOCAL Windows queue + Standard TCP/IP port to one operator-approved IPv4, RAW protocol port 9100, live port configuration re-read read-only before every submission and again after OpenJob before StartDocument; DHCP/router reservation mandatory, operator confirms the printer's displayed address before each test | **SOURCE ONLY - FAKES** | P07 Stage 2B-1: test session format v2 binds connection type + exact address; 913 fake-based unit tests pass (wrong address, WSD, pooled, hostname, changed-address-between-submissions, in-Submit port change/unreadable re-read all refused; full 148×100 mm sample slip fits without clipping); the port keeps its configured address so a different device at the same address cannot be detected; no physical print, no driver/queue/spooler/network access; physical acceptance stays BLOCKED |
| Supervised test backend composition (ADR-032) | `--test-agent` builds one real Windows print backend per attempt (RL.PhysicalTestPrintBackend) from the hash-verified frozen profile, only while the physical test gate accepts the attempt; bounded discovery budgets TestPreOpenJobBudgetMs (default 12000) and TestRecheckBudgetMs (default 3000) with heartbeat headroom; abandoned discovery never joined; a USB test session builds the same real backend under the session's USB rules | **SOURCE ONLY - FAKES** | P07 Stage 2B-2: 1070 authored tests (1001 unit + 69 integration) pass with fakes and disposable private Firebird; provider refuses into FAILED_SAFE before any backend call; pre-OpenJob budget expiry is TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED, recheck expiry TEST_RECHECK_BUDGET_EXHAUSTED before StartDocument; the supervised exit mapping fails closed on the pre-send test ledger: exit 0 only for a persisted SUBMITTED attempt, 9 only when the state is FAILED_SAFE and the ledger proves no send, 8 whenever the backend was invoked or the ledger shows a send or an unresolved entry or is not readable (never safe, never reprint), 1 for a proven pre-send condition with no reprint wording; resubmission of the same RequestUUID returns the existing job with no new attempt and the unsent reservation still counts; normal and --agent starts stay unable to print; physical printing, spooler access and 0.5 mm tolerance acceptance remain separate operator approval |
| Turned-label geometry (ADR-033) | 90-degree stock through processor and Windows backend | **SUPERVISED TEST OBSERVED** | 2026-12-28: one label, then three, printed on the TTP-384MT and checked by eye; no measurements (`P07-supervised-physical-test-results-2026-12.md`) |
| Direct TSPL/TSPL2 RAW backend | Optional secondary | **PENDING** | Not implemented/qualified; only after Windows path passes and separate approval |
| Label stock/media qualification | Width/height/gap/backing/thermal mode/dot pitch/offsets | **BLOCKED** | Unmeasured; synthetic fixture 150×100 mm / 12 dots/mm not production values; operator measurement/proof procedure in `P00-R4-printer-qualification-plan.md` |
| Physical print acceptance | Fiducials/ruler/3 labels/pause-out-of-paper/logo | **BLOCKED** | Supervised test labels printed 2026-12-28 and judged good by eye (`P07-supervised-physical-test-results-2026-12.md`); ruler, fiducials, pause/out-of-paper and logo checks not done, so not accepted |
| Back/restore tooling | x86 `gbak` 5.0.4.1812 on disposable DB | PASS (disposable only) | Backup/restore exit 0 on P00 disposable DB; production maintenance/restore/hold and x64 server tools not implemented |
| Git repository/branch baseline | None; `.git`/`.gitignore` absent | **BLOCKED / PENDING** (operator) | R2 review in `P00-R2-repository-review.md`; proposed `.gitignore`/checkpoint only; no commit/push made; third_party/customer-data policy decisions pending |
| Source workbook / Excel conflict resolution | Audit summary only; group 5 unresolved | BLOCKED/PENDING decision | No source workbook in repo; conflict rows preserved in baseline audit; operator must resolve without silent correction; baseline `specs/02-source-audit.md` contains source-audit customer facts — visibility/redaction decision pending |
| Printer/hardware/VCL production readiness | TSC printer, VCL forms, deployment | BLOCKED/PENDING | P00/R2 scope was feasibility/planning only; no production UI/database/installer/print occurred |

## Summary of compatibility decisions

Phase 1 source work started from local baseline `e975050` on `phase-01-foundation` under conditional operator approval. See the [Phase 1 implementation plan](P01-implementation-plan.md). Build and live qualification statuses remain pending.

The application and print agent have explicit read-only FireDAC startup checks. The separate operator migration tool has a FireDAC maintenance adapter and a file-backed recovery-evidence provider. Adapter compilation, negotiated transport, live identity and schema checks, transactional DDL and recovery remain pending.

Migration 002 defines the native roles, protected procedures and least-privilege grants. T01 still needs disposable fresh and upgrade verification, live role denial checks and claim/fencing tests.

The print-agent source now includes host singleton ownership, protected heartbeat and a rollback-only fenced claim probe. Win64 build, cross-session mutex behavior and actual Firebird commit/rollback behavior remain pending.

The T01 integration suite is authored and unexecuted. See the [Phase 1 exit review](P01-exit-review.md) for fresh and upgrade migration, role denial and overlapping claim acceptance status.

Migration 003 adds source-only customer and delivery-address procedures for Firebird 5 and UTF8. Fresh and upgrade application, role enforcement, revision conflicts and Unicode lookup remain pending T02 qualification. See the [Phase 2 exit review](P02-exit-review.md).

Migration 004 adds source-only company, product and packing-profile procedures and checked Int64 packing capacity. Firebird 5 column additions, existing link retention and profile assignment during concurrent deactivation remain pending T02 qualification.

The source-only Masters FireDAC adapter targets the verified Firebird 5 connection and all ten protected procedures. Stored procedure metadata, nullable and UTF8 parameter binding, native error classification and transaction behavior remain pending Delphi and T02 qualification.

The source-only VCL Masters views cover all five master types and exact-ID conflict reload. Win64 build, keyboard navigation and mixed-DPI layout verification remain pending.

The [T02 Win64 suite](../../tests/integration/README.md#phase-2-t02-masters-integration-tests) contains six source-only Firebird integration cases against the Masters services and the native role boundary. No build or execution results are available.

Phase 3 started with a source-only, UI-independent [packing planner](../../src/application/RL.PackingPlanner.pas) and T03 planner test source. Win64 compilation and DUnitX execution remain pending. The planner does not require a database or printer connection.

Phase 3 includes source-only [migration 005](../../database/005_dispatch_drafts.sql), [migration 006](../../database/006_dispatch_issue.sql) and [migration 007](../../database/007_dispatch_lifecycle.sql), draft, issue and lifecycle services, verified FireDAC stores, a local lifecycle recovery journal, and the VCL dispatch editor and filtered list. The operator confirmed optional draft PO details, both PO fields required at issue, automatic dispatch numbers and explicitly confirmed partial rolls. Supervisor cancellation and closure now use locked revision/token checks and immutable reason/audit evidence. Forty dispatch/packing/lifecycle unit cases and eight T03 integration cases are authored and unexecuted, alongside a new packaged migration parser case. No database rehearsal or Win64 build has run. Real issue access remains held until qualified layout and stock publication. See the [Phase 3 exit review](P03-exit-review.md).

- **Win64 FireDAC + Firebird 5.0.4.1812 compatibility is demonstrated** against the retained x86 server using the official isolated x64 client runtime on loopback TCP 3050 (R1, 29/29 pass). This resolves the prior single-host architecture blocker R-01 and is accepted baseline evidence.
- **Toolchain integrity/licensing is BLOCKED (R2):** current Studio 23.0 installation cannot be certified genuine/licensed; Studio 37.0 is non-compiling stubs first on PATH. No new compilation in R2.
- **Not yet release-compatible:** genuine Delphi licensing verification, hardened per-user auth/roles/procedures and credential rotation, real two-client LAN/WireCrypt qualification, TSC printer/hardware/stock/physical print qualification, backup/restore production workflow, Git baseline.
- **Vendor-specific printer compatibility is not claimed** until actual model/nameplate, driver, firmware, stock and physical proof are measured and approved.

## Phase 4 fixed packing-slip preview

Phase 4 adds the fixed micrometre scene, offscreen Windows BMP proof, item-scoped draft preview and stored issued proof display. The current draft profile and artwork placeholders are synthetic. Migration 008 supplies bounded protected reads; fresh/upgrade rehearsals, role checks, Win64/DUnitX, VCL scaling, actual font and measured stock remain pending. Production issue stays disabled. See the [Phase 4 test matrix](P04-rendering-test-matrix.md) and [runtime checklist](P04-runtime-qualification-checklist.md).

## Phase 5 LAN print agent planning

Phase 5 recommends the existing Win64 agent as an interactive background process on the designated USB host, using the approved Windows driver and immutable bitmap proof. Durable submission and recovery, Windows driver behavior, real LAN identity and encryption, and physical output are unqualified. TSPL remains optional pending independent approval. See the [planning exit review](P05-planning-exit-review.md).

## P05-A protected queue

Migration 009 changes the current manifest and restricts legacy agent entry points. Heartbeat and rollback probe require a separately approved RestoreEpoch in the database profile. Prior-version clients must stay offline during upgrade. Firebird 5.0.4, Win64 FireDAC, role grants, two-attachment races and restore rehearsal remain unqualified. Automatic post-login startup is an architecture decision only. No printer backend, Windows task or production issue grant is enabled. See [P05-A evidence](P05A-exit-review.md).

## P05-A-R1 native qualification

On the reinstalled host, official Firebird 5.0.4.1812 x86 embedded executed 009 on isolated diagnostic predecessors. Exact 001 through 009 and 001 through 008 both fail at 002. The diagnostic fixture cannot certify the accepted ledger. Authenticated service permissions and Delphi remain unqualified. See [R1 exit review](P05A-R1-exit-review.md).

## R2 proposed corrected lineage

A separately hashed repository candidate passed native embedded tests. Active predecessor hashes remain unchanged while external distribution history is unresolved. Delphi stage support and authenticated server qualification remain pending. See [R2 exit](P05A-R2-exit-review.md).

## P05-A-R2B active baseline

Operator confirmed no dependent installations and approved exact activation. Promoted 002, 003 and 005 hashes match the qualified candidate. Native active 001–009, corrected 008 upgrade, stage recovery, contracts, races, grant and restore checks passed. Staged FireDAC adapter source and startup rejection were added. Delphi runtime and authenticated server qualification remain pending. See [R2B exit review](P05A-R2B-exit-review.md).


## P05-A-R3 authenticated loopback

Authenticated Firebird 5.0.4.1812 x86 server/client qualification used private runtime/security/database directories, loopback-only non-3050 TCP, Srp256 and required ChaCha64 encryption. Current package extends the accepted nine-version prefix with forward 010, correcting module locking rights. Exact predecessor bytes were preserved. 225 SQL outcomes and ten overlaps passed; three native single-user ownership checks passed separately. Delphi 67-test execution, Win64 FireDAC/client qualification, multi-computer LAN and physical printing remain open. See [R3 exit review](P05A-R3-exit-review.md) and [risk register](P05A-R3-risk-register.md).


## P05-A-R4 fresh Delphi inventory

Studio 37.0 is now absent and PATH selects Studio 23.0, but the same bin64 IDE HashMismatch, Lite/repack metadata and Keygen directory remain. Edition/provenance/entitlement are unverified; no Delphi binary was executed. VCL/FireDAC/DUnitX and Win64 RTL files exist and the project-local x64 client hash/PE matches. All 67 P05-A and 109 earlier-phase cases remain runtime-unexecuted. Two runner guards were corrected in source; build/test wrappers are prepared but build branches unexecuted. See [R4 exit review](P05A-R4-exit-review.md). P05-B remains blocked.

## P05B-R1 source/database extension

Firebird 5.0.4 isolated authenticated loopback: 011 fresh/upgrade and 134 declared native outcomes PASS, 0 failed/skipped. Current package requires 001-011; 001-010 preserved. Delphi 12 Win64 application, FireDAC adapters and 250 authored tests remain uncompiled/unexecuted. No new installation discovery, LAN, VCL or physical printer acceptance. Details: P05B-R1-exit-review.md.

## P05B-R2 source harden and migration 012

Firebird 5.0.4 isolated authenticated loopback: forward 012 supersession fence + module-only lifecycle lock grant fresh/upgrade/rollback/recovery PASS; existing 134 native outcomes re-run against 001-012 + 34 new supersession/migration outcomes =168 PASS, 0 FAIL/SKIPPED, cleanup verified. 001-011 byte-preserved. Delphi 12 Win64/FireDAC and 279 authored methods (250 prior +29 new; 222 unit/57 integration) remain uncompiled/unexecuted. JSON Schema bundle validation executed with project-local `.venv` `jsonschema==4.26.0` (5 schemas, 5 fixtures, 15 negative controls, packing/backlog/prompt/spec coverage). Windows journal durability, LAN, VCL and physical printing remain deferred. Details: P05B-R2-exit-review.md.

## P05C mock printer backend and failure recovery

P05-C adds hardware-independent `IPrinterBackend`/clock/failure/barrier/recovery
application contracts and test-only deterministic mock printer/queue/fixtures
under `tests/qualification/` (never production-selected). 77 new authored Delphi
methods = 356 total (299 unit/57 integration), all unexecuted; optional isolated
native contract verification executed 28 outcomes PASS on disposable 001-012
(no migration changes). Real Windows driver/USB/spooler/LAN/physical and Delphi
runtime qualification remain deferred. Details: P05C-exit-review.md.

## P05-F Print Center UI source

P05-F adds the source-only VCL Print Center (`RL.PrintCenterForm`) with
application controllers/models (`RL.PrintCenterModels`, `RL.PrintCenterQueue`,
`RL.PrintCenterController`) reusing protected dispatch search, issued catalog/
proof validation, `ResolvePrintSelection`, print-request journal/recovery/
fingerprint services and existing `RL_PRINT_STATUS`/`RL_PRINT_OBSERVE`.
Selection by stable identities, copy/confirmation summary, immutable preview
error states, bounded async refresh, queue status mapping, supervisor
recovery/reprint workflow and authorization matrix are authored. 95 new unit
methods = **684 total authored (627 unit/57 integration), zero executed**.
Production composition uses default disabled policy and unavailable binding:
Confirm/Submit disabled with explicit production/qualification reason; no
mock/fake path, direct table access, printer hardware query or production
printing activation. Protected job-list/dispatch-number/product-code/binding/
agent-heartbeat contract gaps are documented honestly. Visual/DPI/runtime/DB
and hardware acceptance remain deferred. Details: `P05F-exit-review.md`.

## P05-E Windows printer backend source

P05-E adds source-only Windows driver/GDI backend units
(`RL.PrinterProfile`, `RL.PrinterPlatform`, `RL.PrinterFailure`,
`RL.PrinterGeometry`, `RL.PrinterSubmission`, `RL.PrinterSpool`,
`RL.WindowsPrintBackend`, `RL.WindowsPrintApi`) reusing `IPrinterBackend` and
immutable proof contracts. Queue/capability discovery, private per-job DEVMODE,
one-for-one geometry/blank-margin clip, document boundary state machine,
read-only spool observation and best-effort verified cancellation are authored;
qualification-only fake API/unit tests add **109 methods = 589 total authored
(532 unit/57 integration), zero executed**. Production remains disabled:
`RadhePrintAgent.dpr` passes nil backend and reports `BackendUnavailable`;
unqualified backend gate reports `QualificationRequired` and performs no real
Windows API call. Actual TSC TTP-384MT model/300 DPI/stock/driver/USB queue,
physical print, Delphi runtime, LAN/restore and TSPL remain deferred. Details:
`P05E-exit-review.md` and `P05E-hardware-qualification-plan.md`.

## P05-D-R1 protected agent contract remediation

Forward migration **013** (`database/013_protected_agent_queue_contract.sql`,
SHA-256 `4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039`)
adds protected `RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2`,
`RL_PRINT_ATTEMPT_STATE` and bounded `RL_PRINT_RECOVERY_LIST`; migrations
001-012 remain byte-identical. FireDAC adapter verifies 013 checksum/capability,
maps the new procedures and fails closed on missing schema/capabilities/
inconsistent responses. Isolated Firebird 5.0.4 native qualification: **76
new013 outcomes + 9 separately counted P05-B-R2/P05-C regression outcomes PASS**,
including fresh 001-013, genuine 012->013 upgrade/rollback/injected failure,
authenticated grants/denials, complete identity/read, cross-agent isolation,
recovery lists/pagination, supersession, cancellation/claim races and lost-ack
no-replay. Delphi authored inventory **480 methods (423 unit/57 integration)**,
zero executed; Delphi/FireDAC runtime, P05-E Windows backend, LAN and physical
printing remain deferred; production submission disabled. Details:
`P05D-R1-exit-review.md`, `P05D-R1-native-qualification.md`.

Historical P05-D pre-remediation section preserved below:

## P05-D background print agent (blocked contract gap)

P05-D adds source-only explicit lifecycle, validated agent configuration, host
lease ownership, FireDAC adapter mapping to real 009/012 procedures, cancellable
single-iteration/background worker, heartbeat scheduling/ownership checks,
startup inspection, graceful shutdown, diagnostics/status and qualification
doubles. **BLOCKED:** 009/012 agent-role procedures do not expose
JOB_ID/DISPATCH_ID/COPY_NUMBER/DISPATCH_REVISION, AttemptState-by-ID or stale
in-flight inspection; the adapter reports missing capabilities and refuses Claim
with `qekContractGap` before mutation. Production `--agent` has no Windows backend
(P05-E) and reports explicit `BackendUnavailable`; no mock enters production.
92 new unit methods = 448 authored total (391 unit/57 integration), all
unexecuted; no new migration/native/physical execution. Details:
`P05D-exit-review.md` and `P05D-queue-adapter-mapping.md`.


## P05-F-R1 protected Print Center readers (2026-12-22)

Forward migration **014** (`database/014_protected_print_center_readers.sql`,
SHA-256 `b1c1be79e9fedd7a16a710b881afd5f2b8676d02e4d5e0e2990d6dd719ee7433`)
adds six read-only invoker readers with operator/supervisor execute only and
procedure-scoped grants; migrations 001-013 remain byte-identical. It adds
bounded queue job/attempt headers+aggregates+reasons, server-side dispatch
number search, immutable issued product code/name snapshots, and approved
binding discovery with revocation/profile-hash/profile-revision validation.
Isolated Firebird 5.0.4: fresh 001-014 and genuine 013->014 upgrade/rollback/
injected-failure PASS; 97 new014 outcomes + 9 separate P05-B/P05-D regressions
PASS; cleanup verified. Delphi inventory **732 authored (675 unit/57
integration), zero executed**; Delphi/VCL/FireDAC runtime, visual/DPI, LAN and
physical TSC TTP-384MT/USB printing remain deferred; production disabled.
Details: `P05F-R1-exit-review.md`, `P05F-R1-native-qualification.md`.

## P05-F-R2 protected operational status and readiness (2026-12-22)

Forward migration **015** (`database/015_protected_print_operational_status.sql`,
SHA-256 `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`)
adds read-only invoker `RL_PRINT_OPERATIONAL_STATUS_V1` with procedure-scoped
grants and operator/supervisor execute only; migrations 001-014 remain
byte-identical through `database/baseline-p05f-r2.json`. It exposes DB-server
observation time, queue gate/recovery/restore, agent authorization/heartbeat,
binding/profile approval and explicit unavailable/unknown process-only
stock/backend/printer state; no sensitive tokens/credentials/session/config/
epoch values are returned. Delphi source adds typed snapshot/readiness/
controller/FireDAC reader and compact Print Center status UI with manual and
backed-off auto refresh, stale-result rejection, safe diagnostics and safe
shutdown. Isolated Firebird 5.0.4 qualification: **45 new015 outcomes + 9
separately counted P05-B/P05-D regressions PASS**, fresh 001-015 and genuine
014-to-015 upgrade/rollback/injected-failure verified. Delphi authored
inventory **780 methods (723 unit/57 integration), zero executed**; Delphi/VCL/
FireDAC runtime, visual/DPI/theme, LAN and physical printer qualification
remain deferred; production remains disabled. Details:
`P05F-R2-exit-review.md`, `P05F-R2-native-qualification.md`.


## P05-F-R3 consolidated source audit remediation (2026-12-22)

No schema migration was added; migrations 001-015 remain byte-identical to
`database/baseline-p05f-r2.json` and migration 015 retains SHA-256
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
Source hardening fixes async Print Center worker start, bounded agent shutdown
without unsafe post-timeout joins/frees, prepared-submission binding/queue/policy
revalidation and invalidation, queue refresh authorization/token invalidation,
exact FireDAC procedure parameter names and read-only reader/request sessions,
and worker waits before form/Startup teardown. Authored Delphi inventory is
**788 methods (731 unit/57 integration), zero executed** (780 preserved + 8 R3
regression methods); Delphi/VCL/FireDAC runtime, visual/DPI/theme, LAN and
physical printer qualification remain deferred; production remains disabled.
Details: `P05F-R3-exit-review.md`.

## P05-F-R3B final stabilization review (2026-12-22)

No schema migration changed; migrations 001-015 remain byte-identical and
migration 015 retains SHA-256
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
R3B completed consolidated worker-lifetime, agent timeout ownership, FireDAC
contract, prepared-submission/authorization, negative-control and runtime
handover review. Focused source corrections: authenticated database-check
worker close guard in `RL.FoundationForm`; deterministic prepared-submission
failure invalidation in `RL.PrintCenterController`; two additional regression
methods (total **790 authored = 733 unit/57 integration, zero executed**;
all 788 prior preserved). Isolated negative controls: 8/8 PASS; synthetic
runtime-package checks: 8/8 OK; runtime package prepared but not executed.
Delphi/VCL/FireDAC/LAN/physical qualification remains deferred; production
remains disabled. See `P05F-R3B-exit-review.md` and
`P05F-R3B-runtime-handover.md`.

## P05-RT4 agent recovery and Print Center update (2026-12-23)

Win64 Debug and Release unit suites pass 752/752 with the existing Delphi
toolchain. Coverage now includes agent reconnect and hold recovery with fakes,
and construction of the real Print Center form. A private Firebird 5.0.4 outage
and hold probe passes 33/33 in Debug and Release with a fake printer.
Lost-save checks for masters, drafts, print requests and migrations pass 12/12
and the 57 integration tests pass 57/57 in both builds. Not run:
visible VCL, LAN and physical printer. No migration changed; production
remains disabled. See `P05-RT4-exit-review.md`.

## P05-RT5 visible application update (2026-12-24)

The real Win64 Release application was driven on screen at 100% display scaling
against a private Firebird 5.0.4 server: start screen, Masters, Dispatch and
Print Center, including loss and return of the server. The program now links its
manifest (visual styles, per-monitor DPI). Unit tests pass 764/764 and
integration tests 57/57 in Debug and Release. Not run: other display scaling,
LAN and physical printer. No migration changed; production remains disabled.
See `P05-RT5-exit-review.md`.

## P05-RT6 issue step update (2026-12-24)

A supervisor can review the final labels and issue a dispatch from the Dispatch
window. Migration 016 passed fresh, 015-to-016 upgrade, rollback and role-denial
checks with the real `RadheMigrate` on a private Firebird 5.0.4 server. Unit
tests pass 774/774 and integration tests 58/58 in Debug and Release. Not run:
an approved logo and measured stock, other display scaling, LAN and physical
printer. Production printing remains disabled. See `P05-RT6-exit-review.md`.

## P05-RT7 label setup update (2026-12-24)

An administrator can publish the logo, texts, measured label and printer from
Masters, and a supervisor can issue with the result. Migration 017 passed fresh,
016-to-017 upgrade, rollback and role-denial checks with the real `RadheMigrate`
on a private Firebird 5.0.4 server. Unit tests pass 788/788 and integration
tests 59/59 in Debug and Release. Only a made-up logo and made-up sizes were
used. Not run: the approved logo, a measured label, a print compared with real
stock, other display scaling, LAN and physical printer. Production printing
remains disabled. See `P05-RT7-exit-review.md`.

## P06 Excel and CSV import update (2026-12-24)

An operator or supervisor can load an XLSX or CSV file, resolve its problems and
create dispatch drafts. Migration 018 passed fresh, 017-to-018 upgrade, rollback
and role-denial checks with the real `RadheMigrate` on a private Firebird 5.0.4
server. Unit tests pass 825/825 and integration tests 60/60 in Debug and Release.
Only made-up files with the structure of the audited workbook were used; none was
written by Excel itself. Not run: the real source workbook, other display
scaling, LAN and physical printer. Production printing remains disabled. See
`P06-exit-review.md`.

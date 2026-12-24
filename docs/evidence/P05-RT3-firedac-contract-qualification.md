# P05-RT3 production FireDAC mapping qualification

**44 / 44 PRODUCTION PROCEDURE MAPPINGS QUALIFIED IN DEBUG AND RELEASE — ISOLATED LOOPBACK ONLY**

Date: 2026-12-23. Branch: `codex/phase-05-rt3-firedac-integration`. HEAD:
`3560171fec77b3233270e955429c2aa40cb69ba7` (RT2 checkpoint). RT3 corrections and evidence remain uncommitted.

The 44 mappings are the active rows in the
[P05-F-R3B FireDAC contract matrix](P05F-R3B-firedac-contract-matrix.md). The
10 Masters rows are exercised by all 6 T02 integration methods in Debug and
Release. The 12 Dispatch/Issue/Workflow rows are exercised by all 9 T03
integration methods in Debug and Release. The remaining 22 rows are exercised
by the temporary external RT3 production-adapter probe linked against the
repository production FireDAC units; it ran against a fresh isolated Firebird
5.0.4 database with migrations 001–015 and synthetic approval/proof/profile
fixture rows, in Debug and Release.

| # | Production mapping | Procedure | Kind | Qualification evidence | Result |
|---:|---|---|---|---|---|
| 1 | RL.FireDACPrintRequests / TRequestRepository.ReadCatalog | `RL_READ_ISSUED_CATALOG_V2` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 2 | RL.FireDACPrintRequests / TRequestRepository.ReadBinding | `RL_READ_PRINT_BINDING_V1` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 3 | RL.FireDACPrintRequests / TRequestRepository.Lookup | `RL_PRINT_LOOKUP_V1` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 4 | RL.FireDACPrintRequests / TRequestRepository.Enqueue | `RL_PRINT_ENQUEUE` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 5 | RL.FireDACPrintRequests / TRequestRepository.Status | `RL_PRINT_STATUS` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 6 | RL.FireDACPrintRequests / TRequestRepository.Cancel | `RL_PRINT_CANCEL` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 7 | RL.FireDACPrintRequests / TRequestRepository.Reconcile | `RL_PRINT_RECONCILE` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 8 | RL.FireDACPrintRequests / TRequestRepository.RecordObservation | `RL_PRINT_OBSERVE` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 9 | RL.FireDACDispatchDrafts / ConnectFireDACDispatchDraftService | `RL_READ_DISPATCH_LIMITS` | EXECUTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 10 | RL.FireDACDispatchDrafts / TFireDACDispatchDraftStore.Save | `RL_SAVE_DISPATCH_DRAFT` | EXECUTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 11 | RL.FireDACDispatchDrafts / TFireDACDispatchDraftStore.CreateCorrection | `RL_CREATE_DISPATCH_CORRECTION` | EXECUTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 12 | RL.FireDACDispatchDrafts / TFireDACDispatchDraftStore.TryOpen/TryReload | `RL_LOAD_DISPATCH_DRAFT` | SELECTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 13 | RL.FireDACDispatchDrafts / TFireDACDispatchIssueStore.TryResolveIssue | `RL_LOOKUP_ISSUE` | EXECUTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 14 | RL.FireDACDispatchDrafts / TFireDACDispatchIssueStore.CommitIssue | `RL_ISSUE_CANDIDATES` | SELECTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 15 | RL.FireDACDispatchDrafts / TFireDACDispatchIssueStore.CommitIssue | `RL_ISSUE_DISPATCH` | EXECUTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 16 | RL.FireDACDispatchDrafts / TFireDACIssuedSlipReader.ListItems | `RL_LIST_ISSUED_SLIP_ITEMS` | SELECTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 17 | RL.FireDACDispatchDrafts / TFireDACIssuedSlipReader.ReadBox | `RL_READ_ISSUED_SLIP` | SELECTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 18 | RL.FireDACDispatchDrafts / TFireDACDispatchWorkflowStore.Search | `RL_SEARCH_DISPATCHES_V2` | SELECTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 19 | RL.FireDACDispatchDrafts / TFireDACDispatchWorkflowStore.RunTransition | `RL_RESOLVE_DISPATCH_TRANSITION` | EXECUTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 20 | RL.FireDACDispatchDrafts / TFireDACDispatchWorkflowStore.RunTransition | `RL_APPLY_DISPATCH_TRANSITION` | EXECUTABLE | T03 Integration (9/9 Debug + Release) | **PASS** |
| 21 | RL.FireDACMasters / TFireDACMastersRepository.SaveCompany | `RL_SAVE_COMPANY` | EXECUTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 22 | RL.FireDACMasters / TFireDACMastersRepository.SaveCustomer | `RL_SAVE_CUSTOMER` | EXECUTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 23 | RL.FireDACMasters / TFireDACMastersRepository.SaveDeliveryAddress | `RL_SAVE_DELIVERY_ADDRESS` | EXECUTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 24 | RL.FireDACMasters / TFireDACMastersRepository.SavePackingProfile | `RL_SAVE_PACKING_PROFILE` | EXECUTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 25 | RL.FireDACMasters / TFireDACMastersRepository.SaveProduct | `RL_SAVE_PRODUCT` | EXECUTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 26 | RL.FireDACMasters / TFireDACMastersRepository.SearchCompanies | `RL_SEARCH_COMPANIES` | SELECTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 27 | RL.FireDACMasters / TFireDACMastersRepository.SearchCustomers | `RL_SEARCH_CUSTOMERS` | SELECTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 28 | RL.FireDACMasters / TFireDACMastersRepository.SearchDeliveryAddresses | `RL_SEARCH_DELIVERY_ADDRESSES` | SELECTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 29 | RL.FireDACMasters / TFireDACMastersRepository.SearchPackingProfiles | `RL_SEARCH_PACKING_PROFILES` | SELECTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 30 | RL.FireDACMasters / TFireDACMastersRepository.SearchProducts | `RL_SEARCH_PRODUCTS` | SELECTABLE | T02 Integration (6/6 Debug + Release) | **PASS** |
| 31 | RL.FireDACPrintCenterReaders / TPrintCenterFireDACReaders.ListJobsInTransaction/ReadJobDetailInTransaction | `RL_PRINT_QUEUE_LIST_V1` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 32 | RL.FireDACPrintCenterReaders / TPrintCenterFireDACReaders.ReadJobDetailInTransaction | `RL_PRINT_JOB_ATTEMPTS_V1` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 33 | RL.FireDACPrintCenterReaders / TPrintCenterFireDACReaders.ListBindingsInTransaction | `RL_LIST_PRINT_BINDINGS_V1` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 34 | RL.FireDACPrintCenterReaders / TPrintCenterFireDACReaders.ReadBindingInTransaction | `RL_READ_PRINT_BINDING_V2` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 35 | RL.FireDACPrintOperationalStatus / TFireDACOperationalStatusReader.ReadInTransaction | `RL_PRINT_OPERATIONAL_STATUS_V1` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 36 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.PublishHeartbeat | `RL_PRINT_HEARTBEAT` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 37 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.NextAttempt/ProbeClaim | `RL_NEXT_ATTEMPT` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 38 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.Claim/ProbeClaim | `RL_PRINT_CLAIM_V2` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 39 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.ReadMaterial | `RL_PRINT_READ_V2` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 40 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.Arm | `RL_PRINT_ARM` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 41 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.Finish | `RL_PRINT_FINISH` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 42 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.TryStoredReceipt | `RL_PRINT_RECEIPT` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 43 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.AttemptState | `RL_PRINT_ATTEMPT_STATE` | EXECUTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |
| 44 | RL.FireDACPrintAgentQueue / TFireDACPrintAgentQueue.InspectStartup | `RL_PRINT_RECOVERY_LIST` | SELECTABLE | RT3 FireDAC production probe (22/22 Debug + Release) | **PASS** |

## Probe result summary

| Probe config | Exit | Passed mappings | Failed | Duration s | Loaded `fbclient.dll` path (AMD64, SHA-256 `0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6`) |
|---|---:|---:|---:|---:|---|
| Debug | 0 | 22/22 | 0 | 1.762 | D:\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll |
| Release | 0 | 22/22 | 0 | 1.595 | D:\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll |

Probe-exercised mappings:

- **Debug**: `RL_READ_ISSUED_CATALOG_V2`, `RL_READ_PRINT_BINDING_V1`, `RL_PRINT_LOOKUP_V1`, `RL_PRINT_STATUS`, `RL_PRINT_QUEUE_LIST_V1`, `RL_PRINT_JOB_ATTEMPTS_V1`, `RL_LIST_PRINT_BINDINGS_V1`, `RL_READ_PRINT_BINDING_V2`, `RL_PRINT_OPERATIONAL_STATUS_V1`, `RL_PRINT_HEARTBEAT`, `RL_PRINT_RECOVERY_LIST`, `RL_NEXT_ATTEMPT`, `RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2`, `RL_PRINT_ARM`, `RL_PRINT_FINISH`, `RL_PRINT_RECEIPT`, `RL_PRINT_ATTEMPT_STATE`, `RL_PRINT_OBSERVE`, `RL_PRINT_ENQUEUE`, `RL_PRINT_CANCEL`, `RL_PRINT_RECONCILE`
- **Release**: `RL_READ_ISSUED_CATALOG_V2`, `RL_READ_PRINT_BINDING_V1`, `RL_PRINT_LOOKUP_V1`, `RL_PRINT_STATUS`, `RL_PRINT_QUEUE_LIST_V1`, `RL_PRINT_JOB_ATTEMPTS_V1`, `RL_LIST_PRINT_BINDINGS_V1`, `RL_READ_PRINT_BINDING_V2`, `RL_PRINT_OPERATIONAL_STATUS_V1`, `RL_PRINT_HEARTBEAT`, `RL_PRINT_RECOVERY_LIST`, `RL_NEXT_ATTEMPT`, `RL_PRINT_CLAIM_V2`, `RL_PRINT_READ_V2`, `RL_PRINT_ARM`, `RL_PRINT_FINISH`, `RL_PRINT_RECEIPT`, `RL_PRINT_ATTEMPT_STATE`, `RL_PRINT_OBSERVE`, `RL_PRINT_ENQUEUE`, `RL_PRINT_CANCEL`, `RL_PRINT_RECONCILE`

Probe fixture used synthetic stock/profile JSON (1×1 canonical monochrome BMP
proof, 66 bytes, matching SHA-256/content/proof hashes), synthetic issued
context/approval, and only disposable credentials in Windows Credential Manager.
Raw probe source, executable, scenario, stdout and JSON are outside Git under
`C:\Users\ketan\AppData\Local\Temp\opencode\rt3_probe` and the two probe
run roots recorded in [P05-RT3-results.json](P05-RT3-results.json).

## Transport and runtime telemetry

- Every actual FireDAC test/probe process loaded the pinned project-local x64
  client at `D:\github\RLpackingslip\third_party\firebird\5.0.4.1812-x64-client\fbclient.dll`;
  process module sampling observed that exact path in all 8 integration runs
  and both probe runs.
- The production connector verifies `MON$WIRE_ENCRYPTED = TRUE`,
  `MON$AUTH_METHOD = Srp256` and requested `CURRENT_ROLE` before each Fixture
  operation; private servers enforced `AuthServer = Srp256`, `UserManager = Srp`,
  `WireCrypt = Required` and `WireCryptPlugin = ChaCha64`.
- No production service, port 3050, shared `security5.fdb`, shared
  configuration, printer, spooler, USB device, desktop/agent/migration
  application or customer data was used or changed. Each run cleaned private
  databases, `.fbk`, security database, server root and temporary credentials;
  shared-environment before/after snapshots were identical.

## Defects discovered during runtime qualification and corrected

1. **Missing FireDAC runtime units in DPR roots (RT3-F01).** All 57 baseline
   methods failed before connecting with `Could not open a verified Firebird
   session`; `TFDQuery.Open` raised missing FireDAC object factories because
   the DPRs linked only `FireDAC.ConsoleUI.Wait`. Added the standard FireDAC
   runtime unit set (`Stan.Intf/Definition/Option/Error/Pool/Async/Param`,
   `DatS`, `DApt`, `Comp.Client`, `Phys*`, `FBDef`) to the three production DPRs
   and four integration DPRs.
2. **Firebird 5 read-only transaction versus invoker `SELECT WITH LOCK`
   (RT3-F02).** `RL_REQUIRE_ACTOR`/`RL_REQUIRE_AGENT` use `SELECT ... WITH LOCK`;
   Firebird rejects this in read-only transactions (`attempted update during
   read-only transaction`), which broke all P05-B/P05-F read-only mappings.
   Print Request, Print Center and Operational Status read sessions now use
   explicit read-write transactions that always roll back and never commit;
   validators assert rollback-only semantics and absence of commits in reader
   adapters.
3. **Historical 001–002 fixture lock privileges (RT3-F03).** T01 runtime stays
   on exact Foundation migrations; its fixture script now adds the three
   forward module-only `WITH LOCK` update grants that migration 009 introduced
   (`APP_USER`, `RL_QUEUE_GATE`, `PRINT_AGENT`), without changing migrations.
4. **T01 native conflict code (RT3-F04).** Firebird 5 returns native transaction
   conflict `335544336` in the overlap race; test now accepts that code with
   the existing lock/update conflict codes; no assertion removed.
5. **T02 obsolete 001–004 manifest expectation (RT3-F05).** T02 fixtures now
   run through 001–015 and the integration fixture checks/uses the current
   manifest, matching all forward corrections including the 009 actor lock grant.
6. **T03 synthetic issue lock grants (RT3-F06).** The test-only issue fixture
   now grants the module-only `UPDATE` lock privileges needed by
   `RL_ISSUE_CANDIDATES` on Dispatch/Customer/Address/Issue Context/Profile/
   Product; no role/user/PUBLIC durable DML grants were added.
7. **T03 derived exception expectations (RT3-F07).** Missing proof now expects
   the production derived `EIssuedSlipMissingProof`; native DB denial uses
   `WillRaiseDescendant(EFDDBEngineException)` because DUnitX exact-class
   matching rejected actual `EIBNativeException`. All assertions remain.
8. **Packaged migration parser rejected `CREATE OR ALTER PROCEDURE`
   (RT3-F08).** Migration 012 failed in `FreshThroughNine` and
   `UpgradeEightPreservesProof` with `Packaged migration contains unsupported
   SQL.` Parser now accepts optional `OR ALTER` for supported CREATE objects;
   existing parser test gained an assertion (unit method count remains 733).
   Actual Delphi migration execution now passes Fresh 001→015 and Upgrade
   008→015 with ledger/stage verification.
9. **Journal path-length limitation F-18 (RT3-F09).** Both lifecycle and
   print-request journal adapters expanded the final 69/78-char journal path by
   a further 36-char GUID plus `.tmp`. They now use a short sibling `.tmp` path
   under the existing lock and Win32 extended-length `\\?\` paths for file
   operations. The formerly failing long qualification temp root now passes
   733/733 in Debug and Release.

## Migration and database execution

- Migrations 001–015 are byte-identical to `database/baseline-p05f-r2.json`; migration 015 SHA-256 remains `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
- T01 Fresh and Upgrade fixtures executed real Delphi FireDAC migration target
  paths applying 001–002 and 001→002; both ended with ledger 2 and shutdown
  mode 2 preserved for review (no automatic bring-online).
- T05A Fresh executed real Delphi FireDAC staged migration 001→015; Upgrade
  executed real Delphi FireDAC migration 008→015 preserving the frozen proof
  sentinel; both ended with ledger 15, valid stage state and shutdown mode 2.
- T02, T03, T05A runtime/restore/stale fixtures were pre-provisioned through
  native migration 001–015; all T02/T03/T05A post-state ledgers were 15.
- T05A had five distinct disposable database GUIDs; T01 three; T02/T03 one each.
  Every database target, backup, recovery evidence, profile, credential and
  report was outside Git in fresh temp roots per run.

## Verification summary

- Final clean build: **20/20 Win64 AMD64 executables** (10 targets × Debug/
  Release), exit 0; compiler errors/warnings/hints/fatals 0; see
  [P05-RT3-results.json](P05-RT3-results.json).
- Final integration: **57/57 methods Debug and 57/57 Release PASS** (T01 6,
  T02 6, T03 9, T05A 36), exit 0, zero skipped/ignored/errored/failed; report
  names/counts exact; see raw evidence roots and results JSON.
- Final unit suites: **733/733 Debug and 733/733 Release PASS** on normal temp
  roots and on the old long qualification root (F-18); no method removed or
  skipped.
- All 17 existing source validators exit 0; `qualify_p05a_r4.py source` and
  `qualify_p05f_r3b_runtime.py source` report 10 DPR targets and 790 authored
  tests (733 unit + 57 integration); synthetic tool tests 6/6 and 8/8; negative
  controls 8/8; Python AST parse and `git diff --check` clean.

## Residual limitations / gates not removed

- Toolchain provenance/licensing remains **NOT QUALIFIED**; existing
  operator-authorized project compiler was used without resolving provenance.
- Isolated loopback only: no real LAN, second host, Windows VCL visual/DPI
  walkthrough, physical printer, spooler, USB or stock qualification occurred.
- No production enablement, migration execution against shared DBs, application
  launch, print call, or Git commit/push/merge occurred. Production issue/print
  gates remain unchanged.
- The RT2 historical F-18 long-root failures remain in RT2 evidence; RT3 adds
  deterministic passing long-root evidence and the production correction.
- RT3 corrections are uncommitted for operator review; propose a conventional
  commit only after approval.

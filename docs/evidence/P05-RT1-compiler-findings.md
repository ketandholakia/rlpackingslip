# P05-RT1 compiler findings

**COMPILER-CONFIRMED DEFECTS CORRECTED - FINAL BUILD 0 ERRORS / 0 WARNINGS / 0 HINTS**

Date: 2026-12-22. Branch: `codex/phase-05-rt1-win64-build`.
The RT1 compiler corrections below remain **uncommitted** for operator review.
They were derived from actual Debug/Release compiler diagnostics using the
operator-authorized existing Delphi installation; no runtime test was executed.
Toolchain provenance remains unqualified (see
[toolchain verification](P05-RT1-toolchain-verification.md)).

## Compiler defect and correction register

| # | Scope / file(s) | Compiler-confirmed finding | Correction | Recompile evidence |
|---:|---|---|---|---|
| 1 | `src/application/RL.PrinterProfile.pas` | Invalid exception handler syntax (`on E: EPrinterProfileError then raise;`) | Changed to `do raise;` | All targets PASS |
| 2 | `src/application/RL.PrintCenterModels.pas` | Undeclared `TIssuedLabelRow` | Added `RL.IssuedLabelCatalog` to interface uses | Main app and tests PASS |
| 3 | `src/application/RL.PrintCenterController.pas` | Property getters declared after properties (E2168); undeclared `Fields.HasDispatchDate`; undeclared dispatch error type | Reordered getter declarations before properties; used `True` because `TSlipFields` always requires dispatch date and exposes no `HasDispatchDate` field; added `RL.DispatchDrafts` implementation use | Main app and tests PASS |
| 4 | `src/application/RL.PrintFailureInjection.pas` | `Exception` and inherited `Create` unresolved because `System.SysUtils` was only in implementation uses | Moved `System.SysUtils` to interface uses | Print agent and tests PASS |
| 5 | `src/application/RL.PrintAgentPorts.pas` | `TEvent.Create(True, False, '')` matched no overload in Delphi 12 RTL | Used `TEvent.Create(nil, True, False, '')` (manual-reset event with explicit attributes) | Print agent and tests PASS |
| 6 | `src/application/RL.PrintAgentRuntime.pas` | `property State ... read FLifecycle.State` invalid read expression (E2168); same `TEvent.Create` overload defect | Added private `GetState` getter and property read accessor; corrected `TEvent.Create(nil, True, False, '')` | Print agent and tests PASS |
| 7 | `src/infrastructure/RL.FireDACPrintCenterReaders.pas` | `Job.RequestedLabelCount` undeclared in both list and detail readers | Assigned `Job.LabelCount := ReadInteger(..., 'REQUESTED_LABEL_COUNT')` directly | Main app and tests PASS |
| 8 | `src/infrastructure/RL.FireDACPrintAgentQueue.pas` | `AsBytes` indexed-property usage caused E2029/E2034; `ftWideString`/`ftLargeint` missing `Data.DB`; `Param.AsBlob` type mismatch | Added `Data.DB` implementation use; extracted proof bytes with `BytesOf(Param.AsBlob)` | Print agent and integration compile PASS |
| 9 | `src/infrastructure/RL.WindowsPrintApi.pas` | `StretchDIBits` external declaration had wrong arity/types (E2010/E2034/E2035) | Corrected declaration to the 13-argument Win32 `StretchDIBits` signature (`xDest, yDest, wDest, hDest, xSrc, ySrc, wSrc, hSrc`) matching the existing call | Main app and tests PASS |
| 10 | `src/application/RL.PrinterPlatform.pas` | `StartsText` and `IsNan` undeclared | Added `System.StrUtils` and `System.Math` implementation uses | Main app and tests PASS |
| 11 | `src/presentation/RL.PrintCenterForm.pas` | Duplicate `RL.DispatchWorkflow` implementation use; field name `QueueStatusLabel` clashed with global function; unparenthesized boolean condition; anonymous-method loop capture diagnostics; undeclared/missing cleanup symbols | Removed duplicate use; renamed field to `QueueLabel`; parenthesized `(FWorker = nil)`; moved loop variables into the anonymous method block (`for var I`, `var Item`); removed unused fields/methods and redundant assignment | Main app PASS; zero diagnostics |
| 12 | `src/app/RadheLabels.dpr` | Invalid default parameter value `TGUID.Empty` on `RunPrintCenter` | Removed default parameter and passed `TGUID.Empty` explicitly from the `--print-center` caller | Main app PASS |
| 13 | Test doubles and mock queue: `tests/qualification/RL.AgentTestDoubles.pas`, `RL.MockPrintQueue.pas`, `RL.MockPrinterBackend.pas`, `tests/unit/RL.PrintAgentRuntimeTests.pas` | `Startup.Status` assignment to record-valued property (E2064); reserved identifier `Label`; `TEvent.Create` overload; `TWaitResult` passed as Boolean | Exposed `Startup` as public record field; renamed local to `LabelID`; corrected `TEvent.Create(nil, True, False, '')`; compared `WaitFor(...) = wrSignaled` | Unit runner target PASS |
| 14 | Test units: `RL.DispatchDraftTests.pas`, `RL.PrintAgentRuntimeTests.pas`, `RL.PrintRecoveryTests.pas`, `RL.PrintRequestHardeningTests.pas`, `RL.PrintBackendTests.pas`, `RL.PrintCenter*Tests.pas`, `RL.PrintAgentV2ContractTests.pas`, `RL.IssuedLabelCatalogTests.pas`, `RL.DispatchWorkflowTests.pas`, `RL.FixedSlipTests.pas`, `RL.PackagedMigrationSqlTests.pas`, `RL.PackingPlannerTests.pas`, `RL.PrintBatchTests.pas`, `RL.PrintOperationalStatusTests.pas`, `RL.PrintRequestTests.pas` and related unit tests | Missing unit references; reserved identifier `Packed`; E2532 generic inference in `DUnitX.Assert.AreEqual` when mixing `Length` (NativeInt/Int64) or Int64 fields with integer literals; cascaded E2250 `WillRaise` parser errors; invalid field reference in recovery test | Added required unit uses; renamed `Packed` to `PackedDraft`; wrapped length arguments with `Integer(...)` or used explicit `Int64(...)` literals matching the declared field; changed `Claim.DocumentTag` to `Authorization.DocumentTag`; removed unused initial `RaisedKind` assignment | Unit runner target PASS; zero diagnostics |
| 15 | Integration tests: `tests/integration/RL.T01FirebirdTests.pas`, `RL.T02FirebirdTests.pas`, `RL.T03FirebirdTests.pas`, `RL.T05AFirebirdTests.pas` | E2532 generic inference in `Assert.AreEqual` (lengths and Int64 job/attempt fields vs integer literals) with cascaded parser errors; missing `System.Classes` / `FireDAC.Stan.Param` unit references (H2443) | Cast `Length(...)` arguments to `Integer` and explicit `Int64` literals/fields where declared; added missing implementation uses | Four integration test targets PASS; zero diagnostics |

No diagnostic was suppressed globally, no test method was removed or commented
out, and no production safeguard, database contract, migration, authorization,
queue recovery, immutable proof, duplicate-prevention or production-disabled
policy was changed.

## Test inventory and residual observation

- Authored test inventory preserved: **790** tests = **733 unit + 57
  integration**; 10 DPR targets preserved; migrations 001-015 byte-identical;
  migration 015 SHA-256 remains
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
- No DUnitX test was executed. Static inspection noted one pre-existing test
  expectation in `RL.PrintAgentV2ContractTests.ManifestRequiresMigrationThirteen`
  that asserts `Length(CurrentMigrationManifest) = 13` while the active manifest
  has 15 entries (001-015). It was **not changed in RT1** because it is not a
  compiler-confirmed defect; it should be reviewed before or during DUnitX
  execution. This is a runtime test-content observation, not a build failure.

## Source validation rerun after RT1 edits

All 17 source validators returned exit 0; `qualify_p05a_r4.py source` and
`qualify_p05f_r3b_runtime.py source` report 10 DPR targets, 790 authored tests
and 67 P05-A cases; negative controls 8/8 PASS; synthetic runtime package tests
8/8 OK; `test_qualify_p05a_r4.py` 6 tests OK; 22 tools parsed by Python AST;
`git diff --check` clean.

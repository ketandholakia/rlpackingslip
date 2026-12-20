# R4 exit review

**P05-A-R4 BLOCKED — RUNTIME REMEDIATION REQUIRED**

Fresh inventory confirms Windows installation changes: Studio 37.0 is absent and PATH now selects Studio 23.0/bin. The actual current installation still has the identical bin64/bds.exe Authenticode HashMismatch, the Lite.v18.5 ReadMe and a Keygen directory. Uninstall publisher is Lsuper; registry does not establish edition. Licensing artifacts exist but entitlement and official installation provenance were not verified. No questionable licensing tool, IDE or compiler was executed. The earlier integrity concern remains unresolved on current evidence, not merely inherited from an old inventory.

The operator authorized runtime work but also prohibited unverified compiler execution. That prerequisite prevents build/test execution. Signed compiler files alone do not qualify the entire installation. A legitimate clean official Delphi 12 Win64 installation with reviewed licensed edition/FireDAC entitlement and consistent signatures/hashes is required. Merely removing indicators is not verification. See [current toolchain evidence](P05A-R4-toolchain-verification.md).

| Requested outcome | Actual R4 result |
|---|---|
| Delphi edition/provenance/license | Unverified; execution blocked |
| Win64 compiler availability | Files present, signed; not executed; IDE HashMismatch remains |
| MSBuild/rsvars/VCL/FireDAC/DUnitX/SDK | Read-only paths and dependency existence inspected; no build initialization executed |
| Project-local x64 client | PE AMD64/hash/version verified on disk; actual Delphi loaded path unmeasured |
| Clean builds | 0 executed; 16 Debug/Release plans for eight current targets blocked; two historical spikes excluded |
| P05-A DUnitX | 67 authored/static registered; runtime discovery unmeasured; 0 executed/passed/failed/errored; skip/exclusion/missing-name counts unmeasured; all 67 unexecuted |
| Earlier phases | 109 authored, 0 executed; no rendering/preview/VCL acceptance |
| FireDAC authenticated runtime | Not executed |
| Actual migration adapter | Not executed; no native substitution or equivalence claim |
| Protected queue components | Not executed; source inventory retained |
| Independent source/package checks | Passed |
| Python verifier regressions | 6 passed, 0 failed; not Delphi tests |

The source inventory is 176 methods: 119 foundation/unit and 57 integration. The 67 P05-A cases comprise 31 unit and 36 integration; earlier phases comprise 88 unit and 21 integration. Runtime zero-test success is explicitly rejected. The source tree has ten DPRs, seven matching DPROJs and no repository DFM/resource references; explicit unit paths and fixture registrations were checked. This does not establish successful semantic compilation or RTTI discovery. See [build inventory](P05A-R4-build-results.md), [DUnitX counts](P05A-R4-dunitx-results.md) and [regressions](P05A-R4-regression-results.md).

Two source-confirmed runner defects were narrowly corrected: T03 now expects its nine authored cases; foundation now requires a new-local NUnit XML report and exactly 119 passes. No test was removed or disabled. These corrections are uncompiled and unexecuted. Additional actual-adapter coverage (009-to-010, durable interruption/uncertain commit, concurrent FireDAC migration ownership) and Delphi regressions for forward 010 remain open. See [findings](P05A-R4-findings-register.md), [migration adapter status](P05A-R4-migration-adapter.md) and [FireDAC status](P05A-R4-firedac-runtime.md).

The reusable tools/qualify_p05a_r4.py provides inventory/source/build/test/integration/combined modes. It gates runtime actions on installation integrity and independently reviewed provenance/edition/entitlement/hash evidence, uses explicit Win64 and process-local environment/search paths, isolates fresh outputs, checks PE/hash identities, and validates exact named XML case inventories and failure/skip/error counters. It never launches the app or print agent, provisions no server and has no native-result fallback. Build/test branches are prepared source and remain unexecuted. Disposable integration scenarios and Credential Manager references must be provisioned under the [manual runtime checklist](P05A-R4-runtime-qualification-checklist.md), including live R3-style fixture hosting and safe cleanup. No database or credential was created in R4.

## Commands and evidence

- `python -X utf8 -B tools/qualify_p05a_r4.py inventory`: exit 3, environment/source JSON at `%TEMP%/RL_R4_8cgv2l1b`. No compiler launched.
- `python -X utf8 -B tools/qualify_p05a_r4.py build --msbuild "C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe"`: exit 3 before MSBuild/compiler, JSON at `%TEMP%/RL_R4_j8vgeh3o`.
- `python -X utf8 -B tools/qualify_p05a_r4.py source`: exit 0, final source inventory at `%TEMP%/RL_R4_5fcqr4vp/source.json`.
- `python -X utf8 -B tools/test_qualify_p05a_r4.py`: exit 0; six report-safety tests pass. Synthetic XML inputs are verifier tests only, not fabricated DUnitX results.
- `python -B tools/validate_p05a.py`, `validate_p05a_r2b.py`, `validate_p05a_r3.py`: exit 0. Active 001–010/stage hash pins and prior registrations preserved.
- `python -B tools/validate_bundle.py`: exit 0 with PYTHONPATH set only for the child command to the existing `%TEMP%/rl-p04-static-20901b1f16b948c69af49907a0348ba3` jsonschema directory. No dependency installation.
- `git diff --check`: exit 0. Index empty; branch codex/phase-05a-protected-queue and HEAD 66de9d9500af0eb011767c051f43fa88909d608b unchanged.

No generated Delphi executable/DCU/report is claimed. No compiler warnings/hints, executable architecture/size/hash or run failure count can be reported without a build. The verified x64 client file metadata is not runtime telemetry. Prior accepted 88 native outcomes, 225 authenticated SQL outcomes, ten overlaps and three ownership checks remain historical accepted evidence; none were unnecessarily rerun or recounted as R4 passes.

## Changed-file inventory

18 Git-visible R4 paths were added/updated; the ignored local P00 risk register also received a current R4 link. All incoming uncommitted implementation, migrations, scripts and historical evidence were preserved.

- backlog.csv
- docs/evidence/P00-compatibility-matrix.md
- docs/evidence/P04-runtime-qualification-checklist.md
- docs/evidence/P05A-test-matrix.md
- docs/evidence/P05A-R3-risk-register.md
- docs/evidence/P05A-R4-toolchain-verification.md
- docs/evidence/P05A-R4-build-results.md
- docs/evidence/P05A-R4-dunitx-results.md
- docs/evidence/P05A-R4-firedac-runtime.md
- docs/evidence/P05A-R4-migration-adapter.md
- docs/evidence/P05A-R4-regression-results.md
- docs/evidence/P05A-R4-findings-register.md
- docs/evidence/P05A-R4-exit-review.md
- docs/evidence/P05A-R4-runtime-qualification-checklist.md
- tests/integration/RadheT03Integration.dpr
- tests/unit/RadheFoundationTests.dpr
- tools/qualify_p05a_r4.py
- tools/test_qualify_p05a_r4.py

## Checkpoint and next action

Proposed future implementation checkpoint message: `test(p05a): prepare guarded Win64 runtime qualification`. This is a proposal only; no Git commit, staging, push or merge occurred. Do not label it a runtime-qualified checkpoint.

P05-B readiness: NOT READY. Resolve the toolchain provenance/integrity/entitlement blocker, build and execute the actual 67 P05-A cases plus separately reported earlier-phase suites, close actual FireDAC/adapter coverage and queue permission regressions, and inspect VCL behavior where required. Multi-computer LAN and physical acceptance remain separate gates. No production issue activation, shared Firebird/database/service/configuration mutation, spooler submission or printer access occurred. Stop after this exit review.

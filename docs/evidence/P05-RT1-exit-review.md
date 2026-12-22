# P05-RT1 exit review

**P05-RT1 WIN64 BUILD QUALIFICATION PASSED - READY FOR DUNITX EXECUTION**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05-rt1-win64-build`.
Checkpoint HEAD at RT1 start:
`5ada5d77fc12c3ce567c810727dbbcad723edb25` (after R3/R3B source checkpoint
`66489448ec6df3aa93be66185674ae8599fcdaa1`).
RT1 compiler corrections and the six RT1 evidence documents remain
**uncommitted** for operator review; no push, merge or tag occurred.

## 1. Toolchain qualification caveat

The earlier targeted toolchain review found the existing installation
`C:\Program Files (x86)\Embarcadero\Studio\23.0` is not a clean, officially
verified licensed installation (Lite/repack provenance, `Keygen` directory,
Publisher `Lsuper`, empty License directory, `bin64\bds.exe` HashMismatch).
Those findings remain **UNRESOLVED / NOT QUALIFIED**.

After that blocker was documented, the operator explicitly instructed
`use existing dephi to compile`. The existing explicit compiler
`bin\dcc64.exe` (SHA-256
`a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03`,
banner `Embarcadero Delphi for Win64 compiler version 36.0`) and explicit
VS 2022 BuildTools MSBuild (17.14.60.43110) were used under that direction with
process-local environment only. No installation, repair, activation, PATH
change, IDE launch, credentials, database, printer/spooler or unrelated
repository access occurred. Details and historical evidence:
[toolchain verification](P05-RT1-toolchain-verification.md).

This verdict is a **Win64 build qualification** under the operator's explicit
direction; it does not claim official toolchain provenance or licensing
acceptance.

## 2. Build and compiler results

Final clean rebuild was performed from final source in a new root outside the
repository:

`C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02`

| Metric | Result |
|---|---:|
| Debug targets | 10 / 10 PASS (exit 0) |
| Release targets | 10 / 10 PASS (exit 0) |
| Total | 20 / 20 PASS |
| Final compiler errors | 0 |
| Final compiler warnings | 0 |
| Final compiler hints | 0 |
| Final compiler fatals | 0 |
| PE AMD64 artifacts | 20 / 20 |
| Artifact sizes/SHA-256 recorded | 20 / 20 |

Debug (MSBuild targets) used `-$O- -$D1 -VR`; Release used `-$D0 -$L-`; the
three direct-compiler targets used `-$D+ -$O-` (Debug) and `-$D- -$O+`
(Release). No warning suppression was used. All 17 source validators, negative
controls and synthetic checks passed after the final RT1 source edits. See
[build matrix](P05-RT1-build-matrix.md) and
[warning register](P05-RT1-warning-register.md).

## 3. Compiler-confirmed source corrections

Compiler-confirmed defects were corrected across application, infrastructure,
presentation, DPR, test and qualification-double sources, including:

- invalid exception handler syntax, property getter ordering/read expressions,
  undeclared types/units, invalid `TEvent.Create` overload, DUnitX generic
  `Assert.AreEqual` type inference, reserved identifiers (`Packed`, `Label`),
  `StretchDIBits` Win32 declaration arity, FireDAC `PROOF_BYTES` extraction,
  print-center reader field mapping, UI duplicate-use/name-clash/anonymous-loop
  capture issues, and `TGUID.Empty` default-parameter syntax;
- warning/hint cleanup for uninitialized variables, WideChar set reductions,
  unused assignments/variables/private symbols and missing unit references
  for inline expansion.

Every correction is recorded with its initial diagnostic in
[compiler findings](P05-RT1-compiler-findings.md). All changes remain
uncommitted for review; no safeguard, migration, authorization, queue/recovery,
immutable proof, production-disabled policy or test method count was changed.

## 4. Artifact and scope verification

- All 20 executables are nonzero MZ/PE files with PE machine field `0x8664`
  (AMD64); exact paths, sizes, timestamps and SHA-256 values are in
  [artifact inventory](P05-RT1-artifact-inventory.md) and
  `<root>\artifacts.json`.
- No executable was launched. No DUnitX test was executed; this verdict is
  **READY FOR DUNITX EXECUTION**, not a runtime PASS claim.
- No Firebird connection, database operation, migration execution, printer/
  spooler/USB access, production enablement, P05-G/P06 work or physical
  acceptance occurred.
- Authored tests preserved: **790** (733 unit + 57 integration); 10 DPR targets
  preserved; migrations 001-015 byte-identical (migration 015 SHA-256
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`; no
  migration 016).
- Final source checks: 17/17 source validators exit 0; `qualify_p05a_r4.py
  source` and `qualify_p05f_r3b_runtime.py source` report 10 DPR / 790 tests /
  67 P05-A; negative controls **8/8 PASS**; synthetic runtime tests **8/8 OK**;
  `test_qualify_p05a_r4.py` 6 tests OK; 22 tools Python AST parsed; `git diff
  --check` clean.
- Generated untracked `.res` files from the MSBuild resource step were deleted;
  no generated binaries/DCUs/logs are staged. No repository file was committed.

## 5. Residual risks and stopping point

1. **Toolchain provenance/licensing remains unqualified** as above; operator
   direction covered compile execution only.
2. **DUnitX/Firebird/printer runtime remains unexecuted**; no test pass,
   physical acceptance, production readiness or P05-C claim is made.
3. Static review noted a pre-existing pre-runtime test expectation:
   `RL.PrintAgentV2ContractTests.ManifestRequiresMigrationThirteen` asserts
   manifest length 13 while `CurrentMigrationManifest` contains 15 migrations.
   It was not changed because it is not compiler-confirmed; review it before or
   during DUnitX execution.

**STOP after RT1 build qualification exit review.** Do not run DUnitX, launch
application/agent, connect to Firebird, operate printers/spoolers/USB, enable
production or commit/push without separate operator approval. Proposed
uncommitted RT1 checkpoint message if approved (not committed):
`fix(p05-rt1): qualify Win64 Debug and Release builds`.

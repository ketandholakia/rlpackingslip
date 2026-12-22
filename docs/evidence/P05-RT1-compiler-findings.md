# P05-RT1 compiler findings

**NOT EXECUTED - TOOLCHAIN VERIFICATION BLOCKED**

Date: 2026-12-22. Branch `codex/phase-05-rt1-win64-build`, source checkpoint
`66489448ec6df3aa93be66185674ae8599fcdaa1`.

No compiler command was executed; therefore no compiler-confirmed source defect
was observed or corrected in RT1. This is not a claim that compilation succeeds
or fails: compiler error count is **not measured** and no synthetic count of
zero errors is asserted.

## Gate evidence

- `tools/qualify_p05f_r3b_runtime.py build --bds 'C:\Program Files (x86)\Embarcadero\Studio\23.0' --review <missing review> --msbuild 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe'`
  exited **3** with `RuntimeError: BLOCKED: installation retains Keygen directory; provenance review unresolved`.
- `tools/qualify_p05a_r4.py inventory --bds 'C:\Program Files (x86)\Embarcadero\Studio\23.0'`
  exited **3** with the same Keygen/provenance blocker.
- The installation also has repack/Lite provenance metadata, Publisher
  `Lsuper`, empty License directory and `bin64\bds.exe` HashMismatch; the
  installation was not qualified or executed. See
  [toolchain verification](P05-RT1-toolchain-verification.md).

## Compiler error/fix register

| Finding | Target | Original diagnostic | Root cause | Source correction | Recompile status |
|---|---|---|---|---|---|
| None observed | All 10 DPR targets | Not available - compiler not executed | Toolchain prerequisite blocked | No RT1 source corrections made | Not attempted |

## Constraints preserved

- No unverified compiler/modified toolchain component was executed.
- No diagnostic was suppressed globally, no functionality removed, no test
  commented out, no empty implementation/dummy return introduced.
- No production safeguards, database contracts, migrations 001-015,
  authorization, queue recovery, immutable proof, duplicate prevention or
  production-disabled policy were changed.
- No migration 016 was added.

## Source gate results still valid

The source-only validators and registration checks passed before and after the
checkpoint commit (17 validators, negative controls 8/8, synthetic runtime
tests 8/8, 790 authored tests, migrations 001-015 unchanged). These are source
checks only, not compilation evidence.

## Required next step

Provide the verified official licensed Delphi 12 Win64 installation and
reviewed toolchain JSON described in
[P05-RT1 toolchain verification](P05-RT1-toolchain-verification.md), then
execute the prepared build gate. Notify the operator of every first failing
compiler diagnostic before correcting; architectural/database changes would
require separate documentation and approval.

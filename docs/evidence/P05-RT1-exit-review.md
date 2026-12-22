# P05-RT1 exit review

**P05-RT1 BLOCKED — SPECIFIC TOOLCHAIN OR BUILD REMEDIATION REQUIRED**

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05-rt1-win64-build`.
Source checkpoint: `66489448ec6df3aa93be66185674ae8599fcdaa1`
(`feat(p05f-r3): consolidate source hardening, stabilization and runtime handover`),
created as authorized from R3/R3B verification on the prior branch.

## 1. Authorized checkpoint completed

Task 1 was completed independently of compiler availability:

- Verified working tree before commit: **37 modified tracked + 16 new = 53 paths**,
  **790 authored tests (733 unit + 57 integration)**, **10 DPR targets**.
- Verified migrations 001-015 byte-identical; migration 015 SHA-256:
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
- All 17 source validators PASS, `qualify_p05a_r4.py source` PASS (10 DPR/790/67),
  negative controls **8/8 PASS**, synthetic runtime package tests **8/8 OK**,
  `test_qualify_p05a_r4.py` 6 OK, `git diff --check` clean.
- Explicitly staged only the 53 relevant paths and created local commit
  `66489448ec6df3aa93be66185674ae8599fcdaa1` with exact message
  `feat(p05f-r3): consolidate source hardening, stabilization and runtime handover`.
- Verified clean tree and created branch `codex/phase-05-rt1-win64-build` at
  that checkpoint. No push, merge or tag occurred.

## 2. Targeted toolchain verification result: BLOCKED

The intended installation `C:\Program Files (x86)\Embarcadero\Studio\23.0` is
not a verified legitimate licensed official Delphi 12 installation on current
evidence:

- `ReadMe.txt`: `Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5`; personal
  repack/Beta/RTM trial provenance.
- `Keygen` directory remains present; not opened/executed.
- Uninstall publisher `Lsuper`; no verified official edition/entitlement.
- `License` directory has 0 files; licensing secrets not read.
- `bin64\bds.exe` Authenticode **HashMismatch**
  (`4828a1fb7fddc7d5e5549dab04b6cd92a22aa0dc8962cd7dbdce03cc6fc177f8`).
- `bin\dcc64.exe` individually Valid (29.0.55362.2017, hash
  `a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03`) and
  Win64 RTL/VCL/FireDAC/DUnitX/resource compiler/MSBuild/SDK files exist, but
  existence/individual signatures do not qualify the repacked installation or
  entitlement. No compiler/IDE/toolchain component was executed.

Both qualification gates exited 3 before compiler/MSBuild launch with
`RuntimeError: BLOCKED: installation retains Keygen directory; provenance review unresolved`:
- `tools/qualify_p05a_r4.py inventory --bds 'C:\Program Files (x86)\Embarcadero\Studio\23.0'`
- `tools/qualify_p05f_r3b_runtime.py build --bds ... --review ... --msbuild ...`

Details: [P05-RT1 toolchain verification](P05-RT1-toolchain-verification.md).

## 3. Build/compiler/warning/artifact results

- Debug builds: **0 attempted / 0 succeeded / 0 failed** (blocked before preflight).
- Release builds: **0 attempted / 0 succeeded / 0 failed**.
- Total matrix: **0 / 20 successful builds**.
- Compiler errors: **not measured**; no compiler ran, so no error count can be
  claimed and no compiler-confirmed source defect was corrected in RT1.
- Warning register: **not measured**; no suppression/blanket flags applied.
- Artifacts: **none produced**; no executable size, architecture, hash, loaded
  dependency or embedded-credential check on an RT1 binary; main app and print
  agent were not launched.
- No DUnitX execution, Firebird connection, database operation, printer/spooler/
  USB access, production enablement, P05-G or P06 work occurred.
- Evidence: [build matrix](P05-RT1-build-matrix.md),
  [compiler findings](P05-RT1-compiler-findings.md),
  [warning register](P05-RT1-warning-register.md),
  [artifact inventory](P05-RT1-artifact-inventory.md).

## 4. Final source and repository verification

After adding the six RT1 evidence documents (uncommitted for review), rerun
applicable source validators/registration/negative/synthetic checks and
`git diff --check`; confirm 790 authored tests, migrations 001-015 unchanged,
no production policy/mock dependency change, and no generated binaries/DCUs/
logs staged. All RT1 source corrections: none (no compiler ran). Working tree
contains only the six new `P05-RT1-*.md` evidence documents.

## 5. Remaining blockers / operator action

**Single blocker:** verified legitimate licensed official Delphi 12 Win64
installation is unavailable. Before any RT1 compiler execution:

1. Provide a clean official licensed Delphi 12 Win64 installation with no
   Keygen/repack/Lite indicators and consistent signatures/integrity.
2. Provide independent nonsecret edition/entitlement/provenance review and
   reviewed toolchain JSON with hashes for every binary including `dcc64`,
   compiler DLLs, IDE binaries, targets/rsvars and explicit MSBuild.
3. Confirm Win64 RTL/VCL/FireDAC/DUnitX/resource compiler/SDK/library paths and
   environment initialization.
4. Authorize re-running the toolchain gate, then Debug main application and all
   remaining targets, Release clean all-target builds, warning review, artifact
   verification and final clean rebuild.

No automatic install/repair/license workaround, no system PATH change and no
unverified compiler execution occurred. Proposed RT1 blocked-review checkpoint
message (not committed): `docs(p05-rt1): record Win64 toolchain qualification blocker`.
Stop after this exit review; do not run DUnitX, launch application/agent,
connect to Firebird, access printers or enable production without separate
approval.

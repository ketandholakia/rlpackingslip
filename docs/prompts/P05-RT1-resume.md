# P05-RT1 runtime resumption prompt

Use this prompt only after the operator provides a verified legitimate licensed
Delphi 12 Win64 installation. Do not repeat toolchain discovery or execute the
currently unverified installation.

## 1. Current checkpoint identification

- Repository: `D:\github\RLpackingslip`
- Branch: `codex/phase-05-rt1-win64-build`
- R3/R3B source checkpoint base: `66489448ec6df3aa93be66185674ae8599fcdaa1`
  (`feat(p05f-r3): consolidate source hardening, stabilization and runtime handover`)
- RT1 blocker documentation checkpoint:
  `d90c26a910b81c3b0dc1787aa3fb86f82a46ecb1`
  (`docs(p05-rt1): record Win64 toolchain qualification blocker`)
- Current RT1 state: **BLOCKED - verified toolchain unavailable**; zero
  Debug/Release builds executed; zero compiler diagnostics measured; 790
  authored tests preserved (733 unit + 57 integration); all 10 DPR targets
  inventoried; migrations 001-015 byte-identical (migration 015 SHA-256
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`).
- Prior blocker evidence:
  `docs/evidence/P05-RT1-toolchain-verification.md`,
  `docs/evidence/P05-RT1-build-matrix.md`,
  `docs/evidence/P05-RT1-compiler-findings.md`,
  `docs/evidence/P05-RT1-warning-register.md`,
  `docs/evidence/P05-RT1-artifact-inventory.md`,
  `docs/evidence/P05-RT1-exit-review.md`.

## 2. Required official Delphi 12 installation prerequisites

Do not proceed with a repacked, modified, incomplete or unlicensed installation.
The operator must provide and independently review:

1. Clean official **Delphi 12 Win64** installation from official distribution
   media with an appropriate licensed edition and FireDAC/VCL/Win64/DUnitX
   entitlement.
2. Official installation provenance and edition/entitlement review references
   (nonsecret; never store license keys, passwords or activation material in
   the repository or logs).
3. No `Keygen`, repack/Lite, tampered or modified toolchain indicators; all
   executable/toolchain component Authenticode signatures and hashes must be
   consistent and independently reviewed. Resolve issues through legitimate
   official installation/repair only, never by deleting indicators, patching
   binaries or bypassing licensing/integrity checks.
4. Verified explicit installation root; never rely on a PATH-selected compiler
   or a Win32 fallback.
5. Explicit verified MSBuild path/hash and required build utilities; process-
   local environment initialization only (do not modify machine-wide PATH or
   system configuration).

## 3. Required Win64 components

Confirm the selected official installation contains and is entitled to:

- Delphi 12 `dcc64.exe` Win64 compiler and matching compiler DLLs
- Win64 RTL DCUs/source, Win64 VCL (`Vcl.Forms`), FireDAC Win64 DCUs/source
  (including `FireDAC.Comp.Client`)
- DUnitX source and XML NUnit logger source (for later authorized phases; not
  executed in RT1)
- Required Borland resource compiler and build utilities (`brcc32.exe` or the
  official resource compiler supplied with the verified installation)
- `CodeGear.Delphi.Targets`, `rsvars.bat`/environment initialization,
  `default_app.manifest`
- Compatible Windows SDK include/library paths and explicit MSBuild
- Project-local qualified x64 Firebird client reference only if required by
  build/runtime; never connect to Firebird or load a database in RT1

## 4. Nonsecret toolchain review JSON template

After running the read-only inventory against the verified root, create a
local file outside the repository (never commit credentials or license keys)
whose `sha256` map keys and values match the fresh `environment.json` binary
entries returned by the package. Template only:

```json
{
  "official_installation_reference": "NONSEcret official installer media/receipt reference",
  "licensed_edition": "Verified licensed Delphi 12 edition and entitlement summary",
  "entitlement_review_reference": "NONSEcret independent review record reference",
  "msbuild_sha256": "lowercase SHA-256 of explicit verified MSBuild.exe",
  "sha256": {
    "bin\\dcc64.exe": "lowercase SHA-256 from fresh environment.json",
    "bin\\dcc64290.dll": "lowercase SHA-256 from fresh environment.json",
    "bin\\bds.exe": "lowercase SHA-256 from fresh environment.json",
    "bin64\\bds.exe": "lowercase SHA-256 from fresh environment.json",
    "bin\\rsvars.bat": "lowercase SHA-256 from fresh environment.json",
    "bin\\CodeGear.Delphi.Targets": "lowercase SHA-256 from fresh environment.json"
  }
}
```

The review JSON is not itself license verification; independently establish
signatures, edition, entitlement, provenance and integrity. The package rejects
missing fields, hash mismatches, invalid signatures, Keygen/repack indicators
and missing dependencies. Do not bypass any gate.

## 5. Exact qualification commands

Run from repository root using project-local Python:

```powershell
# 1. Read-only inventory of the explicit verified candidate root (no build)
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05a_r4.py inventory `
  --bds '<verified official Delphi 12 root>'

# 2. Prepared all-target clean Debug/Release package gate + build
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py build `
  --bds '<verified official Delphi 12 root>' `
  --review '<absolute local reviewed toolchain.json>' `
  --msbuild '<absolute explicit verified MSBuild.exe>'

# 3. Source-only sanity (safe; no compiler/database execution)
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py source
.\.venv\Scripts\python.exe -X utf8 -B tools\qualify_p05f_r3b_runtime.py plan
```

Do not run `test`, `integration` or `combined` DUnitX modes during RT1. Those
modes remain for a separately authorized phase. If the build gate fails before
compiling, record the exact blocker and stop; do not bypass or execute an
unverified toolchain.

## 6. Debug and Release build instructions

- Create fresh isolated output directories outside the repository. Separate
  Debug EXE, Debug DCU, Release EXE, Release DCU, resource output, per-project
  logs and compiler diagnostics. Never reuse stale DCUs or select an old
  source-tree executable.
- Verify explicit Win64 target, explicit compiler path, project references,
  configuration-specific defines, and absence of Win32/unrelated dependencies.
- **Debug:** compile the main application first:
  `src/app/RadheLabels.dpr` with the verified Win64 compiler/Debug
  configuration from the qualification package properties, capturing complete
  compiler output. Then compile every remaining DPR target independently
  (migration tool, print agent, foundation unit runner, four integration
  runners, two P00 spikes). Do not stop after one blocked target; continue
  independent targets and record each result.
- **Release:** after all Debug corrections succeed, perform clean Win64 Release
  builds of all 10 targets using fresh Release output/DCU directories and no
  Debug DCU reuse.
- Verify configuration-specific behavior and record for each target: command,
  configuration, start/end timestamps/duration, exit code, compiler
  errors/warnings/hints, output path, nonzero size, SHA-256 and PE machine type
  AMD64.

## 7. Compiler error remediation procedure

For every compiler error:

1. Record the original diagnostic verbatim (project, unit, line, code/message).
2. Identify the root cause and inspect related declarations/callers.
3. Implement a minimal correct source fix preserving business behavior,
   database contracts, migrations 001-015, authorization, queue recovery,
   immutable proofs, duplicate prevention, test coverage and production-disabled
   policy. Never add migration 016 or enable production.
4. Check affected production and test references.
5. Recompile the target and continue independently for all targets.
6. Do not remove functionality, comment out/fail tests, create dummy
   implementations/returns, disable safeguards or suppress diagnostics
   globally.
7. If an architectural or database contract change is required, stop and
   document it separately for approval.

## 8. Expected 20-build matrix

All 10 DPR targets in both configurations = **20 expected builds**:

| Target | Debug | Release |
|---|---|---|
| `src/app/RadheLabels.dpr` | Required | Required |
| `src/migrate/RadheMigrate.dpr` | Required | Required |
| `src/printagent/RadhePrintAgent.dpr` | Required | Required |
| `tests/unit/RadheFoundationTests.dpr` | Required | Required |
| `tests/integration/RadheT01Integration.dpr` | Required | Required |
| `tests/integration/RadheT02Integration.dpr` | Required | Required |
| `tests/integration/RadheT03Integration.dpr` | Required | Required |
| `tests/integration/RadheT05AIntegration.dpr` | Required | Required |
| `spikes/p00/FireDACSpike.dpr` | Required | Required |
| `spikes/p00/P00Tests.dpr` | Required | Required |

Spikes are historical build targets only; never present them as production or
runtime acceptance. Report any genuinely project-inapplicable configuration
explicitly rather than hiding it.

## 9. Evidence collection instructions

- Preserve detailed build logs, compiler diagnostics, artifacts manifest and
  warning/error inventories in fresh local files outside the tracked source
  tree; do not commit generated EXEs, DCUs, logs, reports or credentials.
- Update/create RT1 evidence files with actual commands, exact compiler
  version/identity, output paths, exit codes, durations, error/warning/hint
  counts and build statistics:
  `docs/evidence/P05-RT1-toolchain-verification.md`,
  `P05-RT1-build-matrix.md`, `P05-RT1-compiler-findings.md`,
  `P05-RT1-warning-register.md`, `P05-RT1-artifact-inventory.md`,
  `P05-RT1-exit-review.md`.
- Classify warnings by safety/correctness priority (uninitialized variables,
  implicit string data loss, integer/pointer truncation, invalid conversions,
  unreachable code, unsafe casts, incorrect results, deprecated/platform APIs);
  fix meaningful application-owned warnings and separate third-party
  diagnostics. Do not manufacture zero warnings through blanket suppression.
- Verify produced artifacts without launching them: expected path, AMD64 PE,
  nonzero size, fresh build, SHA-256, required dependency inventory, no
  production mock dependency, no embedded credentials, production printing
  disabled.
- Perform a final clean rebuild of all Debug/Release targets after all
  corrections so reported results correspond to final source. Rerun source
  validators, registration checks, 790 authored test count and migration
  001-015 preservation checks; ensure `git diff --check` is clean and no
  generated artifacts/logs are staged. Leave RT1 compiler corrections
  uncommitted unless separately authorized for commit.

## 10. Existing production safety boundaries

- **Do not** run DUnitX in RT1, launch `RadheLabels.exe` or
  `RadhePrintAgent.exe`, connect to Firebird/databases, access printer/spooler/
  USB hardware, enable production issuance/printing, modify migrations
  001-015, create migration 016, introduce business features, start P05-G/P06,
  install/repair software automatically, modify system-wide PATH, or push/
  merge/tag.
- Preserve production-disabled policy, default unavailable binding, all
  authorization/recovery/immutability/duplicate-prevention safeguards, all 790
  authored tests and all 10 DPR targets.
- Stop after the RT1 exit review and await operator approval. Resume actual
  compilation only after the operator supplies a verified Delphi installation
  and the qualification gate passes.

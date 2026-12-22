# P05-RT1 artifact inventory

**NO BUILD ARTIFACTS PRODUCED - TOOLCHAIN BLOCKED**

Date: 2026-12-22. Branch `codex/phase-05-rt1-win64-build`, source checkpoint
`66489448ec6df3aa93be66185674ae8599fcdaa1`.

No compiler/MSBuild build was executed, so no Debug or Release executable,
DCU, resource or per-project build log exists from RT1. Application and print
agent were not launched; no runtime dependencies were loaded; no database,
network, spooler or printer operation occurred.

## Requested execution artifacts

| Expected artifact | Debug path under fresh evidence root | Release path under fresh evidence root | Produced? | Size | AMD64 | SHA-256 |
|---|---|---|---|---|---:|---|---|
| `RadheLabels.exe` | `%TEMP%/RL_R3B_*/Debug/RadheLabels/RadheLabels.exe` | `%TEMP%/RL_R3B_*/Release/RadheLabels/RadheLabels.exe` | **NO - blocked before build** | Not measured | Not measured | Not measured |
| `RadhePrintAgent.exe` | `%TEMP%/RL_R3B_*/Debug/RadhePrintAgent/RadhePrintAgent.exe` | `%TEMP%/RL_R3B_*/Release/RadhePrintAgent/RadhePrintAgent.exe` | **NO - blocked before build** | Not measured | Not measured | Not measured |
| `RadheMigrate.exe` | `%TEMP%/RL_R3B_*/Debug/RadheMigrate/RadheMigrate.exe` | `%TEMP%/RL_R3B_*/Release/RadheMigrate/RadheMigrate.exe` | **NO - blocked before build** | Not measured | Not measured | Not measured |
| `RadheFoundationTests.exe` | `%TEMP%/RL_R3B_*/Debug/RadheFoundationTests/RadheFoundationTests.exe` | `%TEMP%/RL_R3B_*/Release/RadheFoundationTests/RadheFoundationTests.exe` | **NO - blocked before build** | Not measured | Not measured | Not measured |
| Four integration test EXEs | `%TEMP%/RL_R3B_*/Debug/<stem>/<stem>.exe` | `%TEMP%/RL_R3B_*/Release/<stem>/<stem>.exe` | **NO - blocked before build** | Not measured | Not measured | Not measured |
| Two P00 spike EXEs | `%TEMP%/RL_R3B_*/Debug/<stem>/<stem>.exe` | `%TEMP%/RL_R3B_*/Release/<stem>/<stem>.exe` | **NO - blocked before build** | Not measured | Not measured | Not measured |

No artifacts manifest (`artifacts.json`) or compiler inventory was generated.

## Source-level artifact-safety verification (not executable verification)

- Source validators previously confirmed production composition uses
  `DefaultPrintCenterProductionPolicy` and `Default(TPrintCenterApprovedBinding)`;
  `SubmissionQualified := True` is absent from production source.
- Production source contains no test mock/fake/qualification dependency
  tokens (`MockPrintQueue`, `MockPrinterBackend`, `PrintCenterTestDoubles`,
  `FakeWindowsPrintApi`, etc.).
- No credentials, customer files, generated binaries, DCUs or logs were staged
  in Git; `git diff --check` passes.
- Project-local qualified x64 client `third_party/firebird/5.0.4.1812-x64-client/fbclient.dll`
  is a source-controlled dependency file (PE AMD64/hash pinned in prior
  evidence); it was not loaded by a Delphi process and is not proof of an RT1
  executable dependency inventory.
- Production printing remains disabled; no runtime/runtime-dependency,
  embedded-credential or executable architecture acceptance is claimed without
  actual builds.

## Required future verification

After the official licensed/verified toolchain is provided and the build gate
passes, record for each produced executable: exact fresh path, build timestamp,
exit code/log reference, nonzero size, PE AMD64 machine check, SHA-256,
compiler version/flags, and required runtime dependency inventory without
launching the application or print agent. Confirm no embedded credentials and
re-run source mock/production-policy checks against the final source tree.

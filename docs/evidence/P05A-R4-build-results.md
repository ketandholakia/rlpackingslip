# R4 build inventory and results

Zero Delphi builds executed. Eight current application/test targets have Debug and Release build plans (16 planned builds); all are blocked, not reported as failed compiler invocations. Two P00 spike DPRs are historical targets excluded from this application build plan. No generated executable, DCU, executable size, SHA-256, compiler warning/hint/error count or compiler version banner exists for R4. Compiler file metadata is recorded separately.

| Actual source project | Existing project file |
|---|---|
| spikes/p00/FireDACSpike.dpr | DPR only |
| spikes/p00/P00Tests.dpr | DPR only |
| src/app/RadheLabels.dpr | src/app/RadheLabels.dproj |
| src/migrate/RadheMigrate.dpr | src/migrate/RadheMigrate.dproj |
| src/printagent/RadhePrintAgent.dpr | src/printagent/RadhePrintAgent.dproj |
| tests/integration/RadheT01Integration.dpr | tests/integration/RadheT01Integration.dproj |
| tests/integration/RadheT02Integration.dpr | tests/integration/RadheT02Integration.dproj |
| tests/integration/RadheT03Integration.dpr | tests/integration/RadheT03Integration.dproj |
| tests/integration/RadheT05AIntegration.dpr | tests/integration/RadheT05AIntegration.dproj |
| tests/unit/RadheFoundationTests.dpr | DPR only |

There are seven DPROJ files and ten DPR files. No DFM or RC/RES reference was found in repository project sources; VCL forms are constructed in Pascal. Explicit DPR unit paths exist, DPROJ XML parses, MainSource names match existing DPRs and thirteen unit plus four integration fixture registrations are present. No separate rendering project or separate protected-queue project exists: rendering/preview unit tests are in RadheFoundationTests, and protected queue integration is RadheT05AIntegration. Main application, print agent and migration tool are distinct projects.

Existing DPROJs default Platform=Win64 and Config=Debug, with outputs under their source tree; the R4 wrapper overrides outputs into fresh per-target/per-config temporary directories. Minimal DPROJs do not define differentiated optimization/debug groups; the prepared wrapper supplies these explicitly, builds Debug then Release, forces unit rebuilds, and uses explicit vendor/unit paths. No dependency or global search path was changed. Static reference validation does not prove successful resolution of every implicit Delphi unit or binary package.

`python -X utf8 -B tools/qualify_p05a_r4.py source` exited 0, evidence `%TEMP%/RL_R4_3wh4e2fr/source.json`. Guarded build command with explicit MSBuild path exited 3, evidence `%TEMP%/RL_R4_j8vgeh3o/environment.json`; it stopped before compiler/MSBuild execution. Future exact commands are in the checklist and wrapper. Build branches are prepared source, not runtime-qualified scripts.

MSBuild properties and explicit environment setup follow the [vendor MSBuild documentation](https://docwiki.embarcadero.com/RADStudio/Athens/en/MSBuild). No use was made of an unverified IDE to generate project files.


R4 execution date: 2026-12-20. Repository D:/github/RLpackingslip, branch codex/phase-05a-protected-queue, HEAD 66de9d9500af0eb011767c051f43fa88909d608b unchanged. No compiler, MSBuild build, Delphi executable, server, printer or spooler was executed for qualification. Prior R2B/R3 native evidence remains accepted; it was not repeated or used as Delphi evidence.

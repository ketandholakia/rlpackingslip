# ADR-002: Delphi VCL architecture
Status: Proposed — approve P00; toolchain integrity/licensing verification BLOCKED as of P00-R2

## Context
User requires Delphi 12, multi-user LAN and packing-slip printing only via USB TSC.

## Decision
Delphi 12 x64, FireDAC and layered services; separate print agent.

### P00-R2 toolchain note (2026-12-17)
- All production builds require a verified genuine, officially licensed Delphi 12 Athens installation. The currently installed Studio 23.0 environment is **not accepted** for new compilation: `ReadMe` reports `Lite.v18.5`, `Keygen` directory exists, `License` directory is empty, `bin64\bds.exe` and `.bak` have Authenticode `HashMismatch`, and historical compiler banner `36.0` conflicts with metadata `29.0.55362.2017`; Studio 37.0 has only unsigned non-compiling command-line stubs and is first on PATH.
- Build scripts must explicitly select the verified installation and verify compiler version/hash; no keygen/crack/activation-bypass tools; operator/IT must install/verify genuine licensed Delphi 12 per `docs/evidence/P00-R2-toolchain-integrity-review.md` before P00 re-qualification or Phase 1 builds.
- Existing P00/R1 console spike binaries remain feasibility evidence only, not production build acceptance.

## Consequences
Native Windows printing and maintainability; gated compiler/client compatibility. Toolchain licensing/integrity remediation is an operator prerequisite (R-02 remains OPEN-BLOCKER).

## Verification
Relevant specification and phase exit tests must pass; any deviation requires superseding ADR. Toolchain verification evidence required in P00 re-qualification/P01.

# ADR-001: Central Firebird service
Status: Proposed — P00 exit approval pending; R1 x86-server/x64-client decision operator-accepted 2026-12-17

## Context
User requires Delphi 12, multi-user LAN and packing-slip printing only via USB TSC.

## Decision
Use one central Firebird 5 server with aliases, local disk, audited LAN access; no embedded/SMB database.

### P00-R1 accepted amendment (operator-accepted 2026-12-17, recorded in P00-R2)
- Retain the existing Firebird `5.0.4.1812` x86 server, existing `FirebirdServerDefaultInstance` service, TCP port 3050 and `ServerMode = Super` configuration; do not install a second service or upgrade/uninstall the existing server under the R1 decision.
- Use an isolated official Firebird `5.0.4.1812` x64 client runtime on Win64 clients/print agent (`third_party/firebird/5.0.4.1812-x64-client/` pattern, official release ZIP SHA-256 `01e844fc...` verified), configured explicitly through FireDAC `TFDPhysFBDriverLink.VendorLib`.
- Never replace `fbclient.dll` in `System32` or `SysWOW64`; preserve license/redistribution notices and file hashes (`SOURCE.md`); no server/engine binaries in the client-only runtime.
- R1 verified single-host loopback Win64 FireDAC `PASS=29 FAIL=0` with SRP256 auth and ChaCha64 wire encryption. Real two-client LAN qualification, dedicated Radhe database, least-privilege accounts/roles/protected procedures, credential rotation and firewall allowlist remain pending under operator control (see `docs/evidence/P00-R2-database-security-plan.md`, `P00-R3-LAN-qualification-plan.md`, proposed `ADR-009`).

## Consequences
Supports shared transactions and centralized data. Requires server availability, access controls and backup. Retaining the x86 server reduces environment churn but requires the isolated x64 client runtime and explicit VendorLib configuration on every Win64 host. No automatic failover.

## Verification
Relevant specification and phase exit tests must pass; any deviation requires superseding ADR. R1 evidence: `docs/evidence/P00-R1-win64-client-remediation.md`; remaining security/LAN gates documented in P00-R2 evidence.

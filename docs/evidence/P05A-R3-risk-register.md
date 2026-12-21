# R3 risk register

| Risk | Evidence and remaining work |
|---|---|
| Shared server contamination | Private hash-pinned runtime, security DB, restricted database root, loopback port and exact process ownership. Before/after shared service, port 3050 and configuration snapshots are compared; no business DB is opened. See cleanup evidence. |
| Missing module lock privileges | Two permitted-operation failures reproduced at 009; forward 010 corrects seven module-only grants. Accepted 001–009 remain unchanged. Regression and recovery evidence required for exit. |
| Role inheritance / PUBLIC | Parent-role actor mismatch, module-helper denials, durable DML denials and catalog inspection exercised through authenticated attachments. Deployment memberships must be inventoried separately. |
| Credential exposure | Random per-run credentials in memory and child environment/stdin only. Restricted temporary ACL. No passwords in CLI, SQL files, repository or logs. Private security DB deleted after server stops. Host administrators remain trusted. |
| Transport | Required Srp256 and ChaCha64 encryption measured over loopback TCPv4. Real multi-computer LAN, routing and deployment credential management remain open. |
| Migration owner | Native single-user server exclusion tested separately from Delphi. FireDAC maintenance and uncertain-commit execution remain pending verified toolchain. |
| Delphi toolchain | 67 authored P05-A tests remain unexecuted. No compiler or entitlement assumptions. |
| External output | Database authentication/fencing cannot recall already authorized printer I/O. No Windows driver, spooler, physical count or LAN acceptance is implied. |

This phase register supplements the historical P00 and R2B registers and does not alter their dated evidence.


## R4 fresh follow-up

The current toolchain audit confirmed 37.0 removal/PATH improvement but retained the identical bin64 IDE HashMismatch and repack indicators. Toolchain provenance, edition and entitlement remain a blocker; no compiler execution. R4 adds source count/report guards and prepared isolated Win64 commands. Actual FireDAC, adapter interruption/recovery, 009-to-010 upgrade, queue and earlier-phase runtime evidence remain open. See [R4 findings](P05A-R4-findings-register.md) and [exit review](P05A-R4-exit-review.md). No R3 native result is retracted or substituted for Delphi execution.


## P05-B source-only review

Accepted R3 evidence remains unchanged. A new application contract gap prevents required individual-product selection: protected issued readers omit stable product identity, while the product-aware draft reader rejects issued dispatches. See [P05-B risks](P05B-risk-register.md), [separate forward proposal](P05B-protected-read-gap-proposal.md) and [deferred runtime register](P05B-deferred-runtime-register.md). No SQL/grant/schema change or runtime qualification occurred.

# P05-A exit review

> [R1 exit review](P05A-R1-exit-review.md)
> The source-stage disposition below is historical. R1 database qualification is BLOCKED. Fresh and authentic upgrade paths require separate predecessor remediation. No checkpoint approval or subsequent phase is implied.

**P05-A SOURCE IMPLEMENTATION COMPLETE — AWAITING OPERATOR REVIEW AND DATABASE QUALIFICATION**

Planning checkpoint 66de9d9500af0eb011767c051f43fa88909d608b. Branch codex/phase-05a-protected-queue. Implementation remains unstaged and uncommitted. No push or merge.

[Implementation report](P05A-implementation-report.md) records commands, outcomes and limitations. [Baseline](P05A-baseline-gap-analysis.md), [database contract](P05A-database-contract.md), [transaction and restore plan](P05A-transaction-boundaries.md), [roles](P05A-security-grant-matrix.md) and [test matrix](P05A-test-matrix.md) form the review package.

## Working tree inventory

| Area | Paths |
|---|---|
| Root and verification | .gitattributes, backlog.csv, tools/validate_p05a.py |
| Database | database/009_protected_queue.sql |
| src/application | RL.DatabaseConnections.pas, RL.MigrationManifest.pas, RL.PrintQueue.pas |
| src/infrastructure | RL.DatabaseProfileFile.pas, RL.FireDACPrintAgentQueue.pas, RL.PackagedMigrationSource.pas |
| tests/unit | RadheFoundationTests.dpr, RL.PrintQueueTests.pas |
| tests/integration | RadheT05AIntegration.dpr, RadheT05AIntegration.dproj, RL.T05AFirebirdTests.pas, T05A-issue.sql, T05A-ready.sql, T05A-stale.sql |
| docs/evidence | P00-compatibility-matrix.md, P05A-baseline-gap-analysis.md, P05A-database-contract.md, P05A-transaction-boundaries.md, P05A-security-grant-matrix.md, P05A-test-matrix.md, P05A-implementation-report.md, P05A-exit-review.md |

## Review gates

- RL-005, RL-115 and RL-117 remain IN_PROGRESS. RL-116 stays in planning. TSPL is deferred. Phase 4 artwork, real stock and production issue restrictions remain in force.
- Confirm provisional 10,000 expanded-copy limit, 100 per label, one linked successor per prior attempt, ISSUED-only eligibility, pre-arm-only safe failure and 20-second heartbeat window. Large proofs under a single gate may affect latency. Measure before approving those values.
- Require separate authorization for verified Win64 build, FireDAC entitlement, DUnitX, native grant checks and disposable fresh, upgrade and restore rehearsal. Review case-insensitive historical UUID collisions, grant inheritance and fixture identities before applying any migration.
- Restore requires external isolation and a newly approved epoch before reconnect. Database fencing cannot recall previously authorized I/O. The supervisor isolation flag is an attestation. There is no automatic failover or uncertain replay.
- No runtime, physical, security deployment or production acceptance. No Print Center, background worker, Windows startup registration, printer backend, spooler calls, calibration, live data modification or P05-B work.

Stop for operator review. No subsequent phase or implementation commit is authorized.

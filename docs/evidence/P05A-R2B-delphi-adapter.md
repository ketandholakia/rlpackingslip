# R2B Delphi migration adapter

RL.StagedMigrations implements the version and recovery state machine behind an injected IStagedMigrationSession. IMigrationStageSource supplies supplemental SQL. The existing runner verifies all pending migration bytes and the three stage source hashes before mutation. The FireDAC maintenance adapter implements the session using its verified owner attachment, recovery evidence and backup lease. The existing generic single-transaction interface remains available for ordinary non-staged targets and its original tests.

| Boundary | Durable effect and restart |
|---|---|
| Ordinary version | SQL and its ledger row commit together. Reconnect verifies the acknowledged prefix. |
| Stage relation bootstrap | Stage schema and read grants commit together at prefix 004. Empty relation maps to PROVISIONED under maintenance. Normal startup rejects it. |
| 005 metadata | All 005 DDL and the hash-bound DDL_COMMITTED row commit together, without ledger 005. Failure rolls back metadata and marker. |
| Backfill | Verify committed metadata, update only NULL UUIDs, check UUID coverage, set COMPLETE, record ledger 005 and verify the new prefix in one transaction. Failure leaves DDL_COMMITTED and prefix 004. |
| Repeated recovery | COMPLETE requires a matching applied ledger. A current package reads and validates stage status and returns already-current without replaying backfill. |

The metadata stage row binds version 005, its promoted package hash and the fixed backfill hash. Unknown versions, extra rows, unknown states, incorrect hashes and contradictory prefixes fail. Bootstrap metadata is verified through catalog queries before it commits. Stage data can be read only after the stage relation commit, matching native Firebird visibility behavior. The one internal precommit inventory read during creation of that relation skips querying its uncommitted rows, while still verifying the full expected prefix and created schema metadata. All external startup reads validate stage state normally.

ReadFireDACMigrationInventory now validates stage status for both application and agent connections. The maintenance-only read allows incomplete state at prefix 004. Provisioned or metadata state rejects normal reads. COMPLETE without ledger 005 and an absent stage after applied 005 are rejected.

The FireDAC adapter retains the verified database GUID, UTF8 dialect 3, named database owner and single-user shutdown requirement. This supplies exclusive migration ownership at the server. It rechecks maintenance before work and before commit. Explicit READ COMMITTED NOWAIT transactions and backup evidence span the package. Read-only preflight uses explicit short transactions so disabled FireDAC auto-start cannot hide a transaction boundary. Native embedded tests exercise database transaction conflicts; actual FireDAC single-user attachment exclusion remains for authenticated/runtime qualification.

Schema and ledger verification must succeed before commit. Commit failure becomes EMigrationCommitUncertain, reported by the existing tool as exit 3. No automatic commit retry occurs. Reconnect under maintenance and inspect the stage and exact prefix before resuming. Precommit errors roll back only the current transaction and preserve previously completed versions. Missing or invalid recovery evidence still prevents migration work.

Native and Delphi sources implement matching bootstrap, metadata, backfill and replay decisions. Native tests use isql, whereas the adapter uses FireDAC metadata verification and operational maintenance checks. Source inspection cannot establish compiled or runtime equivalence. Delphi was not invoked.

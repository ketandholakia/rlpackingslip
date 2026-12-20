# R2 transaction strategy proposal

Candidate metadata migration versions commit individually with their ledger row. A failure leaves the verified completed prefix intact. Version 005 has two bounded transactions, rather than commits scattered between statements.

1. Create RL_MIGRATION_STAGE from its separately pinned provisioning source under exclusive maintenance. It has VERSION_NO as primary key, package and backfill SHA-256 fields, and a checked stage code.
2. Verify the exact 004 ledger, stage state and source hashes. Execute all 005 DDL and insert DDL_COMMITTED with the two hashes in the same transaction. Commit neither a 005 ledger row nor the data backfill yet.
3. On a new transaction, confirm the stage, source hashes and schema. Execute the repository backfill, verify legacy UUID coverage, insert ledger 005 and update the stage to COMPLETE atomically.
4. On restart, an uncommitted stage leaves no DDL or stage row. DDL_COMMITTED with prefix 004 resumes only backfill. COMPLETE with ledger 005 must verify and skip both operations. Unknown stage or hash, missing expected metadata, or a contradictory ledger requires owner recovery under maintenance.

Native testing demonstrated rollback on process termination before either commit. The initial one-transaction static PSQL, fixed EXECUTE STATEMENT WITH COMMON TRANSACTION and fixed direct DSQL attempts all failed visibility on a fresh pending chain. They are excluded from the final candidate source. No autonomous transaction is used.

The native harness implements and tests the proposed stage boundary. A production implementation must extend the Delphi migration interfaces, recovery evidence and metadata verification for interrupted stages. Its existing refusal of application tables with an empty ledger and uncertainty handling must remain intact. No automatic ledger rewriting or old-hash acceptance is proposed.

Transaction conflicts remain bounded NOWAIT failures. Roll back the contender, inspect the winning committed state through a new attachment and resolve the same operation identity. No automatic replay of a submission or migration commit with an uncertain outcome.

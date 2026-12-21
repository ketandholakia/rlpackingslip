# ADR-015 Controlled predecessor correction and migration recovery

Status accepted and activated under operator P05-A-R2B confirmation. The operator confirmed pre-release status and no production, distributed or persistent installations dependent on the old hashes. Unrelated Firebird installations remain excluded.

The paragraphs below preserve the R2 proposal and its historical governance concern. The active decision now promotes the byte-identical qualified 002, 003 and 005 sources. Original hashes remain in baseline-r2.json. baseline-active.json and RL.MigrationManifest pin the active package. Candidate files remain as historical review evidence.

The implemented Delphi source uses one transaction per ordinary version. Stage-table bootstrap and its read-only role grants commit before 005 DML can reference that relation. The empty relation is explicitly identified as PROVISIONED only under maintenance at prefix 004. Then metadata plus DDL_COMMITTED commit together. Backfill, validation, ledger 005 and COMPLETE commit atomically. Source checks and exclusive single-user ownership span every boundary. Unknown stage, binding or contradictory ledger is rejected. A commit with missing acknowledgement is never automatically retried.

Stage source hashes, prefix validation, schema verification and backup evidence are enforced by the migration adapter. App and agent connections reject incomplete stages. The native harness exercises the corresponding state and transaction contract against active files. Delphi compilation and runtime equivalence remain unexecuted. See [R2B exit review](../docs/evidence/P05A-R2B-exit-review.md).

The original 002 and 003 files fail native compilation. The 005 backfill requires committed metadata. A fresh installation cannot reach 009 with the current transaction contract. Source-only exit reports and an empty remote/tag inventory do not establish the absence of external installations.

Preserve active 001–008, the compiled manifest, R1 source and evidence. Retain proposed corrected sources in database/candidate-r2 with an explicit hash catalog in database/baseline-r2.json. Do not assign the corrected hashes to an installation with original ledger entries. A native candidate database cannot satisfy the active application manifest.

For a future approved activation, use one transaction per version with explicit maintenance isolation. Version 005 uses two defined stages. Commit its DDL and a durable DDL_COMMITTED row together. Then execute the separate fixed backfill, verify the result, insert version 005 with its bound package checksum and mark COMPLETE together. Bind both stage source hashes. Do not record 005 as applied before backfill commits. Do not expose the schema to applications between stages.

The migration adapter must validate stage identity, hashes, ledger prefix, schema and backup evidence on every restart. Unknown or contradictory stages stop execution. Completed stages must agree with the ledger. Never infer success from table existence alone. Use a separate maintenance attachment for post-disconnect reconciliation and preserve the existing uncertain-commit outcome. No automatic retries of transaction conflicts.

The candidate native harness demonstrates this strategy. Production Delphi adapter integration and compilation are pending. Native tests showed that fixed dynamic DSQL in the same transaction also fails metadata visibility, so that alternative is excluded.

If the operator confirms no persistent or distributed checksum dependencies, a reviewed activation can promote the candidate and update manifests, fixtures, parser support for the fixed DSQL backfill, recovery evidence and all callers. If any dependency exists or remains unknown, retain the old baseline and publish a separately identified corrected package. An existing target requires inventory, verified backup and an explicitly reviewed transition. Never rewrite its ledger to make it appear compatible.

Qualification evidence is in [R2 exit review](../docs/evidence/P05A-R2-exit-review.md). No activation, Git commit or deployment follows from this proposal.

## P05B-R1 forward extension

011 extends the current package using baseline-p05b-r1.json without changing any accepted 001-010 byte/checksum or historical catalog. This is an additive versioned reader/identity-guard migration, not a baseline correction or bypass. See ADR-017 and P05B-R1 migration/native evidence. Delphi runtime remains deferred.

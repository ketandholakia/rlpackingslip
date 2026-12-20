# R1 native SQL review

All original 109 blocks of [009](../../database/009_protected_queue.sql) were reviewed against 001–008. Original SHA-256 14e425d7cdb79388d65c1f3bbc032e6ee681a5f2d5bb2db3215203c9a9d11813. The original DDL compiled on the diagnostic scaffold but ordinary execution failed. [Findings](P05A-R1-findings-register.md) explain why. Corrected SHA-256 5d162a1d224728fdb542962ea051cb18651c77cfbdb14bbc30dd558ed22a59b5. CurrentMigrationManifest and packaged lookup agree. No changes to predecessor files.

| Ordinals | Review and observed behavior |
|---|---|
| 1–7 | Nullable CHAR/VARCHAR/INTEGER metadata preserves old jobs. ORIGINAL_COPY defaults to zero with a binary check. Jobs require a populated epoch, hash and approved binding for scheduling. |
| 8–10 | Unique expression indexes cover marked first copies and normalized UUID. Null legacy markers coexist. Historical case collisions abort the upgrade. The hold block uses an already committed gate column when upgrading. |
| 11–16 | Transaction-private selection has checked positive BIGINT IDs and bounded integers. Approval references context and approver. Submission references attempt, disallows identical claim and arm transaction numbers and requires consistent nullable authorization fields. Decisions reference attempt and actor. Linked replacement has a unique computed prior ID and a historical default of zero. |
| 17–19 | Observation and decision changes raise RL_IMMUTABLE. Approval permits one-way revocation only. Trigger compilation and active status checked. |
| 20–22, 42 | Removed legacy claim, proof read, finish and heartbeat grants. Verified catalog absence and four real execution denials. |
| 23–26 | Gate write serializes eligibility. Dispatch, issue context, approval and profile locks require UPDATE rights. Parameter types match UUID, reason, hashes and ID widths. Enqueue requires positive staged IDs, actor, purpose and matching frozen data. NULL prior is for originals. Explicit confirmation controls extra copies. Lookup can return NULL for an invisible or absent token. |
| 27–31 | Eligibility follows label, snapshot and profile joins. Actor, designation, heartbeat, state, generation, epoch, binding and fence checks precede writes. New claim and arm use distinct BIGINT transaction IDs. Tag length fits VARCHAR(160). |
| 32–34 | State counts derive scheduling status. Finish validates nullable receipt fields and uses 002 conditional finish. An accepted receipt needs committed arm, queue, tag and spool ID. UNKNOWN holds. Fenced readback works under hold. |
| 35–39 | Rotation uses a fresh epoch and expected generation. Cancel touches only prepared rows. Recovery requires isolation evidence. Reconciliation is single insert. Release checks unresolved and historical attempts. |
| 40–43 | Observation is separate from submission. Status pages cap at 100. Expired in-flight workers cannot renew authority. The fourth revocation precedes the replacement heartbeat grant. |
| 44–109 | Each original object, grantee, action and update-column list compared with live catalog rows. Exceptions, nested calls, function use, role surface and temporary staging grants reviewed. |
| 110–116 | Added seven procedure-only single-column UPDATE grants required by WITH LOCK. No durable role DML granted. |

## Numeric and transaction boundaries

At most 10,001 staged rows are visited during validation. Copies are 1–100. The accumulated total fails beyond 10,000 and never exceeds 10,100 before checking. No multiply or BIGINT-to-integer ID conversion is needed. BIGINT generation increment at the maximum would raise a numeric exception and roll back. There is no wraparound recovery. The INTEGER aggregate counters are bounded for new batches. Extreme legacy counts and exhausted identities were not stress-tested.

The runner splits one-line 001 commands and later marker-delimited DSQL, ignores full-line comments, removes final terminators and does not commit between pending files. Native isql used a different statement terminator to preserve PSQL bodies. Checked every new column/null flag, table, temporary relation type, procedure/trigger BLR and index before 009 commit. Rechecked ledger and metadata after connection close. No Delphi runner was executed. Metadata visibility within the original multi-migration transaction remains a blocker.

The [native harness](../../tests/integration/qualify_p05a.py) creates SQL only from repository DDL, bounded synthetic values and verified temporary paths. It never takes a database target or external spreadsheet inputs. Error cases require the expected native marker plus nonzero exit. Diagnostic success cannot produce a qualified ledger.

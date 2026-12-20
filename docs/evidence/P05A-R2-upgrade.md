# R2 candidate upgrade and data preservation

A fresh candidate 008 database was built using exact pinned repository sources without diagnostic substitutions. candidate8 GUID 8257260F-F1B8-4ACB-B5A9-8F9E4EF26526 was populated with synthetic customer, product, dispatch, items, boxes, issued snapshots, proof bytes/hashes, job, attempt, observation and agent records.

Verified native backup SHA-256 e34a97c2b443341ce12982f34589ae9fc4f6386969732806c6f33de5a39958bd. Native gbak backed up the source and restored it to a new isolated file. upgrade GUID 98836C98-BF89-4BFF-8D62-20B3C7C6DDF9 verified the exact candidate 008 ledger before applying unchanged 009 in one transaction.

The business, snapshot and bitmap sentinel comparison digest was 0c499b7f9fecb06f933832b0561b505028fc5ebe4207232c011cace442850239 before backup, after restore and after upgrade. Comparison covers the same 24 ordered evidence records documented in R1. It does not claim a byte comparison of every column. Constraints and linkage queries found no broken reference. Legacy work stayed held and ineligible until explicitly cancelled.

A separate restored failure database CC0B276D-3884-4173-A742-97BDC77E9B12 received a synthetic case-folded UUID collision. 009 rejected RL_JOB_UUID_CANON with SQLSTATE 23000 and rolled back all 009 changes. The ledger remained candidate 008 and REQUEST_HASH was absent. A further restore 1C18FECB-EBC9-4FB7-A951-9AE0798C6C95 verified the backup and sentinel again.

This is a real 008-to-009 upgrade within the proposed candidate lineage. It is not an approved conversion of an installation carrying the original checksums.

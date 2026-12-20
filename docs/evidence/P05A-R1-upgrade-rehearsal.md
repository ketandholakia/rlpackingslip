# R1 upgrade, failure and recovery

**Exact upgrade blocked.** A genuine 008 baseline could not be built. No existing customer or business database was used. See [fresh results](P05A-R1-fresh-install.md).

## Diagnostic scaffold

Only in disposable generated DSQL, cast the UTC literal for 002, receive both outputs in 003 and commit individual predecessor statements for metadata visibility. The harness marks every predecessor ledger checksum DIAGNOSTIC_ONLY. These rows cannot pass the production manifest. None of 001–008 was edited. Actual 009 blocks, including grants and ledger insertion, ran in one transaction with precommit checks and independent reconnect. The diagnostic scaffold is excluded from application packaging.

The synthetic T05A-issue fixture and a HOLD_RELEASED observation populated customer, product, dispatch, item, 23 boxes and labels, proof/hash variants, agent, gate, prepared job and attempt. A sorted SHA-256 comparison covered customer and product codes, dispatch identity and state, item, box and label identities, stored hashes, recalculated snapshot and proof hashes, job UUID and state, label linkage, attempt identity and state, observation and agent host/generation. This is a sentinel comparison, not a byte comparison of every table column.

| Database | GUID | Result |
|---|---|---|
| diagnostic8 | 9B22722A-B942-4A6F-84D0-7BBAE8B89B24 | Diagnostic prefix 8. Native backup SHA-256 e9218e471a22e3fff0a585c2ff4075e0526b19e2d294081f443ca51d76b6d608. |
| upgrade | 5D64A22F-F06D-4198-8E15-BC1094A96112 | Independent restore. Verified prefix, applied 009, verified 009 checksum and catalog. Gate held, epoch NULL. |
| failure | 9AD7D2EC-2F9A-460A-A361-6FA9B99D2384 | Independent restore with two case variants of one UUID. 036.sql exit 1, SQLSTATE 23000, RL_JOB_UUID_CANON duplicate expression. Reconnected at prefix 8 with no REQUEST_HASH column. |
| recovered | 2F738AC0-590E-4DC4-A3F4-BE8D1C1DE606 | Restored backup to another nonexistent target, verified prefix 8 and sentinel. |

In the main temporary directory, absolute paths were used for the following native commands. All four exited 0.

```text
gbak.exe -b -user R1_OWNER diagnostic8.fdb snapshot.fbk
gbak.exe -c -user R1_OWNER snapshot.fbk upgrade.fdb
gbak.exe -c -user R1_OWNER snapshot.fbk failure.fdb
gbak.exe -c -user R1_OWNER snapshot.fbk recovered.fdb
```

Comparison digest before backup, after restore, after upgrade and after recovery was 9ff8718947ab6352e2973158d56e8d5f20a1fcef27f19d5ed77e91fc40302e2b. The [read-only checks](../../tests/integration/fixtures/t05a-r1-catalog.sql) found no missing FK metadata, orphan issue membership or invalid copy links. After rotation, release failed while historical PREPARED existed. Supervisor cancellation and release succeeded. Claim of the old attempt was rejected. No historical approval or fingerprint was fabricated for upgrade.

Before a future real rehearsal, preflight uppercased UUID collisions. Keep maintenance isolation for any failure. Do not merge, relabel, delete or replay conflicting history automatically.

# R2 interruption and checksum tests

The separate command below exited 0. Work directory RLqueue_R2_n47xy6mj contains command logs and barrier transcripts. Console capture r2-interruption.txt SHA-256 d4fc57d9dc64d287b8dc3c5116fcf2aa65e7106f90c84829a55e58a1298657c3.

```powershell
python -X utf8 -B tests/integration/qualify_p05a_r2.py "$env:TEMP\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip" --interruption-only
```

interrupt5 GUID 0FCE9D02-2ED9-4103-8527-AD55D096FCB6 began with candidate 004 and committed legacy item 9901. A verified backup preceded the 005 rehearsal. Identity and READY barriers were checked before terminating either native process. Both forced processes exited 1. No shared process was terminated.

| Boundary | Reconnected state and recovery |
|---|---|
| Before 005 DDL commit | Ledger 004, no LINE_UUID column. Uncommitted DDL rolled back. |
| After DDL commit | Ledger 004, DDL_COMMITTED, one NULL legacy UUID. The durable stage was detected. |
| During backfill before commit | Ledger 004 and DDL_COMMITTED retained, UUID still NULL. Backfill and ledger changes rolled back together. |
| Resume | Backfill and ledger 005 committed, stage COMPLETE, legacy UUID length 36 and unchanged on readback. Continued through 009. |
| Recover backup | New GUID A9665E9A-7D67-42EA-A64F-A52A4D491D2C, candidate ledger 004, no LINE_UUID column. |

In-memory altered bytes for each candidate 002, 003 and 005 were rejected by the package hash check before execution. Original and candidate ledgers have distinct hashes and cannot satisfy the same manifest. The active manifest was never changed. This native checksum test is independent of the unexecuted Delphi checksum and uncertain-commit unit tests.

The harness demonstrates known interruption recovery. OS power failure, disk loss and Delphi adapter uncertainty remain separate qualification work. Resume must fail closed if the hash or schema contradicts the durable stage.

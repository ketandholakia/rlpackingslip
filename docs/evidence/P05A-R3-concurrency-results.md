# R3 authenticated concurrency

**10 passed, 0 failed, 0 skipped.** Independent authenticated TCP attachments used READ COMMITTED RECORD_VERSION NO WAIT. File/SQL barriers verified winner identity and READY before starting the contender. Ten-second synchronization/communication limits and 30-second native command limits bounded execution. Winner commits were acknowledged; final effects were read through a new owner attachment. No conflict triggered automatic replay or external I/O.

| Scenario | Persisted result |
|---|---|
| fingerprint | 1 |
| original | 1/1 |
| same_uuid | 1/1 |
| cancel_claim | CANCELLED |
| replacement | 2/2 |
| claim | SUBMITTING |
| hold_arm | 1/0 |
| reconcile_late | UNKNOWN/NO_REPRINT |
| cancel_arm | 0/1 |
| generation | 8/SUBMITTING |

Every overlapping contender returned SQLSTATE 40001. Independent rollback-only probes captured GDSCODE 335544336 and SQLCODE -913. Distinct attachment IDs and exact commands are retained in barrier transcripts. The changed-fingerprint race committed one item, and replay of the losing changed request after commit was rejected. Matching UUID replay returned the original job. Generation rotation left the old worker unable to finalize; supervisor recovery recorded UNKNOWN.

Wrong generation, invalid fencing token, expired heartbeat and late completion were also exercised by the 71 authenticated contract checks. Reconciliation and cancellation outcomes were checked in committed database state. The database tests did not call a printer or spooler.


Execution: 2026-12-20, PowerShell 7.7.1, Python 3.13.17, official hash-pinned Firebird 5.0.4.1812 x86 portable runtime. Main command `python -X utf8 -B tests/integration/qualify_p05a_r3.py <pinned-ref.zip>` exited 0. Archive path used: `%TEMP%/rl-r1-f51de7064c09489c80a5c8f56e3d0248/ref.zip`. Main console `%TEMP%/r3-active-final.txt`, SHA-256 `e3a37687014f811a5ae040ac327799dd4dc44dc5e8210ac4f114da78fc687b37`. Private root `C:\Users\ketan\AppData\Local\Temp\RLqueue_R3_fe3cs_ov` retains sanitized numbered SQL, native command output and run.log under db, plus isolation-before.json, isolation.json and cleanup.json. Passwords were never written to these files.

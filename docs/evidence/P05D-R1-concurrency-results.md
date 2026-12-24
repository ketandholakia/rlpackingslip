# P05-D-R1 concurrency and race results

Date: 2026-12-21. Isolated Firebird 5.0.4 authenticated loopback, disposable
databases only. Each race used two independent authenticated ISQL attachments
with a file barrier and read-committed/record-version/no-wait transactions
(`tests/integration/qualify_p05d_r1.py`).

| Race database | Winner SQL | Loser SQL | Attachment IDs | Loser SQLSTATE | Persisted final state | Outcome |
|---|---|---|---|---|---|---|
| `cancelrace13` | Supervisor `RL_PRINT_CANCEL(98000,E,'race stop')` (uncommitted) | Agent `RL_PRINT_CLAIM_V2(98001,7,E)` | winner `121`, loser `124` | `40001` lock/update conflict | Attempt `CANCELLED`, zero `RL_SUBMISSION` rows (`CANCELLED/0`) | `cancellation_race_blocks_claim` PASS |
| `concurrentclaim13` | Agent `RL_PRINT_CLAIM_V2(98001,7,E)` (uncommitted) | Agent `RL_PRINT_CLAIM_V2(98001,7,E)` | winner `121`, loser `124` | `40001` lock/update conflict | Attempt `SUBMITTING`, one `RL_SUBMISSION`, one `RL_ATTEMPT_FENCE` (`SUBMITTING/1/1`) | `concurrent_atomic_claiming_single_winner` PASS |

Only one claim/attempt transition wins; loser receives a lock/conflict error
and performs no mutation; winner commits after observing the loser failure.
No contention outcome is represented as physical print acceptance. Broader
P05-B-R2/P05-C concurrency suites remain historical native evidence (168 and
28 outcomes) on their recorded baselines; this table records the new 013 race
outcomes only.

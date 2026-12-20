# R1 concurrency results

Nine overlapping diagnostic races completed on races.fdb, GUID 7801E179-909F-4D2C-884B-CF0E668F279E. Native embedded Firebird 5 Classic, separate isql processes, explicit READ COMMITTED RECORD_VERSION NO WAIT. The [barrier implementation](../../tests/integration/qualify_p05a.py) checks identity, runs the winning DSQL, waits for READY and a closed output file, then starts the contender while the winner remains uncommitted. A third rollback-only PSQL probe repeats the contender under the same barrier to recover GDSCODE and SQLCODE. Winner commits only after both probes. A new attachment reads committed results.

Every contender exited 1 with SQLSTATE 40001, deadlock/update conflict. Every numeric probe returned **335544336, SQLCODE -913**. Winner and probe processes exited 0. Ten-second identity, readiness and commit bounds and 30-second command limits. No timeout in the reported run. Row counts below are committed effects checked by query or conditional procedure guards. No claim of client API RecordsAffected for a stored procedure.

| Race | Winner / contender attachment | Conflict in | Committed effect |
|---|---|---|---|
| Different UUID, same issued label | 9 / 10 | RL_PRINT_GATE | 1 job, 1 attempt. |
| Same UUID and input | 13 / 14 | RL_REQUIRE_ACTOR | 1 job, 1 attempt. Fresh replay returned winner ID. |
| Cancel against claim | 21 / 22 | RL_REQUIRE_AGENT | 1 CANCELLED, zero claims for that copy. |
| Two supervisor replacements | 25 / 26 | RL_REQUIRE_ACTOR | 2 total jobs and attempts including the original. Exactly 1 successor. |
| Two claims | 29 / 30 | RL_REQUIRE_ACTOR | 1 SUBMITTING, one returned fence. |
| Hold against arm | 33 / 34 | RL_REQUIRE_AGENT | Hold 1, arm count 0. A new attempt to arm while held was denied. |
| Reconcile against late finish | 39 / 40 | RL_REQUIRE_AGENT | 1 NO_REPRINT decision, original UNKNOWN unchanged. |
| Cancel remaining against arm | 47 / 48 | RL_REQUIRE_AGENT | 1 prepared sibling cancelled, arm count 0 at readback. Active claim survived and could subsequently arm. |
| Generation rotation against authorized finish | 53 / 54 | RL_REQUIRE_AGENT | Generation 8, one SUBMITTING retained. Old callback denied after commit. Isolated recovery then set UNKNOWN. |

The same-principal races can serialize on APP_USER before reaching a unique index. These tests demonstrate one committed winner through the protected path. They do not independently force every possible index interleaving or qualify LAN transport.

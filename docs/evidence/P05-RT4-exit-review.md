# P05-RT4 agent recovery and Print Center Esc exit review

**UNIT AND PRIVATE-SERVER OUTAGE/HOLD QUALIFIED - READY FOR OPERATOR REVIEW**

Date: 2026-12-23. Branch: `codex/phase-05-rt4-agent-recovery-esc`. Baseline:
`d3bb6c0` (RT3; 733 unit and 57 integration tests recorded as passing).
Decision record: [ADR-026](../../adr/ADR-026-agent-reconnect-and-hold-recovery.md).

## Defects and corrections

| ID | Defect | Correction |
|---|---|---|
| RT4-F01 | The worker ended permanently after losing the database. | Reconnects with increasing delays and repeats full startup verification. |
| RT4-F02 | A paused agent never noticed a released hold and stopped heartbeating. | Keeps heartbeating, re-reads the queue and resumes only when it is clean. |
| RT4-F03 | A hold placed while running arrives as `qekConflict` and stopped the agent for recovery. | Inspects the queue before classifying the conflict; tolerates at most five in a row. |
| RT4-F04 | Esc closed Print Center once the active operation finished. | Esc discards the result of a search, load, preview or queue read and keeps the form open. Other operations report that they cannot be cancelled and always show their outcome. |
| RT4-F05 | `TPrintCenterForm` could not be constructed: "Fixed row count must be less than row count". Found by the new form tests; present in the baseline. | The four grids start with two rows, the minimum the refresh code already uses. |
| RT4-F06 | FireDAC's Firebird `Commit` returns normally when the server has gone, so the agent took a lost commit as saved. A label could reach the printer although its authorisation was never stored. | A shared `CommitAndVerify` checks the session after each write commit; the queue adapter reports an unknown commit if it is dead. |
| RT4-F07 | After a lost connection FireDAC silently reopened it inside the same adapter, skipping identity and startup checks. | A lost session is refused; only a verified reconnect can continue. |
| RT4-F08 | An unknown heartbeat commit stopped the agent for review. | Treated as an outage, because a heartbeat never changes an attempt. Reconnecting still repeats the recovery inspection. |
| RT4-F09 | The same FireDAC behaviour made print requests, dispatch drafts, masters and migrations report a lost save as saved. | All four use `CommitAndVerify` and report their existing "outcome unknown" result, which the screens and services already handle. |

Esc does not abort a database call already running. It discards the result when
the call returns, so controls stay disabled until then.

## Tests

- Added 14 agent tests (`RL.PrintAgentReconnectTests`) and 5 tests that drive the
  real, unshown form (`RL.PrintCenterFormTests`). Inventory: 752 unit + 57
  integration = 809.
- `ClaimRejectedHeldPauses` now sets its fake inspection to held. It previously
  relied on a paused agent never looking again, which was defect RT4-F02.

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit, Win64 Debug | 752/752, exit 0 | `4ba3baec9415b9aad3abcd0a64b71f48308f96136e707ece3fb213bc0636281f` |
| Unit, Win64 Release | 752/752, exit 0 | `4176275e68b47869988b858cccc4fc6e9090a593f304773bfd93ed684c10bcab` |
| Old source with the new tests, Debug (F05 fix kept so the form opens) | 735/750; 15 of the first 17 new tests fail as intended | `e9509a219c2bc06c3dd6c581c241428f500881c0d3010b6334dc8269e765f4f4` |
| `3e1181a` source with the two RT4-F08 tests, Debug | 750/752; both fail as intended | `537f728a18d98a82eea073f7a3bc28efc868c02964987eb27788e3ad15043680` |

The two new tests that also pass on the old source guard existing behaviour:
review after a conflicted claim, and closing the form during active work.

- `RadheLabels`, `RadhePrintAgent` and `RadheMigrate`: Debug and Release builds succeeded, AMD64,
  with 0 errors, warnings and hints.
- All 20 `tools/validate_*.py` and `tools/test_*.py` scripts exit 0. `validate_p05b_r1.py`
  now rejects any raw `Connection.Commit` outside `CommitAndVerify`.
- Commands: `rt1_build.py <root> --config <Debug|Release> --only <target>`, then
  `RadheFoundationTests.exe <new-report.xml>`. Raw reports stay outside Git in a
  temporary folder.

## Real Firebird outage and hold test

The production `TPrintAgentRuntime` and FireDAC queue adapter ran against private,
temporary Firebird 5.0.4 servers (loopback ports 43050-43059, migrations 001-015,
synthetic data) with a fake printer. An outage was made by killing the private
server process and starting it again on the same port. This is a separate probe,
not part of the 809 DUnitX tests.

| Situation | Observed in Debug and Release |
|---|---|
| Queue held at startup | Pauses, keeps heartbeating in the database; after release, prints the waiting job once. |
| Queue held while running | Pauses for over 4 s without stopping for recovery; resumes after release. |
| 23 s outage | Six failed connection attempts, then reconnects by itself and prints a new job once. |
| Eight server kills in a row | Recovers every time, then prints a new job once. |
| Outage while held | Returns to paused, then resumes after release. |
| Stop during an outage | Stops with no timeout and frees the host lock. |
| Start during an outage | Connects by itself when the server returns. |
| Server killed while a heartbeat is being saved, running and reconnecting | Reported as not saved; keeps retrying, then prints a new job once. |
| Server killed while a print authorisation is being saved | Nothing is printed. The agent stops at RECOVERY_REQUIRED and the attempt stays SUBMITTING, not armed. |
| Server killed during a submission | Stops at RECOVERY_REQUIRED; label sent once, attempt stays SUBMITTING. A restarted agent also refuses to resend it. |

| Run | Checks | `result.json` SHA-256 |
|---|---|---|
| Debug, group A | 9/9 | `201692373b3d61fa515e94d272ca05c195f9f505a8a06b014403e991181edfcf` |
| Debug, group B | 16/16 | `4f085babb85284e04cac44d2db8088b229e776a4d06b7a70c198a33fbeb0c68e` |
| Debug, group C | 4/4 | `23ea7c1cb37773c53f409c681763794f8446fad0ddd8a14bd917dc63fec7f54a` |
| Debug, group D | 4/4 | `7d91003a4a38b54ffb24965eba573b19a7c7b7c0371b3f90b60ed9693197cf3f` |
| Release, group A | 9/9 | `12c6b00d6e8967871d6dd0600cd5e131925a85c841d187aad7107bcd16e3237b` |
| Release, group B | 16/16 | `bca64873dcbe46ff6f80840cb9d94bb62677f5dd563f68862a1264e08125c1f7` |
| Release, group C | 4/4 | `d7fcbe28b3724f14ab6018d701d3230af2b8997f9679f9747f770161e9c62e69` |
| Release, group D | 4/4 | `1463a117d8420e76c10d252d5cc7f711b3a7b4a0fc5a391a8bcb5b90a0c9693c` |
| Old agent (`3e1181a`), heartbeat commit | 0/1, fails as intended | `bfd28bc4f7b95cd9194e00bcdfcedffdffcfc4290f0ead37fdb188604c458e36` |
| Old agent (`3e1181a`), authorisation commit | 2/4, fails as intended | `5d7b2beb0eb1502cca664d62d2f8a3894a33cf120dff7b561619f6e4d06c6077` |

- Command: `run.py <Debug|Release> <new-output-folder> <A|B|C|D>`. The probe, driver
  and logs stay outside Git in a temporary folder.
- An earlier run reported 20/22 in each build. Both misses were a driver error: it
  read the port number in the `isql` banner as an attempt. The agent did not
  change between runs.
- Groups C and D freeze the chosen commit with triggers added only to the private
  database, then kill the server. The old agent logged the lost heartbeat as
  published, and called the printer once while the database showed NOT_ARMED.
- The Windows host lock was used only in Debug group B; the other groups used a
  fake lock so they could run at the same time.
- After each run the private server was stopped, its credentials and databases
  were removed, and the shared Firebird snapshot was unchanged.

## Lost saves outside the agent

The production repositories and the real `RadheMigrate` program ran against
private servers. A trigger in the private database froze the commit, then the
server was killed and restarted.

| Save | Fixed code | Old code (`3e1181a`) |
|---|---|---|
| Customer, dispatch draft, print request | Reported as unknown; no row in the database | Reported as saved; no row in the database |
| Migration 14 to 15 | "Migration commit is uncertain", exit 3; still at 14 | "Migrations committed", exit 0; still at 14 |

Each operation then succeeded when run again normally.

| Run | Checks | `result.json` SHA-256 |
|---|---|---|
| Debug saves | 9/9 | `89671aef72b210e770fba700be88f635edd8e6a5ca475944df87099add245dea` |
| Debug migration | 3/3 | `91ac59c7a0bd587fc0de80bc17321139cd5127976d3a9209249c887944285aff` |
| Release saves | 9/9 | `93512330e7d041a6ad907f6156e9dd76ac5c95ca95c1c05d9c27016415bbe938` |
| Release migration | 3/3 | `a7dd89d91eb036c1957fbc4ee1a86204023ad0b07df24376ad0fcd43c8386f22` |
| Old saves (`3e1181a`) | 6/9, fails as intended | `b1953103912595c8279028809268eb7600b172ee1ed37207fd449e2e19034976` |
| Old migration (`3e1181a`) | 2/3, fails as intended | `e28c23e59d8e4bbf394142c3c42111f5b1aa6c3f647e61efbb3abbf73194fccf` |

Issue, corrections, workflow changes, addresses, products, cancellation and
reconciliation use the same commit code but were not tested one by one.

## Integration tests

All 57 were rerun on private servers because they link the changed units.

| Suite | Debug | Release | Debug report SHA-256 | Release report SHA-256 |
|---|---|---|---|---|
| T01 | 6/6 | 6/6 | `3fe2a01cfd3bb041040b306b8458181d5595ad59528f81e139182e0383aff720` | `524ea5f54f23793171e586ffb7c8ccd0cfd31adbf75aa57e738b0d546b16cf4d` |
| T02 | 6/6 | 6/6 | `e83e3d96ca3537cddf482ffce62a8d27b181daf738629ad97519d5d90bfeebbd` | `ebbf80a43ec2152a4c3cc0a53e8647de6b5c11930ca362b35eb57c097411a74c` |
| T03 | 9/9 | 9/9 | `53ef3def3f1a9ba6cdc9e7ad5b3e2c1e9ec772db8851bde3e23750613bce15a2` | `895721fc3dccbd6ed880ab3cc165d5598c8fe180addb90a5d411ffde4fc0bbb8` |
| T05A | 36/36 | 36/36 | `34be26eb8ad29e81e0bec229d3d7c6b8b55ce5137195f265c7c7e921821ff36e` | `208a013b36aca804b189827b36f52a69ec6ab1de859ea01afeb95ffa2319b31e` |

## Not run

- The visible application, LAN, printer and spooler.

Migrations 001-015 are unchanged and production printing stays disabled. The
shipped `--agent` mode still has no printer backend and never starts the worker,
so the agent corrections take effect only when that is separately approved.

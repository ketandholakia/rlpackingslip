# P05-RT4 agent recovery and Print Center Esc exit review

**UNIT QUALIFIED - READY FOR OPERATOR REVIEW (UNCOMMITTED)**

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

Esc does not abort a database call already running. It discards the result when
the call returns, so controls stay disabled until then.

## Tests

- Added 12 agent tests (`RL.PrintAgentReconnectTests`) and 5 tests that drive the
  real, unshown form (`RL.PrintCenterFormTests`). Inventory: 750 unit + 57
  integration = 807.
- `ClaimRejectedHeldPauses` now sets its fake inspection to held. It previously
  relied on a paused agent never looking again, which was defect RT4-F02.

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit, Win64 Debug | 750/750, exit 0 | `\5646ca2aa6cab6813f60591eda193b6e0c907ae4f44f375d9414a1feaedd2ec` |
| Unit, Win64 Release | 750/750, exit 0 | `\5d7c3405b22a6b0b5f2eb8193b7b00ceec7942ea83ec4f0ec461a62076712ff` |
| Old source with the new tests, Debug (F05 fix kept so the form opens) | 735/750; 15 of 17 new tests fail as intended | `\e9509a219c2bc06c3dd6c581c241428f500881c0d3010b6334dc8269e765f4f` |

The two new tests that also pass on the old source guard existing behaviour:
review after a conflicted claim, and closing the form during active work.

- `RadheLabels` and `RadhePrintAgent`: Debug and Release builds succeeded, AMD64,
  with 0 errors, warnings and hints.
- All 20 `tools/validate_*.py` and `tools/test_*.py` scripts exit 0.
- Commands: `rt1_build.py <root> --config <Debug|Release> --only <target>`, then
  `RadheFoundationTests.exe <new-report.xml>`. Raw reports stay outside Git in a
  temporary folder.

## Not run

- The 57 integration tests. They do not link the changed units, but reconnection
  has not been exercised against a real Firebird outage or hold.
- The visible application, LAN, printer and spooler.

Migrations 001-015 are unchanged and production printing stays disabled. The
shipped `--agent` mode still has no printer backend and never starts the worker,
so the agent corrections take effect only when that is separately approved.

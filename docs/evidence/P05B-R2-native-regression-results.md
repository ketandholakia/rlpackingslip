# P05B-R2 native qualification results

Date: 2026-12-21. Branch: `codex/phase-05b-print-request-services`.
Scope: isolated disposable Firebird 5.0.4 database contract 001-012, including
forward 012. Machine-readable details: [native-results.json](P05B-R2-native-results.json).
No Delphi compilation/DUnitX/FireDAC/physical printer/spooler/shared Firebird/production DB.

## Exact final command

```powershell
python -X utf8 -B tests/integration/qualify_p05b_r2.py "$env:TEMP\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip" *> "$env:TEMP\p05b-r2-native-final.txt"
```

Exit 0. Final capture SHA-256:
`a67a8dc6e6454774da9d540f732dd3cb6d425bb64948fa47b5205267ee9658ff`.

Archive SHA-256 `e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a`
(verified official Firebird 5.0.4 ZIP, same pinned R3 infrastructure). Private
root `%TEMP%/RLqueue_R3_twmgcs67`; PID 21324; loopback `127.0.0.1:64090`;
nine authenticated principals via Srp256/ChaCha64 encrypted TCPv4 on loopback.
Fresh `{874DB2BF-2392-4B37-ABAA-655B6FF5C9CA}`, upgrade
`{63454007-FE27-4B6B-90E1-5A44F99BC8CB}`, races
`{B23AC7BC-0BD0-4407-ADA7-5FC3D7862C36}`; backup SHA-256
`c1d6860c2508f11e81267f4ee886d9c2625acb1ab470eff9d8f950c962fd32e6`;
Q1 reference `aff14a2894528c56e60bd12a3355ca063f1d66805c0a17a80925a396d46b15fb`.

## Existing regression outcomes — 134 PASS / 0 FAIL / 0 SKIPPED

Re-executed against active 001-012 (fresh install and restored 011-to-012 upgrade):

- Reader/migration checks: **54**. Includes exact fresh 001-012, upgrade 011-012,
  ledger checksum, rollback/failure rollback, snapshot/queue preservation,
  checksum tamper rejection, catalog/proof/identity/immutability/lifecycle/role
  checks, Q1 UTF8 vector, and backup recovery to 011.
- Existing affected queue contracts: **71** (`CONTRACT 71`).
- Existing affected concurrency overlaps: **9** (`RACE` lines with real
  independent attachments, 335544336/-913/SQLSTATE 40001).
- Earlier R1 evidence `docs/evidence/P05B-R1-native-results.json` is preserved
  as historical; not double-counted.

## New R2 outcomes — 34 PASS / 0 FAIL / 0 SKIPPED

Migration 012 and defect evidence (5 checks):

- `baseline_011_stale_enqueue_succeeds` — confirmed pre-012 defect on disposable
  011 DB (stale enqueue committed job).
- `upgrade_011_012_preserves_validate_grants` — exact module grant set unchanged.
- `upgrade_011_012_ledger_012` — ledger reaches 12.
- `upgrade_011_012_preserves_old_job` — existing job remains PREPARED.
- `upgrade_011_012_blocks_stale_enqueue` — same DB after 012 rejects new stale
  enqueue `RL_CONFLICT`, no item row.

Supersession/lifecycle outcomes (29 checks incl. 6 controlled overlaps):

- Scenario A: enqueue commits before supersession; job PREPARED; catalog all 23
  labels `PRINT_ELIGIBLE 0` (2).
- Scenario B: supersession before enqueue -> `RL_CONFLICT`, no job (1).
- Scenario C: 2 real overlaps + 4 checks: issue-first loser enqueue
  `335544336/-913/40001` no job/retry conflict; enqueue-first issue conflict,
  job committed, late supersession preserves `1/PREPARED`.
- Scenario D: 2 real overlaps + 3 checks through authenticated supervisor path:
  `CANCELLED/0`; enqueue-first `ISSUED/1` then cancel -> `CANCELLED/PREPARED`.
- Scenario E: 2 real overlaps + 3 checks: `CLOSED/0`; enqueue-first `ISSUED/1`
  then close -> `CLOSED/PREPARED`.
- Scenario F: 4 checks: actual `RL_CREATE_DISPATCH_CORRECTION` draft keeps old
  eligibility and stale enqueue allowed; successor issuance marks old
  `PRINT_ELIGIBLE 0`; stale prepared enqueue rejected `RL_CONFLICT`, no job.
- Scenario G: 3 checks: pending job preserved, claim after supersession
  `RL_CONFLICT` leaving attempt PREPARED, supervisor cancel -> CANCELLED.
- Scenario H: 3 checks: armed `SUBMITTING/1` survives supersession and finishes
  SUBMITTED (no recall); supersession before ARM rejects `RL_CONFLICT` and
  leaves `SUBMITTING/0`.

New overlap error detail: C1/C2/D1/E1 losers gave `335544336/-913/SQLSTATE 40001`;
D2/E2 cancel/close after enqueue lock returned conservative user-exception
`335544517/-836/HY000` (RL_CONFLICT), with winner enqueue committing job; both
directions verified persisted business state via independent attachments.

## Isolation/cleanup and limitation

Harness verified shared Firebird services/port 3050/config snapshot unchanged,
private listener only 127.0.0.1:non-3050, disposable accounts only, stopped
private server, removed all generated `.fdb/.fbk`/security files, and cleared
passwords. Final line: `CLEANUP server stopped; private databases/security
removed; shared snapshot unchanged`.

Superseding issuance fixtures use the same dispatch row lock + `ISSUE_OPERATION`
state update shape as 006 because production issue entry points remain
ungranted; scenario F uses the actual protected correction procedure. This is
native SQL evidence only, not Delphi or physical printer acceptance.

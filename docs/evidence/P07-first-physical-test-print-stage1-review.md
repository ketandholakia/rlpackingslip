# Phase 7 Stage 1 review: guarded first physical test print seam

**STAGE 1 REVIEW FIXES COMPLETE - AWAITING OPERATOR APPROVAL - NO PHYSICAL PRINTING TESTED**

Date: 2026-12-25. Branch: `codex/phase-07-first-physical-test-print` from
`main` at `89932ee`. Scope: Stage 1 plus the operator-requested Stage 1 review
fixes only. No commit or push was made. No migration or new database grant was
added; schema version remains 18.

Backlog: RL-129 (updated in `backlog.csv`). Decision record:
`adr/ADR-030-guarded-physical-test-printing.md`.

## What was built

A default-off, explicitly selected test-printing seam with a strict local
session file, a durable local label-send ledger plus fixed per-computer record,
exact-request Print Center label reservations, agent refusal before a job is
opened or claimed, hardened ledger I/O handling, and a clear `TEST PRINTING`
notice in Print Center. Normal application and agent starts are unchanged and
remain fail-closed with printing off.

### Session file and validation

The session is an exact ten-field JSON file on a local fixed drive:

```json
{
  "version": 1,
  "databaseGuid": "{10000000-0000-4000-8000-0000000000AA}",
  "host": "print-host-01",
  "queue": "MOCK",
  "profileId": 1,
  "profileRevision": 1,
  "bindingHash": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb",
  "issuedUtc": "2026-12-25T10:00:00Z",
  "expiresUtc": "2026-12-25T11:00:00Z",
  "maxLabels": 1
}
```

The example values above are made up for tests and documentation. Real values
were not requested or used.

- Missing or unexpected fields, malformed JSON, invalid GUID/timestamp/binding
  values, unknown versions, expiry windows longer than four hours, expired or
  not-yet-valid sessions, and label maxima other than 1 (first test) or 3
  (second test) all refuse printing.
- The trial database GUID `{CDE88CD4-6262-46FF-A57B-793CEBCEE119}` and alias
  `RL_TRIAL` are refused.
- The agent checks the session's database GUID against its configured profile
  GUID, and its host/profile against the configured host/profile. The claimed
  queue, profile/revision and binding are checked again before authorization
  and before the backend is invoked. Print Center checks the session database
  GUID and its exact queue/profile/binding against the selected approved
  binding.
- The raw session-file SHA-256 is stored in the ledger and fixed record. A later
  change to any session byte refuses printing.

### Fixed per-computer record, session ledger and earlier-session scan

- `--prepare-test-session <session.json>` creates the session-side
  `<session>.ledger.json` and a fixed per-computer record under
  `%ProgramData%\RadheLabels\PhysicalTest\Records\` (outside Git), keyed by the
  raw session-file SHA-256, not by the session filename or folder. The record
  directory is injectable for tests through `TPhysicalTestGuard.Create` and
  `InitializePhysicalTestLedger`.
- The same session content can be prepared only once on that computer
  regardless of filename or folder: copying the session file to another path
  cannot reset or re-prepare it. Re-preparing the same session refuses; there
  is no reset command.
- Every guard operation requires both the session ledger and the fixed record to
  exist, pass their SHA-256 integrity checks, and agree on all fields,
  including session identity, counts and reservations. Missing, corrupted,
  changed, mismatched or disagreeing files refuse (`TEST_LEDGER_MISSING`,
  `TEST_RECORD_MISSING`, `TEST_LEDGER_INVALID`, `TEST_RECORD_INVALID`,
  `TEST_SESSION_CHANGED`, `TEST_RECORD_MISMATCH`).
- Both files are written through temporary files with `FlushFileBuffers` and
  atomic `MoveFileEx(... MOVEFILE_REPLACE_EXISTING or
  MOVEFILE_WRITE_THROUGH)`, under a share-locked per-session lock file.
- Preparing or starting a session scans all fixed records for the same database
  GUID and binding hash. An unresolved result in any earlier session for that
  database and binding refuses preparing or starting a new session
  (`TEST_PRIOR_UNRESOLVED`). This prevents accidental reset/continuation; ADR-030
  explicitly records that this protects against accidents, not against a
  deliberate administrator with filesystem access.

### Exact-request label reservations and agent pre-claim enforcement

- During Print Center submission, before `TPrintRequestService.SubmitPending`
  calls the database enqueue, the gate durably reserves the request's exact
  expanded labels (label ID and copy number) together with the exact request
  UUID, request fingerprint, dispatch ID/revision, profile/revision and binding
  hash.
- Reserved labels (sent labels plus all unsent reserved labels) never exceed
  `maxLabels`. Controller pre-checks and the service/gate re-check under lock
  refuse any request that would exceed the limit before it reaches the database.
- After the database enqueue returns a receipt, its positive `JOB_ID` and
  matching fingerprint bind the reservation to that exact database job. A clear
  deterministic rejection, an unclear submission/commit outcome or a failed
  binding leaves the reservation in place; an unclear submission keeps its
  reservation and cannot be reused to exceed the limit.
- All Print Center submission paths funnel through `SubmitPending`
  (`SubmitSelected`, `SubmitPrepared`, and prepared linked replacements from
  `PrepareReplacement`). `Check pending`/`RecoverPending` and supervisor
  resolution read back and bind a verified receipt to the same request without
  enqueueing again or releasing the reservation.
- Before claiming a candidate, the agent inspects the existing protected
  `RL_PRINT_ATTEMPT_STATE` observation (already defined and granted to
  `RL_AGENT` by migration 013) for the candidate job, label, copy, dispatch,
  profile and queue identity. Only a candidate belonging to a bound reservation
  for this session's exact request labels/target is allowed. Any other waiting
  label, including a leftover `PREPARED` label from an earlier session, is
  refused before `RL_PRINT_CLAIM_V2` is called and left unchanged
  (`PREPARED`, not claimed, not `FAILED_SAFE`, not cancelled).
- The exact binding is checked again after claim and in `BeginSend`. No new
  database procedure, column, grant or migration is required. The existing
  protected attempt-state contract does not expose `REQUEST_UUID` to the agent;
  the exact-request tie uses the enqueue/lookup receipt's verified `JOB_ID` and
  the request's exact label/copy/profile/queue identity, with the request
  UUID/fingerprint stored locally in the reservation record.

### Write-ahead accounting, I/O hardening and no retry after unclear results

- `TPrintAgentRuntime.Start` and `TPrintAttemptProcessor.ProcessNext` consult
  the gate before opening the queue or calling `NextAttempt`. Expired sessions,
  missing/corrupt/changed/disagreeing ledgers or fixed records, reached label
  limits, missing reservations, unresolved prior sends and configuration
  mismatches refuse before the job is opened.
- Just before backend `Submit`, after authorization, the gate durably consumes
  one label slot, marks that reserved label copy sent and marks the send
  unresolved. The unresolved mark is cleared only after the terminal
  `qasSubmitted` queue result commits.
- All ledger/record file, locking, JSON and serialization errors are converted
  to `EPhysicalTestRefused`.
- If `BeginSend` fails, zero backend calls are made, the queue attempt is
  recorded `UNKNOWN`, no retry is performed, and the guard refuses further work.
  If `ConfirmAccepted` or `ConfirmUnknown` fails, the exception is caught
  without changing the already committed queue result (`SUBMITTED` or
  `UNKNOWN`); the local record remains conservatively unresolved.
- Any post-authorization rejection, timeout, unknown receipt, exception,
  interrupted checkpoint, failed ledger confirmation or failed confirm leaves
  the ledger unresolved; later iterations and a restarted agent refuse before
  opening another job. There is no automatic retry.

### Print Center notice and entry points

- Normal `RadheLabels --print-center` keeps `DefaultPrintCenterProductionPolicy`
  (all false) and no test gate; the `TEST PRINTING` panel stays hidden.
- Explicit `RadheLabels --test-print-center <profile.ini> <session.json>` composes
  the guard, requires the exact session database GUID, selects only the
  session binding, passes the guard into the request service for reservations,
  and shows a bold `TEST PRINTING` banner in Print Center.
- Normal `RadhePrintAgent --agent` still supplies nil backend and reports
  `BackendUnavailable`.
- Explicit `RadhePrintAgent --test-agent <agent.ini> <session.json>` validates
  configuration and session/ledger/fixed-record composition via the guard.
  Stage 1 passes nil backend, so a valid session reports the existing
  `BackendUnavailable` outcome with a clear message that real printer details
  and a separately approved test backend are still required. No printer,
  driver or Windows print queue is accessed.

### Label setup `"qualified": true` caveat

`RL.LabelSetup.pas` writes `"qualified": true` unconditionally into label
setup JSON and `RL.LabelSetupTests.pas` asserts that output. This is stored
approval data, **not proof that this or any printer was tested**. Stage 1 does
not use that field as physical-test evidence and does not change it. Later
handling should keep label-setup content separate from independent physical
test evidence: record the test-session identity, attempt/queue state, actual
printed output inspection, measured fiducial error against the **0.5 mm**
tolerance and operator approval, and require that evidence before treating a
production binding as physically accepted. Any later schema change must follow
the project migration rules; no migration is included here.

### Test tolerance

The physical acceptance tolerance is **0.5 mm absolute** fiducial error with no
clipping, as proposed in the earlier hardware plans. Stage 1 records and tests
the constant `PhysicalTestToleranceMm = 0.5`; it does not measure any physical
label.

## What was not tested / not done

- **No physical print was made.** No printer, driver, Windows print queue,
  spooler, calibration or physical stock was accessed or tested.
- **No real printer backend was wired into Stage 1 test mode.** `--test-agent`
  with a valid session still exits at the existing `BackendUnavailable` path;
  no real TSC driver/DEVMODE/DPI/offset/bitmap or physical output behaviour was
  exercised. All behavioral tests used the project's fake printer/backend and
  fake queue.
- **No physical fidelity or tolerance measurement.** The 0.5 mm tolerance is
  only an acceptance constant and review requirement; fiducials, rulers,
  clipping, orientation, stock dimensions, gap, thermal mode and artwork were
  not printed or measured.
- **No real test database or trial database was used for printing.** Unit tests
  used temporary local session/ledger/fixed-record files and fake printer/queue
  doubles. Database suites were run only against isolated disposable private
  Firebird fixtures as described below; the trial database and any
  production/shared database were not touched.
- **No real printer details were requested or invented.** Session/example values
  are made up. Real queue, host, binding, profile, printer model and driver
  details remain an operator decision.
- **No on-screen manual walkthrough of test-mode Print Center was done.** The
  form notice is covered by an automated VCL unit test; no interactive photo
  or live click-through was recorded.
- **No migration, new grant, production activation, Stage 2 work, commit, push
  or merge.**
- **No LAN, multi-host, backup/restore, non-100% display scaling or physical
  end-to-end acceptance was tested.**

## Before Stage 2

- Submit in test-mode Print Center first, then start `--test-agent`. An agent
  already running can see the label before its reservation is bound, refuse it
  and stop.
- Leftover `PREPARED` labels block later sessions until a supervisor cancels
  them through the existing protected cancel action.
- An unresolved result blocks later sessions for that database and binding.
  There is no approved clearing procedure yet; one must be designed and
  approved. Nobody should delete or edit the record files.
- Print Center and the print agent both need write access to the fixed record
  folder. Check this if they run under different Windows accounts.
- `InspectAttempt` before claim is tested only with the fake queue. Stage 2
  must first test the full path on private disposable Firebird with a fake
  printer: reserve, submit, bind, inspect, claim, send, plus the
  leftover-label refusal.

Stage 2A update (2026-12-25): the full-path test above was performed by the T06
integration suite (`tests/integration/RL.T06PhysicalTestTests.pas`, eight scenarios on
private disposable Firebird with the fake printer backend); see
`docs/evidence/P07-first-physical-test-print-stage2a-review.md`. A supervised clearing
procedure is proposed - not approved, not implemented - in
`docs/evidence/P07-supervised-test-session-clearing-proposal.md` (backlog `RL-130`).

## Tests added for the review fixes

The 43 unit tests in `RL.PhysicalTestModeTests.pas` (30 initial Stage 1 tests
plus 13 review-fix tests) use only the fake printer/queue. The review-fix tests
cover every requested case:

- copied session file cannot be re-prepared or run on that computer;
- deleted session ledger refuses before claim;
- deleted fixed record refuses before claim;
- damaged fixed record refuses before claim;
- unresolved earlier session for the same database+binding blocks preparing a new
  session (and a resolved earlier session allows a new one);
- second Print Center request over the label limit is refused before the first
  request is sent;
- unclear database submission keeps the reservation and `Check pending` does not
  release it;
- check-pending receipt readback binds the reservation to the verified job;
- prepared linked replacement submission reserves labels before enqueue;
- leftover label from an earlier session is refused before claim and both it and
  the current reserved label remain `PREPARED`, with zero claims/backend calls;
- ledger write failure before sending yields zero backend calls, queue attempt
  `UNKNOWN`, and no retry; and
- `ConfirmAccepted`/`ConfirmUnknown` ledger write failures keep the already
  committed queue result (`SUBMITTED`/`UNKNOWN`).

Normal-mode tests confirm the normal agent still processes labels without a
gate and normal Print Center has no test notice.

## Validator and count changes

All existing checks were preserved; only pinned test/backlog counts were
updated because this phase adds 43 unit tests and one backlog row RL-129. Old
rule -> new rule (relative to the baseline at `89932ee`) and reason:

| File(s) | Old rule | New rule | Reason |
|---|---|---|---|
| `tools/validate_p05b_contract_review.py`, `validate_p05b_r1.py`, `validate_p05b_r2.py`, `validate_p05c.py`, `validate_p05d.py`, `validate_p05d_r1.py`, `validate_p05e.py`, `validate_p05f.py`, `validate_p05f_r1.py`, `validate_p05f_r2.py`, `validate_p05f_r3.py`, `validate_p05f_r3b.py` | `Results.PassCount <> 831` | `Results.PassCount <> 874` | 30 initial Stage 1 + 13 review-fix unit tests added in `RL.PhysicalTestModeTests.pas` |
| Same validators, where present | `unit_count == 891` / `unit_count==891` | `unit_count == 934` / `unit_count==934` | 874 unit + 60 integration = 934 authored tests |
| Same validators, where present | `(831, 60, 891)` / `(831,60,891)` | `(874, 60, 934)` / `(874,60,934)` | 874 unit + 60 integration = 934 authored tests |
| `tools/qualify_p05a_r4.py` | `unit_count==831`, `Results.PassCount <> 831`, `validate_report(report,831,expected)` | `unit_count==874`, `Results.PassCount <> 874`, `validate_report(report,874,expected)` | Same new unit tests |
| `tools/qualify_p05f_r3b_runtime.py`, `tools/test_qualify_p05f_r3b_runtime.py` | authored `891` / `831 unit + 60 integration = 891` | authored `934` / `874 unit + 60 integration = 934` | Same new unit tests |
| `tools/validate_bundle.py` | `len(rows)==39` and unique IDs `==39` | `len(rows)==40` and unique IDs `==40` | New backlog row RL-129 |
| `tools/validate_p05e.py`, `validate_p05f.py`, `validate_p05f_r2.py`, `validate_p05f_r3.py`, `validate_p05f_r3b.py` | backlog `RL-` line count `== 39` | `== 40` | New backlog row RL-129 |

No production isolation, migration, schema, token, fixture, evidence-link or
negative-control assertion was deleted or loosened.

## Commands and results

All outputs, reports and private databases were kept outside Git in
`C:\Users\ketan\AppData\Local\Temp\RL_P07_reviewfix_final_20261225_01`.

### Builds (Delphi 12 Win64 compiler 36.0, MSBuild 17.14.60.43110)

`RadheLabels`, `RadheMigrate`, `RadhePrintAgent`, `RadheT01Integration`,
`RadheT02Integration`, `RadheT03Integration` and `RadheT05AIntegration` were
rebuilt with MSBuild `/t:Rebuild /p:Platform=Win64 /p:Config=Debug|Release
/p:DCC_BuildAllUnits=true` into external output folders, and
`RadheFoundationTests` was rebuilt directly with `dcc64.exe` in both configs
(Debug and Release). All 16 builds exited 0 with 0 compiler warnings and 0
errors. Generated resource files in the work tree were removed; no build output
was added to Git.

### Unit tests

`RadheFoundationTests.exe <new-report.xml>`, Debug and Release:

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit Debug | 874/874 passed (0 failed, 0 errored, 0 leaked) | `63E69424AE0A5A0B24E5814858557CF7DA71389E6B4BC89E95A80220B2BB0D82` |
| Unit Release | 874/874 passed (0 failed, 0 errored, 0 leaked) | `544897998C792E2C4B72C22C0FC30C898BA9F6683D990971E1F49F50FBB88686` |

### Database suites (isolated disposable private Firebird WI-V5.0.4.1812)

Each run used a private copy of the installed Firebird 5.0.4 binaries, a
private security database, loopback-only listeners on disposable non-3050 ports
and freshly created disposable UTF-8 databases. No production, shared or trial
database was opened. Credentials were held in temporary Windows Credential
Manager entries and removed after each suite; private servers, databases and
temporary roots were stopped and deleted. The shared Firebird configuration
hashes and port-3050 service were not modified.

`RadheTxxIntegration.exe --disposable <scenario.ini> <new-report.xml>`,
Debug and Release:

| Run | Result | Report SHA-256 |
|---|---|---|
| T01 Debug | 6/6 passed | `d06adac1b5ec45a899196511e61dd6b46a7c2acc14d19ef8181c3dd0cf92f748` |
| T02 Debug | 6/6 passed | `9b4d8685622900001685a32509dfab70298d9c6e2216d08cecfd01a78b835512` |
| T03 Debug | 12/12 passed | `e84913204e7c5eb035036ec007f767037829fa5f4042500f5dce869e44a3c1c6` |
| T05A Debug | 36/36 passed | `847ac0d53ad9f248f5f13c8ec7c3c83fb1739255448b26afd0dc167367ba5d60` |
| T01 Release | 6/6 passed | `456103c28ad567a84bb24eeb50ee78f4ce2c5e5894c76dbaa9d7580be8171955` |
| T02 Release | 6/6 passed | `64ea7fd5a19ee351994657c4f7d36f90b86ecc5b619ee544fd8ae4468cd9e78a` |
| T03 Release | 12/12 passed | `6021fe68fff416d9c7ec9277841ec3adb61803b902b504a99ab3509799b5ac94` |
| T05A Release | 36/36 passed | `2d4ba59221efb88bb2e90f8d91ce4b30a250d93c3b9eaec3d16fd5efbf6886e1` |

Total database suite tests: 60/60 in Debug and 60/60 in Release.

### Project checks

All 20 project checks (17 `tools/validate_*.py` and 3 `tools/test_*.py`,
Python 3.13.17 in the project `.venv`) passed with exit 0, including
bundle/schema, migration, phase source/hardening/security checks, negative
controls and the pinned inventory counts listed above. No test/bundle check was
skipped.

### Safety confirmation

No printer, driver, Windows print queue, spooler, calibration or physical stock
was accessed. No production, shared or trial database was used; no migration or
new grant was added or applied to any non-disposable database. No commit, push
or merge was performed, and no Stage 2 work was started.

## Changed files (summary)

Source and tests:

- `src/application/RL.PhysicalTestMode.pas` (new)
- `src/infrastructure/RL.PhysicalTestModeFile.pas` (new)
- `src/application/RL.PrintRecovery.pas`
- `src/application/RL.PrintRequests.pas`
- `src/application/RL.PrintAgentRuntime.pas`
- `src/application/RL.PrintAgentStatus.pas`
- `src/application/RL.PrintCenterModels.pas`
- `src/application/RL.PrintCenterController.pas`
- `src/infrastructure/RL.FireDACPrintAgentQueue.pas`
- `src/presentation/RL.PrintCenterForm.pas`
- `src/app/RadheLabels.dpr`
- `src/printagent/RadhePrintAgent.dpr`
- `tests/unit/RL.PhysicalTestModeTests.pas` (new)
- `tests/unit/RadheFoundationTests.dpr`
- `tests/qualification/RL.MockPrintQueue.pas`
- `tests/qualification/RL.AgentTestDoubles.pas`

Documentation/backlog:

- `adr/ADR-030-guarded-physical-test-printing.md` (new)
- `docs/evidence/P07-first-physical-test-print-stage1-review.md` (new)
- `backlog.csv`

Tools (pinned counts only):

- `tools/qualify_p05a_r4.py`
- `tools/qualify_p05f_r3b_runtime.py`
- `tools/test_qualify_p05f_r3b_runtime.py`
- `tools/validate_bundle.py`
- `tools/validate_p05b_contract_review.py`
- `tools/validate_p05b_r1.py`
- `tools/validate_p05b_r2.py`
- `tools/validate_p05c.py`
- `tools/validate_p05d.py`
- `tools/validate_p05d_r1.py`
- `tools/validate_p05e.py`
- `tools/validate_p05f.py`
- `tools/validate_p05f_r1.py`
- `tools/validate_p05f_r2.py`
- `tools/validate_p05f_r3.py`
- `tools/validate_p05f_r3b.py`

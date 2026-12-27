# Phase 7 Stage 2A review: T06 physical test-mode integration suite

**STAGE 2A COMPLETE - AWAITING OPERATOR APPROVAL - NO PHYSICAL PRINTING TESTED**

Date: 2026-12-25; review corrections applied 2026-12-26. Branch:
`codex/phase-07-first-physical-test-print` from the Stage 1
review commit `7142eb2`. Scope: Stage 2A only - the T06 physical test-mode integration
suite on a private disposable Firebird with the project's fake printer backend, the
supervised-clearing proposal (documentation only) and pinned validator counts. All changes
are uncommitted; no commit, push or merge was made. No migration or new grant was added;
the schema version remains 18. The 2026-12-26 corrections are test and documentation
changes only, made in response to the operator's Stage 2A review; no Phase 7 product
source was changed and no product defect was found.

## What was built

### The T06 integration suite

- `tests/integration/RadheT06Integration.dpr` with `.dproj`: a DUnitX runner over the
  transitive unit closure (49 repository units) with `ExpectedPassCount = 8`; clean in
  Debug and Release.
- `tests/integration/RL.T06PhysicalTestTests.pas`: eight scenarios that run the real
  Phase 7 stack - `TPrintAgentRuntime`, `TPrintAttemptProcessor`, the FireDAC agent queue
  adapter, the print-request service and the physical-test gate - against a private,
  disposable Firebird database with the fake printer backend and a frozen mock clock.
  Fixture: `tests/integration/T06-issue.sql` (labels 900-922; no attempt seeds). No
  production, shared or trial database is touched.
- Scenarios (DUnitX runs them in declaration order; all eight share one disposable
  database inside a suite run):
  1. `SingleLabelFullPath` - reserve, submit, bind, inspect, claim, send: the attempt is
     `SUBMITTED`; the gate reports the single-label quota spent; a further iteration
     refuses at the gate (`TEST_LABEL_LIMIT_REACHED`) before any queue claim, with no
     further backend call.
  2. `SecondSessionAllowsThreeLabelsThenRefusesFourth` - a `maxLabels=3` session prints
     exactly three labels; the fourth submission is refused by the gate before any
     database row exists (no `PRINT_JOB_ITEM` row, no attempt, no backend call).
  3. `LeftoverLabelRefusedUntilSupervisorCancel` - a stale `PREPARED` label left by the
     earlier session is refused before the claim (`TEST_UNRESERVED_LABEL`) with the stale
     attempt identity reported; after the supervisor's `RL_PRINT_CANCEL` the current
     session's label prints.
  4. `UnboundReservationRefusedThenBoundPrints` - a label whose gate reservation is not
     yet bound to a database receipt is refused before the claim; after the verified
     receipt binds the reservation, the label prints.
  5. `UnclearResultStopsRetryAndBlocksNewSessions` - an unclear backend result leaves the
     attempt `UNKNOWN` and the queue gate held; further iterations do not retry; a
     restarted agent refuses before any queue interaction; preparing a new session for the
     same database and binding refuses with `TEST_PRIOR_UNRESOLVED` while unresolved;
     after supervisor `RL_PRINT_RECONCILE` (`NO_REPRINT`) and `RL_PRINT_RELEASE` the
     recovery list is empty and the queue is released, but the supervisor decision never
     rewrites the fixed record: the unclear session still refuses
     (`TEST_OUTCOME_UNRESOLVED`) and a new session for the same database and binding still
     refuses with `TEST_PRIOR_UNRESOLVED`. Supervisor reconciliation unblocks the queue,
     not the test sessions.
  6. `CrashAfterSendKeepsSubmittingAndBlocksRestart` - an injected crash after the backend
     send but before result persistence leaves the attempt `SUBMITTING` and the fixed
     record unresolved (`paoInterruptedAfterReceipt`); a restarted agent refuses before
     any queue interaction (`TEST_OUTCOME_UNRESOLVED`) and the queue offers no candidate
     while `SUBMITTING`. The label was already sent, so the orphaned attempt is never
     recorded as `FAILED_SAFE`; the supervisor holds the queue, recovers the attempt with
     `RL_PRINT_RECOVER` (undecided `UNKNOWN`, fence token from the claim; this rotates the
     designated agent's generation), reconciles it with `RL_PRINT_RECONCILE`
     (`NO_REPRINT`) and releases the queue with `RL_PRINT_RELEASE` using the rotated
     generation. The attempt stays `UNKNOWN`, exactly one fake print happened, the crashed
     session and a new session for the same database and binding both stay refused, and
     the recovery list is empty again under the rotated generation.
  7. `NormalAgentWithoutBackendNeverClaimsOrPrints` - a normal agent with no test session
     submits a label (`PREPARED`), then cannot start without a printer backend
     (`asoBackendUnavailable`, no host lock, no queue interaction); a restarted agent is
     refused the same way; zero fake prints; the label is still `PREPARED` with no
     `AGENT_ID` and no `FENCE_TOKEN`.
  8. `NormalAgentWithoutGatePrintsOnlyQueuedWork` - a normal agent with no test session
     and the fake backend prints only queued work: first the label scenario 7 left
     `PREPARED`, then its own new submission, both `SUBMITTED` with the rotated agent
     generation.

### Fixes applied during Stage 2A (test-side only)

- **Session identity**: the frozen mock clock advances 60 seconds per session file, so
  every session's content - and therefore its fixed-record identity - is distinct inside a
  scenario. Two byte-identical session files shared one fixed record and either refused as
  an existing ledger (`TEST_LEDGER_EXISTS`) or skipped the prior-unresolved scan.
- **Scenario 1's second-iteration expectation** was corrected to the shipped fail-safe
  behavior: with the label quota spent, the gate refuses before any queue claim
  (`aioTestModeRefused`/`paoTestModeRefused`); no candidate is claimed.
- **Scenario 6** now preserves the orphaned attempt identity across the `NextAttempt`
  probe (the queue port clears its output parameter when no candidate exists) and asserts
  that `NextAttempt` returns false with attempt ID 0.
- **No Phase 7 source file was changed.** The shipped guard, runtime, queue adapter and
  service behavior was confirmed by the tests; every defect found was in the test fixtures.
  A diagnostics buffer in the test runtime is retained for evidence; after the review
  corrections below it writes to the scenario's own temporary folder
  (`agent-diagnostics.log` inside the per-scenario directory, deleted with it), not to a
  shared file in `%TEMP%`.

### Review corrections applied (2026-12-26, tests and documentation only)

The operator's Stage 2A review produced six corrections; all were applied test-side and
no Phase 7 product source changed:

1. **Scenario 6 no longer records a sent label as `FAILED_SAFE`.** The direct owner
   `UPDATE PRINT_ATTEMPT ... 'FAILED_SAFE'` was removed: the label was sent, so it must
   never be recorded as safely failed. The ending now uses the protected supervisor
   actions only - `RL_HOLD_QUEUE`, then `RL_PRINT_RECOVER` (attempt becomes undecided
   `UNKNOWN` with the claim's fence token; the designated agent's generation rotates),
   then `RL_PRINT_RECONCILE` with `NO_REPRINT`, then `RL_PRINT_RELEASE` with the rotated
   generation. The scenario asserts `UNKNOWN`, still exactly one fake print, and that the
   crashed session (`TEST_OUTCOME_UNRESOLVED`) and a new session for the same database
   and binding (`TEST_PRIOR_UNRESOLVED`) are both still refused.
2. **The normal-agent test was split (7 scenarios became 8).** The corrected scenario 7
   (`NormalAgentWithoutBackendNeverClaimsOrPrints`) submits a label so it is `PREPARED`,
   then starts the normal agent composition (no gate, nil backend) and restarts it:
   `asoBackendUnavailable` both times, zero fake prints, and the attempt stays `PREPARED`
   with no `AGENT_ID` and no `FENCE_TOKEN`. The fake-backend part moved to a separate,
   clearly named scenario 8 (`NormalAgentWithoutGatePrintsOnlyQueuedWork`). Later
   scenarios read the live agent generation (`CurrentGeneration`), because scenario 6's
   `RL_PRINT_RECOVER` rotates it; no later test depends on the old generation.
3. **Scenario 5 now also asserts the post-review block.** After `RL_PRINT_RECONCILE`
   (`NO_REPRINT`) and `RL_PRINT_RELEASE`, preparing a new session is still refused with
   `TEST_PRIOR_UNRESOLVED` and the old session is still refused
   (`TEST_OUTCOME_UNRESOLVED`): supervisor reconciliation unblocks the queue, not the
   test sessions.
4. **This document was corrected**: scenario 2's fourth label is refused before any
   database row exists; supervisor reconcile does not unblock test sessions; scenarios 6,
   7 and 8 are described as implemented now.
5. **The diagnostics log location** moved from the shared `%TEMP%\RLT06-diag.log` (which
   kept growing across runs) to the scenario's own temporary folder.
6. **A backlog row was added** for the supervised clearing proposal: `RL-130`, marked
   `PROPOSAL ONLY - NOT APPROVED - NOT IMPLEMENTED`. Backlog pins moved from 40 to 41
   rows.

No product defect was exposed by any corrected test: T06 passed 8/8 in Debug and Release
after the corrections (results below).

### Private harness (outside Git)

`run_integration.py` in the evidence directory boots a private copy of the installed
Firebird binaries (loopback-only listener on port 43054, private security database,
freshly created disposable UTF-8 database), applies migrations 001-018, executes the T06
fixture SQL, creates the T06 roles/users/profiles/scenario INI, runs
`RadheT06Integration.exe --disposable <scenario.ini> <report.xml>`, parses the NXml report,
requires exactly 8 passes, and stops and deletes the server, database and temporary roots
afterwards. Credentials are held in temporary Windows Credential Manager entries and
removed after each suite.

## Supervised-clearing proposal (documentation only)

`docs/evidence/P07-supervised-test-session-clearing-proposal.md` proposes who may clear a
blocked test session, what must be inspected, what is recorded, and which migration would
be needed. Nothing in it is implemented; no clearing was performed; no migration was
written; the schema remains 18.

## Validator and count changes

All existing checks were preserved; only pinned counts were updated because this stage
adds 8 integration tests and one runner target (7 in the original Stage 2A round, one
more when the review corrections split the normal-agent scenario), plus one backlog row.
Old rule -> new rule (relative to the Stage 1 review state) and reason:

| File(s) | Old rule | New rule | Reason |
|---|---|---|---|
| `tools/validate_p05b_contract_review.py`, `validate_p05b_r1.py`, `validate_p05b_r2.py` | `unit_count == 934` / `unit_count==934` | `unit_count == 942` / `unit_count==942` | 8 T06 integration tests added |
| Same validators plus `validate_p05c.py`, `validate_p05d.py`, `validate_p05d_r1.py`, `validate_p05e.py`, `validate_p05f.py`, `validate_p05f_r1.py`, `validate_p05f_r2.py`, `validate_p05f_r3.py`, `validate_p05f_r3b.py` | `(874, 60, 934)` | `(874, 68, 942)` | 874 unit + 68 integration = 942 authored tests |
| `tools/validate_p05f_r3b.py` | `len(dprs) == 10`; runtime token `len(inv['targets']) != 10`; PASS text `934 authored tests (874 unit/60 integration)`, `10 DPR targets` | `len(dprs) == 11`; token `!= 11`; PASS text `942 authored tests (874 unit/68 integration)`, `11 DPR targets` | New `RadheT06Integration` DPR target |
| `tools/qualify_p05f_r3b_runtime.py` | 10 targets; authored 934; `REQUIRED_SCENARIOS` and fixture map without T06; source print `874 unit + 60 integration = 934` | 11 targets; authored 942; `'RadheT06Integration': 8` and `'RadheT06Integration': 'RL.T06PhysicalTestTests.pas'`; print `874 unit + 68 integration = 942` | Same |
| `tools/test_qualify_p05f_r3b_runtime.py` | `targets == 10`, `authored == 934`, scenario sum `== 60`, `len(result['scenarios']) == 4` | `== 11`, `== 942`, `== 68`, `== 5` | Same |
| `tools/validate_bundle.py` | `len(rows)==40` | `len(rows)==41` | New backlog row `RL-130` (review corrections round) |
| Backlog `RL-` line count in `validate_p05e.py`, `validate_p05f.py`, `validate_p05f_r2.py`, `validate_p05f_r3.py`, `validate_p05f_r3b.py` | `== 40` | `== 41` | Same |

The intermediate Stage 2A values (`unit_count 941`, `(874, 67, 941)`,
`'RadheT06Integration': 7`, PASS text `941 authored tests (874 unit/67 integration)`)
applied to the original 7-scenario round and were superseded by the 2026-12-26 review
corrections. The Stage 1 review document's historical transition table is left unchanged.

## What was not tested / not done

- **No physical print was made.** No printer, driver, Windows print queue, spooler,
  calibration or physical stock was accessed or tested. All behavioral tests used the
  project's fake printer backend and fake queue.
- **No real test database or trial database was used for printing.** T06 ran only against
  an isolated disposable private Firebird fixture; the trial database and any
  production/shared database were not touched.
- **No clearing was performed.** The supervised-clearing proposal is documentation only;
  no record or ledger file outside the test-scoped temporary directories was read, edited
  or deleted, and no migration was written or applied (schema remains 18).
- **No on-screen manual walkthrough** of test-mode Print Center or the test agent was
  performed; the scenarios drive the real application/agent objects in-process with fake
  hardware doubles.
- **P05-A runtime qualification remains deferred** and its 67 authored Delphi tests remain
  unexecuted (unchanged scope correction). The T06 evidence below is Stage 2A evidence,
  not P05-A qualification.
- **No LAN, multi-host, backup/restore, non-100% display scaling or physical end-to-end
  acceptance was tested.**
- **No commit, push or merge.**

## Commands and results

All outputs, reports and private databases were kept outside Git in
`C:\Users\ketan\AppData\Local\Temp\RL_P07_stage2a_20261225_01`.

### Builds (Delphi 12 Win64 compiler 36.0, MSBuild 17.14.60.43110)

`RadheLabels`, `RadheMigrate`, `RadhePrintAgent`, `RadheT01Integration`,
`RadheT02Integration`, `RadheT03Integration`, `RadheT05AIntegration` and
`RadheT06Integration` were rebuilt with MSBuild `/t:Rebuild /p:Platform=Win64
/p:Config=Debug|Release /p:DCC_BuildAllUnits=true` into external output folders, and
`RadheFoundationTests` was rebuilt directly with `dcc64.exe` (`-B -Q -E -N0 -U -I -NS`,
`-$D+ -$O-` Debug, `-$D- -$O+` Release) in both configs. All 18 builds exited 0 with 0
compiler warnings and 0 errors. After the 2026-12-26 review corrections,
`RadheT06Integration` was rebuilt again in Debug and Release with the same recipe: both
rebuilds exited 0 with 0 compiler warnings and 0 errors (logs refreshed in
`<evidence>\build\<config>\RadheT06Integration\build.log`, summary in
`<evidence>\build_results_t06_review.json`). Generated resource files in the work tree
were removed; no build output was added to Git. Logs:
`<evidence>\build\<config>\<target>\build.log`, summary in `<evidence>\build_results.json`.

### Unit tests

`RadheFoundationTests.exe <new-report.xml>`, Debug and Release; re-run 2026-12-26 after
the review corrections:

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit Debug | 874/874 passed (0 failed, 0 errored, 0 leaked) | `D6388093C06A9EBB3E2B3A67BDE9C01F032C50814BF0DDC12FDFB0EB7FE86B93` |
| Unit Release | 874/874 passed (0 failed, 0 errored, 0 leaked) | `0BDDD9A7552C589367ACA9E9B21844ED7BECFC45ED0800F46CC9E22919517549` |

### Database suites (isolated disposable private Firebird WI-V5.0.4.1812)

Each run used a private copy of the installed Firebird binaries, a private security
database, loopback-only listeners on disposable non-3050 ports and freshly created
disposable UTF-8 databases. No production, shared or trial database was opened.
Credentials were held in temporary Windows Credential Manager entries and removed after
each suite; private servers, databases and temporary roots were stopped and deleted. The
shared Firebird configuration hashes and the port-3050 service were not modified.

`RadheTxxIntegration.exe --disposable <scenario.ini> <new-report.xml>`, Debug and Release;
all ten runs re-executed 2026-12-26 after the review corrections:

| Run | Result | Report SHA-256 |
|---|---|---|
| T01 Debug | 6/6 passed | `9e54dfe67b33325682aac3587eb782ebd231858eb1f6e6046f3f2bd07129068a` |
| T02 Debug | 6/6 passed | `09a6fe88e900ccb592bcfa438733f483626d8dbff4604c9a90da14a86c33fe2d` |
| T03 Debug | 12/12 passed | `a90c6aa0fcc09ccdd7dbdc40d9a44e15c730b46c699a81d6d5aa6eefe2ae61d6` |
| T05A Debug | 36/36 passed | `7e53b5a91b21b924de0f08112f5bcc1ef58522e9ad67ec35dd3f14932cc20a3c` |
| T06 Debug | 8/8 passed | `4f2745edf1c95d18a0caf2fda9c4eebb0c7f3a732e8b02f6a96488dc27a12b68` |
| T01 Release | 6/6 passed | `cb1972a63f47195e8e3f4a075b9725f79c289609a0d6583e0a90f0f8f1e530fc` |
| T02 Release | 6/6 passed | `41c0abbb50f542bc84650dfc791d24f7b59297a8c2fd4e2d38432b3a2c025932` |
| T03 Release | 12/12 passed | `b81a9da3e9783f5d9825f401ac9269c5474afd5f2c41cd87933852f198de65e3` |
| T05A Release | 36/36 passed | `36c8208c841d223d7b3e2df9368271fbae90e3b7c4c4e3d8608afaae6e432ae9` |
| T06 Release | 8/8 passed | `5920235d1f45fb37490735d39fdf8a71387c7bac5605c89ad1e777df16c77174` |

Total database suite tests: 68/68 in Debug and 68/68 in Release.

### Project checks

All 20 project checks (17 `tools/validate_*.py` and 3 `tools/test_*.py`, Python 3.13.17 in
the project `.venv`) passed with exit 0 after the review corrections, including
bundle/schema, migration, phase source/hardening/security checks, negative controls and
the pinned inventory counts listed above. No test/bundle check was skipped. Log:
`<evidence>\checks\all-checks-review.log`.

### Safety confirmation

No printer, driver, Windows print queue, spooler, calibration or physical stock was
accessed. No production, shared or trial database was used; no migration or new grant was
added or applied to any non-disposable database. No record or ledger file was cleared,
edited or deleted anywhere. No commit, push or merge was performed.

## Changed files (summary)

Source and tests:

- `tests/integration/RL.T06PhysicalTestTests.pas` (new)
- `tests/integration/RadheT06Integration.dpr` (new)
- `tests/integration/RadheT06Integration.dproj` (new)
- `tests/integration/T06-issue.sql` (new)

Documentation:

- `docs/evidence/P07-supervised-test-session-clearing-proposal.md` (new, proposal only)
- `docs/evidence/P07-first-physical-test-print-stage2a-review.md` (new, this document)
- `docs/evidence/P07-first-physical-test-print-stage1-review.md` (pointer note added to
  the "Before Stage 2" section)

Tools (pinned counts only):

- `tools/qualify_p05f_r3b_runtime.py`
- `tools/test_qualify_p05f_r3b_runtime.py`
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
- `tools/validate_bundle.py` (backlog row count 40 -> 41, review corrections round)

Backlog: 41 rows after the review corrections round added `RL-130` (supervised clearing
proposal, `PROPOSAL ONLY - NOT APPROVED - NOT IMPLEMENTED`; no new backlog row in the
original Stage 2A round). No source, migration, grant or schema change.

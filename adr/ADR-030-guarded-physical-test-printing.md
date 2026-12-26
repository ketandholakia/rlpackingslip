# ADR-030: Guarded physical-test printing mode

- Date: 2026-12-25
- Status: Proposed; Stage 1 source implementation and review fixes awaiting operator review
- Extends: ADR-020, ADR-022, ADR-023
- Branch: `codex/phase-07-first-physical-test-print`
- Baseline: `main` at `89932ee`

## Context

Production printing remains deliberately disabled: the normal application uses
the default-off Print Center production policy and the normal print agent starts
with no printer backend (`BackendUnavailable`). The first physical printer test
still needs an explicit, narrow way to submit one label (first test) or at most
three labels (second test) without turning production printing on.

The test path must not depend on the database approval flag alone, must refuse
the trial database, must be short-lived (no more than four hours), must bind to
one database GUID, host, queue, profile and binding, and must survive an agent
restart without allowing extra labels. Printer, driver and Windows print queue
access is out of scope for Stage 1; tests use the fake printer/queue only.

## Decision

1. **Default-off composition.** Normal entry points are unchanged:
   `RadheLabels --print-center`, `RadheLabels --dispatch`, `RadheLabels --masters`
   and `RadhePrintAgent --agent` keep the default-off policy, the empty binding
   and the nil production backend. Test mode is selected only by explicit
   arguments: `RadheLabels --test-print-center <profile.ini> <session.json>`,
   `RadhePrintAgent --prepare-test-session <session.json>` and
   `RadhePrintAgent --test-agent <agent.ini> <session.json>`.
   Normal policy remains `DefaultPrintCenterProductionPolicy` (all flags false).

2. **Strict local session file.** A session is a local fixed-drive JSON file
   with exactly ten fields: `version`, `databaseGuid`, `host`, `queue`,
   `profileId`, `profileRevision`, `bindingHash`, `issuedUtc`, `expiresUtc`,
   `maxLabels`. Missing, unknown, malformed, changed or out-of-range values are
   refused. The session must name:
   - the exact database GUID (and the agent configuration alias/GUID must
     match); the trial database GUID `{CDE88CD4-6262-46FF-A57B-793CEBCEE119}`
     and alias `RL_TRIAL` are always refused;
   - the print host and queue;
   - the profile identity and revision;
   - a 64-character hexadecimal binding hash.
   `issuedUtc`/`expiresUtc` are exact UTC timestamps. The session lifetime
   must be positive and no more than four hours. The current clock must be at
   or after `issuedUtc` and before `expiresUtc`.
   `maxLabels` must be 1 for the first test or 3 for the second test.

3. **Fixed per-computer durable record and session ledger.** Test accounting is
   stored in one fixed per-computer folder outside Git
   (`%ProgramData%\RadheLabels\PhysicalTest\Records` by default; injectable for
   tests). The fixed record is keyed by the raw session-file SHA-256, not by the
   session filename or folder, so the same session content can be prepared only
   once on that computer regardless of where it is copied. The existing
   session-side `<session>.ledger.json` is also retained; every guard operation
   requires both files to exist, pass their SHA-256 integrity checks, and agree.
   Missing, damaged, changed or disagreeing ledgers/records refuse printing.
   `--prepare-test-session` creates both once; existing ledgers/records are
   never reset. Both are protected by a share-locked per-session lock file,
   written through temporary files, flushed with `FlushFileBuffers`, and
   replaced atomically with
   `MoveFileEx(..., MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH)`.
   The record stores session identity (`databaseGuid`, host, queue,
   profile/revision, binding hash), sent count, maximum, unresolved flag, last
   attempt and reservations for the exact request(s).

   When preparing or starting a session, all fixed records for the same
   database GUID and binding hash are scanned. An unresolved result in any
   earlier session for that database and binding refuses preparing or starting a
   new session (`TEST_PRIOR_UNRESOLVED`). This mechanism prevents accidents such
   as copying/resetting a session file, deleting a ledger, restarting or
   preparing a replacement session after an unclear send. It does **not** defend
   against a deliberate administrator who deletes or tampers with the fixed
   records while bypassing the application; no local-only control can make that
   impossible. The record and session file are not copied to Git.

4. **Refusal before a job is opened.** `TPrintAgentRuntime.Start` and
   `TPrintAttemptProcessor.ProcessNext` check the gate before opening the queue
   or calling `NextAttempt`. Expired sessions, missing/changed/corrupt ledgers or
   fixed records, received-label limits and unresolved previous sends return a
   typed refusal (`TEST_MODE_REFUSED` / `TEST_PRINTING_REFUSED`) before the job
   is opened and before any backend call. Wrong config database/host/profile is
   refused at the same point. The claimed material queue, profile/revision and
   binding are checked again before arming or invoking the backend; a mismatch
   safely fails the attempt without printing.

5. **Durable exact-request label reservation.** During Print Center submission,
   before `TPrintRequestService.SubmitPending` calls the database enqueue, the
   gate durably reserves the exact expanded labels (label ID, copy number) of
   that request in the fixed record and session ledger. The reservation records
   the exact request UUID, request fingerprint, dispatch ID/revision,
   profile/revision, binding hash and labels. Reserved labels (sent labels plus
   all unsent reserved labels) never exceed `maxLabels`. When the database
   enqueue returns a receipt, its positive `JOB_ID` and matching fingerprint bind
   the reservation to that exact database job; the reservation is never released
   because of a failure. A clear deterministic rejection, an unclear
   commit/submission, or a failed binding therefore leaves the reservation in
   place (an unclear submission keeps it reserved and cannot be reused to exceed
   the limit). `Check pending`/recovery readback binds a verified receipt to the
   same request without enqueueing again or releasing the reservation. All
   Print Center submission paths, including prepared and linked-replacement
   submissions through `SubmitPrepared`, pass through this single service layer.

   Before claiming a candidate, the agent inspects the existing protected
   `RL_PRINT_ATTEMPT_STATE` observation (already defined and granted to
   `RL_AGENT` by migration 013) for the candidate job, label, copy, dispatch,
   profile and queue identity. A candidate is allowed only when it belongs to a
   bound reservation for this session, the request's exact labels, and the
   session target; the exact binding is checked again after the claim and in
   `BeginSend`. Any other waiting label, including a leftover `PREPARED` label
   from an earlier session, is refused **before** `RL_PRINT_CLAIM_V2` is called
   and is left unchanged (`PREPARED`, not claimed, not `FAILED_SAFE` and not
   cancelled). No new database procedure, column, grant or migration is required:
   the request-to-job binding uses the existing enqueue/lookup receipt job
   identity, and candidate identity uses the existing protected attempt-state
   contract. The database contract does not expose `REQUEST_UUID` to the agent;
   binding to the enqueue receipt's verified `JOB_ID` plus the request's exact
   label/copy/profile/queue identity supplies the exact-request tie locally.

6. **Write-ahead accounting and no retry after unclear results.** Just before
   the backend `Submit` call, after authorization, the gate durably consumes one
   label slot, marks that reserved label copy sent and marks the send
   unresolved. Only after the terminal `qasSubmitted` result is committed does
   the gate clear the unresolved mark. Any post-authorization rejection,
   timeout, unknown receipt, exception, interrupted checkpoint, or failed ledger
   confirmation leaves the ledger unresolved. All ledger/record file, JSON,
   locking and serialization errors are converted to `EPhysicalTestRefused`.
   If `BeginSend` fails, no backend call is made, the attempt is recorded
   `UNKNOWN` in the queue, no retry is performed, and the guard refuses further
   work. A failure in `ConfirmAccepted` or `ConfirmUnknown` is caught without
   altering the already committed queue result (`SUBMITTED` or `UNKNOWN`); the
   local record remains conservatively unresolved.

7. **Print Center notice.** When a test gate is explicitly composed into
   `TPrintCenterController`, the controller exposes `TestModeActive` and the
   notice `TEST PRINTING`. `TPrintCenterForm` shows a bold `TEST PRINTING`
   banner and permits only the session's exact binding. The normal Print Center
   has no gate and the banner remains hidden. Test-mode controller submission
   also rechecks the session, ledger, fixed record, target and remaining
   allowance (including existing reservations) before enqueueing a request. A
   dedicated `PhysicalTestPrintCenterPolicy` enables the controller gate only
   for that explicitly composed path; the normal policy factory still returns
   all-false defaults.

8. **No real backend in Stage 1.** `--test-agent` constructs the guarded
   runtime only to validate the session and ledger composition. It passes a
   nil backend, so a valid session reports the existing
   `BackendUnavailable` outcome with a clear Stage 1 message. No Stage 1 code,
   test or check accesses a printer, driver or Windows print queue. Real printer
   details, a separately approved qualified backend and a physical print
   session remain later work.

## Test tolerance and label setup caveat

- The physical acceptance tolerance for the first test is **0.5 mm absolute**
  fiducial error with no clipping, as proposed in the P00/P05 hardware plans.
  It is a measurement requirement for the later operator-approved physical
  test, not something Stage 1 can prove with a fake printer.
- Label setups are stored with `"qualified": true` unconditionally
  (`RL.LabelSetup.pas` / `LabelStockJSON`). That field is stored approval data,
  not evidence that a printer was tested. Test mode must not infer physical
  qualification from it, and Stage 1 does not change it. Later work should
  separate immutable label-setup data from independent physical-test evidence
  (session/attempt identity, measured output, operator approval and the 0.5 mm
  tolerance), and should require that evidence before any production binding
  is treated as physically accepted. A later schema change, if needed, must
  follow the migration rules (ID, backup, dry-run on a copy, recovery path,
  fresh/upgrade tests); none is made here.

## Consequences

- The normal application and agent remain fail-closed with printing off.
- A test session cannot be widened by editing the session file, copying it to
  another filename/folder, deleting a ledger/record, or restarting the agent.
  The cost is that deleting or damaging a ledger/fixed record stops printing.
- A test-mode operator must deliberately prepare a session, submit from
  test-mode Print Center so labels are reserved for the exact request, run the
  separate test-mode agent, inspect any unresolved result manually, and create
  a new session only when no earlier session for that database+binding is
  unresolved; there is no automatic retry or reset.
- A waiting label that is not reserved for this session's exact request is
  refused before claim and left untouched for separate recovery/review; it can
  block the queue head until an operator resolves it.
- Local fixed records prevent accidents but do not protect against a deliberate
  administrator with filesystem access and must not be represented as such.
- No database migration or new grant is added and schema version remains 18.
- Real hardware, driver/spooler behaviour, physical output and actual measured
  tolerance remain untested and require separate operator approval.

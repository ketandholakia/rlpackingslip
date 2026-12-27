# Supervised test-session clearing — proposal for operator review

**PROPOSAL ONLY - NOT APPROVED - NOTHING IMPLEMENTED, CLEARED OR MIGRATED**

Date: 2026-12-25. Branch: `codex/phase-07-first-physical-test-print`. This is the Stage 2A
documentation-only deliverable. It proposes how a physical test-print session that is
blocked by an unresolved or stale state could be cleared under supervision. It records no
decision, implements no tool, changes no code, adds no migration and clears nothing. The
schema version remains 18 and the migration baseline remains 001-018.

## Status

- Proposal only. Not approved. Not implemented.
- No clearing has been performed anywhere: not on the trial database, not on any
  production or shared database, and no fixed-record file outside the test-scoped
  temporary directories used by the T06 integration suite was read, edited or deleted.
- The fail-closed behavior described in `adr/ADR-030-guarded-physical-test-printing.md`
  and the Stage 1 review is unchanged.

## Why clearing is needed (current fail-closed states)

| Blocked state | Refusal | Effect until resolved |
|---|---|---|
| An earlier fixed record for the same database GUID + binding hash still has `unresolved = true` | `TEST_PRIOR_UNRESOLVED` | Preparing or starting any new session for that database and binding is refused. |
| A send's outcome was never confirmed (process died between the backend send and result persistence, or the queue result stayed unclear) | `TEST_OUTCOME_UNRESOLVED` | The session refuses further sends; a restarted agent refuses before any queue interaction. |
| A `PREPARED` label left behind by an earlier session | `TEST_UNRESERVED_LABEL` | The agent refuses the stale label before the claim and leaves it unchanged (`PREPARED`, not claimed, not `FAILED_SAFE`, not cancelled). |
| The same session content is prepared again | `TEST_LEDGER_EXISTS` | Refused by design; there is no reset command. |

The leftover-`PREPARED` case already has an approved path: `RL_PRINT_CANCEL` by a
supervisor (exercised by T06 scenario 3 on the private fixture). The unresolved-send
cases have **no approved clearing procedure today**; this document proposes one.

## Principles

1. Fail-closed remains the default. Clearing is explicit, supervised and recorded; there
   is no automatic or bulk clearing.
2. No manual file editing. The session ledger and the fixed record are written as
   byte-identical copies carrying an embedded canonical content hash (`recordSha256`),
   and the fixed record is additionally keyed by the session file's SHA-256
   (`sessionSha256`). Any hand edit breaks the agreement and produces refusals, not
   acceptance. Only a purpose-built tool writing through the same atomic path
   (`FlushFileBuffers`, `MoveFileEx(MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH)`
   under the per-session `<session-sha256>.lock` lease) may change these files.
3. A label that may have printed is treated as consumed. Clearing resolves the
   *unresolved state*; it never re-opens the label quota and never un-sends a label.
4. Physical verification precedes any "printed" disposition. An unverifiable label keeps
   the session blocked; clearing is refused rather than guessed.
5. Two-person rule: the operator who ran the session verifies the physical output; a
   SUPERVISOR authorizes and performs the database-side actions; both are recorded.
   Consistent with ADR-030, the local file protections defend against accidents, not
   against a deliberate administrator with filesystem access - the human confirmation is
   the control that matters.

## Proposed procedure

### Who

- **Print Center operator** (the person who ran the test session): performs the physical
  verification and states what actually printed.
- **SUPERVISOR** (database role): authorizes the clearing, performs the applicable
  protected actions (`RL_PRINT_RECONCILE`, `RL_PRINT_CANCEL`, `RL_PRINT_RELEASE`), and
  co-signs the local resolution.
- The fixed-record folder lives under
  `%ProgramData%\RadheLabels\PhysicalTest\Records\` on the computer where the session
  ran. Print Center and the print agent already need write access to that folder today;
  whatever account runs the future clearing tool needs the same access.

### Prerequisites

- The test agent is stopped and has released host ownership (the queue gate is not held).
- The Print Center test session is closed.
- No other session is being prepared or run concurrently on that computer.
- The session has expired or has been explicitly ended, so the clearing cannot race a
  live session.

### What to inspect (before any decision)

1. **Local files** (read-only inspection):
   - the session ledger `<session-file>.ledger.json` next to the session file and the
     fixed record `<session-sha256>.json` in the record folder. Both carry the same field
     set: `version`, `sessionSha256`, `databaseGuid`, `host`, `queue`, `profileId`,
     `profileRevision`, `bindingHash`, `maxLabels`, `sentLabels`, `unresolved`,
     `lastAttemptId`, `lastDetail`, and `reservations[]` (per reservation: `requestUuid`,
     `fingerprint`, `dispatchId`, `dispatchRevision`, `profileId`, `profileRevision`,
     `bindingHash`, `jobId`, `labels[]` each with `labelId`, `copyNumber`, `sent`).
   - the two files must be identical and must pass their integrity checks; any mismatch
     means refuse, not repair.
   - a transient `<session-sha256>.lock` file appears under the record folder while a
     guard operation holds the per-session lease; it must not be locked by any process
     during clearing.
2. **Database state** (owner connection, read-only inspection):
   - for every `jobId` referenced by the record's reservations: `PRINT_ATTEMPT`
     (STATE_CODE, AGENT_ID, FENCE_TOKEN), `PRINT_JOB`, `RL_PRINT_DECISION`,
     `RL_PRINT_ATTEMPT_STATE` observations and the `AUDIT_EVENT` trail.
   - classify each row: a decided `UNKNOWN` row (with a `RL_PRINT_DECISION` row) is
     already resolved; an undecided `UNKNOWN` row or an orphaned `SUBMITTING` row needs
     supervisor reconciliation; a stale `PREPARED` row needs `RL_PRINT_CANCEL`.
3. **Physical reconciliation** (operator):
   - for each label marked `sent` in the record, determine what actually happened to the
     printed output: seen and accepted; printed but rejected; verified not printed; or
     unverifiable.

### Decision values (proposed, not implemented)

Per unresolved label: `PRINTED_VERIFIED`, `PRINTED_REJECTED`, `NOT_PRINTED_VERIFIED`, or
no clearing (the session stays blocked). `UNVERIFIED` never becomes a disposition that
clears anything.

### What is recorded

- **Local**: a resolution entry written by the future tool through the same atomic write
  path, containing the session identity, database GUID, binding, per-label dispositions,
  the operator's statement, the supervisor's co-sign, the decision UTC, and the
  before/after SHA-256 of both files. `unresolved` becomes `false` only after this entry
  exists.
- **Database**: the supervisor actions (`RL_PRINT_RECONCILE` with a reason text,
  `RL_PRINT_CANCEL`, `RL_PRINT_RELEASE`) already write `AUDIT_EVENT` rows with the actor
  and correlation identity; the clearing performs database changes only through those
  existing procedures.
- **No images or personal data**: the resolution record stores counts, identities and
  statements only.

### Migration needed?

- **Option A (recommended): one small migration (would be 019).** A supervisor-only
  procedure (for example `RL_TEST_SESSION_RESOLVE_V1`) that validates its input and
  writes one `AUDIT_EVENT` row with a new event code (for example `TEST_SESSION_RESOLVED`)
  would give a durable, database-side record of who cleared which session and why. It
  must follow the project migration rules: a new migration ID, backup, dry-run on a
  disposable copy, a documented recovery path, and fresh/upgrade tests, before any
  production use. No new table or column is required; the schema version would move
  18 -> 19 only at that time.
- **Option B: file-only resolution.** No migration. Weaker: only the local record shows
  the resolution; there is no central audit trail. Acceptable only if the operator
  explicitly accepts the weaker evidence.
- **Not proposed**: changing `RL_PRINT_DECISION.DISPOSITION` (its CHECK allows only
  `NO_REPRINT`/`REPLACE` and a trigger freezes decisions) - that table records per-attempt
  recovery decisions, not session-level clearing.

## What this proposal does NOT do

- It does not implement any tool or command; `RadheLabels`, `RadhePrintAgent`, the
  migration tool and all other entry points are unchanged.
- It does not write or apply any migration; the schema version remains 18 and the
  migration baseline remains 001-018.
- It does not clear, delete or edit any record or ledger file anywhere, and it does not
  change any refusal code, grant or fail-closed behavior.
- It does not authorize physical printing; physical acceptance remains a separately
  approved, operator-supervised activity with a test printer.

## Open questions for the operator

1. Approve the two-person rule (operator physical verification + supervisor
   authorization) as stated?
2. At implementation time, approve Option A (migration 019 with the supervisor-only audit
   procedure) or accept Option B (file-only)?
3. Who holds SUPERVISOR in production, and who is the accountable Print Center operator?
4. Evidence retention: counts/identities/statements only (proposed), or also a reference
   such as a photo of the inspected output?
5. Confirm that clearing is allowed only after the session has expired or been explicitly
   ended (proposed), never while it is live.

# P05B-R2 print-request journal durability review

Date: 2026-12-21. Reviewed `src/infrastructure/RL.PrintRequestJournalFile.pas`,
`src/application/RL.PrintRequests.pas`, and `src/application/RL.PrintRequestTypes.pas`.
Windows runtime durability, ACL and crash-injection execution remain deferred;
the source contract and authored regression source are complete.

## Storage location and naming

- Journal files live only in a caller-supplied existing fixed-drive directory
  (`IsFixedDrivePath` + `DirectoryExists`); missing directory or empty scope is
  rejected with `EPrintRequest(poRecoveryRequired)`.
- Filename is `print-request-<SHA256UTF8(Scope)>.json`; scope is
  `ExpectedDatabaseIdentity|actual principal` from the verified repository. File
  content also stores and re-validates the exact scope, so different users,
  databases/GUIDs and environments cannot share the same journal file/name.
- Separation from other data: no credentials, SQL, fence/agent tokens or customer
  master data are stored. The bounded command contains UUID/fingerprint, scope,
  epoch, binding, purpose, normalized reason, dispatch/profile IDs/revisions and
  selected label/prior/copy rows. Reason is required for fingerprint/service
  semantics and remains local per-user; it is bounded to 500 characters.

## Source safeguards

| Concern | Current handling |
|---|---|
| Atomic creation / exclusive ownership | Data and evidence mutations hold an exclusive `CreateFile` lock (`.lock`, share mode 0); service operations additionally hold `.operation.lock` across prepare/submit/recover. `OPEN_ALWAYS` lock files are reopened only while ownership is held. |
| Multiple processes / concurrent application instances | Lock sharing violation fails closed (`poRecoveryRequired`); no silent takeover or deletion. A separate process cannot interleave load/write/clear. |
| Temporary file creation / interrupted writes | Unique GUID temp file `print-request-...<guid>.tmp`, created with `fmCreate or fmShareExclusive`; any failure removes the temp file. Main file is never truncated in place. |
| Atomic replacement | `MoveFileEx(..., MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH)` after flush; previous or new complete record survives crashes, not a partial merge. |
| Flush and durability | `FlushFileBuffers` checked before publish and before evidence/audit completion; errors raise `poRecoveryRequired`. Windows storage-cache/crash behavior still needs runtime qualification. |
| Truncated / corrupted JSON | Size bounded to 2 MiB and >0, read from one open stream, UTF-8/BOM handled, strict object/type checks; malformed/truncated data raises `EPrintRequest(poRecoveryRequired)` and file is preserved. |
| Invalid request UUID / dispatch UUID / fingerprint | GUIDs parsed explicitly and rejected if empty/invalid; fingerprint recomputed and compared; mismatch returns `poFingerprintConflict` without clearing. |
| Unsupported journal version | Only version 1 accepted; missing/wrong/unsupported version is `poRecoveryRequired`. |
| Directory denied / read-only / disk full | File create/write/flush/move/delete failures are wrapped as `EPrintRequest(poRecoveryRequired)`; existing record remains and temp is cleaned. |
| Missing journal directory | Rejected at construction with `poRecoveryRequired`; no directory is silently created. |
| Unexpected termination | Locks are OS-released; main file remains old/new complete; SUBMITTING intent is preserved on next load; no automatic retry/new UUID. |
| Unresolved record preservation | `LoadUnlocked`, `Remember` (including downgrade rejection) and `Clear` never replace or delete an inconsistent/mismatched record. A non-submitting record cannot overwrite submitting=true. |
| Audited clearing | `ClearWithEvidence` requires matching UUID/fingerprint, action, bounded non-blank evidence; appends/flushed JSON line to `<journal>.resolution.log` before deleting the pending record. Failure to audit never clears pending. |

## Service integration

`Prepare` persists a READY record only after validation/UUID creation; `SubmitPending`
persists SUBMITTING before entering the DB transaction; success clears only after
receipt fingerprint verification; uncertain commit routes to readback; missing or
inaccessible receipts retain the record. `Resolve` clears only verified
requester+fingerprint+epoch receipts and records evidence. `SupervisorResolveUnresolved`
requires supervisor authority, fresh protected lookup, matching identity, explicit
action (`RESOLVE_VERIFIED_RECEIPT` or `RESOLVE_VERIFIED_ABSENT`), and non-blank
bounded evidence; there is no generic force-reset or automatic new request.

## Authored regression source

`tests/unit/RL.PrintRequestHardeningTests.pas` adds 8 real file-journal tests:
round-trip + audited evidence log, corrupt/truncated JSON, unsupported version and
invalid UUID, fingerprint mismatch preservation, scope isolation, missing
directory/empty scope rejection, submitting downgrade rejection, and wrong-UUID
clear preservation. These are authored only; Delphi execution is deferred.

## Remaining deferred runtime evidence

Windows `FlushFileBuffers`/ACL/read-only/disk-full/crash-injection, multiple
Windows user profiles/process races, antivirus/roaming/backup interference, and
actual FireDAC transaction/commit-loss behavior require the approved Delphi
environment and operator runtime approval. No claim of Windows runtime durability
is made from static source or source tests.

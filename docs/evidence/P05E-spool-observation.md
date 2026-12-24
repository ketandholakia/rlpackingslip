# P05-E spool observation and cancellation

Date: 2026-12-22. Source-only; no real spool job queried or cancelled.

## Read-only observation

`RL.PrinterBackend` `Observe(CorrelationTag, ExternalJobID)` is read-only. It
requires the qualification gate to be `READY`; otherwise it returns
`pokUnknown` with explicit `QUALIFICATION_REQUIRED`/`BACKEND_UNAVAILABLE` detail
and performs zero Windows API calls. Identity must use a safe correlation tag
(non-empty, <=160 chars, `[0-9A-Za-z-_:]`) and nonnegative job ID.

The real adapter uses bounded `EnumJobsW` level 1 (max 8 MB, max 64 returned
jobs); the pure classifier rejects results larger than 16 jobs as inconclusive.
Each job is correlated by exact queue (case-insensitive Windows queue name),
exact spool document name/tag and job ID when supplied. Matching behavior:

| Query / job state | Observation kind | Meaning |
|---|---|---|
| Query failed or raised | `pokError` | Transient/query error is inconclusive; no physical inference |
| Invalid identity | `pokError` (backend identity guard returns `pokUnknown`) | No API call |
| Bounded search exceeded | `pokUnknown` | Correlation incomplete |
| Multiple matches or ID/tag/queue mismatch | `pokUnknown` | Ambiguous identity, not absence |
| Successful query, no match | `pokAbsent` | Absence is inconclusive and does not downgrade UNKNOWN |
| Matching job, error flag | `pokError` | Job reports error; physical output unresolved |
| Matching job, deleting flag | `pokCancelledSpool` | Spool deletion/cancellation does not establish physical output |
| Matching job, printed flag | `pokCompletedSpool` | Spool reports printed; this is not physical confirmation |
| Other matching job | `pokPresent` | Spool job present; physical output is separate |

Every non-error detail explicitly notes that spool status is not physical proof.
`TPrinterObservation` has no physical-confirmation field; P05-E does not add one.
Observation never changes submission acceptance, queue rows or spool state.

## Best-effort verified cancellation

`Cancel` first requires qualification `READY` and validates safe tag, positive
job ID, non-empty queue and exact queue equality. It then performs a read-only
`QueryJobs` lookup and requires exactly one matching job with exact queue, job
ID and document tag (`FindVerifiedSpoolJob`). `ValidateCancellationJob` rejects
missing identity, mismatches, already-printed jobs (`JOB_ALREADY_PRINTED`) and
already-deleting jobs (`JOB_ALREADY_DELETING`). No `CancelJob`/`SetJobW` call is
made when target verification fails.

Only after verification does the adapter call `CancelJob`; the real adapter
re-reads the job with `GetJobW` and confirms exact ID/document tag before
`SetJobW(JOB_CONTROL_CANCEL)`. Results explicitly report `Requested` (API call
attempted) and `Accepted` (spool cancellation request accepted), bounded detail,
and a note that cancellation is best effort and never rewrites external
acceptance or physical outcome. If `CancelJob` raises, the backend returns
`Requested=True, Accepted=False` with `CANCELLATION_EXCEPTION` sanitized detail;
if the native request fails, `Requested`/`Accepted` follow the native result.
No retry, queue purge or physical reconciliation is performed.

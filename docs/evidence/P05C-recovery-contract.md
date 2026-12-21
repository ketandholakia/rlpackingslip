# P05-C recovery and duplicate-printing contract

Sources: `src/application/RL.PrintRecovery.pas` (processor/coordinator and existing
queue ports), `tests/qualification/RL.MockPrintQueue.pas` (test-only port double).

## Attempt orchestration

`TPrintAttemptProcessor.ProcessNext` follows the existing protected order:
checkpoint -> NextAttempt -> Claim -> checkpoint after claim -> ReadMaterial ->
request/proof validation + backend capability preflight -> checkpoint before
authorization -> Arm (document tag) -> checkpoint before backend -> backend
Submit -> checkpoints after receipt/before persistence -> Finish SUBMITTED/
FAILED_SAFE/UNKNOWN. It never claims a second attempt while one is in flight and
never calls backend before a committed ARM acknowledgement.

`ProcessBatch` stops on failure/UNKNOWN/FAILED_SAFE or no candidate; MaxAttempts
bounds deterministic scheduling (0 = no work, negative = until empty).

## Recovery coordinator

`TPrintRecoveryCoordinator` uses agent/supervisor ports + backend observation:
- `ObserveAttempt` reads stored receipt and spool observation without changing DB;
  absent/restart observations are inconclusive and never downgrade SUBMITTED.
- `HoldQueue`, `RecoverStale`, `ReconcileUnknown`, `ReleaseQueue`,
  `CancelRemaining`, `RequestSpoolCancellation` map to existing supervisor/best-
  effort behavior; no automatic replacement/reprint is created.

## Verified invariants (source tests + native checks)

- Unclaimed requests remain available; queue hold blocks claim/authorization.
- Failed transactions roll back (claim-before-commit, result-commit).
- Uncertain authorization/interruption is reconciled conservatively; stale
  generation/fence cannot finish or steal current work.
- Incorrect fence/generation/epoch rejected; old generation rotation invalidates
  old ownership; restore epoch rotation requires old pending work cancellation
  and audit release.
- Pending cancelled requests are not submitted; cancellation after acceptance
  does not rewrite SUBMITTED and spool cancel is best effort only.
- Superseded pending requests cannot be claimed; superseded unarmed attempts
  cannot Arm; already-authorized/submitted external work is not recalled.
- UNKNOWN holds queue and requires supervisor decision before release; replacement
  retains prior attempt link and unique-per-prior guard.
- Duplicate request UUID replays same receipt; changed fingerprint conflicts;
  different UUID same original label rejected; confirmed copies expand with
  distinct copy identity; repeated polling/overlapping claim produces no duplicate
  external acceptance.
- Lost acknowledgement neither proves failure nor causes replay; external
  acceptance count is tracked independently of DB status.
- Missing spool observation does not downgrade accepted work.

## Explicit limits

These are deterministic mock/source and isolated native DB contract checks. They
do not establish real-world exactly-once physical printing, Windows spooler/USB
behavior, LAN failure behavior, physical output counts, or Delphi runtime results.

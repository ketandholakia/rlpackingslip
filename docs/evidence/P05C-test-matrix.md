# P05-C test matrix and authored inventory

Date: 2026-12-21. All new Delphi tests are authored and unexecuted. Native checks
are independently executed isolated Firebird SQL outcomes, not Delphi mock runtime.

## Delphi inventory

| Fixture | New methods | Focus |
|---|---:|---|
| `RL.PrintBackendTests.pas` (`TPrintBackendTests`) | 27 | Capability/availability conditions, profile drift, invalid bitmap/checksum, accepted identity/sequence/clock, rejected/partial/timeout/unknown/lost-ack/disconnect, spooler restart, physical separation, cancellation, checkpoints, explicit barrier blocking |
| `RL.PrintRecoveryTests.pas` (`TPrintRecoveryTests`) | 40 | All 13 failure points, no candidate, success, preflight unsafe/rejected, UNKNOWN/hold/reconcile/release, stale fence/generation, recovery isolation, restore rotation, cancellation, supersession, authorized work, duplicate UUID/fingerprint/original, copies, overlapping claim, polling, replacement, observation, barrier coverage |
| `RL.PrintBatchTests.pas` (`TPrintBatchTests`) | 10 | Scenario A 17 boxes/quantities, B overlapping box numbers/products, C copies, D failure after box 8, E mixed roll immutable proof, F superseded batch, MaxAttempts bound/zero/complete repeat/duplicate enqueue |
| **P05-C new/authored** | **77** | All registered in `RadheFoundationTests.dpr` |
| Prior P05-B/R2 preserved | 279 | 109 earlier +67 P05-A +49 application +25 reader +29 hardening |
| **Total authored** | **356** | **299 unit / 57 integration**, zero executed |

## Mapping to P05 test-plan classes

- T05-U01/U02 selection/copy/dedup/batch-> backend/recovery/batch fixtures.
- T05-U03 immutable bitmap/proof/profile -> backend validation + capability tests.
- T05-U04 failure classification/stages/call counts -> backend + failure point matrix.
- T05-U05 claim/arm/shutdown/lost ack/stale callback -> recovery fixtures.
- T05-I02/I03/I04 duplicates/races/cancel/hold/supersession -> deterministic queue
  double unit coverage plus optional native 28-outcome contract script.
- T05-L01/I06/I07/L02/H01/H02 remain runtime/Windows/LAN/physical deferred.

## Native P05-C contract verification

`tests/integration/qualify_p05c.py <verified Firebird 5.0.4 ZIP>` — isolated
disposable 001-012 databases, 28 PASS outcomes, zero failed/skipped. Covers submit
without physical inference; hold/release; claim-without-arm recovery; armed
interruption tag preservation; lost-ack UNKNOWN/reconcile/replacement link;
FAILED_SAFE before arm; cancel-before-submit; already-authorized finish across
supersession; wrong fence/tag; restore epoch rotation. Result:
[P05C native section in implementation report](P05C-implementation-report.md).

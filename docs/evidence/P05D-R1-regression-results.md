# P05-D-R1 regression results on migration 001-013

Date: 2026-12-21. Isolated Firebird 5.0.4 native checks repeated applicable
P05-B-R2/P05-C outcomes against fresh 001-013 databases. Reported separately
from the 76 new013 outcomes to avoid double counting. Historical P05-B-R2
native 168 PASS and P05-C native 28 PASS remain accepted historical evidence
on their recorded 001-012 baselines; they were not silently re-labelled.

## Repeated outcomes (9)

| Outcome | Verified persisted/behavior result |
|---|---|
| `legacy_claim_read_compatible` | Legacy `RL_PRINT_CLAIM`/`RL_PRINT_READ` remain executable with expected old guard/output behavior |
| `wrong_document_tag_rejected` | `RL_PRINT_FINISH` wrong tag rejected; attempt remains `SUBMITTING` |
| `submit_without_physical` | Accepted submission -> `SUBMITTED`; zero `PRINT_OBSERVATION` rows (no physical inference) |
| `armed_submission_survives_supersession` | Successor issuance after committed ARM does not recall accepted submission; armed work finishes `SUBMITTED` |
| `unarmed_stale_becomes_unknown_holds_queue` | Unarmed stale recovery isolates generation and sets `UNKNOWN`; queue held |
| `reconcile_release_reviewed` | Supervisor reconciliation then explicit release opens queue; attempt remains `UNKNOWN` with decision |
| `replacement_prior_link_preserved` | Lost-ack `UNKNOWN` reconciled `REPLACE`, linked reprint retains prior attempt link |
| `cancel_before_submission_blocks_claim` | Supervisor cancel of pending job blocks claim; state `CANCELLED` |
| `restore_epoch_rotation_holds_and_cancels` | Admin epoch rotation holds gate/increments generation; old agent heartbeat denied; old pending canceled and reviewed release opens new epoch |

## New 013 regression/security integration

The same 001-013 native run also rechecked immutable snapshot/proof preservation
across genuine 012-to-013 upgrade, legacy procedure validity, migration ledger
checksums, authenticated role/owner denial matrix, supervisor release guards,
terminal history immutability, supersession read/arm rejection, cancellation
race, cross-agent isolation, lost-ack no-replay and restore epoch rejection.
No historical evidence file or migration 001-012 byte was modified.

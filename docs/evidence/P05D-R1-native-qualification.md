# P05-D-R1 isolated native qualification

Date: 2026-12-21. Engine: disposable Firebird 5.0.4 (isolated private server,
loopback only). Verified archive: `C:\Users\ketan\AppData\Local\Temp\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip`,
SHA-256 `e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a`.

Command (repository root):
`python -X utf8 -B tests/integration/qualify_p05d_r1.py "<verified-5.0.4-ref.zip>"`

Capture: `%TEMP%/p05dr1-native-run8.txt`; SHA-256
`CA826F6D165FC90C57EECC269A44868585479281FA110F99C53DEF3411F2303D`.
Isolated root: `C:\Users\ketan\AppData\Local\Temp\RLqueue_R3_rdv07wqi`,
private server PID `29840`, listener `127.0.0.1:60100` (not shared port 3050).
Cleanup verified server stopped, private databases/security removed, shared
snapshot unchanged. No production/shared Firebird operation, no physical
printer/spooler/USB and no Delphi/FireDAC runtime claim.

## Result summary

- Exit 0; fresh **001-013** and genuine **012-to-013** upgrade/rollback/injected-failure verification completed.
- **76 new013 outcomes, 0 failed, 0 skipped.**
- **9 repeated P05-B-R2/P05-C regression outcomes, reported separately.**
  Historical R2 168 and P05-C 28 results remain preserved and are not double
  counted.
- 23 disposable databases created (fresh13, upgrade12 restored copy, plus
  focused contract/rollback/lost-ack/recovery/supersession/race/pagination/
  epoch/cross-agent/regression databases); no existing database accepted.

## Fresh and upgrade results

| Outcome | Evidence |
|---|---|
| `fresh_001_013_ledger` | Fresh ledger count 13 |
| `migration_013_checksum_ledger` | Version 13 ledger checksum equals catalog/hash `4874e56b...6039` |
| `migration_013_procedures_valid` | All 4 new procedures have `RDB$VALID_BLR=1` |
| `legacy_procedures_retained_valid` | Old claim/read/arm/finish/receipt/heartbeat/next procedures valid |
| `precommit_rollback_013` | Dry-run 013 in transaction rollback leaves ledger 12, zero new procedures, legacy valid |
| `injected_failure_rollback_013` | Injected `1/0` after 013 DDL leaves ledger 12, zero new procedures, legacy valid |
| `upgrade_012_013_ledger` | Restored 012 backup upgraded to ledger 13 with matching checksum |
| `upgrade_preserves_immutable_and_queue_data` | Issued-label snapshot/proof hashes, job/attempt identity/state, gate/hold/epoch/agent data fingerprint identical before/after |
| `upgrade_013_procedures_valid` | New procedures valid after upgrade |
| `legacy_claim_signature_compatible` | Old claim still returns old fence/binding/queue outputs |
| `legacy_claim_read_compatible` | Old read still returns proof hash output |

## Identity / read / state / recovery results

| Area | Outcomes |
|---|---|
| Claim identity | `complete_claimed_job_identity`, `complete_dispatch_identity`, `correct_copy_number`, `claim_profile_and_queue_identity`, `claim_agent_generation_and_epoch`, `claim_commits_submitting` |
| Read V2 | `read_v2_returns_complete_identity`, `read_v2_returns_proof_and_hashes`, `read_v2_rejects_wrong_fence_generation_epoch` |
| Attempt state | `attempt_state_claimed_unarmed`, `attempt_state_excludes_fence_token`, `attempt_state_rejects_wrong_owner_scope`, `attempt_state_armed_tag_visible`, `attempt_state_submitted_history`, `attempt_state_prepared_observation`, `authorized_restart_inspection_stale_heartbeat`, `unauthorized_attempt_state_lookup_rejected` |
| Recovery list | `recovery_list_claimed_unarmed`, `recovery_list_armed_inflight`, `empty_recovery_catalog`, `queue_hold_enforcement_and_recovery_hold_row`, `claimed_unarmed_recovery_visible_as_unknown`, `armed_recovery_visible`, `unknown_holds_queue_recovery_visible`, `reconciled_unknown_removed_from_recovery_catalog`, `reconciled_armed_unknown_removed_from_recovery_catalog`, `historical_ownership_recovery_class`, `cross_agent_recovery_isolation`, `recovery_pagination_deterministic_and_bounded`, `recovery_pagination_bounds_rejected` |
| Copies / products | `distinct_copy_one_identity`, `distinct_copy_two_identity`, `same_box_numbers_across_products` |
| Missing identity / rollback | `missing_identity_proof_rollback`, `missing_identity_approval_rollback` — failed claims leave PREPARED and zero submission/fence/audit rows |
| Lost acknowledgements | `lost_acknowledgements_no_duplicate_mutation`, `lost_claim_acknowledgement_recovery_state`, `lost_authorization_acknowledgement_no_rearm` |
| Holds / supersession / terminal | `hold_release_reviewed`, `claimed_unarmed_recovery_requires_hold_unknown`, `supervisor_release_blocked_until_reconcile`, `supervisor_release_blocked_until_reconcile_armed`, `superseded_dispatch_claim_rejected`, `superseded_dispatch_read_and_arm_rejected`, `invalid_fence_finish_rejected`, `late_result_rejected_terminal_history_preserved`, `incorrect_restore_epoch_rejected` |
| Grants | 19 authenticated grant/grant-preservation outcomes (agent-only role grants, other-role denial, different-agent `RL_ACCESS_DENIED`, direct base-table denial, protected helpers, legacy compatible grant, 010 module grant preserved) |
| Concurrency | `cancellation_race_blocks_claim`, `concurrent_atomic_claiming_single_winner` (separate attachments; see [concurrency results](P05D-R1-concurrency-results.md)) |

## Gate outcome interpretation

These are native SQL contract outcomes only. They do not establish Delphi
FireDAC adapter compilation/parameter binding/BLOB retrieval, DUnitX execution,
Windows mutex/worker behavior, P05-E Windows printer backend, LAN, or physical
printing. Production submission remains disabled; Delphi runtime qualification
remains deferred.

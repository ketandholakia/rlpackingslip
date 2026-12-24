# P05-F-R1 isolated native qualification

Date: 2026-12-22. Engine: Firebird 5.0.4 x86 private server, loopback only,
temporary security database; no shared port 3050, no production/shared
database, no Delphi/FireDAC/physical printer execution.
Verified archive: `C:\Users\ketan\AppData\Local\Temp\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip`,
SHA-256 `e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a`.

Command (repository root):
`python -X utf8 -B tests/integration/qualify_p05f_r1.py "<verified-5.0.4-ref.zip>"`

Capture: `%TEMP%/p05fr1-native-run14.txt`; SHA-256
`E397A99C62401655926C17CBFDC841D1B54A16061AB5DD8C23F3AEF14E31D946`.
Isolated root: `C:\Users\ketan\AppData\Local\Temp\RLqueue_R3__tcmgcqm`,
private PID `25416`, listener `127.0.0.1:54210`. Exit **0**.
**97 new014 outcomes + 9 separately counted affected P05-B/P05-D regression
outcomes PASS; 0 failed, 0 skipped.** Cleanup verified private server stopped,
private databases/security removed, shared configuration snapshot unchanged.
No Delphi/FireDAC runtime claim.

## Fresh/upgrade/migration outcomes

- Fresh **001-014** ledger count 14; version 14 checksum matches catalog/file
  `b1c1be79...ee7433`; all six new procedures valid BLR; retained legacy
  procedures valid; role grants only operator/supervisor for new readers; no
  broad base-table role DML/SELECT; no agent/admin/PUBLIC grant.
- Genuine **013-to-014** gbak backup/restore copy: precommit rollback leaves
  ledger 13/zero new procedures; injected `1/0` failure leaves ledger 13/zero
  new procedures; committed apply reaches ledger 14 with matching checksum;
  issued snapshot/proof hashes, dispatch-item snapshots, jobs, attempts,
  observations, gate, approval and queue fingerprint identical before/after.
- Legacy compatibility: old dispatch search, catalog V1 and binding V1
  signatures remain callable. p05d regression also re-run separately.

## Authorization / ownership outcomes

- `new_readers_deny_agent_admin_ordinary` (all 6 procedures, 24 expected
  denials), `disabled_operator_denied`, operator own-job only,
  second operator own-job only, operator hidden job/attempt detail returns
  empty, supervisor sees both jobs and attempt detail, requester filter cannot
  expand operator visibility, search unauthorized role denied.

## Search and historical product outcomes

`search_exact_dispatch_number`, `search_partial_case_insensitive`,
`search_lowercase_partial`, `search_matches_beyond_first_page`,
`search_percent_is_literal_not_wildcard`,
`search_underscore_is_literal_not_wildcard`,
`search_empty_number_bounded_100`, `search_before_id_keyset_pagination`,
`search_historical_closed_dispatch`, `search_invalid_inputs_rejected`,
`search_unauthorized_role_denied`, `historical_product_snapshot_exposed`,
`historical_product_identity_preserved`,
`master_rename_does_not_rewrite_historical_product`,
`missing_historical_product_fields_returned_unavailable`,
`missing_code_with_label_snapshot_distinguishable`,
`historical_proof_unchanged_after_master_rename`,
`superseded_dispatch_remains_historical_searchable`,
`superseded_dispatch_claim_still_rejected`.

## Queue / recovery outcomes

`queue_baseline_job_complete_counts`, `queue_baseline_header_metadata`,
`queue_mixed_state_aggregates`,
`queue_multiple_observations_not_double_counted`,
`queue_spool_acceptance_not_physical_confirmation`,
`queue_replacement_relationship_exposed`,
`queue_attempt_history_replacement_link`,
`queue_unknown_requires_recovery`, `queue_recovery_only_filter`,
`queue_attempt_error_reason_visible`,
`queue_resolved_unknown_not_recovery`, `queue_failed_safe_count`,
`queue_cancelled_count`, `queue_attempt_history_state_and_error`,
`queue_equal_timestamp_pagination_deterministic`,
`queue_pagination_end_empty`, `queue_filter_job_id`,
`queue_filter_dispatch_number`, `queue_filter_request_uuid`,
`queue_filter_date_range`, `queue_filter_state`, `queue_filter_requester`,
`queue_invalid_filter_rejected`, `queue_missing_job_detail_empty`,
`queue_attempt_detail_pagination`, `queue_empty_page`,
`queue_concurrent_uncommitted_change_isolation`.

## Binding outcomes

`binding_single_active_discovery`, `binding_metadata_identity_stock`,
`binding_exact_read_active`, `binding_multiple_approved_discovery`,
`binding_pagination_tie_breaker`, `binding_invalid_inputs_rejected`,
`binding_revoked_excluded_from_active`, `binding_revoked_state_exposed`,
`binding_revoked_enqueue_rejected`,
`binding_profile_revision_mismatch_stale`,
`binding_profile_hash_mismatch_stale`.

## Repeated affected P05-B/P05-D regressions (separate count 9)

`p05b_idempotent_replay`, `p05b_changed_fingerprint_conflict`,
`p05b_status_reader_compatible`, `p05b_observation_append_only`,
`p05d_claim_v2_compatible`, `p05d_read_v2_compatible`,
`p05d_attempt_state_compatible`, `p05d_recovery_list_compatible`,
`p05d_unknown_reconcile_release_still_works`.

## Interpretation

These are isolated native SQL/transaction outcomes against disposable copies
only. They do not establish Delphi/FireDAC adapter compilation, parameter/BLOB
binding, DUnitX execution, VCL visual/DPI behavior, LAN, Windows printer
backend or physical output. Production printing remains disabled.


## Existing P05-D-R1 harness rerun

The existing isolated harness was also rerun unchanged to confirm preserved
001-013 contracts after adding 014:
`python -X utf8 -B tests/integration/qualify_p05d_r1.py "<verified-5.0.4-ref.zip>"`.
Exit **0**; **76 new013 + 9 regression outcomes PASS**; private isolated server
127.0.0.1:62073, cleanup verified. Capture:
`%TEMP%/p05fr1-p05d-regression-native.txt`, SHA-256
`65D42E37AD39483E7788EC623A1C99452CC48ED68D9E887CF5C18EB87FFC9788`.

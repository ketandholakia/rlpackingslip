# P05-F-R2 isolated native qualification

Date: 2026-12-22. Qualifier:
`tests/integration/qualify_p05f_r2.py`.
Verified private Firebird archive:
`C:\Users\ketan\AppData\Local\Temp\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip`
SHA-256:
`e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a`.

## Command and isolation

Command:

```text
.\.venv\Scripts\python.exe -X utf8 -B tests\integration\qualify_p05f_r2.py "C:\Users\ketan\AppData\Local\Temp\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip"
```

Final run exit **0**. Disposable root:
`C:\Users\ketan\AppData\Local\Temp\RLqueue_R3_fr6sphpy`;
private server PID `23572`, loopback `127.0.0.1:50617`, engine 5.0.4.
Private security database and databases were created under that root only;
cleanup stopped the private server and verified the shared Firebird snapshot
unchanged. No shared/production Firebird, Delphi compiler/DUnitX, FireDAC
runtime, printer/spooler/USB or physical print occurred.

Result:
**45 new015 outcomes + 9 separately counted P05-B/P05-D regression outcomes
PASS; 0 failed/skipped.**

## Fresh and upgrade outcomes

- `fresh_001_015_ledger`, `migration_015_checksum_ledger`,
  `migration_015_procedure_valid`, `legacy_procedures_retained_valid`.
- `grant_role_operator_status`, `grant_role_supervisor_status`,
  `grant_no_agent_admin_public_status`, `no_broad_base_table_role_dml`,
  `status_procedure_scoped_grants_only`.
- `precommit_rollback_015`, `injected_failure_rollback_015`,
  `upgrade_014_015_ledger`, `upgrade_preserves_immutable_and_queue_data`,
  `upgrade_015_procedure_valid`, `legacy_014_reader_compatible`,
  `upgrade_status_reader_callable`.

Fresh 001-015 DB GUID: `{38C4E6BC-A36D-4609-980D-B9E7E924C2A3}`.
Genuine 014-to-015 backup/restore copy GUID:
`{B70E2E60-502E-406E-B959-C4ECF634BAB9}`. Pre-commit rollback and injected
failure leave ledger 14 and no 015 procedure; successful upgrade reaches
ledger 15/checksum and preserves immutable/queue/approval/agent fingerprint.

## Authorization outcomes

`status_denies_agent_admin_ordinary_unmapped`,
`status_disabled_operator_denied`,
`status_operator_and_supervisor_allowed`,
`status_roles_have_no_direct_table_select`,
`status_roles_have_no_direct_table_dml`,
`status_invalid_binding_and_epoch_rejected`,
`status_null_parameters_treated_as_unset`.

Authenticated Firebird role/principal checks returned expected SQLSTATE `28000`
no permission for agent/admin/ordinary/unmapped, `RL_ACCESS_DENIED` for a
disabled operator, direct table denial for operator/supervisor, and
`RL_INVALID_INPUT` for malformed binding/epoch.

## Operational semantics outcomes

`status_baseline_queue_open`, `status_baseline_restore_epoch_valid_match`,
`status_baseline_agent_authorized_never_observed`,
`status_baseline_binding_and_profile_approved`,
`status_process_only_qualification_not_inferred`,
`status_no_secret_or_epoch_or_binding_hash_exposed`,
`status_read_only_does_not_mutate_state`,
`heartbeat_current_observed_from_db_time`,
`heartbeat_current_does_not_imply_printer_ready`,
`heartbeat_stale_detected`, `heartbeat_future_clock_anomaly`,
`agent_unauthorized_when_inactive`,
`queue_held_and_administrative_category`,
`restore_rotate_sets_restore_hold`,
`restore_epoch_mismatch_fails_valid_match`,
`restore_release_opens_queue`,
`unresolved_unknown_requires_recovery`,
`reconciled_release_clears_recovery`,
`unknown_binding_hash_returns_missing`.

Heartbeat stale/future checks construct UTC server-time expressions matching
the procedure's DB-server UTC computation (not the client/local timestamp).
The baseline shows queue OPEN, binding/profile APPROVED, agent authorized but
heartbeat never observed, and stock/backend/printer `UNKNOWN` unavailable.
Heartbeat current still leaves printer `UNKNOWN`; future heartbeat is
`CLOCK_ANOMALY`; stale heartbeat is `HEARTBEAT_STALE`; inactive agent is
`UNAUTHORIZED`; queue held/restore/recovery states separate correctly; missing
binding returns MISSING; output does not contain epoch value or binding hash or
secret terms; repeated status calls do not mutate DB fingerprint.

Binding-specific DB outcomes:
`binding_profile_revision_mismatch`, `binding_profile_hash_mismatch`,
`binding_revoked_state` (MISMATCHED/STALE/REVOKED states respectively).

## Separately counted affected regressions

`p05b_idempotent_replay`, `p05b_changed_fingerprint_conflict`,
`p05b_status_reader_compatible`, `p05b_observation_append_only`,
`p05d_claim_v2_compatible`, `p05d_read_v2_compatible`,
`p05d_attempt_state_compatible`, `p05d_recovery_list_compatible`,
`p05d_unknown_reconcile_release_still_works` all PASS against migration 015.

Summary line: `P05F_R2_SUMMARY new015=45 regression=9`.

No Delphi/FireDAC/Visual/hardware PASS is claimed; native SQL qualification is
disposable and separate from endorsed production deployment.

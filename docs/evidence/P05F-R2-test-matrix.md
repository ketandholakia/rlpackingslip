# P05-F-R2 test matrix and inventory

Date: 2026-12-22. All authored tests remain unexecuted; no Delphi compiler,
DUnitX, FireDAC runtime, VCL visual runtime or physical print acceptance is
claimed. Static/source checks and isolated native Firebird SQL qualification
are recorded separately.

## Inventory

| Fixture | File | New authored methods | Focus |
|---|---|---:|---|
| `TPrintOperationalStatusTests` | `tests/unit/RL.PrintOperationalStatusTests.pas` | 33 | Snapshot/state codes, safe text, heartbeat boundary/missing/future/clock/conflict/timeout, queue open/held/recovery/restore/unavailable, restore epoch, agent authorization, binding approval/revoked/stale/mismatch/change, profile/stock/backend/printer, production policy, fail-closed preflight |
| `TPrintStatusControllerTests` | `tests/unit/RL.PrintStatusControllerTests.pas` | 15 | Reader injection/constructor, success normalization, permission denied, DB unavailable, sanitized exception, cancelled/changed token stale rejection, failure-after-success stale retention, missing observed time contract gap, authorization/same-auth invalidation, local binding change, bounded backoff/reset, busy rejection |

New total: **48**. Preserved prior **732** authored methods (675 unit + 57
integration) -> **780 authored methods (723 unit + 57 integration)**, zero
executed/discovered. `tests/unit/RadheFoundationTests.dpr` registers both new
fixtures and its pass-count guard is updated to `723`.

`tests/qualification/RL.PrintCenterTestDoubles.pas` adds
`TPrintCenterTestStatusReader` (recorded calls, last binding/epoch, optional
callback and exception injection) with no VCL/FireDAC/Firebird/Windows API or
sleep dependency.

## Requirement traceability

| Requirement | Unit/static evidence | Native evidence |
|---|---|---|
| Preserve 732 prior methods and register new meaningful tests | Foundation fixture registration; existing fixture counts unchanged; 48 new methods across two new fixtures | Not applicable (native harness separate) |
| Heartbeat state/freshness from DB server time, boundary/missing/future/conflict/timeout | `HeartbeatAtTimeoutBoundaryIsCurrent` (`<=20`), `HeartbeatBeyondTimeoutBoundaryIsStale` (`>20`), `HeartbeatNeverObservedBlocks`, `HeartbeatFutureTimestampIsClockAnomaly`, `HeartbeatServerAgeConflictIsUnknown`, `HeartbeatInvalidTimeoutBlocks`, `HeartbeatAgeCalculatorRejectsInvalidTimestamps` | `status_baseline_agent_authorized_never_observed`, `heartbeat_current_observed_from_db_time`, `heartbeat_stale_detected`, `heartbeat_future_clock_anomaly`, `agent_unauthorized_when_inactive` |
| Heartbeat does not imply printer readiness | `HeartbeatDoesNotImplyPrinterReadiness`, qualified/unknown process tests | `heartbeat_current_does_not_imply_printer_ready`, `status_process_only_qualification_not_inferred` |
| Queue readiness/open does not imply approval; held/recovery/restore/gate | `QueueOpenDoesNotImplyBindingApproval`, `QueueHeldBlocks`, `QueueRecoveryRequiredBlocks`, `QueueRestoreHoldBlocks`, `QueueGateUnavailableBlocks` | `status_baseline_queue_open`, `queue_held_and_administrative_category`, `restore_rotate_sets_restore_hold`, `unresolved_unknown_requires_recovery`, `reconciled_release_clears_recovery` |
| Restore epoch present/valid/match mismatch fail-closed | `RestoreEpochMissingBlocks`, `RestoreEpochMismatchBlocks` | `status_baseline_restore_epoch_valid_match`, `restore_epoch_mismatch_fails_valid_match`, `restore_release_opens_queue` |
| Binding/profile approval/revocation/staleness/mismatch/change | `MissingExpectedBindingBlocks`, `BindingChangedDuringRefreshBlocks`, `BindingRevokedBlocks`, `BindingStaleBlocks`, `BindingProfileMismatchBlocks`, `ProfileNotApprovedBlocks` | `status_baseline_binding_and_profile_approved`, `binding_profile_revision_mismatch`, `binding_profile_hash_mismatch`, `binding_revoked_state`, `unknown_binding_hash_returns_missing` |
| Authorization/actor/role/principal server-side; no direct table exposure | `PermissionDeniedWithoutAuthorizationSkipsReader`; static validator role/grant checks | `status_denies_agent_admin_ordinary_unmapped`, `status_disabled_operator_denied`, `status_operator_and_supervisor_allowed`, `status_roles_have_no_direct_table_select`, `status_roles_have_no_direct_table_dml` |
| Stale generation/token/session/binding/disconnect/incomplete fail-closed | `ConstructorRejectsNilReader`, `ExceptionReturnsSanitizedUnavailable`, `CancelledTokenRejectedBeforeRead`, `TokenChangedDuringReadRejected`, `FailureAfterSuccessKeepsSnapshotStale`, `MissingObservedUTCMapsContractGap`, `AuthorizationChangeInvalidatesSnapshot`, `SameAuthorizationDoesNotInvalidate`, `LocalBindingChangeInvalidatesSnapshot`, `BusyRejectedDuringRefresh` | `status_read_only_does_not_mutate_state`, `status_no_secret_or_epoch_or_binding_hash_exposed`, plus reader exception/authorization native SQL denials |
| Bounded refresh backoff | `BackoffGrowsAndIsBounded` (5/10/20/40/60s cap), `SuccessResetsBackoffAndFailures` | Poll behavior is source/unit only (no VCL runtime) |
| UI compact status, readable text, manual/auto, diagnostics, shutdown, no selection disruption, DPI/theme | Static checks in `tools/validate_p05f_r2.py` and [UI integration](P05F-R2-ui-integration.md) | Not executable in native SQL; deferred VCL run |
| Production policy disabled and submission authoritative | `ProductionPolicyDisabledBlocks`, `ProductionPolicyQualificationRequiredState`, `ProductionPolicyEligibleState`; static DPR/policy checks | Regression status/enqueue compatibility; production DPR unchanged disabled |

## Native qualification separate counts

`tests/integration/qualify_p05f_r2.py` is a Python harness, not Delphi test
methods; its **45 new015 + 9 regression outcomes** are recorded in
[native qualification](P05F-R2-native-qualification.md) and are not counted in
the 780 authored Delphi inventory. No skipped, flaky or simulated evidence is
reported as Delphi/runtime/hardware PASS.

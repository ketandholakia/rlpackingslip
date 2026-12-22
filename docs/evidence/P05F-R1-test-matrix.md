# P05-F-R1 test matrix and inventory

Date: 2026-12-22. Source-authored tests remain **zero Delphi methods executed
or discovered**. No visual, runtime, database-driver or hardware acceptance is
claimed from source presence. Native SQL outcomes are reported separately in
[P05F-R1 native qualification](P05F-R1-native-qualification.md).

## Inventory

Prior **684 authored methods** (627 unit + 57 integration; P05-F preserved) were
preserved. P05-F-R1 adds **48 new unit methods**:

| Fixture | Methods | Coverage |
|---|---:|---|
| `RL.PrintCenterQueueReaderTests.pas` | 18 | Queue repository reader pass-through/validation (negative job/cursor, malformed UUID, invalid state, oversized/order inconsistency, DB failure), complete header/aggregate DTO preservation, detail cursor/max rows/attempt mapping, missing job non-leak, oversized/unordered attempts, controller refresh reentrancy, cursor forwarding, permission change, disconnect/reconnect |
| `RL.PrintCenterSearchProductTests.pas` | 12 | Server-side dispatch-number forwarding/trim/validation/no client filter, before-ID/historical criteria, historical snapshot display in product/box rows, missing historical code/name unavailable markers, missing code vs issued label name distinction, stable ProductID selection, repeated product snapshot display, immutable proof label consistency, refresh persistence |
| `RL.PrintCenterBindingTests.pas` | 18 | No reader unavailable, one/multiple binding discovery without auto-selection, include-inactive/cursor, oversized page validation, invalid/missing/revoked/stale selection rejection, caller-flag distrust, admin role denial, profile mismatch, stock mismatch, revocation after selection submission block, explicit revalidation revocation/stale detection, discovery/read failure mapping |
| **Total new** | **48** | All deterministic/source-only; no `Sleep`/hardware/mock in production |

Current unique authored inventory: **732 = 675 unit + 57 integration**.
`tests/unit/RadheFoundationTests.dpr` registers all three new fixtures and
guards `Results.PassCount <> 675`. Test doubles remain only under
`tests/qualification/` (`RL.PrintCenterTestDoubles.pas`).

## Requirement traceability (requested Task 10 matrix)

| Area | Delphi source methods | Native SQL evidence |
|---|---|---|
| Queue empty/single/mixed-state/aggregates/multiple observations/linked replacements/pagination/equal timestamps/missing/UNKNOWN/physical separation | QueueReader 1-18 + existing P05-F queue tests | `queue_empty_page`, `queue_baseline_*`, `queue_mixed_state_aggregates`, `queue_multiple_observations_not_double_counted`, `queue_replacement_relationship_exposed`, `queue_attempt_history_replacement_link`, `queue_equal_timestamp_pagination_deterministic`, `queue_unknown_requires_recovery`, `queue_spool_acceptance_not_physical_confirmation`, etc. |
| Queue unauthorized/cross-user/supervisor/concurrent | QueueReader 16-17 + Binding role tests | `new_readers_deny_agent_admin_ordinary`, `operator_*`, `second_operator_*`, `supervisor_*`, `queue_concurrent_uncommitted_change_isolation` |
| Search exact/partial/beyond page/empty/invalid/historical/superseded/unauthorized | SearchProduct 1-5 | `search_exact_dispatch_number`, `search_partial_case_insensitive`, `search_matches_beyond_first_page`, `search_empty_number_bounded_100`, `search_invalid_inputs_rejected`, `search_historical_closed_dispatch`, `superseded_dispatch_*`, `search_unauthorized_role_denied` |
| Historical products rename/identity/missing code/repeated/proof consistency | SearchProduct 6-12 | `historical_product_snapshot_exposed`, `historical_product_identity_preserved`, `master_rename_does_not_rewrite_historical_product`, `missing_historical_product_fields_returned_unavailable`, `missing_code_with_label_snapshot_distinguishable`, `historical_proof_unchanged_after_master_rename` |
| Bindings none/one/multiple/revoked/profile mismatch/stock mismatch/stale/role/revocation after selection | Binding 1-18 | `binding_single_active_discovery`, `binding_multiple_approved_discovery`, `binding_revoked_*`, `binding_profile_revision_mismatch_stale`, `binding_profile_hash_mismatch_stale`, `binding_revoked_enqueue_rejected` |
| UI controller stale/reentrancy/closure/selection preservation/permissions/reconnect/disabled gate/no accidental submission | Existing P05-F stale/submit tests + QueueReader 9-17 + SearchProduct 12 + Binding 12-15 | Source-only; native SQL does not qualify VCL/thread behavior |

## Explicit exclusions

Delphi 12 Win64 compile/DUnitX execution, VCL visual/DPI/keyboard/accessibility,
real FireDAC runtime, LAN/restore, physical TSC TTP-384MT USB/spooler output,
P05-G and P06 import remain deferred. Native SQL PASS is not a Delphi runtime or
physical acceptance claim.

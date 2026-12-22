# P05-F-R2 forward migration 015

Date: 2026-12-22. File:
`database/015_protected_print_operational_status.sql`.
SHA-256:
`96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.

## Catalog and package

- `database/baseline-p05f-r2.json` has 15 entries. Its first 14 entries equal
  `database/baseline-p05f-r1.json`; migrations 001-014 remain byte-identical.
- `RL.MigrationManifest` adds `OperationalStatusMigrationFile`/SHA-256 and
  `CurrentMigrationManifest` `SetLength(Result, 15)` with version 15 entries.
- `RL.PackagedMigrationSource.ReadMigration(15)` reads the pinned 015 file.
- `database/README.md` records 015 as current extension and prior 014 remains
  historical/compatible.

## SQL added

One procedure, `RL_PRINT_OPERATIONAL_STATUS_V1(P_BINDING_HASH VARCHAR(64),
P_EXPECTED_EPOCH VARCHAR(36))`, `SQL SECURITY INVOKER`, returning bounded
operational status fields described in
[the status contract](P05F-R2-status-contract.md). It validates caller role
and active application user via `RL_REQUIRE_DISPATCH_ACTOR`, validates safe
input shapes, reads queue gate/recovery/restore audit state, agent and
principal authorization/heartbeat state, binding/profile approval state, and
returns explicit unavailable/unknown process-only stock/backend/printer
qualification.

Procedure-scoped grants added by 015:

- `USAGE` on exception `RL_INVALID_INPUT`.
- `EXECUTE` on `RL_REQUIRE_DISPATCH_ACTOR`.
- `SELECT` on `RL_QUEUE_GATE`, `PRINT_AGENT`, `APP_USER`, `PRINT_ATTEMPT`,
  `RL_PRINT_DECISION`, `AUDIT_EVENT`, `RL_PRINT_APPROVAL`,
  `RL_ISSUE_CONTEXT`, `PRINTER_PROFILE` to the procedure only.
- `EXECUTE` on `RL_PRINT_OPERATIONAL_STATUS_V1` to roles `RL_OPERATOR`,
  `RL_SUPERVISOR` only.

No direct table `SELECT`/`INSERT`/`UPDATE`/`DELETE` grant is given to an
application role, user or `PUBLIC`; no agent-only procedure is exposed; there
is no DDL/table change and no DML in the procedure body.

## Apply/recovery contract

Apply 015 and its `schema_migration` ledger row atomically in one ordinary
transaction under the verified owner backup/maintenance contract used for prior
forward migrations. A pre-commit rollback or injected failure leaves ledger 14
and no 015 procedure. On uncertain commit, reconnect and reconcile the exact
ledger/checksum; never delete ledger rows or retry an ambiguous submission.
Restore the verified pre-015 backup to a new alias if recovery is required.

## Native qualification summary

Isolated disposable Firebird 5.0.4 qualification (verified archive SHA-256
`e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a`) reported
**45 new015 outcomes + 9 separately counted P05-B/P05-D regressions PASS, 0
failed/skipped**, including:

- fresh 001-015 ledger/checksum/procedure/legacy compatibility and grant checks;
- genuine 014-to-015 backup/restore upgrade, pre-commit rollback and injected
  failure rollback preserving ledger 14 and prior data;
- upgrade preserves immutable/queue/approval/agent fingerprint and 014 reader
  compatibility; status reader callable after upgrade;
- authenticated operator/supervisor allow, agent/admin/ordinary/unmapped no
  permission, disabled actor `RL_ACCESS_DENIED`, direct table access denied,
  invalid input rejected, null parameters treated unset;
- heartbeat current/stale/future/clock anomaly, inactive agent unauthorized,
  queue held/restore rotate/mismatch/release, unresolved UNKNOWN recovery
  reconcile/release, process-only qualification unknown, secret/epoch/hash
  non-exposure, read-only state fingerprint and binding mismatch/stale/revoked.

Native SQL outcomes are not Delphi compile, DUnitX, UI or physical acceptance.
Details: [native qualification](P05F-R2-native-qualification.md) and
[security grant matrix](P05F-R2-security-grant-matrix.md).

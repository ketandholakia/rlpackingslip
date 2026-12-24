# P05-F-R2 security and effective grant matrix

Date: 2026-12-22. Migration:
`database/015_protected_print_operational_status.sql`.
Qualification: isolated, authenticated, loopback-only Firebird 5.0.4 with a
private security database; no shared/production Firebird. Native SQL results
are not Delphi runtime acceptance.

## Role / principal matrix

| Effective principal | `RL_PRINT_OPERATIONAL_STATUS_V1` | Direct base-table SELECT/DML | Sensitive fields (tokens/credentials/session/config/fence) |
|---|---|---|---|
| Operator (`RL_OPERATOR`, active `APP_USER`) | Allowed; own/global operational status flags only | Denied (no role/table grant) | Not returned |
| Supervisor (`RL_SUPERVISOR`, active `APP_USER`) | Allowed | Denied (no role/table grant) | Not returned |
| Disabled operator | Denied `RL_ACCESS_DENIED` | Denied | N/A |
| Agent (`RL_AGENT`) | No permission | Denied | N/A |
| Administrator (`RL_ADMIN`) | No permission | Denied | N/A |
| Ordinary/unmapped principal | No permission | Denied | N/A |
| PUBLIC / role inheritance | No grant | No grant | N/A |

Native checks recorded expected SQLSTATE `28000`/`no permission` for
agent/admin/ordinary/unmapped, `RL_ACCESS_DENIED` for disabled operator,
`RL_INVALID_INPUT` for malformed binding/epoch, and direct SELECT/DELETE denial
for operator/supervisor against protected tables. Null/blank parameters are
accepted as unset and return explicit missing-binding state.

## Procedure-scoped grants in migration 015

- `GRANT USAGE ON EXCEPTION RL_INVALID_INPUT TO PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1;`
- `GRANT EXECUTE ON PROCEDURE RL_REQUIRE_DISPATCH_ACTOR TO PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1;`
- `GRANT SELECT ON <table> TO PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1;` for
  `RL_QUEUE_GATE`, `PRINT_AGENT`, `APP_USER`, `PRINT_ATTEMPT`,
  `RL_PRINT_DECISION`, `AUDIT_EVENT`, `RL_PRINT_APPROVAL`,
  `RL_ISSUE_CONTEXT`, `PRINTER_PROFILE`.
- `GRANT EXECUTE ON PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1 TO ROLE RL_OPERATOR, ROLE RL_SUPERVISOR;`

There are no role/user/PUBLIC table grants, no `INSERT`/`UPDATE`/`DELETE`
grants, no agent-only procedure exposure, and no direct business-table access
from the Delphi adapter or VCL form.

## Security and privacy safeguards

- **Server-side identity/role validation:** `RL_REQUIRE_DISPATCH_ACTOR` checks
  `CURRENT_ROLE` and active `APP_USER` row; role/profile validation in the
  adapter is defense in depth only.
- **Read-only invoker procedure:** `SQL SECURITY INVOKER`, no DML or dynamic SQL,
  only parameterized reads; explicit read-only worker transaction and rollback
  on every path in `RL.FireDACPrintOperationalStatus`.
- **No secret leakage:** output selects no fence token, password/credential,
  agent capability payload, raw session identifier, profile JSON, security
  configuration or principal ID. `SAFE_REASON_CODE` is allowlisted uppercase;
  `SAFE_DETAIL` is fixed/bounded operational text. The adapter never copies raw
  exception messages into UI status detail.
- **Bounded host display:** only designated `PRINT_AGENT.HOST_NAME` is exposed
  as display text (bounded/control-character-sanitized); no IP/path/config or
  credential data is selected.
- **Caller cannot assert approval:** binding/profile state is derived from
  live approval/context/profile rows and SHA-256 hash/revision comparisons;
  caller supplies only optional binding hash and expected epoch for comparison.
- **Restore epoch value not echoed:** output carries presence/valid/match flags
  only, not the epoch string.
- **Production unchanged:** production DPR still uses
  `DefaultPrintCenterProductionPolicy` (all false) and default unavailable
  binding; status reader capability does not enable submission/printing.

Prior grant policy from migrations 001-014 remains preserved; 015 does not
modify 014 or earlier files. Details:
[migration 015](P05F-R2-migration-015.md) and
[status contract](P05F-R2-status-contract.md).

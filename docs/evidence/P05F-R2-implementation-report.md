# P05-F-R2 implementation report

Date: 2026-12-22. Branch:
`codex/phase-05f-r2-agent-operational-status`.
Base checkpoint:
`2648c220ff2efafc410a3b88472ce089ebccb1f0`
(`feat(p05f-r1): add protected print center readers and migration 014`).

## Delivered source

- **Forward migration 015**:
  `database/015_protected_print_operational_status.sql` (SHA-256
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`) adds
  read-only invoker `RL_PRINT_OPERATIONAL_STATUS_V1` with procedure-scoped
  grants and operator/supervisor execute only. `database/baseline-p05f-r2.json`
  extends the preserved 14-entry P05-F-R1 catalog; `RL.MigrationManifest.pas`
  and `RL.PackagedMigrationSource.pas` map version 15.
- **Application status/readiness**:
  - `src/application/RL.PrintOperationalStatus.pas`: snapshot/outcome and
    separated state enums, safe text/code helpers, typed
    `IPrintOperationalStatusReader`.
  - `src/application/RL.PrintReadiness.pas`: pure evaluator separating database,
    agent heartbeat/authorization, queue/recovery/restore, binding/profile,
    stock, backend, printer and production policy; computes heartbeat age from
    DB server observation time and emits blocker codes/messages. Preflight is
    informational and fail-closed.
  - `src/application/RL.PrintStatusController.pas`: generation token stale
    rejection, session/authorization/binding invalidation, sanitized error
    outcomes, failure-after-success stale retention, bounded backoff (5s to
    60s).
- **FireDAC adapter**:
  `src/infrastructure/RL.FireDACPrintOperationalStatus.pas` with verified
  operator/supervisor profile check, own read-only worker transaction/factory,
  parameterized call to `RL_PRINT_OPERATIONAL_STATUS_V1`, null/timestamp/flag
  mapping, bounded error-code classification and rollback on all paths; no
  direct table DML/query or raw exception propagation.
- **Print Center VCL integration**:
  `src/presentation/RL.PrintCenterForm.pas` adds compact code-created
  DPI-scaled operational status panel (text labels for database, agent,
  heartbeat, queue, binding, profile/stock, backend/printer, overall preflight,
  blocker, last observation, stale indicator), manual refresh, expandable
  read-only diagnostics memo, bounded background timer/backoff, stale-token
  rejection, cancellation/close safeguards and independent work through the
  existing single background worker. No selection mutation, no VCL-thread DB
  access and no custom theme/DPI regression.
- **Production composition**:
  `src/app/RadheLabels.dpr` creates the status reader/controller and passes it
  via the new three-argument `Configure` overload. Production retains
  `DefaultPrintCenterProductionPolicy` (all false) and default unavailable
  binding; submission/confirmation gates are unchanged.
- **Tests**:
  `tests/unit/RL.PrintOperationalStatusTests.pas` (33) and
  `tests/unit/RL.PrintStatusControllerTests.pas` (15), plus test double
  `TPrintCenterTestStatusReader`; registered in `RadheFoundationTests.dpr` with
  guard 723. All 732 prior methods preserved -> **780 authored (723 unit + 57
  integration), zero executed**.
- **Native harness and evidence**:
  `tests/integration/qualify_p05f_r2.py`; **45 new015 outcomes + 9 separately
  counted affected regressions PASS** on isolated disposable Firebird 5.0.4.
  Added required R2 evidence docs and ADR-025; updated backlog, compatibility,
  P05 plan/test matrix, Print Center authorization/risk/deferred registers and
  database README. Prior validators updated for cumulative inventory/manifest
  version without weakening their historical checks.

## Gap resolution summary

1. **Live agent health/designated host gap**: server-side protected reader
   exposes heartbeat UTC/age/state, authorization flags, safe host display and
   timeout; no fabricated online/ready state.
2. **Queue/restore/recovery operational readiness**: separates database
   connection, queue open/held/recovery/restore, unresolved `UNKNOWN` and
   restore epoch mismatch; does not imply binding/profile approval.
3. **Binding/profile operational state**: derives approved/missing/revoked/
   stale/mismatched from live tables and hash/revision comparisons.
4. **Process-only backend/printer/stock transparency**: explicitly reports
   unavailable/unknown rather than inferring from heartbeat; physical output
   remains separate from spool acceptance.
5. **UI lifecycle**: compact text status, manual/auto refresh with backoff,
   diagnostics, stale indicators, stale-result rejection and safe shutdown.

## Verification and deferred runtime

Static validation results, link checks and changed-file inventory are recorded
in [P05F-R2 exit review](P05F-R2-exit-review.md). No Delphi compiler/DUnitX,
toolchain discovery, shared/production Firebird, real printer/spooler/USB or
physical print, service/startup registration, production enablement, P05-G/P06
or R2 commit/push/merge occurred. Production printing remains disabled and
Delphi/VCL/visual/hardware qualification remains deferred.

# P05-F-R1 baseline review

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch at start: `codex/phase-05f-r1-protected-print-center-readers`.
HEAD: `3481f64c39105cec00dedfbb6a9011c975cf1b95`
(`feat(p05f): add Print Center UI and operator workflow`).
P05-E checkpoint base: `de1e73c6bffad37e75a662393160548b20f9c926`.

## Starting repository state

- Working tree clean at assignment start; expected P05-F commit present on the
  dedicated P05-F-R1 branch.
- Accepted migrations 001-013 pinned and byte-identical; no migration 014.
- Existing P05-F source/evidence reviewed:
  `RL.PrintCenterModels`, `RL.PrintCenterQueue`, `RL.PrintCenterController`,
  `RL.PrintCenterForm`, `RL.PrintRequestTypes`, `RL.PrintRequests`,
  `RL.FireDACPrintRequests`, P05F exit/implementation/queue/auth/recovery/risk
  evidence and ADR-023.
- Existing database migrations 001-013, protected procedures, grants,
  triggers, immutable issued snapshots, queue state machine, dispatch
  lifecycle and packaging/manifest contracts reviewed as source.
- Authored Delphi test inventory: **684 methods = 627 unit + 57 integration**,
  zero executed. No Delphi compiler/DUnitX execution is authorized in this
  phase; toolchain discovery remains paused.

## Confirmed contract gaps to remediate

| Gap | Existing capability | Missing capability | Required change |
|---|---|---|---|
| 1. Queue monitor | `RL_PRINT_STATUS(P_JOB,P_AFTER)` known-job attempt rows; `PRINT_JOB`/`PRINT_ATTEMPT`/`PRINT_OBSERVATION`/`RL_PRINT_DECISION` stored data | No operator/supervisor bounded job list/header/aggregates, filters, error/reason or observation-aware counts; agent-only `RL_PRINT_ATTEMPT_STATE`/`RL_PRINT_RECOVERY_LIST` not for clients | Versioned selective queue list and attempt readers with ownership filters, aggregates, keyset pagination, least privilege |
| 2. Dispatch number search | `RL_SEARCH_DISPATCHES` date/customer/PO/product/state/BeforeID/ExactUUID and deterministic page | No dispatch-number parameter; P05-F filtered only the returned page client-side | Forward search V2 adding trimmed literal substring number filter, preserving V1/paging/history/state eligibility |
| 3. Historical product display | `DISPATCH_ITEM.PRODUCT_CODE_SNAPSHOT`, `LABEL_NAME_SNAPSHOT`, `UNIT_NAME_SNAPSHOT` captured by draft save and frozen by issue trigger; proof snapshot label name | `RL_READ_ISSUED_CATALOG_V1` exposes only `PRODUCT_ID`; no historical code/name in catalog payload | Versioned issued catalog reader exposing frozen snapshots; no mutable master fallback; explicit unavailable legacy fields |
| 4. Approved binding discovery | `RL_PRINT_APPROVAL` + `RL_ISSUE_CONTEXT` + `PRINTER_PROFILE`; `RL_READ_PRINT_BINDING_V1` requires caller-supplied dispatch UUID + binding hash | No protected list/exact metadata reader; P05-F production used unavailable default binding | Read-only discovery/exact readers with safe metadata, active/revoked/stale validation and procedure-scoped grants |
| 5. Live agent status (documented limitation) | Queue gate and agent rows exist internally | No operator/supervisor live heartbeat/designated-host status contract requested in this phase; UI must not fabricate Ready/Online | Keep explicit unavailable/contract-gap display; not fabricated in this phase |
| 6. Dispatch history product name schema | No separate mutable product-name column; label name is the captured product display label | Prospective new snapshot columns not authorized beyond reader remediation | Preserve existing immutable fields; document future issuance snapshot proposal separately |

## Scope guard

Authorized: P05-F checkpoint commit, migration 014 readers, Delphi/FireDAC/VCL
integration, added test source, isolated disposable native Firebird
qualification, static evidence updates. Boundaries preserved: no Delphi
compiler/DUnitX, no production/shared Firebird, no migrations 001-013 edits, no
direct business-table grants, no agent-only procedure exposure, no real
printer/spooler/USB/physical printing, no production enablement, no P05-G/P06,
no P05-F-R1 commit/push/merge. Production policy remains disabled.

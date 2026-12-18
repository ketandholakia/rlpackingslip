# Phase 1 Foundation exit review

## Baseline and scope

- Branch `phase-01-foundation`, local Phase 0 baseline `e975050`. This review covers the first Phase 1 source-only commit.
- Operator authorization covers conditional source-only development and a local Phase 1 commit after passing static checks. Delphi builds, DUnitX execution, and live Firebird, LAN and printer qualification are deferred. No push was performed.
- Static validation uses Git 2.56.1.windows.1 and Python 3.12.10 on the Windows checkout. Delphi 12 Athens and the retained Firebird 5 configuration remain target environments. Earlier P00/R1 loopback findings do not qualify these Phase 1 changes.

## Changes and requirements

| Backlog | Source and evidence | T01 acceptance status |
|---|---|---|
| RL-001 | Win64 desktop, print-agent and operator migration projects, layered source, and test entry points | Build, application startup and foundation acceptance pending |
| RL-102 | Migration 000 ledger, versions 001/002, checksum enforcement, transactional runner, FireDAC maintenance adapter, recovery-evidence provider and disposable fixture tests | Fresh and upgrade tests authored. DDL, rollback and recovery behavior still require live verification. |
| RL-103 | Native roles, object-specific grants, revision checks, immutable history guards and protected queue procedures. Source tests cover positive draft editing, role and active-account denials, immutable snapshot protection, stale fences and overlapping claims. | Permission enforcement, actual conflict behavior and all T01 outcomes pending |
| RL-104 | Verified FireDAC connection factory with Windows credentials, transport, role, database GUID and ledger checks | Connection compilation, timeout, reconnect and two-client LAN acceptance pending |
| RL-105 | Print-agent singleton, bounded heartbeat and rollback-only fenced claim probe with source tests | Cross-session mutex and live heartbeat/probe behavior pending. Durable claim-to-submission remains in the print phase. |

Changed file groups include `src/app`, `src/application`, `src/infrastructure`, `src/migrate`, `src/presentation`, `src/printagent`, `database`, `tests/unit` and `tests/integration`. Traceability and operational guidance are updated in the backlog, ADR-004, ADR-009, the compatibility matrix, the migration README and the [implementation plan](P01-implementation-plan.md).

## Integration evidence

The separate [Win64 T01 target](../../tests/integration/RadheT01Integration.dproj) has six authored cases. The [fixture and reporting instructions](../../tests/integration/README.md) require three disposable databases on an isolated loopback port. The race case checks rollback on disconnect, then uses two distinct open attachments and overlapping NOWAIT transactions. It checks same-row and different-row contention, one committed fence and audit record, and rejection of a stale finish token. It leaves one synthetic attempt in flight in that disposable database for inspection.

The suite has **zero executed cases** and no console or NUnit output for this increment. The [qualification runbook](P01-qualification-runbook.md) records the exact build, disposable Firebird and T01 commands and artifacts to collect after qualification is authorized.

Runbook review parsed all 12 PowerShell blocks without execution and checked the pinned source revision, four Win64 project paths, migration hashes, fixture aliases, six backup/restore pairs and evidence links. The runbook requires the approved Athens environment and separates fixture preparation from the checks that authorize proceeding.

Static source checks completed on this checkout:

| Command or check | Result |
|---|---|
| `python -B tools/validate_bundle.py` | Exit 0. Static bundle validation passed. |
| Inline Python source checks | Exit 0. Parsed four Win64 project files, resolved local Pascal unit links, matched six T01 declarations to the fixture, checked 22 synthetic insert statements against schema columns, and verified the scenario keys, shared migration source and pinned migration hashes. |
| `git -c core.whitespace=cr-at-eol diff --check` | Exit 0. Git reported working-copy line-ending notices. |

## Pre-commit source review

The shared FireDAC connector now explicitly rolls back active transactions on disconnect. FireDAC's documented default commits, which could persist an uncommitted claim or pending migration during cleanup. The connector explicitly opens existing databases with drop-on-disconnect disabled. The migration adapter disables automatic transaction start and stop before DDL and refuses to start if preflight left a transaction active. The T01 race case asserts that closing an uncommitted claim leaves the queue and audit unchanged before running the overlapping claims. [FireDAC disconnect behavior](https://docwiki.embarcadero.com/Libraries/Alexandria/en/FireDAC.Stan.Option.TFDTxOptions.DisconnectAction)

The pre-commit review reran the static bundle and source checks. The reviewed 48 files passed scope and file-type checks, Win64 project and Pascal reference checks, pinned migration hash and grant checks, and source checks for cleanup and overlapping claims. Qualification of the configured FireDAC behavior remains pending.

## Hardware and recovery

- No printer, spooler or physical acceptance exercise was performed. The T01 integration project does not link the print-agent entry point or backend.
- No database fixture was provisioned or opened. No backup, restore, rehearsal or migration was executed. The recovery-evidence checks in source do not establish that a backup is restorable.
- Toolchain verification, actual migration execution and commit behavior, live role enforcement, two-client LAN testing and printer qualification remain open. The conditional authorization did not waive these criteria.

## Decision

**BLOCKED for Phase 1 acceptance.** Conditional source-only development was authorized. Phase 1 exit approval and Phase 2 authorization remain pending.

When the operator authorizes qualification, verify the licensed Athens toolchain, prepare isolated fixtures with approved recovery evidence, execute T01 and capture actual results. Keep Phase 2 on hold until the exit review is approved.

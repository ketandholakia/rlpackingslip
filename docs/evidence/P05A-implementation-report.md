# P05-A implementation report

> [R1 exit review](P05A-R1-exit-review.md)
> This is the original source-stage report. R1 supersedes the original digest and counts with 5d162a1d224728fdb542962ea051cb18651c77cfbdb14bbc30dd558ed22a59b5, 116 blocks and 195 grant relationships. Native diagnostic testing is recorded separately.

Operator authorization on 2026-12-20 covered the local planning checkpoint and source for the protected database queue. The planning commit 66de9d9500af0eb011767c051f43fa88909d608b contains 13 paths, comprising ten P05 documents, accepted ADR-014, backlog and compatibility matrix. Its parent is b397ac22540b9ee6b824e79c9f6938f6609a919c. P05-A remains uncommitted on codex/phase-05a-protected-queue.

## Source delivered

[Baseline and plan](P05A-baseline-gap-analysis.md) inventories 001 through 008. Migration 009 SHA-256 is 14e425d7cdb79388d65c1f3bbc032e6ee681a5f2d5bb2db3215203c9a9d11813. Current manifest and package resolution include 009. T01 and T02 keep their older manifest prefixes. T03 uses the current manifest and requires a matching fixture. Its existing nine declared tests versus runner expectation of eight remains a separate earlier-suite discrepancy.

[Database contract](P05A-database-contract.md) covers selection, receipt identity, copy expansion, original and replacement uniqueness and qualification. [Transaction boundaries](P05A-transaction-boundaries.md) cover acknowledgment, control of uncertainty, backup, dry run and recovery. [Grant matrix](P05A-security-grant-matrix.md) enumerates all procedures, private helpers and role changes. The existing heartbeat and rollback diagnostic now read an externally approved RestoreEpoch from the local Database section. No durable worker or client UI was added.

## Static evidence

PowerShell 7.7.1 on Windows, Git 2.56.1.windows.2, Python 3.13.17, jsonschema 4.26.0. Get-Command reported dcc64 file version 29.0.55362.2017. No compiler invocation or entitlement verification. No isql on PATH.

| Command or review | Observed result |
|---|---|
| git status -sb, git rev-parse HEAD, git log -1 --format="%H %P %s" | Baseline and planning ancestry verified. The new implementation branch started clean. |
| python -B tools/validate_bundle.py | Initial default environment lacked jsonschema. With PYTHONPATH set to the existing temporary rl-p04-static-20901b1f16b948c69af49907a0348ba3 directory, planning and implementation checks exited 0. Five schema/fixture pairs, six packing cases and backlog, prompt and spec coverage succeeded. |
| python -B tools/validate_p05a.py | Exit 0. Nine ordered package mappings and SHA-256 entries. 001 through 008 byte-identical to Phase 4 git objects. 109 migration blocks, 20 procedures, three triggers and 188 individual grant relationships. Checked procedure and relation references, execution grants, agent revocations, role lists, fixture declarations, method definitions and runner registration. |
| Registration review | The initial check assumed a unit dproj. Corrected the check to use the existing unit dpr and the integration dpr/dproj pair. 13 pure and 36 Firebird methods registered. [Test matrix](P05A-test-matrix.md). |
| git diff --check | Initially reported CR characters on the three changed backlog lines. The CSV is CRLF in both index and worktree. Scoped cr-at-eol to backlog.csv while retaining trailing-space, EOF and indentation checks. Recheck exited 0. No CSV-wide normalization. |
| Inline Python source review | Checked UTF8, line endings, trailing spaces, local evidence links and balanced Delphi parentheses and brackets across tracked changes and untracked additions. Reviewed marker boundaries, fixed BMP header, grants and withheld production issue paths. |

Static analysis checks file structure and known dependencies only. It cannot establish Firebird metadata visibility inside transactional DDL, SQL syntax, effective nested invoker rights, native error codes, actual read consistency, timing, recovery or Delphi compilation. No DUnitX, database attachment, SQL fixture, migration, spooler, printer, login task or service ran.

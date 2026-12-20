# P05-A-R1 exit review

**P05-A-R1 BLOCKED — DATABASE REMEDIATION REQUIRED**

Planning checkpoint 66de9d9500af0eb011767c051f43fa88909d608b, branch codex/phase-05a-protected-queue. The original 26 uncommitted paths remain present. No staging, commit, push, merge, UI, P05-B, production issue activation, shared configuration, server user administration or printer action.

## Qualification decision

The accepted files cannot currently create a fresh database or a verified 008 upgrade source on the tested Firebird 5 engine. Both exact rehearsals stopped at migration 002. Isolating that defect exposed further blockers in 003 and 005. These files and their hashes remain untouched. The 009 corrections cannot resolve earlier failures.

| Evidence | Disposition |
|---|---|
| [Environment and exact install](P05A-R1-fresh-install.md) | Verified x86 tools and engine, matching local x64 client hash. No shared database access. Exact chains exited 1 and rolled back. Main qualification command exited 2 as designed. |
| [Block review](P05A-R1-native-sql-review.md) | Reviewed 109 starting blocks and seven additions. 009 was executed in one transaction on a diagnostic schema. Current SHA-256 5d162a1d224728fdb542962ea051cb18651c77cfbdb14bbc30dd558ed22a59b5. |
| [Upgrade and recovery](P05A-R1-upgrade-rehearsal.md) | Diagnostic backup restored, selected hashes preserved, collision rolled back and clean recovery verified. Genuine 008 upgrade remains blocked. |
| [Native and role results](P05A-R1-authorization-results.md) | 71 contract checks completed, 19 positive and 52 expected denials. 195 grant relationships verified including the original 188, plus four revocations. Embedded non-owner checks only. Authenticated service qualification blocked. |
| [Overlapping transactions](P05A-R1-concurrency-results.md) | Nine controlled races, verified committed effects and numeric conflict probes. |
| [Recovery safeguards](P05A-R1-recovery-review.md) | Open gate restored open. External isolation, hold, epoch rotation, old-work cancellation and supervised release exercised. No external I/O. |
| [Findings](P05A-R1-findings-register.md) | Scoped fixes for module locking permissions, UUID syntax and static parser parity. Three frozen-prefix blockers remain. |

The 13 pure and 36 Firebird Delphi tests remain authored and unexecuted. No Delphi, FireDAC, LAN, Windows spooler or physical acceptance can be inferred from SQL tests.

## Change inventory

The [original inventory](P05A-exit-review.md) lists all 26 starting paths. R1 changed database/009_protected_queue.sql, src/application/RL.MigrationManifest.pas, tools/validate_p05a.py, backlog.csv, docs/evidence/P00-compatibility-matrix.md and the seven original P05A evidence files. R1 added tests/integration/qualify_p05a.py, tests/integration/fixtures/t05a-r1-catalog.sql and the eight R1 documents listed here including this review. Total working tree inventory is 36 paths.

Static reruns used Python 3.13.17, python -B tools/validate_bundle.py with the existing isolated jsonschema 4.26.0 path, python -B tools/validate_p05a.py and git diff --check. All returned 0. The migration validator verified the nine ordered package entries, unchanged 001–008 Git bytes, 116 current blocks, 195 grants, four revocations and 49 Delphi registrations. New evidence links, case counts and unstaged paths were checked separately.

## Stop

A separately approved baseline repair strategy must address 002, 003 and transactional visibility at 005 without silently replacing accepted history. Rehearse the exact repaired chain, genuine 008 upgrade and recovery, then qualify isolated authorized server identities. No checkpoint is ready for approval.

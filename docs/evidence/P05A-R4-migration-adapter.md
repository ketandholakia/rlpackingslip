# R4 actual Delphi migration adapter

NOT EXECUTED. Exact active migrations 001–010 and the three 005 stage sources remain pinned and unchanged. Source validators for R2B/R3 passed. No migration SQL, checksum or native qualification harness was modified in R4.

Actual implementation targets are src/migrate/RadheMigrate.dpr/.dproj and the FireDAC migration target used by tests/integration/RadheT05AIntegration.dpr/.dproj. The historical method FreshThroughNine now uses CurrentMigrationManifest (ten versions); UpgradeEightPreservesProof uses prefix eight and the same current manifest. Both assert first apply and already-current restart, plus ledger compatibility; upgrade checks a frozen proof sentinel. Their historical names were preserved. These bodies were inspected, not run.

R4-04 identifies coverage work still required for actual adapter qualification: a real 009-to-010 upgrade, interruption before/after 005 metadata and during backfill, durable rollback/restart, contradictory/checksum stage rejection, uncertain commit reconciliation and concurrent FireDAC migration ownership. Sixteen staged tests use an injected in-memory session; they cannot establish those FireDAC outcomes. No native 005 process test was substituted.

Manual invocation of the existing tool is `RadheMigrate --apply <owner-profile.ini> <recovery-evidence.ini> <package-root> [--through <version>]`. Use only isolated target GUIDs in single-user mode with named-owner credentials, backup and dry-run recovery evidence. Stage/ledger inspection must precede any retry after termination or uncertain commit. Existing native results remain the comparison contract; runtime differences are currently unknown, not absent.


R4 execution date: 2026-12-20. Repository D:/github/RLpackingslip, branch codex/phase-05a-protected-queue, HEAD 66de9d9500af0eb011767c051f43fa88909d608b unchanged. No compiler, MSBuild build, Delphi executable, server, printer or spooler was executed for qualification. Prior R2B/R3 native evidence remains accepted; it was not repeated or used as Delphi evidence.

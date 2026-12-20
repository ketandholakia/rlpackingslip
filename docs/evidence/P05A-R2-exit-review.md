# R2 exit review

**P05-A-R2 PARTIALLY QUALIFIED — BASELINE COMPATIBILITY UNRESOLVED**

The expected exact active-baseline qualification status cannot be asserted. The operator required dependency discovery before rewriting accepted migration checksums. Source-only repository evidence does not establish external installation or distribution history, and confirmation remains pending. Following the requested fallback, the active baseline and all 36 original paths were preserved and a separately pinned correction proposal was tested.

The proposal passed native fresh installation, a candidate 008-to-009 upgrade, 71 contract checks, nine overlapping scenarios, grant/revocation checks, bitmap/business sentinel preservation, forced interruption recovery, checksum rejection and external restore controls. Those results apply to database/baseline-r2.json and its exact repository sources. CurrentMigrationManifest is unchanged and intentionally incompatible with the candidate predecessor hashes. No temporary SQL substitutions or diagnostic ledger entries were used.

Two implementation requirements remain before active-package acceptance. First establish compatibility or approve a separately identified replacement package and transition policy. Then integrate durable 005 stage detection, recovery evidence, schema validation and transaction boundaries into the Delphi migration adapter, its parser and regression suite. The native stage harness is a concrete reviewed proposal and is not a deployed Delphi migration implementation.

Evidence covers [governance](P05A-R2-baseline-governance.md), [corrections and hashes](P05A-R2-remediation.md), [transaction design](P05A-R2-transaction-strategy.md), [fresh installation](P05A-R2-fresh-install.md), [upgrade](P05A-R2-upgrade.md), [interruption recovery](P05A-R2-interruption-recovery.md), [native regressions](P05A-R2-native-regressions.md) and [restore safety](P05A-R2-restore-safety.md). [ADR-015](../../adr/ADR-015-controlled-migration-baseline-correction.md) is proposed. [R3 planning](P05A-R3-authenticated-server-plan.md) records the separate authentication gate.

New R2 paths are ADR-015, database/baseline-r2.json, five files in database/candidate-r2, tests/integration/qualify_p05a_r2.py, tests/integration/fixtures/t05a-r2-legacy.sql, tools/validate_p05a_r2.py and the ten R2/R3 evidence documents. Existing R1 evidence and source remain intact. No active predecessor, production manifest, shared configuration or authentication principal was changed. The 49 Delphi methods remain unexecuted. No production issue activation, printing, P05-B work, Git commit, push or merge.

Stop for the baseline governance decision. This exit is not checkpoint approval.

Static verification returned exit 0 for tools/validate_p05a_r2.py, tools/validate_p05a.py, tools/validate_bundle.py using the existing jsonschema path, and git diff --check. Python source parsing and local evidence links passed. Git shows 52 status entries, including one directory entry for five candidate SQL files, for 56 individual paths. The original 36 paths remain. The index is empty and HEAD is unchanged.

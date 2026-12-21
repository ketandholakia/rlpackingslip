# Migration 011 governance and qualification

Current P05B-R1 review, 2026-12-21. Planning checkpoint: `659b45d5270129584aa51c218cc94fccb0010c6d`. Branch: `codex/phase-05b-print-request-services`. Source-only Delphi work; production issue and printing remain disabled. No compiler, DUnitX, toolchain discovery, physical device, shared Firebird change, push or merge was performed.

011_protected_issued_label_catalog.sql is one ordinary transaction: two identity-freezing triggers, three versioned read procedures and minimum module/role grants. No internal COMMIT, ledger bypass or staged boundary is introduced. The caller commits DDL and ledger version 11 together. Native qualification uses exact active files 001-011; no temporary SQL substitutions.

SHA-256: `f77b011bbeaf83224c1fc6d3580c3a038b64180776d16569ed2feaca01534f3f`.

The new database/baseline-p05b-r1.json copies the preserved ten-entry R3 prefix and appends 011. Historical baseline-active.json, baseline-r3.json and candidate/remediation evidence remain unchanged. RL.MigrationManifest and RL.PackagedMigrationSource require/map version 11. Validators check every byte against the planning checkpoint and existing hashes. 001-010 are unchanged. Old Delphi database integration projects that deliberately exercise shorter manifest prefixes retain their fixture purposes; current application connections require all eleven entries and no incomplete migration stage.

Firebird 5 dialect 3 compiled all procedure dependencies and grants during both fresh and restored-copy upgrade rehearsal. BIGINT identities stay Int64; SMALLINT flags map to Boolean, CHAR hashes/UUIDs are explicitly trimmed, filter nulls use typed ftLargeint parameters, and read pages have deterministic cursors. No current product master is required.

Recovery procedure: identify the approved target and engine, take a verified backup, restore under a new disposable identity, verify prefix 010 and checksums, apply exact 011 and ledger in one transaction, then run catalog/grant/preservation checks. A failure before commit rolls back metadata and ledger. An uncertain commit requires a new verified ledger attachment; do not delete stamps or retry blindly. For postcommit rollback, restore the verified backup into a new isolated target and verify prefix 010. Never drop these procedures or edit history to simulate downgrade.

Executed rehearsal covered rollback, injected divide-by-zero failure, atomic upgrade, unchanged historical snapshots/bitmap hashes/queue data, and backup restoration. See [native report](P05B-R1-native-qualification.md). Delphi adapter execution through 011 remains deferred.

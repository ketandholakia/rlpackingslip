# P05B-R1 complete changed-file inventory

Current P05B-R1 review, 2026-12-21. Planning checkpoint: `659b45d5270129584aa51c218cc94fccb0010c6d`. Branch: `codex/phase-05b-print-request-services`. Implementation and evidence edits remain uncommitted for operator review; no push, merge or implementation commit occurred.

Git status at exit review: **26 modified tracked paths and 23 untracked paths = 49 paths**. This file is one of the untracked paths. No existing untracked user work was overwritten; all new files belong to the P05B-R1 source/evidence deliverable.

## Modified tracked paths (26)

| # | Path | Purpose |
|---:|---|---|
| 1 | `adr/ADR-015-controlled-migration-baseline-correction.md` | Record additive 011 extension without changing 001-010. |
| 2 | `backlog.csv` | Advance P05-B status and traceability while retaining runtime deferral. |
| 3 | `database/README.md` | Document forward migration 011 and revised package. |
| 4 | `docs/evidence/P00-compatibility-matrix.md` | Note 011 compatibility and remaining qualification. |
| 5 | `docs/evidence/P05A-R4-runtime-qualification-checklist.md` | Extend runtime checklist to 011/250 methods. |
| 6 | `docs/evidence/P05A-security-grant-matrix.md` | Record 011 procedure grants to operator/supervisor only. |
| 7 | `docs/evidence/P05B-application-service-contract.md` | Reconcile service contract with implemented units and recovery limits. |
| 8 | `docs/evidence/P05B-baseline-review.md` | Record resolution of the issued product mapping gap. |
| 9 | `docs/evidence/P05B-deferred-runtime-register.md` | Record pending Delphi/runtime work at 250 methods. |
| 10 | `docs/evidence/P05B-exit-review.md` | Forward P05B-R1 exit disposition and preserved historical review. |
| 11 | `docs/evidence/P05B-idempotency-and-recovery.md` | Clarify durable intent, readback and recovery-required behavior. |
| 12 | `docs/evidence/P05B-implementation-plan.md` | Record implemented plan and remaining qualification. |
| 13 | `docs/evidence/P05B-implementation-report.md` | Summarize final source, native and static evidence. |
| 14 | `docs/evidence/P05B-procedure-mapping.md` | Update procedure mapping and `TFDStoredProc` adapter note. |
| 15 | `docs/evidence/P05B-protected-read-gap-proposal.md` | Record adoption of the forward 011 catalog proposal. |
| 16 | `docs/evidence/P05B-risk-register.md` | Update risk statuses and remaining limitations. |
| 17 | `docs/evidence/P05B-selection-and-copy-rules.md` | Align selection/copy notes with implemented behavior. |
| 18 | `docs/evidence/P05B-test-matrix.md` | Record 74 new authored cases and 134 native outcomes. |
| 19 | `src/app/RadheLabels.dpr` | Register new P05-B application/infrastructure units. |
| 20 | `src/application/RL.MigrationManifest.pas` | Add migration 011 version/hash entry. |
| 21 | `src/infrastructure/RL.PackagedMigrationSource.pas` | Map version 11 to the packaged migration file. |
| 22 | `tests/unit/RadheFoundationTests.dpr` | Register new fixtures and expect 193 unit methods. |
| 23 | `tools/qualify_p05a_r4.py` | Update source/runtime inventory expectation to 193 unit methods. |
| 24 | `tools/validate_p05a.py` | Expect eleven manifest entries while retaining hash verification. |
| 25 | `tools/validate_p05a_r3.py` | Align manifest-length check with forward extension. |
| 26 | `tools/validate_p05b_contract_review.py` | Confirm 011 remediation and 250 authored tests. |

## Untracked paths (23)

| # | Path | Purpose |
|---:|---|---|
| 1 | `adr/ADR-017-protected-issued-label-catalog.md` | Architecture decision for protected catalog and requests. |
| 2 | `database/011_protected_issued_label_catalog.sql` | Forward-only triggers, readers and grants. |
| 3 | `database/baseline-p05b-r1.json` | Preserved 001-010 prefix plus 011 hash catalog. |
| 4 | `docs/evidence/P05B-R1-authorization-matrix.md` | Role/grant/requester authorization evidence. |
| 5 | `docs/evidence/P05B-R1-changed-files.md` | This complete inventory. |
| 6 | `docs/evidence/P05B-R1-exit-review.md` | Final R1 exit review and stop point. |
| 7 | `docs/evidence/P05B-R1-migration-011.md` | Migration governance, hash and recovery procedure. |
| 8 | `docs/evidence/P05B-R1-native-qualification.md` | Native qualification evidence and rerun addendum. |
| 9 | `docs/evidence/P05B-R1-native-results.json` | Machine-readable outcomes, isolation and rerun metadata. |
| 10 | `docs/evidence/P05B-R1-reader-contract.md` | Catalog, proof, binding and lookup contract. |
| 11 | `docs/evidence/P05B-R1-regression-results.md` | Cohort counts, inventory and correction record. |
| 12 | `src/application/RL.IssuedLabelCatalog.pas` | Issued catalog rows, validation and binding contract. |
| 13 | `src/application/RL.PrintProofValidation.pas` | Stored proof validator. |
| 14 | `src/application/RL.PrintRequestFingerprint.pas` | Deterministic Q1/fingerprint calculation. |
| 15 | `src/application/RL.PrintRequestTypes.pas` | Service/request DTOs, enums and interfaces. |
| 16 | `src/application/RL.PrintRequests.pas` | Prepare/submit/recover/status/cancel/reconcile service. |
| 17 | `src/application/RL.PrintSelection.pas` | Selection resolution and validation. |
| 18 | `src/infrastructure/RL.FireDACPrintRequests.pas` | Protected FireDAC catalog/journal repositories. |
| 19 | `src/infrastructure/RL.PrintRequestJournalFile.pas` | Durable per-user request journal. |
| 20 | `tests/integration/qualify_p05b_r1.py` | Isolated native 011/queue/race qualification harness. |
| 21 | `tests/unit/RL.IssuedLabelCatalogTests.pas` | 25 authored reader/catalog tests. |
| 22 | `tests/unit/RL.PrintRequestTests.pas` | 49 authored application service tests. |
| 23 | `tools/validate_p05b_r1.py` | Source/package validator including adapter stored-procedure guard. |

## Verification scope

Static verification covers these paths where applicable; it does not compile Delphi or execute DUnitX. Native qualification executed only the isolated Firebird harness and left no database/security artifact in Git. `tools/validate_bundle.py` is blocked by missing `jsonschema`; manual non-jsonschema JSON/fixture/backlog checks passed. No P05-C files or generated build artifacts are included.

Proposed later commit (not executed): `feat(p05b): add protected issued catalog and print request services`.

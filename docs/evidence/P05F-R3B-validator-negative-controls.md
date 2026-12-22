# P05-F-R3B validator negative controls

**ISOLATED CONTROLLED NEGATIVE CONTROLS - 8/8 PASS - ACTIVE WORKING TREE UNCHANGED**

Date: 2026-12-22. Tools:
`tools/test_validate_p05f_r3b_negative_controls.py` and
`tools/test_qualify_p05f_r3b_runtime.py`. No Delphi compiler, DUnitX, Firebird,
spooler, printer or active-tree mutation was performed. The negative-control
runner copies the working tree to a disposable `%TEMP%/RL_R3B_NEG_*` directory,
verifies genuine baselines, applies exactly one defect per case, checks a
nonzero exit and expected meaningful reason token, restores the file, and
removes the disposable directory. It hashes selected active files before and
after and fails if the live tree changes.

## 1. Genuine baseline acceptance (disposable copy)

`python -X utf8 -B tools/test_validate_p05f_r3b_negative_controls.py`:

| Validator | Result |
|---|---|
| `validate_p05f_r3.py` | PASS exit 0 |
| `validate_p05f_r2.py` | PASS exit 0 |
| `validate_p05f_r3b.py` | PASS exit 0 |

## 2. Required negative-control results

| ID | Intended defect | Mutation (disposable copy only) | Owning validator | Exit | Meaningful failure reason observed | Result |
|---|---|---|---|---:|---|---|
| NEG-01 | Altered migration checksum | Append comment to `database/015_protected_print_operational_status.sql` | `validate_p05f_r3.py` | 1 | `015_protected_print_operational_status.sql` checksum mismatch | PASS (rejected) |
| NEG-02 | Missing registered test fixture | Remove `RegisterTestFixture(TPrintCenterRemediationTests)` from DPR | `validate_p05f_r3.py` | 1 | `missing remediation fixture registration` | PASS (rejected) |
| NEG-03 | Missing project reference | Remove `RL.PrintCenterRemediationTests in ...` from foundation DPR | `validate_p05f_r3.py` | 1 | `missing remediation project reference` | PASS (rejected) |
| NEG-04 | Incorrect migration package mapping | Change `PackagedMigrationSource` version 15 branch to 14 | `validate_p05f_r2.py` | 1 | `OperationalStatusMigrationFile` assertion context | PASS (rejected) |
| NEG-05 | Production mock dependency | Inject `MockPrintQueue` token into production controller source | `validate_p05f_r3.py` | 1 | `MockPrintQueue` forbidden token | PASS (rejected) |
| NEG-06 | Production policy accidentally enabled | Set `Result.SubmissionQualified := True` in production default policy | `validate_p05f_r3.py` | 1 | `SubmissionQualified := True` production bypass | PASS (rejected) |
| NEG-07 | Incorrect test inventory | Add extra `[Test]` declaration to remediation fixture | `validate_p05f_r3.py` | 1 | unexpected `NegativeControlExtra` test name/count | PASS (rejected) |
| NEG-08 | Broken evidence link | Append missing markdown target to R3 exit review | `validate_p05f_r3.py` | 1 | `broken evidence link` | PASS (rejected) |

None of the failures was caused by an unrelated missing dependency; the
runner explicitly rejects `ModuleNotFoundError`/`FileNotFoundError` and checks
the expected reason token. Final console result:
`PASS 8/8 isolated negative controls; active working tree unchanged`.

## 3. Runtime package synthetic orchestration tests (no compiler)

`python -X utf8 -B tools/test_qualify_p05f_r3b_runtime.py` ran **8 tests, OK**:

1. `test_source_inventory_and_migrations` - all 10 DPR targets, 790 authored
   tests, 67 P05-A scoped, migrations 001-015 baseline/hash, integration 57.
2. `test_altered_migration_checksum_rejected` - mirror copy accepts genuine
   001-015 then rejects tampered 015 checksum.
3. `test_no_implicit_bds_or_path_fallback` - missing explicit BDS/review/
   MSBuild is rejected with PATH-fallback-forbidden error.
4. `test_zero_test_and_missing_fixture_report_rejected` - valid synthetic
   NUnit report passes; zero-case, missing named fixture, and unsuccessful case
   reports are rejected.
5. `test_compiler_inventory` - warning/error/hint/fatal inventory counts and
   lines parsed without invoking compiler.
6. `test_scenario_safeguards` - disposable scenario map/profile validation
   accepts isolated loopback profile only when client hash is Qualified;
   rejects plaintext password, non-loopback host, non-positive timeout, and
   missing scenario key.
7. `test_artifact_manifest_hash_and_pe` - synthetic AMD64 PE artifact accepted
   with matching SHA-256, rejected on hash mismatch.
8. `test_safe_cleanup_boundaries` - removes only an immediate `RL_R3B_*`
   directory under explicit temp root; refuses nested, wrong-prefix, and
   repository paths.

These are Python orchestration tests only; they do not claim Delphi build,
DUnitX execution, Firebird connectivity or physical printing. The runtime
script's `source` and `plan` modes were also run and reported `10 DPR targets;
790 authored tests; 67 P05-A` with zero compiler/database/printer execution.

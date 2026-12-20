# Phase 4 exit review

**SOURCE ACCEPTED**

- RUNTIME QUALIFICATION PENDING
- ARTWORK QUALIFICATION PENDING
- PHYSICAL PRINTER QUALIFICATION PENDING

## Baseline and preservation

Branch `codex/phase-04-render-preview`, commit `9d4723c` (`feat: implement Phase 3 dispatch workflows`). The seven initial rendering and preview units, draft implementation plan and P04 in-progress backlog state were preserved. The existing source was audited and extended. Earlier migration files 001–007 still match the approved baseline byte for byte.

## Source delivered

- Fixed Radhe slip scene with integer micrometre layout, absolute target-dot rounding, borders and all required fields, fit/wrap, logo aspect handling and offscreen monochrome BMP proof.
- Dispatch draft preview for the selected item and box, current unsaved header values, regenerated packing on reopening, first/previous/next/last and direct navigation, zoom/fit, dimensions and visible warnings.
- Read-only issued preview using the original issued bitmap and frozen fields/profile, with integrity and identity checks. Migration 008 supplies a bounded protected read path. It adds no data writes or production issue grants.
- Fourteen registered DUnitX T04 methods, an embedded golden border fixture, synthetic template/stock/PNG, and a new issued-proof read test in the disposable T03 suite. All Delphi and Firebird tests are authored and unexecuted. The [test matrix](P04-rendering-test-matrix.md) maps requirements to cases.
- Production issue remains disabled. The application does not wire an issue service or approval provider into dispatch. Issue context/proof staging privileges remain withheld, and synthetic stock is ineligible. Renderer approval, assets, fit, valid dispatch/box information and immutable issue prerequisites remain required.

## Static verification

| Check | Observed result |
|---|---|
| `python -B tools/validate_bundle.py` | Exit 0 with Python 3.13.17 and jsonschema 4.26.0 isolated in a temporary Python package directory. Five schema/fixture pairs, six packing fixtures, and backlog/prompt/spec coverage passed. The first attempt reported a missing jsonschema module. |
| Inline Python reference and declaration checks | Checked application and both test project dependency graphs, project main sources, code-built forms, 14 T04 and nine dispatch integration methods and their fixture registration. |
| Inline Python fixture and SQL checks | Verified PNG signature and three chunk CRCs, independent 203/300 DPI and BMP fixture arithmetic, eight manifest hashes, unchanged 001–007 files, 18 migration 008 statement blocks and the two application read grants. |
| `git -c core.safecrlf=false -c core.whitespace=cr-at-eol diff --check` and inline changed-file checks | Exit 0. The source scan also checked UTF-8, whitespace and Delphi delimiters in untracked source. |

Static review does not establish runtime compatibility. The original artwork was unavailable in the workspace. Layout follows the normalized guides, and the provisional draft uses a placeholder logo/location and unmeasured 150 x 100 mm stock.

## Remaining gates

Verify the Delphi 12 toolchain and FireDAC entitlement, then qualify Win64 compilation, DUnitX, VCL behavior and DPI, offscreen rendering on the target host, Firebird fresh/upgrade/recovery and authorization, approved artwork/font, measured stock and printer profile. Physical proof requires separate authorization and an operator-selected test printer. See the [runtime qualification checklist](P04-runtime-qualification-checklist.md) and [migration 008 rehearsal](../../database/README.md#issued-proof-preview-migration-008). Delphi, Firebird and physical printer execution did not occur under this authorization.

## Working tree inventory

| State | Files |
|---|---|
| Modified | `README.md`, `backlog.csv`, `database/README.md`, `docs/evidence/P00-compatibility-matrix.md` |
| Modified | `src/app/RadheLabels.dpr`, `src/application/RL.DispatchWorkflow.pas`, `src/application/RL.MigrationManifest.pas`, `src/infrastructure/RL.FireDACDispatchDrafts.pas`, `src/infrastructure/RL.PackagedMigrationSource.pas`, `src/presentation/RL.DispatchForm.pas`, `src/presentation/RL.DispatchListForm.pas` |
| Modified | `tests/integration/README.md`, `tests/integration/RL.T03FirebirdTests.pas`, `tests/unit/RadheFoundationTests.dpr` |
| Untracked | `src/application/RL.FixedSlipLayout.pas`, `RL.FixedSlipModel.pas`, `RL.SlipBitmap.pas`, `RL.SlipGeometry.pas`, `RL.SlipPreviewData.pas`, `RL.SlipRender.pas` |
| Untracked | `src/infrastructure/RL.WindowsSlipProof.pas`, `src/presentation/RL.SlipPreviewForm.pas`, `tests/unit/RL.FixedSlipTests.pas` |
| Untracked | `database/008_issued_slip_preview.sql`, `adr/ADR-013-fixed-slip-preview.md` |
| Untracked under `docs/evidence` | `P04-implementation-plan.md`, `P04-implementation-report.md`, `P04-rendering-test-matrix.md`, `P04-runtime-qualification-checklist.md`, `P04-exit-review.md` |

The operator conditionally accepted the Phase 4 source and authorized the checkpoint `feat: add fixed packing slip rendering and preview`. The full checkpoint hash is recorded in the [Phase 5 baseline review](P05-baseline-review.md) and is available from `git log -1 --format=%H -- docs/evidence/P04-exit-review.md`. P04 stays `IN_PROGRESS` until runtime, artwork and physical qualification. Production issue remains disabled.

The checkpoint recheck covered source wiring, test registration, the migration ledger and unchanged earlier SQL, staged-file scope, the static bundle, and Git whitespace. The commit does not record a runtime or physical acceptance result.

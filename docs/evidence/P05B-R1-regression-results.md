# Regression results and inventory

Current P05B-R1 review, 2026-12-21. Planning checkpoint: `659b45d5270129584aa51c218cc94fccb0010c6d`. Branch: `codex/phase-05b-print-request-services`. Source-only Delphi work; production issue and printing remain disabled. No compiler, DUnitX, toolchain discovery, physical device, shared Firebird change, push or merge was performed.

| Cohort | Authored / declared | Executed | Passed | Failed | Skipped |
|---|---:|---:|---:|---:|---:|
| Reader/migration native outcomes | 54 | 54 | 54 | 0 | 0 |
| Existing affected queue contracts | 71 | 71 | 71 | 0 | 0 |
| Existing affected native races | 9 | 9 | 9 | 0 | 0 |
| P05-A Delphi | 67 | 0 | 0 | 0 | Not executed |
| New P05-B application Delphi | 49 | 0 | 0 | 0 | Not executed |
| New reader Delphi | 25 | 0 | 0 | 0 | Not executed |
| Earlier-phase Delphi | 109 | 0 | 0 | 0 | Not executed |

Delphi total = 250 unique authored methods: prior 176 + new 74. P05-scoped = 141 (67+49+25); earlier phases 109 remain separate. Foundation runner now registers both new fixtures and expects 193 unit methods; four integration projects retain 57 methods. Runtime discovery, execution and actual compiler syntax acceptance are unmeasured; deferred is not PASS or a simulated skip.

RL.PrintRequestTests contains the 49 named matrix cases with injected repository/catalog/journal seams, actual selection/Q1 logic and actual stored-proof validation against synthetic monochrome bytes. Tests exercise real validation failures, deterministic UTF8/numeric hashing, unchanged UUID during uncertain commit, persisted receipt reconciliation, repeated readback without enqueue, supervisor restrictions and no receipt-owner substitution. RL.IssuedLabelCatalogTests adds 25 source contract checks. Native tests supply actual server-side identity/grant/rename/deactivation/missing-relationship/fresh/upgrade coverage; mocks do not replace them.

Source review found and corrected: unqualified ON_HOLD SQL reference during implementation; non-selectable procedure `SELECT` calls in the adapter replaced by one `TFDStoredProc` helper with `fiMeta` and null-safe output reads plus explicit NULL binding for cleared filters/prior; bounded range successor changed to Int64 to avoid overflow; per-item catalog completeness checks; credential identity recheck within enqueue transaction; durable SUBMITTING marker; explicit Unicode code-point literal in the regional test; updated registration and nonzero expected-count guards. The native harness binding/lookup checks now assert returned field values, not just call success. These are source corrections, not claimed Delphi runtime findings. 001-010 were never changed.

Static checks and command exit codes are recorded in the implementation report and exit review. Actual FireDAC, filesystem fault injection, Delphi staged migrations and runtime parity remain pending. Prior accepted 88 native, 225 authenticated SQL, ten races and three ownership checks remain historical results; they are not newly rerun or added to these counts.

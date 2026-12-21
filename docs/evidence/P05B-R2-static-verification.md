# P05B-R2 static verification

Date: 2026-12-21. Branch: `codex/phase-05b-print-request-services`.
All commands run from repository root. Source/static/isolated native evidence is
not Delphi compilation, DUnitX execution, FireDAC runtime or physical acceptance.
Final static captures: `%TEMP%\p05b-r2-static-final.txt` and post-documentation re-run `%TEMP%\p05b-r2-static-final2.txt` (exit 0, failed commands 0, 51 changed/untracked paths).

## Project-local Python environment and dependency reproduction

Global Python 3.13.17 lacked `jsonschema`; global Python, system PATH and unrelated
environments were not modified. The project-local ignored `.venv` is isolated
(`include-system-site-packages = false`) and contains:
`attrs==26.1.0`, `jsonschema==4.26.0`, `jsonschema-specifications==2025.9.1`,
`referencing==0.37.0`, `rpds-py==2026.9.1`, `pip==26.2.2`.
Reproducible setup:

```powershell
python -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r tools\requirements-validation.txt
```

`tools/requirements-validation.txt` pins the five runtime dependencies.
`pip install -r` reported requirements satisfied (exit 0); no system install.
`.venv/` is ignored by Git.

## Command results

| Check | Result |
|---|---|
| `.\.venv\Scripts\python.exe -X utf8 -B tools/validate_bundle.py` | **EXIT 0** — 5/5 JSON schemas + 5/5 synthetic fixtures actual `Draft202012Validator` + `FormatChecker`; 15 negative schema controls rejected; 6 packing fixtures; 39 unique backlog rows with prompt coverage; 16 specs. |
| `tools/validate_p05b_r1.py` | **EXIT 0** — 001-011 catalog/checksums, immutable 001-010, SQL/grants/application boundaries/recovery markers/class methods; R1 74 registered tests preserved; previous 250 +29 R2 =279. |
| `tools/validate_p05b_r2.py` | **EXIT 0** — 001-011 preserved vs R1 baseline, 012 pinned/mapped, exact 12-version manifest/source mapping, only module-only lock grant, supersession lock/check, numeric conservative error mapping, typed recovery/supervised evidence, hardened journal, 29 new registered tests, 279 authored (222 unit/57 integration). |
| `tools/validate_p05b_contract_review.py` | **EXIT 0** — 001-010 hashes, signatures/grants, 176+74+29=279 authored tests, 49 application matrix rows. |
| `tools/validate_p05a.py` | **EXIT 0** — 001-009 hashes, 116 blocks, 23 procedure/trigger bodies, 195 grant edges, TPrintQueue 13 and T05A 36 methods; manifest length 12 with preserved prefix. |
| `tools/validate_p05a_r2.py` | **EXIT 0** — historical candidate/stage integrity preserved. |
| `tools/validate_p05a_r2b.py` | **EXIT 0** — promoted hashes/stage pins/adapter wiring/16 stage tests, 67 P05-A preserved. |
| `tools/validate_p05a_r3.py` | **EXIT 0** — ten-version prefix and seven module-only 010 grants; manifest length 12 aligned. |
| `tools/qualify_p05a_r4.py source` | **EXIT 0** — 10 DPR targets, 279 authored tests, 67 P05-A; guard expects 222 unit methods. Source mode only; no environment discovery/Delphi binary. |
| Python qualification verifier unit tests (`unittest discover -s tools -p test_qualify_p05a_r4.py -v`) | **EXIT 0** — 6/6 Python report-guard tests pass (not Delphi tests). |
| Migration checksum/order verification | **PASS** via `validate_bundle.py` (hashes), `validate_p05a*`, `validate_p05b_r1.py`, `validate_p05b_r2.py`; 001-011 byte-identical to R1 baseline, 012 SHA-256 `be35ae1fabbe2d0cb61615124c7c7b54f8a65df2a2b24e711f4253575631f20a`, ledger version 12 in manifest/package, isolated fresh/upgrade/rollback/recovery native tested. |
| Evidence-link verification | **PASS** — 12 relative links in P05B-R2 evidence docs and ADR-018 checked, 0 missing (re-run after final document creation). |
| Changed-file inventory verification | **PASS** — exact `git status --porcelain --untracked-files=all` inventory recorded in [exit review](P05B-R2-exit-review.md); no generated database/log/executable/credential artifacts tracked; `.venv` ignored. |
| `git diff --check` | **EXIT 0** — no whitespace errors (CRLF normalization warnings only). |
| No Delphi compiler / DUnitX / FireDAC / spooler / shared Firebird / production commands | Confirmed; runtime checks unavailable by authorization. |

## JSON Schema coverage detail

Schemas/fixtures validated: `fixed-template`, `import-row`, `issued-label`,
`print-request`, `printer-profile`. Negative controls cover const/pattern/
additionalProperties/date format/minimum/required/date pattern/minimum/pattern/
maximum/minItems/format/enum/exclusiveMinimum/enum. Packing fixtures cover
full-remainder, exact, single-partial, invalid, mixed, duplicate. Backlog has 39
unique rows and one prompt per phase; specs are 16.

## Test inventory accounting

- Previous 250 authored Delphi methods preserved (109 earlier +67 P05-A +49 R1 application +25 R1 reader).
- Additional P05B-R2 authored methods: **29** in `tests/unit/RL.PrintRequestHardeningTests.pas` (registered; unit total 222).
- Total authored now **279** = 222 unit +57 integration; P05-A 67; P05-B 103; zero Delphi executed; DUnitX discovery/build deferred.

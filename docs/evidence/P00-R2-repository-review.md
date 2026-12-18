# P00-R2 Git and Repository Baseline Review

- Date: 2026-12-17
- Phase: P00-R2 planning and read-only inspection only.
- Restrictions observed: **no Git repository initialized, no files staged/committed/pushed; no ignore file created yet; no secret values displayed.** Proposed checkpoint is for operator approval only.

## 1. Current repository and Git state

| Item | Observed |
|---|---|
| Git executable | `git version 2.56.1.windows.1` at `C:\Program Files\Git\cmd\git.exe` |
| Repository root | `D:\ketan\github\RLpackingslip` |
| `git rev-parse --is-inside-work-tree` | Fatal: not a git repository (exit 128) |
| `git status --short` / `git branch -a` | Fatal: not a git repository (exit 128) |
| `.git` directory | Absent |
| `.gitignore` / `.gitattributes` | Absent |
| Branch / commit / history | None; no tracked-file state and no Git history to audit |
| Pre-existing baseline identity (P00) | 58 baseline files; aggregate manifest SHA-256 `994f3f8a78356825b3c917f99a2726f2a0e9db99811245c1fc96348c0b8f2d54`; `001_initial.sql` SHA-256 `696be7477f1d41a7c34cb37e9563c8e7a79820aaf3a7698686196cb349f7478a`; original `backlog.csv` SHA-256 `43ffe9a8e82bfc203982acc996322a0fe1db42e320f6b0f4a66ef5b2a82546e1` |

Current top-level repository contents (all untracked on disk): `adr/`, `database/`, `docs/`, `evidence/`, `fixtures/`, `prompts/`, `schemas/`, `specs/`, `spikes/`, `third_party/`, `tools/`, `AGENTS.md`, `README.md`, `backlog.csv`.

Note: `docs/evidence/` was created for P00/P00-R1/P00-R2 deliverables per phase prompts while the baseline specification bundle uses root `evidence/`; the canonical layout (`docs/{specs,adr,evidence}` per `specs/04` vs baseline root layout) remains an operator decision (R-09).

## 2. Artifact and data handling review

### Delphi build artifacts
- Current repository scan found **no** `.exe`, `.dcu`, `.dcp`, `.bpl`, `.dproj.local`, `.identcache`, `Win32/`, `Win64/`, `__history/`, `*.log` files in the repository (only third-party runtime DLLs under `third_party/`).
- Historical P00/R1 compiled EXEs, XML results and build logs were written outside the repository to `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_build\`, `...\p00_r1\build\` and are not in the repository.
- Policy: never commit generated Delphi build outputs; ignore them and compile to external/untracked output directories.

### Firebird test databases, backups and logs
- Current repository scan found **no** `.fdb`, `.fbk`, `.gdb` or Firebird log files.
- Disposable P00/R1 databases and backups live under `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_fb\` and `...\p00_r1\`; not in repository.
- Policy: live/production `.fdb`, `.fbk`, Firebird logs and test database files are never committed; ignore them and keep them in approved operational storage outside Git.

### Credentials and secrets
- Repository scan results (read-only; values not displayed):
  - No `.env`, `*.pem`, `*.key`, `*.pfx`, `*.p12`, `*.kdbx` files found.
  - No literal credential values detected in current repository text files.
  - Pattern hits were limited to variable names/placeholder/redaction text in `spikes/p00/FireDACSpike.dpr`, `spikes/p00/README.md`, and R1/P00 evidence command-shape examples (`<redacted>`/env-var instructions).
  - R1 already removed the earlier literal default credential from spike source and Phase 0 evidence documents.
- **Limitation:** because the directory is not a Git repository, there is no Git history to audit. If this project is initialized later, perform a secret scan on the first commit and every commit; never add credentials/passwords/private keys/Firebird security database.
- Policy: database credentials only via Windows Credential Manager/DPAPI/approved vault; source/config/docs/evidence/logs must contain no secret values; add `.env`/key/password patterns to ignore rules as defense in depth.

### Third-party runtime binaries and redistribution notices
Current contents: `third_party/firebird/5.0.4.1812-x64-client/` — 23 files, `37,347,032` bytes (~35.6 MiB), comprising:
- Official Firebird 5.0.4.1812 x64 client runtime subset: `fbclient.dll`, `ib_util.dll`, `firebird.msg`, ICU DLL/data, MSVC runtime DLLs, `zlib1.dll`, `intl/fbintl.dll`+conf, `plugins/chacha.dll`, `plugins/srp.dll`, `plugins/legacy_auth.dll`, `plugins/legacy_usermanager.dll`, `plugins.conf`.
- Official license/readme files: `IDPLicense.txt` (26,519 bytes), `IPLicense.txt` (24,405 bytes), `Readme.txt` (1,991 bytes).
- Provenance/checksum document: `SOURCE.md` (4,442 bytes) with official release URL, asset name, SHA-256 verification (`01e844fc...`), PE arch/hashes and extraction steps.
- No server binaries (`firebird.exe`, `instsvc.exe`, `security5.fdb`) and no `engine13.dll` were extracted.

Review points / options:
1. **License/redistribution:** keep `IDPLicense.txt`, `IPLicense.txt`, `Readme.txt` and `SOURCE.md` with the runtime in every distribution; verify obligations under the Firebird IDPL/IPL with operator/legal before shipping; preserve provenance and checksum. Do not strip license files.
2. **Repository size/policy:** `icudt63l.dat` (27,179,840 bytes) and DLLs total ~35.6 MiB. Options:
   - **Option A (recommended if binary vendoring is allowed):** commit the client runtime, license texts and `SOURCE.md` together (optionally via Git LFS for large binaries) so a clean checkout reproduces the qualified R1 client; add `.gitignore` exception for this exact directory only.
   - **Option B (bootstrap):** exclude binaries from Git and provide an operator/CI bootstrap script that downloads the official ZIP, verifies SHA-256 `01e844fc...`, and extracts the same 22 files using `SOURCE.md`; however this requires network access/artifact storage at build time and conflicts with strict offline reproducibility unless an internal artifact mirror is approved.
   - Do not commit downloaded ZIP itself; do not include server/engine binaries; keep the exact manifest/SHA checks.
3. **Naming/layout:** `third_party/firebird/5.0.4.1812-x64-client/` is isolated from system paths and from application build outputs; deployment packaging will copy/configure it via FireDAC `VendorLib` later.

### Original Excel files, BarTender files, artwork and customer data
- Current repository scan found **no** `*.xlsx`, `*.xls`, `*.btw` files in the repository.
- `specs/02-source-audit.md` and related baseline evidence contain summarized source-audit facts including a real customer name/location/PO date examples from the supplied workbook audit (baseline bundle content; not modified in R2). `specs/15-testing.md` states source-derived cases should have no real customer names by default in a public repository.
- Operator decision required before publishing any remote: confirm repository visibility (private vs public); if public/remote external, redact customer names/identifiers/source-derived business facts from `specs/02-source-audit.md` and any evidence, or restrict repository to private approved access. Do not commit original `SHIPPING MARK RL.xlsx`, `PackingSlip.btw`, artwork image, customer files or extracted customer data; keep private test copies outside Git with operator approval.
- Synthetic fixtures under `fixtures/` are acceptable as synthetic test data; verify no real customer/order data added later.

### Temporary feasibility files
- Temporary downloaded ZIP, build outputs, disposable DBs/backups, run logs are under `C:\Users\Ketan\AppData\Local\Temp\opencode\p00_r1\` etc. and are outside repository; they must not be committed.
- Feasibility source under `spikes/p00/` (README, `FireDACSpike.dpr`, `P00Tests.dpr`, `uP00Tests.pas`) is small source evidence suitable for baseline inclusion; generated binaries/logs/DBs remain excluded.
- Evidence markdown under `docs/evidence/` is intended baseline documentation; no secrets/customer files in new R2 deliverables.

## 3. Proposed `.gitignore` (not created yet)

Proposal for operator review (adapt if third_party runtime is committed; exceptions shown for Option A):

```gitignore
# Delphi / RAD Studio build artifacts
*.dcu
*.dcp
*.dproj.local
*.identcache
*.stat
*.local
*.rsm
*.map
*.dsk
*.~*
__history/
__recovery/
Win32/
Win64/
Debug/
Release/
*.exe
*.bpl
*.dll
# Allow only approved vendored Firebird x64 client runtime if Option A selected
!third_party/firebird/5.0.4.1812-x64-client/**/*.dll

# Firebird databases, backups, logs and runtime temp
*.fdb
*.fbk
*.gdb
*.log
*.fbs

# Secrets / credentials / certificates
.env
*.env
*.secret
*.pem
*.key
*.pfx
*.p12
*.kdbx
secrets/
credentials/

# Original customer source files / spreadsheets / BarTender / artwork
*.xlsx
*.xls
*.xlsm
*.btw
SHIPPING MARK RL.xlsx

# Temporary / local tooling
tmp/
temp/
out/
.cache/
.vscode/
.idea/
.vs/
```

Review notes on ignore patterns:
- Ignoring `*.dll`/`*.exe` globally prevents accidental generated binaries; the explicit `!third_party/.../dll` negation must be tested with Git if Option A is chosen. Do not allow any other third-party DLL unless approved with license/provenance.
- If Option B is chosen, remove the third_party negation and keep the whole `third_party/` runtime outside Git; keep `SOURCE.md` provenance tracked.
- Do not ignore `fixtures/*.json` or evidence markdown; these are synthetic/evidence files. If original customer data files are needed privately, store outside the repository rather than only ignoring them.
- `*.map`/`*.rsm` may be useful debug artifacts for release; operator can adjust, but keep generated binaries out of baseline.

## 4. Proposed clean baseline checkpoint (operator-executed; no commit in R2)

1. **Preconditions:** operator resolves/approves toolchain status (R-02 remains BLOCKED until genuine licensed Delphi verified; baseline commit can still capture current documentation/spike state with a clear `BLOCKED` note), repository visibility/customer-data redaction decision, and Option A/B for `third_party` runtime. Ensure no secrets/live DB/customer files present.
2. **Operator initializes repository (with approval):** `git init -b main` or approved default branch; configure local `user.name`/`user.email`; create reviewed `.gitignore` and optionally `.gitattributes` (text normalization; consider LFS for third_party binaries if Option A); never silently run from agent.
3. **Stage exact baseline inventory:** baseline bundle (`AGENTS.md`, `README.md`, `backlog.csv`, `adr/`, `database/`, `evidence/`, `fixtures/`, `prompts/`, `schemas/`, `specs/`, `tools/`), P00/R1/R2 evidence docs (`docs/evidence/`), feasibility spike sources (`spikes/p00/` without binaries/logs), and approved third_party runtime/license/SOURCE.md per Option A.
4. **Secret/artifact gate:** run committed-content secret scan and forbidden-extension check; confirm no `.fdb/.fbk/.exe/.dcu/zip/log`, no credentials, no original Excel/BTW/customer files; verify baseline manifest hashes.
5. **Initial commit (operator performs after approval):** conventional message e.g. `chore: establish P00 baseline specification and evidence`; record commit SHA in `docs/evidence/P00-exit-review.md` (operator update). No automatic push; remote addition/push only after explicit approval.
6. **Branch workflow:** per `AGENTS.md`, create phase branch (e.g., `p00-r2` or `phase-01-foundation`) from approved baseline only after operator approval; no Phase 1 work until P00 exit approval. Consider tag `p00-baseline`.

## 5. Status

**Repository baseline/Git qualification: PENDING — operator action required.** No Git repository exists, no `.gitignore` has been created, no commit/push was performed, and no history/tracked files could be audited. Proposed checkpoint is documented above.

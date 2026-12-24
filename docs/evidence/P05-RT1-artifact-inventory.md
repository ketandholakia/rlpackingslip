# P05-RT1 artifact inventory

**20 WIN64 PE AMD64 EXECUTABLES PRODUCED (10 DEBUG + 10 RELEASE)**

Date: 2026-12-22. Branch: `codex/phase-05-rt1-win64-build`.
Final clean evidence root (outside the repository):
`C:\Users\ketan\AppData\Local\Temp\RL_RT1_final_20261222_02`.

Each row was freshly built from source with the operator-authorized existing
Delphi compiler under explicit paths. Each executable was verified as a
nonzero MZ/PE file whose PE machine field is `0x8664` (AMD64). Full paths are
`<root>\<Debug|Release>\<stem>\<stem>.exe`; per-target build logs are
`<root>\<Config>\<stem>\build.log`. Combined results are recorded in
`<root>\results-Debug.json`, `<root>\results-Release.json` and
`<root>\artifacts.json`.

No executable was launched. No runtime DLLs, Firebird client, spooler, printer,
USB device or production service were loaded or accessed. This inventory is a
static build-artifact record, not a runtime acceptance result.

## Debug artifacts

| Project / executable | Exit | Size (bytes) | PE AMD64 | SHA-256 | Built (local) |
|---|---:|---:|---|---|---|
| `RadheLabels.dpr` / `RadheLabels.exe` | 0 | 8,622,080 | Yes | `526477490d7626f48a6a3995bf418fe0a8c25569b915f6c88e64bc5f679da643` | 2026-12-22 13:06:04 |
| `RadheMigrate.dpr` / `RadheMigrate.exe` | 0 | 5,186,560 | Yes | `5a76aef661bcafbfcb9f828ee580408d179a81e8b985618b896b5bc5e1c3f67d` | 2026-12-22 13:06:05 |
| `RadhePrintAgent.dpr` / `RadhePrintAgent.exe` | 0 | 4,835,840 | Yes | `9a8be618231f009242f5655331c777d2db5ef86725e9feefc34401f0c2c4bdcb` | 2026-12-22 13:06:06 |
| `RadheFoundationTests.dpr` / `RadheFoundationTests.exe` | 0 | 5,778,432 | Yes | `4a578d8de68f51391b779c2615a387b2d2b0a1dda0e8a462e55522f358dececf` | 2026-12-22 13:06:08 |
| `RadheT01Integration.dpr` / `RadheT01Integration.exe` | 0 | 6,209,024 | Yes | `9f13521a7ab6550405f1925fd7dedb310eb6bcc061ef25b5a2fc7fbdd5a46452` | 2026-12-22 13:06:10 |
| `RadheT02Integration.dpr` / `RadheT02Integration.exe` | 0 | 6,322,176 | Yes | `cfa982e10f83cbbf2331717952af123f4209c55ac2ea01ccb9067e01c3eee3f5` | 2026-12-22 13:06:12 |
| `RadheT03Integration.dpr` / `RadheT03Integration.exe` | 0 | 6,639,104 | Yes | `ee74716031e7b879b0c3288a8451e3d4e57633cf7f8a628e18e7fd1850e75e52` | 2026-12-22 13:06:14 |
| `RadheT05AIntegration.dpr` / `RadheT05AIntegration.exe` | 0 | 6,273,024 | Yes | `51cbeeceb53a58b66c5c138a2e1cc7480268ea107b0ce058de550f46fc48e3b5` | 2026-12-22 13:06:16 |
| `FireDACSpike.dpr` / `FireDACSpike.exe` | 0 | 4,608,512 | Yes | `17645dc71ba2d3df5c4d5c78fc67426bfe73049ebb968941b4e9f5d65c0fcc50` | 2026-12-22 13:06:16 |
| `P00Tests.dpr` / `P00Tests.exe` | 0 | 3,236,864 | Yes | `f5d6ad024f7a458882af64cfb91ddb314859c0786d38a1d8bc46533d8c7742c7` | 2026-12-22 13:06:18 |

## Release artifacts

| Project / executable | Exit | Size (bytes) | PE AMD64 | SHA-256 | Built (local) |
|---|---:|---:|---|---|---|
| `RadheLabels.dpr` / `RadheLabels.exe` | 0 | 8,539,136 | Yes | `e4ab421e8051e3e0d5f36bf95ef1e7dd9d7ca1f232b90c1ab8dd609b9b1a3396` | 2026-12-22 13:06:19 |
| `RadheMigrate.dpr` / `RadheMigrate.exe` | 0 | 5,176,832 | Yes | `8ea1dbb7cc271ca3d4e4d9ab1f23085f75341c53de0869725187a4890f9eddc5` | 2026-12-22 13:06:20 |
| `RadhePrintAgent.dpr` / `RadhePrintAgent.exe` | 0 | 4,827,136 | Yes | `4e594a0598e722c3c77dcae338e92c73db9a2c92b2dceb18bace8178550ae578` | 2026-12-22 13:06:21 |
| `RadheFoundationTests.dpr` / `RadheFoundationTests.exe` | 0 | 5,603,328 | Yes | `821843f19c8f745e63bdae30d6c2506d61525377affb48cb84e2bc4620256112` | 2026-12-22 13:06:24 |
| `RadheT01Integration.dpr` / `RadheT01Integration.exe` | 0 | 6,127,104 | Yes | `c38654c5ceb4c08b373d73a6f20e2098892d3d8ac6b359640325814851b8012f` | 2026-12-22 13:06:26 |
| `RadheT02Integration.dpr` / `RadheT02Integration.exe` | 0 | 6,228,992 | Yes | `35b4d9b7372a7f402bfdd3ef30af6be3f19106fc394c12ce665109fe25ec802d` | 2026-12-22 13:06:28 |
| `RadheT03Integration.dpr` / `RadheT03Integration.exe` | 0 | 6,539,776 | Yes | `26a70203d0585bfad0e7144eefd1bf8c260439983687a55ba955caf6c39703f7` | 2026-12-22 13:06:31 |
| `RadheT05AIntegration.dpr` / `RadheT05AIntegration.exe` | 0 | 6,188,544 | Yes | `25990ea8d5be47ee8294c39006d3f98072734be2c5a3358758c9581380d976e0` | 2026-12-22 13:06:33 |
| `FireDACSpike.dpr` / `FireDACSpike.exe` | 0 | 4,608,512 | Yes | `d30c43acd6739466a9a9d50a4f5f4f18df283dbde8fd16e2b5f96a4ad8c4fdba` | 2026-12-22 13:06:33 |
| `P00Tests.dpr` / `P00Tests.exe` | 0 | 3,162,624 | Yes | `98bd4c98dddaf28fcc217a1a197942b97110ea694378bf61e1407888b1ba144c` | 2026-12-22 13:06:34 |

## Source and repository hygiene

- No generated EXE, DCU, map, TDS, build log or `artifacts.json` was placed in
  or staged from the repository.
- MSBuild generated untracked `.res` files next to seven `.dpr` sources during
  the final build; these were deleted after evidence capture and were not
  staged.
- Source validators confirm production composition remains
  `DefaultPrintCenterProductionPolicy` with `Default(TPrintCenterApprovedBinding)`;
  `SubmissionQualified := True` and mock/test qualification dependency tokens
  remain absent from production source.
- Migrations 001-015 are byte-identical; migration 015 retains SHA-256
  `96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694`.
- No application, agent, migration target or test binary was launched; no
  loaded-DLL runtime inventory or physical acceptance is claimed.

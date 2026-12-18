# Isolated Firebird 5.0.4.1812 x64 client runtime

This directory contains a **project-local, isolated x64 Firebird client runtime** used by the Delphi Win64 FireDAC feasibility spike. It is not an installation and does not register or start a Firebird service. No file from this directory was copied to `C:\Windows\System32` or `C:\Windows\SysWOW64`.

## Provenance

- Official release page: https://github.com/FirebirdSQL/firebird/releases/tag/v5.0.4 (FirebirdSQL/firebird official release, tag `v5.0.4`, published 2026-04-17)
- Asset downloaded: `Firebird-5.0.4.1812-0-windows-x64.zip`
- Download URL: https://github.com/FirebirdSQL/firebird/releases/download/v5.0.4/Firebird-5.0.4.1812-0-windows-x64.zip
- Asset size: 25,206,603 bytes
- Expected SHA-256 (GitHub release asset digest): `01e844fce4d5f53272a76205dbc3a1ba4b782ab8e8eadcd808cdbccd9ce13b72`
- Computed SHA-256 of downloaded ZIP: `01e844fce4d5f53272a76205dbc3a1ba4b782ab8e8eadcd808cdbccd9ce13b72` (match)
- Downloaded/extracted: 2026-12-17, Phase 0-R1
- Downloaded ZIP was kept outside the repository in the temporary directory during qualification.

## Why this subset

Only the client runtime and dependencies needed for FireDAC remote TCP connections (SRP256 authentication, ChaCha64 wire encryption, UTF8/ICU, intl, MSVC runtime) were extracted. Server binaries (`firebird.exe`, `instsvc.exe`, `security5.fdb`, etc.) and the embedded engine plugin (`engine13.dll`) were intentionally **not** extracted into this directory.

## PE architecture verification (all extracted DLLs)

| File | Architecture | Version | SHA-256 |
|---|---|---|---|
| `fbclient.dll` | AMD64/x64 (PE machine 0x8664) | `WI-V5.0.4.1812` | `0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6` |
| `ib_util.dll` | AMD64/x64 | `WI-V5.0.4.1812` | `e706347816f231c6302fb00fb89821ab451f6aa1a91e25ab240ba61f5147cabc` |
| `icudt63.dll` | AMD64/x64 | `63, 1, 0, 0` | `7ae818212edc38de81d53f08767bdebeb536bb3a53198c85fd6b9d7c9a74ab75` |
| `icuin63.dll` | AMD64/x64 | `63, 1, 0, 0` | `0252b08fbe0f7e469ee969d271fbfe3b1c0710d8bba4eec7edf466c64372a739` |
| `icuuc63.dll` | AMD64/x64 | `63, 1, 0, 0` | `d4bcc1492e2daeeda125cd844427e489da15ebbbe6f49c28ede0a7a45521486d` |
| `msvcp140.dll` | AMD64/x64 | `14.36.32532.0` | `74892d9b4028c05debaf0b9b5d9dc6d22f7956fa7d7eee00c681318c26792823` |
| `msvcp140_1.dll` | AMD64/x64 | `14.36.32532.0` | `a3a1199de32bbbc8318ec33e2e1ce556247d012851e4b367fe853a51e74ce4ee` |
| `vcruntime140.dll` | AMD64/x64 | `14.36.32532.0` | `69320f278d90efaaeb67e2a1b55e5b0543883125834c812c8d9c39676e0494fc` |
| `vcruntime140_1.dll` | AMD64/x64 | `14.36.32532.0` | `6fd366a691ed68430bcd0a3de3d8d19a0cb2102952bfc140bbef4354ed082c47` |
| `zlib1.dll` | AMD64/x64 | `1.3.2` | `f6e468c8099479ebef40996af5e2bd38391dfd1de38bcd8b316cd1e2a5edd440` |
| `intl/fbintl.dll` | AMD64/x64 | `WI-V5.0.4.1812` | `efdfe3248aa5dfb7f13f0124bd750fd93ef9ff3230a49f539847dfe89e8a4c57` |
| `plugins/chacha.dll` | AMD64/x64 | `WI-V5.0.4.1812` | `2c609da07a1fe7c1e25dc21eab05ca87659ae093373328c62d52c37feefb2549` |
| `plugins/srp.dll` | AMD64/x64 | `WI-V5.0.4.1812` | `f3f71fa3165f7c3bebc9876c154732d4767ee6e8f6984dfc807250e9b96cb1cd` |
| `plugins/legacy_auth.dll` | AMD64/x64 | `WI-V5.0.4.1812` | `b0c061cb4b8d17fbd5f8b84679ae1b84f8f2a850da23fc1892f45bc720a7b80b` |
| `plugins/legacy_usermanager.dll` | AMD64/x64 | `WI-V5.0.4.1812` | `9cc9aa9f053840a7641017c3ad6154e5052bfd81e24f52a71717c7dda0d429f1` |

Non-DLL runtime/data files extracted: `firebird.msg`, `icu*.dat`, `intl/fbintl.conf`, `plugins.conf`, `Readme.txt`, `IDPLicense.txt`, `IPLicense.txt`.

## Manual extraction instructions (reproducible)

1. Download the official asset URL above into a non-repository temp directory.
2. Verify SHA-256 equals `01e844fce4d5f53272a76205dbc3a1ba4b782ab8e8eadcd808cdbccd9ce13b72`.
3. Extract only the listed client files from the ZIP preserving relative paths (`intl/`, `plugins/`); do not run `install_service.bat`, `instsvc.exe`, `instclient.exe` or install a second service.
4. Verify `fbclient.dll` PE machine is AMD64 (`0x8664`) and file version is `WI-V5.0.4.1812`.
5. Point FireDAC `TFDPhysFBDriverLink.VendorLib` explicitly to this directory's `fbclient.dll`; do not copy it to System32/SysWOW64.

## License files

Firebird license texts from the official distribution are included unchanged: `IDPLicense.txt` (Interbase Public License / IDPL) and `IPLicense.txt` (Initial Developer's Public License).

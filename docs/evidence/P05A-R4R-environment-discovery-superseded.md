# Superseded R4R discovery report — historical record only

Superseded by the operator's project scope correction on 2026-12-21.

This record includes previously collected unrelated-project observations and broad filesystem searches. It is retained solely to preserve the audit history of the correction. Those observations are excluded from RLpackingslip qualification and must not be used as dependencies, acceptance evidence or authorization to inspect another repository or repeat discovery.

The current authority is [the corrected report](P05A-R4R-environment-discovery.md) and the project scope instructions in AGENTS.md. P05-A runtime qualification remains deferred; all 67 Delphi tests remain pending. No new installation discovery was performed for this correction.

The original report payload below is preserved byte-for-byte. Original payload SHA-256: `1cb2184dcc7e779e1ef3400ab5af0f8c85c740cd76fbaa6f092fe16da5c8e998`. Historical statements and instructions below are superseded where they conflict with the correction.

---

# P05-A-R4R fresh environment discovery and runtime report

**BLOCKED — verified Delphi 12 Win64 environment not established.**

Fresh read-only discovery crossed midnight into 2026-12-21 Asia/Calcutta. Starting repository HEAD is fda4a25e69567f6df47d02d962f6e9a0e6dd82fc on codex/phase-05a-protected-queue. The checkpoint was initially clean. No source preservation, staging, commit, push, merge, compiler/IDE/licensing executable, UniWamp build/test script, database operation, printer or spooler action was performed. This report is the only intended repository addition. The operator's conditional runtime authorization was considered; the verification prerequisite was not met.

## Compiler discovery and scope

Registry, process/user/machine PATH, standard Embarcadero/Borland installation roots across all nine local volumes and the two identified UniWamp checkouts were inspected. The only registered BDS root is C:/Program Files (x86)/Embarcadero/Studio/23.0. Another on-disk copy exists at T:/Program Files (x86)/Embarcadero/Studio/23.0; it is not selected by current registry/PATH. No other Delphi tree was found in the standard installation locations inspected.

Eight compiler files were found: each of the four relative paths below exists under both complete roots above. All report the same metadata build 29.0.55362.2017 and Valid Authenticode signatures by Idera, Inc. Each C:/T: pair has identical SHA-256:

| Relative path under each Studio 23.0 root | File metadata version | Signature | SHA-256, identical on C: and T: |
|---|---|---|---|
| bin/dcc32.exe | 29.0.55362.2017 | Valid | bd301b7a6b56eb3d34c714545abf7d2044d17c6b7641c7fbdf4bdcecb90d2378 |
| bin/dcc64.exe | 29.0.55362.2017 | Valid | a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03 |
| bin64/dcc32.exe | 29.0.55362.2017 | Valid | 7b746d2f234ac262014a3524cd6ca559860370c56d10ca43806e953a9cdea765 |
| bin64/dcc64.exe | 29.0.55362.2017 | Valid | 69ae66304e62b37ea7c2db59a563be2e416f5d6adf77fb5d42edfe5fa02fb7f9 |

These are file metadata/signature results. No compiler was invoked to obtain a banner, test code generation or validate license operation. A signed dcc64 file plus Win64 library presence establishes files on disk, not a verified complete toolchain or successful Win64 build.

A supplemental whole-volume filename walk completed C:, H:, I:, L: and T:, covering 447,000 directories with 435 access/metadata errors. Reparse directories, recycle bins and system-volume metadata were excluded. Broad D:/E:/F:/U: data walks remained unfinished and were stopped by terminating only the positively identified scanner process PID 18208. The helper's exit 1 reflects that deliberate stop, not a compiler/test failure. Standard-root and targeted UniWamp inspection still completed on those drives. This is not an exhaustive certificate of every compiler copy on inaccessible or unfinished paths. A nonstandard alternative installation there would need its exact location and independent verification.

Raw filename coverage is retained outside Git in `%TEMP%/RL_R4R_discovery_umup1tdn/coverage.json` and completed per-drive JSON. Those raw files are local audit artifacts, not a deployment inventory or release package.

## UniWamp compiler selection

Read-only inspection found D:/uniwamp/src/test.bat and src/build.bat, and a second checkout at T:/Users/Admin/Documents/github/uniwamp with equivalent compiler-selection logic. Neither script was run, and UniWamp files were not changed.

The test script optionally calls BDS/bin/rsvars.bat, otherwise tries the standard Studio 23.0 paths, then runs `dcc32.exe` by PATH. Its DCC32EXE variable is only a condition for environment initialization, not an explicit executable invocation. In the audited current shell BDS/DCC32EXE/DCC64EXE are unset, and Get-Command resolves:

- dcc32.exe: C:/Program Files (x86)/Embarcadero/Studio/23.0/bin/dcc32.exe.
- dcc64.exe: C:/Program Files (x86)/Embarcadero/Studio/23.0/bin/dcc64.exe.

Thus the inspected test script would select that C: dcc32 under the observed environment. A past build's exact executable/hash cannot be proved from script text alone without that run's environment/log. The operator reports successful Win32 compilation and DUnitX execution; that report is not disputed and was not rerun.

The application build script explicitly invokes MSBuild with Config=Release and Platform=Win32. Existing UniWampTests.exe files in both checkouts have PE machine 0x014c (x86): 3,233,280 bytes in D:/uniwamp and 3,237,888 bytes in the T: checkout. These were only inspected on disk, not executed; their existence/architecture is not a new test verdict or proof of compiler provenance. They do not establish Win64 qualification.

## Fresh integrity and licensing observations

Both Studio roots still have bin64/bds.exe Authenticode **HashMismatch**, version 29.0.55362.2017, SHA-256 4828a1fb7fddc7d5e5549dab04b6cd92a22aa0dc8962cd7dbdce03cc6fc177f8. Their bin/bds.exe signatures are Valid. The current C: compiler support DLLs inspected in bin/bin64 are individually signed Valid. These observations do not resolve the modified IDE or integrity of the distribution as a whole.

Both ReadMe.txt files still identify `Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5`; both roots retain a Keygen directory. That directory's contents were not opened or executed. The current uninstall entry names Embarcadero RAD Studio 12, version 29.0.55362.2017, publisher **Lsuper**. HKCU/HKLM BDS 23.0 have ProductVersion=29 and the C: RootDir but no Edition value. No independently verified official installer provenance or licensed edition/entitlement was established.

The installation License directories have zero files. ProgramData licensing artifacts exist. No license secrets were read or printed, and file presence/absence alone is not proof that a license is valid or invalid. This audit does not assert unlicensed use; it records that licensing could not be verified under the required qualification contract. Successful reported Win32 compilation does not repair the signature mismatch or independently verify entitlement.

## Environment initialization, integration and dependencies

- rsvars.bat exists at both roots' bin directories. It was read, not executed. Both copies hardcode C:/Program Files (x86)/Embarcadero/Studio/23.0 and the current C: public-documents/common and .NET Framework locations. Calling the T: copy would select C:, creating a misleading alternate-root assumption.
- CodeGear.Delphi.Targets and CodeGear.Common.Targets exist. Explicit signed MSBuild locations are C:/Windows/Microsoft.NET/Framework/v4.0.30319/MSBuild.exe (4.8.9221.0) and C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/MSBuild/Current/Bin/MSBuild.exe (17.14.60.43110). MSBuild is not currently resolved on PATH; rsvars would add its Framework path. Neither executable was invoked.
- Both roots contain Win64 release System.dcu, Vcl.Forms.dcu and FireDAC.Comp.Client.dcu, FireDAC.Comp.Client source, DUnitX.TestFramework and NUnit XML logger source. This verifies dependency availability on disk only. Windows SDK include versions 10.0.22621.0 and 10.0.26100.0 are present.
- Process/machine Delphi PATH entries select only existing Studio 23.0/bin and its existing public Bpl directory. No stale Studio 37.0 entry was found. One unrelated stale process PATH entry remains: C:/Users/ketan/.codex/tmp/arg0-windows/codex-arg0elX3u2. No PATH/registry/environment initialization was changed.
- The project-local x64 fbclient.dll remains 2,073,088 bytes, version WI-V5.0.4.1812, SHA-256 0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6. No actual Delphi loaded-module path or FireDAC runtime connection was measured.

## Exact missing prerequisites and manual remediation

1. Establish an official Delphi 12 installation source and a verifiable licensed edition/Win64/FireDAC entitlement through the operator's legitimate vendor records. Provide nonsecret review references, not license keys or passwords.
2. Repair/reinstall from that official distribution into a clean, known root and independently verify installation consistency, compiler/support-library and IDE signatures/hashes. The identified T: copy is byte-identical for these compiler/IDE files and is not an independent repair source. Merely deleting the Keygen folder or copying the already mismatched IDE is not verification. No licensing bypass or questionable utility is permitted.
3. Verify Win64 VCL/RTL, FireDAC, DUnitX/XML logger and SDK components on the clean installation. Review its rsvars/root settings so it cannot silently select the old C: installation. Use explicit process-local BDS/MSBuild paths, not global PATH modifications or the current T: rsvars.
4. Run the existing read-only inventory against the independently verified root:

   ```powershell
   python -X utf8 -B tools/qualify_p05a_r4.py inventory --bds '<verified Studio root>'
   ```

   Supply the local nonsecret toolchain review JSON specified by the existing checklist, binding official-installation/edition/entitlement references and reviewed compiler/targets/rsvars/MSBuild hashes. Inventory can return 3 until these requirements are met; do not fabricate review fields or bypass an integrity failure.
5. Once verification passes, follow [the exact R4R resumption prompt](../prompts/P05A-R4R-runtime-resumption.md) and [runtime checklist](P05A-R4-runtime-qualification-checklist.md). Use tools/qualify_p05a_r4.py build/combined with --bds, --review, explicit --msbuild and a real disposable --scenarios map. Build the real eight application/test targets cleanly in Win64 Debug then Release. Execute and reconcile all 67 P05-A cases and the separate 109 earlier-phase cases. Close actual FireDAC telemetry and adapter interruption/008/009-to-010/restart/ownership gaps using live isolated R3-style fixtures, then queue/010 permission and VCL regressions. Existing native acceptance remains valid and must not be repeated unless affected by a source/database correction.

## Runtime qualification result and preservation

No verified Delphi 12 Win64 environment was established in the reviewed locations, so the conditional runtime stage was not entered. There were zero clean builds, zero RLpackingslip Delphi tests executed, and no new FireDAC, migration-adapter, queue or VCL runtime results. All 67 P05-A tests and 109 earlier-phase tests remain unexecuted. Runtime discovery/pass/fail/skip/exclusion counts are not newly measured. No accepted native Firebird tests were rerun, and no database or application code changed.

Machine evidence: `%TEMP%/RL_R4R_discovery_umup1tdn/environment.json`, binary-metadata.json, uniwamp-artifact-metadata.json and coverage.json; these contain read-only metadata, not credential/license contents. Snapshot metadata commands completed with exit 0. This fresh report preserves the source checkpoint and records the bounded discovery caveat rather than claiming all possible storage locations were certified.

SOURCE PRESERVATION CHECKPOINT UNCHANGED. RUNTIME QUALIFICATION BLOCKED. PRODUCTION ISSUE DISABLED. P05-B NOT AUTHORIZED. No Git staging, commit, push or merge. Stop after this report.


## Repeat-request fresh recheck

UTC timestamp: 2026-12-20T18:52:30.258466+00:00. Starting HEAD remains fda4a25e69567f6df47d02d962f6e9a0e6dd82fc; no tracked edits or staged paths were present. The previously created report was preserved and this recheck appended.

Fresh Get-Command, registry and UniWamp script inspection again resolves dcc32.exe to C:/Program Files (x86)/Embarcadero/Studio/23.0/bin/dcc32.exe under the observed environment. D:/uniwamp/tests/run-all.ps1 delegates to src/build.bat and src/test.bat. Application build explicitly chooses Platform=Win32, and the test script invokes dcc32 via PATH. No historical invocation environment is inferred or script executed.

All eight known compiler files in the C:/T: roots were freshly rehashed and signature-checked. Version remains 29.0.55362.2017, all eight individual compiler signatures Valid, and the corresponding copies byte-identical. Both bin64/bds.exe files still report HashMismatch with the previously recorded hash. Both ReadMe identifiers remain Lite.v18.5 and both Keygen directories exist. Uninstall publisher remains Lsuper; registry Edition remains absent. No entitlement or official provenance reference was established. License directory file counts were inspected without reading license secrets; those counts do not determine license validity.

Win64 System/VCL/FireDAC DCUs and FireDAC/DUnitX/XML logger source, rsvars.bat and CodeGear Common/Delphi targets were checked again and are present. Both explicit MSBuild installations remain signed Valid (4.8.9221.0 and 17.14.60.43110). Current PATH still selects C: Studio 23.0, with no stale Delphi entry; its unrelated stale Codex entry remains. No setup script, compiler or MSBuild build was run.

Standard installation roots were rechecked on D:/E:/F:/U:, with no additional root found there. A supplemental filename walk on these data volumes did not complete and was stopped. An initial walk was superseded to correct filename glob case handling; the corrected walk used --iglob for dcc32.exe, dcc64.exe and rsvars.bat. Their exit -1 statuses reflect stopping the owned scanner processes, not compiler/test failures. They establish neither absence of compiler files on those volumes nor additional completed coverage. The earlier search limits remain explicit.

New machine evidence is at `%TEMP%/RL_R4R_refresh_81a955d5363e430bb593571b5cefe4e1/binary-metadata.json`; supplemental scanner outputs/errors are retained alongside it. Metadata inspection commands completed with exit 0. No evidence was used to certify an uninspected alternative installation.

Runtime entry remains blocked. Required prerequisites are unchanged: independently establish legitimate installer provenance and licensed edition/Win64/FireDAC entitlement, repair/reinstall the inconsistent distribution through official media, and validate signatures/root initialization/dependencies. If the working UniWamp shell actually selects another nonstandard compiler root, its exact path and provenance/entitlement references are needed for direct verification; current script/PATH evidence alone cannot prove that historical selection. After verification, use the guarded build/test commands and the R4R prompt linked above. No source preservation, native Firebird retest, Delphi test, database, printer, staging, commit, push, merge or P05-B work occurred. All 67 P05-A and 109 earlier-phase tests remain runtime-unexecuted. Stop after this report.

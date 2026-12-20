# R4 fresh toolchain verification

Result: BLOCKED. Studio 37.0 has been removed and PATH now resolves dcc64.exe/bds.exe to Studio 23.0/bin. This improvement does not resolve installation integrity or entitlement. The current Studio 23.0 bin64/bds.exe is still Authenticode HashMismatch with the same SHA-256 recorded in Phase 0. The Keygen directory remains present; its contents were not opened or executed. ReadMe.txt still identifies Embarcadero.Delphi.12.3.v29.0.55362.2017.Lite.v18.5. The uninstall publisher is Lsuper, version 29.0.55362.2017. Registry ProductVersion is 29; Edition is absent. No verified licensed edition or official installation provenance was established.

The installation's License directory has zero files. ProgramData licensing artifacts exist, including a file named .cgb_license.corrupted; their contents and license secrets were not read. These observations alone do not prove whether a license exists. Signed compiler bytes establish the signatures on those files, not entitlement or integrity of the complete installed distribution. Historical compiler banner discrepancies were not re-executed.

| Relative file, Studio 23.0 | Metadata version | Signature | SHA-256 |
|---|---|---|---|
| bin\bds.exe | 29.0.55362.2017 | Valid | 7023f3c2f828ad0d710fae16981724a16cfea2737533e27911849aa2f09b6f33 |
| bin64\bds.exe | 29.0.55362.2017 | HashMismatch | 4828a1fb7fddc7d5e5549dab04b6cd92a22aa0dc8962cd7dbdce03cc6fc177f8 |
| bin\dcc64.exe | 29.0.55362.2017 | Valid | a4945a14f9c4de0ca2b38b4e772f45929235fa515f3621afb63387ac5f23ac03 |
| bin\dcc64290.dll | 29.0.55362.2017 | Valid | 90ffa61748dd5c55bb900ed9fc6d428248d3bea0141a27af47d453aec4c926e5 |
| bin\rsvars.bat | None | UnknownError | 4e72cdc2a170fa059b253967d9744b9fb6147cf057076a704457be9adb65ef6f |
| bin\CodeGear.Delphi.Targets | None | UnknownError | edc08dfe51e80685d3f012dbb2f619ec04494778c6c76ce84bbb95468f3489eb |

Current dcc64 location: C:/Program Files (x86)/Embarcadero/Studio/23.0/bin/dcc64.exe. Both bin and bin64 compilers have valid individual signatures; neither was invoked. Win64 System/FireDAC DCUs, FireDAC.Comp.Client source, Vcl.Forms source, DUnitX.TestFramework and XML NUnit logger source and the default VCL manifest exist. Availability is not a build, runtime or license verdict.

MSBuild is not on the current PATH. Explicit signed installations exist at C:/Windows/Microsoft.NET/Framework/v4.0.30319/MSBuild.exe (4.8.9221.0) and C:/Program Files (x86)/Microsoft Visual Studio/2022/BuildTools/MSBuild/Current/Bin/MSBuild.exe (17.14.60.43110). CodeGear.Delphi.Targets and Common.Targets exist. rsvars.bat was read, not run: it selects Studio 23.0 and .NET Framework v4.0.30319. BDS/BDSINCLUDE/BDSCOMMONDIR/FrameworkDir/FrameworkVersion/PlatformSDK are unset in the current process. Windows SDK include directories 10.0.22621.0 and 10.0.26100.0 exist. The removed 37.0 toolchain is absent from the current PATH; no PATH or registry setting was changed.

The project-local client third_party/firebird/5.0.4.1812-x64-client/fbclient.dll exists, size 2,073,088, metadata WI-V5.0.4.1812, PE AMD64, SHA-256 0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6. This matches the explicit FireDAC VendorLib pin. No DLL was loaded by Delphi in R4.

Reproducible command: `python -X utf8 -B tools/qualify_p05a_r4.py inventory`. Exit 3; sanitized machine inventory is `%TEMP%/RL_R4_8cgv2l1b/environment.json` and source.json. Earlier read-only observations used Get-AuthenticodeSignature, Get-FileHash, Get-Item/Get-Command, limited nonsecret registry properties, and SDK/dependency existence checks. No questionable licensing tool was run.

Operator prerequisite: provide a clean official licensed Delphi 12 Win64 installation and independent edition/entitlement/provenance review; resolve the repack indicators and signature mismatch through legitimate installation repair. Merely deleting indicators does not establish provenance. Reinventory and bind reviewed binary/targets/rsvars hashes before execution. No license keys or activation bypass are requested. See [manual checklist](P05A-R4-runtime-qualification-checklist.md).


R4 execution date: 2026-12-20. Repository D:/github/RLpackingslip, branch codex/phase-05a-protected-queue, HEAD 66de9d9500af0eb011767c051f43fa88909d608b unchanged. No compiler, MSBuild build, Delphi executable, server, printer or spooler was executed for qualification. Prior R2B/R3 native evidence remains accepted; it was not repeated or used as Delphi evidence.

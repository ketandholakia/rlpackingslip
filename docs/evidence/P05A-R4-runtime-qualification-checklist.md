# R4 manual runtime qualification checklist

This is a prepared procedure, not executed qualification. The current installation fails the provenance gate. Do not run its compiler, IDE, licensing executables or old generated application binaries to work around the gate.

1. Have the operator install/repair Delphi 12 from official distribution media with an appropriate licensed edition and FireDAC entitlement. Independently review installation source and licensing status, and resolve the signature mismatch/repack indicators legitimately. Do not upload license secrets. Verify SDK, VCL, Win64 RTL, FireDAC, DUnitX and XML logger source availability. Reinventory using the explicit new BDS root:

   ```powershell
   python -X utf8 -B tools/qualify_p05a_r4.py inventory --bds '<verified Studio 23.0 root>'
   ```

   This writes fresh external environment.json/source.json and returns 3 until review is supplied. A local review JSON must contain nonsecret official_installation_reference, licensed_edition, entitlement_review_reference, msbuild_sha256 and a sha256 object mapping every environment.json binary relative path to its independently reviewed hash. Check signatures and the actual edition/entitlement independently; generating that JSON is not license verification. No force/bypass flag exists. The compiler's metadata/banner and compiler DLL compatibility must also be reconciled on the genuine installation before accepting build results.

2. Review the vendor environment instructions and the verified installation's rsvars.bat. The wrapper initializes explicit BDS/include/common/Framework/LANGDIR variables and a process-local PATH; it does not execute the currently unverified rsvars.bat or modify global PATH. Use an explicit reviewed MSBuild executable, not whichever executable PATH happens to select.

   ```powershell
   python -X utf8 -B tools/qualify_p05a_r4.py build --bds '<verified BDS root>' --review '<local reviewed toolchain.json>' --msbuild 'C:\Program Files (x86)\Microsoft Visual Studio\2022\BuildTools\MSBuild\Current\Bin\MSBuild.exe'
   ```

   Actual existing targets are listed in the build report. The wrapper records exact argument lists, compiler banner command/exit, per-target build logs, AMD64 PE checks, sizes and SHA-256 in a new `%TEMP%/RL_R4_*` directory. It builds Debug then Release, fresh DCUs per target/configuration, and does not launch the application or agent. Seven DPROJs use explicit Platform=Win64, Config and output/debug/optimization properties; the foundation DPR uses explicit dcc64 with -B, -E, -N0 and vendor/unit/include paths. Two historical P00 spikes are excluded. These build branches remain untested until the toolchain is verified; investigate genuine compiler errors without global warning suppression.

3. Execute the unit runner from its verified build artifact manifest:

   ```powershell
   python -X utf8 -B tools/qualify_p05a_r4.py test --bds '<verified BDS root>' --review '<toolchain.json>' --artifacts '<build root>\artifacts.json'
   ```

   The exact foundation invocation is `<new Debug RadheFoundationTests.exe> <new absolute report.xml>`. Expect 119 named cases, not just a zero exit. Check all expected names, execution flags and errors/skips. Of these, only 31 belong to P05-A (13 queue, 16 stage, two parser); the other 88 are earlier-phase unit tests.

4. Prepare a new isolated Firebird server fixture host using R3 setup/cleanup functions and the verified archive. Keep its owning process alive through Delphi tests: running the R3 script to completion removes its databases and credentials. Validate private security DB/configuration/ACLs, process and loopback-only non-3050 listener before creating accounts. Create fresh named owner, operator, supervisor, administrator, designated/wrong agent, disabled and ordinary accounts only there. Put generated secrets in Windows Credential Manager through a trusted mechanism and retain target names, not passwords, in scenarios. Never put passwords in CLI, JSON, INI or logs.

5. Provision the actual aliases and scenario keys required by each existing fixture's Setup/LoadScenario code. T05A uses section [T05A], PackageRoot, FreshOwner/UpgradeOwner/RuntimeOwner and their recovery keys, plus role profile keys used by FixtureProfile/Open. Its aliases include RL_T05A_FRESH, RL_T05A_UPGRADE and RL_T05A_RUNTIME. Create separate fresh, upgrade, stale and restore targets wherever the fixture requires independent GUIDs. Do not repoint these at existing shared aliases. Use exact 001–010 and stage hashes from baseline-r3.json. Fixture profiles require Host, Port, Alias, DatabaseGuid, VendorLib, CredentialKey, RoleName, RestoreEpoch and bounded ConnectTimeoutSeconds/CommandTimeoutSeconds. Recovery files bind exact Applied/Expected inventories and TargetGuid/RehearsalGuid, backed by native verified backups, hashes, rehearsal/recovery records and an owner. Recreate consumed fixtures before reruns; setup is not automatically reset by the R4 wrapper.

6. Supply a local JSON map of real project stems RadheT01Integration, RadheT02Integration, RadheT03Integration and RadheT05AIntegration to their absolute disposable scenario INI paths. These contain credential references only. Execute:

   ```powershell
   python -X utf8 -B tools/qualify_p05a_r4.py integration --bds '<verified BDS root>' --review '<toolchain.json>' --artifacts '<build root>\artifacts.json' --scenarios '<local scenario map.json>'
   ```

   This also checks the foundation runner, then invokes each real integration executable as `--disposable <scenario.ini> <new report.xml>`. Required integration case counts are 6, 6, 9 and 36. The 36 T05A plus 31 unit cases form the 67 P05-A inventory; all remaining 109 cases are earlier phase. No default native SQL fallback exists. To build and execute in one guarded command, use mode `combined` with --bds, --review, --msbuild and --scenarios. No build/test executable is selected from an old source-tree output directory.

7. During actual FireDAC execution, capture the test process's loaded fbclient.dll module path, PE architecture and hash, rather than just the configured VendorLib property. Record client/engine versions and MON$ATTACHMENTS identity, protocol, authentication, wire-encrypted and negotiated plugin fields from the actual TFDConnection. Verify parameters, independent attachments, committed/rolled-back state, error codes and cleanup. The existing T01/T05A fixture sources are the starting point; additional telemetry/instrumentation is required. Expected x64 client hash is 0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6. R3 native results do not close this item.

8. Use actual RadheMigrate with isolated named-owner profiles and verified recovery evidence: `RadheMigrate --apply <owner-profile.ini> <recovery-evidence.ini> <repository root> [--through <version>]`. Exercise fresh-to-010, 008-to-010, 009-to-010 and already-current restarts. The existing T05A fixture covers the first two via current manifest and checks proof/ledger preservation. Add deterministic fault/barrier instrumentation around the actual adapter for before/after metadata commit, interrupted backfill, rollback and unknown commit acknowledgement; the current 16 in-memory stage tests do not cover this. Terminate only a PID whose executable and disposable target GUID were verified at its barrier. Independently inspect prefix 004 and the bound DDL_COMMITTED marker after interruption; 005 ledger/COMPLETE may appear only after atomic backfill. Reject unknown state/hash, incompatible versions and contradictory ledger. Test two concurrent actual maintenance attachments and app/agent rejection while incomplete. This additional actual-adapter probe implementation and execution remain open.

9. Run existing queue components through idempotency, changed fingerprint, simultaneous originals, confirmed extra copies, immutable proof, claim/ownership/generation/fencing, arm/finish, cancel, UNKNOWN, late completion, reconciliation, replacement and restore hold cases. Add authenticated Delphi regressions for migration 010 product/delivery/draft save/load/correction permissions; native r10 checks alone are insufficient. Never call Windows spooler/physical backends. Keep production issue disabled.

10. Inspect earlier-phase reports separately: full/partial/mixed packing, optimistic concurrency, immutable snapshot, draft and stored bitmap preview, stock validation and issue safeguards. Perform explicit VCL inspection only against disposable profiles, including DPI/keyboard/preview behavior from the P04 checklist; console/unit success is not VCL acceptance.

11. Stop the exact private server and verify its listener is gone, shared service/3050/config hashes unchanged, connections closed and Credential Manager test targets removed. Remove only generated security/FDB/FBK artifacts after resolving each absolute path below the recorded private root. Retain sanitized logs/XML/hashes. Build outputs are retained by default and no recursive deletion is issued by the wrapper. After evidence archival, delete only an explicitly checked immediate `%TEMP%/RL_R4_*` directory with native PowerShell Remove-Item -LiteralPath; never enumerate paths into another shell. Do not delete prior qualification evidence or change shared security databases.

12. Reconcile every discovered/executed/pass/fail/error/skip/exclusion/missing-name count, rebuild/rerun affected suites after corrections, update findings and exit review, then stop for checkpoint review. No Git commit or P05-B implementation follows automatically.

## P05B-R1 resumption delta (not executed)

Discovery remains paused until an installation change is reported and new runtime authorization is given. Retain the prior 67 P05-A cases and 109 earlier-phase cases; include 49 application and 25 reader cases. Current runner guards expect 193 unit/57 integration = 250 named methods. Compile new FireDAC/journal units referenced from RadheLabels.dpr. Extend actual Delphi migration/FireDAC scenarios through 011, including a 010-to-011 upgrade, all catalog pages, principal binding, proof reads and durable pending recovery. Native 134 outcomes do not replace these tests. Source-only command is `python -B tools/qualify_p05a_r4.py source`.

## P05B-R2 resumption delta (not executed)

Discovery remains paused; no compiler/DUnitX/FireDAC execution authorized by source-only P05B-R2. Preserve prior 250 methods and add 29 `RL.PrintRequestHardeningTests` methods. Current runner guards expect **222 unit /57 integration = 279 named methods** (P05-A 67, P05-B 103: 49+25+29). Extend actual adapter migration/scenario qualification through **012** (011-to-012 upgrade, rollback/failure, grant parity and module-only lifecycle lock), real FireDAC nullable/TFDStoredProc/BIGINT/UTF8/error-code/commit-loss paths, numeric conservative error mapping, typed recovery/supervised evidence workflow, and Windows journal exclusive-lock/ACL/read-only/disk-full/flush/crash/multi-process/multi-user behavior including resolution audit log. Native final 134 existing +34 new =168 outcomes do not replace Delphi/runtime acceptance. Source-only command: `python -X utf8 -B tools/qualify_p05a_r4.py source`; validation tools use project-local `.venv` (`jsonschema==4.26.0`).

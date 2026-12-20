# P05-A-R4R — Resume actual Delphi Win64 runtime qualification

Repository: D:\github\RLpackingslip. Branch: codex/phase-05a-protected-queue. Start from the local source preservation commit described in docs/evidence/P05A-source-preservation-checkpoint.md; inspect HEAD/status and preserve subsequent unrelated edits. This prompt is a future work specification. It does not authorize execution now or begin P05-B.

Read AGENTS.md, ADR-014/015/016, P05A-R2B/R3/R4 exit reviews, the R4 findings register, and docs/evidence/P05A-R4-runtime-qualification-checklist.md. Preserve the recorded native acceptance and migration history; do not repeat completed database investigations unnecessarily. Migrations 001–010 and stage sources are pinned in database/baseline-r3.json; database/baseline-active.json is the preserved R2B nine-version prefix.

## 1. Establish a verified toolchain before execution

The last current inventory still found Studio 23.0 bin64/bds.exe HashMismatch, Lite/repack ReadMe, a Keygen directory and unresolved official provenance/edition/entitlement. Studio 37.0 was removed and PATH improved, but that did not resolve integrity. Do not execute the suspect compiler, IDE or licensing tools. Have the operator establish a legitimate official Delphi 12 Athens installation with licensed Win64 and FireDAC availability. Independently review provenance, edition, entitlement, compiler/DLL consistency, signatures and SDK/dependency versions. Removing indicator files alone is not qualification. Do not expose license keys or passwords.

Run read-only inventory using the exact verified installation root:

```powershell
python -X utf8 -B tools/qualify_p05a_r4.py inventory --bds '<verified Studio root>'
```

Record the new external environment.json/source.json and exact exit code. The wrapper deliberately returns 3 until required independent review is supplied. Create a local, nonsecret review JSON according to the existing R4 checklist: official_installation_reference, licensed_edition, entitlement_review_reference, independently reviewed SHA-256 mapping for inventory binaries/targets/rsvars, and msbuild_sha256. Do not fabricate review fields or force past a failing gate.

## 2. Initialize Win64 and build actual projects cleanly

Review the verified rsvars.bat and MSBuild integration. Use explicit BDS/include/common/Framework variables and a process-local PATH, never a global PATH change. Confirm VCL, Win64 RTL, FireDAC, DUnitX/XML logger and Windows SDK. Recheck project-local x64 fbclient.dll: AMD64, version WI-V5.0.4.1812, SHA-256 0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6.

```powershell
python -X utf8 -B tools/qualify_p05a_r4.py build --bds '<verified Studio root>' --review '<local toolchain-review.json>' --msbuild '<explicit reviewed MSBuild.exe>'
```

Build Debug first, then Release. The current targets are:

- src/app/RadheLabels.dpr and RadheLabels.dproj.
- src/printagent/RadhePrintAgent.dpr and RadhePrintAgent.dproj.
- src/migrate/RadheMigrate.dpr and RadheMigrate.dproj.
- tests/unit/RadheFoundationTests.dpr (DPR only).
- tests/integration/RadheT01Integration, RadheT02Integration, RadheT03Integration and RadheT05AIntegration, each with real DPR/DPROJ files.

Two spikes/p00 DPRs are historical probes, excluded from the application qualification build plan. There is no separate rendering project; its tests are in RadheFoundationTests. The wrapper has prepared but unexecuted build branches: inspect and correct genuine build defects as necessary, preserving architecture. Require fresh per-target DCUs and outputs outside Git, explicit Win64, full rebuilds, exact commands/exits, warnings/hints, PE architecture, output sizes and SHA-256. Do not suppress warnings globally or count stale binaries as builds. Do not launch the application or agent as an automatic test.

## 3. Execute and account for the complete test inventory

```powershell
python -X utf8 -B tools/qualify_p05a_r4.py test --bds '<verified Studio root>' --review '<toolchain-review.json>' --artifacts '<fresh build root>\artifacts.json'
```

The foundation executable requires one new absolute XML report path. Its source was corrected to expect 119 cases and produce NUnit XML. The T03 runner now expects nine rather than eight cases. Both corrections remain uncompiled/unexecuted at this checkpoint; rebuild and verify them.

P05-A's 67 cases are 13 queue unit, 16 staged-migration unit, two parser regressions and 36 T05A integration methods. The unit runner also contains 88 earlier-phase methods. T01/T02/T03 integration contain 6/6/9 earlier-phase methods. Total application inventory is 176: 67 P05-A plus 109 earlier-phase. Preserve all cases; do not disable or weaken them. Static registration is not runtime discovery. Report discovered/executed/passed/failed/errored/skipped/excluded/missing counts and reconcile exact names. Reject empty reports, zero-test success, exclusions and count drift. Retain machine-readable reports. Six Python report-guard tests are separate verifier tests, never Delphi passes.

## 4. Use an isolated live Firebird fixture host

Reuse the R3 setup/ownership/path/cleanup controls from tests/integration/qualify_p05a_r3.py. Its standalone run deletes its databases before exit: old roots cannot serve as live fixtures. Keep a private fixture host alive during Delphi tests. Verify private runtime/config/security DB/database directory, loopback-only available non-3050 port and server process before creating accounts. Do not access the existing shared server or business databases. Use unique disposable credentials stored through trusted Windows Credential Manager handling; INIs/JSON/logs contain only credential target references. No command-line passwords.

Prepare actual fixture aliases, matching GUIDs, scenario keys, owner profiles, backups and recovery evidence from the existing T01/T02/T03/T05A fixture source. Do not invent scenario files or assert the R4 wrapper provisions them. Establish genuine fresh and 008/009 upgrade copies and single-user owner maintenance where needed. Supply a local JSON scenario map keyed by real executable stems:

```powershell
python -X utf8 -B tools/qualify_p05a_r4.py integration --bds '<verified Studio root>' --review '<toolchain-review.json>' --artifacts '<fresh build root>\artifacts.json' --scenarios '<local disposable-scenario-map.json>'
```

For combined builds and tests use mode combined with --bds, --review, --msbuild and --scenarios. Integration mode validates the foundation report and then invokes the four real integration executables with --disposable <scenario.ini> <new-report.xml>. No native-result fallback is permitted. Prepare/reset fixtures before each repeat.

Capture the actual loaded x64 fbclient.dll module path/hash and FireDAC client/server versions. Measure authenticated encrypted TCP, negotiated plugin, effective username/role/GUID, parameter binding, commit/rollback, independent connections, errors and cleanup through actual Delphi connections. R3 loopback native success is not Win64 FireDAC or LAN qualification.

## 5. Qualify the actual migration adapter and queue

Exercise RadheMigrate --apply <owner-profile.ini> <recovery-evidence.ini> <package-root> [--through <version>] and the real adapter against exact 001–010/stage bytes. Require fresh-to-010, 008-to-010 and 009-to-010, exact ledger/checksum rejection, incompatible version rejection and immutable proof preservation. The historical FreshThroughNine name now uses the ten-version manifest; preserve case identity when reconciling inventory.

Close R4-04 by adding/executing deterministic actual FireDAC adapter probes for before/after 005 metadata commit, interrupted backfill, rollback/restart, repeated recovery, unknown stage/binding, uncertain commit and concurrent migration ownership. The sixteen in-memory stage tests do not close those requirements. Verify a known PID and disposable database GUID at each interruption barrier before stopping only that process. Never replay an uncertain commit blindly. Compare with the qualified native contract and record differences.

Run actual queue idempotency/fingerprint/concurrent-original/additional-copy/proof checks; claim, ownership, generation/fencing and arm/finish; cancellation, UNKNOWN, late completion, supervisor reconciliation and linked replacement; restored hold/epoch controls. Add Delphi regressions for 010 customer delivery/product/profile/draft save/load/correction permissions. Maintain existing component boundaries; no P05-B services, printer or spooler calls.

## 6. Earlier-phase regressions, cleanup and exit criteria

Separately report P01 foundation, P02 masters/optimistic concurrency, P03 full/partial/mixed packing and immutable snapshots, and P04 rendering/draft/stored bitmap/invalid stock/production-issue safeguards. All 109 earlier-phase cases remain unexecuted at this checkpoint. Actual DPI, keyboard and preview UI inspection is required for any VCL visual acceptance claim.

Assign each confirmed defect an ID, implement the smallest correction, rebuild and rerun affected suites. Preserve migrations 001–010. Any confirmed database defect requires a reviewed forward correction and affected native/authenticated requalification; no silent accepted SQL edit. Keep production issue disabled.

After execution stop only the private server, verify private listeners/connections are gone and shared service/3050/configuration unchanged, remove only generated credentials/security/database artifacts with checked absolute paths, and retain sanitized logs/XML/hash evidence. Do not purge historical evidence.

Acceptance requires verified toolchain, clean Win64 Debug/Release builds, all 67 named P05-A tests discovered and executed with zero failures/errors/skips/exclusions/missing cases, separately reconciled earlier-phase results, actual authenticated FireDAC telemetry, completed actual adapter recovery/ownership probes, queue and 010 permission regressions, safe cleanup and explicit remaining LAN/physical gates. No native/Python/source success substitutes for Delphi execution. If any prerequisite remains unresolved, report BLOCKED or PARTIAL accurately; never claim zero-test success.

Update R4R evidence, compatibility, risks, backlog and test inventory; produce an exit review and stop. No production issue activation, physical printing, spooler submission, P05-B implementation or automatic commit/push/merge. Source preservation is not runtime or production acceptance.

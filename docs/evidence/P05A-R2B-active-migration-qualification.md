# R2B exact active migration qualification

Final command executed from the repository root on PowerShell 7.7.1 and Python 3.13.17. Exit 0. Native tools were extracted from the R1 official Firebird 5.0.4.1812 x86 archive only after rechecking its pinned SHA-256. No connection to the shared service or its databases was used.

```powershell
python -X utf8 -B tests/integration/qualify_p05a_r2b.py "$env:TEMP\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip"
```

Final work directory is RLqueue_R2B_8wj9k4qc in the Windows temporary directory. The driver retains numbered SQL, exact commands, exit codes, SQLSTATE and barrier transcripts in run.log and separate files outside Git. Console capture r2b-final.txt SHA-256 e87051f69696d1888ed85dedd5072d17f8ef2c614b6393796bec53ebc8e4205e.

The harness resolves only active_file entries in baseline-active.json and active stage sources. It checks all hashes against the compiled manifest. No candidate path, temporary SQL replacement or diagnostic override is used. Every target is a new disposable local file under its generated restricted root. GUID, owner, role and embedded transport are verified on each attachment. Classic mode permits independent local processes. Neither security database extraction nor server user changes occur.

| Target | Verified GUID | Result |
|---|---|---|
| fresh | 431E3978-8828-46C7-B634-DD84F248D78D | Exact active 001–009 ledger and catalog verified |
| active8 | 210858DA-B61F-4B90-82F0-38F31E26DBB5 | Exact corrected 008 built and synthetic history seeded |
| upgrade | D81FB87E-AD74-415C-B996-6318269AB97B | Verified native restore, exact 009 applied and data compared |
| failure | 40F2845A-9AAA-46B0-ACF9-78EFBDE4DA69 | Injected UUID collision rejected, all 009 changes rolled back |
| recovered | 8C7E957A-4141-495E-A79F-D463A45FEB95 | Independent backup recovery at corrected 008 |
| contracts | 6AEBF132-7AAF-4563-A5E7-7E4F11A68AE0 | 71 expected contract outcomes |
| races | 812141C8-1025-495C-AC35-08EF54578BE5 | Nine overlapping transaction scenarios |
| restored9 | 12210A9D-BBE4-4F51-ACBD-84690C44061A | Open historical queue held and epoch/generation rotated |
| interrupt5 | D5F9E90F-52F2-4D79-BFE3-C58ADE38504A | Two forced process terminations and staged recovery |
| rollback4 | F0EA6E65-C72C-45B8-921E-591387E326CA | Verified pre-005 backup recovery |
| stage_checks | 727186F6-30DD-4B75-BFE9-0E6A1E851E9D | Eight stage integrity/startup outcomes |

Upgrade backup SHA-256 was 6817b7a504ed1c6b1912f243d336cf8958edbabbc8b2baed12eb8d6b5006ea87. The business, snapshot and bitmap sentinel digest before backup, after restore, after 009 and after recovery was 9288b19f679033f09788bef54bb3a637cf8a73607cc8807bb2afb0e167d08516. This covers the documented R1 24-record comparison and does not claim comparison of every possible business column.

All nine race contenders used READ COMMITTED RECORD_VERSION NO WAIT against a winner held open by a verified barrier. Each returned SQLSTATE 40001 and a repeat diagnostic probe captured GDSCODE 335544336, SQLCODE -913. Final committed state was checked independently. The cases cover original UUID races, same UUID, claim, replacement, cancellation, authorization hold, reconciliation and generation rotation. Contenders rolled back; no automatic replay was used.

Forced native process termination before metadata commit left no 005 DDL. Termination during backfill left ledger 004, DDL_COMMITTED and the original NULL UUID. Resume populated the legacy UUID, committed COMPLETE plus ledger 005, preserved it on repeat read and continued to 009. Tampered 002, 003 and 005 source bytes were rejected before execution. Stage tests rejected incorrect bindings, versions, state constraints, incomplete operator and agent reads and premature completion.

Catalog inspection confirmed 195 queue grant relationships, 204 column-expanded rows, four legacy revocations, valid metadata and zero broken issue/copy references. Four separately pinned read grants expose only stage state to application roles. Real authenticated login and inherited account memberships remain separate R3 work.

The restored historical 009 gate was open. Under external isolation a supervisor established hold, an administrator rotated generation and epoch, and old authorization failed. Release stayed blocked until historical prepared work was cancelled. Database fencing cannot recall previously authorized external I/O. No printer or spooler operation occurred.


## Independent repeat qualification — 2026-12-20

The incoming working tree already contained the R2B implementation and reports. They were preserved and reviewed; no implementation rewrite was necessary. Repeated the exact full active-file command above with console redirection to `%TEMP%/r2b-revalidation-20261220.txt`. Process exit 0. Python 3.13.17, PowerShell 7.7.1; pinned Firebird archive verified by the harness. No compiler or shared service was invoked.

Disposable run root: `C:\Users\ketan\AppData\Local\Temp\RLqueue_R2B_mzi949av`. Console SHA-256: `e40fbe5dc0e2db93d841eff27445c28178a0d8464e9871c70d00ff884352475e`. Numbered SQL, commands and native output remain in that root's run.log. This repeat passed 71 contract outcomes, nine overlapping scenarios and eight stage guards: **88 passed, 0 failed, 0 skipped**. Fresh 001–009, corrected 008–009 upgrade, sentinel preservation, backup recovery, process interruption/recovery, three checksum rejections, grants/revocations and restore hold/epoch rotation also completed. Sentinel digest for this repeat: `6333ec392a310350c7053b57e186e352ba858029b0ada6273ec56d3d68bfe0f3`.

Static R2B, P05-A and R2 validators passed. Bundle validation initially failed with ModuleNotFoundError for jsonschema in default Python; rerunning with PYTHONPATH set to the existing `%TEMP%/rl-p04-static-20901b1f16b948c69af49907a0348ba3` passed without installation. git diff --check passed. These are source checks, not Delphi execution. The scoped Delphi inventory remains 67 authored / 0 executed / 67 unexecuted. Authenticated server and Delphi runtime equivalence remain pending.

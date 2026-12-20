# R3 exit review

**P05-A-R3 AUTHENTICATED SERVER QUALIFICATION PASSED — AWAITING DELPHI RUNTIME QUALIFICATION**

Authenticated loopback Firebird qualification completed with the forward corrective package through migration 010. Branch codex/phase-05a-protected-queue and HEAD 66de9d9500af0eb011767c051f43fa88909d608b are unchanged. All incoming uncommitted work and historical R1/R2/R2B evidence were preserved. No commit, push, merge or P05-B work.

The accepted 001–009 checksums remain byte-for-byte unchanged. R3 found two permitted-operation failures at prefix 009: product save lacked PACKING_PROFILE locking rights, and draft save lacked CUSTOMER locking rights. Related missing module grants were identified by source review. These were corrected with new ordinary migration 010, not by rewriting an accepted migration or admitting old hashes. Its SHA-256 is ba7be05a5806357fbbff25f2e907046ca2266f67034685a0dc671a53b1cc5eb6. database/baseline-r3.json extends the preserved R2B catalog, and the current Delphi manifest/source resolver require 010. Seven column UPDATE grants go to existing procedures only. See [findings](P05A-R3-security-findings.md) and [ADR-016](../../adr/ADR-016-forward-module-lock-privileges.md).

| Final qualification scope | Passed | Failed | Skipped |
|---|---:|---:|---:|
| Authenticated SQL outcomes | 225 (31 permitted, 194 expected denials) | 0 | 0 |
| Synchronized authenticated overlaps | 10 | 0 | 0 |
| Separate native single-user ownership checks | 3 | 0 | 0 |
| Explicit principal telemetry reports | 9 | 0 | 0 |
| Invalid password / nonexistent DB checks | 2 | 0 | 0 |

The first two rows comprise 235 named core native outcomes. Ownership and authentication categories are reported separately. The original 71 queue cases are included in 225; they are not additional to it. The earlier 88 embedded R2B outcomes remain historical accepted evidence and are not added to R3 totals. Unremediated baseline diagnostic runs reproduced two failed permitted operations; these failures and development harness aborts are retained and are not relabeled as passing baseline qualification.

All normal runtime categories used independent Srp256 authenticated TCPv4 loopback attachments with required ChaCha64 encryption, effective principal/role and GUID checks. The owner, application administrator, supervisor, operator, designated/wrong agent, disabled and ordinary/unmapped categories were exercised. Disabled application users can authenticate to Firebird but business calls are rejected. Inherited permissions and PUBLIC/module-helper/legacy checks did not bypass actor validation. No physical host identity or LAN acceptance is inferred. See [authentication](P05A-R3-authentication-results.md) and [permissions](P05A-R3-effective-permissions.md).

Fresh ordinary extension to 010 and restored-copy 009-to-010 upgrade passed. Copy regressions covered delivery-address/product/profile operations, draft save/load/correction and 25 direct-update denials. Native backup before 010 had SHA-256 800c55251cfbf7bc2647838a89eacfa0ae5d492260d0610e8db2d27e6b107ab2. Grants and ledger rollback together; committed copy reached 010, while an independent recovery restored the original 009 ledger. This is a forward change with a verified recovery path, not a downgrade or ledger rewrite. The original 005 staged interruption qualification was not unnecessarily repeated; Delphi stage runtime remains pending.

Main command (repository root, PowerShell 7.7.1, Python 3.13.17):

```powershell
python -X utf8 -B tests/integration/qualify_p05a_r3.py "$env:TEMP\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip"
```

Exit 0. Main root `%TEMP%/RLqueue_R3_fe3cs_ov`, PID 23100, loopback port 61104. Console `%TEMP%/r3-active-final.txt` SHA-256 e3a37687014f811a5ae040ac327799dd4dc44dc5e8210ac4f114da78fc687b37. Corrected contracts copy GUID {19D889B0-A655-4663-9F21-61F8A8FD8F7C}; fresh race copy GUID {7F430AB5-251F-4156-B7C1-76E6C684E042}. Numbered SQL embeds each guarded GUID and run.log records command/exit/native output. Native client ISQL WI-V5.0.4.1812; server 5.0.4, from pinned official x86 archive.

The same command with `--ownership-only` exited 0. Root `%TEMP%/RLqueue_R3_12s4vlan`, PID 5080, port 51007; console `%TEMP%/r3-ownership.txt` SHA-256 54b69e3235214420ee15abcecb2b2eb0c788f83fb95ef06012e184f37836a752. Native gfix single-user mode denied a second owner and an operator while the verified first owner held its attachment, then normal mode and ledger 009 were verified. This qualifies native server exclusion, not execution of the FireDAC adapter.

All ten concurrency scenarios used verified READY/identity barriers and bounded READ COMMITTED RECORD_VERSION NOWAIT transactions. Contenders produced SQLSTATE 40001, GDSCODE 335544336, SQLCODE -913. Persisted effects were independently checked. Restore used authenticated control connections to hold the historical open gate, rotate generation/epoch, reject stale authorization and block release until historical work was cancelled. No automatic replay, spooler call or physical printing occurred. See [concurrency](P05A-R3-concurrency-results.md).

Cleanup stopped only the generated server processes, verified their listeners disappeared, removed private credentials/security and database/backup artifacts, and retained sanitized evidence in restricted temporary roots. All ten initialized R3 roots have cleanup.json. The original FirebirdServerDefaultInstance remained Running, PID 4552, ::3050; all three shared configuration hashes remained equal. No shared account, security database, business database, service, firewall or system DLL operation was issued. See [isolation](P05A-R3-environment-isolation.md) and [cleanup](P05A-R3-cleanup-verification.md).

Static validation exited 0 for tools/validate_p05a_r3.py, validate_p05a.py, validate_p05a_r2.py, validate_p05a_r2b.py and validate_bundle.py (existing temporary jsonschema path). git diff --check passed. Bundle fixtures, source paths, ten-version pins and preserved prefix were verified. No dependency was installed. The 67 authored Delphi P05-A tests remain zero executed / zero runtime passes / 67 unexecuted, including all 49 original cases. No compiler was invoked.

Checkpoint ready for operator review of R3 native qualification. Remaining work: verified Delphi 12 Win64 compilation/DUnitX and FireDAC execution, migration/transport uncertainty tests, Win64 client deployment, real multi-computer LAN qualification, secure deployment credential/host controls and separately authorized driver/spooler/physical acceptance. Native x86 loopback success does not establish those outcomes. Production issue remains disabled. Stop here.

## R3 changed-file inventory

25 Git-visible paths were added or updated by R3; incoming changes remain unstaged. The ignored local docs/evidence/P00-risk-register.md received an additional R3 link.

- adr/ADR-016-forward-module-lock-privileges.md
- backlog.csv
- database/010_module_lock_privileges.sql
- database/README.md
- database/baseline-r3.json
- database/candidate-r3/010_module_lock_privileges.sql
- database/candidate-r3/manifest.json
- docs/evidence/P00-compatibility-matrix.md
- docs/evidence/P05A-security-grant-matrix.md
- docs/evidence/P05A-test-matrix.md
- docs/evidence/P05A-R2B-risk-register.md
- docs/evidence/P05A-R3-authenticated-server-plan.md
- docs/evidence/P05A-R3-environment-isolation.md
- docs/evidence/P05A-R3-authentication-results.md
- docs/evidence/P05A-R3-effective-permissions.md
- docs/evidence/P05A-R3-concurrency-results.md
- docs/evidence/P05A-R3-security-findings.md
- docs/evidence/P05A-R3-cleanup-verification.md
- docs/evidence/P05A-R3-risk-register.md
- docs/evidence/P05A-R3-exit-review.md
- src/application/RL.MigrationManifest.pas
- src/infrastructure/RL.PackagedMigrationSource.pas
- tests/integration/qualify_p05a_r3.py
- tools/validate_p05a.py
- tools/validate_p05a_r3.py

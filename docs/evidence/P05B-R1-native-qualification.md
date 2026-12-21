# Executed native qualification

Current P05B-R1 review, 2026-12-21. Planning checkpoint: `659b45d5270129584aa51c218cc94fccb0010c6d`. Branch: `codex/phase-05b-print-request-services`. Source-only Delphi work; production issue and printing remain disabled. No compiler, DUnitX, toolchain discovery, physical device, shared Firebird change, push or merge was performed.

Final command (PowerShell, repository root):

```powershell
python -X utf8 -B tests/integration/qualify_p05b_r1.py "$env:TEMP\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip" > "$env:TEMP\p05b-r1-native-final.txt" 2>&1
```

Exit 0. **134 PASS, 0 FAIL, 0 SKIPPED** = 54 new reader/migration outcomes + 71 affected queue contract checks + nine controlled concurrency scenarios. These are native SQL outcomes, not Delphi tests. Additional transport telemetry and invalid-password/unknown-database rejection support the isolation evidence and are not added again to the 134.

Firebird engine 5.0.4; client ISQL WI-V5.0.4.1812. Official pinned archive SHA-256 e46747ee167fb0b305bf2a7cec70964fa2499f58a7e5f89e64ff0ebac8f4768a. First documented run metadata (retained in [machine-readable summary](P05B-R1-native-results.json)): private runtime/security/config/database root %TEMP%/RLqueue_R3_20mj0ro1; PID 13800; loopback 127.0.0.1:56888. R3 infrastructure independently verified this listener, security database and server before creating disposable users. Nine independently authenticated principals used Srp256/ChaCha64 encrypted TCPv4. This is localhost qualification, not LAN or x64 FireDAC qualification.

First documented run database identities: fresh {0B81D461-3329-48A3-84E7-2AB0D3A5EC06}; upgrade source {3557C85D-8DD9-4D23-9042-E541AFD31ABF}; separate race database {363D2E05-10A1-4F28-BCD6-756887EBCE27}. Restored copies were independently registered before use. Backup SHA-256: 2f251eaf260c99fbfb865dc2367133de8ceefff506e41bb281576d9c76d75598.

The 54 named outcomes are retained in [machine-readable summary](P05B-R1-native-results.json). They cover exact fresh 001-011, restored 010-to-011 upgrade, ledger hash, precommit rollback, injected failure rollback, backup recovery to 010, client checksum rejection, issued content/bitmap/queue fingerprint preservation, product identities and repeated-product items, equal box numbers, identical descriptions, renamed/inactive products, reassignment/deletion rejection, invalid and foreign identities, old reader/proof compatibility, direct table denial, lifecycle policies, role/disabled grants and receipt ownership.

The Q1 UTF8 reference was evaluated independently in Python and Firebird SQL, yielding aff14a2894528c56e60bd12a3355ca063f1d66805c0a17a80925a396d46b15fb. The unexecuted Delphi regional-invariance test pins that result. This does not establish Delphi parity until that test executes.

The 71 existing contracts include hold/epoch rotation, immutable history and authorization boundaries. Nine bounded read-committed/record-version/no-wait races cover original requests, identical UUIDs, cancellation versus claim, replacement, concurrent claims, held authorization, reconciliation versus late completion, cancellation versus authorization, and generation fencing. Expected conflicts included SQLSTATE 40001, native 335544336/-913, with persisted winner/loser outcomes verified. Names such as physical/arm/finish in the SQL harness are synthetic database transitions; no printer or spooler was invoked.

Harness remediation history: initial isql submission lacked SET TERM boundaries and failed with automatic cleanup; the next run exposed R2B's fixed preservation fixture-row count when extra issued labels were introduced. Only the new harness was corrected (PSQL terminators and fixture-independent preservation count); no migration patch, checksum bypass or historical harness edit was used. The corrected first successful run passed 40+71+9; the final expanded run passed 54+71+9. Do not add repeated outcomes together.

Cleanup: server stopped, private listener gone, all disposable databases/backups/security files removed, credentials cleared from memory; shared service/configuration snapshot unchanged. Sanitized run SQL/logs and isolation/cleanup JSON remain outside Git at the private root. The first run's captured summary log hash is retained in [machine-readable summary](P05B-R1-native-results.json); the current %TEMP%/p05b-r1-native-final.txt is the later strengthened-assertion rerun described below. No database/security artifact or credential is committed. Native execution did not compile or run Delphi.

## Independent rerun addendum

Two further isolated runs executed the same command against the same verified archive after the adapter remediation. Both exited 0 with 134 outcomes (54 reader/migration + 71 existing contracts + 9 races), zero failed or skipped, and confirmed cleanup: server stopped, private databases/security removed, shared snapshot unchanged.

- Independent rerun before strengthened assertions: root `RLqueue_R3_yi_746ha`; PID 25196; loopback port 57402; capture `%TEMP%/p05b-r1-native-verify.txt`; capture SHA-256 `0f40e3b7e5900cf3cf3714ca36492de352fbe9ef130eecdc270531e3dd0b5eed`. Fresh `{215023C9-7FCB-457E-BFC3-7FD026DDE0AC}`, upgrade `{274CBD5A-F8C4-4AC3-A735-B6729C6431B7}`, races `{05D31DEC-7F88-4D52-B3E4-69F1C70F88FD}`, backup SHA-256 `79c54af5e8c4a87118a1a3c6483581a992cb2321705f9dd0b321d62997bec7bb`, Q1 `aff14a2894528c56e60bd12a3355ca063f1d66805c0a17a80925a396d46b15fb`.
- Rerun after strengthening binding/lookup assertions in `tests/integration/qualify_p05b_r1.py` (current capture, overwriting the earlier final capture): root `RLqueue_R3_a0anf5v0`; PID 14928; loopback port 59062; capture `%TEMP%/p05b-r1-native-final.txt`; capture SHA-256 `69ab356d05ed00c7d1021d58235fac24112e0383ac8f2f9c152e679d7d4dd3e7`. Fresh `{5EE491CE-A250-4D93-AC02-5F78F51CB1E0}`, upgrade `{7F88C346-409A-433A-BD0D-56B975277F7C}`, races `{10F14ACB-9351-444B-961E-80E6021D3053}`, backup SHA-256 `08d4d66390db9c46a301c222ad8fa58a528c95a4022c9398139fc9dde7c0c64c`, Q1 unchanged. `READER_OK binding_read_authorized` now verifies `ON_HOLD 0`, `BINDING_APPROVED 1`, `BMP_SIZE 66` and the approved `424D42...` header; `READER_OK receipt_requester` verifies job ID 98000, fingerprint, `PREPARED`, epoch and `IS_REQUESTER 1`; `READER_OK supervisor_not_requester` verifies requester 0.

These are independent executions of the same 54 named outcomes; do not sum repeated runs. The isolated Firebird probe confirmed `SELECT * FROM RL_READ_PRINT_BINDING_V1(...)` fails natively with `-Procedure RL_READ_PRINT_BINDING_V1 is not selectable (it does not contain a SUSPEND statement)` while `EXECUTE PROCEDURE` succeeds; the adapter uses `TFDStoredProc` with `fiMeta`. The actual Delphi FireDAC path remains unexecuted and unqualified.

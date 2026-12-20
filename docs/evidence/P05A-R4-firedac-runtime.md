# R4 FireDAC runtime status

NOT EXECUTED. Verified project-local fbclient.dll file identity/PE architecture is recorded in the toolchain report. Actual Delphi loaded-module path, FireDAC client version, Srp256 authentication, negotiated encryption, engine version, parameter binding, commit/rollback, independent connections, role/user/GUID checks, error propagation and cleanup remain unqualified in R4.

R3's accepted x86 native server/client evidence is preserved and not repeated. It cannot substitute for Win64 FireDAC behavior. Reuse tests/integration/qualify_p05a_r3.py's isolated setup/account/server/path/cleanup controls once the compiler is verified. Its standalone runs remove security/databases before exit; those old temporary roots are not reusable live fixtures. A fixture host must remain alive during Delphi execution, provision approved aliases and GUIDs, use Credential Manager references rather than passwords in scenarios, and finally remove only its generated process/security/database artifacts and credentials.

Existing actual projects RadheT01Integration, RadheT02Integration, RadheT03Integration and RadheT05AIntegration accept `--disposable <scenario.ini> <new-report.xml>`. The prepared R4 integration wrapper invokes these, verifies executable architecture/hashes and rejects missing/empty/skipped/error reports. It does not provision scenarios or silently fall back to native SQL. The additional x64 loaded-module and negotiated encryption telemetry must be captured during the real FireDAC run. See the [runtime checklist](P05A-R4-runtime-qualification-checklist.md).


R4 execution date: 2026-12-20. Repository D:/github/RLpackingslip, branch codex/phase-05a-protected-queue, HEAD 66de9d9500af0eb011767c051f43fa88909d608b unchanged. No compiler, MSBuild build, Delphi executable, server, printer or spooler was executed for qualification. Prior R2B/R3 native evidence remains accepted; it was not repeated or used as Delphi evidence.

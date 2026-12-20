# R3 authentication and encryption results

Nine explicit telemetry reports passed, zero failed, zero skipped. Every ordinary harness attachment additionally checked its GUID, user, role, TCPv4 loopback address, Srp256 and encrypted flag before any operation. MON$WIRE_CRYPT_PLUGIN reported ChaCha64. Client: ISQL WI-V5.0.4.1812 Firebird 5.0; server engine 5.0.4 from MON$DATABASE/context and the hash-pinned 1812 archive. No Delphi client was executed.

| Principal | Effective role / purpose |
|---|---|
| R1_OWNER | NONE; authenticated named database owner |
| T05_ADMIN | RL_ADMIN; application administration |
| T05_SUPERVISOR | RL_SUPERVISOR |
| T05_OPERATOR | RL_OPERATOR |
| T05_AGENT | RL_AGENT; designated worker |
| T05_OTHER | RL_AGENT; wrong worker |
| T05_DISABLED | RL_OPERATOR; authenticated login, disabled APP_USER rejected by business procedures |
| T05_ORDINARY | NONE; ordinary unprivileged account |
| T05_INVALID | NONE initially; later granted operator role without APP_USER mapping and still rejected |

T05_NONE is an additional roleless contract fixture. SYSDBA was initialized exclusively for private bootstrap; it was not a runtime application identity. Eleven credentials were randomly generated for each independent security database and retained only in memory/child environment and stdin. The owner alone received CREATE DATABASE in that private security database; [Firebird documents this as a security-database privilege](https://firebirdsql.org/file/documentation/chunk/en/refdocs/fblangref50/fblangref50-security-granting.html).

Invalid password was rejected with SQLSTATE 28000. A nonexistent private database was rejected. Both negative checks passed. The operator's inherited RL_ADMIN membership through a directly selected parent role did not satisfy RL_REQUIRE_ACTOR; actor role mismatch was denied. No privileged Windows authentication or embedded fallback was used for qualification operations. Embedded execution was confined to private initial account bootstrap before the server started.

Required encryption and a single authentication/encryption plugin were configured and measured. This does not establish physical host identity or multi-computer LAN acceptance.


Execution: 2026-12-20, PowerShell 7.7.1, Python 3.13.17, official hash-pinned Firebird 5.0.4.1812 x86 portable runtime. Main command `python -X utf8 -B tests/integration/qualify_p05a_r3.py <pinned-ref.zip>` exited 0. Archive path used: `%TEMP%/rl-r1-f51de7064c09489c80a5c8f56e3d0248/ref.zip`. Main console `%TEMP%/r3-active-final.txt`, SHA-256 `e3a37687014f811a5ae040ac327799dd4dc44dc5e8210ac4f114da78fc687b37`. Private root `C:\Users\ketan\AppData\Local\Temp\RLqueue_R3_fe3cs_ov` retains sanitized numbered SQL, native command output and run.log under db, plus isolation-before.json, isolation.json and cleanup.json. Passwords were never written to these files.

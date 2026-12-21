# Reader authorization matrix

Current P05B-R1 review, 2026-12-21. Planning checkpoint: `659b45d5270129584aa51c218cc94fccb0010c6d`. Branch: `codex/phase-05b-print-request-services`. Source-only Delphi work; production issue and printing remain disabled. No compiler, DUnitX, toolchain discovery, physical device, shared Firebird change, push or merge was performed.

| Principal | Catalog / binding / receipt V1 | Constraints |
|---|---|---|
| Operator | Allowed | Active APP_USER, actual CURRENT_USER and RL_OPERATOR; own receipt flag |
| Supervisor | Allowed | Active APP_USER and RL_SUPERVISOR; may view other receipts, IS_REQUESTER stays false |
| Administrator | Denied | No new role grant; administration is not print-request authority |
| Print agent / other agent | Denied | No catalog, binding or receipt expansion |
| Ordinary principal / PUBLIC | Denied | No procedure or business-table grant |
| Disabled application user | Rejected | Authenticated TCP is possible; actor validation rejects application operations |
| Owner/bootstrap | Trusted provisioning | Disposable environment only; not ordinary application qualification |

All three new procedures call RL_REQUIRE_DISPATCH_ACTOR. Existing global dispatch access semantics are reused; there is no new tenant/customer ACL and no caller actor/role parameter. Historical dispatch eligibility is separate from current print eligibility. Cancelled and superseded catalogs remain historical reads with PRINT_ELIGIBLE=0. The procedure is read-only; identity guards reside in separate triggers. Module SELECT grants do not grant ordinary callers direct SELECT.

Authenticated non-owner checks executed allowed operator/supervisor catalog reads, binding read, own receipt, supervisor nonowner receipt, ordinary/agent/admin denials for all three V1 readers, disabled rejection for all three, four direct-table SELECT denials, and absence of PUBLIC/agent V1 grants. Existing 71 queue contracts and nine races also passed against 011. 010's module-only locking grants and legacy revocations are preserved byte-for-byte.

Native isolation used Srp256, ChaCha64 encrypted TCPv4 on loopback, not a LAN. Application adapters derive the effective role from the verified fixed profile, query actual CURRENT_USER, bind pending identity to database/principal, recheck it in the enqueue transaction, and use IS_REQUESTER on recovery. They expose no role substitution, claim, fencing or physical submission method. Diagnostic callbacks receive bounded categories and numeric database error codes, not SQL/parameters/passwords.

# P00-R3 LAN Qualification Readiness and Acceptance Plan

- Date: 2026-12-17
- Phase: P00-R2/R3 planning only; **no firewall rules changed, no second service installed, no production database accessed, no physical printing performed.**
- Baseline accepted: Phase 0-R1 single-host Win64 FireDAC loopback PASS=29 FAIL=0 with retained Firebird 5.0.4.1812 x86 server and isolated official x64 client. R2 did not repeat successful R1 tests; this plan defines the pending real two-computer LAN acceptance.

## 1. Current read-only LAN/firewall state on `RL1`

| Item | Observed (2026-12-17, R2) |
|---|---|
| Hostname | `RL1` |
| OS | Windows 11 Pro 10.0.26300 x64 |
| Active interfaces | `Wi-Fi` — Qualcomm QCA9377 802.11ac, `192.168.1.45`, gateway `192.168.1.1`; `Ethernet 2` (VirtualBox Host-Only) `192.168.56.1`; `vEthernet (WSL)` `172.27.160.1`; `Tailscale` `100.125.219.79` (IPv6 `fd7a:115c:a1e0::6233:db50`); Killer Gigabit Ethernet `Not Present` |
| Firewall profiles | Domain: Enabled=True; Private: Enabled=True; Public: Enabled=True; `DefaultInboundAction=NotConfigured` for all three (effective default not assumed; operator to verify) |
| Firewall rules referencing TCP 3050 / Firebird | **None found** in read-only query of `Get-NetFirewallPortFilter`/`Get-NetFirewallRule` |
| Firebird listener | `::` port 3050, PID 4824 |
| Existing approved server | Firebird `5.0.4.1812` x86, service `FirebirdServerDefaultInstance`, TCP 3050, `ServerMode = Super` |
| Existing approved x64 client | `third_party/firebird/5.0.4.1812-x64-client/fbclient.dll` (`WI-V5.0.4.1812`, AMD64/x64, SHA-256 `0b8b81b7...`) |
| Second Windows computer / client workstations | **Not identified in repository/session** |
| USB print host | **Not identified** |
| Firewall changes made in R2 | None |

**Interpretation:** the statement "no firewall rule referencing 3050 exists" is an observed rule-listing result, not proof that LAN clients can or cannot reach port 3050 (domain policies, profile defaults, virtualization adapters and remote networks can change effective behavior). Real reachability and allowlist state must be measured from both client workstations and recorded before acceptance.

## 2. Completed evidence vs pending multi-host evidence

| Qualification item | Status | Evidence / scope |
|---|---|---|
| Single-host Win64 FireDAC loopback TCP connection | **PASS (R1)** | `P00-R1-win64-client-remediation.md`: 29/29 checks; explicit isolated x64 client path; server 5.0.4; client `WI-V5.0.4.1812 Firebird 5.0` |
| Loopback encrypted transport/auth | **PASS (R1)** | `MON$ATTACHMENTS` from Win64 FireDAC: `AUTH_METHOD=Srp256`, `WIRE_ENCRYPTED=True`, `CRYPT_PLUGIN=ChaCha64`, `PROTOCOL=TCPv6`, `REMOTE_ADDR=::1/...` |
| Loopback two simultaneous connections / optimistic CAS / atomic claim | **PASS (R1)** | Same-process two-connection spike 29/29 (rows=1/0 conflict; winner/loser claim; stale token rejected) |
| Existing server unchanged by R1 | **PASS (R1)** | Service/listener/config/binary hashes/process identical before/after; one service; System32/SysWOW64 untouched |
| Two distinct client computers over LAN | **PENDING** | No second host identified; loopback is not multi-host acceptance |
| Firewall allowlist / TCP 3050 reachability across LAN | **PENDING** | No firewall rule for 3050 found locally; operator must identify host networks/allowlist and verify from both clients; no firewall change performed |
| Non-SYSDBA authentication and native role enforcement | **PENDING** | Only disposable local admin principal used in R1; per-user accounts/roles/P01 procedures not implemented; no security5 changes |
| Remote-address WireCrypt verification | **PENDING** | Loopback `::1` verified; need `MON$ATTACHMENTS` from real client IPs over LAN |
| Concurrent dispatch editing across two hosts | **PENDING** | CAS primitive verified loopback in one process; need two-client-host harness/integration test |
| Network interruption / reconnection | **PENDING** | Requires two-host test procedure and P01/P05 test harness; no automatic retry of ambiguous work |
| Duplicate request prevention across hosts | **PENDING** | Requires P01/P05 queue idempotency implementation/tests; schema has unique UUID but procedure path not implemented |
| Agent heartbeat/claim failover/UNKNOWN | **PENDING (P05)** | Not part of LAN transport test; requires print agent implementation and mock/physical printer tests |

## 3. Preconditions and roles for real two-computer LAN acceptance

Operator/IT actions (all require approval; none performed in R2):
1. **Identify server and client hosts:**
   - Server host: hostname/FQDN, approved IP(s) (the retained Firebird server may remain on `RL1` or move to an approved central server host only with operator approval; record OS/build, interface, gateway, local disk DB path/alias).
   - Client host A and Client host B: two distinct physical/virtual Windows computers on the same approved LAN subnet; record hostname/IP/interface/OS/build; each must support Win64.
   - USB print host: identify separately or explicitly approve same host; not required for FireDAC transport test but required later for P05.
2. **Authorized client allowlist:** list exact client IP addresses/subnet(s) allowed to reach server TCP 3050. No internet/WAN/Tailscale/Public exposure unless explicitly approved for private LAN only; do not use unapproved VPN paths. Operator approves firewall rule changes separately; no agent automatic firewall edits.
3. **Deploy isolated x64 client runtime:** copy/package `third_party/firebird/5.0.4.1812-x64-client/` to an approved application-local path on both client hosts; verify SHA-256 of `fbclient.dll` (`0b8b81b7...`), PE AMD64/x64, version `WI-V5.0.4.1812`; verify no System32/SysWOW64 replacement; configure FireDAC `VendorLib` explicitly to that path.
4. **Test database:** use an authorized disposable/test database on the server local disk (never production); e.g. new `radhe_labels_lan_test.fdb` created for this test; record path/hash/owner; clean up only with approval after evidence retention.
5. **Test accounts:** after P01/operator approval, create two non-SYSDBA test accounts with least-privilege operator/supervisor/agent test roles in a disposable/test setup (not production); credentials supplied via secure environment/credential store, never written to source/logs/evidence. R2 creates no accounts.
6. **No-production guarantee:** no production `.fdb`, no existing business database, no customer data; test data synthetic only.

## 4. Step-by-step LAN acceptance procedure

### Phase L0 — Record baseline and approvals
- Record date/time, operator, server/client hostnames/IPs/OS, server Firebird version/service/port/config hashes, client isolated client SHA-256/PE version, firewall profile state and complete rule query before changes.
- Record explicit operator approval for any firewall/account/config changes and maintenance window.

### Phase L1 — Server identification, listener and reachability
1. On server: confirm service `FirebirdServerDefaultInstance` running and only one Firebird service; confirm listener `Get-NetTCPConnection -LocalPort 3050 -State Listen` shows `::`/`0.0.0.0`:3050 expected process; record `firebird.conf` override and server version unchanged.
2. Capture firewall state per profile and existing port-3050/Firebird rules on server (`Get-NetFirewallProfile`, `Get-NetFirewallPortFilter`/`Get-NetFirewallRule` read-only).
3. On each client host: capture local firewall/network state read-only; test server TCP port 3050 reachability:
   `Test-NetConnection -ComputerName <server-host-or-ip> -Port 3050`
   Record `TcpTestSucceeded`, source IP/interface, route and error if any.
4. If unreachable, **STOP**; operator decides whether to add a narrowly scoped inbound allowlist rule (server port 3050, remote address = exact client IP(s), profile restricted to private/domain LAN). Agent does not edit firewall automatically.
5. Verify no broader exposure: listener should not be published to WAN/public; confirm allowlist only; record after-state if firewall rule was approved/added.

### Phase L2 — Non-SYSDBA authentication and WireCrypt from each client
1. Deploy/verify isolated x64 client on Client A and Client B; confirm `fbclient.dll` hash/PE arch per host.
2. From Client A run the Win64 `FireDACSpike.exe` with the isolated client path and disposable DB using env-supplied non-SYSDBA test credentials; require **`PASS=29 FAIL=0`, exit 0** and capture full output. Repeat from Client B.
3. Required observed lines for each client:
   - `PASS client-library-loaded <client-local isolated path>`
   - `ENGINE_VERSION=5.0.4`
   - `CLIENT_VERSION=WI-V5.0.4.1812 Firebird 5.0`
   - `ATTACHMENT=AUTH_METHOD=Srp256 WIRE_ENCRYPTED=True CRYPT_PLUGIN=ChaCha64 PROTOCOL=TCPv4|TCPv6 REMOTE_ADDR=<client-ip>/<port>` — the remote address must be the real client host IP, not server loopback; `PROTOCOL` must be TCP.
4. On server, with approved DBA/operator access, query `MON$ATTACHMENTS` read-only during the client runs to confirm both distinct remote addresses, auth method, wire encryption and role; do not print passwords.
5. If authentication falls back to legacy/unencrypted or non-SYSDBA login fails, **STOP** and resolve server/schema/role configuration before proceeding.

### Phase L3 — Two-client concurrent editing and optimistic locking
Use an approved P01 integration test harness (or equivalent executable built/approved after toolchain/deployment gates) that creates a synthetic test record/table on the disposable DB; no production code yet. Two separate client processes on Client A and Client B:
1. Both load record `ID=1`, `VAL='initial'`, `REV=1`.
2. Client A updates `WHERE ID=1 AND REV=1` setting `VAL='clientA'`, increments `REV`; commit → expect affected rows `1`.
3. Client B attempts stale update `WHERE ID=1 AND REV=1` setting `VAL='clientB-stale'`; commit → expect affected rows `0` (optimistic conflict); UI/service must reload/compare, never overwrite silently.
4. Verify final record = `clientA`, `REV=2`.
5. Repeat with simultaneous transaction start and row-lock/interleaved ordering; record timestamps/rows and no lost update.
6. Acceptance: conflict detected on stale writer; no lost update; both clients see committed state after reconnect/refresh; test evidence signed by operator.

### Phase L4 — Atomic print queue claim across hosts
1. Seed one synthetic `PREPARED` queue/attempt row in disposable test schema (equivalent to `P00_CLAIM`).
2. Two authorized test agent workers on Client A and Client B start concurrently with distinct fence tokens and attempt conditional claim `UPDATE ... WHERE ID=:id AND STATE='PREPARED'`.
3. Expect exactly one winner `rows=1`, one loser `rows=0`; winner commits `SUBMITTING` + fence token before any external action; loser does not overwrite.
4. Stale token from loser attempts finalize → `rows=0`; owner token finalizes → `rows=1`; final state correct.
5. Repeat 20+ iterations to check race behavior; record all counts.
6. Confirm no client-side direct table claim outside protected procedure once P01/P05 procedures exist; R2 plan notes raw SQL primitive was verified loopback in R1 but protected procedure implementation is P01/P05.
7. Acceptance: no double claim/ownership; no stale finalization; queue state durable; commit-before-external-I/O rule documented.

### Phase L5 — Network interruption and reconnection
Operator-performed safe interruption (no firewall modification required; e.g., temporarily disconnect the client network/disable adapter on Client A only, or stop/start approved test app; do not disrupt production/other users):
1. **Idle network loss:** disconnect Client A network; verify Client B continues working; reconnect Client A; verify new connection works and prior session rolled back/closed per server timeout; no offline sync/printing allowed.
2. **Loss before commit:** Client A begins a transaction/edit, network lost before commit; verify transaction is rolled back/not committed; after reconnect, reload shows server state unchanged; no duplicate/lost data. Record operation token/idempotency key for any request attempted.
3. **Loss after commit before response:** Client A submits an idempotent test request (e.g., unique request UUID insert via approved procedure/test harness), commit occurs on server but response is lost; reconnect and query same request UUID → exactly one logical record exists; client must not blindly create a second request.
4. **Loss during agent claim/submission:** no printer/agent in LAN stage; document as P05 print-ambiguity test with mock spooler: after claim/commit before external submit, loss leaves `SUBMITTING`; after reconnect stale `SUBMITTING` is never auto-requeued; controlled recovery marks `UNKNOWN` only per supervisor process. Record as P05 pending.
5. Acceptance: no silent duplicate, no offline issue/print, reconnection re-establishes encrypted/auth session, uncertain outcomes remain explicit `UNKNOWN`, pending queue remains durable.

### Phase L6 — Duplicate request prevention and idempotency
1. Using approved test procedure/harness on two clients, send same `REQUEST_UUID`/idempotency token twice (sequential and concurrent) with same fingerprint.
2. Expect unique constraint/procedure returns the same logical job/result and exactly one job/item; no second print/submission token; fingerprint mismatch rejected.
3. Simulate network timeout after server commit (see L5 step 3) and client retry with same token; expect existing result returned, not duplicate.
4. Test different request UUIDs create distinct logical requests explicitly (user action), not accidental duplicate; copies expand as bounded test data per approved P05 procedure.
5. Acceptance: one logical record per request token; no duplicate job; ambiguous outcomes observable; audit/request correlation preserved.

### Phase L7 — Evidence, cleanup and sign-off
- Preserve outputs/logs outside repo or as sanitized evidence with no passwords/secrets; record commands, exit codes, test counts, timestamps, host/IP, firewall before/after delta, operator name.
- Cleanup disposable DB/test rows/test accounts only with operator approval; restore any temporary firewall rule to approved steady state; do not purge production queues (none); retain baseline snapshot.
- Sign-off block: server host/IP, clients A/B host/IP, allowlist, auth/wire observations, test results, unmet criteria/blockers, operator acceptance.

## 5. Acceptance criteria and stop conditions

**LAN qualification PASS requires all of:**
- Two distinct client hosts identified and reachable on approved LAN to server TCP 3050 with only approved allowlist exposure.
- Both clients load isolated x64 client (verified SHA-256/PE x64/version) explicitly via FireDAC and complete Win64 spike 29/29.
- Non-SYSDBA accounts/approved roles authenticate; `MON$ATTACHMENTS` from both remote IPs shows SRP256 + `WIRE_ENCRYPTED=True` + approved crypt plugin + TCP; no legacy/unencrypted fallback.
- Two-client optimistic locking/conflict, atomic claim race/fencing, network interruption/reconnection and duplicate-request tests pass with recorded evidence.
- Server/Firebird baseline remains unchanged except approved allowlist/accounts/tests; no production data/print involved.

**Stop/block conditions:** any failed authentication/encryption, unexpected plaintext/legacy protocol, unapproved firewall exposure, lost update/duplicate claim, duplicate request creation, unapproved production data access, or missing second host/approval.

## 6. Status

**LAN qualification: PENDING — operator action required.** Completed evidence is limited to single-host loopback R1 (PASS); real multi-host LAN qualification has not been executed; no firewall or server configuration was changed in R2.

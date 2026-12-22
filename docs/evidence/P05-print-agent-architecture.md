# Phase 5 print-agent architecture

## Recommended host

Extend the existing Delphi Win64 `RadhePrintAgent` composition root on the Windows PC physically connected to the TSC USB printer. Use an interactive background process under a restricted Windows logon account. Reuse the same lifecycle for manual launch and an operator-approved Task Scheduler logon trigger with an interactive token. Allow startup restart after a crash only after the startup recovery check. Keep configuration ACL-restricted and credentials in that Windows account's Credential Manager. Show an explicit offline status while the account is logged off or the PC is unavailable. The Windows account and the dedicated Firebird `RL_AGENT` login are separate identities. [Microsoft interactive task logon](https://learn.microsoft.com/en-us/windows/win32/taskschd/principal-logontype)

A Windows service would support operation without a user session. Service credentials, noninteractive vendor settings, queue visibility and driver behavior would need session-specific qualification. Defer service hosting unless unattended operation without logon becomes an approved requirement. Deployment and startup registration are separate operator actions. No automatic host failover. [Microsoft interactive services](https://learn.microsoft.com/en-us/windows/win32/services/interactive-services)

## Runtime responsibilities

1. Acquire the existing machine-wide mutex before opening the queue. Hold it for the worker lifetime on its owning thread. Verify mutex ACL behavior across sessions under the approved Windows account. Database authorization remains the cross-host arbiter.
2. Verify database GUID, schema ledger, encrypted attachment, principal, designated agent ID, generation, host binding and approved restore epoch. Bind the pinned queue/USB identity to the approved host. Windows names and local config identify deployment and support diagnostics. The server authorizes using named principal, active assignment and generation. Protect credentials on the authorized host and qualify the agent IP allowlist because a hostname or generation alone cannot attest a machine.
3. Report server-timestamped heartbeat and bounded health codes for readiness, spooler availability, approved profile match, queue hold and in-flight work. A separate connection per heartbeat thread keeps health readable during blocking I/O. Distinguish stale, held, printer blocked and busy. Propose the existing 5-second heartbeat and a 20-second stale threshold for testing. Expiry is a signal for recovery review and gives no authority to steal or resubmit.
4. Use a stoppable worker and bounded idle polling/backoff. Use a short claim transaction and close it before spooler operations. Recheck assignment, gate, row state, fence and verified profile immediately before obtaining durable submission authorization. Process a single label copy at a time. Capped reconnect delays apply only to database availability and read-only/status operations. For uncertain writes, reconcile by the original identity.
5. On shutdown, stop claiming, let the active call settle and record the matching outcome where possible. Do not terminate a worker during printer I/O as a routine cancellation mechanism. Release connections, printer handles and the mutex after the worker settles. If the process is forcibly stopped, startup checks outstanding attempts, holds the queue when needed and requires controlled reconciliation before resuming.
6. Keep a bounded host recovery journal, keyed by database and restore epoch, attempt and fence, for correlation around the external call and lost finish commits. Persist the submission intent before calling the backend and preserve receipt/error evidence without storing customer fields or proof bytes. Journal loss or ambiguity leads to a hold. Database history remains authoritative. [Queue and recovery rules](P05-queue-state-machine.md)

Use the existing agent service and verified FireDAC adapter as extension points. Inject `IPrintBackend`, a clock and wait/cancellation seam, an ACL-protected journal and read-only capability query. The VCL client enqueues and reads status through application services. Its executable has no submission backend.

## P05-D-R1 contract remediation (2026-12-21)

Forward migration 013 resolves the previously documented protected agent queue
identity/state/recovery contract gap with `RL_PRINT_CLAIM_V2`,
`RL_PRINT_READ_V2`, `RL_PRINT_ATTEMPT_STATE` and bounded
`RL_PRINT_RECOVERY_LIST`; 001-012 remain unchanged and legacy signatures remain
compatible. The FireDAC adapter verifies migration 013, maps these procedures,
fails closed on compatibility/capability mismatch and validates complete
identity before commit. Runtime startup consumes recovery inspection; production
`--agent` remains `BackendUnavailable` without P05-E backend. Isolated native
qualification passed 76 new013 +9 separate regression outcomes; Delphi/FireDAC
runtime and physical acceptance remain deferred. See
[P05-D-R1 exit review](P05D-R1-exit-review.md).

## P05-D source implementation status (pre-remediation, 2026-12-21)

P05-D adds `RL.PrintAgentConfig`, `RL.PrintAgentLifecycle`,
`RL.PrintAgentDiagnostics`, `RL.PrintAgentStatus`, `RL.PrintAgentPorts`,
`RL.PrintAgentQueueContract`, `RL.PrintAgentRuntime` and
`RL.PrintAgentConfigFile`, plus an extended FireDAC adapter and test-only
deterministic doubles (92 new unit methods; 448 total authored). The runtime
owns explicit lifecycle, configuration validation, host-mutex-before-queue
ownership, injectable-clock heartbeat scheduling, single-iteration processing,
startup inspection, cooperative background worker and graceful shutdown; no
VCL or database transaction spans backend I/O. `RadhePrintAgent.dpr --agent`
passes no backend and reports explicit `BackendUnavailable` because the P05-E
Windows backend does not exist; production roots contain no mock.

**Blocked contract gap:** existing 009/012 role-permitted procedures do not
expose the immutable job/dispatch/copy/revision identity fields, attempt state
by ID, or direct stale-in-flight inspection required by the P05-C attempt
contract. The FireDAC adapter advertises missing capabilities and refuses Claim
with `qekContractGap` before mutating `RL_PRINT_CLAIM`; no fabricated IDs,
base-table grants or migration patch are introduced. Resolve by separately
approved protected contract change plus runtime qualification. See
[P05-D queue adapter mapping](P05D-queue-adapter-mapping.md) and
[P05-D exit review](P05D-exit-review.md).

## P05-E source update (2026-12-22)

P05-E now supplies source-only Windows driver/GDI backend units behind injectable
`IWindowsPrintApi`/`IWindowsPrintJobSession` ports and a qualification-only fake
API under `tests/qualification/`. `RadhePrintAgent.dpr --agent` still passes no
backend and reports `BackendUnavailable`; the backend qualification gate defaults
to `QualificationRequired` and performs no Windows API call. Production printing
remains disabled pending operator review and separately approved Delphi/runtime
and TSC TTP-384MT/USB/stock/physical qualification. See
[P05E architecture](P05E-windows-backend-architecture.md) and
[P05E exit review](P05E-exit-review.md).

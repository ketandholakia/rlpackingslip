# P05-D background print agent architecture

Date: 2026-12-21. Source-only implementation; runtime qualification deferred.

## Composition and boundaries

- **Application units (no VCL/Windows/FireDAC/USB):**
  `RL.PrintAgentConfig.pas`, `RL.PrintAgentLifecycle.pas`,
  `RL.PrintAgentDiagnostics.pas`, `RL.PrintAgentStatus.pas`,
  `RL.PrintAgentPorts.pas`, `RL.PrintAgentQueueContract.pas`,
  `RL.PrintAgentRuntime.pas`, plus existing P05-C
  `RL.PrintBackend.pas`/`RL.PrintRecovery.pas`.
- **Infrastructure:** `RL.FireDACPrintAgentQueue.pas` (verified FireDAC session
  factory, 009/012 procedure mapping), `RL.PrintAgentConfigFile.pas`
  (ACL-restricted local INI composition), `RL.WindowsPrintAgentLock.pas`
  (existing machine-wide mutex lease) and `RL.WindowsCredentials.pas`.
- **Production composition:** `src/printagent/RadhePrintAgent.dpr` constructs
  `TPrintAgentRuntime` for `--agent <profile.ini>` with `Backend = nil`, because
  the approved Windows printer backend belongs to P05-E and does not exist yet.
  The production root contains no mock or qualification reference and prints
  explicit `BackendUnavailable`/`ContractGap` outcomes.
- **Test-only composition:** `tests/qualification/RL.AgentTestDoubles.pas` and
  P05-C `RL.MockPrintQueue.pas`/`RL.MockPrinterBackend.pas`/`RL.PrintTestFixtures.pas`.
  These are referenced only by unit tests and never by `src/` or production DPRs.

## Runtime responsibilities

`TPrintAgentRuntime` owns explicit lifecycle state, configuration validation,
host lease acquisition before queue connection open, queue capability/startup
inspection, heartbeat scheduling through the injectable `IPrinterClock`,
callable `RunSingleIteration` (each poll performs heartbeat ownership check,
then exactly one `TPrintAttemptProcessor.ProcessNext` call when processing is
allowed), optional background loop via `StartBackground`, and graceful `Stop`.

`TPrintAttemptProcessor` owns claim/read/preflight/arm/backend/finish order and
uses `IPrintAgentQueueConnection` for short transactions. No database
transaction is held across backend I/O: the connection's claim/read/arm/finish
each open and close their own transaction, and `RunSingleIteration` invokes the
backend only through the P05-C processor. No VCL unit is used anywhere in the
agent path.

`IPrintAgentQueueConnection` extends `IPrintAgentQueuePort` with heartbeat,
diagnostic probe, startup inspection, supported capability set and contract
detail. `IPrintAgentDelay`/`IPrintAgentCancellation` isolate wait/cancellation;
`TEventAgentDelay` uses an OS event wait, not a `Sleep` loop. `TSystemUtcClock`
supplies the production `IPrinterClock`.

## Diagnostics and status

`IPrintAgentDiagnostics`/`TPrintAgentDiagnostics` provide a bounded event ring
with monotonic sequence, safe bounded text and stable kind codes (lifecycle,
startup, shutdown, connectivity, authentication, registration, heartbeat,
queue hold, claim, authorization, submission outcome, recovery required,
configuration error, backend unavailable, contract gap).
`TPrintAgentStatusTracker` maintains a locked `TAgentStatusSnapshot` with
identity/epoch/generation, lifecycle, backend/contract/queue/recovery flags,
heartbeat/transition/submission timestamps, iteration/attempt/outcome counters
and clean-shutdown marker.

## P05-D-R1 update (2026-12-21)

Forward migration 013 and FireDAC adapter completion resolve the protected
agent queue contract gap. `IPrintAgentQueueConnection` now advertises complete
capabilities only after the verified session confirms migration 013 checksum;
`RL_PRINT_CLAIM_V2`/`RL_PRINT_READ_V2` supply complete authoritative identity
and immutable read validation; `RL_PRINT_ATTEMPT_STATE` and
`RL_PRINT_RECOVERY_LIST` provide observation-only restart/uncertain recovery
inspection without fence/proof/customer exposure. Runtime startup consumes
clean/held/recovery/contract-gap inspection outcomes; production `--agent`
still passes nil backend and reports `BackendUnavailable`. See
[P05-D-R1 identity contract](P05D-R1-agent-identity-contract.md) and
[startup recovery](P05D-R1-startup-recovery.md).

Historical pre-remediation architecture note:

## Production disablement and contract gap

The runtime checks for a non-nil backend before host ownership/queue access; a
nil backend transitions to `BACKEND_UNAVAILABLE`, emits `adkBackendUnavailable`,
returns `asoBackendUnavailable`, and never calls backend/claim operations.
The FireDAC query surfaces omit required immutable identity/state outputs; the
adapter supports only the capabilities actually exposed, refuses claims before
mutation with `qekContractGap`, and runtime transitions to `CONTRACT_GAP`
before any claim/backend call. See
[queue adapter mapping](P05D-queue-adapter-mapping.md). No fabricated IDs,
base-table workaround or migration is used.

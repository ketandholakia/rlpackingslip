# P05-D heartbeat, ownership and startup inspection

## Host singleton and identity

- `TPrintAgentRuntime.Start` validates `TAgentConfiguration` first: `RL_AGENT`
  role/database profile, canonical uppercase restore epoch GUID, safe agent and
  host identities, positive generation and printer profile identity/revision,
  bounded poll/idle/heartbeat/reconnect/timeout/diagnostic settings and the
  three-interval heartbeat window rule (`3 * HeartbeatIntervalMs <=
  HeartbeatStaleMs`).
- The existing `IPrintAgentHostLock`/`TWindowsPrintAgentLock` is acquired before
  `IPrintAgentQueueConnectionFactory.Open` and held for the lifetime of the
  active queue session. Busy host returns `asoAlreadyRunning`/`FAULTED` without
  opening the queue. Failed open or any failed start releases the lease and
  connection; stop releases queue connection then host lease in reverse order.
- The verified FireDAC connection factory checks database GUID, active role,
  encrypted/SRP authentication and schema 001-012 before returning the session.
  Generation and restore epoch are passed on every heartbeat/procedure call;
  stale generation/epoch/permission responses fail closed and never cause a
  claim or retry loop.

## Heartbeat ownership

- Startup publishes an initial heartbeat only after capabilities/inspection
  succeed (`RL_PRINT_HEARTBEAT(P_GENERATION, P_EPOCH)`). Heartbeat failure at
  startup maps unavailable to `DISCONNECTED`, contract gap to `CONTRACT_GAP`,
  held to `PAUSED`, and other failures conservatively to `RECOVERY_REQUIRED`.
- `RunSingleIteration` checks injected `IPrinterClock` time against
  `HeartbeatIntervalMs`, publishes via the connection, records
  `LastHeartbeatUtc`, and refuses to claim when the published heartbeat fails
  or the stale window has expired. Clock/time source is injectable for
  deterministic tests; no wall-clock `Sleep` is used.
- Heartbeat is an ownership/liveness signal only. It never grants claim
  authority, never proves physical output and never releases a queue hold.
- A heartbeat failure is not retried inside the same iteration or automatically
  replayed; the worker enters an explicit disconnected/recovery state.

## Startup inspection

`InspectStartup(Generation)` is called before ready registration. The runtime
maps `assContractGap -> CONTRACT_GAP`, `assRecoveryRequired ->
RECOVERY_REQUIRED`, `assQueueHeld -> PAUSED` (after heartbeat while held),
`assUnavailable -> DISCONNECTED`, and `assClean` proceeds to heartbeat/ready.
The real FireDAC adapter reports `assContractGap` because required
capabilities are unavailable (see [queue adapter mapping](P05D-queue-adapter-mapping.md)).
No automatic stale-attempt recovery, generation increment, queue release or
reprint is performed by the agent; supervisor workflows remain in their
existing protected procedures.

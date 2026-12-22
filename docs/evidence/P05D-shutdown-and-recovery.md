# P05-D graceful shutdown and recovery

## Startup recovery gate

`Start` performs configuration validation, backend presence check, host lease
acquisition, verified queue open, capability validation and
`InspectStartup`. If the protected surface reports contract gap, recovery
required, queue hold or unavailability, the runtime enters the corresponding
explicit lifecycle state and releases connection/lease; it never calls claim or
backend. For `RECOVERY_REQUIRED` it records `RecoveryRequired` and
`QUEUE_HOLD`/recovery diagnostics and requires operator/supervisor resolution
before any future restart can become `READY`.

## Attempt outcome handling

- `NO_CANDIDATE`, `SUBMITTED` and pre-arm `FAILED_SAFE` return to `READY` after
  one bounded iteration; accepted spool receipt is never treated as physical
  confirmation.
- `UNKNOWN`, interrupted attempts (`before/after claim`, authorization,
  receipt delivery, persistence) and authorization rejection enter
  `RECOVERY_REQUIRED`; no automatic replay, replacement UUID or queue release
  is attempted. The queue `UNKNOWN` hold remains authoritative.
- Held claim errors enter `PAUSED`; contract gap errors enter `CONTRACT_GAP`;
  unavailable errors enter `DISCONNECTED`; stale generation/epoch/conflict
  claim errors fail closed into `RECOVERY_REQUIRED`.
- `TPrintRecoveryCoordinator` remains the application seam for supervisor
  observation/hold/reconcile/release/cancel; the agent runtime does not call
  supervisor-only procedures.

## Graceful shutdown

`Stop` is idempotent and safe before/after start:

1. Requests `IPrintAgentCancellation`; a running `RunLoop` observes it at the
   next iteration/delay boundary via `IPrintAgentDelay.Wait`.
2. Waits for the worker completion event up to `ShutdownTimeoutMs` and records
   `SHUTDOWN_TIMEOUT` if it does not settle; it never forcibly terminates the
   worker during active backend I/O. It then joins the worker thread.
3. Transitions to `STOPPING`, releases the attempt processor, queue connection
   and host lease in that order, then transitions to `STOPPED` and records
   `CleanShutdown` (false only on shutdown timeout) and a `STOPPED` diagnostic.

`RunSingleIteration` after stop returns `aioStopped`; resources are not reused.
No queue purge, physical cancellation assumption, automatic restart, failover
or service/startup registration is performed.

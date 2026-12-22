# P05-D lifecycle state machine and worker sequence

Source: `src/application/RL.PrintAgentLifecycle.pas`,
`src/application/RL.PrintAgentRuntime.pas`.

## States and gating

States: `STOPPED`, `STARTING`, `INITIALIZING`, `CONNECTING`, `AUTHENTICATING`,
`REGISTERING`, `READY`, `POLLING`, `PROCESSING`, `PAUSED`, `RECOVERY_REQUIRED`,
`BACKEND_UNAVAILABLE`, `CONTRACT_GAP`, `DISCONNECTED`, `STOPPING`, `FAULTED`.

- `CanProcess` is true only in `READY` and `POLLING`.
- `BACKEND_UNAVAILABLE`, `CONTRACT_GAP`, `RECOVERY_REQUIRED`, `PAUSED`,
  `DISCONNECTED`, `FAULTED` and terminal states never permit processing.
- Invalid transitions raise `EPrintAgentLifecycle`; runtime uses explicit
  `TryTransition` and falls back to `FAULTED` if an unexpected transition is
  requested.
- Startup: `STOPPED -> STARTING -> INITIALIZING -> CONNECTING ->
  AUTHENTICATING -> REGISTERING -> READY`. Configuration failure ends in
  `FAULTED`; busy host ends in `FAULTED`; nil backend ends in
  `BACKEND_UNAVAILABLE`; missing/insufficient capabilities or InspectStartup
  contract gap ends in `CONTRACT_GAP`; startup recovery inspection ends in
  `RECOVERY_REQUIRED`; held queue ends in `PAUSED`; connection/heartbeat
  unavailability ends in `DISCONNECTED`.
- Any non-stopped state releases resources through `STOPPING -> STOPPED` on
  graceful stop; `FAULTED` transitions directly to `STOPPED` after resources
  are settled.

## Single-iteration worker

`TPrintAgentRuntime.RunSingleIteration` is public and deterministic for tests.
Each iteration:

1. Returns immediately with an explicit outcome when stopped/not processing
   (`BACKEND_UNAVAILABLE`, `CONTRACT_GAP`, `RECOVERY_REQUIRED`, `PAUSED`,
   `DISCONNECTED`/`STOPPED`).
2. Transitions `READY -> POLLING`, publishes a heartbeat when the injected
   clock reaches `HeartbeatIntervalMs`, and fails the iteration without claim
   if heartbeat confirmation fails or the stale window is exceeded.
3. Transitions `POLLING -> PROCESSING` and calls
   `TPrintAttemptProcessor.ProcessNext(Generation, Epoch)` exactly once.
4. Maps attempt outcome: `NO_CANDIDATE`/`SUBMITTED`/`FAILED_SAFE` return to
   `READY`; `UNKNOWN`/interrupted/authorization rejection enter
   `RECOVERY_REQUIRED`; held claim enters `PAUSED`; contract gap enters
   `CONTRACT_GAP`; unavailable enters `DISCONNECTED`.
5. Updates status counters/diagnostic events and never automatically replays a
   claimed/authorized/unknown attempt.

`RunLoop` repeats `RunSingleIteration` with delays bounded by
`IdlePollMs`/`PollIntervalMs` and no longer than `HeartbeatIntervalMs`, using
the injectable `IPrintAgentDelay`; it exits on cancellation or any non-running
outcome requiring recovery/disablement. `StartBackground` runs `RunLoop` on an
anonymous worker thread and `Stop` joins it after cancellation; no VCL call is
made from the worker.

# P05-D-R1 startup recovery integration

Date: 2026-12-21. Source:
`src/infrastructure/RL.FireDACPrintAgentQueue.pas`,
`src/application/RL.PrintAgentRuntime.pas`,
`src/application/RL.PrintAgentPorts.pas`.

## Runtime startup sequence

1. Validate agent configuration (`RL_AGENT`, canonical epoch, identities,
   generation, printer profile, bounds, heartbeat window).
2. Check backend availability before host ownership or DB access. Production
   `--agent` passes nil backend and returns explicit `BackendUnavailable` with
   no queue claim.
3. Acquire host lease, open verified FireDAC session (database GUID, role,
   encrypted SRP/auth, schema 001-013 and migration 013 checksum verified;
   older schema fails closed with `MIGRATION_013_REQUIRED` -> `CONTRACT_GAP`),
   check full required capabilities.
4. Call `InspectStartup(Generation)`: adapter runs read-only
   `SELECT * FROM RL_PRINT_RECOVERY_LIST(P_GENERATION, P_EPOCH, 0, 100)` in a
   rollback-only transaction and classifies:
   - any `ATTEMPT` row (`CLAIMED_UNARMED`, `ARMED_INFLIGHT`,
     `UNRESOLVED`, current/historical ownership) -> `RECOVERY_REQUIRED` with
     bounded review detail;
   - only `QUEUE_HOLD` row -> `QUEUE_HELD` -> runtime publishes heartbeat while
     held and enters `PAUSED`;
   - no rows -> `CLEAN`; runtime publishes initial heartbeat and enters `READY`;
   - contract/evaluation failure/unavailable -> explicit contract-gap or
     disconnected outcome, never claim.
5. Startup recovery rows are never replayed, reclaimed, submitted or finalized
   by the agent. The attempt remains `SUBMITTING`/`UNKNOWN`; supervisor workflows
   (`RL_PRINT_RECOVER`, `RL_PRINT_RECONCILE`, `RL_PRINT_RELEASE`) remain
   supervisor-role-only and are not called by the agent.

## Stale heartbeat / restart behavior

After a crash with a claimed unarmed attempt and stale heartbeat, the agent can
observe state via `RL_PRINT_ATTEMPT_STATE` (which deliberately does not require
fresh heartbeat) and sees the row via `RL_PRINT_RECOVERY_LIST`, without being
able to replay or reclaim it. A normal heartbeat fails closed until the queue is
controlled through recovery; runtime enters `RECOVERY_REQUIRED` and stops
claiming. In native qualification, stale claimed-unarmed recovery was isolated
to `UNKNOWN`, held queue blocked release until supervisor reconciliation, and
then recovered/hold released with history preserved. Armed attempts similarly
require supervisor review; supervisor reconciliation removed resolved `UNKNOWN`
rows from the recovery catalog.

## Graceful shutdown

`Stop` requests cooperative cancellation, waits for worker settlement within
the configured shutdown timeout without forced termination, frees processor/
queue connection/host lease in order, transitions `STOPPING -> STOPPED`, records
clean shutdown and emits `STOPPED` diagnostic. No automatic restart/recovery
replay or P05-E backend is activated.

# ADR-026: Agent reconnect and queue-hold recovery

- Date: 2026-12-23
- Status: Proposed; implemented on the P05-RT4 branch, awaiting operator review
- Extends: ADR-020 (agent lifecycle), ADR-021 (protected agent queue contract)

## Context

The background worker ended permanently when the database was lost, and never
noticed that a queue hold had been released. The configured reconnect delays
were unused. Failure-recovery matrix row 2 already required the agent to
"reconnect and verify identity/epoch and gate before reentering the claim loop".

Firebird reports a held gate to `RL_NEXT_ATTEMPT` as `RL_ACCESS_DENIED`, which
the adapter maps to `qekConflict`. A hold placed while the agent was running
was therefore treated as a recovery condition instead of a pause.

## Decision

1. `alsDisconnected` is retryable. Each retry opens a fresh verified connection
   and repeats the whole startup sequence: capabilities, recovery list, gate and
   heartbeat. Delays double from `ReconnectInitialMs` to `ReconnectMaxMs` and
   reset after a successful session. Waits remain cancellable.
2. The worker keeps host ownership while it retries. If startup released it,
   ownership is reacquired before any queue access.
3. A paused agent keeps heartbeating and re-reads the queue state. It resumes
   only when the recovery list is clean and the hold is gone.
4. A conflict before an attempt is selected causes a queue inspection. A hold
   pauses the agent. Otherwise up to five consecutive conflicts are tolerated;
   the next one stops the worker for review.
5. A conflict after an attempt was selected still requires review unless the
   inspection confirms a hold.
6. `alsRecoveryRequired`, `alsContractGap` and `alsFaulted` never recover
   automatically. No attempt is replayed: one left in flight by a lost session
   appears in the recovery list and stops the worker.
7. `alsPaused` may move to `alsRecoveryRequired`.
8. FireDAC does not report a commit lost with the server, so every repository
   commits through `CommitAndVerify`, which checks the session afterwards. A dead
   session is an unknown commit. The agent queue adapter then refuses further
   work; the other repositories already discard the session.
9. An unknown heartbeat commit is an outage. An unknown claim, arm or result
   commit is never treated as saved, and an unconfirmed arm never reaches the
   printer.

## Consequences

- Short outages and released holds no longer need an agent restart.
- Permanent connection faults, such as a wrong database identity, look like an
  outage and are retried at the maximum delay. They never reach a claim.
- No schema, printer-backend or production-policy change. The shipped agent
  still has no backend and does not start the worker.

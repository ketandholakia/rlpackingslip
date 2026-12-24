# ADR-020: Background agent lifecycle and protected queue contract fail-closed boundary

- Date: 2026-12-21
- Status: Accepted source architecture (P05-D); runtime qualification deferred;
  full protected queue processing blocked by contract gap

## Context

P05-C defined hardware-neutral backend/recovery contracts and test doubles.
P05-D implements the background print agent lifecycle, heartbeat ownership,
cancellable worker, startup inspection, graceful shutdown, diagnostics/status
and a real FireDAC adapter over existing 009/012 role-permitted procedures.
Review of those procedures showed that the agent role cannot obtain the
immutable job/dispatch/copy/revision identity fields required by the P05-C
attempt contract, cannot read arbitrary attempt state, and has no direct stale
in-flight inspection projection. P05-D is source-only; no new migration or
schema change is authorized, and the P05-E Windows printer backend does not
exist yet.

## Decision

1. `TPrintAgentRuntime` owns explicit lifecycle transitions, configuration
   validation, host lease acquisition before queue open, capability/startup
   inspection, injectable clock heartbeat scheduling, single-iteration
   processing (`RunSingleIteration`) and cooperative background shutdown.
   Production composition passes a nil backend and therefore reports explicit
   `BackendUnavailable` without claiming or calling a backend.
2. `IPrintAgentQueueConnection` advertises required capabilities. The FireDAC
   adapter implements real 009/012 procedure mappings for the supported
   operations, but reports missing capabilities and refuses `Claim` with
   `qekContractGap` **before** calling `RL_PRINT_CLAIM`, avoiding orphan
   `SUBMITTING` rows and fabricated identities. No base-table grants, migration
   patches or mock production backend are introduced.
3. The backend/recovery ports remain in `src/application/` independent of VCL,
   Windows, FireDAC and mocks; deterministic test doubles remain under
   `tests/qualification/`.
4. Startup held/recovery/contract-gap states fail closed; heartbeat failure is
   not retried in-iteration; shutdown settles active work cooperatively and
   releases queue connection then host lease; no automatic replay/failover.

## Consequences

The lifecycle, worker, heartbeat, diagnostics/status and test seams are usable
for deterministic qualification and future composition. Full production queue
processing remains blocked pending (a) a separately approved protected contract
or migration exposing the missing immutable identity/state/in-flight data and
(b) separately authorized P05-E Windows backend plus Delphi/FireDAC/runtime
qualification. Status remains **P05-D BLOCKED — protected agent queue identity
contract gap**; no timeout/replay workaround is permitted.

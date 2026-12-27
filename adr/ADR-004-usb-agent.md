# ADR-004: Designated USB print agent
Status: Superseded in part by ADR-031 (supervised direct-network test printing); the production USB-only decision below remains in force.

## Context
User requires Delphi 12, multi-user LAN and packing-slip printing only via USB TSC.

## Decision
One authorized agent with queue claim/fence; Windows driver primary, TSPL optional.

Phase 1 source uses a machine-wide Windows mutex held for the lifetime of the verified queue connection. Database procedures still check the named `RL_AGENT` principal, designated agent and approved generation on every heartbeat or claim. The source-only agent offers a bounded heartbeat run and a rollback-only probe of the fenced claim. Durable claim-to-submission processing remains in the print phase.

## Consequences
LAN clients enqueue without USB access. Offline agent delays jobs; no automatic failover.

## Verification
Relevant specification and phase exit tests must pass; any deviation requires superseding ADR.

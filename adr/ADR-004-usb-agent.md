# ADR-004: Designated USB print agent
Status: Proposed — approve P00

## Context
User requires Delphi 12, multi-user LAN and packing-slip printing only via USB TSC.

## Decision
One authorized agent with queue claim/fence; Windows driver primary, TSPL optional.

## Consequences
LAN clients enqueue without USB access. Offline agent delays jobs; no automatic failover.

## Verification
Relevant specification and phase exit tests must pass; any deviation requires superseding ADR.

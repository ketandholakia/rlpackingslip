# ADR-008: Central backup and recoverable restore
Status: Proposed — approve P00

## Context
User requires Delphi 12, multi-user LAN and packing-slip printing only via USB TSC.

## Decision
Native backup, maintenance, restore new DB and hold queue for review.

## Consequences
Avoids unsafe copying and stale job replay; requires planned downtime.

## Verification
Relevant specification and phase exit tests must pass; any deviation requires superseding ADR.

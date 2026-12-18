# ADR-006: Print ambiguity and idempotency
Status: Proposed — approve P00

## Context
User requires Delphi 12, multi-user LAN and packing-slip printing only via USB TSC.

## Decision
Durable request UUID, commit before submit; unknown never replayed automatically.

## Consequences
No exactly-once physical guarantee; manual resolution needed.

## Verification
Relevant specification and phase exit tests must pass; any deviation requires superseding ADR.

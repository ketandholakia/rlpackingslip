# ADR-007: Bounded import staging
Status: Proposed — approve P00

## Context
User requires Delphi 12, multi-user LAN and packing-slip printing only via USB TSC.

## Decision
XLSX/CSV import staging with row provenance, operator resolution and transactional commit.

## Consequences
Preserves duplicate/missing labels; no Excel/BarTender dependency.

## Verification
Relevant specification and phase exit tests must pass; any deviation requires superseding ADR.

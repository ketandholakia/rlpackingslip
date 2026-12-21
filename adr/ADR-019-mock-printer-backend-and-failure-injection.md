# ADR-019: Deterministic mock printer and failure-injection seams

- Date: 2026-12-21
- Status: Accepted source contract (P05-C), runtime qualification deferred

## Context

P05 requires hardware-independent qualification of print processing, capability
and failure classification, recovery and duplicate prevention before Windows
printer/USB qualification. Existing agent skeleton has only heartbeat/probe-claim,
and P05-B request services cover client enqueue/recovery.

## Decision

1. Application ports `IPrinterBackend`, `IPrinterClock`,
   `IPrintFailureInjector`, `IPrintSynchronizationBarrier`, `IPrintAgentQueuePort`
   and `IPrintQueueSupervisorPort` define hardware-neutral contracts. Production
   units do not reference Windows/VCL/FireDAC/USB or any mock implementation.
2. Deterministic mock clock, failure injector, explicit event barrier, mock
   printer backend, test queue-port double and synthetic fixtures live only under
   `tests/qualification/`. Static validation rejects mock references under `src/`
   and in production DPRs.
3. 13 named failure points cover claim/authorization/transmission/receipt/
   persistence boundaries. Barriers are explicit named waits; tests do not use
   timing Sleep loops.
4. Print attempt processing preserves 009/012 state semantics: pre-arm proof/
   capability rejection may FAILED_SAFE; at/after ARM failure is conservatively
   UNKNOWN/SUBMITTING until readback/reconciliation; accepted spool is SUBMITTED
   only, physical observation stays separate; no automatic replay or new UUID.
5. No production queue, migration or composition root is changed; P05-D/P05-E
   adapters will implement these contracts behind verified sessions.

## Consequences

Source and isolated native tests can qualify failure/recovery logic without
hardware, while real-world durability/LAN/Windows/physical acceptance remains
explicitly deferred. A post-ARM backend rejection cannot be recorded FAILED_SAFE
under 009 because document tags are forbidden with FAILED_SAFE; it maps
conservatively to UNKNOWN.

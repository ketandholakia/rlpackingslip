# ADR-014 Phase 5 queue lifecycle and host mode

Status: Accepted by operator authorization on 2026-12-20. P05-A source only.

ADR-004, ADR-006, ADR-008 and ADR-009 already establish a designated agent, a primary Windows backend, ambiguity handling, restore holds and least privilege. This decision clarifies choices those ADRs leave open.

Use a separate Win64 interactive background agent on the designated local USB host with automatic startup after Windows login, a cross-session mutex and database assignment/fencing. Approve a service only if a logged-off operation requirement and vendor-driver qualification justify it. Use one immutable proof per logical copy and one Windows document per copy. TSPL is deferred. Default to one copy and require explicit confirmation for additional copies. Supervisors alone authorize linked reprints and uncertain recovery. Production issue stays disabled.

Reuse present queue tables and procedures. Serialize overlapping first-print requests, enforce request UUID/fingerprint idempotency and persist submission authorization/correlation under the active fence before external I/O. Distinguish batch progress and terminal attempt outcomes from operator physical observations. Recovery uses exact receipt readback, holds uncertain work, fences stale ownership and permits only new individually approved linked reprints. Restore requires an external approval epoch and a held database before access. Release is explicit and audited. [State machine](../docs/evidence/P05-queue-state-machine.md)

Qualification depends on approved migration 009 rehearsal and T05 automation, disposable Firebird, real LAN/Windows validation and separately authorized physical evidence. [T05 matrix](../docs/evidence/P05-test-matrix.md)

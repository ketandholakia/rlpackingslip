# P05-C risk register

Date: 2026-12-21. Branch: `codex/phase-05c-mock-printer-recovery`.

| ID | Risk / evidence | Required handling |
|---|---|---|
| C-RISK-01 | Mock backend/queue double could diverge from real 009/012/Windows behavior. | Deterministic double mirrors protected state/error semantics; native 28 outcomes cover queue invariants; future P05-D adapter must pass real FireDAC/Windows qualification. |
| C-RISK-02 | Mock/fault units could reach production accidentally. | Located only in tests/qualification; static validator rejects references under src and production DPRs; no production factory wires mock. |
| C-RISK-03 | Post-ARM pre-acceptance rejection cannot use FAILED_SAFE with 009 document tag. | Preflight capability/proof checks occur before ARM; post-ARM rejection conservatively UNKNOWN/hold. Documented contract constraint. |
| C-RISK-04 | Failure injection could hide lost external acceptance or duplicate call. | External acceptance count tracked independently; post-acceptance faults map UNKNOWN; recovery/replace tests check exact counts and prior linkage; no auto replay. |
| C-RISK-05 | Barrier/clock tests could become timing-dependent. | Injectable deterministic clock and explicit event barrier; source validation forbids Sleep in new tests/qualification; timeout only as deadlock safety. |
| C-RISK-06 | All 77 new Delphi tests and 356 total methods remain unexecuted; no compiler verification. | Runtime qualification deferred; do not claim PASS for Delphi; extension of approved checklist required. |
| C-RISK-07 | Windows spooler restart/disconnect, LAN, physical output and exactly-once printing not established. | Mock/native evidence explicitly limited; separate Windows/LAN/physical approval required. |
| C-RISK-08 | Batch scenario D after box 8 preserves UNKNOWN/hold and pending work; operator reconciliation/release path needs real UX in P05-E. | Current source covers queue/API behavior; Print Center UI deliberately not implemented. |

# P05-D deferred runtime qualification register

## P05-F update (2026-12-22)

P05-F Print Center source (VCL form + controllers/preview/queue/recovery) is
complete but unexecuted. Current inventory is **684 authored Delphi methods
(627 unit/57 integration), zero executed**, preserving prior 589. Production
Print Center uses disabled default policy and no approved binding; visual/DPI,
real FireDAC/protected-reader behavior, queue-list contract gap, runtime
threading and hardware/LAN/physical qualification remain deferred. See
`P05F-deferred-runtime-register.md` and `P05F-ui-test-matrix.md`.

## P05-E update (2026-12-22)

P05-E Windows printer backend source is complete but unqualified. Production
submission remains disabled (`BackendUnavailable` with nil backend; unqualified
backend gate reports `QualificationRequired`). Current authored inventory is
**589 Delphi methods (532 unit/57 integration), zero executed**, including 109
new P05-E methods preserving prior 480. Real Windows enumeration/OpenPrinter/DC/
DEVMODE/GDI/spool/cancel behavior, TSC TTP-384MT model/300 DPI/stock/driver,
physical fiducials/labels, LAN/restore, VCL Print Center and TSPL remain
deferred. See `P05E-deferred-runtime-register.md` and
`P05E-hardware-qualification-plan.md`.

## P05-D-R1 update (2026-12-21)

- Protected agent queue identity/state/recovery contract gap: **REMEDIATED in
  source by migration 013** and isolated native Firebird qualification passed
  (76 new013 +9 separate regression outcomes). Legacy compatible signatures
  retained; new adapter requires 013 checksum and fails closed otherwise.
- Delphi 12 Win64 clean Debug/Release builds and DUnitX discovery/execution
  remain deferred/unexecuted: **480 authored methods (423 unit/57 integration)**,
  zero executed (32 new R1 methods preserve prior 448).
- Actual FireDAC adapter runtime (parameters/BLOBs/metadata/recovery-list query/
  error mapping/commit loss), Windows mutex/worker/event lifetime, P05-E
  Windows backend, real LAN/restore rehearsal, VCL Print Center and physical
  printer/fiducial/output qualification remain deferred/outside P05-D-R1.
- Production submission remains disabled (`BackendUnavailable` with nil
  backend).

Historical P05-D pre-remediation register preserved below:

Date: 2026-12-21. Source-only P05-D. No compiler, DUnitX, FireDAC runtime,
shared/production Firebird, physical spooler/Printer/USB, LAN, service/startup
registration or P05-E work was executed.

| Qualification item | Status / required handling |
|---|---|
| Protected agent queue identity/state contract gap | **BLOCKED** pending operator decision/separately approved protected contract change. Existing 009/012 agent-role surface lacks JOB_ID/DISPATCH_ID/COPY_NUMBER/DISPATCH_REVISION, AttemptState-by-ID and stale in-flight inspection; adapter refuses Claim before mutation with `qekContractGap` and advertises missing capabilities. Do not invent IDs, grant base tables or patch migrations in P05-D. |
| Production printer backend | **BLOCKED / NOT PRESENT**; P05-E Windows backend is not implemented. Production `--agent` path passes nil backend and must report explicit `BackendUnavailable`; no mock is linked. |
| Delphi 12 Win64 clean Debug/Release build and DUnitX discovery/execution | Toolchain discovery/compiler/DUnitX execution remain paused/deferred. **448 authored methods (391 unit/57 integration) unexecuted**; including 92 new P05-D methods. |
| Actual FireDAC adapter runtime | Not executed: `TFDStoredProc` parameter/BLOB output/metadata, READ COMMITTED NOWAIT behavior, numeric error mapping, commit-loss handling and real 009-012 procedure outcomes require approved runtime qualification. |
| Host mutex / Windows credentials | Existing machine-wide mutex source preserved; cross-session ACL behavior, ownership-thread release, credential provider principal change and failure behavior remain unexecuted. |
| Background worker/event/thread lifetime | `StartBackground`/`Start`/`Stop` cancellation, `TEvent` wait behavior, shutdown timeout/join behavior, object lifetime/reference counting and destructor/stop ordering remain uncompiled/unexecuted. |
| Startup recovery inspection | Deterministic tests cover injected clean/held/recovery/contract-gap outcomes; real protected stale-SUBMITTING inspection is not exposed by 009/012 and remains a contract gap. |
| Real Windows printer/spooler/USB and physical proof | Separately approved hardware qualification only; no physical output, fiducial, media/driver/spooler restart or exactly-once claim. |
| Real LAN interruption, restore rehearsal and VCL Print Center | Remain deferred/out of P05-D; P05-E UI and deployment/service registration are not authorized. |

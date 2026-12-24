# Phase 5 implementation plan

All work below is proposed. The implementation gate requires separate operator approval.

| Stage | Proposed source and reuse | Acceptance before proceeding |
|---|---|---|
| 1. Contract and protected queue | Extend `RL.PrintAgent` queue contract for committed claim and fence-bound operations, add application `RL.PrintQueue` command/query orchestration, and add a client-side FireDAC adapter. Reuse existing tables, role procedures and queue gate. | Review proposed migration 009, versioned fingerprints, duplicate prevention, lock order, restore fence and authorization. Fresh/upgrade and negative tests on disposable Firebird. |
| 2. Agent with mock backend | Extend `RadhePrintAgent.dpr` runtime and `RL.FireDACPrintAgentQueue` beside its diagnostic path. Reuse host mutex, verified connection and Windows credentials. Add injected `RL.PrintBackend` contracts and a small protected recovery journal adapter. **P05-C status (2026-12-21):** hardware-neutral backend/clock/failure/barrier/recovery contracts and test-only mock backend/queue/fixtures authored (77 new methods, 356 total). **P05-D source status (2026-12-21):** explicit lifecycle/config/status/diagnostics, host-lock ownership, cancellable worker/heartbeat/single-iteration/default-off production composition and FireDAC adapter mapping authored (92 new unit methods, 448 total); **BLOCKED** because existing 009-012 role-permitted procedures lack required agent identity/state/in-flight outputs and P05-E Windows backend is absent; production reports `BackendUnavailable` and adapter refuses Claim with `qekContractGap` before mutation. | P05-C mock/native contract evidence preserved; P05-D deterministic unit source unexecuted; real Windows/LAN/physical and full protected contract qualification remain pending/separately approved. |
| 3. Windows driver adapter | Add `RL.WindowsPrintBackend` and capability discovery through existing Windows APIs. Reuse `RL.SlipBitmap` validation and immutable issued snapshot contracts. Read profile approval and retained capability evidence. | Qualification-only capability tests on the selected host, blocked incorrect media and proof/profile mismatch. Physical stage requires separate operator authorization. |
| 4. Print Center and recovery UX | Add a VCL form/controller backed by only application command/query ports, with bounded read calls and existing issued preview. Host app supplies health and bounded queue summaries; spool handles remain in agent. | Role tests, keyboard/DPI, review and commit receipt UX, partial progress and recovery audit with mock backend. |
| 5. Deployment rehearsal and physical gate | Rehearse restricted interactive startup, shutdown/restart, two-client LAN, server restore holds and operator workflow. Run approved physical tests under T05 on the selected host and printer. | Exact size/fiducials and original artwork/asset comparison, distinct three-label sequence, link of spool evidence and separately observed output, safe interruption, verified recovery evidence. Later publication and production issue still require their own approval. |

Use Delphi 12 Athens Win64, VCL, FireDAC, the already accepted isolated official x64 client, Windows GDI/spool APIs, native Windows task/credential facilities and DUnitX. No new third-party dependency or service is proposed for the primary path.

**P05-F source status (2026-12-22):** Print Center VCL UI, application
controllers/models, selection/copy/confirmation workflow, immutable preview
integration, queue monitor contract-gap presentation, supervisor recovery/
reprint UI, authorization-dependent controls and production-disabled gates are
authored. Existing P05-B services are reused, with only existing protected
`RL_PRINT_OBSERVE` observation and recovery-journal resolution mapped.
95 new authored tests bring inventory to **684 (627 unit/57 integration), zero
executed**; production composition uses default disabled policy and no
approved binding, so confirmation/submission remains disabled with explicit
reason. Visual/DPI/runtime/DB and hardware qualification remain deferred. See
`P05F-exit-review.md`.

**P05-E source status (2026-12-22):** Windows driver/GDI printer backend source
is authored behind injectable Windows API ports: profile/qualification model,
queue/port/driver/capability discovery, private per-job DEVMODE validation,
physical geometry/ink clip planning, explicit document state machine, failure
classification, read-only spool observation, best-effort verified cancellation
and exception-safe resource ownership. A qualification-only fake API and 109
new authored tests bring inventory to **589 (532 unit/57 integration), zero
executed**; production remains `BackendUnavailable`/`QualificationRequired`
with no automatic activation, real printer/spooler calls, physical print or
service registration. TSPL, VCL Print Center and hardware/runtime qualification
remain deferred. See `P05E-exit-review.md`.

**P05-D-R1 source status (2026-12-21):** forward migration 013 implements
protected agent queue identity/read/state/recovery contract; FireDAC adapter
completion and startup recovery integration authored and isolated native
qualification passed (76 new013 +9 separate regression outcomes). Legacy
procedures/001-012 preserved. Delphi/FireDAC runtime and P05-E Windows backend
remain pending; production submission disabled.

## Proposed schema delta

Reserve migration **009** for missing protected queue operations and metadata. Freeze its file and digest at implementation review; keep 001–008 immutable. Reuse the job, item, attempt, observation, agent, fence and gate tables. Candidate changes are a versioned request digest and purpose on jobs, protected per-attempt pre-I/O authorization fields with persisted document tag, trusted approval/capability binding keyed to stock/profile revision, guarded deployment epoch and maintenance holds, durable decision metadata using existing observation/audit rows, and only measured pagination indexes needed by queries. Prefer extending existing relations or using a single append-only qualification record if the current `PRINTER_PROFILE` lifecycle cannot represent an immutable approval. Preserve the existing issue profile JSON schema for historical proofs. Review detection of live configuration drift and a capability/driver fingerprint kept outside that strict encoding.

Add protected enqueue, lookup, scoped summaries, cancel remaining, exact receipt lookup, arm, controlled stale resolution, observations, selective reprint and audited release. Avoid parallel claim implementations. Preserve or extend existing next/claim/read/finish procedure contracts; revise their internals where hardened predicates and permissions require it. Revoke obsolete permissive execution paths before enabling the replacement in disposable rehearsal. Preserve older T01/T03 acceptance fixtures using an explicit manifest prefix or migration-aware setup approved at implementation review. Existing jobs with unverified fingerprints, approvals or provenance are held on upgrade for reconciliation. No synthetic backfill is treated as a qualified approval.

Require owner-approved backup, verified restore to an isolated alias, dry-run 008-to-009 on its copy and fresh through 009 in a second target. Seed legacy queue states and immutable proofs; verify after upgrade that IDs, bytes, hashes, decisions and audit history persist. Test rollback before commit and readback on unknown commit. Recovery restores the verified 008 backup to a new alias under maintenance and an external hold/epoch gate. Record migration ID, manifest hash, schema metadata and native grants, exact commands and report paths. [Existing migration recovery workflow](../../database/README.md)

## Print Center interaction and ports

- Open pending/active/recent history in paged views. Show job copy totals and each PREPARED, SUBMITTING, SUBMITTED, FAILED_SAFE, UNKNOWN and CANCELLED count. Show confirmed physical and damaged counts as observations. Surface whole-queue hold, heartbeat age, authorized host, printer availability and profile mismatch separately.
- From a saved issued dispatch, select one box, checked boxes, range within a distinct item, all boxes of an item, or the complete dispatch. Show item identities, exact expanded copy count, stock revision, first/last frozen previews and prior print facts. Select approved profile only where the exact frozen proof is compatible.
- Require deliberate confirmation containing printer, scope, proof identity and copy count. Persist one UUID with confirmation and display the matching durable receipt after refresh/reconnect. Duplicate warning shows prior job/attempt evidence; the protected server can still reject a race after confirmation.
- Operators view attempts and may record permitted physical observations. A supervisor can cancel remaining prepared copies, place/release holds, inspect immutable evidence, resolve individual unknown copies and approve a new linked request with reason and expected prior state. Display partial completion and never merge fractional progress into a physical success claim.
- Presentation depends on proposed read-only queue query and enqueue/recovery command services. Use background FireDAC sessions and read-only spool status published by the agent. No database statements or printer I/O in VCL event handlers.

See [architecture](P05-print-agent-architecture.md), [state machine](P05-queue-state-machine.md), [backend contracts](P05-printer-backend-plan.md) and [T05 matrix](P05-test-matrix.md).


## P05-F-R1 protected Print Center readers mapping (2026-12-22)

P05-F-R1 adds forward migration 014 (`RL_SEARCH_DISPATCHES_V2`,
`RL_READ_ISSUED_CATALOG_V2`, `RL_PRINT_QUEUE_LIST_V1`,
`RL_PRINT_JOB_ATTEMPTS_V1`, `RL_LIST_PRINT_BINDINGS_V1`,
`RL_READ_PRINT_BINDING_V2`) preserving 001-013. Application/controller/VCL and
FireDAC integration add server-side dispatch-number search, historical product
snapshot display, protected queue headers/aggregates/attempt reasons with
filters/keyset pagination, explicit approved binding selection/revalidation and
separate physical observation display. **48 new authored unit methods** raise
inventory to **732 authored (675 unit/57 integration), zero executed**,
preserving 684 prior methods. Isolated Firebird 5.0.4 qualification passed 97
new014 + 9 separately counted affected regressions. Production policy remains
disabled; Delphi/VCL/FireDAC runtime, LAN, physical printing, P05-G and P06
remain deferred. See [P05F-R1 exit review](P05F-R1-exit-review.md).

## P05-F-R2 operational status mapping (2026-12-22)

P05-F-R2 adds forward migration 015 `RL_PRINT_OPERATIONAL_STATUS_V1` preserving
001-014: server-time observation, queue hold/recovery/restore, agent
principal/role/active/generation/heartbeat state, binding/profile approval and
explicit process-only stock/backend/printer unavailable/unknown. Delphi
`RL.PrintOperationalStatus`, `RL.PrintReadiness`, `RL.PrintStatusController`
and `RL.FireDACPrintOperationalStatus` integrate through the existing worker/
timer pattern into `RL.PrintCenterForm` with compact text status, manual
refresh, bounded backoff auto-refresh, expandable safe diagnostics, stale/
recovery indicators, keyboard/DPI/theme preservation and no VCL-thread DB work.
**48 new authored unit methods** raise inventory to **780 authored (723 unit/57
integration), zero executed**, preserving 732 prior methods. Isolated Firebird
5.0.4 qualification passed 45 new015 + 9 separately counted regressions.
Production policy remains disabled; authoritative submission procedures are
unchanged; Delphi/VCL/FireDAC runtime, LAN, physical printing, P05-G and P06
remain deferred. See [P05F-R2 exit review](P05F-R2-exit-review.md).


## P05-F-R3 consolidated source audit remediation (2026-12-22)

P05-F-R3 is a source-only hardening pass over P05-F/R1/R2 with no new business
features or migrations. It fixes Print Center async worker startup, bounded
agent shutdown timeout handling and thread-safe diagnostics, prepared
replacement binding/queue-hold/authorization checks, queue controller refresh
authorization and token invalidation, FireDAC parameter-name and read-only
session mappings, and worker joins before VCL/startup teardown. **8 new authored
unit methods** raise inventory to **788 authored (731 unit/57 integration), zero
executed**, preserving all 780 prior methods. No Delphi compiler/DUnitX/runtime,
LAN, printer or production activation occurred; production policy remains
disabled. See [P05F-R3 exit review](P05F-R3-exit-review.md).

## P05-F-R3B final stabilization review and runtime handover (2026-12-22)

R3B preserved all R3 work and migrations 001-015, audited every production
worker/WaitFor path, verified agent timeout ownership, compiled a complete
FireDAC contract matrix across 44 mapped procedures, reviewed prepared-request
authorization/idempotency failure paths, added FoundationForm close-query
protection plus deterministic prepared-handle invalidation, and added two
regression methods (**790 authored = 733 unit/57 integration, zero executed**).
Eight isolated validator negative controls and eight synthetic runtime-package
orchestration checks passed without compiler/database/printer execution.
`tools/qualify_p05f_r3b_runtime.py` and
[P05F-R3B runtime handover](P05F-R3B-runtime-handover.md) prepare explicit
verified-BDS Win64 clean builds for all 10 DPR targets, unit/integration
runners, logic checks, disposable scenario safeguards, VCL checklist and
cleanup. Delphi/VCL/FireDAC/LAN/physical qualification remains deferred by
authorization; production remains disabled. See
[P05F-R3B exit review](P05F-R3B-exit-review.md).

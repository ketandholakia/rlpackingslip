# P05-B deferred runtime register

## P05-E update (2026-12-22)

P05-E Windows printer backend source is complete and unexecuted: current authored
inventory is **589 Delphi methods (532 unit/57 integration), zero executed**
(109 new P05-E methods preserving prior 480), with production submission
disabled. Actual Windows API/driver/DEVMODE/GDI/spooler/USB/printer behavior,
TSC TTP-384MT 300 DPI/stock/physical proof, Delphi 12 runtime, LAN/restore and
VCL Print Center remain deferred. See `P05E-deferred-runtime-register.md` and
`P05E-hardware-qualification-plan.md`.

# Current P05-D-R1 disposition - 2026-12-21

Protected agent queue contract gap is remediated in source by forward migration
013 and isolated native qualification passed (76 new013 +9 separate regression
outcomes, disposable Firebird 5.0.4, cleanup verified). Active migrations are
001-013; 001-012 bytes preserved. Current Delphi inventory: **480 authored,
zero executed** = prior 448 preserved +32 P05-D-R1 unit methods (423 unit/57
integration). Remaining deferred: Delphi Win64 build/DUnitX/FireDAC adapter
runtime, Windows mutex/worker/event behavior, P05-E Windows backend, LAN,
restore rehearsal, VCL Print Center and approved physical printing. Production
remains disabled. See [P05-D deferred register](P05D-deferred-runtime-register.md) and
[P05D-R1 native qualification](P05D-R1-native-qualification.md).

---

# Historical P05-D disposition - 2026-12-21

Current database contract: migrations 001-012 unchanged; P05-D adds no migration.
P05-D source adds background agent lifecycle/worker/heartbeat/shutdown/status and
a fail-closed FireDAC adapter mapped to real 009/012 procedures, but full queue
processing is **BLOCKED** by missing protected agent identity/state/in-flight
outputs; production `--agent` also reports `BackendUnavailable` because P05-E
Windows backend does not exist. Current Delphi inventory: **448 authored, zero
executed** = prior 356 preserved +92 P05-D unit methods (391 unit /57
integration). Static checks only; no Delphi/FireDAC/native/physical execution.
See [P05D deferred runtime register](P05D-deferred-runtime-register.md) and
[exit review](P05D-exit-review.md).

---

# Preserved P05-C disposition - 2026-12-21

Current database contract: migrations 001-012 unchanged; P05-C adds no migration.
Isolated native P05-C contract verification: 28 PASS outcomes on disposable 001-012
Firebird 5.0.4 databases; prior R2 168 outcomes remain historical accepted evidence.
Current Delphi inventory: **356 authored, zero executed** = prior 279 preserved
(109 earlier +67 P05-A +49 application +25 reader +29 R2 hardening) + 77 new P05-C
methods (27 backend +40 recovery +10 batch); unit 299 / integration 57. Toolchain
discovery and compiler/DUnitX execution remain paused/deferred.

Pending runtime qualification: verified licensed Delphi 12 Win64 clean Debug/Release
builds; 299 unit /57 integration named discovery/execution including all P05-C
mock/failure/barrier/recovery tests; actual TEvent blocking behavior, interface
lifetime/refcount behavior and exception safety; real FireDAC adapter through 012;
real Windows print backend/Capability/DEVMODE/spooler behavior; actual failure
injection against Windows driver calls and database commits; Windows spooler
restart/disconnect; LAN interruption; VCL Print Center P05-E (not authorized);
operator-approved physical printer/fiducial qualification and exact-once limits.
No Delphi/runtime acceptance is implied by P05-C source/native evidence.

---

## Preserved P05B-R2 disposition (historical)

# Current P05B-R2 disposition - 2026-12-21

Current database gate: forward contract through **012** native-qualified on isolated Firebird 5.0.4 (134 existing outcomes re-run + 34 new supersession/migration outcomes = 168 PASS, 0 FAIL, 0 SKIPPED; shared/production unchanged). Current Delphi inventory: **279 authored, zero executed** = previous 250 preserved + 29 new P05B-R2 hardening methods (222 unit / 57 integration); P05-A 67 preserved; P05-B total 103 (49 application + 25 reader + 29 hardening). Toolchain discovery remains paused; no Delphi compiler, DUnitX, FireDAC or physical printer execution is authorized by this source checkpoint.

Pending runtime qualification: verified licensed Delphi 12 Win64 clean Debug/Release builds; 222 unit / 57 integration named discovery/execution including 29 new hardening methods; real FireDAC adapter parameter/nullable/TFDStoredProc/BIGINT/UTF8/commit-loss behavior and numeric error mapping through actual driver; 001-012 Delphi migration fresh/upgrade/staged recovery; Windows journal exclusive-lock/ACL/read-only/disk-full/FlushFileBuffers/MoveFileEx/crash/interruption and multi-process/multi-user behavior plus audit-log durability; service recovery/supervisor evidence workflow exercised against real DB/UI-independent integration (no VCL force-reset); actual supersession/lifecycle concurrency through Delphi services; page boundaries; VCL inspection; real LAN; separately approved physical printer/spooler qualification. No compiler/test execution is authorized by this register.

---

## Preserved P05B-R1 disposition (historical)

# Current P05B-R1 disposition - 2026-12-21

Current database gate: resolved and native-qualified through 011 (134 outcomes). Current Delphi inventory: 250 authored, zero executed; P05-A 67, new application 49, new reader 25, earlier phases 109. Toolchain discovery remains paused until the operator reports an installation change.

Pending: verified licensed Delphi 12 Win64 prerequisites; Debug/Release clean builds of actual repository projects; 193 unit and 57 integration methods discovered/executed with named reports; x64 FireDAC client path/version/encrypted identities; 001-011 actual Delphi migration fresh/008/009/010 upgrades/staged recovery/ownership; real transaction rollback/commit loss and principal checks; file-journal fault/ACL/concurrency checks; immutable proof and protected selection runtime; page boundaries; VCL inspection; real LAN; separately approved physical printing. Use tools/qualify_p05a_r4.py source now; inventory/build/test/integration/combined modes require renewed runtime authorization and verified installation review. Existing resumption prompt's ten-migration/176-test baseline is historical; extend runtime scenarios to 011 and 250 methods. No compiler or test execution is authorized by this register.

---

## Preserved planning checkpoint record (historical)

# P05-B deferred runtime qualification register

No runtime activity is authorized in source-only P05-B. Do not rediscover the toolchain or inspect unrelated repositories. P05-A's 67 tests remain pending; earlier-phase 109 remain separate. There are zero newly authored P05-B tests because B-DB-01 blocks service implementation, and the 49 planned matrix rows are not executable tests.

| Future qualification | Status |
|---|---|
| Approved protected issued product/item/box contract, grants and schema recovery | Not supplied; separate forward proposal only. Any adoption requires affected native/authenticated qualification. |
| New Delphi unit/fixture compilation and RTTI discovery | Not applicable yet: no P05-B source units/fixtures authored |
| Existing 67 and earlier-phase regressions | Deferred, no execution |
| New selection/copy/immutable/Q1/outcome/role/recovery mock suites | 49 planned cases; source authorship blocked |
| Actual FireDAC procedure parameter/type/null/commit/rollback/error and cleanup | Deferred, no adapter authored |
| Server receipt ownership, held empty queue and error-granularity checks | Deferred contract review and affected qualification |
| Uncertain commit/connection-loss/concurrency/restart with same UUID | Deferred actual adapter tests, no native substitution |
| VCL Print Center / agent/backend/spooler/physical / P05-C | Outside this phase |

Only a future explicitly authorized phase may execute qualification after prerequisites are met. An application service must not mark production qualification complete on the strength of authored mock cases or past native passes.

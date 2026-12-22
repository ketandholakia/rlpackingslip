# Phase 5 T05 qualification plan

All cases are planned and unexecuted. Use synthetic issue snapshots and isolated resources until separately approved. Keep actual LAN, Windows driver and physical outcomes as separate evidence.

## P05-F Print Center UI mapping (2026-12-22)

P05-F adds **95 authored unit test methods** across selection/workflow (41),
immutable preview/error/cache/stale handling (19) and queue/recovery/authorization
(35), preserving prior 589 -> **684 authored (627 unit/57 integration), zero
executed**. Presenters/controllers are UI-independent; VCL form is code-created
with DPI/layout/keyboard/async/resource safeguards; production policy/binding
are disabled/unavailable without qualification. Queue-dispatcher/product-code/
binding/heartbeat contract gaps are documented honestly. Visual/DPI/runtime/DB
and hardware qualification remain unexecuted. See [P05F UI test matrix](P05F-ui-test-matrix.md)
and [P05F exit review](P05F-exit-review.md).

## P05-E Windows backend mapping (2026-12-22)

P05-E adds **109 authored unit test methods** across profile (20), platform/
capability/DEVMODE (17), geometry/ink mapping (18), submission/spool/cancellation
(19) and Windows backend failure/cleanup/isolation (35), preserving prior 480 ->
**589 authored (532 unit/57 integration), zero executed**. Qualification fake API
and fixtures are test-only; production remains disabled. Source covers
T05-U03/U04/U05 and T05-L02/H01/H02 preparation, but Delphi runtime, live spooler,
TSC TTP-384MT measurement/physical proof remain unqualified. See
[P05E test matrix](P05E-test-matrix.md),
[hardware qualification plan](P05E-hardware-qualification-plan.md) and
[P05E exit review](P05E-exit-review.md).

## P05-D-R1 remediation mapping (2026-12-21)

P05-D-R1 adds forward migration 013 native qualification (fresh 001-013,
012->013 upgrade/rollback/injected-failure, authenticated grants, identity/read/
state/recovery, cross-agent isolation, pagination, supersession, races and
regression cases) and 32 new unit test-source methods (22 contract +10 startup
runtime) preserving prior 448 -> **480 authored (423 unit/57 integration), zero
executed**. Native outcome evidence is separate from Delphi mock/unit results;
P05-E Windows backend/LAN/physical acceptance remain deferred. See
[P05D-R1 test matrix/evidence](P05D-R1-exit-review.md) and
[P05D-R1 native qualification](P05D-R1-native-qualification.md).

Historical P05-D mapping preserved below:

## P05-D implementation mapping (2026-12-21)

P05-D adds source-only background agent lifecycle/configuration, host ownership,
FireDAC adapter mapping, cancellable worker/heartbeat/startup/shutdown,
diagnostics/status and deterministic qualification doubles/tests. 92 new unit
methods = 448 authored total (391 unit/57 integration), all unexecuted; no new
native script executed. Full queue processing is **BLOCKED** by protected
009-012 agent identity/state/in-flight contract gaps and P05-E Windows backend
absence; production path explicitly reports `BackendUnavailable`, adapter
refuses Claim with `qekContractGap` before mutation. See
[P05D test matrix](P05D-test-matrix.md),
[queue adapter mapping](P05D-queue-adapter-mapping.md) and
[P05D exit review](P05D-exit-review.md). T05-L01/L02, hardware H01/H02, VCL
Print Center P05-E and actual Windows backend remain deferred/unauthorized.

## Preserved P05-C implementation mapping (2026-12-21)

P05-C implements the mock/failure/recovery test source for T05-U01..U05 and
isolated native checks for relevant queue invariants; see
[P05C test matrix](P05C-test-matrix.md) and
[P05C implementation report](P05C-implementation-report.md). 77 new authored
methods (356 total at that checkpoint) remain unexecuted. T05-L01/L02, hardware
H01/H02, VCL Print Center P05-E and P05-D Windows backend remain
deferred/unauthorized.

| ID / requirements | Test class | Setup, action and expected evidence |
|---|---|---|
| T05-U01 / RL-115 | DUnitX mock | Send selected, range, item and complete-dispatch intents with repeated products. Verify deterministic label ordering, distinct item identity, copy ordinals, configured limits, checked multiplication, duplicate IDs rejected and one backend call per claimed copy. |
| T05-U02 / RL-115 | DUnitX mock | Compare same and changed normalized UUID payloads, profile revision changes and prior-attempt linkage. Verify duplicate and unauthorized errors. Evaluate all aggregate state precedence combinations and partial batch counts. |
| T05-U03 / RL-116 | DUnitX mock | Verify frozen bytes/content/proof hash, profile, BMP dimensions/stride/palette and dot geometry. Inject zero, oversized, missing and tampered files, wrong queue, wrong dimensions, off-origin clipping and unsupported rotation. Reject before side effect. |
| T05-U04 / RL-116/117 | DUnitX mock | Inject preflight rejection, after-start error, short write, cancellation/abort and missing receipt. Assert exact classification, failure stage, correlation and external call count. Missing spool observation must not downgrade UNKNOWN. |
| T05-U05 / RL-117 | DUnitX mock | Inject a claimed-but-unacknowledged commit, failed arm, shutdown, timeout, stale callback and lost finish acknowledgement. Verify zero calls on unacknowledged authority, at most one call for the authorized attempt, queue hold, exact readback and immutable terminal evidence. |
| T05-I01 / RL-115 | Disposable Firebird | Rehearse 001–009 fresh and verified 008–009 upgrade. Compare old identities, states, proof hashes and history before/after. Run native role/grant, procedure and constraint checks, commit/rollback and restore of prior version. |
| T05-I02 / RL-115 | Disposable Firebird | Race two attachments on matching UUID, changed input under same UUID, then different UUIDs with overlapping label sets. Fault after enqueue commit. Verify one job and copy set, exact receipt replay and no second initial job, with deterministic reject and audit. |
| T05-I03 / RL-115/117 | Disposable Firebird | Race designated and unauthorized agents and two sessions sharing a test principal. Decode ownership, fence and generation metadata; stale fence/wrong owner/epoch/token cannot read or finish. Prove one in-flight attempt and false negative on no work while gate held. |
| T05-I04 / RL-117 | Disposable Firebird | Race cancellation, claim, arm, profile change, dispatch cancellation and hold with barriers on both sides of each commit. Verify pending copies only, accurate partial completion, preserved terminal history, valid lock order and explicit uncertain outcomes. |
| T05-I05 / RL-115/117 | Disposable Firebird | Attempt forbidden table reads/DML, claims and recovery using each native role, disabled identities and wrong deployment identity. Review active profile trust, unauthorized issue and actor/UTC audit. Validate authorized supervisor decisions and exact linked reprint subset. |
| T05-I06 / RL-117 | Disposable Firebird + process harness | Kill mock agent before claim ack, before/after arm, during external call, after receipt and during finish. Reconnect with a fresh attachment. Verify readback of committed outcome, stale UNKNOWN hold, one call per authorized attempt, old callback denial and old process isolation before release. |
| T05-I07 / RL-117 | Disposable Firebird restore | Restore backup captured with old open gate and historical prepared/submitting rows. Keep alias offline until hold/epoch applied. Verify stale client/agent configuration cannot act, old rows are reviewed, audit retention and no automatic resubmission before or after hold release. |
| T05-L01 / RL-115/117 | Two real LAN clients + designated agent, mock print | Verify allowlist, encrypted FireDAC attachment identity/GUID/auth, duplicate confirmation and strict per-thread sessions. Drop the link before claim and after claim, arm, external mock receipt and finish commit. Record native data and compare call counts to the failure matrix. |
| T05-L02 / RL-116/117 | Approved Windows host, no physical I/O | Exercise dedicated Windows logon startup, cross-session mutex, shutdown, stale heartbeat, spool observation classification with controlled signals, per-job settings validation and unauthorized/unavailable queue. Check VCL scopes, overview, warning, status counts, keyboard focus and DPI. |
| T05-H01 / RL-116 | Manual hardware, separately approved | Record nameplate, serial/firmware, driver/version, port, stock/gap, thermal mode, physical origin, effective DEVMODE and axis resolution. Check approved fiducials against measured hardware with operator-confirmed tolerance, verify full bitmap, compare artwork, then submit three unique serial copies at one page/job and record physical order and counts independently of spool reports. |
| T05-H02 / RL-116/117 | Manual hardware, separately approved | Test wrong media detected before send, unsafe disconnect/reconnect only by approved procedure, out-of-paper/ribbon and controlled spooler restart on a dedicated test queue. Inspect retained/late output, physically confirm actual labels, mark damaged samples and exercise supervisor reprint subset with fresh linkage. Verify original attempt stays immutable. |

Capture toolchain version/path, Windows build, Firebird server/client and alias GUID, machine identities, printer/stock/driver fingerprints, clocks/time zone, fixture hashes, exact commands and options, native error and SQLSTATE, timestamps, reports, commands not executed and independent physical observations. Map cases 1–17 in the [failure matrix](P05-failure-recovery-matrix.md) to test IDs and retain command-level reproduction with each failure. Default CI uses the mock and authorized disposable Firebird. Manual and physical results are required separately for hardware acceptance.

## Failure-to-test traceability

| Failure rows | Test cases |
|---|---|
| 1, 7, 8, 17 | U03, U04, L02, H01 and H02 |
| 2, 3 | U05, I03, I06 and L01 |
| 4, 5, 6 | U04, U05, I06, L01 and H02 for the approved physical subset |
| 9 | U05, I03, L01 and L02 |
| 10, 11 | U01, U02, I02 and L01 |
| 12, 13 | U04, U05, I03, I04, I06 and H02 for the approved cancellation subset |
| 14 | I01, I07 and L01 |
| 15 | U03, I04, L02 and H01 |
| 16 | U03, I01 and I07 |


## P05-F-R1 protected readers test mapping (2026-12-22)

P05-F-R1 adds **48 authored unit test methods** across queue reader/validation/
controller (18), server dispatch search/historical product display (12) and
approved binding discovery/revocation/role/revalidation (18), preserving prior
684 -> **732 authored (675 unit/57 integration), zero Delphi executed**. Isolated
native Firebird 5.0.4 qualification passed **97 new014 outcomes + 9 separately
counted P05-B/P05-D regressions**, including fresh 001-014, genuine 013->014
upgrade/rollback/failure, grants/denials, cross-user isolation, queue
aggregates/observations/replacements/pagination, beyond-first-page dispatch
search, master-rename historical snapshots, revoked/stale bindings and
concurrent insertion visibility. Delphi/VCL/FireDAC and physical acceptance
remain deferred. See [P05F-R1 test matrix](P05F-R1-test-matrix.md) and
[P05F-R1 native qualification](P05F-R1-native-qualification.md).

## P05-F-R2 operational status and readiness test mapping (2026-12-22)

P05-F-R2 adds **48 authored unit test methods**: `TPrintOperationalStatusTests`
(33) covers heartbeat boundary/missing/future/clock/conflict/timeout, queue
open/held/recovery/restore/gate, restore epoch, agent authorization, binding/
profile approval/revocation/staleness/mismatch/change, process-only stock/
backend/printer and production policy; `TPrintStatusControllerTests` (15)
covers permission denied, DB unavailable, sanitized exceptions, cancelled/
changed token stale rejection, failure-after-success stale retention, missing
observed time, authorization/binding invalidation, backoff/reset and busy
rejection. Preserves prior 732 -> **780 authored (723 unit/57 integration),
zero Delphi executed**. Isolated native Firebird 5.0.4 qualification passed
**45 new015 outcomes + 9 separately counted affected regressions**, including
fresh 001-015, genuine 014-to-015 upgrade/rollback/failure, grants/denials,
heartbeat states, queue/restore/recovery transitions, binding states and
read-only/no-secret checks. Delphi/VCL/FireDAC and physical acceptance remain
deferred. See [P05F-R2 test matrix](P05F-R2-test-matrix.md) and
[P05F-R2 native qualification](P05F-R2-native-qualification.md).


## P05-F-R3 consolidated source audit regression mapping (2026-12-22)

P05-F-R3 adds **8 authored unit regression methods** preserving all 780 prior
methods -> **788 authored (731 unit/57 integration), zero Delphi executed**:
`TPrintCenterRemediationTests` (7) covers queue refresh role denial,
queue-authorization token invalidation, prepared replacement binding
revalidation and fail-closed recovery, queue-hold revalidation, authorization
invalidation, binding change rejection and same-authorization submission;
`TPrintAgentRuntimeTests.StopReturnsOnTimeoutAndJoinsAfterRelease` (1) covers
bounded timeout return, lease retention, safe retry join and unclean-shutdown
reporting. Static validation additionally checks exact FireDAC procedure
parameter mappings, read-only request/reader transactions, async worker start
and worker waits on teardown. Delphi/VCL/FireDAC and physical acceptance remain
deferred. See [P05F-R3 test matrix](P05F-R3-test-matrix.md) and
[P05F-R3 exit review](P05F-R3-exit-review.md).

## P05-F-R3B final stabilization regression mapping (2026-12-22)

R3B preserves all 788 R3 methods and adds **2 focused unit regressions = 790
authored (733 unit/57 integration), zero Delphi executed**:
`TPrintCenterRemediationTests.PreparedReplacementInvalidatedAfterSupersededDispatch`
verifies a deterministic post-preparation rejection preserves durable pending,
clears the local prepared handle, requires recovery and never enqueues twice;
`TPrintAgentRuntimeTests.DestructorJoinsTimedOutWorkerAfterRelease` verifies a
timed-out Stop retains lease/resources then destructor safely joins after
release and reports unclean shutdown. Negative controls 8/8 PASS and runtime
package synthetic tests 8/8 OK are recorded in
[P05F-R3B negative controls](P05F-R3B-validator-negative-controls.md). See
[P05F-R3B test matrix](P05F-R3-test-matrix.md) and
[P05F-R3B worker review](P05F-R3B-worker-lifetime-review.md).

# P05-C implementation report

Date: 2026-12-21. Branch: `codex/phase-05c-mock-printer-recovery`.
Base checkpoint: `22d11ece38f8882de577647676278ffb6516b8bf`
(`fix(p05b): harden print request supersession and recovery contracts`).
Source-only hardening and isolated native verification; Delphi runtime
qualification remains deferred. No production issue/printing, Windows spooler/USB,
migration change, shared Firebird change, UI or P05-D implementation.

## New/modified source

Application (hardware/FireDAC/VCL-independent):
- `src/application/RL.PrintFailureInjection.pas` — 13 named failure points,
  injectable failure checkpoint interface and explicit synchronization barrier
  interface, injected failure exception with stable point codes.
- `src/application/RL.PrintBackend.pas` — printer availability/capability snapshot,
  immutable proof submission request, submission receipt/outcome classification,
  spool observation (no physical field), cancellation, clock/backend interfaces,
  strict request/bitmap/checksum validation and capability matching.
- `src/application/RL.PrintRecovery.pas` — existing-queue agent/supervisor ports,
  queue attempt states/error kinds, `TPrintAttemptProcessor` (claim/read/preflight/
  arm/backend/finish, failure handling, batch bound) and
  `TPrintRecoveryCoordinator` (observation/hold/recover/reconcile/release/cancel/
  spool cancel).

Test/qualification infrastructure (never production-selected):
- `tests/qualification/RL.MockPrinterBackend.pas` — deterministic mock clock,
  failure injector, explicit event barrier, mock printer backend with configurable
  availability/submission behaviors, submission records, external acceptance count,
  observation/restart/disconnect/reconnect/cancel.
- `tests/qualification/RL.MockPrintQueue.pas` — deterministic port double mirroring
  009/012 gate/epoch/generation/fence/claim/read/arm/finish/recovery/reconcile/
  release/cancel/enqueue/duplicate/replacement/supersession contracts.
- `tests/qualification/RL.PrintTestFixtures.pas` — synthetic immutable proof/
  material and batch A/B/C/E fixtures.
- `tests/unit/RL.PrintBackendTests.pas` (27), `RL.PrintRecoveryTests.pas` (40),
  `RL.PrintBatchTests.pas` (10) = **77 new authored methods**, registered in
  `RadheFoundationTests.dpr` (guard 299 unit methods).
- `tests/integration/qualify_p05c.py` — isolated disposable-native queue contract
  verification (28 outcomes).
- `tools/validate_p05c.py` — source/isolation/contract/inventory validator.
- Architecture/evidence docs and backlog/risk/deferred/test-matrix updates.

## Mock capability and failure coverage

Capabilities: available/offline/queue paused/paper/ribbon/head open/busy/invalid
media/invalid profile/unsupported resolution/disconnected/spooler unavailable;
profile/queue/resolution drift; invalid bitmap/checksum; accept/reject-before-
acceptance/partial/timeout/unknown/lost-ack/timeout-after-accept/disconnect-after-
accept; spooler restart; disconnect/reconnect; best-effort cancellation.

Failure points: before claim, after claim before/after commit, before/after
authorization, before backend, during transmission, after external acceptance,
before/after receipt delivery, before/during/after result persistence commit.
Explicit barrier arrival verified at all 13; event barrier blocking tested without
Sleep.

## Recovery/duplicate/batch coverage

Recovery tests cover no-candidate, success, preflight capacity/proof failure,
pre-arm safe failure, post-arm conservative UNKNOWN, every failure point,
undo/stale fence/generation, recovery isolation, restore rotation, cancellation
before/after acceptance, supersession pending/unarmed/authorized, duplicate UUID/
different fingerprint/same original label, multiple copies, overlapping claim,
repeated polling, supervisor replacement linkage, observation inconclusive and
audited release gates. Batch tests cover A (17 boxes, 16x6000 +4500), B overlapping
box numbers, C expanded copies, D failure after box 8 with pending preserved,
E mixed roll immutable proof, F superseded pending, MaxAttempts bound/zero/repeat/
duplicate enqueue.

## Native verification executed

Command (repository root):
`python -X utf8 -B tests/integration/qualify_p05c.py "$env:TEMP\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip"`
Exit 0: **28 PASS, 0 FAIL, 0 SKIPPED**. Isolated Firebird 5.0.4, root
`%TEMP%/RLqueue_R3_ah20kzjg`, PID 25248, loopback 127.0.0.1:50934; fresh disposable
DBs 001-012; cleanup verified shared unchanged. Capture SHA-256
`23C2AE4E19FD73BCF6E88C5D0B0838F3BA1606C06BD0ECED0BFC5AFADD013512`.
Outcomes cover: fresh ledger 12, unclaimed availability, submit without physical
observation, hold blocks claim and reviewed release, claim-without-arm recovery to
UNKNOWN, old generation denied, unresolved unknown blocks release, reconcile
allows release, armed interruption preserves document tag, lost-ack UNKNOWN not
replayed + replacement prior link, FAILED_SAFE before arm, cancel before submit,
already-authorized work not recalled after supersession, wrong fence/tag rejected,
restore epoch rotation holds/cancels old work. Machine-readable capture:
[P05C-native-results.json](P05C-native-results.json). These are native SQL contract
outcomes, not Delphi mock-backend runtime acceptance.

## Static verification

All executed commands exited 0: complete JSON Schema bundle, P05-B R1/R2/contract
validators, new `tools/validate_p05c.py`, P05-A R2/R2B/R3 validators, source
inventory (10 DPR, 356 authored, 67 P05-A), Python `test_qualify_p05a_r4` 6/6,
P05-C evidence-link check (4 links, 0 missing), production mock isolation,
changed-file inventory (35 paths) and `git diff --check`. Exact results/inventory:
[P05C exit review](P05C-exit-review.md).

## Deferred runtime qualification

Delphi 12 Win64 clean builds; 299 unit/57 integration execution; actual TEvent/
interface lifetime/exception behavior; real FireDAC through 012; Windows backend/
spooler/USB, real LAN, P05-E VCL, physical output and real-world exactly-once
limits. 356 methods remain authored/unexecuted; no P05-D implementation.

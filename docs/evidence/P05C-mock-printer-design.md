# P05-C mock printer design

All mock/fault implementations live in `tests/qualification/`; production
composition roots (`src/app/RadheLabels.dpr`, `src/printagent/RadhePrintAgent.dpr`,
`src/migrate/RadheMigrate.dpr`) never reference them. Static validation rejects
mock references anywhere under `src/`.

## Files

- `tests/qualification/RL.MockPrinterBackend.pas`
  - `TMockPrinterClock` (`IPrinterClock`) with deterministic advance/set.
  - `TMockFailureInjector` (`IPrintFailureInjector`) with named once/per-occurrence
    failure points and checkpoint log.
  - `TMockSynchronizationBarrier` (`IPrintSynchronizationBarrier`) with named
    events, explicit release, arrival/wait counts, auto-release option; no Sleep.
  - `TMockPrinterBackend` (`IPrinterBackend`) implementing availability/config
    drift, submission behaviors, deterministic job IDs/sequence, accepted record
    log, observation, spooler restart, disconnect/reconnect, cancellation.
- `tests/qualification/RL.MockPrintQueue.pas`
  - Test-only deterministic implementation of `IPrintAgentQueuePort` and
    `IPrintQueueSupervisorPort` mirroring 009/012 semantics (queue gate, epoch,
    generation, fence, claim/read/arm/finish, PREPARED/SUBMITTING/SUBMITTED/
    FAILED_SAFE/UNKNOWN/CANCELLED, duplicate original, request UUID/fingerprint
    replay, supervisor replacement prior link, superseded dispatch, recovery,
    reconciliation, release, rotation). No production adapter or competing SQL.
- `tests/qualification/RL.PrintTestFixtures.pas` — synthetic geometry/proof/
  material and batch A/B/C/E fixtures (17 boxes with 16x6000 + last 4500 labels;
  overlapping box numbers for distinct products; expanded copies; mixed packing).

## Configurable mock conditions

Availability: `paAvailable`, `paOffline`, `paQueuePaused`, `paPaperExhausted`,
`paRibbonExhausted`, `paHeadOpen`, `paBusy`, `paInvalidMedia`, `paInvalidProfile`,
`paUnsupportedResolution`, `paDisconnected`, `paSpoolerUnavailable`.
Submission behavior: accept, reject before acceptance, partial, timeout, unknown,
accept-then-lose-acknowledgement, accept-then-timeout, accept-then-disconnect.
Additional controls: behavior sequence per call, profile/queue/media/resolution
drift via config mismatch, spooler restart (existing accepted observations become
inconclusive), printer disconnect/reconnect, best-effort spool cancellation flag.
Invalid bitmap/checksum rejected before backend invocation via immutable proof
validation.

## Recorded mock submission record

Logical job ID, label ID, copy number, attempt ID, dispatch ID, correlation tag,
immutable proof SHA-256, profile ID/revision, submission sequence, simulated
external acceptance flag, external job ID, bytes accepted, clock timestamp and
result returned to caller. No customer/master fields or proof payload are logged.
External acceptance count is tracked independently of database state for duplicate
printing checks.

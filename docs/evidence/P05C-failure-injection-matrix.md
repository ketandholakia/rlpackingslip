# P05-C deterministic failure injection matrix

Failure points are defined in `src/application/RL.PrintFailureInjection.pas`
(13 enum values, stable codes). `TPrintAttemptProcessor` calls surrounding
checkpoints; the test-only queue/backend implementations call commit-boundary and
transmission boundary checkpoints with the same injector/barrier objects.
Barriers are explicit named event waits; no timing-dependent Sleep is used.

| # | Point | Where triggered | Expected persisted behavior / backend effect | Test |
|---:|---|---|---|---|
| 1 | `fpBeforeQueueClaim` | Processor before NextAttempt | No claim, PREPARED unchanged, zero backend calls | FailureBeforeQueueClaimLeavesPrepared |
| 2 | `fpAfterClaimBeforeCommit` | Mock queue Claim before commit mutation | Claim rolled back, PREPARED, zero backend calls | FailureAfterClaimBeforeCommitRollsBack |
| 3 | `fpAfterClaimCommit` | Processor after committed Claim | SUBMITTING committed, unarmed, no backend call; no replay | FailureAfterClaimCommitLeavesSubmitting |
| 4 | `fpBeforeSubmissionAuthorization` | Processor after preflight before Arm | No authorization; FAILED_SAFE with reason, zero calls | FailureBeforeSubmissionAuthorizationFinishesFailedSafe |
| 5 | `fpAfterAuthorizationCommit` | Mock queue Arm after commit sets tag | SUBMITTING with durable document tag, zero backend calls; later recovery required | FailureAfterAuthorizationCommitLeavesArmedSubmitting |
| 6 | `fpBeforeBackendInvocation` | Processor after Arm before Submit | 009 forbids FAILED_SAFE with document tag -> UNKNOWN/hold, zero Submit calls | FailureBeforeBackendInvocationFinishesUnknown |
| 7 | `fpDuringSimulatedTransmission` | Mock backend during transmission | Invocation occurred, no acceptance recorded, exception -> UNKNOWN/hold | FailureDuringTransmissionFinishesUnknown |
| 8 | `fpAfterSimulatedExternalAcceptance` | Mock backend after recording acceptance | External acceptance count 1, UNKNOWN/hold; no replay | FailureAfterExternalAcceptancePreservesAcceptance |
| 9 | `fpBeforeReceiptDelivery` | Mock backend after acceptance before return | Acceptance count 1, UNKNOWN/hold | FailureBeforeReceiptDeliveryFinishesUnknown |
| 10 | `fpAfterReceiptDelivery` | Processor after Submit returns receipt | Receipt delivered/acceptance count 1; DB left SUBMITTING for recovery/readback; no retry | FailureAfterReceiptDeliveryLeavesSubmittingForRecovery |
| 11 | `fpBeforeDatabaseResultPersistence` | Processor before Finish | Acceptance count 1; attempt remains SUBMITTING; no state rewrite/replay | FailureBeforeDatabaseResultPersistenceLeavesSubmitting |
| 12 | `fpDuringDatabaseResultCommit` | Mock queue Finish before commit mutation | Terminal finish rolls back, SUBMITTING remains, acceptance count 1 | FailureDuringDatabaseResultCommitRollsBack |
| 13 | `fpAfterDatabaseResultCommit` | Mock queue Finish after commit mutation | Terminal state committed (SUBMITTED etc.), failure returned; no duplicate call | FailureAfterDatabaseResultCommitKeepsTerminalState |

## Barrier coverage

`ProcessorBarrierRecordsNamedPoints` verifies one explicit barrier arrival at all
13 codes for a normal submission. `BarrierBlocksUntilExplicitRelease` verifies a
worker blocks until explicit release using events (`TEvent.WaitFor` safety timeout,
no Sleep loop). `TMockFailureInjector` records every checkpoint for ordering
assertions.

## Recovery implications

Failures before Arm can be proven safe only when a pre-call rejection exists.
Failures at/after authorization or transmission are conservative: UNKNOWN/hold,
or retained SUBMITTING for readback; supervisor isolation/reconciliation is
required. No checkpoint retries automatically.

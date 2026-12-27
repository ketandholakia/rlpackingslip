unit RL.SupervisedTestExitTests;

{
  Supervised-test exit-code/message mapping tests (RL.SupervisedTestExit).

  The mapping is fail closed against duplicate prints: the test ledger is
  written before the physical send, so it is the witness for every outcome.

    - Exit 0 only when the persisted attempt state is SUBMITTED.
    - Exit 9 only when the persisted state is FAILED_SAFE AND the ledger is
      ready, shows no send and is not unresolved.
    - Exit 8 whenever the backend was invoked, the ledger shows a send or an
      unresolved entry, or the ledger is not readable - never described as
      safe, never suggesting a reprint. This includes the processed
      post-receipt interruptions (paoInterruptedAfterReceipt,
      paoInterruptedPersistence - the real EPrintQueueError path after Submit)
      and every iteration outcome whose attempt record was lost to the same
      database failure (disconnected, held, faulted, recovery required).
    - Exit 1 for a condition with no possible send (the ledger proves no send),
      with no reprint wording.

  Pure record mapping - no queue, backend, gate, clock or file system.
}

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintAgentRuntime,
  RL.PrintRecovery,
  RL.PhysicalTestMode,
  RL.SupervisedTestExit;

type
  [TestFixture]
  TSupervisedTestExitTests = class
  private
    function SettledAttemptIteration(AOutcome: TPrintAttemptOutcome;
      APersisted: TQueueAttemptState; AProcessed: Boolean;
      AAttemptID: Int64; ABackendInvoked: Boolean = False): TAgentIterationResult;
    function IterationOf(AOutcome: TAgentIterationOutcome): TAgentIterationResult;
    function TestLedger(ASent, AMax: Integer; AUnresolved: Boolean;
      AReady: Boolean = True): TPhysicalTestStatus;
  public
    [Test] procedure SubmittedPersistedSubmittedExitsZero;
    [Test] procedure SubmittedPersistedFailedSafeExitsEight;
    [Test] procedure SubmittedPersistedUnknownExitsEight;
    [Test] procedure SubmittedPersistedPreparedExitsEight;
    [Test] procedure SubmittedPersistedSubmittingExitsEight;
    [Test] procedure SubmittedPersistedCancelledExitsEight;
    [Test] procedure CompletedAfterCommitPersistedSubmittedExitsZero;
    [Test] procedure CompletedAfterCommitPersistedFailedSafeExitsEight;
    [Test] procedure CompletedAfterCommitPersistedUnknownExitsEight;
    [Test] procedure CompletedAfterCommitPersistedPreparedExitsEight;
    [Test] procedure CompletedAfterCommitPersistedSubmittingExitsEight;
    [Test] procedure CompletedAfterCommitPersistedCancelledExitsEight;
    [Test] procedure PersistedSubmittedOverridesNotReadyLedger;
    [Test] procedure PersistedSubmittedOverridesUnresolvedLedger;
    [Test] procedure FailedSafeOutcomeCleanLedgerExitsNine;
    [Test] procedure AuthorizationRejectedCleanLedgerExitsNine;
    [Test] procedure FailedSafeStateAfterBackendInvokedExitsEight;
    [Test] procedure InterruptedAfterReceiptExitsEight;
    [Test] procedure InterruptedPersistenceSubmittingExitsEight;
    [Test] procedure InterruptedPersistenceCommittedSubmittedExitsZero;
    [Test] procedure ProcessedUnknownAfterBackendInvokedExitsEight;
    [Test] procedure LedgerUnresolvedWithDefaultAttemptExitsEight;
    [Test] procedure LedgerSentWithoutUnresolvedWithDefaultAttemptExitsEight;
    [Test] procedure LedgerNotReadyWithDefaultAttemptExitsEight;
    [Test] procedure DisconnectedAfterSendExitsEight;
    [Test] procedure QueueHeldAfterSendExitsEight;
    [Test] procedure FaultedAfterSendExitsEight;
    [Test] procedure RecoveryRequiredAfterSendExitsEight;
    [Test] procedure ClaimRejectedCleanLedgerExitsOne;
    [Test] procedure NoCandidateCleanLedgerExitsOne;
    [Test] procedure TestModeRefusedOutcomeCleanLedgerExitsOne;
    [Test] procedure TestModeRefusedIterationCleanLedgerExitsOne;
    [Test] procedure InterruptedBeforeClaimCleanLedgerExitsOne;
    [Test] procedure InterruptedAfterClaimCleanLedgerExitsOne;
    [Test] procedure InterruptedAfterAuthorizationCleanLedgerExitsOne;
    [Test] procedure UnknownOutcomeCleanLedgerExitsOne;
    [Test] procedure RecoveryRequiredUnknownCleanLedgerExitsOne;
    [Test] procedure RecoveryRequiredPreQueueConditionExitsOne;
    [Test] procedure DisconnectedCleanLedgerExitsOne;
    [Test] procedure QueueHeldCleanLedgerExitsOne;
    [Test] procedure FaultedCleanLedgerExitsOne;
    [Test] procedure IdleUnsettledOutcomeExitsOne;
    [Test] procedure ContractGapIterationExitsFive;
    [Test] procedure BackendUnavailableIterationExitsFour;
    [Test] procedure WaitExpiredWithQueueHeldExitsSeven;
    [Test] procedure WaitExpiredAfterIdleExitsSeven;
    [Test] procedure WaitExpiredAfterNoCandidateExitsSeven;
    [Test] procedure SettledSummaryCarriesAttemptIDPersistedStateAndLedger;
    [Test] procedure SummaryFlagsUnresolvedLedger;
    [Test] procedure SummaryReportsLedgerNotReady;
    [Test] procedure SummaryWithoutAttemptIdentityCarriesLedgerOnly;
    [Test] procedure HeldQueueWordingNeverSaysAttemptWasOffered;
    [Test] procedure AmbiguousGuidanceNeverClaimsSafeOrReprint;
    [Test] procedure SafeGuidanceKeepsSupervisorReprintWording;
    [Test] procedure PreQueueGuidanceHasNoReprintWording;
    [Test] procedure AfterSendGuidanceNeverSaysBeforeAnyAttempt;
  end;

implementation

function TSupervisedTestExitTests.SettledAttemptIteration(
  AOutcome: TPrintAttemptOutcome; APersisted: TQueueAttemptState;
  AProcessed: Boolean; AAttemptID: Int64;
  ABackendInvoked: Boolean): TAgentIterationResult;
begin
  Result := Default(TAgentIterationResult);
  Result.Outcome := aioProcessed;
  Result.Attempt.Outcome := AOutcome;
  Result.Attempt.PersistedState := APersisted;
  Result.Attempt.Processed := AProcessed;
  Result.Attempt.AttemptID := AAttemptID;
  Result.Attempt.BackendInvoked := ABackendInvoked;
end;

function TSupervisedTestExitTests.IterationOf(
  AOutcome: TAgentIterationOutcome): TAgentIterationResult;
begin
  // A default attempt record: this is what the runtime reports when the
  // processor raised before it could fill the attempt (for example the
  // database failing while the error handler re-read the attempt state).
  Result := Default(TAgentIterationResult);
  Result.Outcome := AOutcome;
end;

function TSupervisedTestExitTests.TestLedger(ASent, AMax: Integer;
  AUnresolved, AReady: Boolean): TPhysicalTestStatus;
begin
  Result := Default(TPhysicalTestStatus);
  Result.LedgerReady := AReady;
  Result.SentLabels := ASent;
  Result.MaxLabels := AMax;
  Result.Unresolved := AUnresolved;
end;

{ The two success-candidate outcomes: exit 0 only from a persisted SUBMITTED
  state. Every other persisted state is at best unclear once the backend was
  invoked and the ledger recorded the send, so it exits 8 - never 9. }

procedure TSupervisedTestExitTests.SubmittedPersistedSubmittedExitsZero;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasSubmitted, True, 77, True);
  Assert.AreEqual(0, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.SubmittedPersistedFailedSafeExitsEight;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasFailedSafe, True, 77, True);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(1, 1, True));
  Assert.AreEqual(8, Verdict.ExitCode);
  Assert.IsTrue(Pos('reprint', Verdict.Guidance) = 0, Verdict.Guidance);
end;

procedure TSupervisedTestExitTests.SubmittedPersistedUnknownExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasUnknown, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.SubmittedPersistedPreparedExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasPrepared, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.SubmittedPersistedSubmittingExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasSubmitting, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.SubmittedPersistedCancelledExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasCancelled, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.CompletedAfterCommitPersistedSubmittedExitsZero;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoCompletedAfterCommit, qasSubmitted, True, 77, True);
  Assert.AreEqual(0, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.CompletedAfterCommitPersistedFailedSafeExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoCompletedAfterCommit, qasFailedSafe, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.CompletedAfterCommitPersistedUnknownExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoCompletedAfterCommit, qasUnknown, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.CompletedAfterCommitPersistedPreparedExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoCompletedAfterCommit, qasPrepared, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.CompletedAfterCommitPersistedSubmittingExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoCompletedAfterCommit, qasSubmitting, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.CompletedAfterCommitPersistedCancelledExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoCompletedAfterCommit, qasCancelled, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

{ A persisted SUBMITTED state is committed queue evidence with a stored
  receipt, so it stays a success whatever the ledger reports. }

procedure TSupervisedTestExitTests.PersistedSubmittedOverridesNotReadyLedger;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasSubmitted, True, 77, True);
  Assert.AreEqual(0, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 0, False, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.PersistedSubmittedOverridesUnresolvedLedger;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasSubmitted, True, 77, True);
  Assert.AreEqual(0, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

{ Exit 9 exists only for a persisted FAILED_SAFE state with a ledger that
  proves no send: ready, zero sent, not unresolved, backend never invoked. }

procedure TSupervisedTestExitTests.FailedSafeOutcomeCleanLedgerExitsNine;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoFailedSafe, qasFailedSafe, True, 77, False);
  Assert.AreEqual(9, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.AuthorizationRejectedCleanLedgerExitsNine;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoAuthorizationRejected, qasFailedSafe, True, 77, False);
  Assert.AreEqual(9, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.FailedSafeStateAfterBackendInvokedExitsEight;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  // Even a FAILED_SAFE-looking state cannot be called safe once the backend
  // was invoked: the backend invocation is independent evidence of a possible
  // send, whatever the ledger currently reports.
  Iteration := SettledAttemptIteration(paoInterruptedPersistence, qasFailedSafe, True, 77, True);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(0, 1, False));
  Assert.AreEqual(8, Verdict.ExitCode);
  Assert.IsTrue(Pos('safe', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('reprint', Verdict.Guidance) = 0, Verdict.Guidance);
end;

{ Post-send interruptions: the backend was invoked and the ledger recorded the
  send before the physical output, so every one of them is unclear (8). }

procedure TSupervisedTestExitTests.InterruptedAfterReceiptExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoInterruptedAfterReceipt, qasUnknown, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.InterruptedPersistenceSubmittingExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  // The real EPrintQueueError path after Submit: Finish failed to commit and
  // the attempt state is still SUBMITTING.
  Iteration := SettledAttemptIteration(paoInterruptedPersistence, qasSubmitting, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.InterruptedPersistenceCommittedSubmittedExitsZero;
var
  Iteration: TAgentIterationResult;
begin
  // The commit landed despite the reported error: the persisted SUBMITTED
  // state with the stored receipt is the success evidence.
  Iteration := SettledAttemptIteration(paoInterruptedPersistence, qasSubmitted, True, 77, True);
  Assert.AreEqual(0, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.ProcessedUnknownAfterBackendInvokedExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoUnknown, qasUnknown, True, 77, True);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

{ Default attempt records: when the database fails inside the error handler
  the attempt identity is lost, and the ledger - written before the send - is
  the only witness. Sent, unresolved or unreadable all mean unclear (8). }

procedure TSupervisedTestExitTests.LedgerUnresolvedWithDefaultAttemptExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioRecoveryRequired);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.LedgerSentWithoutUnresolvedWithDefaultAttemptExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioRecoveryRequired);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.LedgerNotReadyWithDefaultAttemptExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  // An unreadable ledger cannot prove that no send happened, so it can never
  // support a safe or pre-queue verdict.
  Iteration := IterationOf(aioRecoveryRequired);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 0, False, False)).ExitCode);
end;

{ Every iteration outcome that can follow a lost attempt record exits 8 when
  the ledger shows the send, with no reprint wording and no claim that the
  run stopped before any attempt. }

procedure TSupervisedTestExitTests.DisconnectedAfterSendExitsEight;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := IterationOf(aioDisconnected);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(1, 1, True));
  Assert.AreEqual(8, Verdict.ExitCode);
  Assert.IsTrue(Pos('reprint', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('sent 1 of 1', Verdict.Summary) > 0, Verdict.Summary);
end;

procedure TSupervisedTestExitTests.QueueHeldAfterSendExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioQueueHeld);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.FaultedAfterSendExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioFaulted);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

procedure TSupervisedTestExitTests.RecoveryRequiredAfterSendExitsEight;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioRecoveryRequired);
  Assert.AreEqual(8, SupervisedTestSettledVerdict(Iteration,
    TestLedger(1, 1, True)).ExitCode);
end;

{ Conditions with no possible send: the ledger is ready, records no send and
  is not unresolved, and the backend was never invoked. These exit 1. }

procedure TSupervisedTestExitTests.ClaimRejectedCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoClaimRejected, qasPrepared, True, 77, False);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.NoCandidateCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoNoCandidate, qasPrepared, False, 0, False);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.TestModeRefusedOutcomeCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoTestModeRefused, qasPrepared, False, 0, False);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.TestModeRefusedIterationCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioTestModeRefused);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.InterruptedBeforeClaimCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoInterruptedBeforeClaim, qasPrepared, True, 77, False);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.InterruptedAfterClaimCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  // Interrupted after the claim but before authorization and BeginSend: no
  // send was possible yet.
  Iteration := SettledAttemptIteration(paoInterruptedAfterClaim, qasSubmitting, True, 77, False);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.InterruptedAfterAuthorizationCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := SettledAttemptIteration(paoInterruptedAfterAuthorization, qasSubmitting, True, 77, False);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.UnknownOutcomeCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  // A pre-send unknown (for example the gate refusing BeginSend) with a
  // ledger that proves no send is a condition, not an unclear print.
  Iteration := SettledAttemptIteration(paoUnknown, qasUnknown, True, 77, False);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.RecoveryRequiredUnknownCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioRecoveryRequired);
  Iteration.Attempt.Outcome := paoUnknown;
  Iteration.Attempt.PersistedState := qasUnknown;
  Iteration.Attempt.Processed := True;
  Iteration.Attempt.AttemptID := 77;
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.RecoveryRequiredPreQueueConditionExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioRecoveryRequired);
  Iteration.Attempt.Outcome := paoNoCandidate;
  Iteration.Attempt.PersistedState := qasPrepared;
  Iteration.Attempt.Processed := False;
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.DisconnectedCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioDisconnected);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.QueueHeldCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioQueueHeld);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.FaultedCleanLedgerExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioFaulted);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.IdleUnsettledOutcomeExitsOne;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioIdle);
  Assert.AreEqual(1, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

{ Structural outcomes keep their dedicated codes. }

procedure TSupervisedTestExitTests.ContractGapIterationExitsFive;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioContractGap);
  Assert.AreEqual(5, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

procedure TSupervisedTestExitTests.BackendUnavailableIterationExitsFour;
var
  Iteration: TAgentIterationResult;
begin
  Iteration := IterationOf(aioBackendUnavailable);
  Assert.AreEqual(4, SupervisedTestSettledVerdict(Iteration,
    TestLedger(0, 1, False)).ExitCode);
end;

{ Wait-window expiry: 7, with the held-queue wording when the queue is held. }

procedure TSupervisedTestExitTests.WaitExpiredWithQueueHeldExitsSeven;
var
  Verdict: TSupervisedTestVerdict;
begin
  Verdict := SupervisedTestWaitExpiredVerdict(aioQueueHeld, TestLedger(0, 1, False));
  Assert.AreEqual(7, Verdict.ExitCode);
end;

procedure TSupervisedTestExitTests.WaitExpiredAfterIdleExitsSeven;
var
  Verdict: TSupervisedTestVerdict;
begin
  Verdict := SupervisedTestWaitExpiredVerdict(aioIdle, TestLedger(0, 1, False));
  Assert.AreEqual(7, Verdict.ExitCode);
end;

procedure TSupervisedTestExitTests.WaitExpiredAfterNoCandidateExitsSeven;
var
  Verdict: TSupervisedTestVerdict;
begin
  Verdict := SupervisedTestWaitExpiredVerdict(aioNoCandidate, TestLedger(0, 1, False));
  Assert.AreEqual(7, Verdict.ExitCode);
end;

{ Operator messages: attempt id, persisted state and ledger figures. }

procedure TSupervisedTestExitTests.SettledSummaryCarriesAttemptIDPersistedStateAndLedger;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasSubmitted, True, 77, True);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(1, 1, False));
  Assert.IsTrue(Pos('Attempt 77', Verdict.Summary) > 0, Verdict.Summary);
  Assert.IsTrue(Pos('persisted-state=submitted', Verdict.Summary) > 0, Verdict.Summary);
  Assert.IsTrue(Pos('sent 1 of 1', Verdict.Summary) > 0, Verdict.Summary);
  Assert.IsTrue(Pos('unresolved: no', Verdict.Summary) > 0, Verdict.Summary);
end;

procedure TSupervisedTestExitTests.SummaryFlagsUnresolvedLedger;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := SettledAttemptIteration(paoCompletedAfterCommit, qasFailedSafe, True, 12, True);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(0, 1, True));
  Assert.IsTrue(Pos('Attempt 12', Verdict.Summary) > 0, Verdict.Summary);
  Assert.IsTrue(Pos('persisted-state=failed-safe', Verdict.Summary) > 0, Verdict.Summary);
  Assert.IsTrue(Pos('unresolved: yes', Verdict.Summary) > 0, Verdict.Summary);
end;

procedure TSupervisedTestExitTests.SummaryReportsLedgerNotReady;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := SettledAttemptIteration(paoSubmitted, qasSubmitted, True, 77, True);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(0, 0, False, False));
  Assert.IsTrue(Pos('test ledger: not ready', Verdict.Summary) > 0, Verdict.Summary);
end;

procedure TSupervisedTestExitTests.SummaryWithoutAttemptIdentityCarriesLedgerOnly;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := IterationOf(aioContractGap);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(0, 1, False));
  Assert.IsTrue(Pos('Attempt ', Verdict.Summary) = 0, Verdict.Summary);
  Assert.IsTrue(Pos('sent 0 of 1', Verdict.Summary) > 0, Verdict.Summary);
end;

procedure TSupervisedTestExitTests.HeldQueueWordingNeverSaysAttemptWasOffered;
var
  Verdict: TSupervisedTestVerdict;
begin
  Verdict := SupervisedTestWaitExpiredVerdict(aioQueueHeld, TestLedger(0, 1, False));
  Assert.IsTrue(Pos('queue is held', Verdict.Guidance) > 0, Verdict.Guidance);
  Assert.IsTrue(Pos('offered', Verdict.Guidance) = 0, Verdict.Guidance);
end;

procedure TSupervisedTestExitTests.AmbiguousGuidanceNeverClaimsSafeOrReprint;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := SettledAttemptIteration(paoInterruptedAfterReceipt, qasUnknown, True, 77, True);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(1, 1, True));
  Assert.AreEqual(8, Verdict.ExitCode);
  Assert.IsTrue(Pos('safe', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('reprint', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('reprint', Verdict.Summary) = 0, Verdict.Summary);
end;

procedure TSupervisedTestExitTests.SafeGuidanceKeepsSupervisorReprintWording;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := SettledAttemptIteration(paoFailedSafe, qasFailedSafe, True, 77, False);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(0, 1, False));
  Assert.AreEqual(9, Verdict.ExitCode);
  Assert.IsTrue(Pos('stopped safely', Verdict.Guidance) > 0, Verdict.Guidance);
  Assert.IsTrue(Pos('reprint', Verdict.Guidance) > 0, Verdict.Guidance);
end;

procedure TSupervisedTestExitTests.PreQueueGuidanceHasNoReprintWording;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  Iteration := SettledAttemptIteration(paoClaimRejected, qasPrepared, True, 77, False);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(0, 1, False));
  Assert.AreEqual(1, Verdict.ExitCode);
  Assert.IsTrue(Pos('reprint', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('stopped safely', Verdict.Guidance) = 0, Verdict.Guidance);
end;

procedure TSupervisedTestExitTests.AfterSendGuidanceNeverSaysBeforeAnyAttempt;
var
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  // A failure after the backend accepted must never be reported as a
  // condition before any attempt.
  Iteration := IterationOf(aioDisconnected);
  Verdict := SupervisedTestSettledVerdict(Iteration, TestLedger(1, 1, True));
  Assert.AreEqual(8, Verdict.ExitCode);
  Assert.IsTrue(Pos('before any attempt', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('before any send', Verdict.Guidance) = 0, Verdict.Guidance);
end;

end.

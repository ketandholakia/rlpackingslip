unit RL.SupervisedTestExit;

{
  Supervised physical test exit-code and operator-message mapping.

  Pure mapping from a settled agent iteration (or from an expired supervised
  wait window) plus the physical test ledger status to the RadhePrintAgent
  --test-agent process exit code and the operator-facing message. The DPR only
  prints and assigns; every decision lives here so the full outcome matrix is
  unit-testable without a queue, backend or gate.

  Exit codes:
    0  the label was accepted and the persisted attempt state is SUBMITTED;
    1  the queue reported a condition with no possible send - the test ledger
       is ready, records no send and is not unresolved, and the persisted
       state is neither SUBMITTED nor FAILED_SAFE;
    4  the print backend is unavailable;
    5  the protected queue contract is insufficient;
    7  the approved wait window expired without a settled attempt;
    8  the submission result is unclear - the backend was invoked, the ledger
       shows a send or an unresolved entry, or the ledger is not readable;
       queue recovery is required and the label may already have been sent;
    9  the persisted state is FAILED_SAFE and the test ledger proves no send -
       the attempt stopped safely before external acceptance; a
       supervisor-linked reprint with a new test session is required.

  Fail-closed rule (duplicate-print correction): the test ledger is written
  before the physical send, so it is the witness for every outcome - including
  outcomes whose attempt record was lost to the same database failure.
    - Exit 0 only when the persisted attempt state is SUBMITTED.
    - Exit 9 only when the persisted state is FAILED_SAFE AND the ledger is
      ready, shows no send and is not unresolved.
    - Whenever the backend was invoked, the ledger shows a send or an
      unresolved entry, or the ledger is not readable, the result is exit 8:
      never described as safe and never suggesting a reprint.
    - A condition with no possible send (the ledger proves no send) is exit 1,
      with no reprint wording.
}

interface

uses
  System.SysUtils,
  System.StrUtils,
  RL.PrintAgentRuntime,
  RL.PrintRecovery,
  RL.PhysicalTestMode;

type
  TSupervisedTestVerdict = record
    ExitCode: Integer;
    Summary: string;
    Guidance: string;
  end;

function SupervisedTestSettledVerdict(const Iteration: TAgentIterationResult;
  const Ledger: TPhysicalTestStatus): TSupervisedTestVerdict;
function SupervisedTestWaitExpiredVerdict(
  LastWaitOutcome: TAgentIterationOutcome;
  const Ledger: TPhysicalTestStatus): TSupervisedTestVerdict;
function QueueAttemptStateCode(State: TQueueAttemptState): string;
function SupervisedTestLedgerText(const Ledger: TPhysicalTestStatus): string;

implementation

function QueueAttemptStateCode(State: TQueueAttemptState): string;
begin
  case State of
    qasPrepared:
      Result := 'prepared';
    qasSubmitting:
      Result := 'submitting';
    qasSubmitted:
      Result := 'submitted';
    qasFailedSafe:
      Result := 'failed-safe';
    qasUnknown:
      Result := 'unknown';
  else
    Result := 'cancelled';
  end;
end;

function SupervisedTestLedgerText(const Ledger: TPhysicalTestStatus): string;
begin
  if not Ledger.LedgerReady then
    Result := 'test ledger: not ready'
  else
    Result := Format('test ledger: sent %d of %d, unresolved: %s',
      [Ledger.SentLabels, Ledger.MaxLabels,
       IfThen(Ledger.Unresolved, 'yes', 'no')]);
end;

function AttemptSummary(const Attempt: TPrintAttemptResult;
  const Ledger: TPhysicalTestStatus): string;
begin
  if Attempt.AttemptID > 0 then
    Result := Format('Attempt %d persisted-state=%s; %s.',
      [Attempt.AttemptID, QueueAttemptStateCode(Attempt.PersistedState),
       SupervisedTestLedgerText(Ledger)])
  else
    Result := SupervisedTestLedgerText(Ledger) + '.';
end;

function SupervisedTestSettledVerdict(const Iteration: TAgentIterationResult;
  const Ledger: TPhysicalTestStatus): TSupervisedTestVerdict;
var
  AmbiguousSend: Boolean;
begin
  Result := Default(TSupervisedTestVerdict);
  Result.Summary := AttemptSummary(Iteration.Attempt, Ledger);
  case Iteration.Outcome of
    aioContractGap:
      begin
        Result.ExitCode := 5;
        Result.Guidance := 'The protected queue surface is insufficient for safe ' +
          'processing; the supervised attempt stopped before sending.';
      end;
    aioBackendUnavailable:
      begin
        Result.ExitCode := 4;
        Result.Guidance := 'The print backend is unavailable; the supervised ' +
          'attempt stopped before sending.';
      end;
  else
    begin
      // Fail-closed ledger rule for every settled outcome. The ledger is
      // written before the physical send, so an unresolved or sent entry - or
      // an unreadable ledger - means the label may already have been printed,
      // whatever the iteration or attempt record claims.
      if Iteration.Attempt.PersistedState = qasSubmitted then
        begin
          Result.ExitCode := 0;
          Result.Guidance := 'The supervised test label was accepted and the ' +
            'persisted attempt state is submitted; record the result before ' +
            'any further test session.';
        end
      else
        begin
          AmbiguousSend := Iteration.Attempt.BackendInvoked or
            Ledger.Unresolved or (Ledger.SentLabels > 0) or
            (not Ledger.LedgerReady);
          if AmbiguousSend then
            begin
              Result.ExitCode := 8;
              Result.Guidance := 'The submission result is unclear: the backend ' +
                'was invoked or the test ledger records a send or an unresolved ' +
                'entry, so the label may already have been printed. Queue ' +
                'recovery is required; do not send the label again and do not ' +
                'start a new test session for it; testing stops until the queue ' +
                'attempt is recovered.';
            end
          else if Iteration.Attempt.PersistedState = qasFailedSafe then
            begin
              Result.ExitCode := 9;
              Result.Guidance := 'The persisted attempt state is failed-safe and ' +
                'the test ledger records no send; the attempt stopped safely ' +
                'before external acceptance and a supervisor-linked reprint ' +
                'with a new test session is required.';
            end
          else
            begin
              Result.ExitCode := 1;
              Result.Guidance := 'The queue reported a condition before any send; ' +
                'the test ledger records no sent label. Check the queue and the ' +
                'test session, then resolve the condition before repeating the ' +
                'supervised test.';
            end;
        end;
    end;
  end;
end;

function SupervisedTestWaitExpiredVerdict(
  LastWaitOutcome: TAgentIterationOutcome;
  const Ledger: TPhysicalTestStatus): TSupervisedTestVerdict;
begin
  Result := Default(TSupervisedTestVerdict);
  Result.ExitCode := 7;
  Result.Summary := SupervisedTestLedgerText(Ledger) + '.';
  if LastWaitOutcome = aioQueueHeld then
    Result.Guidance := 'The queue is held; the supervised test attempt could not ' +
      'start within the approved wait window. Release the hold, then repeat the ' +
      'supervised test with a fresh test session.'
  else
    Result.Guidance := 'No print attempt was offered within the approved wait window.';
end;

end.

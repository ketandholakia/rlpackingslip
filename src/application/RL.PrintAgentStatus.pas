unit RL.PrintAgentStatus;

interface

uses
  System.SysUtils, System.SyncObjs,
  RL.PrintAgentLifecycle,
  RL.PrintRecovery;

type
  TAgentStatusSnapshot = record
    AgentIdentity, HostIdentity, Epoch, LifecycleState: string;
    Generation: Int64;
    LastDiagnosticCode, LastDiagnosticMessage, ContractDetail: string;
    BackendAvailable, QueueContractGap, QueueHeld, RecoveryRequired: Boolean;
    CleanShutdown: Boolean;
    Iterations, Heartbeats, AttemptsProcessed, Submitted, FailedSafe, Unknown,
    Interrupted: Integer;
    LastAttemptID: Int64;
    LastAttemptOutcome: string;
    LastHeartbeatUtc, LastTransitionUtc, LastSubmissionUtc, LastShutdownUtc: TDateTime;
  end;

  TPrintAgentStatusTracker = class
  private
    FLock: TCriticalSection;
    FSnapshot: TAgentStatusSnapshot;
  public
    constructor Create;
    destructor Destroy; override;
    procedure SetIdentity(const AgentIdentity, HostIdentity, Epoch: string; Generation: Int64);
    procedure SetLifecycle(State: TAgentLifecycleState; const Utc: TDateTime);
    procedure SetBackend(Available: Boolean; const Detail: string; const Utc: TDateTime);
    procedure SetContractGap(const Detail: string; const Utc: TDateTime);
    procedure SetQueueFlags(Held, RecoveryRequired: Boolean);
    procedure RecordDiagnostic(const Code, Message: string);
    procedure RecordHeartbeat(const Utc: TDateTime);
    procedure RecordIteration;
    procedure RecordAttempt(const Attempt: TPrintAttemptResult; const Utc: TDateTime);
    procedure RecordShutdown(Clean: Boolean; const Utc: TDateTime);
    function Snapshot: TAgentStatusSnapshot;
  end;

function AttemptOutcomeCode(Outcome: TPrintAttemptOutcome): string;

implementation

function AttemptOutcomeCode(Outcome: TPrintAttemptOutcome): string;
const
  Codes: array[TPrintAttemptOutcome] of string = (
    'NO_CANDIDATE', 'SUBMITTED', 'FAILED_SAFE', 'UNKNOWN', 'CLAIM_REJECTED',
    'AUTHORIZATION_REJECTED', 'INTERRUPTED_BEFORE_CLAIM', 'INTERRUPTED_AFTER_CLAIM',
    'INTERRUPTED_AFTER_AUTHORIZATION', 'INTERRUPTED_AFTER_RECEIPT',
    'INTERRUPTED_PERSISTENCE', 'COMPLETED_AFTER_COMMIT',
    'TEST_MODE_REFUSED'
  );
begin
  Result := Codes[Outcome];
end;

constructor TPrintAgentStatusTracker.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FSnapshot := Default(TAgentStatusSnapshot);
  FSnapshot.LifecycleState := AgentLifecycleStateCode(alsStopped);
  FSnapshot.CleanShutdown := False;
end;

destructor TPrintAgentStatusTracker.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TPrintAgentStatusTracker.SetIdentity(const AgentIdentity, HostIdentity,
  Epoch: string; Generation: Int64);
begin
  FLock.Enter;
  try
    FSnapshot.AgentIdentity := AgentIdentity;
    FSnapshot.HostIdentity := HostIdentity;
    FSnapshot.Epoch := Epoch;
    FSnapshot.Generation := Generation;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.SetLifecycle(State: TAgentLifecycleState;
  const Utc: TDateTime);
begin
  FLock.Enter;
  try
    FSnapshot.LifecycleState := AgentLifecycleStateCode(State);
    FSnapshot.LastTransitionUtc := Utc;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.SetBackend(Available: Boolean;
  const Detail: string; const Utc: TDateTime);
begin
  FLock.Enter;
  try
    FSnapshot.BackendAvailable := Available;
    FSnapshot.ContractDetail := Detail;
    FSnapshot.LastTransitionUtc := Utc;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.SetContractGap(const Detail: string;
  const Utc: TDateTime);
begin
  FLock.Enter;
  try
    FSnapshot.QueueContractGap := True;
    FSnapshot.ContractDetail := Detail;
    FSnapshot.LastTransitionUtc := Utc;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.SetQueueFlags(Held, RecoveryRequired: Boolean);
begin
  FLock.Enter;
  try
    FSnapshot.QueueHeld := Held;
    FSnapshot.RecoveryRequired := RecoveryRequired;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.RecordDiagnostic(const Code, Message: string);
begin
  FLock.Enter;
  try
    FSnapshot.LastDiagnosticCode := Code;
    FSnapshot.LastDiagnosticMessage := Message;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.RecordHeartbeat(const Utc: TDateTime);
begin
  FLock.Enter;
  try
    Inc(FSnapshot.Heartbeats);
    FSnapshot.LastHeartbeatUtc := Utc;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.RecordIteration;
begin
  FLock.Enter;
  try
    Inc(FSnapshot.Iterations);
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.RecordAttempt(const Attempt: TPrintAttemptResult;
  const Utc: TDateTime);
begin
  FLock.Enter;
  try
    if Attempt.Processed then Inc(FSnapshot.AttemptsProcessed);
    case Attempt.Outcome of
      paoSubmitted: Inc(FSnapshot.Submitted);
      paoFailedSafe: Inc(FSnapshot.FailedSafe);
      paoUnknown: Inc(FSnapshot.Unknown);
      paoInterruptedBeforeClaim, paoInterruptedAfterClaim,
      paoInterruptedAfterAuthorization, paoInterruptedAfterReceipt,
      paoInterruptedPersistence: Inc(FSnapshot.Interrupted);
      paoCompletedAfterCommit:
        case Attempt.PersistedState of
          qasSubmitted: Inc(FSnapshot.Submitted);
          qasFailedSafe: Inc(FSnapshot.FailedSafe);
          qasUnknown: Inc(FSnapshot.Unknown);
        end;
    end;
    FSnapshot.LastAttemptID := Attempt.AttemptID;
    FSnapshot.LastAttemptOutcome := AttemptOutcomeCode(Attempt.Outcome);
    if Attempt.Outcome in [paoSubmitted, paoUnknown] then
      FSnapshot.LastSubmissionUtc := Utc;
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentStatusTracker.RecordShutdown(Clean: Boolean;
  const Utc: TDateTime);
begin
  FLock.Enter;
  try
    FSnapshot.CleanShutdown := Clean;
    FSnapshot.LastShutdownUtc := Utc;
  finally
    FLock.Leave;
  end;
end;

function TPrintAgentStatusTracker.Snapshot: TAgentStatusSnapshot;
begin
  FLock.Enter;
  try
    Result := FSnapshot;
  finally
    FLock.Leave;
  end;
end;

end.

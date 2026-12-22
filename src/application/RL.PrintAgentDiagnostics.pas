unit RL.PrintAgentDiagnostics;

interface

uses
  System.SysUtils, System.SyncObjs;

type
  TAgentDiagnosticKind = (
    adkLifecycle,
    adkStartup,
    adkShutdown,
    adkConnectivity,
    adkAuthentication,
    adkRegistration,
    adkHeartbeat,
    adkQueueHold,
    adkClaim,
    adkAuthorization,
    adkSubmissionOutcome,
    adkRecoveryRequired,
    adkConfigurationError,
    adkBackendUnavailable,
    adkContractGap
  );

  TAgentDiagnosticEvent = record
    Sequence: Int64;
    Utc: TDateTime;
    Kind: TAgentDiagnosticKind;
    LifecycleState: string;
    CorrelationId: string;
    Code: string;
    Message: string;
  end;

  IPrintAgentDiagnostics = interface
    ['{B6E3A8D4-0D7C-44B7-B13D-2A7F3D660A31}']
    procedure Publish(const Event: TAgentDiagnosticEvent);
  end;

  TPrintAgentDiagnostics = class(TInterfacedObject, IPrintAgentDiagnostics)
  private
    FLock: TCriticalSection;
    FCapacity, FCount: Integer;
    FNextSequence: Int64;
    FEvents: TArray<TAgentDiagnosticEvent>;
  public
    constructor Create(Capacity: Integer = 256);
    destructor Destroy; override;
    procedure Publish(const Event: TAgentDiagnosticEvent);
    function Count: Integer;
    function EventAt(Index: Integer): TAgentDiagnosticEvent;
    procedure Clear;
  end;

function AgentDiagnosticKindCode(Kind: TAgentDiagnosticKind): string;
function SafeDiagnosticText(const Text: string; MaxLength: Integer): string;

implementation

function AgentDiagnosticKindCode(Kind: TAgentDiagnosticKind): string;
const
  Codes: array[TAgentDiagnosticKind] of string = (
    'LIFECYCLE', 'STARTUP', 'SHUTDOWN', 'CONNECTIVITY', 'AUTHENTICATION',
    'REGISTRATION', 'HEARTBEAT', 'QUEUE_HOLD', 'CLAIM', 'AUTHORIZATION',
    'SUBMISSION_OUTCOME', 'RECOVERY_REQUIRED', 'CONFIGURATION_ERROR',
    'BACKEND_UNAVAILABLE', 'CONTRACT_GAP'
  );
begin
  Result := Codes[Kind];
end;

function SafeDiagnosticText(const Text: string; MaxLength: Integer): string;
var
  C: Char;
begin
  Result := '';
  if MaxLength < 1 then Exit;
  for C in Text do
  begin
    if Length(Result) >= MaxLength then Break;
    if (C < #32) or (C = #127) then
    begin
      if (C = #9) or (C = #10) or (C = #13) then Result := Result + ' ';
    end
    else Result := Result + C;
  end;
  Result := Trim(Result);
end;

constructor TPrintAgentDiagnostics.Create(Capacity: Integer);
begin
  inherited Create;
  if (Capacity < 1) or (Capacity > 10000) then
    raise Exception.Create('Diagnostic capacity is outside supported bounds.');
  FLock := TCriticalSection.Create;
  FCapacity := Capacity;
  FCount := 0;
  FNextSequence := 0;
end;

destructor TPrintAgentDiagnostics.Destroy;
begin
  FLock.Free;
  inherited;
end;

procedure TPrintAgentDiagnostics.Publish(const Event: TAgentDiagnosticEvent);
var
  Stored: TAgentDiagnosticEvent;
  I: Integer;
begin
  FLock.Enter;
  try
    Inc(FNextSequence);
    Stored := Event;
    Stored.Sequence := FNextSequence;
    Stored.CorrelationId := SafeDiagnosticText(Event.CorrelationId, 80);
    Stored.Code := SafeDiagnosticText(Event.Code, 80);
    Stored.Message := SafeDiagnosticText(Event.Message, 500);
    Stored.LifecycleState := SafeDiagnosticText(Event.LifecycleState, 40);
    if FCount = FCapacity then
    begin
      for I := 1 to FCount - 1 do FEvents[I - 1] := FEvents[I];
      FEvents[FCount - 1] := Stored;
    end
    else
    begin
      SetLength(FEvents, FCount + 1);
      FEvents[FCount] := Stored;
      Inc(FCount);
    end;
  finally
    FLock.Leave;
  end;
end;

function TPrintAgentDiagnostics.Count: Integer;
begin
  FLock.Enter;
  try
    Result := FCount;
  finally
    FLock.Leave;
  end;
end;

function TPrintAgentDiagnostics.EventAt(Index: Integer): TAgentDiagnosticEvent;
begin
  FLock.Enter;
  try
    if (Index < 0) or (Index >= FCount) then
      raise Exception.Create('Diagnostic event index is out of range.');
    Result := FEvents[Index];
  finally
    FLock.Leave;
  end;
end;

procedure TPrintAgentDiagnostics.Clear;
begin
  FLock.Enter;
  try
    FCount := 0;
    SetLength(FEvents, 0);
  finally
    FLock.Leave;
  end;
end;

end.

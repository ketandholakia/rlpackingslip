unit RL.PrintAgentPorts;

interface

uses
  System.SysUtils,
  System.DateUtils,
  System.SyncObjs,
  RL.PrintAgent,
  RL.PrintBackend,
  RL.PrintRecovery;

type
  TAgentQueueCapability = (
    aqcHeartbeat,
    aqcGateInspection,
    aqcAgentRegistration,
    aqcAttemptStatus,
    aqcOwnershipRelease,
    aqcSubmissionIdentity
  );

  TAgentQueueCapabilities = set of TAgentQueueCapability;

  TAgentStartupStatus = (
    assClean,
    assQueueHeld,
    assRecoveryRequired,
    assContractGap,
    assUnavailable
  );

  TAgentStartupInspection = record
    Status: TAgentStartupStatus;
    RecoveryCount: Integer;
    Detail: string;
  end;

  IPrintAgentQueueConnection = interface(IPrintAgentQueuePort)
    ['{7D6C4C69-2432-46D6-942B-4F4AC80E1B01}']
    procedure PublishHeartbeat(Generation: Int64);
    function ProbeClaim(Generation: Int64): TClaimProbeResult;
    function InspectStartup(Generation: Int64): TAgentStartupInspection;
    function SupportedCapabilities: TAgentQueueCapabilities;
    function QueueContractDetail: string;
  end;

  IPrintAgentQueueConnectionFactory = interface
    ['{D1E98F85-6D68-4CC9-8737-2E1D2D3C2A11}']
    function Open: IPrintAgentQueueConnection;
  end;

  IPrintAgentCancellation = interface
    ['{C7AB75C9-C0E8-4D51-8F78-8C2C1A4DDE12}']
    procedure Request;
    function IsRequested: Boolean;
    function WaitCancelled(Milliseconds: Integer): Boolean;
  end;

  IPrintAgentDelay = interface
    ['{A4CF07B6-6C9A-4EF2-9C68-B2DD9B7E8C13}']
    // Returns True when the delay elapsed; False when cancellation interrupted it.
    function Wait(Milliseconds: Integer;
      const Cancellation: IPrintAgentCancellation): Boolean;
  end;

  TPrintAgentCancellation = class(TInterfacedObject, IPrintAgentCancellation)
  private
    FLock: TCriticalSection;
    FSignal: TEvent;
    FRequested: Boolean;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Request;
    function IsRequested: Boolean;
    function WaitCancelled(Milliseconds: Integer): Boolean;
  end;

  TEventAgentDelay = class(TInterfacedObject, IPrintAgentDelay)
  public
    function Wait(Milliseconds: Integer;
      const Cancellation: IPrintAgentCancellation): Boolean;
  end;

  TSystemUtcClock = class(TInterfacedObject, IPrinterClock)
  public
    function NowUtc: TDateTime;
  end;

implementation

function TSystemUtcClock.NowUtc: TDateTime;
begin
  Result := TTimeZone.Local.ToUniversalTime(Now);
end;

constructor TPrintAgentCancellation.Create;
begin
  inherited Create;
  FLock := TCriticalSection.Create;
  FSignal := TEvent.Create(nil, True, False, '');
end;

destructor TPrintAgentCancellation.Destroy;
begin
  FSignal.Free;
  FLock.Free;
  inherited;
end;

procedure TPrintAgentCancellation.Request;
begin
  FLock.Enter;
  try
    FRequested := True;
    FSignal.SetEvent;
  finally
    FLock.Leave;
  end;
end;

function TPrintAgentCancellation.IsRequested: Boolean;
begin
  FLock.Enter;
  try
    Result := FRequested;
  finally
    FLock.Leave;
  end;
end;

function TPrintAgentCancellation.WaitCancelled(Milliseconds: Integer): Boolean;
begin
  if Milliseconds <= 0 then Exit(IsRequested);
  Result := FSignal.WaitFor(Milliseconds) = wrSignaled;
end;

function TEventAgentDelay.Wait(Milliseconds: Integer;
  const Cancellation: IPrintAgentCancellation): Boolean;
var
  Timer: TEvent;
begin
  if (Cancellation <> nil) and Cancellation.IsRequested then Exit(False);
  if Milliseconds <= 0 then Exit(True);
  if Cancellation <> nil then
  begin
    Result := not Cancellation.WaitCancelled(Milliseconds);
    Exit;
  end;
  // Wait on a non-signaled event rather than using a Sleep loop.
  Timer := TEvent.Create(nil, True, False, '');
  try
    Result := Timer.WaitFor(Milliseconds) = wrTimeout;
  finally
    Timer.Free;
  end;
end;

end.

unit RL.PhysicalTestPrintBackend;

// Composition for the supervised physical test print path. This unit is the
// only production code that builds the real Windows print backend, and it does
// so only while a physical test gate accepts the attempt: the provider resolves
// one backend per attempt from the hash-verified frozen profile carried by the
// protected queue read, and the discovery runner bounds the read-only Windows
// discovery work with the configured attempt budgets. Only the supervised
// --test-agent start wires this provider; the production composition wires no
// backend at all and stays disabled.

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.Classes,
  RL.PrintBackend,
  RL.PrinterProfile,
  RL.PrinterPlatform,
  RL.PhysicalTestMode,
  RL.PrintRecovery,
  RL.WindowsPrintBackend;

type
  // Alias so the supervised start can hold the runner interface without
  // referencing the Windows print backend unit directly.
  IPhysicalTestDiscoveryRunner = IDiscoveryRunner;

  // Supplies the physical test backend for one claimed attempt. The backend is
  // built from the frozen printer profile that the protected queue read already
  // hash-verified, so a refusal here is a safe pre-authorization failure.
  TPhysicalTestBackendProvider = class(TInterfacedObject, IPhysicalTestBackendProvider)
  private
    FGate: IPhysicalTestGate;
    FClock: IPrinterClock;
    FHostIdentity: string;
    FPreOpenJobBudgetMs: Integer;
    FRecheckBudgetMs: Integer;
    FRunner: IDiscoveryRunner;
  public
    constructor Create(const Gate: IPhysicalTestGate; const Clock: IPrinterClock;
      const HostIdentity: string; PreOpenJobBudgetMs, RecheckBudgetMs: Integer;
      const Runner: IDiscoveryRunner);
    function ResolveBackend(const Claim: TQueueClaim;
      const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
      out Detail: string): Boolean;
  end;

  // Runs bounded discovery operations on detached worker threads. An operation
  // that misses its budget is abandoned, never joined, and finishes or dies
  // with the process; WaitForIdle observes pending operations only.
  TPhysicalTestDiscoveryRunner = class(TInterfacedObject, IDiscoveryRunner)
  private
    FPending: Integer;
    FIdle: TEvent;
    procedure OperationSettled;
  public
    constructor Create;
    destructor Destroy; override;
    procedure Run(const Operation: TProc; BudgetMs: Integer;
      out Completed: Boolean);
    function WaitForIdle(TimeoutMs: Integer): Boolean;
  end;

implementation

uses
  RL.WindowsPrintApi;

type
  TRunnerCompletion = class(TInterfacedObject)
  private
    FEvent: TEvent;
  public
    constructor Create;
    destructor Destroy; override;
    property Event: TEvent read FEvent;
  end;

// TPhysicalTestBackendProvider

constructor TPhysicalTestBackendProvider.Create(const Gate: IPhysicalTestGate;
  const Clock: IPrinterClock; const HostIdentity: string;
  PreOpenJobBudgetMs, RecheckBudgetMs: Integer; const Runner: IDiscoveryRunner);
begin
  inherited Create;
  if Gate = nil then
    raise EPhysicalTestRefused.Create('TEST_BACKEND_PROVIDER',
      'A physical test backend provider requires the physical test gate.');
  if Clock = nil then
    raise EPhysicalTestRefused.Create('TEST_BACKEND_PROVIDER',
      'A physical test backend provider requires an injectable clock.');
  if ((PreOpenJobBudgetMs > 0) or (RecheckBudgetMs > 0)) and (Runner = nil) then
    raise EPhysicalTestRefused.Create('TEST_BACKEND_PROVIDER',
      'A bounded physical test discovery requires a discovery runner.');
  FGate := Gate;
  FClock := Clock;
  FHostIdentity := HostIdentity;
  FPreOpenJobBudgetMs := PreOpenJobBudgetMs;
  FRecheckBudgetMs := RecheckBudgetMs;
  FRunner := Runner;
end;

function TPhysicalTestBackendProvider.ResolveBackend(const Claim: TQueueClaim;
  const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
  out Detail: string): Boolean;
var
  Session: TPhysicalTestSession;
  Approval: TPrinterConnectionApproval;
  Profile: TPrinterProfile;
  Options: TWindowsPrintBackendOptions;
begin
  Backend := nil;
  Detail := '';
  Result := False;
  try
    Session := FGate.SessionSnapshot;
    Approval := PrinterConnectionApprovalFromSession(Session);
    try
      Profile := ReadPrinterProfile(Material.ProfileJSON);
    except
      on E: Exception do
      begin
        Detail := 'The frozen printer profile could not be read: ' + E.Message;
        Exit;
      end;
    end;
    if (Profile.ProfileID <> Claim.ProfileID) or
       (Profile.Revision <> Claim.ProfileRevision) or
       (not SameText(Profile.QueueName, Claim.QueueName)) then
    begin
      Detail := 'The frozen printer profile does not match the claimed printer binding.';
      Exit;
    end;
    if not SameText(Profile.Backend, PrinterBackendWindows) then
    begin
      Detail := 'Only the Windows driver path is approved for physical test printing.';
      Exit;
    end;
    if not Profile.Qualified then
    begin
      Detail := 'The frozen printer profile is not marked qualified.';
      Exit;
    end;
    Options := Default(TWindowsPrintBackendOptions);
    Options.HardwareApisEnabled := True;
    Options.ApprovedProfileID := Claim.ProfileID;
    Options.ApprovedRevision := Claim.ProfileRevision;
    Options.HostIdentity := FHostIdentity;
    Options.ConnectionApproval := Approval;
    Options.PreOpenJobBudgetMs := FPreOpenJobBudgetMs;
    Options.RecheckBudgetMs := FRecheckBudgetMs;
    Options.Runner := FRunner;
    Backend := TWindowsPrintBackend.Create(Profile, TWin32PrintApi.Create,
      FClock, Options);
    Result := True;
  except
    on E: Exception do
    begin
      Backend := nil;
      Detail := 'The physical test backend could not be prepared: ' + E.Message;
      Result := False;
    end;
  end;
end;

// TPhysicalTestDiscoveryRunner

constructor TPhysicalTestDiscoveryRunner.Create;
begin
  inherited Create;
  FPending := 0;
  FIdle := TEvent.Create(nil, True, True, '');
end;

destructor TPhysicalTestDiscoveryRunner.Destroy;
begin
  // Abandoned operations are never joined here; they terminate with the
  // process. The idle event is freed when no operation is pending.
  FIdle.Free;
  inherited;
end;

procedure TPhysicalTestDiscoveryRunner.OperationSettled;
begin
  TMonitor.Enter(Self);
  try
    Dec(FPending);
    if FPending <= 0 then
    begin
      FPending := 0;
      FIdle.SetEvent;
    end;
  finally
    TMonitor.Exit(Self);
  end;
end;

procedure TPhysicalTestDiscoveryRunner.Run(const Operation: TProc;
  BudgetMs: Integer; out Completed: Boolean);
var
  Completion: TRunnerCompletion;
  KeepRunner: IInterface;
begin
  if not Assigned(Operation) then
    raise Exception.Create('A discovery operation is required.');
  if BudgetMs <= 0 then
  begin
    Operation;
    Completed := True;
    Exit;
  end;
  // The completion event is owned by a counted object shared with the worker,
  // so an abandoned worker can signal and release it after the caller left.
  Completion := TRunnerCompletion.Create;
  TMonitor.Enter(Self);
  try
    Inc(FPending);
    FIdle.ResetEvent;
  finally
    TMonitor.Exit(Self);
  end;
  // The worker may settle after the caller released its references, so the
  // closure holds a counted interface reference that keeps the runner alive.
  KeepRunner := Self;
  TThread.CreateAnonymousThread(
    procedure
    begin
      try
        if KeepRunner = nil then Exit;
        Operation;
      finally
        Completion.Event.SetEvent;
        OperationSettled;
      end;
    end).Start;
  Completed := Completion.Event.WaitFor(BudgetMs) = wrSignaled;
end;

function TPhysicalTestDiscoveryRunner.WaitForIdle(TimeoutMs: Integer): Boolean;
begin
  Result := FIdle.WaitFor(TimeoutMs) = wrSignaled;
end;

// TRunnerCompletion

constructor TRunnerCompletion.Create;
begin
  inherited Create;
  FEvent := TEvent.Create(nil, True, False, '');
end;

destructor TRunnerCompletion.Destroy;
begin
  FEvent.Free;
  inherited;
end;

end.

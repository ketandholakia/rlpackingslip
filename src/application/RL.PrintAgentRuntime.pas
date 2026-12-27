unit RL.PrintAgentRuntime;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  RL.PrintAgent,
  RL.PrintAgentConfig,
  RL.PrintAgentDiagnostics,
  RL.PrintAgentLifecycle,
  RL.PrintAgentPorts,
  RL.PrintAgentQueueContract,
  RL.PrintAgentStatus,
  RL.PrintBackend,
  RL.PrintRecovery,
  RL.PhysicalTestMode;

type
  EPrintAgentRuntime = class(Exception);

  TAgentStartOutcome = (
    asoNotStarted,
    asoReady,
    asoBackendUnavailable,
    asoContractGap,
    asoRecoveryRequired,
    asoQueueHeld,
    asoConfigError,
    asoAlreadyRunning,
    asoDisconnected,
    asoFaulted,
    asoTestModeRefused
  );

  TAgentIterationOutcome = (
    aioIdle,
    aioNoCandidate,
    aioProcessed,
    aioQueueHeld,
    aioRecoveryRequired,
    aioContractGap,
    aioBackendUnavailable,
    aioDisconnected,
    aioStopped,
    aioFaulted,
    aioTestModeRefused
  );

  TAgentIterationResult = record
    Outcome: TAgentIterationOutcome;
    Attempt: TPrintAttemptResult;
    State: TAgentLifecycleState;
    Detail: string;
  end;

  TPrintAgentRuntime = class
  private
    FConfiguration: TAgentConfiguration;
    FHostLock: IPrintAgentHostLock;
    FQueueFactory: IPrintAgentQueueConnectionFactory;
    FBackend: IPrinterBackend;
    FClock: IPrinterClock;
    FDiagnostics: IPrintAgentDiagnostics;
    FDelay: IPrintAgentDelay;
    FPhysicalTestGate: IPhysicalTestGate;
    FBackendProvider: IPhysicalTestBackendProvider;
    FCancellation: IPrintAgentCancellation;
    FStatus: TPrintAgentStatusTracker;
    FLifecycle: TPrintAgentLifecycle;
    FLease: IPrintAgentLease;
    FConnection: IPrintAgentQueueConnection;
    FProcessor: TPrintAttemptProcessor;
    FThread: TThread;
    FWorkerDone: TEvent;
    FLastHeartbeatUtc: TDateTime;
    FStartOutcome: TAgentStartOutcome;
    FStarted, FStopping, FShutdownTimeout, FReconnecting: Boolean;
    FConflictCount: Integer;
    procedure SetState(ToState: TAgentLifecycleState);
    procedure Publish(Kind: TAgentDiagnosticKind; const Code, MessageText: string;
      const CorrelationId: string = '');
    procedure ReleaseSession;
    procedure ReleaseRuntimeResources;
    procedure ReleaseFailedSession;
    function ResolveStartupError(Kind: TQueueErrorKind; const Detail: string): TAgentStartOutcome;
    function EstablishSession: TAgentStartOutcome;
    function ReconnectSession: TAgentIterationResult;
    function ReinspectQueue(AttemptSelected: Boolean): TAgentIterationOutcome;
    function RunPausedIteration: TAgentIterationResult;
    function HeartbeatDue(const NowUtc: TDateTime): Boolean;
    function HeartbeatExpired(const NowUtc: TDateTime): Boolean;
    procedure PublishHeartbeatOrFail(out Failed: Boolean; out Outcome: TAgentIterationResult);
    procedure ApplyAttemptResult(const Attempt: TPrintAttemptResult;
      var Result: TAgentIterationResult);
    procedure RunLoop;
    function GetState: TAgentLifecycleState;
    function BackendPresent: Boolean;
  public
    constructor Create(const Configuration: TAgentConfiguration;
      const HostLock: IPrintAgentHostLock; const QueueFactory: IPrintAgentQueueConnectionFactory;
      const Backend: IPrinterBackend; const Clock: IPrinterClock;
      const Diagnostics: IPrintAgentDiagnostics = nil; const Delay: IPrintAgentDelay = nil;
      const PhysicalTestGate: IPhysicalTestGate = nil;
      const BackendProvider: IPhysicalTestBackendProvider = nil);
    destructor Destroy; override;
    function Start: TAgentStartOutcome;
    procedure StartBackground;
    function RunSingleIteration: TAgentIterationResult;
    procedure Stop;
    function StatusSnapshot: TAgentStatusSnapshot;
    property State: TAgentLifecycleState read GetState;
    property StartOutcome: TAgentStartOutcome read FStartOutcome;
    property ShutdownTimeout: Boolean read FShutdownTimeout;
  end;

function AgentStartOutcomeCode(Outcome: TAgentStartOutcome): string;
function AgentIterationOutcomeCode(Outcome: TAgentIterationOutcome): string;

implementation

const
  // Lock collisions and denied gate access share one error kind. Tolerate a
  // short run of them, then stop for operator review.
  MaxConsecutiveConflicts = 5;

function AgentStartOutcomeCode(Outcome: TAgentStartOutcome): string;
const
  Codes: array[TAgentStartOutcome] of string = (
    'NOT_STARTED', 'READY', 'BACKEND_UNAVAILABLE', 'CONTRACT_GAP',
    'RECOVERY_REQUIRED', 'QUEUE_HELD', 'CONFIGURATION_ERROR',
    'ALREADY_RUNNING', 'DISCONNECTED', 'FAULTED', 'TEST_PRINTING_REFUSED'
  );
begin
  Result := Codes[Outcome];
end;

function AgentIterationOutcomeCode(Outcome: TAgentIterationOutcome): string;
const
  Codes: array[TAgentIterationOutcome] of string = (
    'IDLE', 'NO_CANDIDATE', 'PROCESSED', 'QUEUE_HELD', 'RECOVERY_REQUIRED',
    'CONTRACT_GAP', 'BACKEND_UNAVAILABLE', 'DISCONNECTED', 'STOPPED', 'FAULTED',
    'TEST_PRINTING_REFUSED'
  );
begin
  Result := Codes[Outcome];
end;

constructor TPrintAgentRuntime.Create(const Configuration: TAgentConfiguration;
  const HostLock: IPrintAgentHostLock; const QueueFactory: IPrintAgentQueueConnectionFactory;
  const Backend: IPrinterBackend; const Clock: IPrinterClock;
  const Diagnostics: IPrintAgentDiagnostics; const Delay: IPrintAgentDelay;
  const PhysicalTestGate: IPhysicalTestGate;
  const BackendProvider: IPhysicalTestBackendProvider);
begin
  inherited Create;
  if (HostLock = nil) or (QueueFactory = nil) or (Clock = nil) then
    raise EPrintAgentRuntime.Create('The print agent runtime requires host lock, queue factory and clock.');
  FConfiguration := Configuration;
  FHostLock := HostLock;
  FQueueFactory := QueueFactory;
  FBackend := Backend;
  FClock := Clock;
  FDiagnostics := Diagnostics;
  FPhysicalTestGate := PhysicalTestGate;
  // A physical test backend provider is only meaningful under the physical
  // test gate; an unaccompanied provider is ignored and startup reports the
  // backend as unavailable (fail closed).
  if (BackendProvider <> nil) and (PhysicalTestGate <> nil) then
    FBackendProvider := BackendProvider;
  if Delay = nil then FDelay := TEventAgentDelay.Create
  else FDelay := Delay;
  FCancellation := TPrintAgentCancellation.Create;
  FStatus := TPrintAgentStatusTracker.Create;
  FLifecycle := TPrintAgentLifecycle.Create;
  FStartOutcome := asoNotStarted;
  FStarted := False;
  FStopping := False;
  FShutdownTimeout := False;
  FLastHeartbeatUtc := 0;
end;

destructor TPrintAgentRuntime.Destroy;
begin
  try
    Stop;
  except
    // Destructor cleanup must not surface a shutdown reporting error.
  end;
  if FThread <> nil then
  begin
    // A bounded shutdown timed out while the worker still owns runtime state.
    // Do not free memory or OS handles that the worker may still access; the
    // process reclaims them and a later explicit Stop can still join if the
    // worker eventually settles. Never forcibly terminate the worker here.
    Exit;
  end;
  FProcessor.Free;
  FLifecycle.Free;
  FStatus.Free;
  inherited;
end;

function TPrintAgentRuntime.GetState: TAgentLifecycleState;
begin
  Result := FLifecycle.State;
end;

// The production backend is configured directly; the supervised physical test
// path supplies its backend per attempt through the provider. Both count as a
// present backend for startup and iteration guarding.
function TPrintAgentRuntime.BackendPresent: Boolean;
begin
  Result := (FBackend <> nil) or (FBackendProvider <> nil);
end;

procedure TPrintAgentRuntime.SetState(ToState: TAgentLifecycleState);
begin
  if FLifecycle.State = ToState then Exit;
  if FLifecycle.TryTransition(ToState) then
    FStatus.SetLifecycle(ToState, FClock.NowUtc)
  else if FLifecycle.TryTransition(alsFaulted) then
    FStatus.SetLifecycle(alsFaulted, FClock.NowUtc);
end;

procedure TPrintAgentRuntime.Publish(Kind: TAgentDiagnosticKind; const Code,
  MessageText, CorrelationId: string);
var
  Event: TAgentDiagnosticEvent;
begin
  FStatus.RecordDiagnostic(Code, MessageText);
  if FDiagnostics = nil then Exit;
  Event := Default(TAgentDiagnosticEvent);
  Event.Utc := FClock.NowUtc;
  Event.Kind := Kind;
  Event.LifecycleState := AgentLifecycleStateCode(FLifecycle.State);
  Event.CorrelationId := CorrelationId;
  Event.Code := Code;
  Event.Message := MessageText;
  FDiagnostics.Publish(Event);
end;

procedure TPrintAgentRuntime.ReleaseSession;
begin
  FProcessor.Free;
  FProcessor := nil;
  FConnection := nil;
end;

procedure TPrintAgentRuntime.ReleaseRuntimeResources;
begin
  ReleaseSession;
  FLease := nil;
end;

procedure TPrintAgentRuntime.ReleaseFailedSession;
begin
  // A running worker keeps host ownership between reconnect attempts.
  if FReconnecting then ReleaseSession
  else ReleaseRuntimeResources;
end;

function TPrintAgentRuntime.ResolveStartupError(Kind: TQueueErrorKind;
  const Detail: string): TAgentStartOutcome;
begin
  if FReconnecting and (Kind = qekConflict) then
  begin
    Inc(FConflictCount);
    if FConflictCount <= MaxConsecutiveConflicts then
    begin
      SetState(alsDisconnected);
      Publish(adkConnectivity, 'RECONNECT_CONFLICT', Detail);
      ReleaseFailedSession;
      Exit(asoDisconnected);
    end;
  end;
  case Kind of
    qekContractGap:
      begin
        SetState(alsContractGap);
        FStatus.SetContractGap(Detail, FClock.NowUtc);
        Publish(adkContractGap, 'CONTRACT_GAP', Detail);
        ReleaseFailedSession;
        Result := asoContractGap;
      end;
    qekHeld:
      begin
        SetState(alsPaused);
        FStatus.SetQueueFlags(True, False);
        Publish(adkQueueHold, 'QUEUE_HELD', Detail);
        ReleaseFailedSession;
        Result := asoQueueHeld;
      end;
    // The heartbeat is the only write here, so an unconfirmed commit is an outage.
    qekUnavailable, qekCommitUnknown:
      begin
        SetState(alsDisconnected);
        Publish(adkConnectivity, 'STARTUP_UNAVAILABLE', Detail);
        ReleaseFailedSession;
        Result := asoDisconnected;
      end;
  else
    begin
      SetState(alsRecoveryRequired);
      FStatus.SetQueueFlags(False, True);
      Publish(adkRecoveryRequired, 'STARTUP_RECOVERY_REQUIRED', Detail);
      ReleaseFailedSession;
      Result := asoRecoveryRequired;
    end;
  end;
end;

function TPrintAgentRuntime.EstablishSession: TAgentStartOutcome;
var
  Inspect: TAgentStartupInspection;
  Missing: TAgentQueueCapabilities;
begin
  SetState(alsConnecting);
  try
    FConnection := FQueueFactory.Open;
  except
    on E: EPrintQueueError do
    begin
      Exit(ResolveStartupError(E.Kind, E.Message));
    end;
    on E: Exception do
    begin
      SetState(alsDisconnected);
      Publish(adkConnectivity, 'CONNECTION_FAILED', 'The queue connection could not be opened.');
      ReleaseFailedSession;
      Exit(asoDisconnected);
    end;
  end;
  if FConnection = nil then
  begin
    SetState(alsDisconnected);
    Publish(adkConnectivity, 'CONNECTION_FAILED', 'The queue connection is unavailable.');
    ReleaseFailedSession;
    Exit(asoDisconnected);
  end;

  SetState(alsAuthenticating);
  Missing := RequiredAgentCapabilities - FConnection.SupportedCapabilities;
  SetState(alsRegistering);
  if Missing <> [] then
  begin
    FStatus.SetContractGap(FConnection.QueueContractDetail + '; ' + AgentQueueContractGaps,
      FClock.NowUtc);
    SetState(alsContractGap);
    Publish(adkContractGap, 'CONTRACT_GAP',
      'The protected queue surface lacks required agent capabilities: ' +
      FConnection.QueueContractDetail);
    ReleaseFailedSession;
    Exit(asoContractGap);
  end;

  try
    Inspect := FConnection.InspectStartup(FConfiguration.Generation);
  except
    on E: EPrintQueueError do
    begin
      Exit(ResolveStartupError(E.Kind, E.Message));
    end;
    on E: Exception do
    begin
      Exit(ResolveStartupError(qekUnavailable, 'Startup inspection failed.'));
    end;
  end;
  case Inspect.Status of
    assContractGap:
      begin
        FStatus.SetContractGap(Inspect.Detail, FClock.NowUtc);
        SetState(alsContractGap);
        Publish(adkContractGap, 'CONTRACT_GAP', Inspect.Detail);
        ReleaseFailedSession;
        Exit(asoContractGap);
      end;
    assRecoveryRequired:
      begin
        SetState(alsRecoveryRequired);
        FStatus.SetQueueFlags(False, True);
        Publish(adkRecoveryRequired, 'STARTUP_RECOVERY_REQUIRED',
          'Startup recovery requires operator review: ' + Inspect.Detail);
        ReleaseFailedSession;
        Exit(asoRecoveryRequired);
      end;
    assQueueHeld:
      begin
        try
          FConnection.PublishHeartbeat(FConfiguration.Generation);
        except
          on E: Exception do
          begin
            Exit(ResolveStartupError(qekUnavailable, 'Heartbeat while held failed.'));
          end;
        end;
        FLastHeartbeatUtc := FClock.NowUtc;
        FStatus.RecordHeartbeat(FLastHeartbeatUtc);
        FConflictCount := 0;
        SetState(alsPaused);
        FStatus.SetQueueFlags(True, False);
        Publish(adkQueueHold, 'QUEUE_HELD', Inspect.Detail);
        // A reconnected worker keeps the session so it can watch for release.
        if not FReconnecting then ReleaseRuntimeResources;
        Exit(asoQueueHeld);
      end;
    assUnavailable:
      begin
        Exit(ResolveStartupError(qekUnavailable, Inspect.Detail));
      end;
  end;

  try
    FConnection.PublishHeartbeat(FConfiguration.Generation);
  except
    on E: EPrintQueueError do
    begin
      Exit(ResolveStartupError(E.Kind, E.Message));
    end;
    on E: Exception do
    begin
      Exit(ResolveStartupError(qekUnavailable, 'Initial heartbeat failed.'));
    end;
  end;
  FLastHeartbeatUtc := FClock.NowUtc;
  FStatus.RecordHeartbeat(FLastHeartbeatUtc);
  FProcessor := TPrintAttemptProcessor.Create(FConnection, FBackend, FClock, nil, nil,
    FPhysicalTestGate, FBackendProvider);
  FConflictCount := 0;
  FStatus.SetQueueFlags(False, False);
  SetState(alsReady);
  FStatus.SetBackend(True, 'BACKEND_PRESENT', FClock.NowUtc);
  if FReconnecting then
    Publish(adkConnectivity, 'RECONNECTED', 'Queue session was verified again after an interruption.')
  else
    Publish(adkStartup, 'READY', 'Print agent is registered and ready.');
  Result := asoReady;
end;

function TPrintAgentRuntime.ReconnectSession: TAgentIterationResult;
begin
  Result := Default(TAgentIterationResult);
  if FLifecycle.State = alsPaused then SetState(alsDisconnected);
  ReleaseSession;
  if FLease = nil then FLease := FHostLock.TryAcquire;
  if FLease = nil then
  begin
    Result.Outcome := aioDisconnected;
    Result.State := FLifecycle.State;
    Result.Detail := 'A print agent already owns this host.';
    Publish(adkConnectivity, 'ALREADY_RUNNING', Result.Detail);
    Exit;
  end;
  // EstablishSession repeats the full startup inspection, so an attempt left in
  // flight by the lost session stops the worker for review and is never resent.
  FReconnecting := True;
  try
    case EstablishSession of
      asoReady: Result.Outcome := aioIdle;
      asoQueueHeld: Result.Outcome := aioQueueHeld;
      asoContractGap: Result.Outcome := aioContractGap;
      asoRecoveryRequired: Result.Outcome := aioRecoveryRequired;
      asoDisconnected: Result.Outcome := aioDisconnected;
    else
      Result.Outcome := aioFaulted;
    end;
  finally
    FReconnecting := False;
  end;
  Result.State := FLifecycle.State;
end;

function TPrintAgentRuntime.ReinspectQueue(AttemptSelected: Boolean): TAgentIterationOutcome;
var
  Inspect: TAgentStartupInspection;
begin
  Inspect := Default(TAgentStartupInspection);
  try
    Inspect := FConnection.InspectStartup(FConfiguration.Generation);
  except
    on E: EPrintQueueError do
    begin
      Inspect.Detail := E.Message;
      case E.Kind of
        qekContractGap: Inspect.Status := assContractGap;
        qekHeld: Inspect.Status := assQueueHeld;
        qekUnavailable: Inspect.Status := assUnavailable;
      else
        Inspect.Status := assRecoveryRequired;
        if (E.Kind = qekConflict) and not AttemptSelected then
        begin
          Inc(FConflictCount);
          if FConflictCount <= MaxConsecutiveConflicts then
          begin
            Publish(adkQueueHold, 'QUEUE_INSPECTION_BUSY', E.Message);
            if FLifecycle.State = alsPaused then Exit(aioQueueHeld);
            SetState(alsReady);
            Exit(aioIdle);
          end;
        end;
      end;
    end;
    on E: Exception do
    begin
      Inspect.Status := assUnavailable;
      Inspect.Detail := 'Queue inspection failed.';
    end;
  end;
  // An attempt was already selected: only a confirmed hold is a safe pause.
  if AttemptSelected and (Inspect.Status = assClean) then
    Inspect.Status := assRecoveryRequired;
  case Inspect.Status of
    assClean:
      begin
        if FProcessor = nil then
          FProcessor := TPrintAttemptProcessor.Create(FConnection, FBackend, FClock, nil, nil,
            FPhysicalTestGate, FBackendProvider);
        FStatus.SetQueueFlags(False, False);
        if FLifecycle.State = alsPaused then
        begin
          FConflictCount := 0;
          FStatus.SetBackend(True, 'BACKEND_PRESENT', FClock.NowUtc);
          Publish(adkQueueHold, 'QUEUE_RESUMED', 'The queue hold was released.');
        end;
        SetState(alsReady);
        Result := aioIdle;
      end;
    assQueueHeld:
      begin
        FConflictCount := 0;
        if FLifecycle.State <> alsPaused then
          Publish(adkQueueHold, 'QUEUE_HELD', Inspect.Detail);
        SetState(alsPaused);
        FStatus.SetQueueFlags(True, False);
        Result := aioQueueHeld;
      end;
    assContractGap:
      begin
        SetState(alsContractGap);
        FStatus.SetContractGap(Inspect.Detail, FClock.NowUtc);
        Publish(adkContractGap, 'CONTRACT_GAP', Inspect.Detail);
        Result := aioContractGap;
      end;
    assUnavailable:
      begin
        SetState(alsDisconnected);
        Publish(adkConnectivity, 'QUEUE_UNAVAILABLE', Inspect.Detail);
        Result := aioDisconnected;
      end;
  else
    begin
      SetState(alsRecoveryRequired);
      FStatus.SetQueueFlags(False, True);
      Publish(adkRecoveryRequired, 'QUEUE_RECOVERY_REQUIRED', Inspect.Detail);
      Result := aioRecoveryRequired;
    end;
  end;
end;

function TPrintAgentRuntime.RunPausedIteration: TAgentIterationResult;
var
  Failed: Boolean;
begin
  if FConnection = nil then Exit(ReconnectSession);
  PublishHeartbeatOrFail(Failed, Result);
  if not Failed then Result.Outcome := ReinspectQueue(False);
  Result.State := FLifecycle.State;
end;

function TPrintAgentRuntime.Start: TAgentStartOutcome;
begin
  if FStarted then Exit(FStartOutcome);
  FStarted := True;
  FStopping := False;
  FStatus.SetIdentity(FConfiguration.AgentIdentity, FConfiguration.HostIdentity,
    FConfiguration.DatabaseProfile.RestoreEpoch, FConfiguration.Generation);
  SetState(alsStarting);
  Publish(adkLifecycle, 'STARTING', 'Print agent start requested.');
  try
    ValidateAgentConfiguration(FConfiguration);
  except
    on E: Exception do
    begin
      FStatus.SetIdentity(FConfiguration.AgentIdentity, FConfiguration.HostIdentity,
        FConfiguration.DatabaseProfile.RestoreEpoch, FConfiguration.Generation);
      SetState(alsFaulted);
      Publish(adkConfigurationError, 'CONFIGURATION_ERROR', E.Message);
      FStartOutcome := asoConfigError;
      Exit(asoConfigError);
    end;
  end;
  FStatus.SetIdentity(FConfiguration.AgentIdentity, FConfiguration.HostIdentity,
    FConfiguration.DatabaseProfile.RestoreEpoch, FConfiguration.Generation);
  SetState(alsInitializing);
  if FPhysicalTestGate <> nil then
  begin
    try
      FPhysicalTestGate.CheckBeforeClaim;
    except
      on E: EPhysicalTestRefused do
      begin
        SetState(alsRecoveryRequired);
        FStatus.SetQueueFlags(False, True);
        Publish(adkRecoveryRequired, 'TEST_PRINTING_REFUSED', E.Message);
        FStartOutcome := asoTestModeRefused;
        Exit(asoTestModeRefused);
      end;
    end;
  end;
  if not BackendPresent then
  begin
    SetState(alsBackendUnavailable);
    FStatus.SetBackend(False, 'WINDOWS_PRINTER_BACKEND_NOT_IMPLEMENTED', FClock.NowUtc);
    Publish(adkBackendUnavailable, 'BACKEND_UNAVAILABLE',
      'No qualified production printer backend is available; submission is disabled.');
    FStartOutcome := asoBackendUnavailable;
    Exit(asoBackendUnavailable);
  end;

  FLease := FHostLock.TryAcquire;
  if FLease = nil then
  begin
    SetState(alsFaulted);
    Publish(adkStartup, 'ALREADY_RUNNING', 'A print agent already owns this host.');
    FStartOutcome := asoAlreadyRunning;
    Exit(asoAlreadyRunning);
  end;
  FStartOutcome := EstablishSession;
  Result := FStartOutcome;
end;

function TPrintAgentRuntime.HeartbeatDue(const NowUtc: TDateTime): Boolean;
begin
  Result := (FLastHeartbeatUtc = 0) or
    ((NowUtc - FLastHeartbeatUtc) * MSecsPerDay >= FConfiguration.HeartbeatIntervalMs);
end;

function TPrintAgentRuntime.HeartbeatExpired(const NowUtc: TDateTime): Boolean;
begin
  Result := (FLastHeartbeatUtc = 0) or
    ((NowUtc - FLastHeartbeatUtc) * MSecsPerDay > FConfiguration.HeartbeatStaleMs);
end;

procedure TPrintAgentRuntime.PublishHeartbeatOrFail(out Failed: Boolean;
  out Outcome: TAgentIterationResult);
var
  NowUtc: TDateTime;
begin
  Failed := False;
  Outcome := Default(TAgentIterationResult);
  NowUtc := FClock.NowUtc;
  if not HeartbeatDue(NowUtc) then Exit;
  try
    FConnection.PublishHeartbeat(FConfiguration.Generation);
    FLastHeartbeatUtc := FClock.NowUtc;
    FStatus.RecordHeartbeat(FLastHeartbeatUtc);
    Publish(adkHeartbeat, 'HEARTBEAT', 'Agent heartbeat published.', '');
  except
    on E: EPrintQueueError do
    begin
      Failed := True;
      Outcome.State := FLifecycle.State;
      Outcome.Detail := E.Message;
      case E.Kind of
        qekContractGap:
          begin
            SetState(alsContractGap);
            FStatus.SetContractGap(E.Message, FClock.NowUtc);
            Outcome.Outcome := aioContractGap;
          end;
        qekHeld:
          begin
            SetState(alsPaused);
            FStatus.SetQueueFlags(True, False);
            Outcome.Outcome := aioQueueHeld;
          end;
        // A heartbeat never changes an attempt, so an unconfirmed commit is safe
        // to treat as an outage; reconnecting repeats the startup inspection.
        qekUnavailable, qekCommitUnknown:
          begin
            SetState(alsDisconnected);
            Outcome.Outcome := aioDisconnected;
          end;
        qekConflict:
          begin
            Inc(FConflictCount);
            if FConflictCount > MaxConsecutiveConflicts then
            begin
              SetState(alsRecoveryRequired);
              FStatus.SetQueueFlags(False, True);
              Outcome.Outcome := aioRecoveryRequired;
            end
            else Outcome.Outcome := ReinspectQueue(False);
          end;
      else
        begin
          SetState(alsRecoveryRequired);
          FStatus.SetQueueFlags(False, True);
          Outcome.Outcome := aioRecoveryRequired;
        end;
      end;
      Publish(adkHeartbeat, 'HEARTBEAT_FAILED', 'The heartbeat could not be confirmed.');
    end;
    on E: Exception do
    begin
      Failed := True;
      SetState(alsDisconnected);
      Outcome.Outcome := aioDisconnected;
      Outcome.State := FLifecycle.State;
      Outcome.Detail := 'The heartbeat could not be confirmed.';
      Publish(adkHeartbeat, 'HEARTBEAT_FAILED', Outcome.Detail);
    end;
  end;
end;

procedure TPrintAgentRuntime.ApplyAttemptResult(const Attempt: TPrintAttemptResult;
  var Result: TAgentIterationResult);
var
  OutcomeText: string;
begin
  Result.Attempt := Attempt;
  FStatus.RecordAttempt(Attempt, FClock.NowUtc);
  OutcomeText := AttemptOutcomeCode(Attempt.Outcome);
  Result.Detail := Attempt.ErrorText;
  case Attempt.Outcome of
    paoNoCandidate:
      begin
        FConflictCount := 0;
        SetState(alsReady);
        Result.Outcome := aioNoCandidate;
        Publish(adkClaim, 'NO_CANDIDATE', 'No eligible print attempt.');
      end;
    paoSubmitted:
      begin
        FConflictCount := 0;
        SetState(alsReady);
        Result.Outcome := aioProcessed;
        Publish(adkSubmissionOutcome, 'SUBMITTED', 'Accepted spool receipt recorded; physical output remains separate.',
          IntToStr(Attempt.AttemptID));
      end;
    paoFailedSafe:
      begin
        FConflictCount := 0;
        SetState(alsReady);
        Result.Outcome := aioProcessed;
        Publish(adkSubmissionOutcome, 'FAILED_SAFE', 'Attempt rejected safely before external acceptance.',
          IntToStr(Attempt.AttemptID));
      end;
    paoUnknown:
      begin
        SetState(alsRecoveryRequired);
        FStatus.SetQueueFlags(True, True);
        Result.Outcome := aioRecoveryRequired;
        Publish(adkSubmissionOutcome, 'UNKNOWN', 'Submission outcome is unknown; queue recovery is required.',
          IntToStr(Attempt.AttemptID));
      end;
    paoClaimRejected:
      begin
        case Attempt.QueueErrorKind of
          qekContractGap:
            begin
              SetState(alsContractGap);
              FStatus.SetContractGap(Attempt.ErrorText, FClock.NowUtc);
              Result.Outcome := aioContractGap;
            end;
          qekHeld:
            begin
              SetState(alsPaused);
              FStatus.SetQueueFlags(True, False);
              Result.Outcome := aioQueueHeld;
            end;
          qekUnavailable:
            begin
              SetState(alsDisconnected);
              Result.Outcome := aioDisconnected;
            end;
          qekConflict:
            begin
              // The protected gate reports a hold as a denied operation, so
              // read the queue state before deciding what the refusal means.
              Inc(FConflictCount);
              Result.Outcome := ReinspectQueue(Attempt.Processed or
                (FConflictCount > MaxConsecutiveConflicts));
            end;
        else
          begin
            SetState(alsRecoveryRequired);
            FStatus.SetQueueFlags(False, True);
            Result.Outcome := aioRecoveryRequired;
          end;
        end;
        Publish(adkClaim, 'CLAIM_REJECTED', OutcomeText + ': ' + Attempt.ErrorText,
          IntToStr(Attempt.AttemptID));
      end;
    paoAuthorizationRejected:
      begin
        SetState(alsRecoveryRequired);
        FStatus.SetQueueFlags(False, True);
        Result.Outcome := aioRecoveryRequired;
        Publish(adkAuthorization, 'AUTHORIZATION_REJECTED',
          'Submission authorization was rejected; no backend call was made.',
          IntToStr(Attempt.AttemptID));
      end;
    paoCompletedAfterCommit:
      begin
        FConflictCount := 0;
        SetState(alsReady);
        Result.Outcome := aioProcessed;
        Publish(adkSubmissionOutcome, 'COMPLETED_AFTER_COMMIT',
          'The terminal state committed before an ambiguity was observed.',
          IntToStr(Attempt.AttemptID));
      end;
    paoTestModeRefused:
      begin
        SetState(alsRecoveryRequired);
        FStatus.SetQueueFlags(False, True);
        Result.Outcome := aioTestModeRefused;
        Publish(adkRecoveryRequired, 'TEST_PRINTING_REFUSED',
          'Test printing was refused before sending: ' + Attempt.ErrorText,
          IntToStr(Attempt.AttemptID));
      end;
  else
    begin
      SetState(alsRecoveryRequired);
      FStatus.SetQueueFlags(False, True);
      Result.Outcome := aioRecoveryRequired;
      Publish(adkRecoveryRequired, OutcomeText,
        'Processing was interrupted; no automatic replay or failover is permitted.',
        IntToStr(Attempt.AttemptID));
    end;
  end;
end;

function TPrintAgentRuntime.RunSingleIteration: TAgentIterationResult;
var
  Failed, CanProceed: Boolean;
  Attempt: TPrintAttemptResult;
  NowUtc: TDateTime;
begin
  Result := Default(TAgentIterationResult);
  Result.State := FLifecycle.State;
  if FStopping or not FStarted or FCancellation.IsRequested then
  begin
    Result.Outcome := aioStopped;
    Exit;
  end;
  if FLifecycle.State = alsBackendUnavailable then
  begin
    Result.Outcome := aioBackendUnavailable;
    Result.Detail := 'No qualified production printer backend is available.';
    Exit;
  end;
  if FLifecycle.State = alsContractGap then
  begin
    Result.Outcome := aioContractGap;
    Result.Detail := 'The protected agent queue contract is incomplete.';
    Exit;
  end;
  if FLifecycle.State = alsRecoveryRequired then
  begin
    Result.Outcome := aioRecoveryRequired;
    Exit;
  end;
  if FLifecycle.State = alsPaused then Exit(RunPausedIteration);
  if FLifecycle.State = alsDisconnected then Exit(ReconnectSession);
  if not (FLifecycle.State in [alsReady, alsPolling]) then
  begin
    Result.State := FLifecycle.State;
    Result.Outcome := aioStopped;
    Exit;
  end;
  if (FConnection = nil) or (not BackendPresent) or (FProcessor = nil) then
  begin
    Result.Outcome := aioDisconnected;
    Exit;
  end;

  if FLifecycle.State = alsReady then SetState(alsPolling);
  PublishHeartbeatOrFail(Failed, Result);
  if Failed then
  begin
    Result.State := FLifecycle.State;
    Exit;
  end;
  NowUtc := FClock.NowUtc;
  if HeartbeatExpired(NowUtc) then
  begin
    SetState(alsDisconnected);
    Result.Outcome := aioDisconnected;
    Result.State := FLifecycle.State;
    Result.Detail := 'Heartbeat ownership window expired before claiming.';
    Publish(adkHeartbeat, 'HEARTBEAT_STALE', Result.Detail);
    Exit;
  end;

  CanProceed := FLifecycle.CanProcess;
  if not CanProceed then
  begin
    SetState(alsReady);
    Result.Outcome := aioIdle;
    Result.State := FLifecycle.State;
    Exit;
  end;
  SetState(alsProcessing);
  try
    Attempt := FProcessor.ProcessNext(FConfiguration.Generation, FConfiguration.DatabaseProfile.RestoreEpoch);
    ApplyAttemptResult(Attempt, Result);
  except
    on E: EPrintQueueError do
    begin
      case E.Kind of
        qekContractGap:
          begin
            SetState(alsContractGap);
            FStatus.SetContractGap(E.Message, FClock.NowUtc);
            Result.Outcome := aioContractGap;
          end;
        qekHeld:
          begin
            SetState(alsPaused);
            FStatus.SetQueueFlags(True, False);
            Result.Outcome := aioQueueHeld;
          end;
        qekUnavailable:
          begin
            SetState(alsDisconnected);
            Result.Outcome := aioDisconnected;
          end;
      else
        begin
          SetState(alsRecoveryRequired);
          FStatus.SetQueueFlags(False, True);
          Result.Outcome := aioRecoveryRequired;
        end;
      end;
      Result.Detail := E.Message;
      Publish(adkClaim, 'QUEUE_ERROR', E.Message);
    end;
    on E: Exception do
    begin
      SetState(alsFaulted);
      Result.Outcome := aioFaulted;
      Result.Detail := E.Message;
      Publish(adkLifecycle, 'ITERATION_FAULT', 'The worker iteration failed.');
    end;
  end;
  if (Result.Outcome = aioProcessed) or (Result.Outcome = aioNoCandidate) then
    Result.State := FLifecycle.State
  else
    Result.State := FLifecycle.State;
end;

procedure TPrintAgentRuntime.RunLoop;
var
  Result: TAgentIterationResult;
  DelayMs, ReconnectMs: Integer;
begin
  ReconnectMs := FConfiguration.ReconnectInitialMs;
  try
    while not FCancellation.IsRequested and not FStopping do
    begin
      if not (FLifecycle.State in [alsReady, alsPolling, alsPaused, alsDisconnected]) then Break;
      Result := RunSingleIteration;
      FStatus.RecordIteration;
      if Result.Outcome in [aioContractGap, aioBackendUnavailable, aioRecoveryRequired,
        aioFaulted, aioStopped] then Break;
      if Result.Outcome = aioDisconnected then
      begin
        DelayMs := ReconnectMs;
        if ReconnectMs > FConfiguration.ReconnectMaxMs div 2 then
          ReconnectMs := FConfiguration.ReconnectMaxMs
        else ReconnectMs := ReconnectMs * 2;
        if not FDelay.Wait(DelayMs, FCancellation) then Break;
        Continue;
      end;
      ReconnectMs := FConfiguration.ReconnectInitialMs;
      if Result.Outcome in [aioIdle, aioNoCandidate, aioQueueHeld] then
        DelayMs := FConfiguration.IdlePollMs
      else
        DelayMs := FConfiguration.PollIntervalMs;
      if DelayMs > FConfiguration.HeartbeatIntervalMs then
        DelayMs := FConfiguration.HeartbeatIntervalMs;
      if not FDelay.Wait(DelayMs, FCancellation) then Break;
    end;
  finally
    if FWorkerDone <> nil then FWorkerDone.SetEvent;
  end;
end;

procedure TPrintAgentRuntime.StartBackground;
begin
  if FStopping or (FThread <> nil) then Exit;
  if not (FLifecycle.State in [alsReady, alsPolling, alsPaused, alsDisconnected]) then Exit;
  if FWorkerDone = nil then
    FWorkerDone := TEvent.Create(nil, True, False, '');
  FWorkerDone.ResetEvent;
  FThread := TThread.CreateAnonymousThread(
    procedure
    begin
      RunLoop;
    end);
  FThread.FreeOnTerminate := False;
  FThread.Start;
end;

procedure TPrintAgentRuntime.Stop;
var
  WasStarted: Boolean;
  Waited: TWaitResult;
begin
  if FStopping and (FThread = nil) then Exit;
  WasStarted := FStarted;
  FStopping := True;
  FCancellation.Request;
  if FThread <> nil then
  begin
    if FWorkerDone = nil then
    begin
      FShutdownTimeout := True;
      Publish(adkShutdown, 'SHUTDOWN_TIMEOUT',
        'The worker completion signal is unavailable; shutdown was not forced.');
      Exit;
    end;
    Waited := FWorkerDone.WaitFor(FConfiguration.ShutdownTimeoutMs);
    if Waited <> wrSignaled then
    begin
      FShutdownTimeout := True;
      Publish(adkShutdown, 'SHUTDOWN_TIMEOUT',
        'The worker did not settle within the approved shutdown window; it was not forcibly terminated.');
      // Return within the approved window. Keep thread and runtime resources
      // owned so the worker can settle safely; a later Stop may join it.
      Exit;
    end;
    // The completion event is set in RunLoop's finally block immediately
    // before the thread exits, so this join is no longer an unbounded wait.
    FThread.WaitFor;
    FThread.Free;
    FThread := nil;
  end;
  if FWorkerDone <> nil then
  begin
    FWorkerDone.Free;
    FWorkerDone := nil;
  end;
  if WasStarted and (FLifecycle.State <> alsStopped) then
  begin
    SetState(alsStopping);
    ReleaseRuntimeResources;
    SetState(alsStopped);
    FStatus.RecordShutdown(not FShutdownTimeout, FClock.NowUtc);
    Publish(adkShutdown, 'STOPPED', 'Print agent stopped and released host ownership.');
  end;
end;

function TPrintAgentRuntime.StatusSnapshot: TAgentStatusSnapshot;
begin
  Result := FStatus.Snapshot;
end;

end.

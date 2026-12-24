unit RL.PrintAgentStartupV2Tests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrintRecovery,
  RL.PrintAgent,
  RL.PrintAgentConfig,
  RL.PrintAgentDiagnostics,
  RL.PrintAgentLifecycle,
  RL.PrintAgentPorts,
  RL.PrintAgentRuntime,
  RL.PrintAgentStatus,
  RL.MockPrinterBackend,
  RL.MockPrintQueue,
  RL.PrintTestFixtures,
  RL.AgentTestDoubles;

type
  [TestFixture]
  TPrintAgentStartupV2Tests = class
  private
    FClockImpl: TMockPrinterClock;
    FBackendImpl: TMockPrinterBackend;
    FQueueImpl: TMockPrintQueue;
    FQueuePort: IPrintAgentQueuePort;
    FSupervisor: IPrintQueueSupervisorPort;
    FConnectionImpl: TFakeAgentQueueConnection;
    FConnection: IPrintAgentQueueConnection;
    FFactoryImpl: TFakeAgentQueueFactory;
    FFactory: IPrintAgentQueueConnectionFactory;
    FHostLockImpl: TFakeAgentHostLock;
    FHostLock: IPrintAgentHostLock;
    FDelayImpl: TDeterministicDelay;
    FDelay: IPrintAgentDelay;
    FDiagnosticsImpl: TPrintAgentDiagnostics;
    FDiagnostics: IPrintAgentDiagnostics;
    FBackend: IPrinterBackend;
    FClock: IPrinterClock;
    FConfig: TAgentConfiguration;
    FMaterial: TQueuedPrintMaterial;
    FRuntime: TPrintAgentRuntime;
    procedure ResetRuntime(NilBackend: Boolean = False);
    procedure SeedSingle;
    function HasDiagnosticCode(const Code: string): Boolean;
    function DiagnosticMessageContains(const Text: string): Boolean;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure MissingMigrationThirteenFailsClosed;
    [Test] procedure UnsupportedContractInspectionRejected;
    [Test] procedure RecoveryRequiredCarriesReviewDetail;
    [Test] procedure RecoveryInspectionDoesNotReplayAfterRestart;
    [Test] procedure GracefulStopAfterRecoveryRequired;
    [Test] procedure CleanContractStartsReadyAndProcesses;
    [Test] procedure ContractGapAfterStartStopsWorker;
    [Test] procedure StartupUnavailableFailsClosed;
    [Test] procedure NilBackendPrecedesContractCheck;
    [Test] procedure StartupHoldPausesWithoutClaim;
  end;

implementation

procedure TPrintAgentStartupV2Tests.Setup;
var
  Geometry: TSlipGeometry;
  Proof: TBytes;
begin
  FConfig := ExampleAgentConfiguration('10000000-0000-4000-8000-000000000001', 7);
  Geometry := MakeGeometry;
  Proof := MakeProof(Geometry);
  FMaterial := MakeMaterial(Geometry, Proof);
  FQueueImpl := TMockPrintQueue.Create(FConfig.DatabaseProfile.RestoreEpoch, 7);
  FQueuePort := FQueueImpl;
  FSupervisor := FQueueImpl;
  FConnectionImpl := TFakeAgentQueueConnection.Create(FQueueImpl);
  FConnection := FConnectionImpl;
  FFactoryImpl := TFakeAgentQueueFactory.Create;
  FFactoryImpl.Connection := FConnection;
  FFactory := FFactoryImpl;
  FHostLockImpl := TFakeAgentHostLock.Create;
  FHostLock := FHostLockImpl;
  FDelayImpl := TDeterministicDelay.Create(False);
  FDelay := FDelayImpl;
  FDiagnosticsImpl := TPrintAgentDiagnostics.Create(128);
  FDiagnostics := FDiagnosticsImpl;
  FClockImpl := TMockPrinterClock.Create(EncodeDate(2026, 12, 21) + 0.5);
  FClock := FClockImpl;
  FBackendImpl := TMockPrinterBackend.Create(FClock);
  FBackend := FBackendImpl;
  ResetRuntime;
end;

procedure TPrintAgentStartupV2Tests.TearDown;
begin
  FRuntime.Free;
  FRuntime := nil;
  FHostLock := nil;
  FFactory := nil;
  FConnection := nil;
  FBackend := nil;
  FClock := nil;
  FDiagnostics := nil;
  FDelay := nil;
  FQueuePort := nil;
  FSupervisor := nil;
end;

procedure TPrintAgentStartupV2Tests.ResetRuntime(NilBackend: Boolean);
begin
  if FRuntime <> nil then FRuntime.Free;
  if NilBackend then
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, nil, FClock,
      FDiagnostics, FDelay)
  else
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, FBackend,
      FClock, FDiagnostics, FDelay);
end;

procedure TPrintAgentStartupV2Tests.SeedSingle;
var
  Fixture: TBatchFixture;
  Request: TQueueEnqueueRequest;
begin
  Fixture := Default(TBatchFixture);
  Fixture.DispatchID := 900;
  SetLength(Fixture.Labels, 1);
  SetLength(Fixture.Copies, 1);
  Fixture.Labels[0] := 9001;
  Fixture.Copies[0] := 1;
  Request := MakeEnqueueRequest('10000000-0000-4000-8000-000000000111',
    'fingerprint-startup-v2', Fixture, FMaterial);
  FQueueImpl.Enqueue(Request);
end;

function TPrintAgentStartupV2Tests.HasDiagnosticCode(const Code: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to FDiagnosticsImpl.Count - 1 do
    if FDiagnosticsImpl.EventAt(I).Code = Code then Exit(True);
end;

function TPrintAgentStartupV2Tests.DiagnosticMessageContains(const Text: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to FDiagnosticsImpl.Count - 1 do
    if Pos(Text, FDiagnosticsImpl.EventAt(I).Message) > 0 then Exit(True);
end;

procedure TPrintAgentStartupV2Tests.MissingMigrationThirteenFailsClosed;
var
  Snapshot: TAgentStatusSnapshot;
  Iteration: TAgentIterationResult;
begin
  FFactoryImpl.UseOpenError := True;
  FFactoryImpl.OpenErrorKind := qekContractGap;
  FFactoryImpl.OpenErrorDetail := 'MIGRATION_013_REQUIRED';
  Assert.AreEqual(Ord(asoContractGap), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsContractGap), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.HeartbeatCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(HasDiagnosticCode('CONTRACT_GAP'));
  Snapshot := FRuntime.StatusSnapshot;
  Assert.IsTrue(Pos('MIGRATION_013_REQUIRED', Snapshot.ContractDetail) > 0);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioContractGap), Ord(Iteration.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentStartupV2Tests.UnsupportedContractInspectionRejected;
begin
  FConnectionImpl.Startup.Status := assContractGap;
  FConnectionImpl.Startup.Detail := 'RECOVERY_INSPECTION_CONTRACT_MISSING';
  Assert.AreEqual(Ord(asoContractGap), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsContractGap), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.HeartbeatCount);
  Assert.AreEqual(1, FConnectionImpl.InspectCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(DiagnosticMessageContains('RECOVERY_INSPECTION_CONTRACT_MISSING'));
end;

procedure TPrintAgentStartupV2Tests.RecoveryRequiredCarriesReviewDetail;
begin
  FConnectionImpl.Startup.Status := assRecoveryRequired;
  FConnectionImpl.Startup.RecoveryCount := 2;
  FConnectionImpl.Startup.Detail := 'RECOVERY_LIST_REQUIRES_REVIEW: ARMED_INFLIGHT/CURRENT';
  Assert.AreEqual(Ord(asoRecoveryRequired), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.HeartbeatCount);
  Assert.AreEqual(0, FConnectionImpl.NextAttemptCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(FRuntime.StatusSnapshot.RecoveryRequired);
  Assert.IsTrue(DiagnosticMessageContains('ARMED_INFLIGHT/CURRENT'));
end;

procedure TPrintAgentStartupV2Tests.RecoveryInspectionDoesNotReplayAfterRestart;
var
  Iteration: TAgentIterationResult;
begin
  FConnectionImpl.Startup.Status := assRecoveryRequired;
  FConnectionImpl.Startup.RecoveryCount := 1;
  FConnectionImpl.Startup.Detail := 'RECOVERY_LIST_REQUIRES_REVIEW: CLAIMED_UNARMED/HISTORICAL';
  Assert.AreEqual(Ord(asoRecoveryRequired), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentStartupV2Tests.GracefulStopAfterRecoveryRequired;
var
  Snapshot: TAgentStatusSnapshot;
begin
  FConnectionImpl.Startup.Status := assRecoveryRequired;
  FConnectionImpl.Startup.Detail := 'RECOVERY_LIST_REQUIRES_REVIEW: UNKNOWN_UNRESOLVED/CURRENT';
  Assert.AreEqual(Ord(asoRecoveryRequired), Ord(FRuntime.Start));
  FRuntime.Stop;
  Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Snapshot := FRuntime.StatusSnapshot;
  Assert.IsTrue(Snapshot.CleanShutdown);
  Assert.IsTrue(HasDiagnosticCode('STOPPED'));
end;

procedure TPrintAgentStartupV2Tests.CleanContractStartsReadyAndProcesses;
var
  Iteration: TAgentIterationResult;
begin
  SeedSingle;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsReady), Ord(FRuntime.State));
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(1, FConnectionImpl.ClaimCount);
  Assert.AreEqual(1, FConnectionImpl.FinishCount);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(1, FRuntime.StatusSnapshot.Submitted);
end;

procedure TPrintAgentStartupV2Tests.ContractGapAfterStartStopsWorker;
var
  Iteration: TAgentIterationResult;
begin
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FConnectionImpl.FailNextAttempt(qekContractGap);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioContractGap), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsContractGap), Ord(FRuntime.State));
  Assert.IsTrue(FRuntime.StatusSnapshot.QueueContractGap);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentStartupV2Tests.StartupUnavailableFailsClosed;
begin
  FConnectionImpl.Startup.Status := assUnavailable;
  FConnectionImpl.Startup.Detail := 'database unavailable during startup recovery';
  Assert.AreEqual(Ord(asoDisconnected), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsDisconnected), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.HeartbeatCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(HasDiagnosticCode('STARTUP_UNAVAILABLE'));
end;

procedure TPrintAgentStartupV2Tests.NilBackendPrecedesContractCheck;
begin
  ResetRuntime(True);
  Assert.AreEqual(Ord(asoBackendUnavailable), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsBackendUnavailable), Ord(FRuntime.State));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.IsFalse(FRuntime.StatusSnapshot.BackendAvailable);
end;

procedure TPrintAgentStartupV2Tests.StartupHoldPausesWithoutClaim;
var
  Iteration: TAgentIterationResult;
begin
  FConnectionImpl.Startup.Status := assQueueHeld;
  FConnectionImpl.Startup.Detail := 'RECOVERY_LIST_QUEUE_HOLD';
  Assert.AreEqual(Ord(asoQueueHeld), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsPaused), Ord(FRuntime.State));
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  Assert.IsTrue(FRuntime.StatusSnapshot.QueueHeld);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioQueueHeld), Ord(Iteration.Outcome));
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

end.

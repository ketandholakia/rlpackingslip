unit RL.PrintAgentRuntimeTests;

interface

uses
  System.SysUtils,
  System.SyncObjs,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.PrintRecovery,
  RL.PrintAgent,
  RL.PrintAgentConfig,
  RL.PrintAgentDiagnostics,
  RL.PrintAgentLifecycle,
  RL.PrintAgentPorts,
  RL.PrintAgentQueueContract,
  RL.PrintAgentRuntime,
  RL.PrintAgentStatus,
  RL.PrinterProfile,
  RL.WindowsPrintBackend,
  RL.FakeWindowsPrintApi,
  RL.WindowsPrinterTestFixtures,
  RL.MockPrinterBackend,
  RL.MockPrintQueue,
  RL.PrintTestFixtures,
  RL.AgentTestDoubles,
  RL.SupervisedTestExit;

type
  [TestFixture]
  TPrintAgentRuntimeTests = class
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
    FGeometry: TSlipGeometry;
    FProof: TBytes;
    FMaterial: TQueuedPrintMaterial;
    FRuntime: TPrintAgentRuntime;
    procedure ResetRuntime(NilBackend: Boolean = False;
      const DelayOverride: IPrintAgentDelay = nil);
    procedure SeedSingle(LabelID: Int64 = 9001);
    procedure SeedTwo;
    function HasDiagnosticCode(const Code: string): Boolean;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure NilBackendReportsBackendUnavailable;
    [Test] procedure InvalidConfigurationFailsBeforeOwnership;
    [Test] procedure BusyHostRejectsStartWithoutQueueOpen;
    [Test] procedure FailedQueueOpenReleasesHostLease;
    [Test] procedure MissingCapabilitiesReportContractGap;
    [Test] procedure StartupRecoveryRequiredBlocksHeartbeatAndClaim;
    [Test] procedure StartupQueueHeldPausesAgent;
    [Test] procedure StartupUnavailableReportsDisconnected;
    [Test] procedure InitialHeartbeatUnavailableDisconnects;
    [Test] procedure InitialHeartbeatConflictRequiresRecovery;
    [Test] procedure SuccessfulStartRegistersOwnership;
    [Test] procedure SingleIterationNoCandidateReturnsReady;
    [Test] procedure SingleIterationSubmitsAttempt;
    [Test] procedure PreflightUnavailableRecordsFailedSafe;
    [Test] procedure UnknownRequiresRecoveryAndDoesNotReplay;
    [Test] procedure TwoAttemptsAreProcessedSerially;
    [Test] procedure ClaimRejectedContractGapStops;
    [Test] procedure ClaimRejectedHeldPauses;
    [Test] procedure ClaimRejectedUnavailableDisconnects;
    [Test] procedure ClaimRejectedStaleGenerationNeedsRecovery;
    [Test] procedure ClaimFailureBeforeBackendNeedsRecovery;
    [Test] procedure AuthorizationRejectedNeedsRecoveryWithoutBackend;
    [Test] procedure HeartbeatFailureBeforeClaimDisconnects;
    [Test] procedure HeartbeatIntervalUsesInjectedClock;
    [Test] procedure HeartbeatPermissionFailureNeedsRecovery;
    [Test] procedure BackgroundWorkerStopsOnCancellation;
    [Test] procedure StopReturnsOnTimeoutAndJoinsAfterRelease;
    [Test] procedure DestructorJoinsTimedOutWorkerAfterRelease;
    [Test] procedure BlockedStartDocumentTimesOutShutdownAndEndsUnknownWithoutRetry;
    [Test] procedure StopReleasesResourcesGracefully;
    [Test] procedure StopBeforeStartIsSafe;
    [Test] procedure DoubleStopIsIdempotent;
    [Test] procedure DiagnosticsCaptureLifecycleAndOutcome;
    [Test] procedure StatusSnapshotTracksIdentityAndCounts;
    [Test] procedure CancellationIsObservedImmediately;
    [Test] procedure EventDelayCancelsWithoutSleepLoop;
    [Test] procedure ProviderSatisfiesBackendPresenceUnderGate;
    [Test] procedure ProviderWithoutGateStaysUnavailable;
    [Test] procedure DatabaseFailureAfterBackendAcceptRequiresUnclearExit;
  end;

implementation

type
  TBlockingAgentDelay = class(TInterfacedObject, IPrintAgentDelay)
  public
    Started: TEvent;
    ReleaseGate: TEvent;
    WaitCount: Integer;
    constructor Create;
    destructor Destroy; override;
    function Wait(Milliseconds: Integer;
      const Cancellation: IPrintAgentCancellation): Boolean;
  end;

constructor TBlockingAgentDelay.Create;
begin
  inherited Create;
  Started := TEvent.Create(nil, True, False, '');
  ReleaseGate := TEvent.Create(nil, True, False, '');
end;

destructor TBlockingAgentDelay.Destroy;
begin
  Started.Free;
  ReleaseGate.Free;
  inherited;
end;

function TBlockingAgentDelay.Wait(Milliseconds: Integer;
  const Cancellation: IPrintAgentCancellation): Boolean;
begin
  Inc(WaitCount);
  if (Cancellation <> nil) and Cancellation.IsRequested then Exit(False);
  Started.SetEvent;
  ReleaseGate.WaitFor(5000);
  Result := False;
end;

procedure TPrintAgentRuntimeTests.Setup;
begin
  FConfig := ExampleAgentConfiguration('10000000-0000-4000-8000-000000000001', 7);
  FGeometry := MakeGeometry;
  FProof := MakeProof(FGeometry);
  FMaterial := MakeMaterial(FGeometry, FProof);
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

procedure TPrintAgentRuntimeTests.TearDown;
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

procedure TPrintAgentRuntimeTests.ResetRuntime(NilBackend: Boolean;
  const DelayOverride: IPrintAgentDelay);
begin
  if FRuntime <> nil then FRuntime.Free;
  if NilBackend then
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, nil, FClock,
      FDiagnostics, FDelay)
  else if DelayOverride <> nil then
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, FBackend,
      FClock, FDiagnostics, DelayOverride)
  else
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, FBackend,
      FClock, FDiagnostics, FDelay);
end;

procedure TPrintAgentRuntimeTests.SeedSingle(LabelID: Int64);
var
  Fixture: TBatchFixture;
  Request: TQueueEnqueueRequest;
begin
  Fixture := Default(TBatchFixture);
  Fixture.DispatchID := 900;
  SetLength(Fixture.Labels, 1);
  SetLength(Fixture.Copies, 1);
  Fixture.Labels[0] := LabelID;
  Fixture.Copies[0] := 1;
  Request := MakeEnqueueRequest('10000000-0000-4000-8000-000000000101',
    'fingerprint-single', Fixture, FMaterial);
  FQueueImpl.Enqueue(Request);
end;

procedure TPrintAgentRuntimeTests.SeedTwo;
var
  Fixture: TBatchFixture;
  Request: TQueueEnqueueRequest;
begin
  Fixture := Default(TBatchFixture);
  Fixture.DispatchID := 900;
  SetLength(Fixture.Labels, 2);
  SetLength(Fixture.Copies, 2);
  Fixture.Labels[0] := 9001;
  Fixture.Labels[1] := 9002;
  Fixture.Copies[0] := 1;
  Fixture.Copies[1] := 1;
  Request := MakeEnqueueRequest('10000000-0000-4000-8000-000000000102',
    'fingerprint-two', Fixture, FMaterial);
  FQueueImpl.Enqueue(Request);
end;

function TPrintAgentRuntimeTests.HasDiagnosticCode(const Code: string): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to FDiagnosticsImpl.Count - 1 do
    if FDiagnosticsImpl.EventAt(I).Code = Code then Exit(True);
end;

procedure TPrintAgentRuntimeTests.NilBackendReportsBackendUnavailable;
var
  Snapshot: TAgentStatusSnapshot;
  Iteration: TAgentIterationResult;
begin
  ResetRuntime(True);
  Assert.AreEqual(Ord(asoBackendUnavailable), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsBackendUnavailable), Ord(FRuntime.State));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Snapshot := FRuntime.StatusSnapshot;
  Assert.IsFalse(Snapshot.BackendAvailable);
  Assert.AreEqual('WINDOWS_PRINTER_BACKEND_NOT_IMPLEMENTED', Snapshot.ContractDetail);
  Assert.IsTrue(HasDiagnosticCode('BACKEND_UNAVAILABLE'));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioBackendUnavailable), Ord(Iteration.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentRuntimeTests.InvalidConfigurationFailsBeforeOwnership;
begin
  FConfig.Generation := 0;
  ResetRuntime;
  Assert.AreEqual(Ord(asoConfigError), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsFaulted), Ord(FRuntime.State));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.IsTrue(HasDiagnosticCode('CONFIGURATION_ERROR'));
end;

procedure TPrintAgentRuntimeTests.BusyHostRejectsStartWithoutQueueOpen;
begin
  FHostLockImpl.Busy := True;
  Assert.AreEqual(Ord(asoAlreadyRunning), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsFaulted), Ord(FRuntime.State));
  Assert.AreEqual(1, FHostLockImpl.AcquireCount);
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.IsTrue(HasDiagnosticCode('ALREADY_RUNNING'));
end;

procedure TPrintAgentRuntimeTests.FailedQueueOpenReleasesHostLease;
begin
  FFactoryImpl.FailOpen := True;
  Assert.AreEqual(Ord(asoDisconnected), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsDisconnected), Ord(FRuntime.State));
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.AreEqual(1, FHostLockImpl.ReleaseCount);
  Assert.IsTrue(HasDiagnosticCode('CONNECTION_FAILED'));
end;

procedure TPrintAgentRuntimeTests.MissingCapabilitiesReportContractGap;
begin
  FConnectionImpl.Capabilities := [aqcHeartbeat];
  Assert.AreEqual(Ord(asoContractGap), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsContractGap), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.HeartbeatCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(HasDiagnosticCode('CONTRACT_GAP'));
  Assert.IsTrue(FRuntime.StatusSnapshot.QueueContractGap);
end;

procedure TPrintAgentRuntimeTests.StartupRecoveryRequiredBlocksHeartbeatAndClaim;
begin
  FConnectionImpl.Startup.Status := assRecoveryRequired;
  FConnectionImpl.Startup.Detail := 'stale SUBMITTING requires review';
  Assert.AreEqual(Ord(asoRecoveryRequired), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.AreEqual(1, FConnectionImpl.InspectCount);
  Assert.AreEqual(Int64(7), FConnectionImpl.InspectGeneration);
  Assert.AreEqual(0, FConnectionImpl.HeartbeatCount);
  Assert.AreEqual(0, FConnectionImpl.NextAttemptCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(HasDiagnosticCode('STARTUP_RECOVERY_REQUIRED'));
end;

procedure TPrintAgentRuntimeTests.StartupQueueHeldPausesAgent;
var
  Iteration: TAgentIterationResult;
begin
  FConnectionImpl.Startup.Status := assQueueHeld;
  FConnectionImpl.Startup.Detail := 'operator hold';
  Assert.AreEqual(Ord(asoQueueHeld), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsPaused), Ord(FRuntime.State));
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  Assert.IsTrue(FRuntime.StatusSnapshot.QueueHeld);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioQueueHeld), Ord(Iteration.Outcome));
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
end;

procedure TPrintAgentRuntimeTests.StartupUnavailableReportsDisconnected;
begin
  FConnectionImpl.Startup.Status := assUnavailable;
  FConnectionImpl.Startup.Detail := 'database unavailable';
  Assert.AreEqual(Ord(asoDisconnected), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsDisconnected), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.HeartbeatCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
end;

procedure TPrintAgentRuntimeTests.InitialHeartbeatUnavailableDisconnects;
begin
  FConnectionImpl.FailHeartbeat(qekUnavailable);
  Assert.AreEqual(Ord(asoDisconnected), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsDisconnected), Ord(FRuntime.State));
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
end;

procedure TPrintAgentRuntimeTests.InitialHeartbeatConflictRequiresRecovery;
begin
  FConnectionImpl.FailHeartbeat(qekPermissionDenied);
  Assert.AreEqual(Ord(asoRecoveryRequired), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.IsTrue(FRuntime.StatusSnapshot.RecoveryRequired);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
end;

procedure TPrintAgentRuntimeTests.SuccessfulStartRegistersOwnership;
var
  Snapshot: TAgentStatusSnapshot;
begin
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Assert.AreEqual(Ord(alsReady), Ord(FRuntime.State));
  Assert.AreEqual(1, FFactoryImpl.OpenCount);
  Assert.AreEqual(1, FHostLockImpl.AcquireCount);
  Assert.IsTrue(FHostLockImpl.LeaseHeld);
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  Assert.AreEqual(Int64(7), FConnectionImpl.LastHeartbeatGeneration);
  Assert.AreEqual(Int64(7), FConnectionImpl.InspectGeneration);
  Snapshot := FRuntime.StatusSnapshot;
  Assert.AreEqual('agent-01', Snapshot.AgentIdentity);
  Assert.AreEqual('print-host-01', Snapshot.HostIdentity);
  Assert.AreEqual(Int64(7), Snapshot.Generation);
  Assert.AreEqual('READY', Snapshot.LifecycleState);
  Assert.AreEqual(1, Snapshot.Heartbeats);
  Assert.IsTrue(Snapshot.BackendAvailable);
  Assert.IsTrue(HasDiagnosticCode('READY'));
end;

procedure TPrintAgentRuntimeTests.SingleIterationNoCandidateReturnsReady;
var
  Iteration: TAgentIterationResult;
begin
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioNoCandidate), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsReady), Ord(FRuntime.State));
  Assert.AreEqual(1, FConnectionImpl.NextAttemptCount);
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  Assert.AreEqual(Ord(paoNoCandidate), Ord(Iteration.Attempt.Outcome));
end;

procedure TPrintAgentRuntimeTests.SingleIterationSubmitsAttempt;
var
  Iteration: TAgentIterationResult;
  Snapshot: TAgentStatusSnapshot;
begin
  SeedSingle;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(Ord(alsReady), Ord(FRuntime.State));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(1, FConnectionImpl.ClaimCount);
  Assert.AreEqual(1, FConnectionImpl.ArmCount);
  Assert.AreEqual(1, FConnectionImpl.FinishCount);
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(Iteration.Attempt.AttemptID)));
  Snapshot := FRuntime.StatusSnapshot;
  Assert.AreEqual(1, Snapshot.AttemptsProcessed);
  Assert.AreEqual(1, Snapshot.Submitted);
  Assert.IsTrue(HasDiagnosticCode('SUBMITTED'));
end;

procedure TPrintAgentRuntimeTests.PreflightUnavailableRecordsFailedSafe;
var
  Iteration: TAgentIterationResult;
begin
  SeedSingle;
  FBackendImpl.Availability := paOffline;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoFailedSafe), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(Ord(qasFailedSafe), Ord(FQueueImpl.AttemptState(Iteration.Attempt.AttemptID)));
  Assert.AreEqual(1, FRuntime.StatusSnapshot.FailedSafe);
end;

procedure TPrintAgentRuntimeTests.UnknownRequiresRecoveryAndDoesNotReplay;
var
  Iteration: TAgentIterationResult;
begin
  SeedSingle;
  FBackendImpl.Behavior := msbUnknown;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoUnknown), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Iteration.Attempt.AttemptID)));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FRuntime.StatusSnapshot.Unknown);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FConnectionImpl.ClaimCount);
end;

procedure TPrintAgentRuntimeTests.TwoAttemptsAreProcessedSerially;
var
  First, Second: TAgentIterationResult;
begin
  SeedTwo;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  First := FRuntime.RunSingleIteration;
  Second := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(First.Outcome));
  Assert.AreEqual(Ord(aioProcessed), Ord(Second.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(First.Attempt.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Second.Attempt.Outcome));
  Assert.AreEqual(2, FBackendImpl.InvocationCount);
  Assert.AreEqual(2, FConnectionImpl.ClaimCount);
  Assert.AreEqual(2, FRuntime.StatusSnapshot.Submitted);
  Assert.IsTrue(First.Attempt.AttemptID <> Second.Attempt.AttemptID);
end;

procedure TPrintAgentRuntimeTests.ClaimRejectedContractGapStops;
var
  Iteration: TAgentIterationResult;
begin
  FConnectionImpl.FailNextAttempt(qekContractGap);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioContractGap), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsContractGap), Ord(FRuntime.State));
  Assert.IsTrue(FRuntime.StatusSnapshot.QueueContractGap);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentRuntimeTests.ClaimRejectedHeldPauses;
var
  Iteration: TAgentIterationResult;
begin
  FConnectionImpl.FailNextAttempt(qekHeld);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioQueueHeld), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsPaused), Ord(FRuntime.State));
  Assert.IsTrue(FRuntime.StatusSnapshot.QueueHeld);
  FConnectionImpl.Startup.Status := assQueueHeld;
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioQueueHeld), Ord(Iteration.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentRuntimeTests.ClaimRejectedUnavailableDisconnects;
var
  Iteration: TAgentIterationResult;
begin
  FConnectionImpl.FailNextAttempt(qekUnavailable);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioDisconnected), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsDisconnected), Ord(FRuntime.State));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentRuntimeTests.ClaimRejectedStaleGenerationNeedsRecovery;
var
  Iteration: TAgentIterationResult;
begin
  FConnectionImpl.FailNextAttempt(qekStaleGeneration);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.IsTrue(FRuntime.StatusSnapshot.RecoveryRequired);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentRuntimeTests.ClaimFailureBeforeBackendNeedsRecovery;
var
  Iteration: TAgentIterationResult;
  AttemptIDs: TArray<Int64>;
begin
  SeedSingle;
  AttemptIDs := FQueueImpl.AttemptIDs;
  FConnectionImpl.FailClaim(qekConflict);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoClaimRejected), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FConnectionImpl.ClaimCount);
end;

procedure TPrintAgentRuntimeTests.AuthorizationRejectedNeedsRecoveryWithoutBackend;
var
  Iteration: TAgentIterationResult;
  AttemptIDs: TArray<Int64>;
begin
  SeedSingle;
  AttemptIDs := FQueueImpl.AttemptIDs;
  FConnectionImpl.FailArm(qekConflict);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoAuthorizationRejected), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.AreEqual(Ord(qasFailedSafe), Ord(FQueueImpl.AttemptState(AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentRuntimeTests.HeartbeatFailureBeforeClaimDisconnects;
var
  Iteration: TAgentIterationResult;
begin
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FClockImpl.AdvanceSeconds(6);
  FConnectionImpl.FailHeartbeat(qekUnavailable);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioDisconnected), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsDisconnected), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.NextAttemptCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentRuntimeTests.HeartbeatIntervalUsesInjectedClock;
var
  Iteration: TAgentIterationResult;
begin
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  FClockImpl.AdvanceSeconds(2);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioNoCandidate), Ord(Iteration.Outcome));
  Assert.AreEqual(1, FConnectionImpl.HeartbeatCount);
  Assert.AreEqual(1, FConnectionImpl.NextAttemptCount);
  FClockImpl.AdvanceSeconds(4);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioNoCandidate), Ord(Iteration.Outcome));
  Assert.AreEqual(2, FConnectionImpl.HeartbeatCount);
  Assert.AreEqual(2, FConnectionImpl.NextAttemptCount);
end;

procedure TPrintAgentRuntimeTests.HeartbeatPermissionFailureNeedsRecovery;
var
  Iteration: TAgentIterationResult;
begin
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FClockImpl.AdvanceSeconds(6);
  FConnectionImpl.FailHeartbeat(qekPermissionDenied);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
  Assert.AreEqual(0, FConnectionImpl.NextAttemptCount);
end;

procedure TPrintAgentRuntimeTests.BackgroundWorkerStopsOnCancellation;
var
  Blocking: TDeterministicDelay;
  Delay: IPrintAgentDelay;
begin
  Blocking := TDeterministicDelay.Create(True);
  Delay := Blocking;
  ResetRuntime(False, Delay);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FRuntime.StartBackground;
  Assert.IsTrue(Blocking.Started.WaitFor(1000) = wrSignaled, 'Worker did not reach idle delay.');
  FRuntime.Stop;
  Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
  Assert.IsTrue(Blocking.WaitCount >= 1);
  Assert.IsTrue(FRuntime.StatusSnapshot.Iterations >= 1);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsFalse(FRuntime.ShutdownTimeout);
  Delay := nil;
end;

procedure TPrintAgentRuntimeTests.StopReleasesResourcesGracefully;
var
  Iteration: TAgentIterationResult;
  Snapshot: TAgentStatusSnapshot;
begin
  SeedSingle;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  FRuntime.Stop;
  Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.AreEqual(1, FHostLockImpl.ReleaseCount);
  Snapshot := FRuntime.StatusSnapshot;
  Assert.AreEqual('STOPPED', Snapshot.LifecycleState);
  Assert.IsTrue(Snapshot.CleanShutdown);
  Assert.IsTrue(HasDiagnosticCode('STOPPED'));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioStopped), Ord(Iteration.Outcome));
end;

procedure TPrintAgentRuntimeTests.StopBeforeStartIsSafe;
begin
  FRuntime.Stop;
  Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
end;

procedure TPrintAgentRuntimeTests.DoubleStopIsIdempotent;
begin
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FRuntime.Stop;
  FRuntime.Stop;
  Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
  Assert.AreEqual(1, FHostLockImpl.ReleaseCount);
  Assert.IsTrue(FRuntime.StatusSnapshot.CleanShutdown);
end;

procedure TPrintAgentRuntimeTests.DiagnosticsCaptureLifecycleAndOutcome;
begin
  SeedSingle;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FClockImpl.AdvanceSeconds(6);
  FRuntime.RunSingleIteration;
  FRuntime.Stop;
  Assert.IsTrue(FDiagnosticsImpl.Count > 0);
  Assert.IsTrue(HasDiagnosticCode('STARTING'));
  Assert.IsTrue(HasDiagnosticCode('READY'));
  Assert.IsTrue(HasDiagnosticCode('HEARTBEAT'));
  Assert.IsTrue(HasDiagnosticCode('SUBMITTED'));
  Assert.IsTrue(HasDiagnosticCode('STOPPED'));
end;

procedure TPrintAgentRuntimeTests.StatusSnapshotTracksIdentityAndCounts;
var
  Snapshot: TAgentStatusSnapshot;
begin
  SeedSingle;
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FRuntime.RunSingleIteration;
  FRuntime.Stop;
  Snapshot := FRuntime.StatusSnapshot;
  Assert.AreEqual('agent-01', Snapshot.AgentIdentity);
  Assert.AreEqual('print-host-01', Snapshot.HostIdentity);
  Assert.AreEqual(Int64(7), Snapshot.Generation);
  Assert.AreEqual('10000000-0000-4000-8000-000000000001', Snapshot.Epoch);
  Assert.AreEqual('STOPPED', Snapshot.LifecycleState);
  Assert.AreEqual(1, Snapshot.AttemptsProcessed);
  Assert.AreEqual(1, Snapshot.Submitted);
  Assert.AreEqual(0, Snapshot.FailedSafe);
  Assert.AreEqual(0, Snapshot.Unknown);
  Assert.AreEqual('SUBMITTED', Snapshot.LastAttemptOutcome);
  Assert.IsTrue(Snapshot.LastAttemptID > 0);
  Assert.IsTrue(Snapshot.LastHeartbeatUtc > 0);
  Assert.IsTrue(Snapshot.CleanShutdown);
end;

procedure TPrintAgentRuntimeTests.CancellationIsObservedImmediately;
var
  Cancellation: IPrintAgentCancellation;
begin
  Cancellation := TPrintAgentCancellation.Create;
  Assert.IsFalse(Cancellation.IsRequested);
  Cancellation.Request;
  Assert.IsTrue(Cancellation.IsRequested);
  Assert.IsTrue(Cancellation.WaitCancelled(0));
  Assert.IsTrue(Cancellation.WaitCancelled(100));
end;

procedure TPrintAgentRuntimeTests.StopReturnsOnTimeoutAndJoinsAfterRelease;
var
  BlockingDelay: TBlockingAgentDelay;
  DelayIntf: IPrintAgentDelay;
begin
  FConfig.ShutdownTimeoutMs := 50;
  BlockingDelay := TBlockingAgentDelay.Create;
  DelayIntf := BlockingDelay;
  ResetRuntime(False, DelayIntf);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FRuntime.StartBackground;
  Assert.IsTrue(BlockingDelay.Started.WaitFor(1000) = wrSignaled, 'Worker did not reach blocking delay.');
  FRuntime.Stop;
  Assert.IsTrue(FRuntime.ShutdownTimeout);
  Assert.IsTrue(FHostLockImpl.LeaseHeld);
  BlockingDelay.ReleaseGate.SetEvent;
  FRuntime.Stop;
  Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(FRuntime.ShutdownTimeout);
  Assert.IsFalse(FRuntime.StatusSnapshot.CleanShutdown);
  DelayIntf := nil;
end;

procedure TPrintAgentRuntimeTests.DestructorJoinsTimedOutWorkerAfterRelease;
var
  BlockingDelay: TBlockingAgentDelay;
  DelayIntf: IPrintAgentDelay;
begin
  FConfig.ShutdownTimeoutMs := 50;
  BlockingDelay := TBlockingAgentDelay.Create;
  DelayIntf := BlockingDelay;
  ResetRuntime(False, DelayIntf);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  FRuntime.StartBackground;
  Assert.IsTrue(BlockingDelay.Started.WaitFor(1000) = wrSignaled, 'Worker did not reach blocking delay.');
  FRuntime.Stop;
  Assert.IsTrue(FRuntime.ShutdownTimeout);
  Assert.IsTrue(FHostLockImpl.LeaseHeld);
  BlockingDelay.ReleaseGate.SetEvent;
  FRuntime.Free;
  FRuntime := nil;
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  Assert.IsTrue(HasDiagnosticCode('SHUTDOWN_TIMEOUT'));
  Assert.IsTrue(HasDiagnosticCode('STOPPED'));
  DelayIntf := nil;
end;

procedure TPrintAgentRuntimeTests.BlockedStartDocumentTimesOutShutdownAndEndsUnknownWithoutRetry;
var
  Profile: TPrinterProfile;
  Fake: TFakeWindowsPrintApi;
  WindowsBackend: IPrinterBackend;
  Snapshot: TAgentStatusSnapshot;
  AttemptID: Int64;
begin
  FConfig.ShutdownTimeoutMs := 50;
  Profile := MakeNominalProfile;
  FGeometry := MakeNominalGeometry(Profile);
  FProof := MakeProofWithInk(FGeometry, 100, 200, 300, 400);
  FMaterial := MakeMaterial(FGeometry, FProof, Profile.QueueName,
    Profile.ProfileID, Profile.Revision);
  SeedSingle;
  Fake := TFakeWindowsPrintApi.Create(Profile);
  Fake.BlockAt(wfcpStartDocument);
  Fake.RaiseOnStartDoc := True;
  WindowsBackend := TWindowsPrintBackend.Create(Profile, Fake, FClock,
    MakeBackendOptions(Profile));
  FBackend := WindowsBackend;
  ResetRuntime;
  try
    Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
    // One heartbeat at start; the due heartbeat at iteration start is the last
    // one while the single worker thread is blocked inside StartDocument.
    FClockImpl.AdvanceSeconds(6);
    FRuntime.StartBackground;
    Assert.IsTrue(Fake.WaitUntilBlocked(2000),
      'Worker did not reach the blocked StartDocument call.');
    AttemptID := 5000;
    Assert.AreEqual(1, FConnectionImpl.NextAttemptCount);
    Assert.AreEqual(1, FConnectionImpl.ClaimCount);
    Assert.AreEqual(1, FConnectionImpl.ArmCount);
    Assert.AreEqual(0, FConnectionImpl.FinishCount);
    Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
    Assert.IsTrue(FQueueImpl.AttemptDocumentTag(AttemptID) <> '');
    Assert.AreEqual(2, FConnectionImpl.HeartbeatCount);
    Assert.AreEqual(1, Fake.OpenJobCalls);
    Assert.AreEqual(1, Fake.StartDocCalls);
    Assert.AreEqual(0, Fake.DrawCalls);
    Assert.AreEqual(0, Fake.AbortCalls);
    Assert.IsTrue(FHostLockImpl.LeaseHeld);

    // No background heartbeat thread exists: advancing time while blocked
    // cannot publish a heartbeat, fence check or cancellation response.
    FClockImpl.AdvanceSeconds(25);
    Assert.AreEqual(2, FConnectionImpl.HeartbeatCount);

    FRuntime.Stop;
    Assert.IsTrue(FRuntime.ShutdownTimeout);
    Assert.IsTrue(HasDiagnosticCode('SHUTDOWN_TIMEOUT'));
    Assert.IsTrue(FHostLockImpl.LeaseHeld);
    Assert.AreEqual(0, FHostLockImpl.ReleaseCount);
    Assert.AreEqual(Ord(alsProcessing), Ord(FRuntime.State));
    Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
    Assert.AreEqual(0, FConnectionImpl.FinishCount);
    Assert.AreEqual(0, Fake.AbortCalls);
    Assert.AreEqual(1, Fake.ActiveSessionCount);
    Assert.AreEqual(2, FConnectionImpl.HeartbeatCount);

    Fake.ReleaseBlock;
    FRuntime.Stop;
    Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
    Assert.IsFalse(FHostLockImpl.LeaseHeld);
    Assert.AreEqual(1, FHostLockImpl.ReleaseCount);
    Assert.IsTrue(FRuntime.ShutdownTimeout);
    Assert.AreEqual(1, FConnectionImpl.ClaimCount);
    Assert.AreEqual(1, FConnectionImpl.ArmCount);
    Assert.AreEqual(1, FConnectionImpl.FinishCount);
    Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(AttemptID)));
    Assert.IsTrue(FQueueImpl.IsHeld);
    Assert.AreEqual(1, Fake.OpenJobCalls);
    Assert.AreEqual(1, Fake.StartDocCalls);
    Assert.AreEqual(0, Fake.DrawCalls);
    Assert.AreEqual(0, Fake.EndDocCalls);
    Assert.AreEqual(1, Fake.AbortCalls);
    Assert.AreEqual(0, Fake.ActiveSessionCount);
    Assert.AreEqual(1, Fake.DestroyedSessionCount);
    Assert.AreEqual(0, Fake.UnsafeSessionCloseCount);
    Snapshot := FRuntime.StatusSnapshot;
    Assert.AreEqual('STOPPED', Snapshot.LifecycleState);
    Assert.IsTrue(Snapshot.QueueHeld);
    Assert.AreEqual(1, Snapshot.AttemptsProcessed);
    Assert.AreEqual(0, Snapshot.Submitted);
    Assert.AreEqual(1, Snapshot.Unknown);
    Assert.IsFalse(Snapshot.CleanShutdown);
    Assert.IsTrue(HasDiagnosticCode('UNKNOWN'));
    Assert.IsTrue(HasDiagnosticCode('STOPPED'));
  finally
    Fake.ReleaseBlock;
    FRuntime.Stop;
    WindowsBackend := nil;
  end;
end;

procedure TPrintAgentRuntimeTests.EventDelayCancelsWithoutSleepLoop;
var
  Delay: IPrintAgentDelay;
  Cancellation: IPrintAgentCancellation;
begin
  Delay := TEventAgentDelay.Create;
  Cancellation := TPrintAgentCancellation.Create;
  Assert.IsTrue(Delay.Wait(0, nil));
  Assert.IsTrue(Delay.Wait(0, Cancellation));
  Cancellation.Request;
  Assert.IsFalse(Delay.Wait(1000, Cancellation));
end;

procedure TPrintAgentRuntimeTests.ProviderSatisfiesBackendPresenceUnderGate;
var
  Gate: TFakePhysicalTestGate;
  Provider: TFakeTestBackendProvider;
  Iteration: TAgentIterationResult;
begin
  // A provider alone is treated as backend presence only under the physical
  // test gate: start succeeds without any production backend and the attempt
  // resolves through the provider.
  SeedSingle(9001);
  Gate := TFakePhysicalTestGate.Create;
  Provider := TFakeTestBackendProvider.Create;
  Provider.Backend := FBackend;
  FRuntime.Free;
  FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, nil,
    FClock, FDiagnostics, FDelay, Gate, Provider);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, Provider.ResolveCount);
  // Both the runtime's pre-claim refusal and the processor's own
  // before-claim gate check consult the gate for one attempt.
  Assert.AreEqual(2, Gate.BeforeClaimCount);
end;

procedure TPrintAgentRuntimeTests.ProviderWithoutGateStaysUnavailable;
var
  Provider: TFakeTestBackendProvider;
begin
  // Without the gate the provider is ignored and the start stays backend
  // unavailable; the provider backend is never invoked.
  Provider := TFakeTestBackendProvider.Create;
  Provider.Backend := FBackend;
  FRuntime.Free;
  FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, nil,
    FClock, FDiagnostics, FDelay, nil, Provider);
  Assert.AreEqual(Ord(asoBackendUnavailable), Ord(FRuntime.Start));
  Assert.AreEqual(0, Provider.ResolveCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  FRuntime.Free;
  FRuntime := nil;
end;

procedure TPrintAgentRuntimeTests.DatabaseFailureAfterBackendAcceptRequiresUnclearExit;
var
  Gate: TFakePhysicalTestGate;
  Provider: TFakeTestBackendProvider;
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
begin
  // End to end through the processor and the runtime: the database fails
  // while committing the result after the backend accepted the label. Finish
  // raises a real EPrintQueueError and the later AttemptState read fails
  // inside the processor's error handler, so the exception leaves the
  // processor and the iteration carries only a default attempt record - no
  // attempt identity, no persisted state. The test ledger, which BeginSend
  // wrote before the physical send, is the only witness that a send happened,
  // so the supervised-test verdict must fail closed to exit 8 with no reprint
  // wording and no claim that the run stopped before any attempt.
  SeedSingle(9001);
  Gate := TFakePhysicalTestGate.Create;
  Gate.ModelLedger := True;
  Gate.LedgerMaxLabels := 1;
  Provider := TFakeTestBackendProvider.Create;
  Provider.Backend := FBackend;
  FQueueImpl.FailFinishWithQueueError := True;
  FQueueImpl.FailAttemptStateAfterFinishFailure := True;
  FRuntime.Free;
  FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, nil,
    FClock, FDiagnostics, FDelay, Gate, Provider);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioDisconnected), Ord(Iteration.Outcome));
  Assert.AreEqual<Int64>(0, Iteration.Attempt.AttemptID);
  Assert.IsFalse(Iteration.Attempt.BackendInvoked);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(1, Gate.BeginSendCount);
  Verdict := SupervisedTestSettledVerdict(Iteration, Gate.Status);
  Assert.AreEqual(8, Verdict.ExitCode);
  Assert.IsTrue(Pos('sent 1 of 1', Verdict.Summary) > 0, Verdict.Summary);
  Assert.IsTrue(Pos('unresolved: yes', Verdict.Summary) > 0, Verdict.Summary);
  Assert.IsTrue(Pos('reprint', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('reprint', Verdict.Summary) = 0, Verdict.Summary);
  Assert.IsTrue(Pos('before any attempt', Verdict.Guidance) = 0, Verdict.Guidance);
  Assert.IsTrue(Pos('before any send', Verdict.Guidance) = 0, Verdict.Guidance);
end;

end.

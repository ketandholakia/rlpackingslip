unit RL.PrintAgentReconnectTests;

interface

uses
  System.SysUtils,
  System.SyncObjs,
  DUnitX.TestFramework,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrintRecovery,
  RL.PrintAgent,
  RL.PrintAgentConfig,
  RL.PrintAgentDiagnostics,
  RL.PrintAgentLifecycle,
  RL.PrintAgentPorts,
  RL.PrintAgentQueueContract,
  RL.PrintAgentRuntime,
  RL.MockPrinterBackend,
  RL.MockPrintQueue,
  RL.PrintTestFixtures,
  RL.AgentTestDoubles;

type
  // Runs OnWait on the worker, which owns the fakes while the loop is active.
  TScriptedAgentDelay = class(TInterfacedObject, IPrintAgentDelay)
  public
    Requested: TArray<Integer>;
    OnWait: TFunc<Integer, Boolean>;
    Finished: TEvent;
    constructor Create;
    destructor Destroy; override;
    function Wait(Milliseconds: Integer;
      const Cancellation: IPrintAgentCancellation): Boolean;
  end;

  [TestFixture]
  TPrintAgentReconnectTests = class
  private
    FClockImpl: TMockPrinterClock;
    FBackendImpl: TMockPrinterBackend;
    FQueueImpl: TMockPrintQueue;
    FQueuePort: IPrintAgentQueuePort;
    FConnectionImpl: TFakeAgentQueueConnection;
    FConnection: IPrintAgentQueueConnection;
    FFactoryImpl: TFakeAgentQueueFactory;
    FFactory: IPrintAgentQueueConnectionFactory;
    FHostLockImpl: TFakeAgentHostLock;
    FHostLock: IPrintAgentHostLock;
    FDelayImpl: TScriptedAgentDelay;
    FDelay: IPrintAgentDelay;
    FBackend: IPrinterBackend;
    FClock: IPrinterClock;
    FConfig: TAgentConfiguration;
    FMaterial: TQueuedPrintMaterial;
    FRuntime: TPrintAgentRuntime;
    procedure SeedSingle(LabelID: Int64 = 9001);
    procedure Start(Expected: TAgentStartOutcome);
    procedure Step(Expected: TAgentIterationOutcome; State: TAgentLifecycleState);
    procedure LoseConnection;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure LostHeartbeatReconnectsAndSubmits;
    [Test] procedure UnconfirmedHeartbeatCommitReconnects;
    [Test] procedure UnconfirmedReconnectHeartbeatRetries;
    [Test] procedure LostClaimIsNeverReplayed;
    [Test] procedure ReconnectDelayGrowsToLimitThenResets;
    [Test] procedure BackgroundRecoversFromStartupOutage;
    [Test] procedure ReleasedStartupHoldResumes;
    [Test] procedure PausedAgentKeepsHeartbeating;
    [Test] procedure DeniedGateWhileHeldPausesAndResumes;
    [Test] procedure RepeatedConflictStopsForReview;
    [Test] procedure ConflictAfterSelectionStopsForReview;
    [Test] procedure PausedAgentStopsForUnresolvedAttempt;
    [Test] procedure ReconnectWaitsForHostOwnership;
    [Test] procedure StopDuringOutageReleasesHost;
  end;

implementation

constructor TScriptedAgentDelay.Create;
begin
  inherited Create;
  Finished := TEvent.Create(nil, True, False, '');
end;

destructor TScriptedAgentDelay.Destroy;
begin
  Finished.Free;
  inherited;
end;

function TScriptedAgentDelay.Wait(Milliseconds: Integer;
  const Cancellation: IPrintAgentCancellation): Boolean;
begin
  Requested := Requested + [Milliseconds];
  Result := not Cancellation.IsRequested and OnWait(Length(Requested));
  if not Result then Finished.SetEvent;
end;

procedure TPrintAgentReconnectTests.Setup;
var
  Geometry: TSlipGeometry;
begin
  FConfig := ExampleAgentConfiguration;
  Geometry := MakeGeometry;
  FMaterial := MakeMaterial(Geometry, MakeProof(Geometry));
  FQueueImpl := TMockPrintQueue.Create(FConfig.DatabaseProfile.RestoreEpoch, 7);
  FQueuePort := FQueueImpl;
  FConnectionImpl := TFakeAgentQueueConnection.Create(FQueueImpl);
  FConnection := FConnectionImpl;
  FFactoryImpl := TFakeAgentQueueFactory.Create;
  FFactoryImpl.Connection := FConnection;
  FFactory := FFactoryImpl;
  FHostLockImpl := TFakeAgentHostLock.Create;
  FHostLock := FHostLockImpl;
  FDelayImpl := TScriptedAgentDelay.Create;
  FDelay := FDelayImpl;
  FClockImpl := TMockPrinterClock.Create(EncodeDate(2026, 12, 23) + 0.5);
  FClock := FClockImpl;
  FBackendImpl := TMockPrinterBackend.Create(FClock);
  FBackend := FBackendImpl;
  FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory, FBackend,
    FClock, TPrintAgentDiagnostics.Create(128), FDelay);
end;

procedure TPrintAgentReconnectTests.TearDown;
begin
  FRuntime.Free;
  FRuntime := nil;
  FFactory := nil;
  FConnection := nil;
  FQueuePort := nil;
  FHostLock := nil;
  FDelay := nil;
  FBackend := nil;
  FClock := nil;
end;

procedure TPrintAgentReconnectTests.SeedSingle(LabelID: Int64);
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

procedure TPrintAgentReconnectTests.Start(Expected: TAgentStartOutcome);
begin
  Assert.AreEqual(AgentStartOutcomeCode(Expected), AgentStartOutcomeCode(FRuntime.Start));
end;

procedure TPrintAgentReconnectTests.Step(Expected: TAgentIterationOutcome;
  State: TAgentLifecycleState);
begin
  Assert.AreEqual(AgentIterationOutcomeCode(Expected),
    AgentIterationOutcomeCode(FRuntime.RunSingleIteration.Outcome));
  Assert.AreEqual(Ord(State), Ord(FRuntime.State));
end;

procedure TPrintAgentReconnectTests.LoseConnection;
begin
  FClockImpl.AdvanceSeconds(6);
  FConnectionImpl.FailHeartbeat(qekUnavailable);
end;

procedure TPrintAgentReconnectTests.LostHeartbeatReconnectsAndSubmits;
begin
  Start(asoReady);
  LoseConnection;
  Step(aioDisconnected, alsDisconnected);
  SeedSingle;
  Step(aioIdle, alsReady);
  Assert.AreEqual(2, FFactoryImpl.OpenCount, 'A fresh connection is opened');
  Assert.AreEqual(2, FConnectionImpl.InspectCount, 'Startup inspection is repeated');
  Assert.AreEqual(1, FHostLockImpl.AcquireCount, 'Host ownership is kept');
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  Step(aioProcessed, alsReady);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentReconnectTests.UnconfirmedHeartbeatCommitReconnects;
begin
  Start(asoReady);
  FClockImpl.AdvanceSeconds(6);
  FConnectionImpl.FailHeartbeat(qekCommitUnknown);
  Step(aioDisconnected, alsDisconnected);
  Assert.IsFalse(FRuntime.StatusSnapshot.RecoveryRequired);
  SeedSingle;
  Step(aioIdle, alsReady);
  Assert.AreEqual(2, FConnectionImpl.InspectCount, 'Startup inspection is repeated');
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  Step(aioProcessed, alsReady);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentReconnectTests.UnconfirmedReconnectHeartbeatRetries;
begin
  Start(asoReady);
  LoseConnection;
  Step(aioDisconnected, alsDisconnected);
  FConnectionImpl.FailHeartbeat(qekCommitUnknown);
  Step(aioDisconnected, alsDisconnected);
  Assert.IsFalse(FRuntime.StatusSnapshot.RecoveryRequired);
  // An attempt left in flight must still stop the agent after such a loss.
  FConnectionImpl.Startup.Status := assRecoveryRequired;
  Step(aioRecoveryRequired, alsRecoveryRequired);
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
end;

procedure TPrintAgentReconnectTests.LostClaimIsNeverReplayed;
begin
  SeedSingle;
  FConnectionImpl.FailClaim(qekUnavailable);
  Start(asoReady);
  Step(aioDisconnected, alsDisconnected);
  FConnectionImpl.Startup.Status := assRecoveryRequired;
  Step(aioRecoveryRequired, alsRecoveryRequired);
  Step(aioRecoveryRequired, alsRecoveryRequired);
  Assert.IsTrue(FRuntime.StatusSnapshot.RecoveryRequired);
  Assert.AreEqual(1, FConnectionImpl.ClaimCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentReconnectTests.ReconnectDelayGrowsToLimitThenResets;
const
  Expected: array[0..9] of Integer =
    (1000, 2000, 4000, 8000, 16000, 30000, 30000, 2000, 1000, 2000);
var
  I: Integer;
begin
  Start(asoReady);
  LoseConnection;
  FFactoryImpl.FailOpen := True;
  FDelayImpl.OnWait :=
    function(Count: Integer): Boolean
    begin
      if Count = 7 then FFactoryImpl.FailOpen := False;
      if Count = 8 then
      begin
        LoseConnection;
        FFactoryImpl.FailOpen := True;
      end;
      Result := Count < Length(Expected);
    end;
  FRuntime.StartBackground;
  Assert.AreEqual(Ord(wrSignaled), Ord(FDelayImpl.Finished.WaitFor(5000)));
  FRuntime.Stop;
  Assert.AreEqual(Integer(Length(Expected)), Integer(Length(FDelayImpl.Requested)));
  for I := 0 to High(Expected) do
    Assert.AreEqual(Expected[I], FDelayImpl.Requested[I], 'Wait ' + IntToStr(I));
end;

procedure TPrintAgentReconnectTests.BackgroundRecoversFromStartupOutage;
begin
  FFactoryImpl.FailOpen := True;
  Start(asoDisconnected);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
  FFactoryImpl.FailOpen := False;
  SeedSingle;
  FDelayImpl.OnWait :=
    function(Count: Integer): Boolean
    begin
      Result := Count < 2;
    end;
  FRuntime.StartBackground;
  Assert.AreEqual(Ord(wrSignaled), Ord(FDelayImpl.Finished.WaitFor(5000)));
  FRuntime.Stop;
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
end;

procedure TPrintAgentReconnectTests.ReleasedStartupHoldResumes;
begin
  SeedSingle;
  FConnectionImpl.Startup.Status := assQueueHeld;
  Start(asoQueueHeld);
  Step(aioQueueHeld, alsPaused);
  Assert.IsTrue(FHostLockImpl.LeaseHeld);
  Step(aioQueueHeld, alsPaused);
  Assert.AreEqual(2, FFactoryImpl.OpenCount, 'A held queue is watched on one connection');
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  FConnectionImpl.Startup.Status := assClean;
  Step(aioIdle, alsReady);
  Assert.IsFalse(FRuntime.StatusSnapshot.QueueHeld);
  Step(aioProcessed, alsReady);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentReconnectTests.PausedAgentKeepsHeartbeating;
begin
  Start(asoReady);
  FConnectionImpl.FailNextAttempt(qekHeld);
  Step(aioQueueHeld, alsPaused);
  FConnectionImpl.Startup.Status := assQueueHeld;
  FClockImpl.AdvanceSeconds(6);
  Step(aioQueueHeld, alsPaused);
  Assert.AreEqual(2, FConnectionImpl.HeartbeatCount);
end;

procedure TPrintAgentReconnectTests.DeniedGateWhileHeldPausesAndResumes;
begin
  // Firebird reports a held gate to RL_NEXT_ATTEMPT as RL_ACCESS_DENIED.
  Assert.AreEqual(Ord(qekConflict), Ord(MapAgentDatabaseErrorCode(335544517)));
  Start(asoReady);
  SeedSingle;
  FConnectionImpl.FailNextAttempt(qekConflict);
  FConnectionImpl.Startup.Status := assQueueHeld;
  Step(aioQueueHeld, alsPaused);
  Assert.IsTrue(FRuntime.StatusSnapshot.QueueHeld);
  FConnectionImpl.Startup.Status := assClean;
  Step(aioIdle, alsReady);
  Step(aioProcessed, alsReady);
end;

procedure TPrintAgentReconnectTests.RepeatedConflictStopsForReview;
var
  I: Integer;
begin
  Start(asoReady);
  SeedSingle;
  for I := 1 to 5 do
  begin
    FConnectionImpl.FailNextAttempt(qekConflict);
    Step(aioIdle, alsReady);
  end;
  FConnectionImpl.FailNextAttempt(qekConflict);
  Step(aioRecoveryRequired, alsRecoveryRequired);
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
end;

procedure TPrintAgentReconnectTests.ConflictAfterSelectionStopsForReview;
begin
  Start(asoReady);
  SeedSingle;
  FConnectionImpl.FailClaim(qekConflict);
  Step(aioRecoveryRequired, alsRecoveryRequired);
  Assert.AreEqual(1, FConnectionImpl.ClaimCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintAgentReconnectTests.PausedAgentStopsForUnresolvedAttempt;
begin
  Start(asoReady);
  FConnectionImpl.FailNextAttempt(qekHeld);
  Step(aioQueueHeld, alsPaused);
  FConnectionImpl.Startup.Status := assRecoveryRequired;
  Step(aioRecoveryRequired, alsRecoveryRequired);
end;

procedure TPrintAgentReconnectTests.ReconnectWaitsForHostOwnership;
begin
  FFactoryImpl.FailOpen := True;
  Start(asoDisconnected);
  FFactoryImpl.FailOpen := False;
  FHostLockImpl.Busy := True;
  Step(aioDisconnected, alsDisconnected);
  Assert.AreEqual(1, FFactoryImpl.OpenCount, 'No queue access without host ownership');
  FHostLockImpl.Busy := False;
  Step(aioIdle, alsReady);
end;

procedure TPrintAgentReconnectTests.StopDuringOutageReleasesHost;
begin
  Start(asoReady);
  LoseConnection;
  FFactoryImpl.FailOpen := True;
  Step(aioDisconnected, alsDisconnected);
  Step(aioDisconnected, alsDisconnected);
  Assert.IsTrue(FHostLockImpl.LeaseHeld);
  FRuntime.Stop;
  Assert.AreEqual(Ord(alsStopped), Ord(FRuntime.State));
  Assert.IsFalse(FHostLockImpl.LeaseHeld);
end;

end.

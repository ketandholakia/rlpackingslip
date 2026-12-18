unit RL.PrintAgentTests;

interface

uses
  DUnitX.TestFramework,
  RL.PrintAgent;

type
  [TestFixture]
  TPrintAgentTests = class
  public
    [Test] procedure LockPrecedesConnectionAndOutlivesQueue;
    [Test] procedure BusyHostPreventsQueueAccess;
    [Test] procedure FailedQueueOpenReleasesOwnership;
    [Test] procedure ProbeUsesApprovedGenerationWithoutHeartbeat;
    [Test] procedure FailedHeartbeatIsNotRetried;
  end;

implementation

type
  TAgentHarness = class(TInterfacedObject, IPrintAgentHostLock, IPrintAgentQueueFactory)
  public
    Events: string;
    Busy, FailOpen, FailHeartbeat: Boolean;
    ObservedGeneration: Int64;
    NextProbe: TClaimProbeResult;
    function TryAcquire: IPrintAgentLease;
    function OpenQueue: IPrintAgentQueue;
  end;

  TFakeLease = class(TInterfacedObject, IPrintAgentLease)
  private
    FHarness: TAgentHarness;
  public
    constructor Create(Harness: TAgentHarness);
    destructor Destroy; override;
  end;

  TFakeQueue = class(TInterfacedObject, IPrintAgentQueue)
  private
    FHarness: TAgentHarness;
  public
    constructor Create(Harness: TAgentHarness);
    destructor Destroy; override;
    procedure PublishHeartbeat(Generation: Int64);
    function ProbeClaim(Generation: Int64): TClaimProbeResult;
  end;

function TAgentHarness.TryAcquire: IPrintAgentLease;
begin
  Events := Events + 'lock ';
  Result := nil;
  if not Busy then
    Result := TFakeLease.Create(Self);
end;

function TAgentHarness.OpenQueue: IPrintAgentQueue;
begin
  Events := Events + 'open ';
  if FailOpen then
    raise EPrintAgentError.Create('Fixture queue open failed.');
  Result := TFakeQueue.Create(Self);
end;

constructor TFakeLease.Create(Harness: TAgentHarness);
begin
  inherited Create;
  FHarness := Harness;
end;

destructor TFakeLease.Destroy;
begin
  FHarness.Events := FHarness.Events + 'unlock ';
  inherited;
end;

constructor TFakeQueue.Create(Harness: TAgentHarness);
begin
  inherited Create;
  FHarness := Harness;
end;

destructor TFakeQueue.Destroy;
begin
  FHarness.Events := FHarness.Events + 'close ';
  inherited;
end;

procedure TFakeQueue.PublishHeartbeat(Generation: Int64);
begin
  FHarness.Events := FHarness.Events + 'heartbeat ';
  FHarness.ObservedGeneration := Generation;
  if FHarness.FailHeartbeat then
    raise EPrintAgentError.Create('Fixture heartbeat failed.');
end;

function TFakeQueue.ProbeClaim(Generation: Int64): TClaimProbeResult;
begin
  FHarness.Events := FHarness.Events + 'probe ';
  FHarness.ObservedGeneration := Generation;
  Result := FHarness.NextProbe;
end;

procedure TPrintAgentTests.LockPrecedesConnectionAndOutlivesQueue;
var
  Harness: TAgentHarness;
  HostLock: IPrintAgentHostLock;
  Agent: TPrintAgent;
begin
  Harness := TAgentHarness.Create;
  HostLock := Harness;
  Agent := TPrintAgent.Create(HostLock, Harness, 42);
  try
    Agent.Heartbeat;
    Assert.IsTrue(Harness.ObservedGeneration = 42);
    Assert.AreEqual('lock open heartbeat ', Harness.Events);
  finally
    Agent.Free;
  end;
  Assert.AreEqual('lock open heartbeat close unlock ', Harness.Events);
end;

procedure TPrintAgentTests.BusyHostPreventsQueueAccess;
var
  Harness: TAgentHarness;
  HostLock: IPrintAgentHostLock;
begin
  Harness := TAgentHarness.Create;
  HostLock := Harness;
  Harness.Busy := True;
  Assert.WillRaise(
    procedure
    begin
      TPrintAgent.Create(HostLock, Harness, 42).Free;
    end, EPrintAgentAlreadyRunning);
  Assert.AreEqual('lock ', Harness.Events);
end;

procedure TPrintAgentTests.FailedQueueOpenReleasesOwnership;
var
  Harness: TAgentHarness;
  HostLock: IPrintAgentHostLock;
begin
  Harness := TAgentHarness.Create;
  HostLock := Harness;
  Harness.FailOpen := True;
  Assert.WillRaise(
    procedure
    begin
      TPrintAgent.Create(HostLock, Harness, 42).Free;
    end, EPrintAgentError);
  Assert.AreEqual('lock open unlock ', Harness.Events);
end;

procedure TPrintAgentTests.ProbeUsesApprovedGenerationWithoutHeartbeat;
var
  Harness: TAgentHarness;
  HostLock: IPrintAgentHostLock;
  Agent: TPrintAgent;
begin
  Harness := TAgentHarness.Create;
  HostLock := Harness;
  Agent := TPrintAgent.Create(HostLock, Harness, 42);
  try
    Assert.IsTrue(Agent.ProbeClaim = cpNoCandidate);
    Harness.NextProbe := cpRolledBack;
    Assert.IsTrue(Agent.ProbeClaim = cpRolledBack);
    Assert.IsTrue(Harness.ObservedGeneration = 42);
  finally
    Agent.Free;
  end;
  Assert.AreEqual('lock open probe probe close unlock ', Harness.Events);
end;

procedure TPrintAgentTests.FailedHeartbeatIsNotRetried;
var
  Harness: TAgentHarness;
  HostLock: IPrintAgentHostLock;
  Agent: TPrintAgent;
begin
  Harness := TAgentHarness.Create;
  HostLock := Harness;
  Harness.FailHeartbeat := True;
  Agent := TPrintAgent.Create(HostLock, Harness, 42);
  try
    Assert.WillRaise(procedure begin Agent.Heartbeat; end, EPrintAgentError);
  finally
    Agent.Free;
  end;
  Assert.AreEqual('lock open heartbeat close unlock ', Harness.Events);
end;

end.

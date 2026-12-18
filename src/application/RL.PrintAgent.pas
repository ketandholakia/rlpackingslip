unit RL.PrintAgent;

interface

uses
  System.SysUtils;

type
  EPrintAgentError = class(Exception);
  EPrintAgentAlreadyRunning = class(EPrintAgentError);
  TClaimProbeResult = (cpNoCandidate, cpRolledBack);

  IPrintAgentLease = interface
  end;

  IPrintAgentHostLock = interface
    // The caller must acquire and release the lease on the same thread.
    function TryAcquire: IPrintAgentLease;
  end;

  IPrintAgentQueue = interface
    ['{B37C5295-B0CC-4F73-9AEA-CA6644CEB917}']
    procedure PublishHeartbeat(Generation: Int64);
    // Claim at most one candidate in a rollback-only transaction. No token
    // or snapshot leaves the transaction, and there is no submission step.
    function ProbeClaim(Generation: Int64): TClaimProbeResult;
  end;

  IPrintAgentQueueFactory = interface
    function OpenQueue: IPrintAgentQueue;
  end;

  TPrintAgent = class
  private
    FLease: IPrintAgentLease;
    FQueue: IPrintAgentQueue;
    FGeneration: Int64;
  public
    constructor Create(const HostLock: IPrintAgentHostLock;
      const QueueFactory: IPrintAgentQueueFactory; Generation: Int64);
    destructor Destroy; override;
    procedure Heartbeat;
    function ProbeClaim: TClaimProbeResult;
  end;

implementation

constructor TPrintAgent.Create(const HostLock: IPrintAgentHostLock;
  const QueueFactory: IPrintAgentQueueFactory; Generation: Int64);
begin
  inherited Create;
  if (HostLock = nil) or (QueueFactory = nil) or (Generation <= 0) then
    raise EPrintAgentError.Create('The print agent requires a host lock, queue factory and approved generation.');
  FGeneration := Generation;
  FLease := HostLock.TryAcquire;
  if FLease = nil then
    raise EPrintAgentAlreadyRunning.Create('A Radhe Print Agent already owns this host.');
  FQueue := QueueFactory.OpenQueue;
  if FQueue = nil then
    raise EPrintAgentError.Create('The print agent queue could not be opened.');
end;

destructor TPrintAgent.Destroy;
begin
  // Close the worker connection before allowing a successor to acquire the host.
  try
    FQueue := nil;
  finally
    FLease := nil;
    inherited;
  end;
end;

procedure TPrintAgent.Heartbeat;
begin
  FQueue.PublishHeartbeat(FGeneration);
end;

function TPrintAgent.ProbeClaim: TClaimProbeResult;
begin
  Result := FQueue.ProbeClaim(FGeneration);
end;

end.

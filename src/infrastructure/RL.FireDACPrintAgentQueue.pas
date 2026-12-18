unit RL.FireDACPrintAgentQueue;

interface

uses
  RL.DatabaseConnections,
  RL.PrintAgent;

function CreateFireDACPrintAgentQueueFactory(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintAgentQueueFactory;

implementation

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  FireDAC.Stan.Option,
  RL.FireDACConnector,
  RL.MigrationManifest;

type
  TFireDACPrintAgentQueue = class(TFireDACSession, IPrintAgentQueue)
  private
    procedure StartQueueTransaction;
    function PrepareProcedure(const Name: string): TFDStoredProc;
  public
    procedure PublishHeartbeat(Generation: Int64);
    function ProbeClaim(Generation: Int64): TClaimProbeResult;
  end;

  TFireDACPrintAgentConnector = class(TFireDACConnector)
  public
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection; override;
  end;

  TFireDACPrintAgentQueueFactory = class(TInterfacedObject, IPrintAgentQueueFactory)
  private
    FConnections: IDatabaseConnectionFactory;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function OpenQueue: IPrintAgentQueue;
  end;

function CreateFireDACPrintAgentQueueFactory(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintAgentQueueFactory;
var
  Connector: IDatabaseConnector;
  Connections: IDatabaseConnectionFactory;
begin
  ValidateDatabaseProfile(Profile);
  if Profile.RoleName <> 'RL_AGENT' then
    raise EPrintAgentError.Create('An RL_AGENT database profile is required.');
  Connector := TFireDACPrintAgentConnector.Create(Profile.VendorLibraryPath);
  Connections := TVerifiedDatabaseConnectionFactory.Create(Profile, FoundationMigrationManifest,
    Credentials, Connector);
  Result := TFireDACPrintAgentQueueFactory.Create(Connections);
end;

function TFireDACPrintAgentConnector.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
var
  Connection: TFDConnection;
begin
  if Profile.RoleName <> 'RL_AGENT' then
    raise EPrintAgentError.Create('An RL_AGENT database profile is required.');
  Connection := OpenVerifiedTransport(Profile, Credential, False);
  try
    Result := TFireDACPrintAgentQueue.Create(Connection, Self);
  except
    Connection.Free;
    raise;
  end;
end;

constructor TFireDACPrintAgentQueueFactory.Create(const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

function TFireDACPrintAgentQueueFactory.OpenQueue: IPrintAgentQueue;
var
  Connection: IDatabaseConnection;
begin
  Connection := FConnections.OpenConnection;
  if not Supports(Connection, IPrintAgentQueue, Result) then
    raise EPrintAgentError.Create('The verified connection does not expose the print agent queue.');
end;

procedure TFireDACPrintAgentQueue.StartQueueTransaction;
begin
  if FConnection.InTransaction then
    raise EPrintAgentError.Create('The print agent connection already has an active transaction.');
  FConnection.TxOptions.AutoCommit := False;
  FConnection.TxOptions.AutoStart := False;
  FConnection.TxOptions.AutoStop := False;
  FConnection.TxOptions.EnableNested := False;
  FConnection.TxOptions.Isolation := xiReadCommitted;
  FConnection.StartTransaction;
end;

function TFireDACPrintAgentQueue.PrepareProcedure(const Name: string): TFDStoredProc;
begin
  Result := TFDStoredProc.Create(nil);
  try
    Result.Connection := FConnection;
    Result.FetchOptions.Items := Result.FetchOptions.Items + [fiMeta];
    Result.StoredProcName := Name;
    Result.Prepare;
  except
    Result.Free;
    raise;
  end;
end;

procedure TFireDACPrintAgentQueue.PublishHeartbeat(Generation: Int64);
var
  Command: TFDStoredProc;
begin
  try
    StartQueueTransaction;
    try
      Command := PrepareProcedure('RL_AGENT_HEARTBEAT');
      try
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ExecProc;
      finally
        Command.Free;
      end;
    except
      FConnection.Rollback;
      raise;
    end;
    if not FConnection.InTransaction then
      raise EPrintAgentError.Create('The heartbeat transaction ended unexpectedly.');
    FConnection.Commit;
  except
    // A failed or unconfirmed heartbeat ends this run. Do not replay it.
    raise EPrintAgentError.Create('The database heartbeat failed or could not be confirmed.');
  end;
end;

function TFireDACPrintAgentQueue.ProbeClaim(Generation: Int64): TClaimProbeResult;
var
  Command: TFDStoredProc;
  AttemptID: Int64;
  Fence: string;
begin
  Result := cpNoCandidate;
  try
    StartQueueTransaction;
    try
      Command := PrepareProcedure('RL_NEXT_ATTEMPT');
      try
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ExecProc;
        if Command.ParamByName('ATTEMPT_ID').IsNull then
          Exit;
        AttemptID := Command.ParamByName('ATTEMPT_ID').AsLargeInt;
      finally
        Command.Free;
      end;

      Command := PrepareProcedure('RL_CLAIM_ATTEMPT');
      try
        Command.ParamByName('P_ATTEMPT_ID').AsLargeInt := AttemptID;
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ExecProc;
        Fence := Trim(Command.ParamByName('FENCE_TOKEN').AsString);
        if Length(Fence) <> 36 then
          raise EPrintAgentError.Create('The database did not return a valid attempt fence.');
        StringToGUID('{' + Fence + '}');
        Result := cpRolledBack;
      finally
        Command.Free;
      end;
    finally
      if not FConnection.InTransaction then
        raise EPrintAgentError.Create('The claim probe transaction ended unexpectedly.');
      FConnection.Rollback;
    end;
  except
    raise EPrintAgentError.Create('The fenced claim probe or its rollback could not be confirmed.');
  end;
end;

end.

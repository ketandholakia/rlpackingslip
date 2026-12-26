unit RL.FireDACPrintAgentQueue;

interface

uses
  RL.DatabaseConnections,
  RL.PrintAgent,
  RL.PrintAgentPorts;

function CreateFireDACPrintAgentQueueFactory(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintAgentQueueFactory;

function CreateFireDACPrintAgentQueueConnectionFactory(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintAgentQueueConnectionFactory;

implementation

uses
  System.SysUtils,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Error,
  FireDAC.Stan.Option,
  FireDAC.Stan.Param,
  RL.FireDACConnector,
  RL.MigrationManifest,
  RL.PrintAgentQueueContract,
  RL.PrintRecovery,
  RL.SchemaCompatibility;

type
  TFireDACPrintAgentQueue = class(TFireDACSession, IPrintAgentQueue, IPrintAgentQueueConnection)
  private
    FEpoch: string;
    FLastGeneration: Int64;
    FSessionLost: Boolean;
    procedure StartQueueTransaction;
    function PrepareProcedure(const Name: string): TFDStoredProc;
    procedure RunTransaction(WriteOperation: Boolean; const Work: TProc);
    function MapDatabaseException(E: EFDDBEngineException): EPrintQueueError;
    function ReadTextParam(Command: TFDStoredProc; const Name: string): string;
    function ReadInt64Param(Command: TFDStoredProc; const Name: string): Int64;
    function ReadFenceParam(Command: TFDStoredProc; const Name: string): string;
    procedure RequirePositive(Value: Int64; const FieldName: string);
    procedure VerifyClaimIdentity(Command: TFDStoredProc;
      AttemptID, Generation: Int64; const Epoch: string; out Claim: TQueueClaim);
  public
    procedure PublishHeartbeat(Generation: Int64);
    function ProbeClaim(Generation: Int64): TClaimProbeResult;
    function NextAttempt(Generation: Int64; out AttemptID: Int64): Boolean;
    function Claim(AttemptID: Int64; Generation: Int64; const Epoch: string): TQueueClaim;
    function ReadMaterial(const Claim: TQueueClaim; Generation: Int64): TQueuedPrintMaterial;
    function Arm(const Claim: TQueueClaim; Generation: Int64;
      const BindingHash: string): TQueueAuthorization;
    procedure Finish(const Claim: TQueueClaim; Generation: Int64;
      const Authorization: TQueueAuthorization; State: TQueueAttemptState;
      const QueueName, DocumentTag: string; ExternalJobID, BytesAccepted: Int64;
      const ErrorText: string);
    function TryStoredReceipt(const Claim: TQueueClaim; Generation: Int64): TQueueStoredReceipt;
    function AttemptState(AttemptID: Int64): TQueueAttemptState;
    function InspectAttempt(AttemptID: Int64): TQueueAttemptIdentity;
    function InspectStartup(Generation: Int64): TAgentStartupInspection;
    function SupportedCapabilities: TAgentQueueCapabilities;
    function QueueContractDetail: string;
  end;

  TFireDACPrintAgentConnector = class(TFireDACConnector)
  public
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection; override;
  end;

  TFireDACPrintAgentQueueFactory = class(TInterfacedObject, IPrintAgentQueueFactory,
    IPrintAgentQueueConnectionFactory)
  private
    FConnections: IDatabaseConnectionFactory;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function OpenQueue: IPrintAgentQueue;
    function Open: IPrintAgentQueueConnection;
  end;

function HasProtectedAgentContract(Connection: TFDConnection): Boolean;
var
  Inventory: TArray<TMigrationStamp>;
  Stamp: TMigrationStamp;
begin
  Result := False;
  Inventory := ReadFireDACMigrationInventory(Connection, False, False);
  for Stamp in Inventory do
    if (Stamp.Version = 13) and SameText(Stamp.Checksum, ProtectedAgentQueueContractSHA256) then
      Exit(True);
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
  Connections := TVerifiedDatabaseConnectionFactory.Create(Profile, CurrentMigrationManifest,
    Credentials, Connector);
  Result := TFireDACPrintAgentQueueFactory.Create(Connections);
end;

function CreateFireDACPrintAgentQueueConnectionFactory(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintAgentQueueConnectionFactory;
var
  Connector: IDatabaseConnector;
  Connections: IDatabaseConnectionFactory;
  Factory: TFireDACPrintAgentQueueFactory;
begin
  ValidateDatabaseProfile(Profile);
  if Profile.RoleName <> 'RL_AGENT' then
    raise EPrintAgentError.Create('An RL_AGENT database profile is required.');
  Connector := TFireDACPrintAgentConnector.Create(Profile.VendorLibraryPath);
  Connections := TVerifiedDatabaseConnectionFactory.Create(Profile, CurrentMigrationManifest,
    Credentials, Connector);
  Factory := TFireDACPrintAgentQueueFactory.Create(Connections);
  Result := Factory;
end;

function TFireDACPrintAgentConnector.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
var
  Connection: TFDConnection;
  Session: TFireDACPrintAgentQueue;
begin
  if Profile.RoleName <> 'RL_AGENT' then
    raise EPrintAgentError.Create('An RL_AGENT database profile is required.');
  Connection := OpenVerifiedTransport(Profile, Credential, False);
  try
    if Length(Profile.RestoreEpoch) <> 36 then
      raise EPrintAgentError.Create('An approved restore epoch is required.');
    StringToGUID('{' + Profile.RestoreEpoch + '}');
    try
      if not HasProtectedAgentContract(Connection) then
        raise EPrintQueueError.Create(qekContractGap, 'MIGRATION_013_REQUIRED');
    except
      on E: EPrintQueueError do raise;
      on E: Exception do
        raise EPrintQueueError.Create(qekContractGap, 'MIGRATION_013_REQUIRED');
    end;
    Session := TFireDACPrintAgentQueue.Create(Connection, Self);
    Session.FEpoch := UpperCase(Profile.RestoreEpoch);
    Result := Session;
  except
    Connection.Free;
    raise;
  end;
end;

constructor TFireDACPrintAgentQueueFactory.Create(
  const Connections: IDatabaseConnectionFactory);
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

function TFireDACPrintAgentQueueFactory.Open: IPrintAgentQueueConnection;
var
  Connection: IDatabaseConnection;
begin
  Connection := FConnections.OpenConnection;
  if not Supports(Connection, IPrintAgentQueueConnection, Result) then
    raise EPrintQueueError.Create(qekContractGap,
      'The verified connection does not expose the protected agent queue contract.');
end;

procedure TFireDACPrintAgentQueue.StartQueueTransaction;
begin
  // FireDAC would silently reopen a lost connection without identity checks.
  if FSessionLost or not FConnection.Connected then
    raise EPrintQueueError.Create(qekUnavailable, 'The queue session was lost.');
  if FConnection.InTransaction then
    raise EPrintQueueError.Create(qekConflict, 'The queue connection already has an active transaction.');
  FConnection.TxOptions.AutoCommit := False;
  FConnection.TxOptions.AutoStart := False;
  FConnection.TxOptions.AutoStop := False;
  FConnection.TxOptions.EnableNested := False;
  FConnection.TxOptions.Isolation := xiReadCommitted;
  FConnection.TxOptions.Params.Text := 'nowait';
  FConnection.StartTransaction;
end;

function TFireDACPrintAgentQueue.PrepareProcedure(const Name: string): TFDStoredProc;
begin
  Result := TFDStoredProc.Create(nil);
  try
    Result.Connection := FConnection;
    Result.FetchOptions.Items := Result.FetchOptions.Items + [fiMeta, fiBlobs];
    Result.StoredProcName := Name;
    Result.Prepare;
  except
    Result.Free;
    raise;
  end;
end;

function TFireDACPrintAgentQueue.MapDatabaseException(
  E: EFDDBEngineException): EPrintQueueError;
var
  I: Integer;
  Kind: TQueueErrorKind;
begin
  for I := 0 to E.ErrorCount - 1 do
  begin
    Kind := MapAgentDatabaseErrorCode(E.Errors[I].ErrorCode);
    if Kind <> qekUnavailable then
      Exit(EPrintQueueError.Create(Kind, 'Protected queue operation failed.'));
  end;
  Result := EPrintQueueError.Create(qekUnavailable, 'Protected queue operation failed.');
end;

procedure TFireDACPrintAgentQueue.RunTransaction(WriteOperation: Boolean;
  const Work: TProc);
begin
  try
    StartQueueTransaction;
    try
      Work();
      if WriteOperation then
      begin
        try
          CommitAndVerify(FConnection);
        except
          FSessionLost := True;
          raise EPrintQueueError.Create(qekCommitUnknown,
            'The queue transaction commit could not be confirmed.');
        end;
      end
      else
      begin
        if not FConnection.InTransaction then
          raise EPrintQueueError.Create(qekUnavailable,
            'The read transaction ended unexpectedly.');
        FConnection.Rollback;
      end;
    except
      on E: EPrintQueueError do
      begin
        try if FConnection.InTransaction then FConnection.Rollback; except end;
        raise;
      end;
      on E: EFDDBEngineException do
      begin
        try if FConnection.InTransaction then FConnection.Rollback; except end;
        raise MapDatabaseException(E);
      end;
      on E: Exception do
      begin
        try if FConnection.InTransaction then FConnection.Rollback; except end;
        raise EPrintQueueError.Create(qekUnavailable, 'The protected queue operation failed.');
      end;
    end;
  except
    on E: EPrintQueueError do raise;
    on E: EFDDBEngineException do raise MapDatabaseException(E);
    on E: Exception do
      raise EPrintQueueError.Create(qekUnavailable, 'The queue transaction could not be opened.');
  end;
end;

function TFireDACPrintAgentQueue.ReadTextParam(Command: TFDStoredProc;
  const Name: string): string;
var
  Param: TFDParam;
begin
  Param := Command.ParamByName(Name);
  if Param.IsNull then Result := ''
  else Result := Trim(Param.AsWideString);
end;

function TFireDACPrintAgentQueue.ReadInt64Param(Command: TFDStoredProc;
  const Name: string): Int64;
var
  Param: TFDParam;
begin
  Param := Command.ParamByName(Name);
  if Param.IsNull then Result := 0
  else Result := Param.AsLargeInt;
end;

procedure TFireDACPrintAgentQueue.RequirePositive(Value: Int64;
  const FieldName: string);
begin
  if Value <= 0 then
    raise EPrintQueueError.Create(qekContractGap,
      'The protected queue contract returned an invalid ' + FieldName + '.');
end;

procedure TFireDACPrintAgentQueue.VerifyClaimIdentity(Command: TFDStoredProc;
  AttemptID, Generation: Int64; const Epoch: string; out Claim: TQueueClaim);
var
  Fence: string;
begin
  Claim := Default(TQueueClaim);
  Claim.JobID := ReadInt64Param(Command, 'JOB_ID');
  Claim.JobItemID := ReadInt64Param(Command, 'JOB_ITEM_ID');
  Claim.AttemptID := ReadInt64Param(Command, 'ATTEMPT_ID');
  Claim.LabelID := ReadInt64Param(Command, 'ISSUED_LABEL_ID');
  Claim.DispatchID := ReadInt64Param(Command, 'DISPATCH_ID');
  Claim.DispatchRevision := Integer(ReadInt64Param(Command, 'DISPATCH_REVISION'));
  Claim.CopyNumber := Integer(ReadInt64Param(Command, 'COPY_NUMBER'));
  Claim.AgentID := ReadInt64Param(Command, 'AGENT_ID');
  Claim.AgentGeneration := ReadInt64Param(Command, 'AGENT_GENERATION');
  Fence := ReadFenceParam(Command, 'FENCE_TOKEN');
  Claim.Epoch := ReadTextParam(Command, 'RESTORE_EPOCH');
  Claim.ProfileID := ReadInt64Param(Command, 'PROFILE_ID');
  Claim.ProfileRevision := Integer(ReadInt64Param(Command, 'PROFILE_REVISION'));
  Claim.BindingHash := ReadTextParam(Command, 'BINDING_HASH');
  Claim.QueueName := ReadTextParam(Command, 'QUEUE_NAME');
  Claim.SubmissionState := ReadTextParam(Command, 'SUBMISSION_STATE');
  RequirePositive(Claim.JobID, 'JOB_ID');
  RequirePositive(Claim.JobItemID, 'JOB_ITEM_ID');
  RequirePositive(Claim.AttemptID, 'ATTEMPT_ID');
  RequirePositive(Claim.LabelID, 'ISSUED_LABEL_ID');
  RequirePositive(Claim.DispatchID, 'DISPATCH_ID');
  RequirePositive(Claim.DispatchRevision, 'DISPATCH_REVISION');
  RequirePositive(Claim.CopyNumber, 'COPY_NUMBER');
  RequirePositive(Claim.AgentID, 'AGENT_ID');
  RequirePositive(Claim.AgentGeneration, 'AGENT_GENERATION');
  RequirePositive(Claim.ProfileID, 'PROFILE_ID');
  RequirePositive(Claim.ProfileRevision, 'PROFILE_REVISION');
  if (Claim.AttemptID <> AttemptID) or (Claim.AgentGeneration <> Generation) or
     (Claim.Epoch <> Epoch) or (Fence = '') or (Claim.BindingHash = '') or
     (Claim.QueueName = '') or (Claim.SubmissionState = '') then
    raise EPrintQueueError.Create(qekContractGap,
      'The protected claim response does not match the requested identity.');
  Claim.FenceToken := Fence;
end;

function TFireDACPrintAgentQueue.ReadFenceParam(Command: TFDStoredProc;
  const Name: string): string;
var
  Value: string;
begin
  Value := ReadTextParam(Command, Name);
  if (Length(Value) <> 36) or (Copy(Value, 9, 1) <> '-') or (Copy(Value, 14, 1) <> '-') or
     (Copy(Value, 19, 1) <> '-') or (Copy(Value, 24, 1) <> '-') then
    raise EPrintQueueError.Create(qekContractGap, 'The database did not return a valid attempt fence.');
  try
    StringToGUID('{' + Value + '}');
  except
    on E: Exception do
      raise EPrintQueueError.Create(qekContractGap, 'The database did not return a valid attempt fence.');
  end;
  Result := Value;
end;

procedure TFireDACPrintAgentQueue.PublishHeartbeat(Generation: Int64);
begin
  if Generation <= 0 then
    raise EPrintQueueError.Create(qekInvalidInput, 'An approved generation is required.');
  FLastGeneration := Generation;
  RunTransaction(True,
    procedure
    var
      Command: TFDStoredProc;
    begin
      Command := PrepareProcedure('RL_PRINT_HEARTBEAT');
      try
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ParamByName('P_EPOCH').AsString := FEpoch;
        Command.ExecProc;
      finally
        Command.Free;
      end;
    end);
end;

function TFireDACPrintAgentQueue.ProbeClaim(Generation: Int64): TClaimProbeResult;
var
  Claimed: Boolean;
begin
  if Generation <= 0 then
    raise EPrintQueueError.Create(qekInvalidInput, 'An approved generation is required.');
  FLastGeneration := Generation;
  Claimed := False;
  RunTransaction(False,
    procedure
    var
      AttemptID: Int64;
      NextCommand, ClaimCommand: TFDStoredProc;
      ClaimValue: TQueueClaim;
    begin
      NextCommand := PrepareProcedure('RL_NEXT_ATTEMPT');
      try
        NextCommand.ParamByName('P_GENERATION').AsLargeInt := Generation;
        NextCommand.ExecProc;
        if NextCommand.ParamByName('ATTEMPT_ID').IsNull then Exit;
        AttemptID := NextCommand.ParamByName('ATTEMPT_ID').AsLargeInt;
        if AttemptID <= 0 then
          raise EPrintQueueError.Create(qekContractGap, 'The queue returned an invalid attempt identity.');
      finally
        NextCommand.Free;
      end;
      ClaimCommand := PrepareProcedure('RL_PRINT_CLAIM_V2');
      try
        ClaimCommand.ParamByName('P_ATTEMPT_ID').AsLargeInt := AttemptID;
        ClaimCommand.ParamByName('P_GENERATION').AsLargeInt := Generation;
        ClaimCommand.ParamByName('P_EPOCH').AsString := FEpoch;
        ClaimCommand.ExecProc;
        VerifyClaimIdentity(ClaimCommand, AttemptID, Generation, FEpoch, ClaimValue);
        Claimed := True;
      finally
        ClaimCommand.Free;
      end;
    end);
  if Claimed then Result := cpRolledBack else Result := cpNoCandidate;
end;

function TFireDACPrintAgentQueue.NextAttempt(Generation: Int64;
  out AttemptID: Int64): Boolean;
var
  FoundID: Int64;
begin
  if Generation <= 0 then
    raise EPrintQueueError.Create(qekInvalidInput, 'An approved generation is required.');
  FLastGeneration := Generation;
  FoundID := 0;
  RunTransaction(False,
    procedure
    var
      Command: TFDStoredProc;
    begin
      Command := PrepareProcedure('RL_NEXT_ATTEMPT');
      try
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ExecProc;
        if not Command.ParamByName('ATTEMPT_ID').IsNull then
          FoundID := Command.ParamByName('ATTEMPT_ID').AsLargeInt;
      finally
        Command.Free;
      end;
    end);
  if FoundID < 0 then
    raise EPrintQueueError.Create(qekContractGap, 'The queue returned an invalid attempt identity.');
  AttemptID := FoundID;
  Result := AttemptID > 0;
end;

function TFireDACPrintAgentQueue.Claim(AttemptID: Int64; Generation: Int64;
  const Epoch: string): TQueueClaim;
var
  ClaimValue: TQueueClaim;
begin
  if (AttemptID <= 0) or (Generation <= 0) or (Length(Epoch) <> 36) then
    raise EPrintQueueError.Create(qekInvalidInput, 'The claim identity is incomplete.');
  if (RequiredAgentCapabilities - SupportedCapabilities) <> [] then
    raise EPrintQueueError.Create(qekContractGap,
      'The protected agent queue contract is incomplete; claim is blocked before mutation.');
  FLastGeneration := Generation;
  ClaimValue := Default(TQueueClaim);
  RunTransaction(True,
    procedure
    var
      Command: TFDStoredProc;
      LocalClaim: TQueueClaim;
    begin
      Command := PrepareProcedure('RL_PRINT_CLAIM_V2');
      try
        Command.ParamByName('P_ATTEMPT_ID').AsLargeInt := AttemptID;
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ParamByName('P_EPOCH').AsString := Epoch;
        Command.ExecProc;
        VerifyClaimIdentity(Command, AttemptID, Generation, Epoch, LocalClaim);
        ClaimValue := LocalClaim;
      finally
        Command.Free;
      end;
    end);
  Result := ClaimValue;
end;

function TFireDACPrintAgentQueue.ReadMaterial(const Claim: TQueueClaim;
  Generation: Int64): TQueuedPrintMaterial;
var
  SnapshotJSON, ProfileJSON, ContentHash, ProofHash: string;
  ProofBytes: TBytes;
  ReadJobID, ReadJobItemID, ReadLabelID, ReadDispatchID, ReadAgentID, ReadAgentGeneration, ReadProfileID: Int64;
  ReadDispatchRevision, ReadCopyNumber, ReadProfileRevision: Integer;
  ReadEpoch, ReadBinding, ReadQueue: string;
  Parsed: TAgentReadParseResult;
begin
  if (Claim.AttemptID <= 0) or (Claim.JobID <= 0) or (Claim.JobItemID <= 0) or
     (Claim.DispatchID <= 0) or (Claim.LabelID <= 0) or (Claim.CopyNumber <= 0) or
     (Claim.DispatchRevision <= 0) or (Claim.ProfileID <= 0) or
     (Claim.ProfileRevision <= 0) or (Claim.FenceToken = '') or (Generation <= 0) then
    raise EPrintQueueError.Create(qekInvalidInput, 'The claim identity is incomplete.');
  FLastGeneration := Generation;
  SnapshotJSON := '';
  ProfileJSON := '';
  ContentHash := '';
  ProofHash := '';
  ProofBytes := nil;
  ReadJobID := 0;
  ReadJobItemID := 0;
  ReadLabelID := 0;
  ReadDispatchID := 0;
  ReadAgentID := 0;
  ReadAgentGeneration := 0;
  ReadProfileID := 0;
  ReadDispatchRevision := 0;
  ReadCopyNumber := 0;
  ReadProfileRevision := 0;
  ReadEpoch := '';
  ReadBinding := '';
  ReadQueue := '';
  RunTransaction(False,
    procedure
    var
      Command: TFDStoredProc;
      Param: TFDParam;
    begin
      Command := PrepareProcedure('RL_PRINT_READ_V2');
      try
        Command.ParamByName('P_ATTEMPT').AsLargeInt := Claim.AttemptID;
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ParamByName('P_EPOCH').AsString := FEpoch;
        Command.ParamByName('P_FENCE').AsString := Claim.FenceToken;
        Command.ExecProc;
        if Command.ParamByName('SNAPSHOT_JSON').IsNull or
           Command.ParamByName('PROOF_BYTES').IsNull or
           Command.ParamByName('PROFILE_JSON').IsNull then
          raise EPrintQueueError.Create(qekContractGap,
            'The protected queue read returned incomplete material.');
        ReadJobID := ReadInt64Param(Command, 'JOB_ID');
        ReadJobItemID := ReadInt64Param(Command, 'JOB_ITEM_ID');
        ReadLabelID := ReadInt64Param(Command, 'ISSUED_LABEL_ID');
        ReadDispatchID := ReadInt64Param(Command, 'DISPATCH_ID');
        ReadDispatchRevision := Integer(ReadInt64Param(Command, 'DISPATCH_REVISION'));
        ReadCopyNumber := Integer(ReadInt64Param(Command, 'COPY_NUMBER'));
        ReadAgentID := ReadInt64Param(Command, 'AGENT_ID');
        ReadAgentGeneration := ReadInt64Param(Command, 'AGENT_GENERATION');
        ReadEpoch := ReadTextParam(Command, 'RESTORE_EPOCH');
        ReadProfileID := ReadInt64Param(Command, 'PROFILE_ID');
        ReadProfileRevision := Integer(ReadInt64Param(Command, 'PROFILE_REVISION'));
        ReadBinding := ReadTextParam(Command, 'BINDING_HASH');
        ReadQueue := ReadTextParam(Command, 'QUEUE_NAME');
        SnapshotJSON := Command.ParamByName('SNAPSHOT_JSON').AsWideString;
        Param := Command.ParamByName('PROOF_BYTES');
        ProofBytes := BytesOf(Param.AsBlob);
        ProfileJSON := Command.ParamByName('PROFILE_JSON').AsWideString;
        ContentHash := ReadTextParam(Command, 'CONTENT_HASH');
        ProofHash := ReadTextParam(Command, 'PROOF_HASH');
      finally
        Command.Free;
      end;
    end);
  RequirePositive(ReadJobID, 'READ JOB_ID');
  RequirePositive(ReadJobItemID, 'READ JOB_ITEM_ID');
  RequirePositive(ReadLabelID, 'READ ISSUED_LABEL_ID');
  RequirePositive(ReadDispatchID, 'READ DISPATCH_ID');
  RequirePositive(ReadDispatchRevision, 'READ DISPATCH_REVISION');
  RequirePositive(ReadCopyNumber, 'READ COPY_NUMBER');
  RequirePositive(ReadAgentID, 'READ AGENT_ID');
  RequirePositive(ReadAgentGeneration, 'READ AGENT_GENERATION');
  RequirePositive(ReadProfileID, 'READ PROFILE_ID');
  RequirePositive(ReadProfileRevision, 'READ PROFILE_REVISION');
  if not ReadIdentityMatches(Claim, ReadJobID, ReadJobItemID, ReadLabelID,
    ReadDispatchID, ReadDispatchRevision, ReadCopyNumber, ReadAgentID,
    ReadAgentGeneration, ReadProfileID, ReadProfileRevision, ReadEpoch,
    ReadBinding, ReadQueue) then
    raise EPrintQueueError.Create(qekContractGap,
      'The protected queue read identity does not match the claimed attempt.');
  Parsed := ParseProtectedQueueRead(Claim, SnapshotJSON, ProofBytes, ProfileJSON,
    ContentHash, ProofHash);
  if Parsed.ErrorText <> '' then
    raise EPrintQueueError.Create(qekInvalidInput, Parsed.ErrorText);
  if Parsed.MissingIdentityFields <> '' then
    raise EPrintQueueError.Create(qekContractGap,
      'Protected queue read does not expose immutable identity fields: ' +
      Parsed.MissingIdentityFields);
  Result := Parsed.Material;
end;

function TFireDACPrintAgentQueue.Arm(const Claim: TQueueClaim; Generation: Int64;
  const BindingHash: string): TQueueAuthorization;
var
  DocumentTag, QueueName: string;
begin
  if (Claim.AttemptID <= 0) or (Generation <= 0) or (Claim.FenceToken = '') or
     (Trim(BindingHash) = '') then
    raise EPrintQueueError.Create(qekInvalidInput, 'The queue authorization request is incomplete.');
  FLastGeneration := Generation;
  DocumentTag := '';
  QueueName := Claim.QueueName;
  RunTransaction(True,
    procedure
    var
      Command: TFDStoredProc;
    begin
      Command := PrepareProcedure('RL_PRINT_ARM');
      try
        Command.ParamByName('P_ATTEMPT').AsLargeInt := Claim.AttemptID;
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ParamByName('P_EPOCH').AsString := FEpoch;
        Command.ParamByName('P_FENCE').AsString := Claim.FenceToken;
        Command.ParamByName('P_BINDING').AsString := BindingHash;
        Command.ExecProc;
        DocumentTag := ReadTextParam(Command, 'DOCUMENT_TAG');
      finally
        Command.Free;
      end;
    end);
  if (DocumentTag = '') or (Length(DocumentTag) > 160) then
    raise EPrintQueueError.Create(qekContractGap, 'The database did not return a valid document tag.');
  Result := Default(TQueueAuthorization);
  Result.DocumentTag := DocumentTag;
  Result.QueueName := QueueName;
  Result.BindingHash := BindingHash;
end;

procedure TFireDACPrintAgentQueue.Finish(const Claim: TQueueClaim; Generation: Int64;
  const Authorization: TQueueAuthorization; State: TQueueAttemptState;
  const QueueName, DocumentTag: string; ExternalJobID, BytesAccepted: Int64;
  const ErrorText: string);
var
  StateText: string;
begin
  if (Claim.AttemptID <= 0) or (Generation <= 0) or (Claim.FenceToken = '') or
     not (State in [qasSubmitted, qasFailedSafe, qasUnknown]) then
    raise EPrintQueueError.Create(qekInvalidInput, 'The queue finish request is invalid.');
  FLastGeneration := Generation;
  StateText := QueueAttemptStateCode(State);
  RunTransaction(True,
    procedure
    var
      Command: TFDStoredProc;
    begin
      Command := PrepareProcedure('RL_PRINT_FINISH');
      try
        Command.ParamByName('P_ATTEMPT').AsLargeInt := Claim.AttemptID;
        Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Command.ParamByName('P_EPOCH').AsString := FEpoch;
        Command.ParamByName('P_FENCE').AsString := Claim.FenceToken;
        Command.ParamByName('P_STATE').AsString := StateText;
        Command.ParamByName('P_QUEUE').AsString := QueueName;
        if DocumentTag = '' then
        begin
          Command.ParamByName('P_TAG').DataType := ftWideString;
          Command.ParamByName('P_TAG').Clear;
          Command.ParamByName('P_TAG').Bound := True;
        end
        else
          Command.ParamByName('P_TAG').AsString := DocumentTag;
        if ExternalJobID <= 0 then
        begin
          Command.ParamByName('P_SPOOL').DataType := ftLargeint;
          Command.ParamByName('P_SPOOL').Clear;
          Command.ParamByName('P_SPOOL').Bound := True;
        end
        else
          Command.ParamByName('P_SPOOL').AsLargeInt := ExternalJobID;
        Command.ParamByName('P_BYTES').AsLargeInt := BytesAccepted;
        Command.ParamByName('P_ERROR').AsWideString := ErrorText;
        Command.ExecProc;
      finally
        Command.Free;
      end;
    end);
end;

function TFireDACPrintAgentQueue.TryStoredReceipt(const Claim: TQueueClaim;
  Generation: Int64): TQueueStoredReceipt;
var
  Receipt: TQueueStoredReceipt;
  OutcomeText: string;
begin
  if (Claim.AttemptID <= 0) or (Claim.FenceToken = '') or (Generation <= 0) then
    raise EPrintQueueError.Create(qekInvalidInput, 'The receipt request is incomplete.');
  FLastGeneration := Generation;
  Receipt := Default(TQueueStoredReceipt);
  OutcomeText := '';
  try
    RunTransaction(False,
      procedure
      var
        Command: TFDStoredProc;
      begin
        Command := PrepareProcedure('RL_PRINT_RECEIPT');
        try
          Command.ParamByName('P_ATTEMPT').AsLargeInt := Claim.AttemptID;
          Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
          Command.ParamByName('P_EPOCH').AsString := FEpoch;
          Command.ParamByName('P_FENCE').AsString := Claim.FenceToken;
          Command.ExecProc;
          Receipt.Found := True;
          OutcomeText := ReadTextParam(Command, 'OUTCOME');
          Receipt.State := QueueAttemptStateFromCode(OutcomeText);
          Receipt.QueueName := ReadTextParam(Command, 'QUEUE_NAME');
          Receipt.DocumentTag := ReadTextParam(Command, 'DOCUMENT_TAG');
          if not Command.ParamByName('SPOOL_ID').IsNull then
            Receipt.ExternalJobID := Command.ParamByName('SPOOL_ID').AsLargeInt;
          if not Command.ParamByName('BYTE_COUNT').IsNull then
            Receipt.BytesAccepted := Command.ParamByName('BYTE_COUNT').AsLargeInt;
          Receipt.ErrorText := ReadTextParam(Command, 'ERROR_TEXT');
        finally
          Command.Free;
        end;
      end);
    Result := Receipt;
  except
    on E: EPrintQueueError do
    begin
      if E.Kind in [qekConflict, qekNotFound, qekStaleFence] then
      begin
        Result := Default(TQueueStoredReceipt);
        Result.Found := False;
        Exit;
      end;
      raise;
    end;
  end;
end;

function TFireDACPrintAgentQueue.InspectAttempt(
  AttemptID: Int64): TQueueAttemptIdentity;
var
  StateCode: string;
  Identity: TQueueAttemptIdentity;
begin
  if (AttemptID <= 0) or (FLastGeneration <= 0) then
    raise EPrintQueueError.Create(qekInvalidInput, 'Attempt-state inspection requires an approved generation.');
  if (RequiredAgentCapabilities - SupportedCapabilities) <> [] then
    raise EPrintQueueError.Create(qekContractGap,
      'The protected agent queue contract is incomplete; attempt state is unavailable.');
  StateCode := '';
  Identity := Default(TQueueAttemptIdentity);
  RunTransaction(False,
    procedure
    var
      Command: TFDStoredProc;
    begin
      Command := PrepareProcedure('RL_PRINT_ATTEMPT_STATE');
      try
        Command.ParamByName('P_ATTEMPT_ID').AsLargeInt := AttemptID;
        Command.ParamByName('P_GENERATION').AsLargeInt := FLastGeneration;
        Command.ParamByName('P_EPOCH').AsString := FEpoch;
        Command.ExecProc;
        StateCode := ReadTextParam(Command, 'STATE_CODE');
        Identity.AttemptID := ReadInt64Param(Command, 'ATTEMPT_ID');
        Identity.JobID := ReadInt64Param(Command, 'JOB_ID');
        Identity.JobItemID := ReadInt64Param(Command, 'JOB_ITEM_ID');
        Identity.LabelID := ReadInt64Param(Command, 'ISSUED_LABEL_ID');
        Identity.DispatchID := ReadInt64Param(Command, 'DISPATCH_ID');
        Identity.DispatchRevision := Integer(ReadInt64Param(Command, 'DISPATCH_REVISION'));
        Identity.CopyNumber := Integer(ReadInt64Param(Command, 'COPY_NUMBER'));
        Identity.ProfileID := ReadInt64Param(Command, 'PROFILE_ID');
        Identity.ProfileRevision := Integer(ReadInt64Param(Command, 'PROFILE_REVISION'));
        Identity.QueueName := ReadTextParam(Command, 'QUEUE_NAME');
        RequirePositive(Identity.AttemptID, 'ATTEMPT_STATE ATTEMPT_ID');
        RequirePositive(Identity.JobID, 'ATTEMPT_STATE JOB_ID');
        RequirePositive(Identity.JobItemID, 'ATTEMPT_STATE JOB_ITEM_ID');
        RequirePositive(Identity.LabelID, 'ATTEMPT_STATE ISSUED_LABEL_ID');
        RequirePositive(Identity.DispatchID, 'ATTEMPT_STATE DISPATCH_ID');
        RequirePositive(Identity.DispatchRevision, 'ATTEMPT_STATE DISPATCH_REVISION');
        RequirePositive(Identity.CopyNumber, 'ATTEMPT_STATE COPY_NUMBER');
        RequirePositive(Identity.ProfileID, 'ATTEMPT_STATE PROFILE_ID');
        RequirePositive(Identity.ProfileRevision, 'ATTEMPT_STATE PROFILE_REVISION');
      finally
        Command.Free;
      end;
    end);
  if StateCode = '' then
    raise EPrintQueueError.Create(qekContractGap, 'Attempt state was not returned.');
  if Identity.AttemptID <> AttemptID then
    raise EPrintQueueError.Create(qekContractGap,
      'The attempt-state response does not match the requested attempt.');
  Identity.State := QueueAttemptStateFromCode(StateCode);
  Result := Identity;
end;

function TFireDACPrintAgentQueue.AttemptState(AttemptID: Int64): TQueueAttemptState;
begin
  Result := InspectAttempt(AttemptID).State;
end;

function TFireDACPrintAgentQueue.InspectStartup(
  Generation: Int64): TAgentStartupInspection;
var
  RowCount, AttemptRows, HoldRows: Integer;
  Classes: string;
begin
  if Generation <= 0 then
    raise EPrintQueueError.Create(qekInvalidInput, 'An approved generation is required.');
  Result := Default(TAgentStartupInspection);
  if (RequiredAgentCapabilities - SupportedProtectedAgentCapabilities) <> [] then
  begin
    Result.Status := assContractGap;
    Result.Detail := AgentQueueContractGaps;
    Exit;
  end;
  FLastGeneration := Generation;
  RowCount := 0;
  AttemptRows := 0;
  HoldRows := 0;
  Classes := '';
  RunTransaction(False,
    procedure
    var
      Query: TFDQuery;
      Kind, RecoveryClass, OwnerClass: string;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := FConnection;
        Query.SQL.Text := 'select * from RL_PRINT_RECOVERY_LIST(:P_GENERATION,:P_EPOCH,:P_AFTER_ATTEMPT,:P_MAX_ROWS)';
        Query.ParamByName('P_GENERATION').AsLargeInt := Generation;
        Query.ParamByName('P_EPOCH').AsString := FEpoch;
        Query.ParamByName('P_AFTER_ATTEMPT').AsLargeInt := 0;
        Query.ParamByName('P_MAX_ROWS').AsInteger := 100;
        Query.Open;
        while not Query.Eof do
        begin
          Inc(RowCount);
          Kind := Trim(Query.FieldByName('RECORD_KIND').AsString);
          RecoveryClass := Trim(Query.FieldByName('RECOVERY_CLASS').AsString);
          OwnerClass := Trim(Query.FieldByName('OWNERSHIP_CLASS').AsString);
          if Kind = 'ATTEMPT' then
          begin
            Inc(AttemptRows);
            if Classes <> '' then Classes := Classes + ';';
            Classes := Classes + RecoveryClass + '/' + OwnerClass;
          end
          else if Kind = 'QUEUE_HOLD' then
            Inc(HoldRows);
          Query.Next;
        end;
      finally
        Query.Free;
      end;
    end);
  Result.RecoveryCount := AttemptRows;
  if AttemptRows > 0 then
  begin
    Result.Status := assRecoveryRequired;
    Result.Detail := 'RECOVERY_LIST_REQUIRES_REVIEW: ' + Classes;
  end
  else if HoldRows > 0 then
  begin
    Result.Status := assQueueHeld;
    Result.Detail := 'RECOVERY_LIST_QUEUE_HOLD';
  end
  else
  begin
    Result.Status := assClean;
    Result.Detail := 'RECOVERY_LIST_CLEAN';
  end;
end;

function TFireDACPrintAgentQueue.SupportedCapabilities: TAgentQueueCapabilities;
begin
  Result := SupportedProtectedAgentCapabilities;
end;

function TFireDACPrintAgentQueue.QueueContractDetail: string;
begin
  if (RequiredAgentCapabilities - SupportedProtectedAgentCapabilities) <> [] then
    Result := LegacyAgentQueueContractGaps
  else
    Result := 'MIGRATION_013_VERIFIED; LEGACY_CLAIM_RETAINED_COMPATIBLE';
end;

end.

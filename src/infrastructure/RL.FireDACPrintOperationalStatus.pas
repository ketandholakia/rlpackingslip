unit RL.FireDACPrintOperationalStatus;

interface

uses
  RL.DatabaseConnections,
  RL.PrintOperationalStatus;

function CreateFireDACPrintOperationalStatusReader(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintOperationalStatusReader;

implementation

uses
  System.SysUtils,
  System.Classes,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Error,
  FireDAC.Stan.Option,
  FireDAC.Stan.Param,
  RL.FireDACConnector,
  RL.MigrationManifest;

type
  IOperationalStatusTransaction = interface
    ['{A61D3F5F-6B18-4B84-8D1F-4D2C7E9A0B34}']
    procedure Run(const Work: TProc<TFDConnection>);
  end;

  TOperationalStatusSession = class(TFireDACSession, IOperationalStatusTransaction)
  public
    procedure Run(const Work: TProc<TFDConnection>);
  end;

  TOperationalStatusConnector = class(TFireDACConnector)
  public
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection; override;
  end;

  TFireDACOperationalStatusReader = class(TInterfacedObject,
    IPrintOperationalStatusReader)
  private
    FConnections: IDatabaseConnectionFactory;
    procedure Run(const Work: TProc<TFDConnection>);
    function ReadInTransaction(Connection: TFDConnection;
      const BindingHash, ExpectedEpoch: string): TPrintOperationalSnapshot;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function ReadStatus(const BindingHash, ExpectedEpoch: string):
      TPrintOperationalSnapshot;
  end;

function NormalizeHash(const Value: string): string;
begin
  Result := LowerCase(Trim(Value));
end;

function IsHexHash(const Value: string): Boolean;
var
  C: Char;
begin
  Result := Length(Value) = 64;
  if not Result then Exit;
  for C in Value do
    if not CharInSet(C, ['0'..'9', 'a'..'f']) then Exit(False);
end;

function IsCanonicalEpochShape(const Value: string): Boolean;
var
  S: string;
  I: Integer;
begin
  S := Trim(Value);
  Result := Length(S) = 36;
  if not Result then Exit;
  for I := 1 to Length(S) do
    if (I = 9) or (I = 14) or (I = 19) or (I = 24) then
    begin
      if S[I] <> '-' then Exit(False);
    end
    else if not CharInSet(S[I], ['0'..'9', 'A'..'F', 'a'..'f']) then
      Exit(False);
end;

function IsDeniedDatabaseError(E: EFDDBEngineException): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to E.ErrorCount - 1 do
    case E.Errors[I].ErrorCode of
      335544352, 335544517: Exit(True);
    end;
end;

function FieldText(Query: TFDQuery; const Name: string): string;
var
  Field: TField;
begin
  Field := Query.FieldByName(Name);
  if Field.IsNull then Result := ''
  else Result := Trim(Field.AsWideString);
end;

function FieldInt64(Query: TFDQuery; const Name: string): Int64;
var
  Field: TField;
begin
  Field := Query.FieldByName(Name);
  if Field.IsNull then Result := 0 else Result := Field.AsLargeInt;
end;

function FieldInt(Query: TFDQuery; const Name: string): Integer;
var
  Field: TField;
begin
  Field := Query.FieldByName(Name);
  if Field.IsNull then Result := 0 else Result := Field.AsInteger;
end;

function FieldFlag(Query: TFDQuery; const Name: string): Boolean;
var
  Field: TField;
begin
  Field := Query.FieldByName(Name);
  Result := (not Field.IsNull) and (Field.AsInteger = 1);
end;

procedure FieldNullableFlag(Query: TFDQuery; const Name: string;
  out Present, Value: Boolean);
var
  Field: TField;
begin
  Field := Query.FieldByName(Name);
  Present := not Field.IsNull;
  if Present then Value := Field.AsInteger = 1
  else Value := False;
end;

function FieldTimestamp(Query: TFDQuery; const Name: string;
  out Present: Boolean): TDateTime;
var
  Field: TField;
begin
  Field := Query.FieldByName(Name);
  Present := not Field.IsNull;
  if Present then Result := Field.AsDateTime else Result := 0;
end;

function ParseAgentState(const Value: string): TPrintAgentOperationalState;
begin
  if Value = 'HEARTBEAT_CURRENT' then Result := paosHeartbeatCurrent
  else if Value = 'HEARTBEAT_STALE' then Result := paosHeartbeatStale
  else if Value = 'HEARTBEAT_NEVER_OBSERVED' then Result := paosNeverObserved
  else if Value = 'UNAUTHORIZED' then Result := paosUnauthorized
  else if Value = 'UNAVAILABLE' then Result := paosUnavailable
  else if Value = 'CLOCK_ANOMALY' then Result := paosClockAnomaly
  else Result := paosUnknown;
end;

function ParseQueueState(const Value: string): TPrintQueueOperationalState;
begin
  if Value = 'OPEN' then Result := pqosOpen
  else if Value = 'HELD' then Result := pqosHeld
  else if Value = 'RECOVERY_REQUIRED' then Result := pqosRecoveryRequired
  else if Value = 'RESTORE_HOLD' then Result := pqosRestoreHold
  else if Value = 'UNAVAILABLE' then Result := pqosUnavailable
  else Result := pqosUnknown;
end;

function ParseBindingState(const Value: string): TPrintBindingOperationalState;
begin
  if Value = 'APPROVED' then Result := pbosApproved
  else if Value = 'MISSING' then Result := pbosMissing
  else if Value = 'REVOKED' then Result := pbosRevoked
  else if Value = 'STALE' then Result := pbosStale
  else if Value = 'MISMATCHED' then Result := pbosMismatched
  else Result := pbosUnknown;
end;

function ParseProfileState(const Value: string): TPrintProfileApprovalState;
begin
  if Value = 'APPROVED' then Result := ppasApproved
  else if Value = 'REVOKED' then Result := ppasRevoked
  else if Value = 'STALE' then Result := ppasStale
  else if Value = 'MISMATCHED' then Result := ppasMismatched
  else if Value = 'MISSING' then Result := ppasMissing
  else Result := ppasUnknown;
end;

function ParseStockState(const Value: string): TPrintStockOperationalState;
begin
  if Value = 'QUALIFIED' then Result := psosQualified
  else if Value = 'UNQUALIFIED' then Result := psosUnqualified
  else if Value = 'UNAVAILABLE' then Result := psosUnavailable
  else Result := psosUnknown;
end;

function ParseBackendState(const Value: string): TPrintBackendOperationalState;
begin
  if Value = 'QUALIFIED' then Result := pbkosQualified
  else if Value = 'UNQUALIFIED' then Result := pbkosUnqualified
  else if Value = 'UNAVAILABLE' then Result := pbkosUnavailable
  else Result := pbkosUnknown;
end;

function ParsePrinterState(const Value: string): TPrintPrinterOperationalState;
begin
  if Value = 'VERIFIED_AVAILABLE' then Result := pposVerifiedAvailable
  else if Value = 'VERIFIED_UNAVAILABLE' then Result := pposVerifiedUnavailable
  else Result := pposUnknown;
end;

procedure TOperationalStatusSession.Run(const Work: TProc<TFDConnection>);
begin
  if FConnection.InTransaction then
    raise EDatabaseConnection.Create('The operational status session already has an active transaction.');
  // Firebird 5 invoker actor helpers use SELECT WITH LOCK, which Firebird
  // rejects in a read-only transaction. This session always rolls back.
  FConnection.TxOptions.ReadOnly := False;
  FConnection.TxOptions.AutoCommit := False;
  FConnection.TxOptions.AutoStart := False;
  FConnection.TxOptions.AutoStop := False;
  FConnection.TxOptions.EnableNested := False;
  FConnection.TxOptions.Isolation := xiReadCommitted;
  FConnection.TxOptions.Params.Text := 'nowait';
  FConnection.StartTransaction;
  try
    Work(FConnection);
    if FConnection.InTransaction then FConnection.Rollback;
  except
    try
      if FConnection.InTransaction then FConnection.Rollback;
    except
      // The connection is discarded after a failed transaction.
    end;
    raise;
  end;
end;

function TOperationalStatusConnector.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
var
  Connection: TFDConnection;
begin
  if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
    raise EDatabaseConnection.Create('An operator or supervisor profile is required for operational status.');
  Connection := OpenVerifiedTransport(Profile, Credential, False);
  try
    Result := TOperationalStatusSession.Create(Connection, Self);
  except
    Connection.Free;
    raise;
  end;
end;

function CreateFireDACPrintOperationalStatusReader(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintOperationalStatusReader;
var
  Connector: IDatabaseConnector;
  Connections: IDatabaseConnectionFactory;
begin
  ValidateDatabaseProfile(Profile);
  if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
    raise EDatabaseConnection.Create('An operator or supervisor profile is required for operational status.');
  Connector := TOperationalStatusConnector.Create(Profile.VendorLibraryPath);
  Connections := TVerifiedDatabaseConnectionFactory.Create(Profile,
    CurrentMigrationManifest, Credentials, Connector);
  Result := TFireDACOperationalStatusReader.Create(Connections);
end;

constructor TFireDACOperationalStatusReader.Create(
  const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

procedure TFireDACOperationalStatusReader.Run(const Work: TProc<TFDConnection>);
var
  Connection: IDatabaseConnection;
  Transaction: IOperationalStatusTransaction;
begin
  Connection := FConnections.OpenConnection;
  if not Supports(Connection, IOperationalStatusTransaction, Transaction) then
    raise EDatabaseConnection.Create('The verified session does not expose an operational status read transaction.');
  Transaction.Run(Work);
end;

function TFireDACOperationalStatusReader.ReadStatus(const BindingHash,
  ExpectedEpoch: string): TPrintOperationalSnapshot;
var
  Snapshot: TPrintOperationalSnapshot;
  Hash: string;
  Epoch: string;
begin
  Hash := NormalizeHash(BindingHash);
  Epoch := UpperCase(Trim(ExpectedEpoch));
  if (Hash <> '') and (not IsHexHash(Hash)) then
  begin
    Result := EmptyOperationalSnapshotFor(posoValidationFailed);
    Result.BindingHash := Hash;
    Exit;
  end;
  if (Epoch <> '') and (not IsCanonicalEpochShape(Epoch)) then
  begin
    Result := EmptyOperationalSnapshotFor(posoValidationFailed);
    Result.BindingHash := Hash;
    Exit;
  end;
  Snapshot := EmptyOperationalSnapshot;
  try
    Run(
      procedure(Connection: TFDConnection)
      begin
        Snapshot := ReadInTransaction(Connection, Hash, Epoch);
      end);
    Result := Snapshot;
  except
    on E: EFDDBEngineException do
    begin
      if IsDeniedDatabaseError(E) then
        Result := EmptyOperationalSnapshotFor(posoPermissionDenied)
      else
        Result := EmptyOperationalSnapshotFor(posoDatabaseUnavailable);
      Result.BindingHash := Hash;
    end;
    on E: Exception do
    begin
      Result := EmptyOperationalSnapshotFor(posoUnavailable);
      Result.BindingHash := Hash;
    end;
  end;
end;

function TFireDACOperationalStatusReader.ReadInTransaction(
  Connection: TFDConnection; const BindingHash, ExpectedEpoch: string):
  TPrintOperationalSnapshot;
var
  Query: TFDQuery;
  Present, Value: Boolean;
  ObservedPresent: Boolean;
  ReasonCode, Detail: string;
begin
  Result := EmptyOperationalSnapshot;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.FetchOptions.Mode := fmOnDemand;
    Query.SQL.Text := 'select * from RL_PRINT_OPERATIONAL_STATUS_V1(:P_BINDING_HASH,:P_EXPECTED_EPOCH)';
    Query.ParamByName('P_BINDING_HASH').AsString := BindingHash;
    Query.ParamByName('P_EXPECTED_EPOCH').AsString := ExpectedEpoch;
    Query.Open;
    if Query.Eof then
    begin
      Result := EmptyOperationalSnapshotFor(posoContractGap);
      Result.BindingHash := BindingHash;
      Exit;
    end;
    Result := EmptyOperationalSnapshot;
    Result.Outcome := posoSuccess;
    Result.ObservedUTC := FieldTimestamp(Query, 'OBSERVED_UTC', ObservedPresent);
    Result.DatabaseServerObserved := ObservedPresent and (Result.ObservedUTC > 0);
    Result.QueueGateAvailable := FieldFlag(Query, 'QUEUE_GATE_AVAILABLE');
    Result.QueueState := ParseQueueState(FieldText(Query, 'QUEUE_STATE'));
    Result.QueueOnHold := FieldFlag(Query, 'QUEUE_ON_HOLD');
    Result.QueueHoldCategory := SafeOperationalText(FieldText(Query, 'QUEUE_HOLD_CATEGORY'), 32);
    Result.RecoveryRequired := FieldFlag(Query, 'RECOVERY_REQUIRED');
    Result.RestoreEpochPresent := FieldFlag(Query, 'RESTORE_EPOCH_PRESENT');
    Result.RestoreEpochValid := FieldFlag(Query, 'RESTORE_EPOCH_VALID');
    FieldNullableFlag(Query, 'RESTORE_EPOCH_MATCH', Present, Value);
    Result.RestoreEpochMatchKnown := Present;
    Result.RestoreEpochMatch := Value;
    Result.AgentConfigured := FieldFlag(Query, 'AGENT_CONFIGURED');
    Result.AgentActive := FieldFlag(Query, 'AGENT_ACTIVE');
    Result.AgentPrincipalActive := FieldFlag(Query, 'AGENT_PRINCIPAL_ACTIVE');
    Result.AgentRoleValid := FieldFlag(Query, 'AGENT_ROLE_VALID');
    Result.AgentGenerationValid := FieldFlag(Query, 'AGENT_GENERATION_VALID');
    Result.AgentAuthorizationValid := FieldFlag(Query, 'AGENT_AUTHORIZATION_VALID');
    Result.AgentHostDisplay := SafeOperationalText(FieldText(Query, 'AGENT_HOST_DISPLAY'), 255);
    Result.AgentHeartbeatUTC := FieldTimestamp(Query, 'AGENT_HEARTBEAT_UTC', Present);
    Result.HasHeartbeat := Present;
    Result.HeartbeatAgeSeconds := FieldInt(Query, 'AGENT_HEARTBEAT_AGE_SECONDS');
    Result.HasHeartbeatAge := not Query.FieldByName('AGENT_HEARTBEAT_AGE_SECONDS').IsNull;
    Result.HeartbeatTimeoutSeconds := FieldInt(Query, 'HEARTBEAT_TIMEOUT_SECONDS');
    Result.AgentState := ParseAgentState(FieldText(Query, 'AGENT_STATE'));
    Result.ApprovedBindingCount := FieldInt(Query, 'APPROVED_BINDING_COUNT');
    Result.BindingSelected := FieldFlag(Query, 'BINDING_SELECTED');
    Result.BindingHash := BindingHash;
    Result.BindingState := ParseBindingState(FieldText(Query, 'BINDING_STATE'));
    Result.BindingQueueName := SafeOperationalText(FieldText(Query, 'BINDING_QUEUE_NAME'), 255);
    Result.BindingProfileID := FieldInt64(Query, 'BINDING_PROFILE_ID');
    Result.BindingProfileRevision := FieldInt(Query, 'BINDING_PROFILE_REVISION');
    Result.ProfileApproved := FieldFlag(Query, 'PROFILE_APPROVED');
    Result.ProfileApprovalState := ParseProfileState(FieldText(Query, 'PROFILE_APPROVAL_STATE'));
    Result.StockQualificationAvailable := FieldFlag(Query, 'STOCK_QUALIFICATION_AVAILABLE');
    FieldNullableFlag(Query, 'STOCK_QUALIFIED', Present, Value);
    Result.HasStockQualified := Present;
    Result.StockQualified := Value;
    Result.StockQualificationState := ParseStockState(FieldText(Query, 'STOCK_QUALIFICATION_STATE'));
    Result.BackendQualificationAvailable := FieldFlag(Query, 'BACKEND_QUALIFICATION_AVAILABLE');
    FieldNullableFlag(Query, 'BACKEND_QUALIFIED', Present, Value);
    Result.HasBackendQualified := Present;
    Result.BackendQualified := Value;
    Result.BackendState := ParseBackendState(FieldText(Query, 'BACKEND_STATE'));
    Result.PrinterAvailabilityKnown := FieldFlag(Query, 'PRINTER_AVAILABILITY_KNOWN');
    FieldNullableFlag(Query, 'PRINTER_VERIFIED_AVAILABLE', Present, Value);
    Result.HasPrinterVerifiedAvailable := Present;
    Result.PrinterVerifiedAvailable := Value;
    Result.PrinterState := ParsePrinterState(FieldText(Query, 'PRINTER_STATE'));
    ReasonCode := FieldText(Query, 'SAFE_REASON_CODE');
    if IsSafeOperationalCode(ReasonCode) then Result.SafeReasonCode := ReasonCode
    else Result.SafeReasonCode := 'STATUS_OBSERVED';
    Detail := FieldText(Query, 'SAFE_DETAIL');
    if Detail = '' then Detail := 'Database operational status observed.';
    Result.SafeDetail := SafeOperationalText(Detail, OperationalStatusMaxDetailLength);
  finally
    Query.Free;
  end;
end;

end.

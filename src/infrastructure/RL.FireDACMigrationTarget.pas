unit RL.FireDACMigrationTarget;

interface

uses
  RL.DatabaseConnections,
  RL.MigrationRunner,
  RL.RecoveryEvidence;

function CreateFireDACMigrationTarget(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Evidence: IRecoveryEvidence): IMigrationTarget;

implementation

uses
  System.SysUtils,
  System.Generics.Collections,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Param,
  RL.FireDACConnector,
  RL.SchemaCompatibility,
  RL.PackagedMigrationSql, RL.StagedMigrations, RL.MigrationManifest, FireDAC.Stan.Option;

type
  TOperatorConnector = class(TFireDACConnector)
  public
    function Connect(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): TFDConnection;
  end;

  TFireDACMigrationTarget = class(TInterfacedObject, IMigrationTarget)
  private
    FProfile: TDatabaseProfile;
    FCredentials: IDatabaseCredentialProvider;
    FEvidence: IRecoveryEvidence;
  public
    function AcquireExclusiveMaintenance: IMigrationMaintenance;
  end;

  TFireDACMaintenance = class(TInterfacedObject, IMigrationMaintenance, IMigrationTransaction, IStagedMigrationSession)
  private
    FConnection: TFDConnection;
    FDriver: IDatabaseConnector;
    FDatabaseIdentity: string;
    FEvidence: IRecoveryEvidence;
    FBackupHold: IInterface;
    FVerifiedInventory: TArray<TMigrationStamp>;
    FExpected: TArray<TMigrationStamp>;
    FInventoryRead: Boolean;
    FStarted: Boolean;
    FCanCommit: Boolean;
    FCreatedObjects: TList<string>;
    procedure CheckMaintenance;
    procedure RequireActive;
    procedure VerifyCreatedObjects;
  public
    constructor Create(const Profile: TDatabaseProfile;
      const Credentials: IDatabaseCredentialProvider; const Evidence: IRecoveryEvidence);
    destructor Destroy; override;
    function TryReadInventory(out Applied: TArray<TMigrationStamp>): Boolean;
    procedure RequireRecoveryEvidence(const Applied, Expected: array of TMigrationStamp);
    function BeginTransaction: IMigrationTransaction;
    procedure ExecuteDdl(const Sql: TBytes);
    procedure RecordApplied(const Stamp: TMigrationStamp);
    procedure VerifySchema(const Expected: array of TMigrationStamp);
    procedure Commit;
    procedure Rollback;
    function ReadStage: TMigrationStage;
    procedure BeginWork;
    procedure Execute(const Sql: TBytes);
    procedure WriteStage(Complete: Boolean);
    procedure RecordVersion(const Stamp: TMigrationStamp);
    procedure VerifyPrefix(const Expected: array of TMigrationStamp);
    procedure VerifyMetadata(const Sql: TBytes);
    procedure VerifyBackfill;
    procedure CommitWork;
    procedure RollbackWork;
  end;

function CreateFireDACMigrationTarget(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Evidence: IRecoveryEvidence): IMigrationTarget;
var
  Target: TFireDACMigrationTarget;
begin
  ValidateDatabaseProfile(Profile);
  if Profile.RoleName <> '' then
    raise EMigrationError.Create('The database owner profile must leave RoleName empty.');
  if (Credentials = nil) or (Evidence = nil) then
    raise EMigrationError.Create('Operator credentials and recovery evidence are required.');
  Target := TFireDACMigrationTarget.Create;
  Target.FProfile := Profile;
  Target.FCredentials := Credentials;
  Target.FEvidence := Evidence;
  Result := Target;
end;

function TOperatorConnector.Connect(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): TFDConnection;
begin
  Result := OpenVerifiedTransport(Profile, Credential, False);
end;

function TFireDACMigrationTarget.AcquireExclusiveMaintenance: IMigrationMaintenance;
begin
  Result := TFireDACMaintenance.Create(FProfile, FCredentials, FEvidence);
end;

constructor TFireDACMaintenance.Create(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Evidence: IRecoveryEvidence);
var
  Credential: TDatabaseCredential;
  Driver: TOperatorConnector;
begin
  inherited Create;
  FCreatedObjects := TList<string>.Create;
  FDatabaseIdentity := Profile.ExpectedDatabaseIdentity;
  FEvidence := Evidence;
  Credential := Credentials.ReadCredential(Profile.CredentialKey);
  try
    if (Trim(Credential.UserName) = '') or SameText(Trim(Credential.UserName), 'SYSDBA') or
       (Credential.Password = '') then
      raise EMigrationError.Create('A named database owner credential is required.');
    Driver := TOperatorConnector.Create(Profile.VendorLibraryPath);
    FDriver := Driver;
    FConnection := Driver.Connect(Profile, Credential);
  finally
    Credential := Default(TDatabaseCredential);
  end;
  CheckMaintenance;
end;

destructor TFireDACMaintenance.Destroy;
begin
  try
    FConnection.Free;
  except
    // Firebird's single-user shutdown remains set after the attachment closes.
  end;
  FCreatedObjects.Free;
  inherited;
end;

procedure TFireDACMaintenance.CheckMaintenance;
var
  OwnTransaction: Boolean;
  Query: TFDQuery;
begin
  OwnTransaction := not FConnection.InTransaction;
  if OwnTransaction then FConnection.StartTransaction;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    Query.SQL.Text := 'select MON$GUID, MON$SHUTDOWN_MODE, MON$OWNER, CURRENT_USER, ' +
      'MON$SQL_DIALECT, (select RDB$CHARACTER_SET_NAME from RDB$DATABASE) from MON$DATABASE';
    Query.Open;
    if Query.IsEmpty then
      raise EMigrationError.Create('Maintenance database metadata is unavailable.');
    if not SameText(Trim(Query.Fields[0].AsString), FDatabaseIdentity) or
       (Query.Fields[1].AsInteger <> 2) or
       (Trim(Query.Fields[2].AsString) <> Trim(Query.Fields[3].AsString)) or
       (Query.Fields[4].AsInteger <> 3) or not SameText(Trim(Query.Fields[5].AsString), 'UTF8') then
      raise EMigrationError.Create('Migration requires the approved UTF8 dialect 3 database in single-user shutdown, attached as its owner.');
  finally
    Query.Free;
    if OwnTransaction then FConnection.Rollback;
  end;
end;

function TFireDACMaintenance.TryReadInventory(out Applied: TArray<TMigrationStamp>): Boolean;
var
  Query: TFDQuery;
begin
  if FStarted then
    raise EMigrationError.Create('Migration inventory has already been acquired.');
  FInventoryRead := False;
  FBackupHold := nil;
  FConnection.StartTransaction;
  try
  Applied := ReadFireDACMigrationInventory(FConnection, True);
  Result := True;
  if Length(Applied) = 0 then
  begin
    Query := TFDQuery.Create(nil);
    try
      Query.Connection := FConnection;
      Query.SQL.Text :=
        'select 1 from RDB$RELATIONS where coalesce(RDB$SYSTEM_FLAG, 0) = 0 ' +
        'and RDB$RELATION_NAME <> ''SCHEMA_MIGRATION'' ' +
        'union all select 1 from RDB$PROCEDURES where coalesce(RDB$SYSTEM_FLAG, 0) = 0 ' +
        'union all select 1 from RDB$FUNCTIONS where coalesce(RDB$SYSTEM_FLAG, 0) = 0 ' +
        'union all select 1 from RDB$PACKAGES where coalesce(RDB$SYSTEM_FLAG, 0) = 0 ' +
        'union all select 1 from RDB$GENERATORS where coalesce(RDB$SYSTEM_FLAG, 0) = 0 ' +
        'union all select 1 from RDB$FIELDS where coalesce(RDB$SYSTEM_FLAG, 0) = 0 ' +
        'and RDB$FIELD_NAME not starting with ''RDB$'' ' +
        'union all select 1 from RDB$TRIGGERS where coalesce(RDB$SYSTEM_FLAG, 0) = 0';
      Query.Open;
      Result := Query.IsEmpty;
    finally
      Query.Free;
    end;
  end;
  finally
    FConnection.Rollback;
  end;
  FInventoryRead := Result;
  if Result then
    FVerifiedInventory := Copy(Applied);
end;

procedure TFireDACMaintenance.RequireRecoveryEvidence(const Applied, Expected: array of TMigrationStamp);
var
  Index: Integer;
begin
  if FStarted then
    raise EMigrationError.Create('The migration transaction has already been started.');
  FBackupHold := nil;
  if not FInventoryRead or (Length(Applied) <> Length(FVerifiedInventory)) or
     (CheckSchemaCompatibility(Expected, Applied) <> scUpgradeRequired) then
    raise EMigrationError.Create('Migration inventory was not verified.');
  for Index := 0 to High(Applied) do
    if (Applied[Index].Version <> FVerifiedInventory[Index].Version) or
       not SameText(Applied[Index].Checksum, FVerifiedInventory[Index].Checksum) then
      raise EMigrationError.Create('Migration inventory changed.');
  FBackupHold := FEvidence.Verify(FDatabaseIdentity, Applied, Expected);
  SetLength(FExpected, Length(Expected));
  for Index := 0 to High(Expected) do
    FExpected[Index] := Expected[Index];
end;

function TFireDACMaintenance.BeginTransaction: IMigrationTransaction;
begin
  if (FBackupHold = nil) or FStarted then
    raise EMigrationError.Create('Verified recovery evidence is required before starting a migration.');
  CheckMaintenance;
  if FConnection.InTransaction then
    raise EMigrationError.Create('A preflight transaction is still active.');
  FConnection.TxOptions.AutoCommit := False;
  FConnection.TxOptions.AutoStart := False;
  FConnection.TxOptions.AutoStop := False;
  FConnection.TxOptions.EnableNested := False;
  FConnection.TxOptions.Isolation := xiReadCommitted;
  FConnection.TxOptions.Params.Text := 'nowait';
  FConnection.StartTransaction;
  FConnection.ExecSQL('SET TIME ZONE ''UTC''');
  FStarted := True;
  Result := Self;
end;

procedure TFireDACMaintenance.RequireActive;
begin
  if not FStarted or not FConnection.InTransaction then
    raise EMigrationError.Create('No active migration transaction.');
end;

procedure TFireDACMaintenance.ExecuteDdl(const Sql: TBytes);
var
  Statement: TPackagedStatement;
  Query: TFDQuery;
begin
  RequireActive;
  FCanCommit := False;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    Query.ResourceOptions.PreprocessCmdText := False;
    for Statement in ParsePackagedMigration(Sql) do
    begin
      Query.SQL.Text := Statement.Sql;
      Query.ExecSQL;
      if Statement.ObjectKind <> '' then
        FCreatedObjects.Add(Statement.ObjectKind + ':' + Statement.ObjectName);
    end;
  finally
    Query.Free;
  end;
end;

procedure TFireDACMaintenance.RecordApplied(const Stamp: TMigrationStamp);
var
  Query: TFDQuery;
begin
  RequireActive;
  FCanCommit := False;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    Query.SQL.Text := 'insert into SCHEMA_MIGRATION (VERSION_NO, CHECKSUM, APPLIED_UTC) ' +
      'values (:VERSION_NO, :CHECKSUM, LOCALTIMESTAMP)';
    Query.ParamByName('VERSION_NO').AsInteger := Stamp.Version;
    Query.ParamByName('CHECKSUM').AsString := Stamp.Checksum;
    Query.ExecSQL;
  finally
    Query.Free;
  end;
end;

procedure TFireDACMaintenance.VerifyCreatedObjects;
var
  Item: string;
  Parts, Column: TArray<string>;
  Query: TFDQuery;
begin
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := FConnection;
    for Item in FCreatedObjects do
    begin
      Parts := Item.Split([':']);
      if (Parts[0] = 'COLUMN') or (Parts[0] = 'NULLABLE_COLUMN') then
      begin
        Column := Parts[1].Split(['.']);
        Query.SQL.Text := 'select 1 from RDB$RELATION_FIELDS where RDB$RELATION_NAME = :RELATION ' +
          'and RDB$FIELD_NAME = :NAME and coalesce(RDB$NULL_FLAG, 0) = :NULL_FLAG';
        Query.ParamByName('RELATION').AsString := Column[0];
        Query.ParamByName('NAME').AsString := Column[1];
        Query.ParamByName('NULL_FLAG').AsInteger := Ord(Parts[0] = 'COLUMN');
      end
      else if Parts[0] = 'TABLE' then
        Query.SQL.Text := 'select 1 from RDB$RELATIONS where RDB$RELATION_NAME = :NAME and RDB$VIEW_BLR is null'
      else if Parts[0] = 'TEMP_TABLE' then
        Query.SQL.Text := 'select 1 from RDB$RELATIONS where RDB$RELATION_NAME = :NAME and RDB$RELATION_TYPE = 5'
      else if Parts[0] = 'INDEX' then
        Query.SQL.Text := 'select 1 from RDB$INDICES where RDB$INDEX_NAME = :NAME'
      else if Parts[0] = 'ROLE' then
        Query.SQL.Text := 'select 1 from RDB$ROLES where RDB$ROLE_NAME = :NAME'
      else if Parts[0] = 'EXCEPTION' then
        Query.SQL.Text := 'select 1 from RDB$EXCEPTIONS where RDB$EXCEPTION_NAME = :NAME'
      else if Parts[0] = 'PROCEDURE' then
        Query.SQL.Text := 'select 1 from RDB$PROCEDURES where RDB$PROCEDURE_NAME = :NAME and RDB$VALID_BLR = 1'
      else if Parts[0] = 'FUNCTION' then
        Query.SQL.Text := 'select 1 from RDB$FUNCTIONS where RDB$FUNCTION_NAME = :NAME and RDB$VALID_BLR = 1'
      else if Parts[0] = 'TRIGGER' then
        Query.SQL.Text := 'select 1 from RDB$TRIGGERS where RDB$TRIGGER_NAME = :NAME and RDB$VALID_BLR = 1'
      else
        Query.SQL.Text := 'select 1 from RDB$GENERATORS where RDB$GENERATOR_NAME = :NAME';
      if (Parts[0] <> 'COLUMN') and (Parts[0] <> 'NULLABLE_COLUMN') then
        Query.ParamByName('NAME').AsString := Parts[1];
      Query.Open;
      if Query.IsEmpty then
        raise EMigrationError.Create('A created schema object could not be verified.');
      Query.Close;
    end;
  finally
    Query.Free;
  end;
end;

procedure TFireDACMaintenance.VerifySchema(const Expected: array of TMigrationStamp);
var
  Inventory: TArray<TMigrationStamp>;
begin
  RequireActive;
  FCanCommit := False;
  Inventory := ReadFireDACMigrationInventory(FConnection, True,
    not FCreatedObjects.Contains('TABLE:RL_MIGRATION_STAGE'));
  if (CheckSchemaCompatibility(Expected, Inventory) <> scCompatible) or
     (CheckSchemaCompatibility(FExpected, Inventory) = scIncompatible) then
    raise EMigrationError.Create('Migration ledger verification failed.');
  VerifyCreatedObjects;
  CheckMaintenance;
  FCanCommit := True;
end;

procedure TFireDACMaintenance.Commit;
begin
  RequireActive;
  if not FCanCommit then
    raise EMigrationError.Create('Schema verification is required before commit.');
  FCanCommit := False;
  CommitAndVerify(FConnection);
  FStarted := False;
  FCreatedObjects.Clear;
end;

procedure TFireDACMaintenance.Rollback;
begin
  FCanCommit := False;
  try
    if FConnection.InTransaction then
      FConnection.Rollback;
    FStarted := False;
    FCreatedObjects.Clear;
  except
    // A lost attachment cannot bring a database in single-user shutdown online.
  end;
end;

function TFireDACMaintenance.ReadStage: TMigrationStage;
var
  Inventory: TArray<TMigrationStamp>;
begin
  CheckMaintenance;
  FConnection.StartTransaction;
  try
    Inventory := ReadFireDACMigrationInventory(FConnection, True);
    Result := ReadMigrationStage(FConnection, Length(Inventory), True);
  finally
    FConnection.Rollback;
  end;
end;

procedure TFireDACMaintenance.BeginWork;
begin
  BeginTransaction;
end;

procedure TFireDACMaintenance.Execute(const Sql: TBytes);
begin
  ExecuteDdl(Sql);
end;

procedure TFireDACMaintenance.WriteStage(Complete: Boolean);
var
  Q: TFDQuery;
begin
  RequireActive;
  FCanCommit := False;
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := FConnection;
    if Complete then
      Q.SQL.Text := 'update RL_MIGRATION_STAGE set STAGE_CODE=''COMPLETE'' where VERSION_NO=5 ' +
        'and PACKAGE_HASH=:P and BACKFILL_HASH=:B and STAGE_CODE=''DDL_COMMITTED'''
    else
      Q.SQL.Text := 'insert into RL_MIGRATION_STAGE (VERSION_NO,PACKAGE_HASH,BACKFILL_HASH,STAGE_CODE) ' +
        'values (5,:P,:B,''DDL_COMMITTED'')';
    Q.ParamByName('P').AsString := DispatchDraftsMigrationSHA256;
    Q.ParamByName('B').AsString := StageBackfillSHA256;
    Q.ExecSQL;
    if Q.RowsAffected <> 1 then raise EMigrationError.Create('Migration stage ownership or state changed.');
  finally
    Q.Free;
  end;
end;

procedure TFireDACMaintenance.RecordVersion(const Stamp: TMigrationStamp);
begin
  RecordApplied(Stamp);
end;

procedure TFireDACMaintenance.VerifyPrefix(const Expected: array of TMigrationStamp);
begin
  VerifySchema(Expected);
end;

procedure TFireDACMaintenance.VerifyMetadata(const Sql: TBytes);
var
  S: TPackagedStatement;
begin
  RequireActive;
  for S in ParsePackagedMigration(Sql) do
    if (S.ObjectKind <> '') and not FCreatedObjects.Contains(S.ObjectKind+':'+S.ObjectName) then
      FCreatedObjects.Add(S.ObjectKind+':'+S.ObjectName);
  VerifyCreatedObjects;
end;

procedure TFireDACMaintenance.VerifyBackfill;
var
  Q: TFDQuery;
begin
  RequireActive;
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := FConnection;
    Q.SQL.Text := 'select 1 from DISPATCH_ITEM where LINE_UUID is null or CHAR_LENGTH(TRIM(LINE_UUID))<>36';
    Q.Open;
    if not Q.Eof then raise EMigrationError.Create('The dispatch line backfill is incomplete.');
  finally
    Q.Free;
  end;
end;

procedure TFireDACMaintenance.CommitWork;
begin
  Commit;
end;

procedure TFireDACMaintenance.RollbackWork;
begin
  Rollback;
end;

end.

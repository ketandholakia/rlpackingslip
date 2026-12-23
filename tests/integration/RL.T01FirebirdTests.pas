unit RL.T01FirebirdTests;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  RL.DatabaseConnections,
  RL.FireDACConnector,
  RL.MigrationRunner,
  RL.SchemaCompatibility;

type
  TT01Connector = class(TFireDACConnector)
  public
    function OpenFixture(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential; ReadOnly: Boolean): TFDConnection;
  end;

  [TestFixture]
  TT01FirebirdTests = class
  private
    FFresh, FUpgrade, FObserver, FOperator, FDisabled, FAgent: TDatabaseProfile;
    FFreshEvidence, FUpgradeEvidence, FPackageRoot: string;
    FCredentials: IDatabaseCredentialProvider;
    FDriverOwner: IDatabaseConnector;
    FDriver: TT01Connector;
    function OpenFixture(const Profile: TDatabaseProfile; const Login: string;
      ReadOnly: Boolean): TFDConnection;
    function ReadInventory(const Profile: TDatabaseProfile): TArray<TMigrationStamp>;
    procedure ApplyAndVerify(const Profile: TDatabaseProfile; const EvidenceFile: string;
      const ExpectedBefore: array of TMigrationStamp);
    procedure AssertQueueUnclaimed;
  public
    [Setup] procedure LoadScenario;
    [TearDown] procedure ReleaseDriver;
    [Test] procedure FreshLedgerAppliesBothMigrations;
    [Test] procedure VersionOneUpgradePreservesExistingRows;
    [Test] procedure OperatorCanUpdateDraftButCannotBypassGrants;
    [Test] procedure DisabledOperatorAndAgentRemainRestricted;
    [Test] procedure OwnerCannotRewriteIssuedSnapshot;
    [Test] procedure OverlappingClaimsProduceOneDurableFence;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IniFiles,
  System.Variants,
  FireDAC.Stan.Error,
  FireDAC.Stan.Param,
  FireDAC.Stan.Option,
  RL.DatabaseProfileFile,
  RL.FireDACMigrationTarget,
  RL.MigrationManifest,
  RL.PackagedMigrationSource,
  RL.RecoveryEvidenceFile,
  RL.WindowsCredentials;

const
  NoPermission = 335544352;
  UserException = 335544517;
  NoWaitLockConflict = 335544345;
  UpdateConflict = 335544451;
  TransactionConflict = 335544336;
  DraftID = 71112;
  AddressID = 71111;
  LabelID = 71120;
  AgentID = 71121;
  FirstAttempt = 71125;
  SecondAttempt = 71126;
  AgentGeneration: Int64 = 7;
  ClaimSQL = 'execute procedure RL_CLAIM_ATTEMPT(71125, 7)';

function ReadProfile(Ini: TMemIniFile; const Key, AliasName, Role: string): TDatabaseProfile;
begin
  Result := ReadDatabaseProfile(Ini.ReadString('T01', Key, ''));
  if (Result.Host <> '127.0.0.1') or (Result.Port = 3050) or
     (Result.DatabaseAlias <> AliasName) or (Result.RoleName <> Role) then
    raise Exception.Create('T01 requires its dedicated loopback aliases, roles and an isolated port.');
end;

function Scalar(Connection: TFDConnection; const SQL: string;
  const Values: array of Variant): Variant;
var
  Query: TFDQuery;
  Index: Integer;
begin
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.SQL.Text := SQL;
    Assert.AreEqual(Integer(Length(Values)), Query.Params.Count, 'Unexpected bound parameter count.');
    for Index := 0 to High(Values) do
      Query.Params[Index].Value := Values[Index];
    Query.Open;
    Assert.IsFalse(Query.Eof, 'Expected a scalar row.');
    Result := Query.Fields[0].Value;
  finally
    Query.Free;
  end;
end;

function ExecuteProcedure(Connection: TFDConnection; const Name, Output: string;
  const Names: array of string; const Values: array of Variant): Variant;
var
  Command: TFDStoredProc;
  Index: Integer;
begin
  Assert.AreEqual(Integer(Length(Names)), Integer(Length(Values)), 'Unexpected procedure parameter count.');
  Command := TFDStoredProc.Create(nil);
  try
    Command.Connection := Connection;
    Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
    Command.StoredProcName := Name;
    Command.Prepare;
    for Index := 0 to High(Names) do
      Command.ParamByName(Names[Index]).Value := Values[Index];
    Command.ExecProc;
    Result := Command.ParamByName(Output).Value;
  finally
    Command.Free;
  end;
end;

function UpdateDraft(Connection: TFDConnection; Revision: Integer): Variant;
var
  FixtureDate: TDateTime;
begin
  FixtureDate := EncodeDate(2020, 1, 1);
  Result := ExecuteProcedure(Connection, 'RL_UPDATE_DRAFT_HEADER', 'NEW_REVISION',
    ['P_ID', 'P_REVISION', 'P_ADDRESS_ID', 'P_PO_NO', 'P_PO_DATE', 'P_DISPATCH_DATE'],
    [DraftID, Revision, AddressID, 'T01 changed PO', VarFromDateTime(FixtureDate), VarFromDateTime(FixtureDate)]);
end;

function Claim(Connection: TFDConnection; Attempt: Int64): string;
begin
  Result := Trim(VarToStr(ExecuteProcedure(Connection, 'RL_CLAIM_ATTEMPT', 'FENCE_TOKEN',
    ['P_ATTEMPT_ID', 'P_GENERATION'], [Attempt, AgentGeneration])));
end;

procedure StartWrite(Connection: TFDConnection);
begin
  Assert.IsFalse(Connection.InTransaction, 'An earlier transaction was left open.');
  Connection.TxOptions.Isolation := xiReadCommitted;
  Connection.TxOptions.AutoCommit := False;
  Connection.TxOptions.AutoStart := False;
  Connection.TxOptions.AutoStop := False;
  Connection.TxOptions.EnableNested := False;
  Connection.TxOptions.Params.Text := 'nowait';
  Connection.StartTransaction;
end;

procedure ExpectDatabaseError(const Action: TProc; const Codes: array of Integer;
  const ExpectedMarker: string = '');
var
  Index, Code: Integer;
  Found: Boolean;
begin
  try
    Action();
  except
    on E: EFDDBEngineException do
    begin
      Found := False;
      for Index := 0 to E.ErrorCount - 1 do
        for Code in Codes do
          Found := Found or (E.Errors[Index].ErrorCode = Code);
      Assert.IsTrue(Found, Format('Unexpected Firebird native code %d.', [E.ErrorCode]));
      if ExpectedMarker <> '' then
        Assert.IsTrue(Pos(ExpectedMarker, UpperCase(E.Message)) > 0,
          'The expected protected procedure or trigger did not reject the command.');
      Exit;
    end;
  end;
  Assert.Fail('Firebird unexpectedly allowed the command.');
end;

function TT01Connector.OpenFixture(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential; ReadOnly: Boolean): TFDConnection;
begin
  Result := OpenVerifiedTransport(Profile, Credential, ReadOnly);
end;

procedure TT01FirebirdTests.LoadScenario;
var
  Ini: TMemIniFile;
  Scenario: string;
begin
  Scenario := ParamStr(2);
  Assert.IsTrue(IsFixedDrivePath(Scenario) and FileExists(Scenario),
    'Supply an approved local T01 scenario file.');
  Ini := TMemIniFile.Create(Scenario, TEncoding.UTF8);
  try
    FFresh := ReadProfile(Ini, 'FreshOwner', 'RL_T01_FRESH', '');
    FUpgrade := ReadProfile(Ini, 'UpgradeOwner', 'RL_T01_UPGRADE', '');
    FObserver := ReadProfile(Ini, 'RuntimeOwner', 'RL_T01_RUNTIME', '');
    FOperator := ReadProfile(Ini, 'Operator', 'RL_T01_RUNTIME', 'RL_OPERATOR');
    FDisabled := ReadProfile(Ini, 'DisabledOperator', 'RL_T01_RUNTIME', 'RL_OPERATOR');
    FAgent := ReadProfile(Ini, 'Agent', 'RL_T01_RUNTIME', 'RL_AGENT');
    FFreshEvidence := Ini.ReadString('T01', 'FreshRecovery', '');
    FUpgradeEvidence := Ini.ReadString('T01', 'UpgradeRecovery', '');
    FPackageRoot := Ini.ReadString('T01', 'PackageRoot', '');
  finally
    Ini.Free;
  end;
  Assert.IsTrue((FFresh.ExpectedDatabaseIdentity <> FUpgrade.ExpectedDatabaseIdentity) and
    (FFresh.ExpectedDatabaseIdentity <> FObserver.ExpectedDatabaseIdentity) and
    (FUpgrade.ExpectedDatabaseIdentity <> FObserver.ExpectedDatabaseIdentity),
    'Fresh, upgrade and runtime databases must have different GUIDs.');
  Assert.IsTrue((FOperator.ExpectedDatabaseIdentity = FObserver.ExpectedDatabaseIdentity) and
    (FDisabled.ExpectedDatabaseIdentity = FObserver.ExpectedDatabaseIdentity) and
    (FAgent.ExpectedDatabaseIdentity = FObserver.ExpectedDatabaseIdentity),
    'Runtime profiles must identify the same disposable database.');
  Assert.IsTrue((FFresh.Port = FObserver.Port) and (FUpgrade.Port = FObserver.Port) and
    (FOperator.Port = FObserver.Port) and (FDisabled.Port = FObserver.Port) and (FAgent.Port = FObserver.Port),
    'All T01 fixtures must use the same isolated server port.');
  FCredentials := TWindowsCredentialProvider.Create;
end;

procedure TT01FirebirdTests.ReleaseDriver;
begin
  FDriver := nil;
  FDriverOwner := nil;
end;

function TT01FirebirdTests.OpenFixture(const Profile: TDatabaseProfile; const Login: string;
  ReadOnly: Boolean): TFDConnection;
var
  Credential: TDatabaseCredential;
  CurrentLogin: string;
begin
  if FDriver = nil then
  begin
    FDriver := TT01Connector.Create(Profile.VendorLibraryPath);
    FDriverOwner := FDriver;
  end;
  Credential := FCredentials.ReadCredential(Profile.CredentialKey);
  try
    if (Credential.UserName = '') or SameText(Trim(Credential.UserName), 'SYSDBA') or
       (Credential.Password = '') then
      raise Exception.Create('T01 requires a named fixture credential.');
    Result := FDriver.OpenFixture(Profile, Credential, ReadOnly);
  finally
    Credential := Default(TDatabaseCredential);
  end;
  try
    Assert.AreEqual(Profile.ExpectedDatabaseIdentity, UpperCase(Trim(VarToStr(
      Scalar(Result, 'select RDB$GET_CONTEXT(''SYSTEM'', ''DB_GUID'') from RDB$DATABASE', [])))),
      'Wrong T01 database identity.');
    CurrentLogin := Trim(VarToStr(Scalar(Result, 'select CURRENT_USER from RDB$DATABASE', [])));
    if Login = '' then
      Assert.AreEqual(CurrentLogin, Trim(VarToStr(Scalar(Result, 'select MON$OWNER from MON$DATABASE', []))),
        'The fixture observer must be its named database owner.')
    else
      Assert.AreEqual(Login, CurrentLogin, 'Wrong fixture login for this test.');
    if Profile.DatabaseAlias = 'RL_T01_RUNTIME' then
      Assert.IsTrue(CheckSchemaCompatibility(FoundationMigrationManifest,
        ReadFireDACMigrationInventory(Result)) = scCompatible, 'Runtime fixture migrations are incomplete.');
  except
    Result.Free;
    raise;
  end;
end;

function TT01FirebirdTests.ReadInventory(const Profile: TDatabaseProfile): TArray<TMigrationStamp>;
var
  Connection: TFDConnection;
begin
  Connection := OpenFixture(Profile, '', True);
  try
    Result := ReadFireDACMigrationInventory(Connection);
  finally
    Connection.Free;
  end;
end;

procedure TT01FirebirdTests.ApplyAndVerify(const Profile: TDatabaseProfile; const EvidenceFile: string;
  const ExpectedBefore: array of TMigrationStamp);
var
  Source: IMigrationSource;
  Target: IMigrationTarget;
  Before, Expected: TArray<TMigrationStamp>;
begin
  Before := ReadInventory(Profile);
  if Length(ExpectedBefore) = 0 then
    Assert.AreEqual(0, Integer(Length(Before)), 'Fresh fixture ledger must be empty.')
  else
    Assert.IsTrue(CheckSchemaCompatibility(ExpectedBefore, Before) = scCompatible,
      'Upgrade fixture must start with the exact prior manifest.');
  ReleaseDriver;
  Source := TPackagedMigrationSource.Create(FPackageRoot);
  Target := CreateFireDACMigrationTarget(Profile, FCredentials, TRecoveryEvidenceFile.Create(EvidenceFile));
  Expected := FoundationMigrationManifest;
  Assert.IsTrue(ApplyMigrations(Expected, Source, Target) = mrApplied);
  Assert.IsTrue(CheckSchemaCompatibility(Expected, ReadInventory(Profile)) = scCompatible,
    'The complete ledger must survive reconnection.');
  ReleaseDriver;
  Assert.IsTrue(ApplyMigrations(Expected, Source, Target) = mrAlreadyCurrent,
    'Reapplying a verified manifest must be a no-op.');
end;

procedure TT01FirebirdTests.FreshLedgerAppliesBothMigrations;
begin
  ApplyAndVerify(FFresh, FFreshEvidence, []);
end;

procedure TT01FirebirdTests.VersionOneUpgradePreservesExistingRows;
var
  Prior: TArray<TMigrationStamp>;
  Connection: TFDConnection;
  Expected: TArray<TMigrationStamp>;
begin
  Connection := OpenFixture(FUpgrade, '', True);
  try
    Assert.AreEqual('T01 upgrade sentinel', VarToStr(Scalar(Connection,
      'select COMPANY_NAME from COMPANY where ID = 71001 and REVISION = 7', [])));
  finally
    Connection.Free;
  end;
  Expected := FoundationMigrationManifest;
  Prior := Copy(Expected, 0, 1);
  ApplyAndVerify(FUpgrade, FUpgradeEvidence, Prior);
  Connection := OpenFixture(FUpgrade, '', True);
  try
    Assert.AreEqual('T01 upgrade sentinel', VarToStr(Scalar(Connection,
      'select COMPANY_NAME from COMPANY where ID = 71001 and REVISION = 7', [])));
  finally
    Connection.Free;
  end;
end;

procedure TT01FirebirdTests.OperatorCanUpdateDraftButCannotBypassGrants;
var
  Connection: TFDConnection;
begin
  Connection := OpenFixture(FOperator, 'T01_OPERATOR', False);
  try
    StartWrite(Connection);
    try
      Assert.AreEqual('2', VarToStr(UpdateDraft(Connection, 1)));
      ExpectDatabaseError(
        procedure begin UpdateDraft(Connection, 1); end,
        [UserException], 'RL_CONFLICT');
      ExpectDatabaseError(
        procedure begin Connection.ExecSQL('update DISPATCH set REVISION = REVISION where ID = 71112'); end,
        [NoPermission]);
      ExpectDatabaseError(
        procedure begin Connection.ExecSQL('update ISSUED_LABEL set CONTENT_HASH = CONTENT_HASH where ID = 71120'); end,
        [NoPermission]);
      ExpectDatabaseError(
        procedure begin Connection.ExecSQL(ClaimSQL); end,
        [NoPermission]);
    finally
      Connection.Rollback;
    end;
  finally
    Connection.Free;
  end;
end;

procedure TT01FirebirdTests.DisabledOperatorAndAgentRemainRestricted;
var
  Connection: TFDConnection;
begin
  Connection := OpenFixture(FDisabled, 'T01_DISABLED', False);
  try
    StartWrite(Connection);
    try
      ExpectDatabaseError(
        procedure begin UpdateDraft(Connection, 1); end,
        [UserException], 'RL_ACCESS_DENIED');
    finally
      Connection.Rollback;
    end;
  finally
    Connection.Free;
  end;
  Connection := OpenFixture(FAgent, 'T01_AGENT', False);
  try
    ExpectDatabaseError(
      procedure begin Scalar(Connection, 'select ID from ISSUED_LABEL where ID = :ID', [LabelID]); end,
      [NoPermission]);
    ExpectDatabaseError(
      procedure begin
        Connection.ExecSQL('execute procedure RL_UPDATE_DRAFT_HEADER(71112, 1, 71111, ' +
          '''T01 changed PO'', date ''2020-01-01'', date ''2020-01-01'')');
      end,
      [NoPermission]);
  finally
    Connection.Free;
  end;
end;

procedure TT01FirebirdTests.OwnerCannotRewriteIssuedSnapshot;
var
  Connection: TFDConnection;
begin
  Connection := OpenFixture(FObserver, '', False);
  try
    StartWrite(Connection);
    try
      ExpectDatabaseError(
        procedure begin
          Connection.ExecSQL('update ISSUED_LABEL set CONTENT_HASH = CONTENT_HASH where ID = 71120');
        end, [UserException], 'RL_IMMUTABLE');
    finally
      Connection.Rollback;
    end;
  finally
    Connection.Free;
  end;
end;

procedure TT01FirebirdTests.AssertQueueUnclaimed;
var
  Owner: TFDConnection;
begin
  Owner := OpenFixture(FObserver, '', True);
  try
    Assert.AreEqual('2', VarToStr(Scalar(Owner, 'select count(*) from PRINT_ATTEMPT ' +
      'where ID in (71125,71126) and STATE_CODE = ''PREPARED'' and FENCE_TOKEN is null', [])),
      'Restore the disposable runtime fixture before repeating a claim race.');
    Assert.AreEqual('0', VarToStr(Scalar(Owner, 'select count(*) from RL_ATTEMPT_FENCE', [])));
    Assert.AreEqual('PREPARED', VarToStr(Scalar(Owner, 'select STATE_CODE from PRINT_JOB where ID = 71122', [])));
    Assert.AreEqual('0', VarToStr(Scalar(Owner, 'select count(*) from AUDIT_EVENT ' +
      'where EVENT_CODE = ''PRINT_ATTEMPT_CLAIMED'' and CORRELATION_ID in (''71125'', ''71126'')', [])));
  finally
    Owner.Free;
  end;
end;

procedure TT01FirebirdTests.OverlappingClaimsProduceOneDurableFence;
var
  Owner, ClosingSession, Winner, Contender: TFDConnection;
  WinnerAttachment, ContenderAttachment, Fence: string;
  Attempt: Integer;
begin
  AssertQueueUnclaimed;
  ClosingSession := OpenFixture(FAgent, 'T01_AGENT', False);
  try
    StartWrite(ClosingSession);
    Assert.AreEqual(36, Integer(Length(Claim(ClosingSession, FirstAttempt))));
    Assert.IsTrue(ClosingSession.InTransaction);
  finally
    // Intentionally close an active transaction without calling either commit or rollback.
    ClosingSession.Free;
  end;
  AssertQueueUnclaimed;
  Winner := OpenFixture(FAgent, 'T01_AGENT', False);
  try
    Contender := OpenFixture(FAgent, 'T01_AGENT', False);
    try
      WinnerAttachment := VarToStr(Scalar(Winner, 'select CURRENT_CONNECTION from RDB$DATABASE', []));
      ContenderAttachment := VarToStr(Scalar(Contender, 'select CURRENT_CONNECTION from RDB$DATABASE', []));
      Assert.IsTrue(WinnerAttachment <> ContenderAttachment, 'Claim race requires distinct attachments.');
      StartWrite(Winner);
      try
        Fence := Claim(Winner, FirstAttempt);
        Assert.AreEqual(36, Integer(Length(Fence)), 'The winning claim must return a fence.');
        StringToGUID('{' + Fence + '}');
        for Attempt := FirstAttempt to SecondAttempt do
        begin
          StartWrite(Contender);
          try
            ExpectDatabaseError(
              procedure begin Claim(Contender, Attempt); end,
              [NoWaitLockConflict, UpdateConflict, TransactionConflict]);
          finally
            Contender.Rollback;
          end;
        end;
        Winner.Commit;
      finally
        if Winner.InTransaction then
          Winner.Rollback;
      end;

      StartWrite(Contender);
      try
        ExpectDatabaseError(
          procedure begin Claim(Contender, SecondAttempt); end,
          [UserException], 'RL_CONFLICT');
        ExpectDatabaseError(
          procedure begin
            Contender.ExecSQL('execute procedure RL_FINISH_ATTEMPT(:ID, :GENERATION, ' +
              '''00000000-0000-0000-0000-000000000000'', ''FAILED_SAFE'', null, null, null, null, null)',
              [FirstAttempt, AgentGeneration]);
          end, [UserException], 'RL_CONFLICT');
      finally
        Contender.Rollback;
      end;
    finally
      Contender.Free;
    end;
  finally
    Winner.Free;
  end;

  Owner := OpenFixture(FObserver, '', True);
  try
    Assert.AreEqual('1', VarToStr(Scalar(Owner, 'select count(*) from PRINT_ATTEMPT ' +
      'where STATE_CODE = ''SUBMITTING''', [])));
    Assert.AreEqual(Fence, Trim(VarToStr(Scalar(Owner, 'select FENCE_TOKEN from PRINT_ATTEMPT ' +
      'where ID = 71125 and AGENT_ID = 71121 and STATE_CODE = ''SUBMITTING''', []))));
    Assert.AreEqual('7', VarToStr(Scalar(Owner, 'select GENERATION_NO from RL_ATTEMPT_FENCE ' +
      'where ATTEMPT_ID = 71125', [])));
    Assert.AreEqual('0', VarToStr(Scalar(Owner, 'select count(*) from RL_ATTEMPT_FENCE where ATTEMPT_ID = 71126', [])));
    Assert.AreEqual('PREPARED', VarToStr(Scalar(Owner, 'select STATE_CODE from PRINT_ATTEMPT where ID = 71126', [])));
    Assert.AreEqual('1', VarToStr(Scalar(Owner, 'select count(*) from AUDIT_EVENT ' +
      'where EVENT_CODE = ''PRINT_ATTEMPT_CLAIMED'' and CORRELATION_ID = ''71125''', [])));
  finally
    Owner.Free;
  end;
end;

end.

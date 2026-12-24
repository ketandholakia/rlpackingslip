unit RL.T05AFirebirdTests;

interface

uses
  DUnitX.TestFramework, FireDAC.Comp.Client, RL.DatabaseConnections,
  RL.FireDACConnector, RL.MigrationRunner, RL.SchemaCompatibility;

type
  TQueueConnector = class(TFireDACConnector)
  public
    function Connect(const Profile: TDatabaseProfile; const Login: TDatabaseCredential): TFDConnection;
  end;

  [TestFixture]
  TT05AFirebirdTests = class
  private
    FDriver: TQueueConnector;
    FOwner: IDatabaseConnector;
    FCredentials: IDatabaseCredentialProvider;
    FClient, FSupervisor, FAgent, FOther, FAdmin, FObserver: TFDConnection;
    FJob, FAttempt: Int64;
    FFence, FTag: string;
    function Open(const Key, Role: string; const AliasName: string = 'RL_T05A_RUNTIME'): TFDConnection;
    procedure Migrate(const Key, AliasName: string; Prefix: Integer);
    procedure PrepareCopy(LabelID: Integer; Copies: Integer = 1);
    procedure ClaimCopy;
    procedure Resolve(const Decision: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure Cleanup;
    [Test] procedure FreshThroughNine;
    [Test] procedure UpgradeEightPreservesProof;
    [Test] procedure DefaultCopy;
    [Test] procedure EmptySelection;
    [Test] procedure InvalidUUID;
    [Test] procedure SameUUID;
    [Test] procedure ChangedFingerprint;
    [Test] procedure DuplicateOriginal;
    [Test] procedure ConcurrentOriginals;
    [Test] procedure ConcurrentMatchingToken;
    [Test] procedure ZeroCopies;
    [Test] procedure TooManyCopies;
    [Test] procedure ExtraCopiesNeedConsent;
    [Test] procedure ConfirmedExpansion;
    [Test] procedure MissingBitmap;
    [Test] procedure MalformedMatchingHash;
    [Test] procedure TamperedProof;
    [Test] procedure UnknownProfileBinding;
    [Test] procedure ForeignLabelRollsBackBatch;
    [Test] procedure ExplicitRollback;
    [Test] procedure DisabledPrincipal;
    [Test] procedure UnassignedAgent;
    [Test] procedure ForbiddenMutations;
    [Test] procedure LegacyBypassDenied;
    [Test] procedure WrongGeneration;
    [Test] procedure WrongEpoch;
    [Test] procedure OverlappingClaims;
    [Test] procedure CancelWins;
    [Test] procedure ClaimWins;
    [Test] procedure HeldArmDenied;
    [Test] procedure StaleFenceAndGeneration;
    [Test] procedure ArmOnceAndSeparatePhysical;
    [Test] procedure UnknownNoReplay;
    [Test] procedure SupervisorReplacement;
    [Test] procedure RestoreRotationHoldsOldWork;
    [Test] procedure ExpiredHeartbeatRequiresIsolation;
  end;

implementation

uses
  System.SysUtils, System.Classes, System.IniFiles, System.Variants,
  FireDAC.Stan.Error, FireDAC.Stan.Option, FireDAC.Stan.Param, RL.DatabaseProfileFile,
  RL.FireDACMigrationTarget, RL.MigrationManifest, RL.PackagedMigrationSource,
  RL.RecoveryEvidenceFile, RL.WindowsCredentials;

const
  Epoch = '10000000-0000-4000-8000-000000000001';
  OtherEpoch = '10000000-0000-4000-8000-000000000002';
  Token = '20000000-0000-4000-8000-000000000001';
  Token2 = '20000000-0000-4000-8000-000000000002';
  Binding = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  NoPermission = 335544352;
  UserException = 335544517;
  NoWaitLockConflict = 335544345;
  UpdateConflict = 335544451;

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


function TQueueConnector.Connect(const Profile: TDatabaseProfile;
  const Login: TDatabaseCredential): TFDConnection;
begin
  Result := OpenVerifiedTransport(Profile,Login,False);
end;

function Setting(const Key: string): string;
var
  Ini: TMemIniFile;
begin
  Ini := TMemIniFile.Create(ParamStr(2),TEncoding.UTF8);
  try
    Result := Ini.ReadString('T05A',Key,'');
  finally
    Ini.Free;
  end;
end;

function FixtureProfile(const Key, Role, AliasName: string): TDatabaseProfile;
begin
  Result := ReadDatabaseProfile(Setting(Key));
  Assert.IsTrue((Result.Host = '127.0.0.1') and (Result.Port <> 3050) and
    (Result.DatabaseAlias = AliasName) and (Result.RoleName = Role));
end;

function TT05AFirebirdTests.Open(const Key, Role, AliasName: string): TFDConnection;
var
  P: TDatabaseProfile;
  Login: TDatabaseCredential;
begin
  P := FixtureProfile(Key,Role,AliasName);
  if FDriver = nil then
  begin
    FDriver := TQueueConnector.Create(P.VendorLibraryPath);
    FOwner := FDriver;
  end;
  Login := FCredentials.ReadCredential(P.CredentialKey);
  Assert.IsTrue((Login.UserName <> '') and (Login.Password <> '') and
    not SameText(Trim(Login.UserName),'SYSDBA'));
  Result := FDriver.Connect(P,Login);
  try
    Assert.AreEqual(P.ExpectedDatabaseIdentity, UpperCase(Trim(VarToStr(
      Scalar(Result,'select RDB$GET_CONTEXT(''SYSTEM'', ''DB_GUID'') from RDB$DATABASE',[])))));
    if Role = '' then
      Assert.AreEqual('1',VarToStr(Scalar(Result,'select count(*) from MON$DATABASE where MON$OWNER = CURRENT_USER',[])));
    if not ((AliasName = 'RL_T05A_FRESH') or (AliasName = 'RL_T05A_UPGRADE')) then
    begin
      Assert.AreEqual(FixtureProfile(Copy(AliasName,9,1) + LowerCase(Copy(AliasName,10,20)) + 'Owner','',AliasName).ExpectedDatabaseIdentity,
        P.ExpectedDatabaseIdentity);
      Assert.IsTrue(CheckSchemaCompatibility(CurrentMigrationManifest,
        ReadFireDACMigrationInventory(Result)) = scCompatible);
      StartWrite(Result);
    end;
  except
    Result.Free;
    raise;
  end;
end;

procedure TT05AFirebirdTests.Setup;
begin
  FJob := 0;
  FAttempt := 0;
  FCredentials := TWindowsCredentialProvider.Create;
  FClient := Open('Operator','RL_OPERATOR');
  FSupervisor := Open('Supervisor','RL_SUPERVISOR');
  FAgent := Open('Agent','RL_AGENT');
  FAdmin := Open('Admin','RL_ADMIN');
  FObserver := Open('RuntimeOwner','');
end;

procedure TT05AFirebirdTests.Cleanup;
begin
  FreeAndNil(FOther);
  FreeAndNil(FObserver);
  FreeAndNil(FAdmin);
  FreeAndNil(FAgent);
  FreeAndNil(FSupervisor);
  FreeAndNil(FClient);
  FDriver := nil;
  FOwner := nil;
  FCredentials := nil;
end;

procedure TT05AFirebirdTests.Migrate(const Key, AliasName: string; Prefix: Integer);
const
  Sentinel = 'select L.PROOF_HASH || A.STATE_CODE || J.REQUEST_UUID from ISSUED_LABEL L ' +
    'join PRINT_JOB_ITEM I on I.LABEL_ID=L.ID join PRINT_JOB J on J.ID=I.JOB_ID ' +
    'join PRINT_ATTEMPT A on A.JOB_ITEM_ID=I.ID where A.ID=98001 ' +
    'and L.PROOF_HASH=lower(hex_encode(crypt_hash(L.PROOF_BYTES using sha256)))';
var
  P: TDatabaseProfile;
  C: TFDConnection;
  Source: IMigrationSource;
  Target: IMigrationTarget;
  Expected, Prior: TArray<TMigrationStamp>;
  Before: string;
begin
  Cleanup;
  FCredentials := TWindowsCredentialProvider.Create;
  P := FixtureProfile(Key,'',AliasName);
  Assert.IsTrue(P.ExpectedDatabaseIdentity <>
    FixtureProfile('RuntimeOwner','','RL_T05A_RUNTIME').ExpectedDatabaseIdentity);
  Expected := CurrentMigrationManifest;
  Prior := Copy(Expected,0,Prefix);
  C := Open(Key,'',AliasName);
  try
    if Prefix = 0 then Assert.AreEqual(0,Integer(Length(ReadFireDACMigrationInventory(C))))
    else
    begin
      Assert.IsTrue(CheckSchemaCompatibility(Prior,ReadFireDACMigrationInventory(C)) = scCompatible);
      Before := VarToStr(Scalar(C,Sentinel,[]));
      Assert.IsTrue(Length(Before) > 100);
    end;
  finally
    C.Free;
    FDriver := nil;
    FOwner := nil;
  end;
  Source := TPackagedMigrationSource.Create(Setting('PackageRoot'));
  Target := CreateFireDACMigrationTarget(P,FCredentials,TRecoveryEvidenceFile.Create(Setting(Key+'Recovery')));
  Assert.IsTrue(ApplyMigrations(Expected,Source,Target) = mrApplied);
  Assert.IsTrue(ApplyMigrations(Expected,Source,Target) = mrAlreadyCurrent);
  Target := nil;
  C := Open(Key,'',AliasName);
  try
    Assert.IsTrue(CheckSchemaCompatibility(Expected,ReadFireDACMigrationInventory(C)) = scCompatible);
    Assert.AreEqual('0',VarToStr(Scalar(C,'select count(*) from RL_QUEUE_GATE where ON_HOLD=0',[])));
    if Prefix > 0 then Assert.AreEqual(Before,VarToStr(Scalar(C,Sentinel,[])));
  finally
    C.Free;
  end;
end;

procedure CommitStep(C: TFDConnection);
begin
  C.Commit;
  StartWrite(C);
end;

procedure Stage(C: TFDConnection; LabelID: Int64; Copies: Integer = 1; Prior: Int64 = 0);
begin
  if Prior = 0 then C.ExecSQL('insert into RL_PRINT_SELECTION (LABEL_ID,COPIES) values (:L,:N)',[LabelID,Copies])
  else C.ExecSQL('insert into RL_PRINT_SELECTION (LABEL_ID,COPIES,PRIOR_ID) values (:L,:N,:P)',[LabelID,Copies,Prior]);
end;

function Enqueue(C: TFDConnection; const UUID: string; Confirmed: Integer = 0;
  const Purpose: string = 'ORIGINAL'; const Reason: string = ''; const Digest: string = Binding): Int64;
begin
  Result := ExecuteProcedure(C,'RL_PRINT_ENQUEUE','JOB_ID',
    ['P_UUID','P_EPOCH','P_DISPATCH','P_REV','P_PROFILE','P_VERSION','P_BINDING','P_PURPOSE','P_REASON','P_CONFIRMED'],
    [UUID,Epoch,900,2,900,1,Digest,Purpose,Reason,Confirmed]);
end;

function Lookup(C: TFDConnection; const UUID: string): Variant;
begin
  Result := ExecuteProcedure(C,'RL_PRINT_LOOKUP','JOB_ID',['P_UUID'],[UUID]);
end;

function Outcome(C: TFDConnection; ID: Int64): string;
begin
  Result := VarToStr(Scalar(C,'select STATE_CODE from PRINT_ATTEMPT where ID=:A',[ID]));
end;

procedure Beat(C: TFDConnection);
begin
  C.ExecSQL('execute procedure RL_PRINT_HEARTBEAT(7,:E)',[Epoch]);
end;

function Claim(C: TFDConnection; ID: Int64; Generation: Integer = 7): string;
begin
  Result := VarToStr(ExecuteProcedure(C,'RL_PRINT_CLAIM','FENCE_TOKEN',
    ['P_ATTEMPT_ID','P_GENERATION','P_EPOCH'],[ID,Generation,Epoch]));
end;

function Arm(C: TFDConnection; ID: Int64; const Fence: string): string;
begin
  Result := VarToStr(ExecuteProcedure(C,'RL_PRINT_ARM','DOCUMENT_TAG',
    ['P_ATTEMPT','P_GENERATION','P_EPOCH','P_FENCE','P_BINDING'],[ID,7,Epoch,Fence,Binding]));
end;

procedure Finish(C: TFDConnection; ID: Int64; const Fence, State: string; const Tag: Variant;
  const Spool: Variant; Generation: Integer = 7);
var
  Command: TFDStoredProc;
begin
  Command := TFDStoredProc.Create(nil);
  try
    Command.Connection := C;
    Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
    Command.StoredProcName := 'RL_PRINT_FINISH';
    Command.Prepare;
    Command.ParamByName('P_ATTEMPT').AsLargeInt := ID;
    Command.ParamByName('P_GENERATION').AsLargeInt := Generation;
    Command.ParamByName('P_EPOCH').AsString := Epoch;
    Command.ParamByName('P_FENCE').AsString := Fence;
    Command.ParamByName('P_STATE').AsString := State;
    Command.ParamByName('P_QUEUE').AsString := 'SYNTHETIC';
    Command.ParamByName('P_TAG').Value := Tag;
    Command.ParamByName('P_SPOOL').Value := Spool;
    Command.ParamByName('P_BYTES').AsLargeInt := 0;
    Command.ParamByName('P_ERROR').AsString := 'fixture';
    Command.ExecProc;
  finally
    Command.Free;
  end;
end;

procedure Cancel(C: TFDConnection; Job: Int64);
begin
  C.ExecSQL('execute procedure RL_PRINT_CANCEL(:J,:E,''stop'')',[Job,Epoch]);
end;

procedure ReleaseQueue(C: TFDConnection; const ExpectedEpoch: string = Epoch);
begin
  C.ExecSQL('execute procedure RL_PRINT_RELEASE(:E,7,''reviewed'')',[ExpectedEpoch]);
end;

procedure TT05AFirebirdTests.PrepareCopy(LabelID, Copies: Integer);
begin
  Stage(FClient,LabelID,Copies);
  FJob := Enqueue(FClient,Copy(GUIDToString(TGUID.NewGuid),2,36),Ord(Copies > 1));
  CommitStep(FClient);
  FAttempt := Scalar(FObserver,'select ID from PRINT_ATTEMPT where JOB_ITEM_ID in ' +
    '(select ID from PRINT_JOB_ITEM where JOB_ID=:J and COPY_NO=1)',[FJob]);
  Assert.AreEqual('PREPARED',Outcome(FObserver,FAttempt));
end;

procedure TT05AFirebirdTests.ClaimCopy;
begin
  Beat(FAgent);
  FFence := Claim(FAgent,FAttempt);
  Assert.AreEqual(36,Integer(Length(FFence)));
  CommitStep(FAgent);
end;

procedure TT05AFirebirdTests.Resolve(const Decision: string);
begin
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RECONCILE(:A,:E,:D,''inspected'')',[FAttempt,Epoch,Decision]);
  ReleaseQueue(FSupervisor);
  CommitStep(FSupervisor);
end;

procedure TT05AFirebirdTests.FreshThroughNine;
begin
  Migrate('FreshOwner','RL_T05A_FRESH',0);
end;

procedure TT05AFirebirdTests.UpgradeEightPreservesProof;
begin
  Migrate('UpgradeOwner','RL_T05A_UPGRADE',8);
end;

procedure TT05AFirebirdTests.DefaultCopy;
begin
  FClient.ExecSQL('insert into RL_PRINT_SELECTION (LABEL_ID) values (901)');
  FJob := Enqueue(FClient,Token);
  Assert.AreEqual('1',VarToStr(Scalar(FClient,'select count(*) from RL_PRINT_STATUS(:J,0) where COPY_NO=1 and OUTCOME=''PREPARED''',[FJob])));
end;

procedure TT05AFirebirdTests.EmptySelection;
begin
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.InvalidUUID;
begin
  Stage(FClient,901);
  ExpectDatabaseError(procedure begin Enqueue(FClient,'bad'); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.SameUUID;
begin
  Stage(FClient,901);
  FJob := Enqueue(FClient,Token);
  Assert.AreEqual(FJob,Enqueue(FClient,Token));
  Assert.AreEqual(IntToStr(FJob),VarToStr(Lookup(FClient,Token)));
end;

procedure TT05AFirebirdTests.ChangedFingerprint;
begin
  Stage(FClient,901);
  FJob := Enqueue(FClient,Token);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token,0,'ORIGINAL','changed'); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.DuplicateOriginal;
begin
  Stage(FClient,901);
  FJob := Enqueue(FClient,Token);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Epoch); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.ConcurrentOriginals;
begin
  Stage(FClient,902);
  Stage(FSupervisor,901);
  Stage(FSupervisor,902);
  FJob := Enqueue(FClient,OtherEpoch);
  ExpectDatabaseError(procedure begin Enqueue(FSupervisor,Epoch); end,
    [NoWaitLockConflict,UpdateConflict,335544336]);
  CommitStep(FClient);
  FSupervisor.Rollback;
  StartWrite(FSupervisor);
  Stage(FSupervisor,901);
  Stage(FSupervisor,902);
  ExpectDatabaseError(procedure begin Enqueue(FSupervisor,Epoch); end,
    [UserException]);
  Assert.AreEqual('1',VarToStr(Scalar(FObserver,'select count(*) from PRINT_JOB_ITEM where LABEL_ID=902',[])));
end;

procedure TT05AFirebirdTests.ConcurrentMatchingToken;
begin
  FOther := Open('Operator','RL_OPERATOR');
  Stage(FClient,909);
  Stage(FClient,903);
  Stage(FOther,903);
  Stage(FOther,909);
  FJob := Enqueue(FClient,Token2);
  ExpectDatabaseError(procedure begin Enqueue(FOther,Token2); end,
    [NoWaitLockConflict,UpdateConflict,335544336]);
  CommitStep(FClient);
  FOther.Rollback;
  StartWrite(FOther);
  Stage(FOther,903);
  Stage(FOther,909);
  Assert.AreEqual(FJob,Enqueue(FOther,Token2));
  ExpectDatabaseError(procedure begin Enqueue(FOther,Token2,0,'ORIGINAL','conflict'); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.ZeroCopies;
begin
  ExpectDatabaseError(procedure begin Stage(FClient,901,0); end,
    [335544558,335544347]);
end;

procedure TT05AFirebirdTests.TooManyCopies;
begin
  ExpectDatabaseError(procedure begin Stage(FClient,901,101); end,
    [335544558,335544347]);
end;

procedure TT05AFirebirdTests.ExtraCopiesNeedConsent;
begin
  Stage(FClient,901,2);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.ConfirmedExpansion;
begin
  Stage(FClient,901,3);
  FJob := Enqueue(FClient,Token,1);
  Assert.AreEqual('3',VarToStr(Scalar(FClient,'select count(distinct COPY_NO) from RL_PRINT_STATUS(:J,0)',[FJob])));
end;

procedure TT05AFirebirdTests.MissingBitmap;
begin
  Stage(FClient,920);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.MalformedMatchingHash;
begin
  Stage(FClient,921);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.TamperedProof;
begin
  Stage(FClient,922);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.UnknownProfileBinding;
begin
  Stage(FClient,901);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token,0,'ORIGINAL','','unapproved'); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.ForeignLabelRollsBackBatch;
begin
  Stage(FClient,901);
  Stage(FClient,99999);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token); end,
    [UserException]);
  Assert.IsTrue(VarIsNull(Lookup(FClient,Token)));
end;

procedure TT05AFirebirdTests.ExplicitRollback;
begin
  Stage(FClient,901);
  FJob := Enqueue(FClient,Token);
  FClient.Rollback;
  StartWrite(FClient);
  Assert.IsTrue(VarIsNull(Lookup(FClient,Token)));
end;

procedure TT05AFirebirdTests.DisabledPrincipal;
begin
  FOther := Open('Disabled','RL_OPERATOR');
  Stage(FOther,901);
  ExpectDatabaseError(procedure begin Enqueue(FOther,Token); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.UnassignedAgent;
begin
  FOther := Open('OtherAgent','RL_AGENT');
  ExpectDatabaseError(procedure begin Beat(FOther); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.ForbiddenMutations;
begin
  ExpectDatabaseError(procedure begin FClient.ExecSQL('update PRINT_JOB set STATE_CODE=''RUNNING'''); end,
    [NoPermission]);
  ExpectDatabaseError(procedure begin FAgent.ExecSQL('delete from PRINT_ATTEMPT'); end,
    [NoPermission]);
  ExpectDatabaseError(procedure begin FSupervisor.ExecSQL('update RL_QUEUE_GATE set ON_HOLD=0'); end,
    [NoPermission]);
  ExpectDatabaseError(procedure begin FAdmin.ExecSQL('delete from RL_PRINT_DECISION'); end,
    [NoPermission]);
end;

procedure TT05AFirebirdTests.LegacyBypassDenied;
begin
  ExpectDatabaseError(procedure begin FAgent.ExecSQL('execute procedure RL_FINISH_ATTEMPT(1,7,null,''UNKNOWN'',null,null,null,null,null)'); end,
    [NoPermission]);
  ExpectDatabaseError(procedure begin FClient.ExecSQL('execute procedure RL_HOLD_QUEUE'); end,
    [NoPermission]);
  ExpectDatabaseError(procedure begin ReleaseQueue(FClient); end,
    [NoPermission]);
end;

procedure TT05AFirebirdTests.WrongGeneration;
begin
  Beat(FAgent);
  ExpectDatabaseError(procedure begin Claim(FAgent,98001,6); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.WrongEpoch;
begin
  ExpectDatabaseError(procedure begin FAgent.ExecSQL('execute procedure RL_PRINT_HEARTBEAT(7,:E)',[OtherEpoch]); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.OverlappingClaims;
begin
  FOther := Open('Agent','RL_AGENT');
  Beat(FAgent);
  FFence := Claim(FAgent,98001);
  ExpectDatabaseError(procedure begin Claim(FOther,98001); end,
    [NoWaitLockConflict,UpdateConflict,335544336]);
  Assert.AreEqual('PREPARED',Outcome(FObserver,98001));
end;

procedure TT05AFirebirdTests.CancelWins;
begin
  Beat(FAgent);
  CommitStep(FAgent);
  Cancel(FSupervisor,98000);
  ExpectDatabaseError(procedure begin Claim(FAgent,98001); end,
    [NoWaitLockConflict,UpdateConflict,335544336]);
end;

procedure TT05AFirebirdTests.ClaimWins;
begin
  Beat(FAgent);
  FFence := Claim(FAgent,98001);
  ExpectDatabaseError(procedure begin Cancel(FSupervisor,98000); end,
    [NoWaitLockConflict,UpdateConflict,335544336]);
  ExpectDatabaseError(procedure begin Arm(FAgent,98001,FFence); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.HeldArmDenied;
begin
  PrepareCopy(904);
  ClaimCopy;
  FSupervisor.ExecSQL('execute procedure RL_HOLD_QUEUE');
  CommitStep(FSupervisor);
  ExpectDatabaseError(procedure begin Arm(FAgent,FAttempt,FFence); end,
    [UserException]);
  Finish(FAgent,FAttempt,FFence,'FAILED_SAFE',Null,Null);
  CommitStep(FAgent);
  ReleaseQueue(FSupervisor);
  CommitStep(FSupervisor);
  Assert.AreEqual('FAILED_SAFE',Outcome(FObserver,FAttempt));
end;

procedure TT05AFirebirdTests.StaleFenceAndGeneration;
begin
  PrepareCopy(905);
  ClaimCopy;
  ExpectDatabaseError(procedure begin Arm(FAgent,FAttempt,Token); end,
    [UserException]);
  ExpectDatabaseError(procedure begin Finish(FAgent,FAttempt,Token,'FAILED_SAFE',Null,Null); end,
    [UserException]);
  ExpectDatabaseError(procedure begin Finish(FAgent,FAttempt,FFence,'FAILED_SAFE',Null,Null,6); end,
    [UserException]);
  ExpectDatabaseError(procedure begin Finish(FAgent,FAttempt,FFence,'SUBMITTED',Null,1); end,
    [UserException]);
  Finish(FAgent,FAttempt,FFence,'FAILED_SAFE',Null,Null);
  CommitStep(FAgent);
end;

procedure TT05AFirebirdTests.ArmOnceAndSeparatePhysical;
begin
  PrepareCopy(906,2);
  ClaimCopy;
  Assert.AreEqual(64,Integer(Length(VarToStr(ExecuteProcedure(FAgent,'RL_PRINT_READ','PROOF_HASH',
    ['P_ATTEMPT','P_GENERATION','P_EPOCH','P_FENCE'],[FAttempt,7,Epoch,FFence])))));
  FTag := Arm(FAgent,FAttempt,FFence);
  ExpectDatabaseError(procedure begin Finish(FAgent,FAttempt,FFence,'SUBMITTED',FTag,10); end,
    [UserException]);
  CommitStep(FAgent);
  ExpectDatabaseError(procedure begin Arm(FAgent,FAttempt,FFence); end,
    [UserException]);
  ExpectDatabaseError(procedure begin Finish(FAgent,FAttempt,FFence,'FAILED_SAFE',FTag,Null); end,
    [UserException]);
  ExpectDatabaseError(procedure begin Finish(FAgent,FAttempt,FFence,'SUBMITTED','wrong',10); end,
    [UserException]);
  Cancel(FSupervisor,FJob);
  CommitStep(FSupervisor);
  Finish(FAgent,FAttempt,FFence,'SUBMITTED',FTag,10);
  CommitStep(FAgent);
  Assert.AreEqual('SUBMITTED',Outcome(FObserver,FAttempt));
  Assert.AreEqual('1',VarToStr(Scalar(FObserver,'select count(*) from PRINT_ATTEMPT A join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and A.STATE_CODE=''CANCELLED''',[FJob])));
  Assert.AreEqual('0',VarToStr(Scalar(FObserver,'select count(*) from PRINT_OBSERVATION where ATTEMPT_ID=:A',[FAttempt])));
  FClient.ExecSQL('execute procedure RL_PRINT_OBSERVE(:A,''CONFIRMED_PHYSICAL'',''counted'')',[FAttempt]);
  CommitStep(FClient);
  Assert.AreEqual('SUBMITTED',Outcome(FObserver,FAttempt));
  Assert.AreEqual('1',VarToStr(Scalar(FObserver,
    'select count(*) from PRINT_OBSERVATION where ATTEMPT_ID=:A and EVENT_CODE=''CONFIRMED_PHYSICAL''',[FAttempt])));
  Assert.AreEqual(FTag,VarToStr(ExecuteProcedure(FAgent,'RL_PRINT_RECEIPT','DOCUMENT_TAG',
    ['P_ATTEMPT','P_GENERATION','P_EPOCH','P_FENCE'],[FAttempt,7,Epoch,FFence])));
end;

procedure TT05AFirebirdTests.UnknownNoReplay;
begin
  PrepareCopy(907);
  ClaimCopy;
  FTag := Arm(FAgent,FAttempt,FFence);
  CommitStep(FAgent);
  Finish(FAgent,FAttempt,FFence,'UNKNOWN',FTag,Null);
  CommitStep(FAgent);
  ExpectDatabaseError(procedure begin ReleaseQueue(FSupervisor); end,
    [UserException]);
  Resolve('NO_REPRINT');
  ExpectDatabaseError(procedure begin Finish(FAgent,FAttempt,FFence,'SUBMITTED',FTag,10); end,
    [UserException]);
  Stage(FClient,907);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token); end,
    [UserException]);
  Stage(FSupervisor,907,1,FAttempt);
  ExpectDatabaseError(procedure begin Enqueue(FSupervisor,Token,1,'REPRINT','missing'); end,
    [UserException]);
  Assert.AreEqual('UNKNOWN',Outcome(FObserver,FAttempt));
  Assert.AreEqual('NO_REPRINT',VarToStr(Scalar(FObserver,
    'select DISPOSITION from RL_PRINT_DECISION where ATTEMPT_ID=:A',[FAttempt])));
end;

procedure TT05AFirebirdTests.SupervisorReplacement;
begin
  PrepareCopy(908);
  ClaimCopy;
  Finish(FAgent,FAttempt,FFence,'UNKNOWN',Null,Null);
  CommitStep(FAgent);
  Resolve('REPLACE');
  Stage(FClient,908,1,FAttempt);
  ExpectDatabaseError(procedure begin Enqueue(FClient,Token,1,'REPRINT','waste'); end,
    [UserException]);
  Stage(FSupervisor,908,1,FAttempt);
  ExpectDatabaseError(procedure begin Enqueue(FSupervisor,Token,1,'REPRINT',' '); end,
    [UserException]);
  FJob := Enqueue(FSupervisor,Token,1,'REPRINT','waste');
  Assert.AreEqual(IntToStr(FAttempt),VarToStr(Scalar(FSupervisor,'select PRIOR_ID from RL_PRINT_STATUS(:J,0)',[FJob])));
  ExpectDatabaseError(procedure begin Enqueue(FSupervisor,Epoch,1,'REPRINT','waste'); end,
    [UserException]);
end;

procedure TT05AFirebirdTests.RestoreRotationHoldsOldWork;
begin
  Cleanup;
  FCredentials := TWindowsCredentialProvider.Create;
  FSupervisor := Open('RestoreSupervisor','RL_SUPERVISOR','RL_T05A_RESTORE');
  FAdmin := Open('RestoreAdmin','RL_ADMIN','RL_T05A_RESTORE');
  FAgent := Open('RestoreAgent','RL_AGENT','RL_T05A_RESTORE');
  FObserver := Open('RestoreOwner','','RL_T05A_RESTORE');
  FSupervisor.ExecSQL('execute procedure RL_HOLD_QUEUE');
  CommitStep(FSupervisor);
  FAdmin.ExecSQL('execute procedure RL_PRINT_ROTATE(:E,7)',[OtherEpoch]);
  CommitStep(FAdmin);
  Assert.AreEqual('1',VarToStr(Scalar(FObserver,'select ON_HOLD from RL_QUEUE_GATE where ID=1',[])));
  ExpectDatabaseError(procedure begin Beat(FAgent); end,
    [UserException]);
  ExpectDatabaseError(procedure begin FSupervisor.ExecSQL('execute procedure RL_PRINT_RELEASE(:E,8,''unchecked'')',[OtherEpoch]); end,
    [UserException]);
  FSupervisor.ExecSQL('execute procedure RL_PRINT_CANCEL(98000,:E,''historical'')',[OtherEpoch]);
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RELEASE(:E,8,''reviewed'')',[OtherEpoch]);
  CommitStep(FSupervisor);
  Assert.AreEqual('CANCELLED',Outcome(FObserver,98001));
end;

procedure TT05AFirebirdTests.ExpiredHeartbeatRequiresIsolation;
begin
  Cleanup;
  FCredentials := TWindowsCredentialProvider.Create;
  FSupervisor := Open('StaleSupervisor','RL_SUPERVISOR','RL_T05A_STALE');
  FAgent := Open('StaleAgent','RL_AGENT','RL_T05A_STALE');
  FObserver := Open('StaleOwner','','RL_T05A_STALE');
  ExpectDatabaseError(procedure begin Beat(FAgent); end,
    [UserException]);
  ExpectDatabaseError(procedure begin Finish(FAgent,98001,Token,'FAILED_SAFE',Null,Null); end,
    [UserException]);
  FSupervisor.ExecSQL('execute procedure RL_HOLD_QUEUE');
  ExpectDatabaseError(procedure begin FSupervisor.ExecSQL('execute procedure RL_PRINT_RECOVER(98001,:E,:F,7,0,''lost'')',[Epoch,Token]); end,
    [UserException]);
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RECOVER(98001,:E,:F,7,1,''isolated'')',[Epoch,Token]);
  CommitStep(FSupervisor);
  Assert.AreEqual('UNKNOWN',Outcome(FObserver,98001));
  ExpectDatabaseError(procedure begin Finish(FAgent,98001,Token,'FAILED_SAFE',Null,Null); end,
    [UserException]);
end;

end.

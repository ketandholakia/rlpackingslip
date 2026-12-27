unit RL.T06PhysicalTestTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  RL.DatabaseConnections,
  RL.FireDACConnector,
  RL.DatabaseProfileFile,
  RL.WindowsCredentials,
  RL.MigrationManifest,
  RL.SchemaCompatibility,
  RL.IssuedLabelCatalog,
  RL.PrintRequestTypes,
  RL.PrintRequestFingerprint,
  RL.PrintQueue,
  RL.PrintRequests,
  RL.PrintProofValidation,
  RL.PrintRequestJournalFile,
  RL.PhysicalTestMode,
  RL.PhysicalTestModeFile,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.PrintRecovery,
  RL.PrintAgentPorts,
  RL.PrintAgentConfig,
  RL.PrintAgentLifecycle,
  RL.PrintAgentDiagnostics,
  RL.PrintAgentRuntime,
  RL.FireDACPrintRequests,
  RL.FireDACPrintAgentQueue,
  RL.MockPrinterBackend,
  RL.AgentTestDoubles;

type
  TQueueConnector = class(TFireDACConnector)
  public
    function Connect(const Profile: TDatabaseProfile;
      const Login: TDatabaseCredential): TFDConnection;
  end;

  [TestFixture]
  TT06PhysicalTestTests = class
  private
    FDriver: TQueueConnector;
    FDriverOwner: IDatabaseConnector;
    FOwner, FOperator, FSupervisor, FAgent: TFDConnection;
    FCredentials: IDatabaseCredentialProvider;
    FDirectory, FRecordDirectory, FJournalDirectory: string;
    FClockImpl: TMockPrinterClock;
    FClock: IPrinterClock;
    FConfig: TAgentConfiguration;
    FBackendImpl: TMockPrinterBackend;
    FBackend: IPrinterBackend;
    FRuntime: TPrintAgentRuntime;
    FHostLockImpl: TFakeAgentHostLock;
    FQueueFactory: IPrintAgentQueueConnectionFactory;
    FQueueConnection: IPrintAgentQueueConnection;
    FGate: IPhysicalTestGate;
    FSessionFile: string;
    FJob, FAttempt: Int64;
    FJournalSeq: Integer;
    FCatalog: IIssuedLabelCatalog;
    FRequests: IPrintRequestRepository;
    FJournal: IPrintRequestJournal;
    FService: TPrintRequestService;
    FDiagImpl: TPrintAgentDiagnostics;
    FDiag: IPrintAgentDiagnostics;
    function Open(const Key, Role: string): TFDConnection;
    procedure ReleaseRuntime;
    procedure DumpDiagnostics;
    procedure ResetRuntime(const Gate: IPhysicalTestGate; NilBackend: Boolean = False);
    procedure WriteSession(const SessionFile: string; MaxLabels: Integer);
    procedure PrepareLedger(const SessionFile: string);
    function NewGate(const SessionFile: string): IPhysicalTestGate;
    procedure NewService(const Gate: IPhysicalTestGate);
    procedure ReleaseService;
    function BoxSpec(BoxID: Int64): TPrintSelectionSpec;
    function SubmitBox(BoxID: Int64): TPrintResult;
    procedure ExpectRefused(const ExpectedCode: string; const Work: TProc);
    function RecordPathFor(const SessionFile: string): string;
    function CurrentGeneration: Int64;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure SingleLabelFullPath;
    [Test] procedure SecondSessionAllowsThreeLabelsThenRefusesFourth;
    [Test] procedure LeftoverLabelRefusedUntilSupervisorCancel;
    [Test] procedure UnboundReservationRefusedThenBoundPrints;
    [Test] procedure UnclearResultStopsRetryAndBlocksNewSessions;
    [Test] procedure CrashAfterSendKeepsSubmittingAndBlocksRestart;
    [Test] procedure NormalAgentWithoutBackendNeverClaimsOrPrints;
    [Test] procedure NormalAgentWithoutGatePrintsOnlyQueuedWork;
    [Test] procedure ResubmissionReplaysExistingJobWithoutNewAttempt;
  end;

implementation

uses
  System.Classes, System.IniFiles, System.IOUtils, System.JSON,
  System.Variants, FireDAC.Stan.Error, FireDAC.Stan.Option, FireDAC.Stan.Param;

const
  Epoch = '10000000-0000-4000-8000-000000000001';
  Binding = 'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  TestQueue = 'SYNTHETIC';
  TestDispatchID = 900;
  TestItemID = 900;
  TestProfileID = 900;
  TestProfileRevision = 1;
  TestGeneration = 7;
  DispatchUUIDText = 'A0000000-0000-4000-8000-000000000009';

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
    Assert.AreEqual(Integer(Length(Values)), Query.Params.Count,
      'Unexpected bound parameter count.');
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
  Assert.AreEqual(Integer(Length(Names)), Integer(Length(Values)),
    'Unexpected procedure parameter count.');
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

procedure CommitStep(Connection: TFDConnection);
begin
  Connection.Commit;
  StartWrite(Connection);
end;

function Setting(const Key: string): string;
var
  Ini: TMemIniFile;
begin
  Ini := TMemIniFile.Create(ParamStr(2), TEncoding.UTF8);
  try
    Result := Ini.ReadString('T06', Key, '');
  finally
    Ini.Free;
  end;
end;

function ProfileOf(const Key: string): TDatabaseProfile;
begin
  Result := ReadDatabaseProfile(Setting(Key));
  Assert.AreEqual('127.0.0.1', Result.Host);
  Assert.IsTrue((Result.Port > 0) and (Result.Port <> 3050),
    'The disposable suite must use its private Firebird port.');
  Assert.AreEqual('RL_T06_RUNTIME', Result.DatabaseAlias);
end;

function TQueueConnector.Connect(const Profile: TDatabaseProfile;
  const Login: TDatabaseCredential): TFDConnection;
begin
  Result := OpenVerifiedTransport(Profile, Login, False);
end;

function TT06PhysicalTestTests.Open(const Key, Role: string): TFDConnection;
var
  P: TDatabaseProfile;
  Login: TDatabaseCredential;
begin
  P := ProfileOf(Key);
  Assert.AreEqual(Role, P.RoleName);
  if FDriver = nil then
  begin
    FDriver := TQueueConnector.Create(P.VendorLibraryPath);
    FDriverOwner := FDriver;
  end;
  Login := FCredentials.ReadCredential(P.CredentialKey);
  Assert.IsTrue((Login.UserName <> '') and (Login.Password <> '') and
    not SameText(Trim(Login.UserName), 'SYSDBA'));
  Result := FDriver.Connect(P, Login);
  try
    Assert.AreEqual(P.ExpectedDatabaseIdentity, UpperCase(Trim(VarToStr(
      Scalar(Result, 'select RDB$GET_CONTEXT(''SYSTEM'', ''DB_GUID'') from RDB$DATABASE', [])))));
    Assert.AreEqual(ProfileOf('Owner').ExpectedDatabaseIdentity,
      P.ExpectedDatabaseIdentity);
    if Role = '' then
      Assert.AreEqual('1', VarToStr(Scalar(Result,
        'select count(*) from MON$DATABASE where MON$OWNER = CURRENT_USER', [])));
    Assert.IsTrue(CheckSchemaCompatibility(CurrentMigrationManifest,
      ReadFireDACMigrationInventory(Result)) = scCompatible);
    StartWrite(Result);
  except
    Result.Free;
    raise;
  end;
end;

function TT06PhysicalTestTests.RecordPathFor(const SessionFile: string): string;
var
  Session: TPhysicalTestSession;
begin
  Session := LoadPhysicalTestSession(SessionFile);
  Result := TPath.Combine(FRecordDirectory, LowerCase(Session.SourceSHA256) + '.json');
end;

function TT06PhysicalTestTests.CurrentGeneration: Int64;
begin
  // Supervisor recovery rotates the designated agent's generation; every
  // queue interaction after that review must use the rotated value.
  Result := Scalar(FOwner, 'select P.GENERATION_NO from PRINT_AGENT P ' +
    'where P.ID = (select DESIGNATED_AGENT_ID from RL_QUEUE_GATE where ID = 1)', []);
end;

procedure TT06PhysicalTestTests.Setup;
var
  ID: TGUID;
begin
  FJob := 0;
  FAttempt := 0;
  FJournalSeq := 0;
  FCredentials := TWindowsCredentialProvider.Create;
  FOwner := Open('Owner', '');
  FOperator := Open('Operator', 'RL_OPERATOR');
  FSupervisor := Open('Supervisor', 'RL_SUPERVISOR');
  FAgent := Open('Agent', 'RL_AGENT');
  CreateGUID(ID);
  FDirectory := TPath.Combine(TPath.GetTempPath,
    'RLT06-' + Copy(GUIDToString(ID), 2, 36));
  TDirectory.CreateDirectory(FDirectory);
  FClockImpl := TMockPrinterClock.Create(EncodeDate(2026, 12, 25) + EncodeTime(10, 0, 0, 0));
  FClock := FClockImpl;
  FConfig := ExampleAgentConfiguration(Epoch, TestGeneration);
  FConfig.DatabaseProfile := ProfileOf('Agent');
  FConfig.PrinterProfileID := TestProfileID;
  FConfig.PrinterProfileRevision := TestProfileRevision;
  FQueueFactory := CreateFireDACPrintAgentQueueConnectionFactory(
    FConfig.DatabaseProfile, FCredentials);
  FBackendImpl := TMockPrinterBackend.Create(FClock);
  FBackendImpl.ProfileID := TestProfileID;
  FBackendImpl.ProfileRevision := TestProfileRevision;
  FBackendImpl.BackendName := 'WINDOWS';
  FBackendImpl.QueueName := TestQueue;
  FBackendImpl.Model := 'Synthetic mock printer';
  FBackendImpl.Media := 'GAP';
  FBackendImpl.ThermalMode := 'TRANSFER';
  FBackendImpl.WidthUm := 1000;
  FBackendImpl.HeightUm := 1000;
  FBackendImpl.GapUm := 0;
  FBackendImpl.DotsPerMmX := 1;
  FBackendImpl.DotsPerMmY := 1;
  FBackendImpl.Orientation := 0;
  FBackend := FBackendImpl;
end;

procedure TT06PhysicalTestTests.TearDown;
begin
  ReleaseService;
  ReleaseRuntime;
  FQueueConnection := nil;
  FGate := nil;
  FQueueFactory := nil;
  FBackend := nil;
  FBackendImpl := nil;
  FClock := nil;
  FClockImpl := nil;
  FHostLockImpl := nil;
  FConfig := Default(TAgentConfiguration);
  if TDirectory.Exists(FDirectory) then
    TDirectory.Delete(FDirectory, True);
  FreeAndNil(FAgent);
  FreeAndNil(FSupervisor);
  FreeAndNil(FOperator);
  FreeAndNil(FOwner);
  FDriver := nil;
  FDriverOwner := nil;
  FCredentials := nil;
end;

procedure TT06PhysicalTestTests.ReleaseRuntime;
begin
  if FRuntime <> nil then
  begin
    FRuntime.Stop;
    FreeAndNil(FRuntime);
  end;
  DumpDiagnostics;
  FHostLockImpl := nil;
end;

procedure TT06PhysicalTestTests.ResetRuntime(const Gate: IPhysicalTestGate;
  NilBackend: Boolean);
var
  UsedBackend: IPrinterBackend;
begin
  ReleaseRuntime;
  if NilBackend then UsedBackend := nil else UsedBackend := FBackend;
  FHostLockImpl := TFakeAgentHostLock.Create;
  FDiagImpl := TPrintAgentDiagnostics.Create(256);
  FDiag := FDiagImpl;
  if Gate = nil then
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLockImpl, FQueueFactory,
      UsedBackend, FClock, FDiag)
  else
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLockImpl, FQueueFactory,
      UsedBackend, FClock, FDiag, nil, Gate);
end;

procedure TT06PhysicalTestTests.DumpDiagnostics;
var
  Index: Integer;
  D: TAgentDiagnosticEvent;
  Builder: TStringBuilder;
begin
  if FDiagImpl = nil then Exit;
  Builder := TStringBuilder.Create;
  try
    for Index := 0 to FDiagImpl.Count - 1 do
    begin
      D := FDiagImpl.EventAt(Index);
      Builder.AppendLine(Format('%d %s %s %s %s', [D.Sequence, D.LifecycleState,
        D.Code, D.CorrelationId, D.Message]));
    end;
    if Builder.Length > 0 then
    begin
      Assert.IsFalse(FDirectory = '', 'The scenario temporary folder is missing.');
      TFile.AppendAllText(TPath.Combine(FDirectory, 'agent-diagnostics.log'),
        Builder.ToString, TEncoding.UTF8);
    end;
  finally
    Builder.Free;
  end;
  FDiagImpl := nil;
  FDiag := nil;
end;

procedure TT06PhysicalTestTests.WriteSession(const SessionFile: string;
  MaxLabels: Integer);
var
  O: TJSONObject;
  Issued: TDateTime;
begin
  // Advancing the frozen clock keeps every session's content - and therefore
  // its fixed-record identity - distinct within a scenario. The record folder
  // stores one file per session checksum, so two sessions with byte-identical
  // content would collide and be refused as an existing ledger.
  FClockImpl.AdvanceSeconds(60);
  Issued := FClockImpl.NowUtc;
  O := TJSONObject.Create;
  try
    O.AddPair('version', TJSONNumber.Create(PhysicalTestModeVersion));
    O.AddPair('databaseGuid', FConfig.DatabaseProfile.ExpectedDatabaseIdentity);
    O.AddPair('host', FConfig.HostIdentity);
    O.AddPair('queue', TestQueue);
    O.AddPair('profileId', TJSONNumber.Create(TestProfileID));
    O.AddPair('profileRevision', TJSONNumber.Create(TestProfileRevision));
    O.AddPair('bindingHash', Binding);
    O.AddPair('issuedUtc',
      FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z"', Issued));
    O.AddPair('expiresUtc',
      FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z"', Issued + 1 / 24));
    O.AddPair('maxLabels', TJSONNumber.Create(MaxLabels));
    TFile.WriteAllText(SessionFile, O.ToJSON, TEncoding.UTF8);
  finally
    O.Free;
  end;
end;

procedure TT06PhysicalTestTests.PrepareLedger(const SessionFile: string);
begin
  InitializePhysicalTestLedger(SessionFile, FClockImpl.NowUtc, FRecordDirectory);
end;

function TT06PhysicalTestTests.NewGate(const SessionFile: string): IPhysicalTestGate;
var
  Expected: TPhysicalTestExpected;
begin
  Expected := Default(TPhysicalTestExpected);
  Expected.DatabaseGuid := FConfig.DatabaseProfile.ExpectedDatabaseIdentity;
  Expected.DatabaseAlias := FConfig.DatabaseProfile.DatabaseAlias;
  Expected.Host := FConfig.HostIdentity;
  Expected.ProfileID := FConfig.PrinterProfileID;
  Expected.ProfileRevision := FConfig.PrinterProfileRevision;
  Result := TPhysicalTestGuard.Create(SessionFile, Expected, FClock,
    FRecordDirectory);
end;

procedure TT06PhysicalTestTests.NewService(const Gate: IPhysicalTestGate);
begin
  ReleaseService;
  Inc(FJournalSeq);
  FJournalDirectory := TPath.Combine(FDirectory, 'journal-' + IntToStr(FJournalSeq));
  TDirectory.CreateDirectory(FJournalDirectory);
  CreateFireDACPrintRequestRepositories(ProfileOf('Operator'), FCredentials,
    FCatalog, FRequests, nil);
  FJournal := TPrintRequestJournalFile.Create(FJournalDirectory, FRequests.Scope);
  FService := TPrintRequestService.Create(FCatalog, FRequests, FJournal,
    TStoredPrintProofValidator.Create, Epoch, Gate);
end;

procedure TT06PhysicalTestTests.ReleaseService;
begin
  if FService <> nil then FreeAndNil(FService);
  FJournal := nil;
  FRequests := nil;
  FCatalog := nil;
end;

function TT06PhysicalTestTests.BoxSpec(BoxID: Int64): TPrintSelectionSpec;
begin
  Result := Default(TPrintSelectionSpec);
  Result.Mode := psBoxes;
  SetLength(Result.Boxes, 1);
  Result.Boxes[0].ItemID := TestItemID;
  Result.Boxes[0].BoxID := BoxID;
  Result.Copies := 1;
  Result.Confirmed := False;
end;

function TT06PhysicalTestTests.SubmitBox(BoxID: Int64): TPrintResult;
var
  Prepared: TPrintResult;
begin
  Prepared := FService.Prepare(StringToGUID('{' + DispatchUUIDText + '}'),
    BoxSpec(BoxID), Binding, nil, '');
  Assert.AreEqual(Ord(poSuccess), Ord(Prepared.Outcome));
  Result := FService.SubmitPending;
end;

procedure TT06PhysicalTestTests.ExpectRefused(const ExpectedCode: string;
  const Work: TProc);
var
  Raised: Boolean;
  Code: string;
begin
  Raised := False;
  Code := '';
  try
    Work();
  except
    on E: EPhysicalTestRefused do
    begin
      Raised := True;
      Code := E.Code;
    end;
  end;
  Assert.IsTrue(Raised, 'Expected refusal ' + ExpectedCode);
  Assert.AreEqual(ExpectedCode, Code);
end;

procedure TT06PhysicalTestTests.SingleLabelFullPath;
var
  Submitted: TPrintResult;
  Status: TPhysicalTestStatus;
  Iteration: TAgentIterationResult;
begin
  // Scenario 1: one label follows the whole path with a real FireDAC agent
  // queue behind the runtime and a mock printer backend.
  FRecordDirectory := TPath.Combine(FDirectory, 'records-1');
  FSessionFile := TPath.Combine(FDirectory, 'session-1.json');
  WriteSession(FSessionFile, PhysicalTestMaxLabelsFirst);
  PrepareLedger(FSessionFile);
  FGate := NewGate(FSessionFile);
  NewService(FGate);

  // Reserve, submit and bind through the real operator service.
  Submitted := SubmitBox(900);
  Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
  FJob := Submitted.Receipt.JobID;
  Assert.IsTrue(FJob > 0);
  // The database stores exactly the fingerprint the service computed.
  Assert.AreEqual(Submitted.Receipt.Fingerprint, VarToStr(Scalar(FOwner,
    'select REQUEST_HASH from PRINT_JOB where ID=:J', [FJob])));
  FAttempt := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [FJob]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [FAttempt])));

  Status := FGate.Status;
  Assert.IsTrue(Status.LedgerReady);
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
  Assert.AreEqual('0', VarToStr(Scalar(FOwner,
    'select ON_HOLD from RL_QUEUE_GATE where ID=1', [])));

  // The agent runs against the real protected queue and prints exactly once.
  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(FAttempt, Iteration.Attempt.AttemptID);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('SUBMITTED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [FAttempt])));

  // Database, session ledger and fixed record all agree after the send.
  Status := FGate.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.AreEqual(0, Status.ReservedLabels);
  Assert.IsFalse(Status.Unresolved);
  Assert.IsTrue(TFile.Exists(RecordPathFor(FSessionFile)));

  // Exactly one mock submission reached the fake backend with the stored proof.
  Assert.AreEqual(Int64(900), FBackendImpl.SubmissionAt(0).LabelID);
  Assert.AreEqual(Int64(TestProfileID), FBackendImpl.SubmissionAt(0).ProfileID);
  Assert.AreEqual(TestProfileRevision, FBackendImpl.SubmissionAt(0).ProfileRevision);
  Assert.AreEqual(TestQueue, FBackendImpl.SubmissionAt(0).QueueName);
  Assert.AreEqual(VarToStr(Scalar(FOwner,
    'select PROOF_HASH from ISSUED_LABEL where ID=900', [])),
    FBackendImpl.SubmissionAt(0).ProofSHA256);

  // A further iteration must refuse at the gate because the single-label
  // quota is spent; the gate is checked before any queue claim.
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoTestModeRefused), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('SUBMITTED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [FAttempt])));
end;

procedure TT06PhysicalTestTests.SecondSessionAllowsThreeLabelsThenRefusesFourth;
var
  Submitted, Refused: TPrintResult;
  Status: TPhysicalTestStatus;
  Attempts: TArray<Int64>;
  Iteration: TAgentIterationResult;
  I: Integer;
begin
  // Scenario 2: the second test session allows three labels; a fourth request
  // is refused by the gate before it can reach the database.
  FRecordDirectory := TPath.Combine(FDirectory, 'records-2');
  FSessionFile := TPath.Combine(FDirectory, 'session-2.json');
  WriteSession(FSessionFile, PhysicalTestMaxLabelsSecond);
  PrepareLedger(FSessionFile);
  FGate := NewGate(FSessionFile);
  NewService(FGate);
  SetLength(Attempts, 3);
  // Three separate one-label submissions consume the second-session quota.
  for I := 0 to 2 do
  begin
    Submitted := SubmitBox(901 + I);
    Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
    Attempts[I] := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
      'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
      [Submitted.Receipt.JobID]);
    Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
      'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [Attempts[I]])));
  end;
  Status := FGate.Status;
  Assert.AreEqual(3, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);

  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  for I := 1 to 3 do
  begin
    Iteration := FRuntime.RunSingleIteration;
    Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
    Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  end;
  Assert.AreEqual(3, FBackendImpl.InvocationCount);
  Status := FGate.Status;
  Assert.AreEqual(3, Status.SentLabels);
  Assert.AreEqual(0, Status.ReservedLabels);
  Assert.IsFalse(Status.Unresolved);

  // The fourth submission is refused by the gate before any database row.
  Refused := SubmitBox(904);
  Assert.AreEqual(Ord(poProductionPrintingDisabled), Ord(Refused.Outcome));
  Assert.AreEqual('0', VarToStr(Scalar(FOwner,
    'select count(*) from PRINT_JOB_ITEM where LABEL_ID=904', [])));
  Assert.AreEqual(3, FBackendImpl.InvocationCount);
  Status := FGate.Status;
  Assert.AreEqual(3, Status.SentLabels);
  Assert.AreEqual(0, Status.ReservedLabels);
  Assert.IsFalse(Status.Unresolved);
end;

procedure TT06PhysicalTestTests.LeftoverLabelRefusedUntilSupervisorCancel;
var
  Submitted: TPrintResult;
  Status: TPhysicalTestStatus;
  AttemptOld, AttemptNew, JobOld: Int64;
  Iteration: TAgentIterationResult;
  SecondSession: string;
begin
  // Scenario 3: a PREPARED label left by an earlier session is refused before
  // the claim; after the supervisor cancels the stale job a new session works.
  FRecordDirectory := TPath.Combine(FDirectory, 'records-3');
  FSessionFile := TPath.Combine(FDirectory, 'session-3.json');
  WriteSession(FSessionFile, PhysicalTestMaxLabelsSecond);
  PrepareLedger(FSessionFile);
  FGate := NewGate(FSessionFile);
  NewService(FGate);
  Submitted := SubmitBox(905);
  Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
  JobOld := Submitted.Receipt.JobID;
  AttemptOld := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [JobOld]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptOld])));
  Status := FGate.Status;
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);

  // A new session file in the same record directory is accepted while the
  // earlier session's own record is resolved.
  SecondSession := TPath.Combine(FDirectory, 'session-3b.json');
  WriteSession(SecondSession, PhysicalTestMaxLabelsSecond);
  PrepareLedger(SecondSession);
  FGate := NewGate(SecondSession);
  NewService(FGate);
  Submitted := SubmitBox(906);
  Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
  AttemptNew := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [Submitted.Receipt.JobID]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptNew])));

  // The runtime sees the stale label first and refuses it before the claim.
  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoTestModeRefused), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(AttemptOld, Iteration.Attempt.AttemptID);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptOld])));
  Assert.IsTrue(VarIsNull(Scalar(FOwner,
    'select FENCE_TOKEN from PRINT_ATTEMPT where ID=:A', [AttemptOld])));
  Status := FGate.Status;
  Assert.AreEqual(0, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);

  // The supervisor cancels the stale job with the existing protected action.
  FSupervisor.ExecSQL('execute procedure RL_PRINT_CANCEL(:J,:E,:R)',
    [JobOld, Epoch, 'leftover stale session cleanup']);
  CommitStep(FSupervisor);
  Assert.AreEqual('CANCELLED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptOld])));

  // A fresh runtime instance (same session ledger) then prints the new label.
  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(AttemptNew, Iteration.Attempt.AttemptID);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('SUBMITTED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptNew])));
  Status := FGate.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
end;

procedure TT06PhysicalTestTests.UnboundReservationRefusedThenBoundPrints;
var
  Command: TPrintCommand;
  Reservation: TPhysicalTestReservation;
  Status: TPhysicalTestStatus;
  AttemptID, JobID: Int64;
  Fingerprint: string;
  RequestGUID: TGUID;
  Iteration: TAgentIterationResult;
begin
  // Scenario 4: the agent sees a label whose gate reservation is still
  // unbound; it refuses before the claim and prints once after the binding.
  FRecordDirectory := TPath.Combine(FDirectory, 'records-4');
  FSessionFile := TPath.Combine(FDirectory, 'session-4.json');
  WriteSession(FSessionFile, PhysicalTestMaxLabelsFirst);
  PrepareLedger(FSessionFile);
  FGate := NewGate(FSessionFile);

  // Reserve with a Delphi-computed fingerprint, then enqueue directly so the
  // label becomes visible while the reservation has no job identity yet.
  CreateGUID(RequestGUID);
  Command := Default(TPrintCommand);
  Command.UUID := RequestGUID;
  Command.Epoch := Epoch;
  Command.DispatchID := TestDispatchID;
  Command.Revision := 2;
  Command.ProfileID := TestProfileID;
  Command.ProfileRevision := TestProfileRevision;
  Command.Binding := Binding;
  Command.Purpose := 'ORIGINAL';
  Command.Confirmed := False;
  Command.Reason := '';
  SetLength(Command.Rows, 1);
  Command.Rows[0] := TPrintSelection.Original(907);
  Fingerprint := PrintRequestFingerprint(Command);
  Reservation := Default(TPhysicalTestReservation);
  Reservation.RequestUUID := UpperCase(Copy(GUIDToString(RequestGUID), 2, 36));
  Reservation.Fingerprint := Fingerprint;
  Reservation.DispatchID := TestDispatchID;
  Reservation.DispatchRevision := 2;
  Reservation.ProfileID := TestProfileID;
  Reservation.ProfileRevision := TestProfileRevision;
  Reservation.BindingHash := Binding;
  Reservation.JobID := 0;
  SetLength(Reservation.Labels, 1);
  Reservation.Labels[0].LabelID := 907;
  Reservation.Labels[0].CopyNumber := 1;
  Reservation.Labels[0].Sent := False;
  FGate.ReserveSubmission(Reservation);

  FOperator.ExecSQL('insert into RL_PRINT_SELECTION (LABEL_ID,COPIES) values (907,1)', []);
  JobID := ExecuteProcedure(FOperator, 'RL_PRINT_ENQUEUE', 'JOB_ID',
    ['P_UUID', 'P_EPOCH', 'P_DISPATCH', 'P_REV', 'P_PROFILE', 'P_VERSION',
     'P_BINDING', 'P_PURPOSE', 'P_REASON', 'P_CONFIRMED'],
    [Reservation.RequestUUID, Epoch, TestDispatchID, 2, TestProfileID,
     TestProfileRevision, Binding, 'ORIGINAL', '', 0]);
  CommitStep(FOperator);
  Assert.AreEqual(Fingerprint, VarToStr(Scalar(FOwner,
    'select REQUEST_HASH from PRINT_JOB where ID=:J', [JobID])));
  AttemptID := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [JobID]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));

  // The gate refuses the visible but unbound attempt before the claim.
  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoTestModeRefused), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));
  Status := FGate.Status;
  Assert.AreEqual(0, Status.SentLabels);
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.IsFalse(Status.Unresolved);

  // Binding the reservation to the real job lets the next session print once.
  FGate.BindSubmission(Reservation.RequestUUID, Fingerprint, JobID);
  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('SUBMITTED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));
  Status := FGate.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
end;

procedure TT06PhysicalTestTests.UnclearResultStopsRetryAndBlocksNewSessions;
var
  Submitted: TPrintResult;
  Status: TPhysicalTestStatus;
  AttemptID: Int64;
  Iteration: TAgentIterationResult;
  SecondSession, ThirdSession: string;
begin
  // Scenario 5: an unclear printer result leaves the session unresolved, the
  // agent must not retry after a restart, and new sessions are refused until
  // the supervisor reconciles and releases the queue.
  FRecordDirectory := TPath.Combine(FDirectory, 'records-5');
  FSessionFile := TPath.Combine(FDirectory, 'session-5.json');
  WriteSession(FSessionFile, PhysicalTestMaxLabelsFirst);
  PrepareLedger(FSessionFile);
  FGate := NewGate(FSessionFile);
  NewService(FGate);
  FBackendImpl.Behavior := msbUnknown;
  Submitted := SubmitBox(909);
  Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
  AttemptID := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [Submitted.Receipt.JobID]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));

  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoUnknown), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('UNKNOWN', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));
  Assert.AreEqual('1', VarToStr(Scalar(FOwner,
    'select ON_HOLD from RL_QUEUE_GATE where ID=1', [])));
  Status := FGate.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsTrue(Status.Unresolved);

  // A further iteration on the same runtime instance does not retry the send.
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);

  // A restarted agent is refused by the gate before any queue interaction.
  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(FRuntime.Start));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Status := FGate.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsTrue(Status.Unresolved);

  // A new session in the same record directory is refused while unresolved.
  SecondSession := TPath.Combine(FDirectory, 'session-5b.json');
  WriteSession(SecondSession, PhysicalTestMaxLabelsFirst);
  ExpectRefused('TEST_PRIOR_UNRESOLVED',
    procedure begin PrepareLedger(SecondSession); end);

  // The supervisor reconciles the unclear attempt and releases the queue.
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RECONCILE(:A,:E,:D,:R)',
    [AttemptID, Epoch, 'NO_REPRINT', 'supervisor inspected the unclear attempt']);
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RELEASE(:E,:G,:R)',
    [Epoch, TestGeneration, 'queue released after supervisor review']);
  CommitStep(FSupervisor);
  Assert.AreEqual('0', VarToStr(Scalar(FOwner,
    'select ON_HOLD from RL_QUEUE_GATE where ID=1', [])));
  Assert.AreEqual('UNKNOWN', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));

  // The supervisor decision never rewrites the fixed record: the unclear
  // session is still refused and a new session for the same database and
  // binding still cannot be prepared.
  Assert.IsTrue(FGate.Status.Unresolved);
  ExpectRefused('TEST_OUTCOME_UNRESOLVED',
    procedure begin FGate.CheckBeforeClaim; end);
  ThirdSession := TPath.Combine(FDirectory, 'session-5c.json');
  WriteSession(ThirdSession, PhysicalTestMaxLabelsFirst);
  ExpectRefused('TEST_PRIOR_UNRESOLVED',
    procedure begin PrepareLedger(ThirdSession); end);
end;

procedure TT06PhysicalTestTests.CrashAfterSendKeepsSubmittingAndBlocksRestart;
var
  Submitted: TPrintResult;
  Status: TPhysicalTestStatus;
  AttemptID, Stalled, ProbeID, Released: Int64;
  Fence, SecondSession: string;
  InjectorObj: TMockFailureInjector;
  Injector: IPrintFailureInjector;
  Processor: TPrintAttemptProcessor;
  Attempt: TPrintAttemptResult;
begin
  // Scenario 6: the process dies after the send but before the result is
  // saved. The attempt stays SUBMITTING, the fixed record stays unresolved,
  // and a restarted agent prints nothing further. Only the protected
  // supervisor actions may resolve the orphaned attempt; because the label
  // was already sent it is never recorded as a safe failure.
  FRecordDirectory := TPath.Combine(FDirectory, 'records-6');
  FSessionFile := TPath.Combine(FDirectory, 'session-6.json');
  WriteSession(FSessionFile, PhysicalTestMaxLabelsFirst);
  PrepareLedger(FSessionFile);
  FGate := NewGate(FSessionFile);
  NewService(FGate);
  Submitted := SubmitBox(910);
  Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
  AttemptID := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [Submitted.Receipt.JobID]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));

  // Drive the processor directly against the real queue with an injected
  // failure after the backend call but before the result is persisted.
  FQueueConnection := FQueueFactory.Open;
  FQueueConnection.PublishHeartbeat(TestGeneration);
  InjectorObj := TMockFailureInjector.Create;
  Injector := InjectorObj;
  InjectorObj.FailOnce(fpBeforeDatabaseResultPersistence, 1,
    'simulated crash before result persistence');
  Processor := TPrintAttemptProcessor.Create(FQueueConnection, FBackend, FClock,
    Injector, nil, FGate);
  try
    Attempt := Processor.ProcessNext(TestGeneration, Epoch);
  finally
    Processor.Free;
  end;
  Assert.AreEqual(Ord(paoInterruptedAfterReceipt), Ord(Attempt.Outcome));
  Assert.IsTrue(Attempt.BackendInvoked);
  Assert.AreEqual(Ord(qasSubmitting), Ord(Attempt.PersistedState));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('SUBMITTING', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));
  Status := FGate.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsTrue(Status.Unresolved);
  FQueueConnection := nil;

  // A restarted agent is refused by the persisted fixed record before any
  // queue interaction, and the queue offers no candidate while SUBMITTING.
  // NextAttempt clears its output parameter when no candidate exists, so the
  // orphaned attempt identity is kept in Stalled for the supervisor review.
  Stalled := AttemptID;
  FGate := nil;
  FGate := NewGate(FSessionFile);
  ResetRuntime(FGate);
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(FRuntime.Start));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  ExpectRefused('TEST_OUTCOME_UNRESOLVED',
    procedure begin FGate.CheckBeforeClaim; end);
  FQueueConnection := FQueueFactory.Open;
  FQueueConnection.PublishHeartbeat(TestGeneration);
  ProbeID := -1;
  Assert.IsFalse(FQueueConnection.NextAttempt(TestGeneration, ProbeID));
  Assert.AreEqual(Int64(0), ProbeID);
  FQueueConnection := nil;

  // The supervisor holds the queue and recovers the orphaned SUBMITTING
  // attempt as undecided UNKNOWN with the claim's fence token, reconciles it
  // without a reprint and releases the queue. Recovery rotates the designated
  // agent's generation, so the release and every later queue interaction use
  // the rotated value.
  Fence := Trim(VarToStr(Scalar(FOwner,
    'select FENCE_TOKEN from PRINT_ATTEMPT where ID=:A', [Stalled])));
  FSupervisor.ExecSQL('execute procedure RL_HOLD_QUEUE', []);
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RECOVER(:A,:E,:F,:G,1,:R)',
    [Stalled, Epoch, Fence, TestGeneration,
     'supervisor recovered the attempt sent before the crash']);
  CommitStep(FSupervisor);
  Released := CurrentGeneration;
  Assert.AreEqual(Int64(TestGeneration + 1), Released);
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RECONCILE(:A,:E,:D,:R)',
    [Stalled, Epoch, 'NO_REPRINT', 'supervisor inspected the sent label']);
  FSupervisor.ExecSQL('execute procedure RL_PRINT_RELEASE(:E,:G,:R)',
    [Epoch, Released, 'queue released after supervisor review']);
  CommitStep(FSupervisor);

  // The sent label stays undecided UNKNOWN, exactly one fake print happened,
  // and the queue is released again.
  Assert.AreEqual('UNKNOWN', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [Stalled])));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('0', VarToStr(Scalar(FOwner,
    'select ON_HOLD from RL_QUEUE_GATE where ID=1', [])));
  Status := FGate.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsTrue(Status.Unresolved);

  // The supervisor decision never rewrites the fixed record: the crashed
  // session is still refused and a new session for the same database and
  // binding cannot be prepared.
  ExpectRefused('TEST_OUTCOME_UNRESOLVED',
    procedure begin FGate.CheckBeforeClaim; end);
  SecondSession := TPath.Combine(FDirectory, 'session-6b.json');
  WriteSession(SecondSession, PhysicalTestMaxLabelsFirst);
  ExpectRefused('TEST_PRIOR_UNRESOLVED',
    procedure begin PrepareLedger(SecondSession); end);

  // With the recovered attempt decided the recovery list is empty again, and
  // the rotated agent generation is accepted by the protected queue.
  FQueueConnection := FQueueFactory.Open;
  FQueueConnection.PublishHeartbeat(Released);
  Assert.AreEqual('0', VarToStr(Scalar(FAgent,
    'select count(*) from RL_PRINT_RECOVERY_LIST(:G,:E,0,100)',
    [Released, Epoch])));
  FQueueConnection := nil;
end;

procedure TT06PhysicalTestTests.NormalAgentWithoutBackendNeverClaimsOrPrints;
var
  Submitted: TPrintResult;
  AttemptID: Int64;
begin
  // Scenario 7: a normal agent with no test session never claims or prints
  // without a printer backend. Starting and restarting are both refused
  // before any queue interaction, and the submitted label stays untouched.
  FConfig.Generation := CurrentGeneration;
  NewService(nil);
  Submitted := SubmitBox(912);
  Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
  AttemptID := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [Submitted.Receipt.JobID]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));

  ResetRuntime(nil, True);
  Assert.AreEqual(Ord(asoBackendUnavailable), Ord(FRuntime.Start));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(Ord(alsBackendUnavailable), Ord(FRuntime.State));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);

  // A restarted agent is refused the same way and the queue stays untouched:
  // the label is still PREPARED with no agent and no fence token.
  ResetRuntime(nil, True);
  Assert.AreEqual(Ord(asoBackendUnavailable), Ord(FRuntime.Start));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(Ord(alsBackendUnavailable), Ord(FRuntime.State));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));
  Assert.AreEqual('1', VarToStr(Scalar(FOwner,
    'select count(*) from PRINT_ATTEMPT where ID=:A ' +
    'and AGENT_ID IS NULL and FENCE_TOKEN IS NULL', [AttemptID])));
end;

procedure TT06PhysicalTestTests.NormalAgentWithoutGatePrintsOnlyQueuedWork;
var
  Submitted: TPrintResult;
  Leftover, AttemptID: Int64;
  Iteration: TAgentIterationResult;
begin
  // Scenario 8: a normal agent with no test session prints only queued work
  // once a backend exists: first the label scenario 7 left PREPARED, then its
  // own new submission, both with the rotated agent generation.
  FConfig.Generation := CurrentGeneration;
  Leftover := Scalar(FOwner,
    'select min(A.ID) from PRINT_ATTEMPT A where A.STATE_CODE=''PREPARED''', []);
  Assert.IsTrue(Leftover > 0);
  NewService(nil);
  Submitted := SubmitBox(913);
  Assert.AreEqual(Ord(poSuccess), Ord(Submitted.Outcome));
  AttemptID := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [Submitted.Receipt.JobID]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));

  ResetRuntime(nil);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  // The first iteration prints the label queued before this agent started.
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(Leftover, Iteration.Attempt.AttemptID);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual('SUBMITTED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [Leftover])));
  // The second iteration prints this scenario's own queued label.
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(AttemptID, Iteration.Attempt.AttemptID);
  Assert.AreEqual(2, FBackendImpl.InvocationCount);
  Assert.AreEqual('SUBMITTED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));
end;

procedure TT06PhysicalTestTests.ResubmissionReplaysExistingJobWithoutNewAttempt;
var
  Command: TPrintCommand;
  Reservation: TPhysicalTestReservation;
  Status: TPhysicalTestStatus;
  AttemptID, FirstJobID, ReplayJobID: Int64;
  Fingerprint: string;
  RequestGUID: TGUID;
begin
  // Correction 1: submitting the same request identity again returns the
  // existing job and creates no new attempt; the unsent reservation keeps
  // counting toward the session allowance until a supervisor-linked reprint
  // in a new test session.
  FRecordDirectory := TPath.Combine(FDirectory, 'records-9');
  FSessionFile := TPath.Combine(FDirectory, 'session-9.json');
  WriteSession(FSessionFile, PhysicalTestMaxLabelsFirst);
  PrepareLedger(FSessionFile);
  FGate := NewGate(FSessionFile);

  // Reserve one label with a Delphi-computed fingerprint and enqueue it
  // directly so the job and its single attempt exist.
  CreateGUID(RequestGUID);
  Command := Default(TPrintCommand);
  Command.UUID := RequestGUID;
  Command.Epoch := Epoch;
  Command.DispatchID := TestDispatchID;
  Command.Revision := 2;
  Command.ProfileID := TestProfileID;
  Command.ProfileRevision := TestProfileRevision;
  Command.Binding := Binding;
  Command.Purpose := 'ORIGINAL';
  Command.Confirmed := False;
  Command.Reason := '';
  SetLength(Command.Rows, 1);
  Command.Rows[0] := TPrintSelection.Original(914);
  Fingerprint := PrintRequestFingerprint(Command);
  Reservation := Default(TPhysicalTestReservation);
  Reservation.RequestUUID := UpperCase(Copy(GUIDToString(RequestGUID), 2, 36));
  Reservation.Fingerprint := Fingerprint;
  Reservation.DispatchID := TestDispatchID;
  Reservation.DispatchRevision := 2;
  Reservation.ProfileID := TestProfileID;
  Reservation.ProfileRevision := TestProfileRevision;
  Reservation.BindingHash := Binding;
  Reservation.JobID := 0;
  SetLength(Reservation.Labels, 1);
  Reservation.Labels[0].LabelID := 914;
  Reservation.Labels[0].CopyNumber := 1;
  Reservation.Labels[0].Sent := False;
  FGate.ReserveSubmission(Reservation);

  FOperator.ExecSQL('insert into RL_PRINT_SELECTION (LABEL_ID,COPIES) values (914,1)', []);
  FirstJobID := ExecuteProcedure(FOperator, 'RL_PRINT_ENQUEUE', 'JOB_ID',
    ['P_UUID', 'P_EPOCH', 'P_DISPATCH', 'P_REV', 'P_PROFILE', 'P_VERSION',
     'P_BINDING', 'P_PURPOSE', 'P_REASON', 'P_CONFIRMED'],
    [Reservation.RequestUUID, Epoch, TestDispatchID, 2, TestProfileID,
     TestProfileRevision, Binding, 'ORIGINAL', '', 0]);
  CommitStep(FOperator);
  Assert.AreEqual(Fingerprint, VarToStr(Scalar(FOwner,
    'select REQUEST_HASH from PRINT_JOB where ID=:J', [FirstJobID])));
  AttemptID := Scalar(FOwner, 'select A.ID from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J and I.COPY_NO=1',
    [FirstJobID]);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));

  // The identical resubmission returns the existing job; no new attempt row
  // and no second job for the same request identity is created.
  FOperator.ExecSQL('insert into RL_PRINT_SELECTION (LABEL_ID,COPIES) values (914,1)', []);
  ReplayJobID := ExecuteProcedure(FOperator, 'RL_PRINT_ENQUEUE', 'JOB_ID',
    ['P_UUID', 'P_EPOCH', 'P_DISPATCH', 'P_REV', 'P_PROFILE', 'P_VERSION',
     'P_BINDING', 'P_PURPOSE', 'P_REASON', 'P_CONFIRMED'],
    [Reservation.RequestUUID, Epoch, TestDispatchID, 2, TestProfileID,
     TestProfileRevision, Binding, 'ORIGINAL', '', 0]);
  CommitStep(FOperator);
  Assert.AreEqual(FirstJobID, ReplayJobID);
  Assert.AreEqual('1', VarToStr(Scalar(FOwner,
    'select count(*) from PRINT_JOB where REQUEST_UUID=:U',
    [Reservation.RequestUUID])));
  Assert.AreEqual('1', VarToStr(Scalar(FOwner,
    'select count(*) from PRINT_ATTEMPT A ' +
    'join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID where I.JOB_ID=:J',
    [FirstJobID])));

  // The unsent reservation still counts toward the session allowance; the
  // attempt stays PREPARED and no printer backend was involved.
  Status := FGate.Status;
  Assert.IsTrue(Status.LedgerReady);
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
  Assert.AreEqual('PREPARED', VarToStr(Scalar(FOwner,
    'select STATE_CODE from PRINT_ATTEMPT where ID=:A', [AttemptID])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

end.

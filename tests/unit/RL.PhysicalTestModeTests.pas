unit RL.PhysicalTestModeTests;

interface

uses
  System.SysUtils,
  System.IOUtils,
  System.JSON,
  System.Rtti,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.StdCtrls,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.PrintRecovery,
  RL.PrintAgent,
  RL.PrintAgentConfig,
  RL.PrintAgentLifecycle,
  RL.PrintAgentPorts,
  RL.PrintAgentRuntime,
  RL.PrintRequestTypes,
  RL.PrintRequests,
  RL.PrintProofValidation,
  RL.PrintQueue,
  RL.PrintCenterModels,
  RL.PrintCenterController,
  RL.PrintCenterQueue,
  RL.PrintCenterForm,
  RL.DispatchWorkflow,
  RL.PhysicalTestMode,
  RL.PhysicalTestModeFile,
  RL.PhysicalTestPrintBackend,
  RL.PrinterProfile,
  RL.PrinterPlatform,
  RL.WindowsPrinterTestFixtures,
  RL.MockPrinterBackend,
  RL.MockPrintQueue,
  RL.PrintTestFixtures,
  RL.AgentTestDoubles,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPhysicalTestModeTests = class
  private
    FDirectory: string;
    FRecordDirectory: string;
    FSessionFile: string;
    FPCGuard: IPhysicalTestGate;
    FPCCatalog: TPrintCenterTestCatalog;
    FPCRepo: TPrintCenterTestRepository;
    FPCRequests: TPrintRequestService;
    FPCWorkflow: TDispatchWorkflowService;
    FPCController: TPrintCenterController;
    FBaseUtc: TDateTime;
    FClockImpl: TMockPrinterClock;
    FClock: IPrinterClock;
    FConfig: TAgentConfiguration;
    FGeometry: TSlipGeometry;
    FProof: TBytes;
    FMaterial: TQueuedPrintMaterial;
    FQueueImpl: TMockPrintQueue;
    FQueueKeepAlive: IPrintAgentQueuePort;
    FConnectionImpl: TFakeAgentQueueConnection;
    FConnection: IPrintAgentQueueConnection;
    FFactoryImpl: TFakeAgentQueueFactory;
    FFactory: IPrintAgentQueueConnectionFactory;
    FHostLockImpl: TFakeAgentHostLock;
    FHostLock: IPrintAgentHostLock;
    FBackendImpl: TMockPrinterBackend;
    FBackend: IPrinterBackend;
    FRuntime: TPrintAgentRuntime;
    FSeq: Integer;
    function BuildSession(MaxLabels: Integer; const DatabaseGuid, Host, Queue,
      Binding: string; const IssuedUtc, ExpiresUtc: TDateTime): TJSONObject;
    function BuildSessionV2(MaxLabels: Integer; const DatabaseGuid, Host, Queue,
      Binding, ConnectionType, PrinterAddress: string;
      const IssuedUtc, ExpiresUtc: TDateTime): TJSONObject;
    procedure SaveSession(O: TJSONObject);
    procedure WriteDefaultSession(MaxLabels: Integer);
    procedure InitLedger;
    function MakeExpected: TPhysicalTestExpected;
    function NewGuard: IPhysicalTestGate;
    function FrozenProfileJSON(const Session: TPhysicalTestSession): string;
    function FixedRecordPath: string;
    procedure ResetRuntime(const Gate: IPhysicalTestGate;
      NilBackend: Boolean = False);
    procedure SeedLabels(const IDs: array of Int64;
      const Material: TQueuedPrintMaterial);
    procedure SeedReservedLabels(const Gate: IPhysicalTestGate;
      const IDs: array of Int64; const Material: TQueuedPrintMaterial;
      out AttemptIDs: TArray<Int64>);
    function TargetForAttempt(const Gate: IPhysicalTestGate;
      AttemptID: Int64): TPhysicalTestAttemptTarget;
    procedure CreatePrintCenterFixture(MaxLabels: Integer);
    procedure ExpectRefused(const ExpectedCode: string; const Work: TProc);
    procedure CheckFormNotice(const Gate: IPhysicalTestGate;
      ExpectVisible: Boolean);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ToleranceIsHalfMillimetre;
    [Test] procedure TrialDatabaseGuidRefused;
    [Test] procedure TrialDatabaseAliasRefused;
    [Test] procedure MissingSessionFileRefused;
    [Test] procedure MissingRequiredFieldRefused;
    [Test] procedure UnexpectedSessionFieldRefused;
    [Test] procedure SessionLongerThanFourHoursRefused;
    [Test] procedure InvalidBindingHashRefused;
    [Test] procedure ExpiredSessionRefusedBeforeClaim;
    [Test] procedure SessionNotYetValidRefused;
    [Test] procedure WrongDatabaseRefusedBeforeClaim;
    [Test] procedure WrongHostRefusedBeforeClaim;
    [Test] procedure WrongProfileRefusedBeforeClaim;
    [Test] procedure WrongQueueRefusedBeforeSending;
    [Test] procedure WrongBindingRefusedBeforeSending;
    [Test] procedure SessionChangedAfterLedgerRefusedBeforeClaim;
    [Test] procedure MissingLedgerRefusedBeforeClaim;
    [Test] procedure CorruptLedgerRefusedBeforeClaim;
    [Test] procedure LedgerCannotBeResetByPrepare;
    [Test] procedure LabelLimitReachedRefusesNextBeforeOpening;
    [Test] procedure AcceptedSendIncrementsLedgerAndClearsUnresolved;
    [Test] procedure SecondTestAllowsThreeLabelsThenRefusesFourth;
    [Test] procedure RestartAfterLimitRefusedBeforeOpening;
    [Test] procedure RestartHonorsPersistedCountBeforeLimit;
    [Test] procedure UnclearResultLeavesUnresolvedAndNoRetry;
    [Test] procedure NormalRuntimeWithoutGateProcessesLabels;
    [Test] procedure NormalRuntimeNilBackendStillUnavailable;
    [Test] procedure NormalPrintCenterHasNoTestNotice;
    [Test] procedure TestModePrintCenterShowsTestNotice;
    [Test] procedure SubmissionCheckRefusesOverRemainingAndBinding;
    [Test] procedure CopiedSessionFileRefused;
    [Test] procedure DeletedFixedRecordRefused;
    [Test] procedure DamagedFixedRecordRefused;
    [Test] procedure UnresolvedEarlierSessionBlocksNewSession;
    [Test] procedure AcceptedEarlierSessionAllowsNewSession;
    [Test] procedure SecondRequestOverLimitRefusedBeforeFirstSent;
    [Test] procedure UnclearSubmissionKeepsReservation;
    [Test] procedure CheckPendingReceiptBindsReservation;
    [Test] procedure ReplacementSubmissionReservesLabels;
    [Test] procedure LeftoverLabelFromEarlierSessionRefusedAndLeftPrepared;
    [Test] procedure LedgerWriteFailureBeforeSendingRecordsUnknownAndNoRetry;
    [Test] procedure ConfirmAcceptedFailureKeepsCommittedQueueResult;
    [Test] procedure ConfirmUnknownFailureKeepsCommittedQueueResult;
    [Test] procedure NetworkSessionLoaderAcceptsTwelveFieldV2;
    [Test] procedure NetworkSessionLoaderRefusesElevenFieldV2;
    [Test] procedure NetworkSessionHostnameAddressRefused;
    [Test] procedure NetworkSessionLeadingZeroAddressRefused;
    [Test] procedure V2UsbSessionWithAddressRefused;
    [Test] procedure V2UnknownConnectionTypeRefused;
    [Test] procedure V1SessionWithApprovalFieldsRefused;
    [Test] procedure V1SessionNeverApprovesNetwork;
    [Test] procedure V2UsbSessionApprovalStaysUsb;
    [Test] procedure V2NetworkSessionApprovalCarriesAddress;
    [Test] procedure ProviderResolvesBackendFromFrozenProfile;
    [Test] procedure ProviderRefusesProfileOutsideSession;
    [Test] procedure ResubmissionReusesReservationAndJob;
  end;

implementation

type
  TPhysicalTestFileBlockBarrier = class(TInterfacedObject, IPrintSynchronizationBarrier)
  private
    FName: string;
    FBlockPath: string;
    FTriggered: Boolean;
  public
    constructor Create(const Name, BlockPath: string);
    procedure Wait(const Name: string);
    property Triggered: Boolean read FTriggered;
  end;

constructor TPhysicalTestFileBlockBarrier.Create(const Name, BlockPath: string);
begin
  inherited Create;
  FName := Name;
  FBlockPath := BlockPath;
  FTriggered := False;
end;

procedure TPhysicalTestFileBlockBarrier.Wait(const Name: string);
begin
  if (not FTriggered) and (Name = FName) then
  begin
    FTriggered := True;
    TDirectory.CreateDirectory(FBlockPath);
  end;
end;

procedure TPhysicalTestModeTests.Setup;
var
  ID: TGUID;
begin
  CreateGUID(ID);
  FDirectory := TPath.Combine(TPath.GetTempPath,
    'RLPhysicalTest-' + Copy(GUIDToString(ID), 2, 36));
  TDirectory.CreateDirectory(FDirectory);
  FRecordDirectory := TPath.Combine(FDirectory, 'records');
  FSessionFile := TPath.Combine(FDirectory, 'test-session.json');
  FPCGuard := nil;
  FPCCatalog := nil;
  FPCRepo := nil;
  FPCRequests := nil;
  FPCWorkflow := nil;
  FPCController := nil;
  FBaseUtc := EncodeDate(2026, 12, 25) + EncodeTime(10, 0, 0, 0);
  FClockImpl := TMockPrinterClock.Create(FBaseUtc);
  FClock := FClockImpl;
  FConfig := ExampleAgentConfiguration('10000000-0000-4000-8000-000000000001', 7);
  FGeometry := MakeGeometry;
  FProof := MakeProof(FGeometry);
  FMaterial := MakeMaterial(FGeometry, FProof);
  FQueueImpl := TMockPrintQueue.Create(FConfig.DatabaseProfile.RestoreEpoch,
    FConfig.Generation);
  FQueueKeepAlive := FQueueImpl;
  FBackendImpl := TMockPrinterBackend.Create(FClock);
  FBackend := FBackendImpl;
  FSeq := 0;
end;

procedure TPhysicalTestModeTests.TearDown;
begin
  if FPCController <> nil then FreeAndNil(FPCController);
  if FPCRequests <> nil then FreeAndNil(FPCRequests);
  if FPCWorkflow <> nil then FreeAndNil(FPCWorkflow);
  FPCRepo := nil;
  FPCCatalog := nil;
  FPCGuard := nil;
  if FRuntime <> nil then
  begin
    FRuntime.Stop;
    FreeAndNil(FRuntime);
  end;
  FBackend := nil;
  FClock := nil;
  FFactory := nil;
  FConnection := nil;
  FHostLock := nil;
  FFactoryImpl := nil;
  FConnectionImpl := nil;
  FHostLockImpl := nil;
  FBackendImpl := nil;
  FClockImpl := nil;
  FQueueKeepAlive := nil;
  FQueueImpl := nil;
  if TDirectory.Exists(FDirectory) then
    TDirectory.Delete(FDirectory, True);
end;

function TPhysicalTestModeTests.BuildSession(MaxLabels: Integer;
  const DatabaseGuid, Host, Queue, Binding: string; const IssuedUtc,
  ExpiresUtc: TDateTime): TJSONObject;
begin
  Result := TJSONObject.Create;
  Result.AddPair('version', TJSONNumber.Create(PhysicalTestModeVersion));
  Result.AddPair('databaseGuid', DatabaseGuid);
  Result.AddPair('host', Host);
  Result.AddPair('queue', Queue);
  Result.AddPair('profileId', TJSONNumber.Create(1));
  Result.AddPair('profileRevision', TJSONNumber.Create(1));
  Result.AddPair('bindingHash', Binding);
  Result.AddPair('issuedUtc',
    FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z', IssuedUtc));
  Result.AddPair('expiresUtc',
    FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z', ExpiresUtc));
  Result.AddPair('maxLabels', TJSONNumber.Create(MaxLabels));
end;

function TPhysicalTestModeTests.BuildSessionV2(MaxLabels: Integer;
  const DatabaseGuid, Host, Queue, Binding, ConnectionType,
  PrinterAddress: string; const IssuedUtc, ExpiresUtc: TDateTime): TJSONObject;
begin
  Result := BuildSession(MaxLabels, DatabaseGuid, Host, Queue, Binding,
    IssuedUtc, ExpiresUtc);
  Result.RemovePair('version').Free;
  Result.AddPair('version', TJSONNumber.Create(PhysicalTestModeVersionNetwork));
  Result.AddPair('connectionType', ConnectionType);
  Result.AddPair('printerAddress', PrinterAddress);
end;

procedure TPhysicalTestModeTests.SaveSession(O: TJSONObject);
begin
  TFile.WriteAllText(FSessionFile, O.ToJSON, TEncoding.UTF8);
end;

procedure TPhysicalTestModeTests.WriteDefaultSession(MaxLabels: Integer);
var
  O: TJSONObject;
  Issued: TDateTime;
begin
  Issued := FClockImpl.NowUtc;
  O := BuildSession(MaxLabels, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64), Issued,
    Issued + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
end;

procedure TPhysicalTestModeTests.InitLedger;
begin
  InitializePhysicalTestLedger(FSessionFile, FClockImpl.NowUtc, FRecordDirectory);
end;

function TPhysicalTestModeTests.MakeExpected: TPhysicalTestExpected;
begin
  Result := Default(TPhysicalTestExpected);
  Result.DatabaseGuid := FConfig.DatabaseProfile.ExpectedDatabaseIdentity;
  Result.DatabaseAlias := FConfig.DatabaseProfile.DatabaseAlias;
  Result.Host := FConfig.HostIdentity;
  Result.ProfileID := FConfig.PrinterProfileID;
  Result.ProfileRevision := FConfig.PrinterProfileRevision;
end;

function TPhysicalTestModeTests.NewGuard: IPhysicalTestGate;
begin
  Result := TPhysicalTestGuard.Create(FSessionFile, MakeExpected, FClock,
    FRecordDirectory);
end;

function TPhysicalTestModeTests.FixedRecordPath: string;
var
  Session: TPhysicalTestSession;
begin
  Session := LoadPhysicalTestSession(FSessionFile);
  Result := TPath.Combine(FRecordDirectory,
    LowerCase(Session.SourceSHA256) + '.json');
end;

procedure TPhysicalTestModeTests.ResetRuntime(const Gate: IPhysicalTestGate;
  NilBackend: Boolean);
var
  UsedBackend: IPrinterBackend;
begin
  if FRuntime <> nil then
  begin
    FRuntime.Stop;
    FreeAndNil(FRuntime);
  end;
  FFactory := nil;
  FConnection := nil;
  FHostLock := nil;
  FFactoryImpl := nil;
  FConnectionImpl := nil;
  FHostLockImpl := nil;
  FConnectionImpl := TFakeAgentQueueConnection.Create(FQueueImpl);
  FConnection := FConnectionImpl;
  FFactoryImpl := TFakeAgentQueueFactory.Create;
  FFactoryImpl.Connection := FConnection;
  FFactory := FFactoryImpl;
  FHostLockImpl := TFakeAgentHostLock.Create;
  FHostLock := FHostLockImpl;
  if NilBackend then UsedBackend := nil else UsedBackend := FBackend;
  if Gate = nil then
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory,
      UsedBackend, FClock)
  else
    FRuntime := TPrintAgentRuntime.Create(FConfig, FHostLock, FFactory,
      UsedBackend, FClock, nil, nil, Gate);
end;

procedure TPhysicalTestModeTests.SeedLabels(const IDs: array of Int64;
  const Material: TQueuedPrintMaterial);
var
  I: Integer;
  Fixture: TBatchFixture;
  Request: TQueueEnqueueRequest;
  UUID: string;
begin
  Fixture := Default(TBatchFixture);
  Inc(FSeq);
  Fixture.DispatchID := 900 + FSeq;
  SetLength(Fixture.Labels, Length(IDs));
  SetLength(Fixture.Copies, Length(IDs));
  for I := 0 to High(IDs) do
  begin
    Fixture.Labels[I] := IDs[I];
    Fixture.Copies[I] := 1;
  end;
  UUID := Format('10000000-0000-4000-8000-%.12d', [FSeq]);
  Request := MakeEnqueueRequest(UUID, 'fingerprint-' + IntToStr(FSeq),
    Fixture, Material);
  FQueueImpl.Enqueue(Request);
end;

procedure TPhysicalTestModeTests.SeedReservedLabels(const Gate: IPhysicalTestGate;
  const IDs: array of Int64; const Material: TQueuedPrintMaterial;
  out AttemptIDs: TArray<Int64>);
var
  Fixture: TBatchFixture;
  Request: TQueueEnqueueRequest;
  Reservation: TPhysicalTestReservation;
  Session: TPhysicalTestSession;
  Receipt: TQueueEnqueueReceipt;
  UUID: string;
  I: Integer;
begin
  Fixture := Default(TBatchFixture);
  Inc(FSeq);
  Fixture.DispatchID := 900 + FSeq;
  SetLength(Fixture.Labels, Length(IDs));
  SetLength(Fixture.Copies, Length(IDs));
  for I := 0 to High(IDs) do
  begin
    Fixture.Labels[I] := IDs[I];
    Fixture.Copies[I] := 1;
  end;
  UUID := Format('10000000-0000-4000-8000-%.12d', [FSeq]);
  Request := MakeEnqueueRequest(UUID, SHA256UTF8('reserve-' + IntToStr(FSeq)),
    Fixture, Material);
  Session := Gate.SessionSnapshot;
  Reservation := Default(TPhysicalTestReservation);
  Reservation.RequestUUID := UUID;
  Reservation.Fingerprint := Request.Fingerprint;
  Reservation.DispatchID := Fixture.DispatchID;
  Reservation.DispatchRevision := 1;
  Reservation.ProfileID := Session.ProfileID;
  Reservation.ProfileRevision := Session.ProfileRevision;
  Reservation.BindingHash := Session.BindingHash;
  Reservation.JobID := 0;
  SetLength(Reservation.Labels, Length(IDs));
  for I := 0 to High(IDs) do
  begin
    Reservation.Labels[I].LabelID := IDs[I];
    Reservation.Labels[I].CopyNumber := 1;
    Reservation.Labels[I].Sent := False;
  end;
  Gate.ReserveSubmission(Reservation);
  Receipt := FQueueImpl.Enqueue(Request);
  Gate.BindSubmission(Reservation.RequestUUID, Reservation.Fingerprint,
    Receipt.JobID);
  AttemptIDs := Receipt.AttemptIDs;
end;

function TPhysicalTestModeTests.TargetForAttempt(const Gate: IPhysicalTestGate;
  AttemptID: Int64): TPhysicalTestAttemptTarget;
var
  Identity: TQueueAttemptIdentity;
begin
  Identity := FQueueImpl.InspectAttempt(AttemptID);
  Result := Default(TPhysicalTestAttemptTarget);
  Result.AttemptID := Identity.AttemptID;
  Result.JobID := Identity.JobID;
  Result.LabelID := Identity.LabelID;
  Result.DispatchID := Identity.DispatchID;
  Result.DispatchRevision := Identity.DispatchRevision;
  Result.CopyNumber := Identity.CopyNumber;
  Result.ProfileID := Identity.ProfileID;
  Result.ProfileRevision := Identity.ProfileRevision;
  Result.QueueName := Identity.QueueName;
  Result.BindingHash := Gate.SessionSnapshot.BindingHash;
end;

procedure TPhysicalTestModeTests.CreatePrintCenterFixture(MaxLabels: Integer);
var
  O: TJSONObject;
  Expected: TPhysicalTestExpected;
begin
  O := BuildSession(MaxLabels, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    'RL1', 'TSC-TTP-384MT', StringOfChar('a', 64), FClockImpl.NowUtc,
    FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  Expected := Default(TPhysicalTestExpected);
  Expected.DatabaseGuid := FConfig.DatabaseProfile.ExpectedDatabaseIdentity;
  Expected.DatabaseAlias := FConfig.DatabaseProfile.DatabaseAlias;
  Expected.Host := 'RL1';
  Expected.ProfileID := 1;
  Expected.ProfileRevision := 1;
  FPCGuard := TPhysicalTestGuard.Create(FSessionFile, Expected, FClock,
    FRecordDirectory);
  InitializePhysicalTestLedger(FSessionFile, FClockImpl.NowUtc, FRecordDirectory);
  FPCCatalog := TPrintCenterTestCatalog.Create;
  FPCRepo := TPrintCenterTestRepository.Create;
  FPCRepo.Supervisor := True;
  FPCRequests := TPrintRequestService.Create(FPCCatalog, FPCRepo, FPCRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001',
    FPCGuard);
  FPCWorkflow := TDispatchWorkflowService.Create(
    TPrintCenterTestWorkflowStore.Create, nil);
  FPCController := TPrintCenterController.Create(FPCWorkflow, FPCCatalog,
    FPCRequests, MakeCenterAuth('RL_SUPERVISOR'),
    PhysicalTestPrintCenterPolicy(True), nil, FPCGuard);
  FPCController.SetApprovedBinding(MakeCenterBinding);
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FPCController.LoadDispatch(MakeCenterDispatchUUID)));
end;

procedure TPhysicalTestModeTests.ExpectRefused(const ExpectedCode: string;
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

procedure TPhysicalTestModeTests.CheckFormNotice(const Gate: IPhysicalTestGate;
  ExpectVisible: Boolean);
var
  Catalog: TPrintCenterTestCatalog;
  Repo: TPrintCenterTestRepository;
  Requests: TPrintRequestService;
  Store: TPrintCenterTestWorkflowStore;
  Workflow: TDispatchWorkflowService;
  Controller: TPrintCenterController;
  QueueReader: IPrintCenterQueueReader;
  QueueController: TPrintCenterQueueController;
  Form: TPrintCenterForm;
  Policy: TPrintCenterProductionPolicy;
  NoticeLabel: TLabel;
  NoticePanel: TPanel;
  Rtti: TRttiContext;
begin
  Catalog := TPrintCenterTestCatalog.Create;
  Repo := TPrintCenterTestRepository.Create;
  Requests := TPrintRequestService.Create(Catalog, Repo, Repo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  Store := TPrintCenterTestWorkflowStore.Create;
  Workflow := TDispatchWorkflowService.Create(Store, nil);
  if Gate <> nil then
    Policy := PhysicalTestPrintCenterPolicy(True)
  else
    Policy := DefaultPrintCenterProductionPolicy;
  Controller := TPrintCenterController.Create(Workflow, Catalog, Requests,
    MakeCenterAuth('RL_SUPERVISOR'), Policy, nil, Gate);
  QueueReader := TPrintCenterProtectedQueueReader.Create(
    TPrintCenterTestQueueRepository.Create);
  QueueController := TPrintCenterQueueController.Create(Requests, QueueReader,
    MakeCenterAuth('RL_SUPERVISOR'));
  Form := TPrintCenterForm.Create(nil);
  try
    Form.Configure(Controller, QueueController);
    Assert.AreEqual(ExpectVisible, Controller.TestModeActive);
    if ExpectVisible then
      Assert.AreEqual('TEST PRINTING', Controller.TestModeNotice)
    else
      Assert.AreEqual('', Controller.TestModeNotice);
    NoticePanel := TPanel(Rtti.GetType(TPrintCenterForm).GetField('TestModePanel').GetValue(Form).AsObject);
    NoticeLabel := TLabel(Rtti.GetType(TPrintCenterForm).GetField('TestModeLabel').GetValue(Form).AsObject);
    Assert.AreEqual(ExpectVisible, NoticePanel.Visible);
    if ExpectVisible then
      Assert.IsTrue(Pos('TEST PRINTING', NoticeLabel.Caption) > 0)
    else
      Assert.AreEqual('', NoticeLabel.Caption);
  finally
    Form.Free;
    Requests.Free;
    Workflow.Free;
  end;
end;

procedure TPhysicalTestModeTests.ToleranceIsHalfMillimetre;
begin
  Assert.IsTrue(Abs(PhysicalTestToleranceMm - 0.5) < 0.000001);
  Assert.AreEqual(1, PhysicalTestMaxLabelsFirst);
  Assert.AreEqual(3, PhysicalTestMaxLabelsSecond);
  Assert.IsFalse(DefaultPrintCenterProductionPolicy.SubmissionQualified);
  Assert.IsTrue(PhysicalTestPrintCenterPolicy(True).SubmissionQualified);
  Assert.IsFalse(PhysicalTestPrintCenterPolicy(False).SubmissionQualified);
end;

procedure TPhysicalTestModeTests.TrialDatabaseGuidRefused;
var
  O: TJSONObject;
begin
  O := BuildSession(1, TrialDatabaseIdentity, FConfig.HostIdentity, 'MOCK',
    StringOfChar('b', 64), FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_TRIAL_DATABASE',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.TrialDatabaseAliasRefused;
var
  Expected: TPhysicalTestExpected;
begin
  WriteDefaultSession(1);
  Expected := MakeExpected;
  Expected.DatabaseAlias := TrialDatabaseAlias;
  ExpectRefused('TEST_TRIAL_DATABASE',
    procedure begin TPhysicalTestGuard.Create(FSessionFile, Expected, FClock); end);
end;

procedure TPhysicalTestModeTests.MissingSessionFileRefused;
begin
  ExpectRefused('TEST_SESSION_MISSING',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.MissingRequiredFieldRefused;
var
  O: TJSONObject;
begin
  O := BuildSession(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    O.RemovePair('queue').Free;
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.UnexpectedSessionFieldRefused;
var
  O: TJSONObject;
begin
  O := BuildSession(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    O.AddPair('extra', 'unexpected');
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.SessionLongerThanFourHoursRefused;
var
  O: TJSONObject;
begin
  O := BuildSession(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64), FClockImpl.NowUtc,
    FClockImpl.NowUtc + (4 * 60 * 60 + 1) / 86400);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_EXPIRY_TOO_LONG',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.InvalidBindingHashRefused;
var
  O: TJSONObject;
begin
  O := BuildSession(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', 'not-a-binding-hash', FClockImpl.NowUtc,
    FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.ExpiredSessionRefusedBeforeClaim;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  FClockImpl.AdvanceSeconds(3601);
  Guard := NewGuard;
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPhysicalTestModeTests.SessionNotYetValidRefused;
var
  O: TJSONObject;
  Guard: IPhysicalTestGate;
begin
  O := BuildSession(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    FClockImpl.NowUtc + 60 / 86400, FClockImpl.NowUtc + 3600 / 86400);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  Guard := NewGuard;
  ExpectRefused('TEST_SESSION_NOT_YET_VALID',
    procedure begin Guard.CheckSession; end);
end;

procedure TPhysicalTestModeTests.WrongDatabaseRefusedBeforeClaim;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  FConfig.DatabaseProfile.ExpectedDatabaseIdentity :=
    '{10000000-0000-4000-8000-0000000000BB}';
  Guard := NewGuard;
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
end;

procedure TPhysicalTestModeTests.WrongHostRefusedBeforeClaim;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  FConfig.HostIdentity := 'other-print-host';
  Guard := NewGuard;
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
end;

procedure TPhysicalTestModeTests.WrongProfileRefusedBeforeClaim;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  FConfig.PrinterProfileID := 2;
  Guard := NewGuard;
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
end;

procedure TPhysicalTestModeTests.WrongQueueRefusedBeforeSending;
var
  Guard: IPhysicalTestGate;
  WrongMaterial: TQueuedPrintMaterial;
  Iteration: TAgentIterationResult;
  AttemptID: Int64;
  Attempts: TArray<Int64>;
  Status: TPhysicalTestStatus;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  WrongMaterial := FMaterial;
  WrongMaterial.QueueName := 'OTHER-QUEUE';
  SeedReservedLabels(Guard, [9001], WrongMaterial, Attempts);
  AttemptID := Attempts[0];
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoTestModeRefused), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FBackendImpl.DashboardCapabilityQueries);
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(AttemptID)));
  Status := Guard.Status;
  Assert.AreEqual(0, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
end;

procedure TPhysicalTestModeTests.WrongBindingRefusedBeforeSending;
var
  O: TJSONObject;
  Guard: IPhysicalTestGate;
  Iteration: TAgentIterationResult;
  AttemptID: Int64;
  Attempts: TArray<Int64>;
  Status: TPhysicalTestStatus;
begin
  O := BuildSession(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('a', 64),
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, Attempts);
  AttemptID := Attempts[0];
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoTestModeRefused), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(Ord(qasFailedSafe), Ord(FQueueImpl.AttemptState(AttemptID)));
  Status := Guard.Status;
  Assert.AreEqual(0, Status.SentLabels);
end;

procedure TPhysicalTestModeTests.SessionChangedAfterLedgerRefusedBeforeClaim;
var
  O: TJSONObject;
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  O := BuildSession(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'CHANGED-QUEUE', StringOfChar('b', 64),
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  Guard := NewGuard;
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
end;

procedure TPhysicalTestModeTests.MissingLedgerRefusedBeforeClaim;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  TFile.Delete(FSessionFile + '.ledger.json');
  Guard := NewGuard;
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
end;

procedure TPhysicalTestModeTests.CorruptLedgerRefusedBeforeClaim;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  TFile.WriteAllText(FSessionFile + '.ledger.json', 'not-json', TEncoding.UTF8);
  Guard := NewGuard;
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
end;

procedure TPhysicalTestModeTests.LedgerCannotBeResetByPrepare;
begin
  WriteDefaultSession(1);
  InitLedger;
  ExpectRefused('TEST_LEDGER_EXISTS',
    procedure begin InitializePhysicalTestLedger(FSessionFile, FClockImpl.NowUtc, FRecordDirectory); end);
end;

procedure TPhysicalTestModeTests.LabelLimitReachedRefusesNextBeforeOpening;
var
  Guard: IPhysicalTestGate;
  First, Second: TAgentIterationResult;
  Attempts, ReservedAttempts: TArray<Int64>;
  Status: TPhysicalTestStatus;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, ReservedAttempts);
  SeedLabels([9002], FMaterial);
  Attempts := FQueueImpl.AttemptIDs;
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  First := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioProcessed), Ord(First.Outcome));
  Assert.AreEqual(Ord(paoSubmitted), Ord(First.Attempt.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Status := Guard.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
  Second := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Second.Outcome));
  Assert.AreEqual(Ord(paoTestModeRefused), Ord(Second.Attempt.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FConnectionImpl.NextAttemptCount);
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Attempts[1])));
  Assert.AreEqual(Ord(alsRecoveryRequired), Ord(FRuntime.State));
end;

procedure TPhysicalTestModeTests.AcceptedSendIncrementsLedgerAndClearsUnresolved;
var
  Guard: IPhysicalTestGate;
  Status: TPhysicalTestStatus;
  Attempts: TArray<Int64>;
  Target: TPhysicalTestAttemptTarget;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, Attempts);
  Target := TargetForAttempt(Guard, Attempts[0]);
  Guard.BeginSend(Target);
  Status := Guard.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.AreEqual(0, Status.ReservedLabels);
  Assert.IsTrue(Status.Unresolved);
  Guard.ConfirmAccepted(Target.AttemptID);
  Status := Guard.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
  ExpectRefused('TEST_LABEL_LIMIT_REACHED',
    procedure begin Guard.BeginSend(Target); end);
end;

procedure TPhysicalTestModeTests.SecondTestAllowsThreeLabelsThenRefusesFourth;
var
  Guard: IPhysicalTestGate;
  Iteration: TAgentIterationResult;
  Attempts, ReservedAttempts: TArray<Int64>;
  I: Integer;
  Status: TPhysicalTestStatus;
begin
  WriteDefaultSession(3);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001, 9002, 9003], FMaterial, ReservedAttempts);
  SeedLabels([9004], FMaterial);
  Attempts := FQueueImpl.AttemptIDs;
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  for I := 1 to 3 do
  begin
    Iteration := FRuntime.RunSingleIteration;
    Assert.AreEqual(Ord(aioProcessed), Ord(Iteration.Outcome));
    Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  end;
  Status := Guard.Status;
  Assert.AreEqual(3, Status.SentLabels);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(3, FBackendImpl.InvocationCount);
  Assert.AreEqual(3, FConnectionImpl.NextAttemptCount);
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Attempts[3])));
end;

procedure TPhysicalTestModeTests.RestartAfterLimitRefusedBeforeOpening;
var
  Guard: IPhysicalTestGate;
  Iteration: TAgentIterationResult;
  Outcome: TAgentStartOutcome;
  ReservedAttempts: TArray<Int64>;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, ReservedAttempts);
  SeedLabels([9002], FMaterial);
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(0, FConnectionImpl.NextAttemptCount);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
end;

procedure TPhysicalTestModeTests.RestartHonorsPersistedCountBeforeLimit;
var
  Guard: IPhysicalTestGate;
  Iteration: TAgentIterationResult;
  ReservedAttempts: TArray<Int64>;
begin
  WriteDefaultSession(3);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001, 9002, 9003], FMaterial, ReservedAttempts);
  SeedLabels([9004], FMaterial);
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(3, FBackendImpl.InvocationCount);
  Assert.AreEqual(2, FConnectionImpl.NextAttemptCount);
  Assert.AreEqual(3, Guard.Status.SentLabels);
end;

procedure TPhysicalTestModeTests.UnclearResultLeavesUnresolvedAndNoRetry;
var
  Guard: IPhysicalTestGate;
  Iteration: TAgentIterationResult;
  Attempts: TArray<Int64>;
  Status: TPhysicalTestStatus;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(3);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001, 9002], FMaterial, Attempts);
  FBackendImpl.Behavior := msbUnknown;
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoUnknown), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Attempts[0])));
  Status := Guard.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsTrue(Status.Unresolved);
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioRecoveryRequired), Ord(Iteration.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Attempts[1])));
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Status := Guard.Status;
  Assert.AreEqual(1, Status.SentLabels);
  Assert.IsTrue(Status.Unresolved);
end;

procedure TPhysicalTestModeTests.NormalRuntimeWithoutGateProcessesLabels;
var
  Iteration: TAgentIterationResult;
begin
  SeedLabels([9001, 9002], FMaterial);
  ResetRuntime(nil);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(paoSubmitted), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(2, FBackendImpl.InvocationCount);
  Assert.AreEqual(2, FConnectionImpl.NextAttemptCount);
end;

procedure TPhysicalTestModeTests.NormalRuntimeNilBackendStillUnavailable;
var
  Outcome: TAgentStartOutcome;
begin
  ResetRuntime(nil, True);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoBackendUnavailable), Ord(Outcome));
  Assert.AreEqual(0, FHostLockImpl.AcquireCount);
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
  Assert.AreEqual(Ord(alsBackendUnavailable), Ord(FRuntime.State));
end;

procedure TPhysicalTestModeTests.NormalPrintCenterHasNoTestNotice;
begin
  CheckFormNotice(nil, False);
end;

procedure TPhysicalTestModeTests.TestModePrintCenterShowsTestNotice;
var
  Guard: IPhysicalTestGate;
begin
  WriteDefaultSession(1);
  Guard := NewGuard;
  CheckFormNotice(Guard, True);
end;

procedure TPhysicalTestModeTests.SubmissionCheckRefusesOverRemainingAndBinding;
var
  Guard: IPhysicalTestGate;
  Binding: string;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  Binding := StringOfChar('b', 64);
  Guard.CheckSubmission('MOCK', FConfig.HostIdentity, 1, 1, Binding, 1);
  ExpectRefused('TEST_LABEL_LIMIT_REACHED',
    procedure begin Guard.CheckSubmission('MOCK', FConfig.HostIdentity, 1, 1, Binding, 2); end);
  ExpectRefused('TEST_QUEUE_MISMATCH',
    procedure begin Guard.CheckSubmission('OTHER', FConfig.HostIdentity, 1, 1, Binding, 1); end);
  ExpectRefused('TEST_BINDING_MISMATCH',
    procedure begin Guard.CheckSubmission('MOCK', FConfig.HostIdentity, 1, 1, StringOfChar('a', 64), 1); end);
end;

procedure TPhysicalTestModeTests.CopiedSessionFileRefused;
var
  CopyDirectory, CopyFile: string;
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  CopyDirectory := TPath.Combine(FDirectory, 'copy');
  TDirectory.CreateDirectory(CopyDirectory);
  CopyFile := TPath.Combine(CopyDirectory, 'renamed-session.json');
  TFile.Copy(FSessionFile, CopyFile);
  ExpectRefused('TEST_LEDGER_EXISTS',
    procedure begin InitializePhysicalTestLedger(CopyFile, FClockImpl.NowUtc,
      FRecordDirectory); end);
  Guard := TPhysicalTestGuard.Create(CopyFile, MakeExpected, FClock,
    FRecordDirectory);
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
end;

procedure TPhysicalTestModeTests.DeletedFixedRecordRefused;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  TFile.Delete(FixedRecordPath);
  Guard := NewGuard;
  ExpectRefused('TEST_RECORD_MISSING',
    procedure begin Guard.CheckSession; end);
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
end;

procedure TPhysicalTestModeTests.DamagedFixedRecordRefused;
var
  Guard: IPhysicalTestGate;
  Outcome: TAgentStartOutcome;
begin
  WriteDefaultSession(1);
  InitLedger;
  TFile.WriteAllText(FixedRecordPath, 'not-json', TEncoding.UTF8);
  Guard := NewGuard;
  ExpectRefused('TEST_RECORD_INVALID',
    procedure begin Guard.CheckSession; end);
  ResetRuntime(Guard);
  Outcome := FRuntime.Start;
  Assert.AreEqual(Ord(asoTestModeRefused), Ord(Outcome));
  Assert.AreEqual(0, FFactoryImpl.OpenCount);
end;

procedure TPhysicalTestModeTests.UnresolvedEarlierSessionBlocksNewSession;
var
  Guard: IPhysicalTestGate;
  Attempts: TArray<Int64>;
  Target: TPhysicalTestAttemptTarget;
  O: TJSONObject;
  SecondFile: string;
begin
  WriteDefaultSession(3);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, Attempts);
  Target := TargetForAttempt(Guard, Attempts[0]);
  Guard.BeginSend(Target);
  SecondFile := TPath.Combine(FDirectory, 'second-session.json');
  O := BuildSession(3, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    FClockImpl.NowUtc, FClockImpl.NowUtc + 2 / 24);
  try
    TFile.WriteAllText(SecondFile, O.ToJSON, TEncoding.UTF8);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_PRIOR_UNRESOLVED',
    procedure begin InitializePhysicalTestLedger(SecondFile, FClockImpl.NowUtc,
      FRecordDirectory); end);
end;

procedure TPhysicalTestModeTests.AcceptedEarlierSessionAllowsNewSession;
var
  Guard: IPhysicalTestGate;
  Attempts: TArray<Int64>;
  Target: TPhysicalTestAttemptTarget;
  O: TJSONObject;
  SecondFile: string;
  GuardSecond: IPhysicalTestGate;
begin
  WriteDefaultSession(3);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, Attempts);
  Target := TargetForAttempt(Guard, Attempts[0]);
  Guard.BeginSend(Target);
  Guard.ConfirmAccepted(Target.AttemptID);
  SecondFile := TPath.Combine(FDirectory, 'second-session.json');
  O := BuildSession(3, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    FClockImpl.NowUtc, FClockImpl.NowUtc + 2 / 24);
  try
    TFile.WriteAllText(SecondFile, O.ToJSON, TEncoding.UTF8);
  finally
    O.Free;
  end;
  InitializePhysicalTestLedger(SecondFile, FClockImpl.NowUtc, FRecordDirectory);
  GuardSecond := TPhysicalTestGuard.Create(SecondFile, MakeExpected, FClock,
    FRecordDirectory);
  GuardSecond.CheckSession;
  Assert.IsTrue(GuardSecond.Status.LedgerReady);
end;

procedure TPhysicalTestModeTests.SecondRequestOverLimitRefusedBeforeFirstSent;
var
  Result: TPrintResult;
  Status: TPhysicalTestStatus;
begin
  CreatePrintCenterFixture(1);
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FPCController.SetBoxSelected(20, 40, True)));
  Result := FPCController.SubmitSelected(True);
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.AreEqual(1, FPCRepo.Enqueues);
  Status := FPCGuard.Status;
  Assert.IsTrue(Status.LedgerReady);
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
  FPCController.ClearSelection;
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FPCController.SetBoxSelected(20, 41, True)));
  Result := FPCController.SubmitSelected(True);
  Assert.AreEqual(Ord(poProductionPrintingDisabled), Ord(Result.Outcome));
  Assert.AreEqual(1, FPCRepo.Enqueues);
  Assert.AreEqual(1, FPCGuard.Status.ReservedLabels);
  Assert.AreEqual(0, FPCGuard.Status.SentLabels);
  Assert.IsTrue(Pos('TEST PRINTING refused', FPCController.LastDetail) > 0);
end;

procedure TPhysicalTestModeTests.UnclearSubmissionKeepsReservation;
var
  Result: TPrintResult;
  Status: TPhysicalTestStatus;
  Reservation: TPhysicalTestReservation;
  Session: TPhysicalTestSession;
begin
  CreatePrintCenterFixture(1);
  FPCRepo.FailEnqueue := True;
  FPCRepo.EnqueueFailure := poCommitOutcomeUnknown;
  FPCRepo.PersistOnError := False;
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FPCController.SetBoxSelected(20, 40, True)));
  Result := FPCController.SubmitSelected(True);
  Assert.IsTrue((Result.Outcome = poRecoveryRequired) or
    (Result.Outcome = poCommitOutcomeUnknown));
  Assert.AreEqual(1, FPCRepo.Enqueues);
  Status := FPCGuard.Status;
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
  // 'Check pending' readback must not release an unclear reservation.
  Result := FPCController.RecoverPending;
  Status := FPCGuard.Status;
  Assert.AreEqual(1, Status.ReservedLabels);
  Session := FPCGuard.SessionSnapshot;
  Reservation := Default(TPhysicalTestReservation);
  Reservation.RequestUUID := '22222222-2222-4222-8222-222222222222';
  Reservation.Fingerprint := SHA256UTF8('second-request');
  Reservation.DispatchID := 10;
  Reservation.DispatchRevision := 1;
  Reservation.ProfileID := 1;
  Reservation.ProfileRevision := 1;
  Reservation.BindingHash := Session.BindingHash;
  SetLength(Reservation.Labels, 1);
  Reservation.Labels[0].LabelID := 801;
  Reservation.Labels[0].CopyNumber := 1;
  Reservation.Labels[0].Sent := False;
  ExpectRefused('TEST_LABEL_LIMIT_REACHED',
    procedure begin FPCGuard.ReserveSubmission(Reservation); end);
end;

procedure TPhysicalTestModeTests.CheckPendingReceiptBindsReservation;
var
  Result: TPrintResult;
  Status: TPhysicalTestStatus;
begin
  CreatePrintCenterFixture(1);
  FPCRepo.FailEnqueue := True;
  FPCRepo.EnqueueFailure := poCommitOutcomeUnknown;
  FPCRepo.PersistOnError := True;
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FPCController.SetBoxSelected(20, 40, True)));
  Result := FPCController.SubmitSelected(True);
  Assert.AreEqual(Ord(poIdempotentReplay), Ord(Result.Outcome));
  Assert.AreEqual(1, FPCRepo.Enqueues);
  Status := FPCGuard.Status;
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
  Result := FPCController.RecoverPending;
  Assert.AreEqual(1, FPCRepo.Enqueues);
  Assert.AreEqual(1, FPCGuard.Status.ReservedLabels);
end;

procedure TPhysicalTestModeTests.ReplacementSubmissionReservesLabels;
var
  Prior: TArray<TPrintSelection>;
  Result: TPrintResult;
  Status: TPhysicalTestStatus;
begin
  CreatePrintCenterFixture(1);
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FPCController.SetBoxSelected(20, 40, True)));
  SetLength(Prior, 1);
  Prior[0] := TPrintSelection.Original(800);
  Prior[0].PriorID := 55;
  Result := FPCController.PrepareReplacement('MISSING_LABEL', 'Missing',
    'Shelf checked', Prior, True);
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.AreEqual(0, FPCRepo.Enqueues);
  Status := FPCGuard.Status;
  Assert.AreEqual(0, Status.ReservedLabels);
  Result := FPCController.SubmitPrepared;
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.AreEqual(1, FPCRepo.Enqueues);
  Status := FPCGuard.Status;
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
end;

procedure TPhysicalTestModeTests.LeftoverLabelFromEarlierSessionRefusedAndLeftPrepared;
var
  Guard: IPhysicalTestGate;
  Iteration: TAgentIterationResult;
  Attempts, ReservedAttempts: TArray<Int64>;
begin
  WriteDefaultSession(3);
  InitLedger;
  Guard := NewGuard;
  SeedLabels([9001], FMaterial);
  SeedReservedLabels(Guard, [9002], FMaterial, ReservedAttempts);
  Attempts := FQueueImpl.AttemptIDs;
  ResetRuntime(Guard);
  Assert.AreEqual(Ord(asoReady), Ord(FRuntime.Start));
  Iteration := FRuntime.RunSingleIteration;
  Assert.AreEqual(Ord(aioTestModeRefused), Ord(Iteration.Outcome));
  Assert.AreEqual(Ord(paoTestModeRefused), Ord(Iteration.Attempt.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FConnectionImpl.ClaimCount);
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Attempts[0])));
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Attempts[1])));
  Assert.AreEqual(0, Guard.Status.SentLabels);
  Assert.IsFalse(Guard.Status.Unresolved);
end;

procedure TPhysicalTestModeTests.LedgerWriteFailureBeforeSendingRecordsUnknownAndNoRetry;
var
  Guard: IPhysicalTestGate;
  Attempts: TArray<Int64>;
  BarrierObj: TPhysicalTestFileBlockBarrier;
  Barrier: IPrintSynchronizationBarrier;
  QueuePort: IPrintAgentQueuePort;
  Processor: TPrintAttemptProcessor;
  First, Second: TPrintAttemptResult;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, Attempts);
  BarrierObj := TPhysicalTestFileBlockBarrier.Create('before_backend_invocation',
    FSessionFile + '.ledger.tmp');
  Barrier := BarrierObj;
  QueuePort := FQueueImpl;
  Processor := TPrintAttemptProcessor.Create(QueuePort, FBackend, FClock, nil,
    Barrier, Guard);
  try
    First := Processor.ProcessNext(FConfig.Generation,
      FConfig.DatabaseProfile.RestoreEpoch);
    Assert.IsTrue(BarrierObj.Triggered);
    Assert.AreEqual(Ord(paoUnknown), Ord(First.Outcome));
    Assert.AreEqual(0, FBackendImpl.InvocationCount);
    Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Attempts[0])));
    Assert.IsTrue(Guard.Status.Unresolved);
    ExpectRefused('TEST_OUTCOME_UNRESOLVED',
      procedure begin Guard.CheckBeforeClaim; end);
    Second := Processor.ProcessNext(FConfig.Generation,
      FConfig.DatabaseProfile.RestoreEpoch);
    Assert.AreEqual(Ord(paoTestModeRefused), Ord(Second.Outcome));
    Assert.AreEqual(0, FBackendImpl.InvocationCount);
    Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Attempts[0])));
  finally
    Processor.Free;
  end;
end;

procedure TPhysicalTestModeTests.ConfirmAcceptedFailureKeepsCommittedQueueResult;
var
  Guard: IPhysicalTestGate;
  Attempts: TArray<Int64>;
  BarrierObj: TPhysicalTestFileBlockBarrier;
  Barrier: IPrintSynchronizationBarrier;
  QueuePort: IPrintAgentQueuePort;
  Processor: TPrintAttemptProcessor;
  Outcome: TPrintAttemptResult;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, Attempts);
  BarrierObj := TPhysicalTestFileBlockBarrier.Create(
    PrintFailurePointCode(fpAfterDatabaseResultCommit),
    FSessionFile + '.ledger.tmp');
  Barrier := BarrierObj;
  FQueueImpl.Barrier := Barrier;
  QueuePort := FQueueImpl;
  Processor := TPrintAttemptProcessor.Create(QueuePort, FBackend, FClock, nil,
    nil, Guard);
  try
    Outcome := Processor.ProcessNext(FConfig.Generation,
      FConfig.DatabaseProfile.RestoreEpoch);
    Assert.IsTrue(BarrierObj.Triggered);
    Assert.AreEqual(Ord(paoSubmitted), Ord(Outcome.Outcome));
    Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(Attempts[0])));
    Assert.AreEqual(1, FBackendImpl.InvocationCount);
    Assert.IsTrue(Guard.Status.Unresolved);
  finally
    Processor.Free;
  end;
end;

procedure TPhysicalTestModeTests.ConfirmUnknownFailureKeepsCommittedQueueResult;
var
  Guard: IPhysicalTestGate;
  Attempts: TArray<Int64>;
  BarrierObj: TPhysicalTestFileBlockBarrier;
  Barrier: IPrintSynchronizationBarrier;
  QueuePort: IPrintAgentQueuePort;
  Processor: TPrintAttemptProcessor;
  Outcome: TPrintAttemptResult;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  SeedReservedLabels(Guard, [9001], FMaterial, Attempts);
  FBackendImpl.Behavior := msbUnknown;
  BarrierObj := TPhysicalTestFileBlockBarrier.Create(
    PrintFailurePointCode(fpAfterDatabaseResultCommit),
    FSessionFile + '.ledger.tmp');
  Barrier := BarrierObj;
  FQueueImpl.Barrier := Barrier;
  QueuePort := FQueueImpl;
  Processor := TPrintAttemptProcessor.Create(QueuePort, FBackend, FClock, nil,
    nil, Guard);
  try
    Outcome := Processor.ProcessNext(FConfig.Generation,
      FConfig.DatabaseProfile.RestoreEpoch);
    Assert.IsTrue(BarrierObj.Triggered);
    Assert.AreEqual(Ord(paoUnknown), Ord(Outcome.Outcome));
    Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Attempts[0])));
    Assert.AreEqual(1, FBackendImpl.InvocationCount);
    Assert.IsTrue(Guard.Status.Unresolved);
  finally
    Processor.Free;
  end;
end;

procedure TPhysicalTestModeTests.NetworkSessionLoaderAcceptsTwelveFieldV2;
var
  O: TJSONObject;
  Session: TPhysicalTestSession;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    PhysicalTestConnectionDirectNetwork, TestNetworkAddress,
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  Session := LoadPhysicalTestSession(FSessionFile);
  Assert.AreEqual(PhysicalTestModeVersionNetwork, Session.Version);
  Assert.AreEqual(PhysicalTestConnectionDirectNetwork, Session.ConnectionType);
  Assert.AreEqual(TestNetworkAddress, Session.PrinterAddress);
end;

procedure TPhysicalTestModeTests.NetworkSessionLoaderRefusesElevenFieldV2;
var
  O: TJSONObject;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    PhysicalTestConnectionDirectNetwork, TestNetworkAddress,
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    O.RemovePair('printerAddress').Free;
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.NetworkSessionHostnameAddressRefused;
var
  O: TJSONObject;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    PhysicalTestConnectionDirectNetwork, 'printer.lan',
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.NetworkSessionLeadingZeroAddressRefused;
var
  O: TJSONObject;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    PhysicalTestConnectionDirectNetwork, '203.0.113.010',
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.V2UsbSessionWithAddressRefused;
var
  O: TJSONObject;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    PhysicalTestConnectionUsb, TestNetworkAddress,
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.V2UnknownConnectionTypeRefused;
var
  O: TJSONObject;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64), 'WIFI',
    TestNetworkAddress, FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin LoadPhysicalTestSession(FSessionFile); end);
end;

procedure TPhysicalTestModeTests.V1SessionWithApprovalFieldsRefused;
var
  Session: TPhysicalTestSession;
begin
  // A version 1 session can never carry an approval; static validation
  // refuses any attempt to attach connection fields to it.
  Session := Default(TPhysicalTestSession);
  Session.Version := PhysicalTestModeVersion;
  Session.ConnectionType := PhysicalTestConnectionDirectNetwork;
  Session.PrinterAddress := TestNetworkAddress;
  ExpectRefused('TEST_SESSION_INVALID',
    procedure begin ValidatePhysicalTestSessionStatic(Session); end);
end;

procedure TPhysicalTestModeTests.V1SessionNeverApprovesNetwork;
var
  Session: TPhysicalTestSession;
  Approval: TPrinterConnectionApproval;
begin
  WriteDefaultSession(1);
  Session := LoadPhysicalTestSession(FSessionFile);
  Approval := PrinterConnectionApprovalFromSession(Session);
  Assert.AreEqual(Ord(pctUsb), Ord(Approval.ConnectionType));
  Assert.AreEqual('', Approval.ApprovedAddress);
  ExpectRefused('TEST_CONNECTION_NOT_APPROVED',
    procedure begin RequireDirectNetworkSession(Session); end);
end;

procedure TPhysicalTestModeTests.V2UsbSessionApprovalStaysUsb;
var
  O: TJSONObject;
  Session: TPhysicalTestSession;
  Approval: TPrinterConnectionApproval;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    PhysicalTestConnectionUsb, '',
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  Session := LoadPhysicalTestSession(FSessionFile);
  Approval := PrinterConnectionApprovalFromSession(Session);
  Assert.AreEqual(Ord(pctUsb), Ord(Approval.ConnectionType));
  Assert.AreEqual('', Approval.ApprovedAddress);
  ExpectRefused('TEST_CONNECTION_NOT_APPROVED',
    procedure begin RequireDirectNetworkSession(Session); end);
end;

procedure TPhysicalTestModeTests.V2NetworkSessionApprovalCarriesAddress;
var
  O: TJSONObject;
  Session: TPhysicalTestSession;
  Approval: TPrinterConnectionApproval;
begin
  O := BuildSessionV2(1, FConfig.DatabaseProfile.ExpectedDatabaseIdentity,
    FConfig.HostIdentity, 'MOCK', StringOfChar('b', 64),
    PhysicalTestConnectionDirectNetwork, TestNetworkAddress,
    FClockImpl.NowUtc, FClockImpl.NowUtc + 1 / 24);
  try
    SaveSession(O);
  finally
    O.Free;
  end;
  Session := LoadPhysicalTestSession(FSessionFile);
  Approval := PrinterConnectionApprovalFromSession(Session);
  Assert.AreEqual(Ord(pctDirectNetwork), Ord(Approval.ConnectionType));
  Assert.AreEqual(TestNetworkAddress, Approval.ApprovedAddress);
  RequireDirectNetworkSession(Session);
end;

function TPhysicalTestModeTests.FrozenProfileJSON(
  const Session: TPhysicalTestSession): string;
begin
  // Mirrors the flat printer-profile JSON the protected queue read carries;
  // built from the session so it matches the session binding exactly.
  Result := '{"schemaVersion":1,"profileId":' + IntToStr(Session.ProfileID) +
    ',"revision":' + IntToStr(Session.ProfileRevision) +
    ',"host":"' + Session.Host + '","queueName":"' + Session.QueueName +
    '","model":"Synthetic mock printer","backend":"WINDOWS","widthUm":150000,' +
    '"heightUm":100000,"gapUm":3000,"media":"GAP","thermalMode":"TRANSFER",' +
    '"dotsPerMmX":12,"dotsPerMmY":12,"offsetXUm":0,"offsetYUm":0,' +
    '"orientation":0,"qualified":true}';
end;

procedure TPhysicalTestModeTests.ProviderResolvesBackendFromFrozenProfile;
var
  Guard: IPhysicalTestGate;
  Provider: TPhysicalTestBackendProvider;
  Backend: IPrinterBackend;
  Detail: string;
  Session: TPhysicalTestSession;
  Material: TQueuedPrintMaterial;
  Claim: TQueueClaim;
begin
  // The supervised test provider builds the real backend from the frozen
  // profile JSON that the protected queue read already verified, under the
  // accepted session.
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  Session := Guard.SessionSnapshot;
  Claim := Default(TQueueClaim);
  Claim.ProfileID := Session.ProfileID;
  Claim.ProfileRevision := Session.ProfileRevision;
  Claim.QueueName := Session.QueueName;
  Material := FMaterial;
  Material.ProfileJSON := FrozenProfileJSON(Session);
  Provider := TPhysicalTestBackendProvider.Create(Guard, FClock,
    FConfig.HostIdentity, 0, 0, nil);
  Assert.IsTrue(Provider.ResolveBackend(Claim, Material, Backend, Detail));
  Assert.AreEqual('', Detail);
  Assert.IsNotNull(TObject(Backend));
  // A profile that does not match the claimed identity is refused safely.
  Material.ProfileJSON := StringReplace(Material.ProfileJSON,
    '"profileId":1', '"profileId":2', []);
  Backend := nil;
  Assert.IsFalse(Provider.ResolveBackend(Claim, Material, Backend, Detail));
  Assert.IsTrue(Detail <> '');
end;

procedure TPhysicalTestModeTests.ProviderRefusesProfileOutsideSession;
var
  Guard: IPhysicalTestGate;
  Provider: TPhysicalTestBackendProvider;
  Backend: IPrinterBackend;
  Detail: string;
  Session: TPhysicalTestSession;
  Material: TQueuedPrintMaterial;
  Claim: TQueueClaim;
begin
  WriteDefaultSession(1);
  InitLedger;
  Guard := NewGuard;
  Session := Guard.SessionSnapshot;
  Claim := Default(TQueueClaim);
  Claim.ProfileID := Session.ProfileID;
  Claim.ProfileRevision := Session.ProfileRevision;
  Claim.QueueName := Session.QueueName;
  Material := FMaterial;
  // A malformed frozen profile is a safe refusal, never an exception path.
  Material.ProfileJSON := '{"schemaVersion":1,"profileId":1}';
  Provider := TPhysicalTestBackendProvider.Create(Guard, FClock,
    FConfig.HostIdentity, 0, 0, nil);
  Assert.IsFalse(Provider.ResolveBackend(Claim, Material, Backend, Detail));
  Assert.IsTrue(Detail <> '');
end;

procedure TPhysicalTestModeTests.ResubmissionReusesReservationAndJob;
var
  Guard: IPhysicalTestGate;
  Session: TPhysicalTestSession;
  Fixture: TBatchFixture;
  Request: TQueueEnqueueRequest;
  Reservation: TPhysicalTestReservation;
  First, Replayed: TQueueEnqueueReceipt;
  Status: TPhysicalTestStatus;
begin
  // Correction 1: re-reserving the same request identity is idempotent, and
  // re-enqueueing it replays the existing job and attempt without creating
  // any new attempt; the unsent reservation keeps counting toward the
  // session allowance.
  WriteDefaultSession(PhysicalTestMaxLabelsFirst);
  InitLedger;
  Guard := NewGuard;
  Session := Guard.SessionSnapshot;
  Fixture := Default(TBatchFixture);
  Fixture.DispatchID := 901;
  SetLength(Fixture.Labels, 1);
  SetLength(Fixture.Copies, 1);
  Fixture.Labels[0] := 9001;
  Fixture.Copies[0] := 1;
  Request := MakeEnqueueRequest('10000000-0000-4000-8000-000000000001',
    SHA256UTF8('reserve-1'), Fixture, FMaterial);
  Reservation := Default(TPhysicalTestReservation);
  Reservation.RequestUUID := Request.RequestUUID;
  Reservation.Fingerprint := Request.Fingerprint;
  Reservation.DispatchID := Request.DispatchID;
  Reservation.DispatchRevision := 1;
  Reservation.ProfileID := Session.ProfileID;
  Reservation.ProfileRevision := Session.ProfileRevision;
  Reservation.BindingHash := Session.BindingHash;
  Reservation.JobID := 0;
  SetLength(Reservation.Labels, 1);
  Reservation.Labels[0].LabelID := 9001;
  Reservation.Labels[0].CopyNumber := 1;
  Reservation.Labels[0].Sent := False;
  Guard.ReserveSubmission(Reservation);
  First := FQueueImpl.Enqueue(Request);
  Guard.BindSubmission(Reservation.RequestUUID, Reservation.Fingerprint,
    First.JobID);
  // Resubmitting the identical reservation is a no-op on the ledger and the
  // identical enqueue replays the bound job receipt, never a new attempt.
  Guard.ReserveSubmission(Reservation);
  Replayed := FQueueImpl.Enqueue(Request);
  Assert.AreEqual(First.JobID, Replayed.JobID);
  Assert.AreEqual(Length(First.AttemptIDs), Length(Replayed.AttemptIDs));
  Assert.AreEqual(First.AttemptIDs[0], Replayed.AttemptIDs[0]);
  Assert.AreEqual(1, Integer(Length(FQueueImpl.AttemptIDs)));
  Status := Guard.Status;
  Assert.AreEqual(1, Status.ReservedLabels);
  Assert.AreEqual(0, Status.SentLabels);
  Assert.IsFalse(Status.Unresolved);
end;

end.

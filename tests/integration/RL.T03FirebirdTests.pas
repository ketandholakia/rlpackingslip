unit RL.T03FirebirdTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  RL.DatabaseConnections,
  RL.FireDACConnector,
  RL.DispatchDrafts,
  RL.DispatchIssue,
  RL.DispatchIssueReview,
  RL.DispatchWorkflow,
  RL.Masters;

type
  TT03Account = (taOwner, taAdmin, taOperator, taSupervisor);
  TT03Connector = class(TFireDACConnector)
  public
    function OpenFixture(const Profile: TDatabaseProfile; const Credential: TDatabaseCredential;
      ReadOnly: Boolean): TFDConnection;
  end;

  [TestFixture]
  TT03FirebirdTests = class
  private
    FProfiles: array[TT03Account] of TDatabaseProfile;
    FCredentials: IDatabaseCredentialProvider;
    FConnector: TT03Connector;
    FDriverOwner: IDatabaseConnector;
    FObserver: TFDConnection;
    FAdmin: IMastersOperations;
    FOperator, FSupervisor: TDispatchDraftService;
    function OpenFixture(Account: TT03Account; ReadOnly: Boolean): TFDConnection;
    function NewDraft(Service: TDispatchDraftService): TDispatchDraft;
    procedure AssertLateIssueRollback(const Request: TDispatchIssueRequest);
  public
    [Setup] procedure LoadScenario;
    [TearDown] procedure ReleaseFixture;
    [Test] procedure DraftRoundTripAndStableIdentities;
    [Test] procedure PORequiredAtIssueAndNumbersUnique;
    [Test] procedure OverlappingDraftRevision;
    [Test] procedure NativeDenialAndWholeAggregateRollback;
    [Test] procedure CorrectionPreservesOriginalAndReconcilesToken;
    [Test] procedure IssueIsAtomicIdempotentAndFrozen;
    [Test] procedure IssueReviewIsSupervisorOnlyAndStoresNothing;
    [Test] procedure LabelSetupIsPublishedByAdministratorsOnly;
    [Test] procedure WorkbookImportIsSavedOnceAndWhole;
    [Test] procedure IssuedProofReadIsScopedAndReadOnly;
    [Test] procedure DispatchListAndDraftCancellation;
    [Test] procedure IssuedCancellationAndClosurePreserveHistory;
  end;

implementation

uses
  System.Classes,
  System.IniFiles,
  System.Variants,
  System.JSON,
  Data.DB,
  FireDAC.Stan.Error,
  FireDAC.Stan.Option,
  FireDAC.Stan.Param,
  RL.DatabaseProfileFile,
  RL.FireDACMasters,
  RL.FireDACLabelSetup,
  RL.ImportTable,
  RL.ImportXlsx,
  RL.ImportFixtures,
  RL.DispatchImport,
  RL.FireDACDispatchImport,
  RL.LabelSetup,
  RL.FixedSlipModel,
  RL.SlipPreviewData,
  RL.FireDACDispatchDrafts,
  RL.MigrationManifest,
  RL.SchemaCompatibility,
  RL.WindowsCredentials,
  RL.PackingPlanner;

const
  FixtureAlias = 'RL_T03_DISPATCH';
  FixturePort = 43051;
  ProfileKeys: array[TT03Account] of string = ('Owner', 'Admin', 'Operator', 'Supervisor');
  FixtureRoles: array[TT03Account] of string = ('', 'RL_ADMIN', 'RL_OPERATOR', 'RL_SUPERVISOR');
  FixtureLogins: array[TT03Account] of string = ('T03_OWNER', 'T03_ADMIN', 'T03_OPERATOR', 'T03_SUPERVISOR');
  SyntheticContext: Int64 = 73006;

type
  TSyntheticLayoutValidator = class(TInterfacedObject, IDispatchIssueLayoutValidator)
  public
    Calls, FailAt: Integer;
    AnySetup: Boolean;
    OnFirst: TProc;
    function ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
  end;

function TSyntheticLayoutValidator.ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
var
  Fields: TJSONValue;
begin
  Inc(Calls);
  if (Calls = 1) and Assigned(OnFirst) then OnFirst();
  if Calls = FailAt then raise EDispatchDraftInvalid.Create('Synthetic field-fit rejection.');
  Assert.IsTrue((Candidate.BoxID > 0) and (Candidate.ProfileRevision = 1) and
    (AnySetup or ((Candidate.TemplateVersionID = 73003) and (Candidate.ProfileID = 73004))));
  Assert.AreEqual(64, Integer(Length(Candidate.FieldsHash)));
  Assert.AreEqual(64, Integer(Length(Candidate.LogoHash)));
  Assert.IsTrue(Length(Candidate.LogoBytes) > 0);
  Fields := TJSONObject.ParseJSONValue(Candidate.SnapshotFieldsJSON);
  try
    Assert.IsTrue(Fields is TJSONObject);
    Assert.IsTrue(TJSONObject(Fields).GetValue('poNo').Value <> '');
    Assert.IsTrue(TJSONObject(Fields).GetValue('packingText').Value <> '');
  finally
    Fields.Free;
  end;
  // Synthetic byte payload for transaction/hash tests only. No real layout or device.
  Result := TBytes.Create($11, $22, $33);
end;

function UUIDText(const ID: TGUID): string;
begin
  Result := UpperCase(Copy(GUIDToString(ID), 2, 36));
end;

function Scalar(Connection: TFDConnection; const SQL: string; const Values: array of Variant): Variant;
var
  Query: TFDQuery;
  Index: Integer;
begin
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.SQL.Text := SQL;
    Assert.AreEqual(Integer(Length(Values)), Query.Params.Count);
    for Index := 0 to High(Values) do
      Query.Params[Index].Value := Values[Index];
    Query.Open;
    Assert.IsFalse(Query.Eof);
    Result := Query.Fields[0].Value;
  finally
    Query.Free;
  end;
end;

procedure StartTransaction(Connection: TFDConnection);
begin
  Connection.TxOptions.AutoCommit := False;
  Connection.TxOptions.AutoStart := False;
  Connection.TxOptions.AutoStop := False;
  Connection.TxOptions.EnableNested := False;
  Connection.TxOptions.Isolation := xiReadCommitted;
  Connection.TxOptions.Params.Text := 'nowait';
  Connection.StartTransaction;
end;

function TT03Connector.OpenFixture(const Profile: TDatabaseProfile; const Credential: TDatabaseCredential;
  ReadOnly: Boolean): TFDConnection;
begin
  Result := OpenVerifiedTransport(Profile, Credential, ReadOnly);
end;

function TT03FirebirdTests.OpenFixture(Account: TT03Account; ReadOnly: Boolean): TFDConnection;
var
  Credential: TDatabaseCredential;
begin
  Credential := FCredentials.ReadCredential(FProfiles[Account].CredentialKey);
  try
    Assert.AreEqual(FixtureLogins[Account], Credential.UserName);
    Result := FConnector.OpenFixture(FProfiles[Account], Credential, ReadOnly);
  finally
    Credential := Default(TDatabaseCredential);
  end;
  try
    Assert.AreEqual(FProfiles[Account].ExpectedDatabaseIdentity,
      UpperCase(Trim(VarToStr(Scalar(Result, 'select RDB$GET_CONTEXT(''SYSTEM'',''DB_GUID'') from RDB$DATABASE', [])))));
    Assert.AreEqual(FixtureLogins[Account], Trim(VarToStr(Scalar(Result, 'select CURRENT_USER from RDB$DATABASE', []))));
    Assert.IsTrue(CheckSchemaCompatibility(CurrentMigrationManifest, ReadFireDACMigrationInventory(Result)) = scCompatible);
  except
    Result.Free;
    raise;
  end;
end;

procedure TT03FirebirdTests.LoadScenario;
var
  Ini: TMemIniFile;
  Account, Other: TT03Account;
  Credential: TDatabaseCredential;
begin
  Assert.IsTrue(IsFixedDrivePath(ParamStr(2)) and FileExists(ParamStr(2)));
  Ini := TMemIniFile.Create(ParamStr(2), TEncoding.UTF8);
  try
    for Account := Low(TT03Account) to High(TT03Account) do
    begin
      FProfiles[Account] := ReadDatabaseProfile(Ini.ReadString('T03', ProfileKeys[Account], ''));
      Assert.IsTrue((FProfiles[Account].Host = '127.0.0.1') and (FProfiles[Account].Port = FixturePort)
        and (FProfiles[Account].DatabaseAlias = FixtureAlias) and (FProfiles[Account].RoleName = FixtureRoles[Account]),
        'T03 requires its dedicated disposable endpoint and fixture roles.');
      Assert.AreEqual(FProfiles[taOwner].ExpectedDatabaseIdentity, FProfiles[Account].ExpectedDatabaseIdentity);
      Assert.IsTrue(SameText(FProfiles[taOwner].VendorLibraryPath, FProfiles[Account].VendorLibraryPath));
      for Other := Low(TT03Account) to High(TT03Account) do
        if Ord(Other) < Ord(Account) then
          Assert.IsFalse(SameText(FProfiles[Other].CredentialKey, FProfiles[Account].CredentialKey));
    end;
  finally
    Ini.Free;
  end;
  FCredentials := TWindowsCredentialProvider.Create;
  for Account := Low(TT03Account) to High(TT03Account) do
  begin
    Credential := FCredentials.ReadCredential(FProfiles[Account].CredentialKey);
    try
      Assert.AreEqual(FixtureLogins[Account], Credential.UserName);
      Assert.IsTrue(Credential.Password <> '');
    finally
      Credential := Default(TDatabaseCredential);
    end;
  end;
  FConnector := TT03Connector.Create(FProfiles[taOwner].VendorLibraryPath);
  FDriverOwner := FConnector;
  try
    FObserver := OpenFixture(taOwner, True);
    Assert.AreEqual(FixtureLogins[taOwner], Trim(VarToStr(Scalar(FObserver, 'select MON$OWNER from MON$DATABASE', []))));
    for Account := taAdmin to taSupervisor do
      Assert.AreEqual<Int64>(1, Int64(Scalar(FObserver,
        'select count(*) from APP_USER where LOGIN_NAME = :LOGIN and ROLE_CODE = :ROLE and ACTIVE = 1',
        [FixtureLogins[Account], Copy(FixtureRoles[Account], 4, MaxInt)])));
    FAdmin := CreateFireDACMastersService(FProfiles[taAdmin], FCredentials);
    FOperator := CreateFireDACDispatchDraftService(FProfiles[taOperator], FCredentials);
    FSupervisor := CreateFireDACDispatchDraftService(FProfiles[taSupervisor], FCredentials);
  except
    ReleaseFixture;
    raise;
  end;
end;

procedure TT03FirebirdTests.ReleaseFixture;
begin
  FreeAndNil(FOperator);
  FreeAndNil(FSupervisor);
  FAdmin := nil;
  FreeAndNil(FObserver);
  FConnector := nil;
  FDriverOwner := nil;
  FCredentials := nil;
end;

function TT03FirebirdTests.NewDraft(Service: TDispatchDraftService): TDispatchDraft;
var
  Customer: TCustomerMaster;
  Address: TDeliveryAddressMaster;
  Product: TProductMaster;
begin
  Result := Service.NewDraft;
  Customer := Default(TCustomerMaster);
  Customer.State.Active := True;
  Customer.Code := 'T03-' + UUIDText(Result.DraftID);
  Customer.Name := 'Synthetic customer';
  Customer.State.Key := FAdmin.SaveCustomer(Customer);
  Address := Default(TDeliveryAddressMaster);
  Address.State.Active := True;
  Address.CustomerID := Customer.State.Key.ID;
  Address.AddressText := 'Synthetic delivery ' + #$0915 + #13#10 + 'Unit "A"\B';
  Address.State.Key := FAdmin.SaveDeliveryAddress(Address);
  Product := Default(TProductMaster);
  Product.State.Active := True;
  Product.Code := '000-T03-' + UUIDText(Result.DraftID);
  Product.LabelName := 'Synthetic product ' + #$0915;
  Product.State.Key := FAdmin.SaveProduct(Product);
  Result.CustomerID := Customer.State.Key.ID;
  Result.AddressID := Address.State.Key.ID;
  Result.HasDispatchDate := True;
  Result.DispatchDate := EncodeDate(2026, 12, 18);
  Result.Lines := [Service.NewLine(Product.State.Key.ID, 1501), Service.NewLine(Product.State.Key.ID, 1500)];
  Result.Lines[0].Boxes := PlanUniformPacking(1501, 1500, 4, Service.Limits.Packing, True);
  Result.Lines[0].PartialRollConfirmed := True;
  Result.Lines[1].Boxes := PlanUniformPacking(1500, 1500, 4, Service.Limits.Packing, False);
end;

procedure TT03FirebirdTests.DraftRoundTripAndStableIdentities;
var
  Draft, Saved, Loaded: TDispatchDraft;
  LineID, BoxID: Int64;
  FirstUUID, Number: string;
begin
  Draft := NewDraft(FOperator);
  Draft.PONumber := '0001234567890123456789';
  Draft.ReferenceText := 'Reference ' + #$0915;
  Draft.Notes := 'Test ' + #$0915;
  Saved := FOperator.SaveDraft(Draft);
  Number := Saved.DispatchNumber;
  FirstUUID := UUIDText(Saved.Lines[0].LineID);
  Assert.IsTrue(Number.StartsWith('D-'));
  Assert.AreEqual(1, Saved.Revision);
  Assert.IsTrue(FSupervisor.TryLoadDraft(Draft.DraftID, Loaded));
  Assert.AreEqual(Draft.PONumber, Loaded.PONumber);
  Assert.IsFalse(Loaded.HasPODate);
  Assert.AreEqual(Draft.ReferenceText, Loaded.ReferenceText);
  Assert.AreEqual(Draft.Notes, Loaded.Notes);
  Assert.AreEqual<Int64>(1501, Loaded.Lines[0].Boxes[0].Quantity);
  Assert.IsTrue(Loaded.Lines[0].Boxes[0].Components[1].IsPartialRoll);
  Assert.AreEqual(Draft.Lines[0].ProductCode, Loaded.Lines[0].ProductCode);
  Assert.IsTrue(IsEqualGUID(Draft.Lines[0].LineID, Loaded.Lines[0].LineID));
  LineID := Int64(Scalar(FObserver, 'select ID from DISPATCH_ITEM where LINE_UUID = :UUID', [FirstUUID]));
  BoxID := Int64(Scalar(FObserver, 'select ID from DISPATCH_BOX where ITEM_ID = :ID and BOX_NO = 1', [LineID]));
  Loaded.Lines := [Loaded.Lines[1], Loaded.Lines[0]];
  Loaded := FSupervisor.SaveDraft(Loaded);
  Assert.AreEqual(2, Loaded.Revision);
  Assert.AreEqual(Number, Loaded.DispatchNumber);
  Assert.AreEqual<Int64>(LineID, Int64(Scalar(FObserver, 'select ID from DISPATCH_ITEM where LINE_UUID = :UUID', [FirstUUID])));
  Assert.AreEqual<Int64>(BoxID, Int64(Scalar(FObserver, 'select ID from DISPATCH_BOX where ITEM_ID = :ID and BOX_NO = 1', [LineID])));
  Assert.AreEqual<Int64>(2, Int64(Scalar(FObserver,
    'select count(*) from AUDIT_EVENT where EVENT_CODE = ''DISPATCH_DRAFT_SAVED'' and CORRELATION_ID = :UUID', [UUIDText(Draft.DraftID)])));
end;

procedure TT03FirebirdTests.PORequiredAtIssueAndNumbersUnique;
var
  First, Second: TDispatchDraft;
begin
  First := FOperator.SaveDraft(NewDraft(FOperator));
  Second := FSupervisor.SaveDraft(NewDraft(FSupervisor));
  Assert.IsFalse(First.DispatchNumber = Second.DispatchNumber);
  Assert.WillRaise(procedure begin FOperator.ValidatePackedDraft(First); end, EDispatchDraftInvalid);
  First.PONumber := '000456';
  First := FOperator.SaveDraft(First);
  Assert.WillRaise(procedure begin FOperator.ValidatePackedDraft(First); end, EDispatchDraftInvalid);
  First.HasPODate := True;
  First.PODate := EncodeDate(2026, 12, 17);
  First := FOperator.SaveDraft(First);
  FOperator.ValidatePackedDraft(First);
  Assert.AreEqual(3, First.Revision);
end;

procedure TT03FirebirdTests.OverlappingDraftRevision;
var
  Draft, Winner, Loser: TDispatchDraft;
  Locking: TFDConnection;
begin
  Draft := FOperator.SaveDraft(NewDraft(FOperator));
  Assert.IsTrue(FSupervisor.TryLoadDraft(Draft.DraftID, Loser));
  Locking := OpenFixture(taOwner, False);
  try
    StartTransaction(Locking);
    Scalar(Locking, 'select ID from DISPATCH where REQUEST_UUID = :UUID with lock', [UUIDText(Draft.DraftID)]);
    Assert.WillRaise(procedure begin FSupervisor.SaveDraft(Loser); end, EDispatchDraftConflict);
    Locking.Rollback;
  finally
    Locking.Free;
  end;
  Draft.Notes := 'Winning edit';
  Winner := FOperator.SaveDraft(Draft);
  Loser.Notes := 'Stale edit';
  Assert.WillRaise(procedure begin FSupervisor.SaveDraft(Loser); end, EDispatchDraftConflict);
  Assert.IsTrue(FSupervisor.TryLoadDraft(Draft.DraftID, Loser));
  Assert.AreEqual(Winner.Revision, Loser.Revision);
  Assert.AreEqual('Winning edit', Loser.Notes);
end;

procedure TT03FirebirdTests.NativeDenialAndWholeAggregateRollback;
var
  Draft, Loaded: TDispatchDraft;
  Native: TFDConnection;
  Query: TFDQuery;
  Command: TFDStoredProc;
  Denied: Boolean;
  Index: Integer;
begin
  Draft := FOperator.SaveDraft(NewDraft(FOperator));
  Native := OpenFixture(taOperator, False);
  try
    StartTransaction(Native);
    Query := TFDQuery.Create(nil);
    try
      Query.Connection := Native;
      Query.SQL.Text := 'update DISPATCH set REVISION = REVISION + 1 where REQUEST_UUID = :UUID';
      Query.ParamByName('UUID').AsString := UUIDText(Draft.DraftID);
      Denied := False;
      try
        Query.ExecSQL;
      except
        on E: EFDDBEngineException do
          for Index := 0 to E.ErrorCount - 1 do
            Denied := Denied or (E.Errors[Index].ErrorCode = 335544352);
      end;
      Assert.IsTrue(Denied, 'Direct durable DML must be denied.');
      Native.Rollback;
      StartTransaction(Native);
      Query.SQL.Text := 'insert into RL_STAGE_LINE (LINE_UUID, LINE_NO, PRODUCT_ID, PRODUCT_REVISION, TOTAL_QTY, PARTIAL_CONFIRMED) ' +
        'values (:UUID,1,:PRODUCT,:REV,1501,0)';
      Query.ParamByName('UUID').AsString := UUIDText(Draft.Lines[0].LineID);
      Query.ParamByName('PRODUCT').AsLargeInt := Draft.Lines[0].ProductID;
      Query.ParamByName('REV').AsInteger := Draft.Lines[0].ProductRevision;
      Query.ExecSQL;
      Query.SQL.Text := 'insert into RL_STAGE_BOX (LINE_UUID, BOX_NO, BOX_QTY) values (:UUID,1,1501)';
      Query.ParamByName('UUID').AsString := UUIDText(Draft.Lines[0].LineID);
      Query.ExecSQL;
      Query.SQL.Text := 'insert into RL_STAGE_COMPONENT (LINE_UUID, BOX_NO, COMPONENT_NO, ROLL_COUNT, UNITS_PER_ROLL, ' +
        'DESCRIPTION_TEXT, IS_PARTIAL) values (:UUID,1,1,1,1500,'''',0)';
      Query.ParamByName('UUID').AsString := UUIDText(Draft.Lines[0].LineID);
      Query.ExecSQL;
      Command := TFDStoredProc.Create(nil);
      try
        Command.Connection := Native;
        Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
        Command.StoredProcName := 'RL_SAVE_DISPATCH_DRAFT';
        Command.Prepare;
        Command.ParamByName('P_UUID').AsString := UUIDText(Draft.DraftID);
        Command.ParamByName('P_REVISION').AsInteger := Draft.Revision;
        Command.ParamByName('P_EXPECTED_NUMBER').AsWideString := Draft.DispatchNumber;
        Command.ParamByName('P_CUSTOMER_ID').AsLargeInt := Draft.CustomerID;
        Command.ParamByName('P_ADDRESS_ID').AsLargeInt := Draft.AddressID;
        Command.ParamByName('P_PO_NO').AsWideString := '';
        Command.ParamByName('P_PO_DATE').DataType := ftDate;
        Command.ParamByName('P_PO_DATE').Clear;
        Command.ParamByName('P_PO_DATE').Bound := True;
        Command.ParamByName('P_DISPATCH_DATE').AsDate := Draft.DispatchDate;
        Command.ParamByName('P_REFERENCE').AsWideString := '';
        Command.ParamByName('P_NOTES').AsWideString := 'Must not persist';
        Command.ParamByName('P_EXPECTED_SOURCE').AsString := '';
        Command.ParamByName('P_EXPECTED_REASON').AsWideString := '';
        Denied := False;
        try
          Command.ExecProc;
        except
          on E: EFDDBEngineException do
            for Index := 0 to E.ErrorCount - 1 do
              Denied := Denied or (Pos('RL_INVALID_INPUT', UpperCase(E.Errors[Index].Message)) > 0);
        end;
        Assert.IsTrue(Denied, 'A mismatched component total must reject the whole aggregate.');
      finally
        Command.Free;
      end;
      // A native caller committing its temporary staging after an exception must
      // still be unable to commit any partial durable change.
      Native.Commit;
      Assert.IsTrue(FSupervisor.TryLoadDraft(Draft.DraftID, Loaded));
      Assert.AreEqual(Draft.Revision, Loaded.Revision);
      Assert.AreEqual(2, Integer(Length(Loaded.Lines)));
      Assert.AreEqual(Draft.Notes, Loaded.Notes);
      Assert.AreEqual<Int64>(1, Int64(Scalar(FObserver,
        'select count(*) from AUDIT_EVENT where EVENT_CODE = ''DISPATCH_DRAFT_SAVED'' and CORRELATION_ID = :UUID', [UUIDText(Draft.DraftID)])));
    finally
      Query.Free;
    end;
  finally
    if Native.InTransaction then
      Native.Rollback;
    Native.Free;
  end;
end;

procedure TT03FirebirdTests.CorrectionPreservesOriginalAndReconcilesToken;
var
  Original, Correction, Replay, Request: TDispatchDraft;
  IssueService: TDispatchIssueService;
  Layout: IDispatchIssueLayoutValidator;
  IssueRequest: TDispatchIssueRequest;
  OriginalItem: Int64;
begin
  Original := NewDraft(FOperator);
  Original.PONumber := '000789';
  Original.HasPODate := True;
  Original.PODate := EncodeDate(2026, 12, 17);
  Original := FOperator.SaveDraft(Original);
  Layout := TSyntheticLayoutValidator.Create;
  IssueService := TDispatchIssueService.Create(FOperator,
    CreateFireDACDispatchIssueStore(FProfiles[taOperator], FCredentials), Layout);
  try
    IssueRequest := IssueService.Prepare(Original, SyntheticContext);
    IssueService.Issue(IssueRequest);
  finally
    IssueService.Free;
  end;
  OriginalItem := Int64(Scalar(FObserver, 'select ID from DISPATCH_ITEM where LINE_UUID = :UUID', [UUIDText(Original.Lines[0].LineID)]));
  Request := FSupervisor.NewDraft;
  Correction := FSupervisor.CreateCorrection(Original.DraftID, Request.DraftID, 'Synthetic correction');
  Assert.IsTrue(IsEqualGUID(Original.DraftID, Correction.SupersedesDraftID));
  Assert.AreEqual('Synthetic correction', Correction.CorrectionReason);
  Assert.IsFalse(Original.DispatchNumber = Correction.DispatchNumber);
  Assert.IsFalse(IsEqualGUID(Original.Lines[0].LineID, Correction.Lines[0].LineID));
  Assert.AreEqual<Int64>(Original.Lines[0].Boxes[0].Quantity, Correction.Lines[0].Boxes[0].Quantity);
  Replay := FSupervisor.CreateCorrection(Original.DraftID, Request.DraftID, 'Synthetic correction');
  Assert.AreEqual(Correction.DispatchNumber, Replay.DispatchNumber);
  Assert.IsTrue(IsEqualGUID(Correction.Lines[0].LineID, Replay.Lines[0].LineID));
  Assert.WillRaise(procedure begin FSupervisor.CreateCorrection(Original.DraftID, Request.DraftID,
    'Different reason'); end, EDispatchDraftConflict);
  Correction.Notes := 'Corrected draft notes';
  Correction := FSupervisor.SaveDraft(Correction);
  Assert.AreEqual('Synthetic correction', Correction.CorrectionReason);
  Assert.AreEqual<Int64>(OriginalItem, Int64(Scalar(FObserver, 'select ID from DISPATCH_ITEM where LINE_UUID = :UUID',
    [UUIDText(Original.Lines[0].LineID)])));
  Assert.AreEqual<Int64>(1, Int64(Scalar(FObserver,
    'select count(*) from AUDIT_EVENT where EVENT_CODE = ''DISPATCH_CORRECTION_CREATED'' and CORRELATION_ID = :UUID',
    [UUIDText(Correction.DraftID)])));
end;

procedure TT03FirebirdTests.IssueIsAtomicIdempotentAndFrozen;
var
  Draft: TDispatchDraft;
  IssueService, OtherService: TDispatchIssueService;
  Request, OtherRequest, WrongContext: TDispatchIssueRequest;
  Receipt, Replay: TDispatchIssueReceipt;
  Layout, OtherLayout: IDispatchIssueLayoutValidator;
  Validator: TSyntheticLayoutValidator;
  Criteria: TMasterSearch;
  Products: TArray<TProductMaster>;
  Product: TProductMaster;
  Snapshot, AfterSnapshot: string;
  LabelID: Int64;
  JSON: TJSONValue;
begin
  Draft := NewDraft(FOperator);
  Draft.PONumber := '0000000099';
  Draft.HasPODate := True;
  Draft.PODate := EncodeDate(2026, 12, 17);
  Draft := FOperator.SaveDraft(Draft);
  Validator := TSyntheticLayoutValidator.Create;
  Layout := Validator;
  OtherLayout := TSyntheticLayoutValidator.Create;
  IssueService := TDispatchIssueService.Create(FOperator,
    CreateFireDACDispatchIssueStore(FProfiles[taOperator], FCredentials), Layout);
  OtherService := nil;
  try
    OtherService := TDispatchIssueService.Create(FSupervisor,
      CreateFireDACDispatchIssueStore(FProfiles[taSupervisor], FCredentials), OtherLayout);
    Request := IssueService.Prepare(Draft, SyntheticContext);
    OtherRequest := OtherService.Prepare(Draft, SyntheticContext);
    AssertLateIssueRollback(Request);
    Validator.FailAt := 2;
    Assert.WillRaise(procedure begin IssueService.Issue(Request); end, EDispatchDraftInvalid);
    Assert.AreEqual<Int64>(0, Int64(Scalar(FObserver, 'select count(*) from ISSUE_OPERATION where OP_UUID = :UUID',
      [UUIDText(Request.OperationID)])));
    Assert.AreEqual('DRAFT', Trim(VarToStr(Scalar(FObserver,
      'select STATE_CODE from DISPATCH where REQUEST_UUID = :UUID', [UUIDText(Draft.DraftID)]))));
    Validator.Calls := 0;
    Validator.FailAt := 0;
    Validator.OnFirst :=
      procedure
      begin
        Assert.WillRaise(procedure begin OtherService.Issue(OtherRequest); end, EDispatchDraftConflict);
      end;
    Receipt := IssueService.Issue(Request);
    Validator.OnFirst := nil;
    Assert.AreEqual<Int64>(2, Receipt.LabelCount);
    Assert.IsTrue(Receipt.IssueID > 0);
    Assert.AreEqual('ISSUED', Trim(VarToStr(Scalar(FObserver,
      'select STATE_CODE from DISPATCH where REQUEST_UUID = :UUID', [UUIDText(Draft.DraftID)]))));
    Assert.IsTrue(IssueService.TryResolve(Request, Replay));
    Assert.AreEqual<Int64>(Receipt.IssueID, Replay.IssueID);
    Replay := IssueService.Issue(Request);
    Assert.AreEqual<Int64>(Receipt.IssueID, Replay.IssueID);
    Assert.AreEqual(2, Validator.Calls);
    WrongContext := Request;
    Inc(WrongContext.ApprovedContextID);
    Assert.WillRaise(procedure begin IssueService.TryResolve(WrongContext, Replay); end, EDispatchDraftConflict);
    Assert.WillRaise(procedure begin OtherService.Issue(OtherRequest); end, EDispatchDraftConflict);
    LabelID := Int64(Scalar(FObserver, 'select min(ID) from ISSUED_LABEL where ISSUE_ID = :ID', [Receipt.IssueID]));
    Snapshot := VarToStr(Scalar(FObserver, 'select SNAPSHOT_JSON from ISSUED_LABEL where ID = :ID', [LabelID]));
    JSON := TJSONObject.ParseJSONValue(Snapshot);
    try
      Assert.IsTrue(JSON is TJSONObject);
      Assert.AreEqual(IntToStr(LabelID), TJSONObject(JSON).GetValue('labelId').Value);
      Assert.AreEqual(Draft.PONumber, TJSONObject(JSON).GetValue('poNo').Value);
      Assert.AreEqual(Draft.Lines[0].LabelName, TJSONObject(JSON).GetValue('labelName').Value);
      Assert.AreEqual('Synthetic delivery ' + #$0915 + #13#10 + 'Unit "A"\B',
        TJSONObject(JSON).GetValue('deliveryAddress').Value);
    finally
      JSON.Free;
    end;
    Assert.AreEqual<Int64>(2, Int64(Scalar(FObserver, 'select count(*) from ISSUED_LABEL where ISSUE_ID = :ID ' +
      'and CONTENT_HASH = lower(hex_encode(crypt_hash(SNAPSHOT_JSON using SHA256))) ' +
      'and PROOF_HASH = lower(hex_encode(crypt_hash(PROOF_BYTES using SHA256)))', [Receipt.IssueID])));
    Criteria := Default(TMasterSearch);
    Criteria.AfterID := Draft.Lines[0].ProductID - 1;
    Products := FAdmin.SearchProducts(Criteria);
    Assert.IsTrue((Length(Products) > 0) and (Products[0].State.Key.ID = Draft.Lines[0].ProductID));
    Product := Products[0];
    Product.LabelName := 'Changed after issue';
    FAdmin.SaveProduct(Product);
    AfterSnapshot := VarToStr(Scalar(FObserver, 'select SNAPSHOT_JSON from ISSUED_LABEL where ID = :ID', [LabelID]));
    Assert.AreEqual(Snapshot, AfterSnapshot);
    Assert.AreEqual<Int64>(1, Int64(Scalar(FObserver, 'select count(*) from AUDIT_EVENT where EVENT_CODE = ''DISPATCH_ISSUED'' ' +
      'and CORRELATION_ID = :UUID', [UUIDText(Request.OperationID)])));
  finally
    Validator.OnFirst := nil;
    OtherService.Free;
    IssueService.Free;
  end;
end;

procedure TT03FirebirdTests.IssueReviewIsSupervisorOnlyAndStoresNothing;
var
  Draft: TDispatchDraft;
  Source, Denied: IDispatchIssueReviewSource;
  Contexts: TArray<TDispatchIssueContext>;
  Request: TDispatchIssueRequest;
  First, Second: TArray<TDispatchIssueCandidate>;
begin
  Draft := NewDraft(FOperator);
  Draft.PONumber := '0000000100';
  Draft.HasPODate := True;
  Draft.PODate := EncodeDate(2026, 12, 17);
  Draft := FOperator.SaveDraft(Draft);
  // The fixture gives nobody the setup list; migration 016 gives it to supervisors.
  Denied := CreateFireDACDispatchIssueReviewSource(FProfiles[taOperator], FCredentials);
  Assert.WillRaise(procedure begin Denied.ListContexts; end, EDispatchDraftError);
  Source := CreateFireDACDispatchIssueReviewSource(FProfiles[taSupervisor], FCredentials);
  Contexts := Source.ListContexts;
  Assert.AreEqual(1, Integer(Length(Contexts)));
  Assert.AreEqual<Int64>(SyntheticContext, Contexts[0].ContextID);
  Assert.AreEqual<Int64>(73003, Contexts[0].TemplateVersionID);
  Assert.AreEqual('T03 synthetic template', Contexts[0].TemplateName);
  Assert.AreEqual('T03 synthetic profile', Contexts[0].ProfileName);
  Assert.AreEqual(1, Contexts[0].ProfileRevision);
  Request := Default(TDispatchIssueRequest);
  Request.DraftID := Draft.DraftID;
  Request.DraftRevision := Draft.Revision;
  Request.ApprovedContextID := SyntheticContext;
  First := Source.ReadCandidates(Request);
  Assert.AreEqual(2, Integer(Length(First)));
  Assert.IsTrue(Length(First[1].LogoBytes) > 0);
  Assert.AreEqual(First[0].ProfileConfigJSON, First[1].ProfileConfigJSON);
  Second := Source.ReadCandidates(Request);
  Assert.AreEqual(First[1].FieldsHash, Second[1].FieldsHash);
  Assert.AreNotEqual(First[0].FieldsHash, First[1].FieldsHash);
  Assert.AreEqual<Int64>(0, Int64(Scalar(FObserver, 'select count(*) from ISSUE_OPERATION O join DISPATCH D ' +
    'on D.ID = O.DISPATCH_ID where D.REQUEST_UUID = :UUID', [UUIDText(Draft.DraftID)])));
  // A review keeps no lock, and a later edit makes the reviewed revision stale.
  Draft.Notes := 'Edited after review';
  Draft := FOperator.SaveDraft(Draft);
  Assert.WillRaise(procedure begin Source.ReadCandidates(Request); end, EDispatchDraftConflict);
end;

procedure TT03FirebirdTests.LabelSetupIsPublishedByAdministratorsOnly;
var
  Store: ILabelSetupStore;
  Source: IDispatchIssueReviewSource;
  Setup, Loaded: TLabelSetup;
  First, Second, Other: TPublishedLabelSetup;
  Operation: TGUID;
  Draft: TDispatchDraft;
  Request: TDispatchIssueRequest;
  Contexts: TArray<TDispatchIssueContext>;
  Layout: IDispatchIssueLayoutValidator;
  Issues: TDispatchIssueService;
  Validator: TSyntheticLayoutValidator;
  Before: Integer;
  Refuse, Accept: TLabelSetupCheck;
  Role: TT03Account;
  Direct: TFDConnection;

  function NewOperation: TGUID;
  begin
    CreateGUID(Result);
  end;

begin
  Assert.WillRaise(procedure begin CreateFireDACLabelSetupStore(FProfiles[taSupervisor], FCredentials); end,
    EMastersAccessDenied);
  // The database refuses the other roles even without the application's check.
  for Role in [taOperator, taSupervisor] do
  begin
    Direct := OpenFixture(Role, True);
    try
      Assert.WillRaiseDescendant(procedure begin Scalar(Direct, 'select count(*) from RL_LIST_LABEL_SETUPS_V1', []); end,
        EFDDBEngineException);
      Assert.WillRaiseDescendant(procedure begin Scalar(Direct, 'select count(*) from RL_LABEL_SETUP', []); end,
        EFDDBEngineException);
    finally
      Direct.Free;
    end;
  end;

  Store := CreateFireDACLabelSetupStore(FProfiles[taAdmin], FCredentials);
  Source := CreateFireDACDispatchIssueReviewSource(FProfiles[taSupervisor], FCredentials);
  Before := Length(Store.List);
  Accept :=
    procedure(const Stored: TPublishedLabelSetup; const StoredLogo: TBytes)
    begin
      // The previewed text and the text built by migration 017 must be the same.
      Assert.AreEqual(LabelTemplateJSON(Setup, Stored.Version), Stored.TemplateJSON);
      Assert.AreEqual(LabelStockJSON(Setup, ReadSlipStock(Stored.StockJSON).ProfileID), Stored.StockJSON);
      Assert.AreEqual(SHA256Bytes(Setup.LogoBytes), SHA256Bytes(StoredLogo));
    end;
  Refuse :=
    procedure(const Stored: TPublishedLabelSetup; const StoredLogo: TBytes)
    begin
      raise EMastersError.Create('Not what was previewed.');
    end;
  Setup := Default(TLabelSetup);
  Setup.Name := 'T03 published ' + Copy(GUIDToString(NewOperation), 2, 8);
  Setup.CompanyName := 'Radhe "Labels" \ ' + #$0930#$093E#$0927#$0947;
  Setup.LocationText := 'Rajkot, Gujarat';
  Setup.LogoBytes := SyntheticPreviewData.LogoBytes;
  Setup.FontFamily := 'Arial';
  Setup.FontCentiPt := 900;
  Setup.StrokeUm := 500;
  Setup.Host := 'T03-HOST';
  Setup.QueueName := '\\T03\No printer';
  Setup.Model := 'No printer';
  Setup.Media := 'GAP';
  Setup.ThermalMode := 'TRANSFER';
  Setup.WidthUm := 150500;
  Setup.HeightUm := 100000;
  Setup.GapUm := 3000;
  Setup.OffsetXUm := -250;
  Setup.DpiX := 203;
  Setup.DpiY := 300;
  Setup.MeasuredBy := 'Test';
  Setup.MeasuredOn := EncodeDate(2026, 12, 24);
  Setup.MeasureNote := 'Invented for a test';

  // A refusal after the insert leaves nothing behind.
  Operation := NewOperation;
  Assert.WillRaise(procedure begin Store.Publish(Operation, Setup, Refuse); end, EMastersError);
  Assert.AreEqual(Before, Integer(Length(Store.List)));

  First := Store.Publish(Operation, Setup, Accept);
  Assert.AreEqual(1, First.Version);
  Assert.IsTrue(First.Offered);
  Assert.AreEqual(203, First.Setup.DpiX);
  Assert.AreEqual(-250, First.Setup.OffsetXUm);
  // The same operation returns the same setup; other values under it are refused.
  Assert.AreEqual<Int64>(First.ContextID, Store.Publish(Operation, Setup, Accept).ContextID);
  Loaded := Setup;
  Loaded.WidthUm := 150000;
  Assert.WillRaiseDescendant(procedure begin Store.Publish(Operation, Loaded, Accept); end, EMastersError);
  Assert.AreEqual(Before + 1, Integer(Length(Store.List)));

  Draft := NewDraft(FOperator);
  Draft.PONumber := '0000000170';
  Draft.HasPODate := True;
  Draft.PODate := EncodeDate(2026, 12, 17);
  Draft := FOperator.SaveDraft(Draft);
  Request := Default(TDispatchIssueRequest);
  Request.DraftID := Draft.DraftID;
  Request.DraftRevision := Draft.Revision;
  Request.ApprovedContextID := First.ContextID;
  Assert.AreEqual(First.StockJSON, Source.ReadCandidates(Request)[0].ProfileConfigJSON);

  // A new version under the same name takes over; a setup under another name does not.
  Setup.HeightUm := 101000;
  Second := Store.Publish(NewOperation, Setup, Accept);
  Assert.AreEqual(2, Second.Version);
  Contexts := Source.ListContexts;
  Assert.AreEqual(2, Integer(Length(Contexts)));
  // A supervisor who chose version 1 before it was replaced can no longer issue with it.
  Validator := TSyntheticLayoutValidator.Create;
  Validator.AnySetup := True;
  Layout := Validator;
  Issues := TDispatchIssueService.Create(FSupervisor,
    CreateFireDACDispatchIssueStore(FProfiles[taSupervisor], FCredentials), Layout);
  try
    Request := Issues.Prepare(Draft, First.ContextID);
    Assert.WillRaise(procedure begin Issues.Issue(Request); end, EDispatchDraftConflict);
    Assert.AreEqual('DRAFT', Trim(VarToStr(Scalar(FObserver,
      'select STATE_CODE from DISPATCH where REQUEST_UUID = :UUID', [UUIDText(Draft.DraftID)]))));
    Request := Issues.Prepare(Draft, Second.ContextID);
    Assert.AreEqual<Int64>(2, Issues.Issue(Request).LabelCount);
  finally
    Issues.Free;
  end;
  Setup.Name := Setup.Name + ' B';
  Other := Store.Publish(NewOperation, Setup, Accept);
  Assert.AreEqual(1, Other.Version);
  Assert.AreEqual(3, Integer(Length(Source.ListContexts)));
  Assert.AreEqual(SHA256Bytes(Setup.LogoBytes), SHA256Bytes(Store.ReadLogo(Other.ContextID)));

  Store.Close(Second.ContextID);
  Store.Close(Other.ContextID);
  Assert.WillRaise(procedure begin Store.Close(Second.ContextID); end, EMastersConflict);
  // Printing requires exactly this of an issued label, so stopping a setup must not change it.
  Assert.AreEqual<Int64>(2, Int64(Scalar(FObserver, 'select count(*) from ISSUED_LABEL L ' +
    'join RL_ISSUE_CONTEXT_SNAPSHOT S on S.ISSUE_ID = L.ISSUE_ID ' +
    'join RL_ISSUE_CONTEXT C on C.ID = S.CONTEXT_ID and C.ACTIVE = 1 and C.APPROVAL_HASH = S.APPROVAL_HASH ' +
    'join PRINTER_PROFILE P on P.ID = C.PROFILE_ID and P.REVISION = C.PROFILE_REVISION ' +
    'where S.CONTEXT_ID = :ID', [Second.ContextID])));
  Assert.AreEqual(1, Integer(Length(Source.ListContexts)));
  Assert.AreEqual(Before + 3, Integer(Length(Store.List)));
end;

procedure TT03FirebirdTests.WorkbookImportIsSavedOnceAndWhole;
var
  Store: IDispatchImportStore;
  Service: TDispatchImportService;
  Plan: TImportPlan;
  Table: TImportTable;
  Request, Second, Broken: TImportRequest;
  Numbers, Again: TArray<string>;
  Hash: string;
  Group: TImportGroup;
  Loaded: TDispatchDraft;
  Before, Batches: Int64;

  procedure AddMasters;
  var
    Customer: TCustomerMaster;
    Address: TDeliveryAddressMaster;
    Product: TProductMaster;
    Name: string;
  begin
    Customer := Default(TCustomerMaster);
    Customer.State.Active := True;
    Customer.Code := 'T03-IMPORT';
    Customer.Name := 'Example Customer Ltd';
    Address := Default(TDeliveryAddressMaster);
    Address.State.Active := True;
    Address.CustomerID := FAdmin.SaveCustomer(Customer).ID;
    Address.AddressText := 'Plot 1, Example Estate' + #13#10 + 'Example Town';
    FAdmin.SaveDeliveryAddress(Address);
    for Name in TArray<string>.Create('203270 SAMPLE 250ML', '205901 SAMPLE GRANDE BOX', '206367 SAMPLE BOX LABEL',
      '205703 SAMPLE 505 - 100ML', '203074 SAMPLE BOX LABEL') do
    begin
      Product := Default(TProductMaster);
      Product.State.Active := True;
      Product.Code := Copy(Name, 1, 6);
      Product.LabelName := Copy(Name, 8, 100);
      FAdmin.SaveProduct(Product);
    end;
  end;

  function NewPlan: TImportPlan;
  var
    Names: TArray<TImportName>;
    Name: TImportName;
  begin
    Result := TImportPlan.Create(Table, SuggestImportOptions(Table), FOperator.Limits);
    try
      Names := Service.Match(Result.Names);
      for Name in Names do if Name.Kind = mkCustomer then Result.SetName(Name);
      for Name in Names do if Name.Kind <> mkCustomer then Result.SetName(Name);
      Result.Check;
    except
      Result.Free;
      raise;
    end;
  end;

  function Count(const SQL: string): Int64;
  begin
    if FObserver.InTransaction then FObserver.Commit;
    Result := Scalar(FObserver, SQL, []);
  end;

begin
  Assert.WillRaise(procedure begin CreateFireDACDispatchImportStore(FProfiles[taAdmin], FCredentials, FOperator.Limits); end,
    EMastersAccessDenied);
  AddMasters;
  Table := OpenXlsx(SourceWorkbook).ReadSheet(0);
  Hash := SHA256Bytes(SourceWorkbook);
  Store := CreateFireDACDispatchImportStore(FProfiles[taOperator], FCredentials, FOperator.Limits);
  Plan := nil;
  Service := TDispatchImportService.Create(CreateFireDACDispatchDraftService(FProfiles[taOperator], FCredentials), Store);
  try
    Plan := NewPlan;
    for Group in Plan.Groups do
      if Group.HasPartialQuestion then Plan.DecidePartial(Group, pdPartialRolls);
    Plan.Groups[4].Selected := False;
    Assert.AreEqual(0, Integer(Length(Store.FindEarlier(Hash))));
    Request := Plan.BuildRequest(Hash, 'Marks ' + #$0915 + '.xlsx', 'Sheet1', False);
    Before := Count('select count(*) from DISPATCH');
    Batches := Count('select count(*) from IMPORT_BATCH');

    // A failure in the last draft leaves nothing of the import behind.
    Broken := Request;
    Broken.Drafts := Copy(Request.Drafts) + [CloneDispatchDraft(Request.Drafts[0])];
    Broken.Drafts[1].DraftID := TGUID.NewGuid;
    SetLength(Broken.Drafts[1].Lines, 1);
    Broken.Drafts[1].Lines[0].LineID := TGUID.NewGuid;
    Broken.Drafts[1].Lines[0].ProductRevision := 99;
    Assert.WillRaise(procedure begin Store.Commit(Broken); end, EMastersConflict);
    // So does a row that names a box the draft does not have.
    Broken := Request;
    Broken.Rows := Copy(Request.Rows);
    Broken.Rows[20].BoxNo := 9;
    Assert.WillRaise(procedure begin Store.Commit(Broken); end, EMastersConflict);
    Assert.AreEqual(Before, Count('select count(*) from DISPATCH'));
    Assert.AreEqual(Batches, Count('select count(*) from IMPORT_BATCH'));
    Assert.AreEqual(0, Integer(Length(Store.FindEarlier(Hash))));

    Numbers := Store.Commit(Request);
    Assert.AreEqual(1, Integer(Length(Numbers)));
    Assert.IsTrue(Numbers[0].StartsWith('D-'));
    // Repeating the same request answers from the first one.
    Again := Store.Commit(Request);
    Assert.AreEqual(Numbers[0], Again[0]);
    Assert.AreEqual(Before + 1, Count('select count(*) from DISPATCH'));
    Assert.AreEqual<Int64>(26, Count('select count(*) from IMPORT_ROW R join IMPORT_BATCH B on B.ID = R.BATCH_ID ' +
      'where B.SOURCE_HASH = ''' + Hash + ''''));
    Assert.AreEqual<Int64>(21, Count('select count(*) from IMPORT_ROW R join DISPATCH_ITEM I on I.LINE_UUID = R.LINE_UUID ' +
      'join DISPATCH_BOX B on B.ITEM_ID = I.ID and B.BOX_NO = R.BOX_NO where R.STATUS_CODE = ''IMPORTED'''));
    Assert.AreEqual<Int64>(5, Count('select count(*) from IMPORT_ROW where STATUS_CODE = ''NOT_SELECTED'' and ' +
      'DISPATCH_UUID is null and ISSUE_TEXT containing ''all box 1 of 2'''));
    Assert.AreEqual<Int64>(1, Count('select count(*) from IMPORT_BATCH where SOURCE_NAME = ''Marks ' + #$0915 + '.xlsx'''));
    Assert.AreEqual<Int64>(1, Count('select count(*) from IMPORT_ROW where SOURCE_ROW = 2 and RAW_JSON containing ''5400094336'' ' +
      'and NORMALIZED_JSON containing ''2026-11-05'''));

    Assert.IsTrue(FOperator.TryLoadDraft(Request.Drafts[0].DraftID, Loaded));
    Assert.AreEqual(Numbers[0], Loaded.DispatchNumber);
    Assert.AreEqual('5400094336', Loaded.PONumber);
    Assert.IsTrue(Loaded.PODate = EncodeDate(2026, 10, 27));
    Assert.IsTrue(Loaded.DispatchDate = EncodeDate(2026, 11, 5));
    Assert.AreEqual(4, Integer(Length(Loaded.Lines)));
    Assert.AreEqual<Int64>(100500, Loaded.Lines[0].Quantity);
    Assert.AreEqual(17, Integer(Length(Loaded.Lines[0].Boxes)));
    Assert.IsTrue(Loaded.Lines[3].Boxes[0].Components[2].IsPartialRoll);
    FOperator.ValidatePackedDraft(Loaded);
    // The draft stays a normal draft: lines and boxes can still be removed.
    SetLength(Loaded.Lines, 1);
    SetLength(Loaded.Lines[0].Boxes, 2);
    Loaded.Lines[0].Quantity := 12000;
    Assert.AreEqual(2, FOperator.SaveDraft(Loaded).Revision);

    // The same file needs an explicit decision, for every person.
    Second := Plan.BuildRequest(Hash, 'Copy.xlsx', 'Sheet1', False);
    Assert.WillRaise(procedure begin Store.Commit(Second); end, EMastersDuplicate);
    Assert.WillRaise(
      procedure
      begin
        CreateFireDACDispatchImportStore(FProfiles[taSupervisor], FCredentials, FOperator.Limits).Commit(Second);
      end, EMastersDuplicate);
    Assert.AreEqual(1, Integer(Length(Store.FindEarlier(Hash))));
    Assert.AreEqual(21, Store.FindEarlier(Hash)[0].RowCount);
    Second.AllowRepeat := True;
    Assert.AreNotEqual(Numbers[0], Store.Commit(Second)[0]);
    Assert.AreEqual(2, Integer(Length(Store.FindEarlier(Hash))));
    // Other content under a used identity is refused.
    Second.SourceName := 'Other.xlsx';
    Assert.WillRaise(procedure begin Store.Commit(Second); end, EMastersConflict);
    Assert.AreEqual(Before + 2, Count('select count(*) from DISPATCH'));
  finally
    Plan.Free;
    Service.Free;
  end;
end;

procedure TT03FirebirdTests.AssertLateIssueRollback(const Request: TDispatchIssueRequest);
var
  Native: TFDConnection;
  Candidates, Stage: TFDQuery;
  Command: TFDStoredProc;
  Count, Index: Integer;
  Denied: Boolean;
begin
  Native := OpenFixture(taOperator, False);
  Candidates := nil;
  Stage := nil;
  Command := nil;
  try
    StartTransaction(Native);
    Candidates := TFDQuery.Create(nil);
    Stage := TFDQuery.Create(nil);
    Candidates.Connection := Native;
    Candidates.SQL.Text := 'select BOX_ID,FIELDS_HASH from RL_ISSUE_CANDIDATES(:UUID,:REV,:CONTEXT_ID)';
    Candidates.ParamByName('UUID').AsString := UUIDText(Request.DraftID);
    Candidates.ParamByName('REV').AsInteger := Request.DraftRevision;
    Candidates.ParamByName('CONTEXT_ID').AsLargeInt := Request.ApprovedContextID;
    Stage.Connection := Native;
    Stage.SQL.Text := 'insert into RL_STAGE_ISSUE_PROOF (BOX_ID,FIELDS_HASH,PROOF_BYTES) values (:ID,:HASH,x''010203'')';
    Candidates.Open;
    Count := 0;
    while not Candidates.Eof do
    begin
      Inc(Count);
      Stage.ParamByName('ID').AsLargeInt := Candidates.FieldByName('BOX_ID').AsLargeInt;
      if Count = 1 then Stage.ParamByName('HASH').AsString := Candidates.FieldByName('FIELDS_HASH').AsString
      else Stage.ParamByName('HASH').AsString := StringOfChar('0', 64);
      Stage.ExecSQL;
      Candidates.Next;
    end;
    Candidates.Close;
    Assert.AreEqual(2, Count);
    Command := TFDStoredProc.Create(nil);
    Command.Connection := Native;
    Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
    Command.StoredProcName := 'RL_ISSUE_DISPATCH';
    Command.Prepare;
    Command.ParamByName('P_DRAFT_UUID').AsString := UUIDText(Request.DraftID);
    Command.ParamByName('P_REVISION').AsInteger := Request.DraftRevision;
    Command.ParamByName('P_OP_UUID').AsString := UUIDText(Request.OperationID);
    Command.ParamByName('P_CONTEXT_ID').AsLargeInt := Request.ApprovedContextID;
    Denied := False;
    try
      Command.ExecProc;
    except
      on E: EFDDBEngineException do
        for Index := 0 to E.ErrorCount - 1 do
          Denied := Denied or (Pos('RL_INVALID_INPUT', UpperCase(E.Errors[Index].Message)) > 0);
    end;
    Assert.IsTrue(Denied, 'A changed proof digest on the second box must reject the complete issue.');
    Native.Commit;
    Assert.AreEqual<Int64>(0, Int64(Scalar(FObserver, 'select count(*) from ISSUE_OPERATION where OP_UUID = :UUID',
      [UUIDText(Request.OperationID)])));
    Assert.AreEqual<Int64>(0, Int64(Scalar(FObserver, 'select count(*) from AUDIT_EVENT where EVENT_CODE = ''DISPATCH_ISSUED'' ' +
      'and CORRELATION_ID = :UUID', [UUIDText(Request.OperationID)])));
    Assert.AreEqual('DRAFT', Trim(VarToStr(Scalar(FObserver,
      'select STATE_CODE from DISPATCH where REQUEST_UUID = :UUID', [UUIDText(Request.DraftID)]))));
  finally
    Command.Free;
    Stage.Free;
    Candidates.Free;
    if Native.InTransaction then Native.Rollback;
    Native.Free;
  end;
end;

function ExactDispatch(Service: TDispatchWorkflowService; const DraftID: TGUID): TDispatchListRow;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.ExactUUID := DraftID;
  Rows := Service.Search(Criteria);
  Assert.AreEqual(1, Integer(Length(Rows)));
  Result := Rows[0];
end;

procedure TT03FirebirdTests.IssuedProofReadIsScopedAndReadOnly;
var
  Draft, OtherDraft: TDispatchDraft;
  Service: TDispatchIssueService;
  Layout: IDispatchIssueLayoutValidator;
  Reader, SupervisorReader: IIssuedSlipReader;
  Items: TArray<TIssuedSlipItem>;
  Snapshot: TIssuedSlipSnapshot;
  Receipt: TDispatchIssueReceipt;
  Admin: TFDConnection;
begin
  Reader := CreateFireDACIssuedSlipReader(FProfiles[taOperator], FCredentials);
  SupervisorReader := CreateFireDACIssuedSlipReader(FProfiles[taSupervisor], FCredentials);
  Draft := NewDraft(FOperator);
  Draft.PONumber := '000001';
  Draft.HasPODate := True;
  Draft.PODate := EncodeDate(2026, 12, 17);
  Draft := FOperator.SaveDraft(Draft);
  Assert.AreEqual(0, Integer(Length(Reader.ListItems(Draft.DraftID))));

  Layout := TSyntheticLayoutValidator.Create;
  Service := TDispatchIssueService.Create(FOperator,
    CreateFireDACDispatchIssueStore(FProfiles[taOperator], FCredentials), Layout);
  try
    Receipt := Service.Issue(Service.Prepare(Draft, SyntheticContext));
  finally
    Service.Free;
  end;
  Items := Reader.ListItems(Draft.DraftID);
  Assert.AreEqual(2, Integer(Length(Items)));
  Assert.AreEqual(1, Items[0].BoxCount);
  Assert.AreEqual(1, Items[1].BoxCount);
  Assert.IsTrue(Items[0].ItemID <> Items[1].ItemID);
  Snapshot := SupervisorReader.ReadBox(Draft.DraftID, Items[0].ItemID, 1);
  Assert.IsTrue(Snapshot.LabelID > 0);
  Assert.AreEqual<Int64>(73003, Snapshot.TemplateVersionID);
  Assert.AreEqual<Int64>(73004, Snapshot.ProfileID);
  Assert.AreEqual(1, Snapshot.ProfileRevision);
  Assert.IsTrue(Pos('"poNo":"000001"', Snapshot.FieldsJSON) > 0);
  Assert.AreEqual(3, Integer(Length(Snapshot.ProofBytes)));
  Assert.AreEqual(64, Integer(Length(Snapshot.ProofSHA256)));
  OtherDraft := NewDraft(FOperator);
  OtherDraft := FOperator.SaveDraft(OtherDraft);
  Assert.WillRaise(procedure begin Reader.ReadBox(OtherDraft.DraftID, Items[0].ItemID, 1); end,
    EIssuedSlipMissingProof);
  Assert.WillRaise(procedure begin Reader.ReadBox(Draft.DraftID, Items[0].ItemID, 3); end,
    EIssuedSlipMissingProof);

  Admin := OpenFixture(taAdmin, True);
  try
    Assert.WillRaiseDescendant(procedure begin Scalar(Admin,
      'select count(*) from RL_LIST_ISSUED_SLIP_ITEMS(:UUID)', [UUIDText(Draft.DraftID)]); end,
      EFDDBEngineException);
  finally
    Admin.Free;
  end;
  Assert.AreEqual<Int64>(Receipt.LabelCount, Int64(Scalar(FObserver,
    'select count(*) from ISSUED_LABEL where ISSUE_ID = :ID', [Receipt.IssueID])));
end;

procedure TT03FirebirdTests.DispatchListAndDraftCancellation;
var
  OperatorWorkflow, SupervisorWorkflow: TDispatchWorkflowService;
  Draft, Other, Loaded: TDispatchDraft;
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
  Row: TDispatchListRow;
  Request, Changed: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
  GroupPO: string;
  Locking: TFDConnection;
begin
  OperatorWorkflow := CreateFireDACDispatchWorkflowService(FProfiles[taOperator], FCredentials, nil);
  SupervisorWorkflow := nil;
  try
    SupervisorWorkflow := CreateFireDACDispatchWorkflowService(FProfiles[taSupervisor], FCredentials, nil);
    Draft := NewDraft(FOperator);
    GroupPO := '000-' + UUIDText(Draft.DraftID);
    Draft.PONumber := GroupPO + '-A';
    Draft := FOperator.SaveDraft(Draft);
    Other := NewDraft(FOperator);
    Other.PONumber := GroupPO + '-B';
    Other := FOperator.SaveDraft(Other);
    Criteria := Default(TDispatchSearchCriteria);
    Criteria.HasFromDate := True;
    Criteria.HasToDate := True;
    Criteria.FromDate := Draft.DispatchDate;
    Criteria.ToDate := Draft.DispatchDate;
    Criteria.Customer := 'T03-' + UUIDText(Draft.DraftID);
    Criteria.PONumber := GroupPO;
    Criteria.Product := Draft.Lines[0].ProductCode;
    Criteria.State := dsDraft;
    Rows := OperatorWorkflow.Search(Criteria);
    Assert.AreEqual(1, Integer(Length(Rows)));
    Assert.IsTrue(IsEqualGUID(Draft.DraftID, Rows[0].DraftID));
    Assert.AreEqual(Draft.PONumber, Rows[0].PONumber);
    Assert.IsFalse(Rows[0].HasPODate);
    Criteria.Customer := '';
    Criteria.Product := '';
    Rows := OperatorWorkflow.Search(Criteria);
    Assert.AreEqual(2, Integer(Length(Rows)));
    Assert.IsTrue(Rows[0].ID > Rows[1].ID);
    Criteria.BeforeID := Rows[0].ID;
    Rows := OperatorWorkflow.Search(Criteria);
    Assert.AreEqual(1, Integer(Length(Rows)));
    Assert.IsTrue(IsEqualGUID(Rows[0].DraftID, Draft.DraftID));
    Row := ExactDispatch(OperatorWorkflow, Draft.DraftID);
    Request := SupervisorWorkflow.Prepare(Row, dtCancel, 'Synthetic cancellation');
    // The operator can see all states and cannot execute the supervisor command.
    Assert.WillRaise(procedure begin OperatorWorkflow.Apply(Request); end, EDispatchDraftError);
    Receipt := SupervisorWorkflow.Resolve(Request);
    Assert.IsFalse(Receipt.Committed);
    Assert.IsTrue(Receipt.State = dsDraft);
    Draft.Notes := 'Winning draft edit';
    Draft := FOperator.SaveDraft(Draft);
    Assert.WillRaise(procedure begin SupervisorWorkflow.Apply(Request); end, EDispatchDraftConflict);
    Row := ExactDispatch(OperatorWorkflow, Draft.DraftID);
    Request := SupervisorWorkflow.Prepare(Row, dtCancel, 'Synthetic cancellation');
    Locking := OpenFixture(taOwner, False);
    try
      StartTransaction(Locking);
      Scalar(Locking, 'select ID from DISPATCH where REQUEST_UUID = :UUID with lock', [UUIDText(Draft.DraftID)]);
      Assert.WillRaise(procedure begin SupervisorWorkflow.Apply(Request); end, EDispatchDraftConflict);
      Locking.Rollback;
    finally
      Locking.Free;
    end;
    Receipt := SupervisorWorkflow.Apply(Request);
    Assert.IsTrue(Receipt.Committed and (Receipt.State = dsCancelled));
    Assert.AreEqual(Draft.Revision + 1, Receipt.Revision);
    Receipt := SupervisorWorkflow.Resolve(Request);
    Assert.IsTrue(Receipt.Committed and (Receipt.State = dsCancelled));
    Receipt := SupervisorWorkflow.Apply(Request);
    Assert.AreEqual(Draft.Revision + 1, Receipt.Revision);
    Changed := Request;
    Changed.Reason := 'Different reason';
    Assert.WillRaise(procedure begin SupervisorWorkflow.Apply(Changed); end, EDispatchDraftConflict);
    Assert.IsFalse(FOperator.TryLoadDraft(Draft.DraftID, Loaded));
    Row := ExactDispatch(OperatorWorkflow, Draft.DraftID);
    Assert.IsTrue(Row.State = dsCancelled);
    Assert.AreEqual('Synthetic cancellation', Row.CancellationReason);
    Criteria.BeforeID := 0;
    Criteria.State := dsCancelled;
    Rows := OperatorWorkflow.Search(Criteria);
    Assert.AreEqual(1, Integer(Length(Rows)));
    Assert.IsTrue(IsEqualGUID(Rows[0].DraftID, Draft.DraftID));
    Assert.AreEqual<Int64>(2, Int64(Scalar(FObserver, 'select count(*) from DISPATCH_ITEM where DISPATCH_ID = :ID', [Row.ID])));
    Assert.AreEqual<Int64>(1, Int64(Scalar(FObserver, 'select count(*) from AUDIT_EVENT where EVENT_CODE = ''DISPATCH_CANCELLED'' ' +
      'and CORRELATION_ID = :UUID', [UUIDText(Request.OperationID)])));
    Assert.AreEqual<Int64>(0, Int64(Scalar(FObserver, 'select count(*) from RDB$USER_PRIVILEGES where ' +
      'RDB$USER = ''RL_SUPERVISOR'' and RDB$RELATION_NAME = ''RL_CANCEL_DRAFT'' and RDB$PRIVILEGE = ''X''', [])));
  finally
    SupervisorWorkflow.Free;
    OperatorWorkflow.Free;
  end;
end;

procedure TT03FirebirdTests.IssuedCancellationAndClosurePreserveHistory;
var
  Workflow: TDispatchWorkflowService;
  IssueService: TDispatchIssueService;
  Layout: IDispatchIssueLayoutValidator;
  First, Second: TDispatchDraft;
  IssueRequest: TDispatchIssueRequest;
  FirstIssue, SecondIssue, Replay: TDispatchIssueReceipt;
  Row: TDispatchListRow;
  Request: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
  Owner: TFDConnection;
  Query: TFDQuery;
  JobUUID: TGUID;
  LabelID, JobID, AttemptID: Int64;
  Snapshot, ProofHash: string;
begin
  Workflow := CreateFireDACDispatchWorkflowService(FProfiles[taSupervisor], FCredentials, nil);
  IssueService := nil;
  Layout := TSyntheticLayoutValidator.Create;
  try
    IssueService := TDispatchIssueService.Create(FOperator,
      CreateFireDACDispatchIssueStore(FProfiles[taOperator], FCredentials), Layout);
    First := NewDraft(FOperator);
    First.HasPODate := True;
    First.PODate := EncodeDate(2026,12,17);
    First.PONumber := '000-CLOSE';
    First := FOperator.SaveDraft(First);
    IssueRequest := IssueService.Prepare(First, SyntheticContext);
    FirstIssue := IssueService.Issue(IssueRequest);
    Row := ExactDispatch(Workflow, First.DraftID);
    Assert.IsTrue(Row.HasIssue and (Row.State = dsIssued));
    Request := Workflow.Prepare(Row, dtClose, '');
    Receipt := Workflow.Apply(Request);
    Assert.IsTrue(Receipt.Committed and (Receipt.State = dsClosed));
    Receipt := Workflow.Apply(Request);
    Assert.IsTrue(Receipt.State = dsClosed);
    Assert.IsTrue(IssueService.TryResolve(IssueRequest, Replay));
    Assert.AreEqual<Int64>(FirstIssue.IssueID, Replay.IssueID);
    Row := ExactDispatch(Workflow, First.DraftID);
    Assert.IsFalse(CanTransition(Row, dtCancel));
    Assert.AreEqual<Int64>(2, Int64(Scalar(FObserver, 'select count(*) from ISSUED_LABEL where ISSUE_ID = :ID', [FirstIssue.IssueID])));

    Second := NewDraft(FOperator);
    Second.HasPODate := True;
    Second.PODate := EncodeDate(2026,12,17);
    Second.PONumber := '000-CANCEL';
    Second := FOperator.SaveDraft(Second);
    IssueRequest := IssueService.Prepare(Second, SyntheticContext);
    SecondIssue := IssueService.Issue(IssueRequest);
    LabelID := Int64(Scalar(FObserver, 'select min(ID) from ISSUED_LABEL where ISSUE_ID = :ID', [SecondIssue.IssueID]));
    Snapshot := VarToStr(Scalar(FObserver, 'select SNAPSHOT_JSON from ISSUED_LABEL where ID = :ID', [LabelID]));
    ProofHash := VarToStr(Scalar(FObserver, 'select PROOF_HASH from ISSUED_LABEL where ID = :ID', [LabelID]));
    // Existing terminal print facts are synthesized on the dedicated fixture.
    // There is no spooler, printer, agent or claim operation in this case.
    JobUUID := Default(TGUID);
    Assert.AreEqual(0, CreateGUID(JobUUID));
    Owner := OpenFixture(taOwner, False);
    try
      StartTransaction(Owner);
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Owner;
        Query.SQL.Text := 'insert into PRINT_JOB (REQUEST_UUID,REQUESTED_BY,REQUESTED_UTC,PROFILE_JSON,STATE_CODE) ' +
          'select :UUID,ISSUED_BY,ISSUED_UTC,''{}'',''COMPLETE'' from ISSUE_OPERATION where ID = :ISSUE_ID';
        Query.ParamByName('UUID').AsString := UUIDText(JobUUID);
        Query.ParamByName('ISSUE_ID').AsLargeInt := SecondIssue.IssueID;
        Query.ExecSQL;
        JobID := Int64(Scalar(Owner, 'select ID from PRINT_JOB where REQUEST_UUID = :UUID', [UUIDText(JobUUID)]));
        Query.SQL.Text := 'insert into PRINT_JOB_ITEM (JOB_ID,LABEL_ID,COPY_NO) values (:JOB_ID,:LABEL_ID,1)';
        Query.ParamByName('JOB_ID').AsLargeInt := JobID;
        Query.ParamByName('LABEL_ID').AsLargeInt := LabelID;
        Query.ExecSQL;
        Query.SQL.Text := 'insert into PRINT_ATTEMPT (JOB_ITEM_ID,ATTEMPT_NO,STATE_CODE,UPDATED_UTC) ' +
          'select ID,1,''SUBMITTED'',TIMESTAMP ''2026-12-18 00:00:00'' from PRINT_JOB_ITEM where JOB_ID = :JOB_ID';
        Query.ParamByName('JOB_ID').AsLargeInt := JobID;
        Query.ExecSQL;
        Owner.Commit;
      finally
        Query.Free;
      end;
    finally
      if Owner.InTransaction then Owner.Rollback;
      Owner.Free;
    end;
    AttemptID := Int64(Scalar(FObserver, 'select A.ID from PRINT_ATTEMPT A join PRINT_JOB_ITEM I on I.ID=A.JOB_ITEM_ID ' +
      'where I.JOB_ID=:ID', [JobID]));
    Row := ExactDispatch(Workflow, Second.DraftID);
    Request := Workflow.Prepare(Row, dtCancel, 'Synthetic issued cancellation');
    Receipt := Workflow.Apply(Request);
    Assert.IsTrue(Receipt.Committed and (Receipt.State = dsCancelled));
    Row := ExactDispatch(Workflow, Second.DraftID);
    Assert.AreEqual('Synthetic issued cancellation', Row.CancellationReason);
    Assert.IsTrue(Row.HasIssue);
    Assert.AreEqual(Snapshot, VarToStr(Scalar(FObserver, 'select SNAPSHOT_JSON from ISSUED_LABEL where ID = :ID', [LabelID])));
    Assert.AreEqual(ProofHash, VarToStr(Scalar(FObserver, 'select PROOF_HASH from ISSUED_LABEL where ID = :ID', [LabelID])));
    Assert.AreEqual('SUBMITTED', Trim(VarToStr(Scalar(FObserver, 'select STATE_CODE from PRINT_ATTEMPT where ID=:ID', [AttemptID]))));
    Assert.AreEqual('COMPLETE', Trim(VarToStr(Scalar(FObserver, 'select STATE_CODE from PRINT_JOB where ID=:ID', [JobID]))));
    Assert.IsTrue(IssueService.TryResolve(IssueRequest, Replay));
    Assert.AreEqual<Int64>(SecondIssue.IssueID, Replay.IssueID);
  finally
    IssueService.Free;
    Workflow.Free;
  end;
end;

end.

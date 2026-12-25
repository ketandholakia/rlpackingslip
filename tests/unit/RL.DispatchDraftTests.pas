unit RL.DispatchDraftTests;

interface

uses
  DUnitX.TestFramework,
  RL.DispatchDrafts,
  RL.DispatchEditor,
  RL.DispatchIssue,
  RL.Masters;

type
  [TestFixture]
  TDispatchDraftTests = class
  private
    FMasters: IMastersOperations;
    FStore: IDispatchDraftStore;
    FService: TDispatchDraftService;
    FEditor: TDispatchEditor;
    function NewDraftWithLine: TDispatchDraft;
    function StartEditorWithLine: TGUID;
  public
    [Setup] procedure SetUp;
    [TearDown] procedure TearDown;
    [Test] procedure RepeatedProductsKeepDistinctIdentitiesAcrossReorder;
    [Test] procedure LookupsUseActiveScopeAndExactProductIdentity;
    [Test] procedure PackingDefaultIsTheExactActiveProfile;
    [Test] procedure RejectsUnavailableProductAndWrongAddressBeforeWriting;
    [Test] procedure DraftSavesCheckRevisionAndEditableState;
    [Test] procedure RejectsDuplicateLineIDsAndInvalidDates;
    [Test] procedure InvalidPackingPreventsTheWholeSave;
    [Test] procedure CopiesNestedPackingOnSaveAndLoad;
    [Test] procedure AnUnconfirmedCommitIsNotRetried;
    [Test] procedure HeaderAndLineChangesPreserveIdentityAndOwnPacking;
    [Test] procedure ReplacingPackingRequiresFreshConfirmation;
    [Test] procedure ConflictedEditorPreservesChangesUntilReload;
    [Test] procedure UnknownEditorCommitRequiresReconciliation;
    [Test] procedure PackedIssueDraftRequiresSavedCompletePacking;
    [Test] procedure EditorAppliesBoundsAndDiscardConfirmation;
    [Test] procedure RejectsInvalidTextAndClearingRequiresConfirmation;
    [Test] procedure EditorRejectsOverlongPackingText;
    [Test] procedure AutomaticDispatchNumberAndRequiredIssuePO;
    [Test] procedure CorrectionUsesNewIdentityAndPreservesReason;
    [Test] procedure IssueTokenReplayAndUnknownCommit;
    [Test] procedure UntouchedNewDraftHasNoWorkToLose;
    [Test] procedure EnteredDraftHasWorkToLoseUntilSaved;
    [Test] procedure NextStepFollowsTheScreenOrder;
    [Test] procedure NextStepNamesTheUnpackedProduct;
  end;

implementation

uses
  System.SysUtils,
  RL.PackingPlanner;

const
  CustomerID: Int64 = 12;
  AddressID: Int64 = 24;
  ProductID: Int64 = 41;

type
  TTestMasters = class(TInterfacedObject, IMastersOperations)
  public
    LastCriteria: TMasterSearch;
    LastCustomerID: Int64;
    AddressOwner: Int64;
    ProductActive: Boolean;
    PreferredProfileID: Int64;
    Profiles: TArray<TPackingProfileMaster>;
    function SaveCompany(Value: TCompanyMaster): TMasterKey;
    function SaveCustomer(Value: TCustomerMaster): TMasterKey;
    function SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
    function SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
    function SaveProduct(Value: TProductMaster): TMasterKey;
    function SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
    function SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
    function SearchDeliveryAddresses(CustomerID: Int64;
      Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
    function SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
    function SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
  end;

  TTestDraftStore = class(TInterfacedObject, IDispatchDraftStore)
  public
    Stored: TDispatchDraft;
    Editable: Boolean;
    UnconfirmedCommit: Boolean;
    Attempts: Integer;
    Commits: Integer;
    function TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
    function TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
      out DispatchNumber: string): Boolean;
    function TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
      out Draft: TDispatchDraft): Boolean;
  end;

  TTestIssueValidator = class(TInterfacedObject, IDispatchIssueLayoutValidator)
  public
    function ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
  end;

  TTestIssueStore = class(TInterfacedObject, IDispatchIssueStore)
  public
    Attempts: Integer;
    Unknown: Boolean;
    SavedRequest: TDispatchIssueRequest;
    SavedReceipt: TDispatchIssueReceipt;
    function TryResolveIssue(const Request: TDispatchIssueRequest; out Receipt: TDispatchIssueReceipt): Boolean;
    function CommitIssue(const Request: TDispatchIssueRequest;
      const Validator: IDispatchIssueLayoutValidator): TDispatchIssueReceipt;
  end;

function TTestIssueValidator.ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
begin
  Result := TBytes.Create(1);
end;

function TTestIssueStore.TryResolveIssue(const Request: TDispatchIssueRequest; out Receipt: TDispatchIssueReceipt): Boolean;
begin
  Receipt := Default(TDispatchIssueReceipt);
  Result := (SavedReceipt.IssueID > 0) and IsEqualGUID(Request.OperationID, SavedRequest.OperationID);
  if Result then
  begin
    if not IsEqualGUID(Request.DraftID, SavedRequest.DraftID) or (Request.DraftRevision <> SavedRequest.DraftRevision) or
       (Request.ApprovedContextID <> SavedRequest.ApprovedContextID) then
      raise EDispatchDraftConflict.Create('Issue token mismatch.');
    Receipt := SavedReceipt;
  end;
end;

function TTestIssueStore.CommitIssue(const Request: TDispatchIssueRequest;
  const Validator: IDispatchIssueLayoutValidator): TDispatchIssueReceipt;
begin
  Inc(Attempts);
  SavedRequest := Request;
  SavedReceipt.IssueID := 19;
  SavedReceipt.LabelCount := 1;
  if Unknown then raise EDispatchDraftCommitUnknown.Create('Issue acknowledgement lost.');
  Result := SavedReceipt;
end;

function TTestMasters.SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
var
  Row: TCustomerMaster;
begin
  LastCriteria := Criteria;
  if Criteria.AfterID >= CustomerID then
    Exit(nil);
  Row := Default(TCustomerMaster);
  Row.State.Active := True;
  Row.State.Key.ID := CustomerID;
  Row.State.Key.Revision := 1;
  Row.Code := 'C-12';
  Result := [Row];
end;

function TTestMasters.SearchDeliveryAddresses(CustomerID: Int64;
  Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
var
  Row: TDeliveryAddressMaster;
begin
  LastCriteria := Criteria;
  LastCustomerID := CustomerID;
  if Criteria.AfterID >= AddressID then
    Exit(nil);
  Row := Default(TDeliveryAddressMaster);
  Row.State.Active := True;
  Row.State.Key.ID := AddressID;
  Row.State.Key.Revision := 1;
  Row.CustomerID := AddressOwner;
  Result := [Row];
end;

function TTestMasters.SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
var
  Row: TProductMaster;
begin
  LastCriteria := Criteria;
  if (Criteria.AfterID >= ProductID) or (not ProductActive and not Criteria.IncludeInactive) then
    Exit(nil);
  Row := Default(TProductMaster);
  Row.State.Active := ProductActive;
  Row.State.Key.ID := ProductID;
  Row.State.Key.Revision := 7;
  Row.Code := '00041';
  Row.LabelName := 'Product 41';
  Row.PackingProfileID := PreferredProfileID;
  Row.UnitName := 'NOS';
  Result := [Row];
end;

function TTestDraftStore.TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
begin
  Draft := Default(TDispatchDraft);
  Result := Editable and (Stored.Revision > 0) and IsEqualGUID(Stored.DraftID, DraftID);
  if Result then
    Draft := Stored;
end;

function TTestDraftStore.TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
  out DispatchNumber: string): Boolean;
begin
  Inc(Attempts);
  CommittedRevision := 0;
  DispatchNumber := '';
  if not Editable or (Stored.Revision <> Draft.Revision) or
     ((Stored.Revision > 0) and not IsEqualGUID(Stored.DraftID, Draft.DraftID)) then
    Exit(False);
  Stored := Draft;
  if Stored.Revision = 0 then
    Stored.DispatchNumber := 'D-1';
  Inc(Stored.Revision);
  Inc(Commits);
  if UnconfirmedCommit then
    raise EDispatchDraftCommitUnknown.Create('The commit acknowledgement was lost.');
  CommittedRevision := Stored.Revision;
  DispatchNumber := Stored.DispatchNumber;
  Result := True;
end;

function TTestDraftStore.TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
  out Draft: TDispatchDraft): Boolean;
var
  Index: Integer;
begin
  Draft := Default(TDispatchDraft);
  if Editable or not IsEqualGUID(SourceID, Stored.DraftID) then Exit(False);
  Draft := CloneDispatchDraft(Stored);
  Draft.DraftID := CorrectionID;
  Draft.SupersedesDraftID := SourceID;
  Draft.CorrectionReason := Reason;
  Draft.DispatchNumber := 'D-2';
  Draft.Revision := 1;
  for Index := 0 to High(Draft.Lines) do
    if CreateGUID(Draft.Lines[Index].LineID) <> 0 then
      raise Exception.Create('Could not create test line UUID.');
  Stored := CloneDispatchDraft(Draft);
  Editable := True;
  if UnconfirmedCommit then
    raise EDispatchDraftCommitUnknown.Create('The correction acknowledgement was lost.');
  Result := True;
end;

function TestLimits: TDispatchDraftLimits;
begin
  Result.MaxLines := 3;
  Result.Packing.MaxItemQuantity := 100000;
  Result.Packing.MaxBoxesPerItem := 100;
  Result.Packing.MaxComponentsPerBox := 10;
end;

procedure TDispatchDraftTests.SetUp;
var
  Masters: TTestMasters;
  Store: TTestDraftStore;
begin
  Masters := TTestMasters.Create;
  Masters.AddressOwner := CustomerID;
  Masters.ProductActive := True;
  FMasters := Masters;
  Store := TTestDraftStore.Create;
  Store.Editable := True;
  FStore := Store;
  FService := TDispatchDraftService.Create(FMasters, FStore, TestLimits);
  FEditor := TDispatchEditor.Create(FService);
end;

procedure TDispatchDraftTests.TearDown;
begin
  FreeAndNil(FEditor);
  FreeAndNil(FService);
  FStore := nil;
  FMasters := nil;
end;

function TDispatchDraftTests.NewDraftWithLine: TDispatchDraft;
begin
  Result := FService.NewDraft;
  Result.CustomerID := CustomerID;
  Result.AddressID := AddressID;
  Result.HasDispatchDate := True;
  Result.DispatchDate := EncodeDate(2026, 12, 18);
  Result.PONumber := ' 00012345678901234567890 ';
  Result.Lines := [FService.NewLine(ProductID, 1500)];
end;

function TDispatchDraftTests.StartEditorWithLine: TGUID;
var
  Draft: TDispatchDraft;
begin
  FEditor.StartNew(False);
  Draft := FEditor.Draft;
  Draft.CustomerID := CustomerID;
  Draft.AddressID := AddressID;
  Draft.PONumber := '000123';
  Draft.HasPODate := True;
  Draft.PODate := EncodeDate(2026, 12, 17);
  Draft.HasDispatchDate := True;
  Draft.DispatchDate := EncodeDate(2026, 12, 18);
  FEditor.UpdateHeader(Draft);
  Result := FEditor.AddLine(ProductID, 1501);
end;

function TTestMasters.SaveCompany(Value: TCompanyMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected Masters operation.');
end;

function TTestMasters.SaveCustomer(Value: TCustomerMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected Masters operation.');
end;

function TTestMasters.SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected Masters operation.');
end;

function TTestMasters.SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected Masters operation.');
end;

function TTestMasters.SaveProduct(Value: TProductMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected Masters operation.');
end;

function TTestMasters.SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
begin
  raise Exception.Create('Unexpected Masters operation.');
end;

function TTestMasters.SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
var
  Row: TPackingProfileMaster;
begin
  if PreferredProfileID = 0 then raise Exception.Create('Unexpected Masters operation.');
  Result := nil;
  for Row in Profiles do
    if (Row.State.Key.ID > Criteria.AfterID) and (Row.State.Active or Criteria.IncludeInactive) then
      Result := Result + [Row];
end;

procedure TDispatchDraftTests.PackingDefaultIsTheExactActiveProfile;
var
  Masters: TTestMasters;
  Profile, Wanted, Other: TPackingProfileMaster;
begin
  Masters := FMasters as TTestMasters;
  Assert.IsFalse(FService.TryFindPackingDefault(ProductID, Profile));
  Assert.IsTrue(Profile.UnitsPerRoll = 0);
  Wanted := Default(TPackingProfileMaster);
  Wanted.State.Key.ID := 5;
  Wanted.State.Active := True;
  Wanted.UnitsPerRoll := 1500;
  Wanted.RollsPerBox := 4;
  Other := Wanted;
  Other.State.Key.ID := 6;
  Other.UnitsPerRoll := 99;
  Masters.PreferredProfileID := 5;
  Masters.Profiles := [Wanted, Other];
  Assert.IsTrue(FService.TryFindPackingDefault(ProductID, Profile));
  Assert.IsTrue((Profile.UnitsPerRoll = 1500) and (Profile.RollsPerBox = 4));
  // An inactive profile must not be replaced by the next one.
  Masters.Profiles[0].State.Active := False;
  Assert.IsFalse(FService.TryFindPackingDefault(ProductID, Profile));
  Assert.IsTrue(Profile.UnitsPerRoll = 0);
  Masters.Profiles[0].State.Active := True;
  Assert.IsFalse(FService.TryFindPackingDefault(ProductID + 1, Profile));
end;


procedure TDispatchDraftTests.RepeatedProductsKeepDistinctIdentitiesAcrossReorder;
var
  Draft, Saved, Loaded: TDispatchDraft;
  First, Second: TDispatchDraftLine;
begin
  Draft := NewDraftWithLine;
  First := Draft.Lines[0];
  Second := FService.NewLine(ProductID, 2500);
  Assert.IsFalse(IsEqualGUID(First.LineID, Second.LineID));
  Draft.Lines := [First, Second];
  Saved := FService.SaveDraft(Draft);
  Assert.AreEqual(1, Saved.Revision);
  Assert.IsTrue(IsEqualGUID(Draft.DraftID, Saved.DraftID));
  Assert.AreEqual('D-1', Saved.DispatchNumber);
  Assert.AreEqual(Draft.PONumber, Saved.PONumber);
  Assert.IsFalse(Saved.HasPODate);
  Assert.AreEqual('00041', Saved.Lines[0].ProductCode);
  Assert.AreEqual(7, Saved.Lines[0].ProductRevision);
  Assert.AreEqual(2, Integer(Length(Saved.Lines)));

  Saved.Lines := [Saved.Lines[1], Saved.Lines[0]];
  Saved := FService.SaveDraft(Saved);
  Assert.AreEqual(2, Saved.Revision);
  Assert.IsTrue(FService.TryLoadDraft(Draft.DraftID, Loaded));
  Assert.IsTrue(IsEqualGUID(Second.LineID, Loaded.Lines[0].LineID));
  Assert.IsTrue(IsEqualGUID(First.LineID, Loaded.Lines[1].LineID));
  Assert.AreEqual<Int64>(2500, Loaded.Lines[0].Quantity);
  Assert.AreEqual<Int64>(1500, Loaded.Lines[1].Quantity);
end;

procedure TDispatchDraftTests.LookupsUseActiveScopeAndExactProductIdentity;
var
  Criteria: TMasterSearch;
begin
  Criteria := Default(TMasterSearch);
  Criteria.IncludeInactive := True;
  Criteria.Term := 'lookup';
  Assert.AreEqual(1, Integer(Length(FService.FindCustomers(Criteria))));
  Assert.IsFalse((FMasters as TTestMasters).LastCriteria.IncludeInactive);
  Assert.AreEqual(1, Integer(Length(FService.FindAddresses(CustomerID, Criteria))));
  Assert.AreEqual<Int64>(CustomerID, (FMasters as TTestMasters).LastCustomerID);
  Assert.IsFalse((FMasters as TTestMasters).LastCriteria.IncludeInactive);
  Assert.AreEqual(1, Integer(Length(FService.FindProducts(Criteria))));
  Assert.AreEqual('lookup', (FMasters as TTestMasters).LastCriteria.Term);
  Assert.IsFalse((FMasters as TTestMasters).LastCriteria.IncludeInactive);
  Assert.WillRaise(
    procedure
    begin
      FService.NewLine(ProductID - 1, 1);
    end, EDispatchDraftInvalid);
end;

procedure TDispatchDraftTests.RejectsUnavailableProductAndWrongAddressBeforeWriting;
var
  Draft: TDispatchDraft;
begin
  Draft := NewDraftWithLine;
  (FMasters as TTestMasters).AddressOwner := CustomerID + 1;
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EDispatchDraftInvalid);
  (FMasters as TTestMasters).AddressOwner := CustomerID;
  (FMasters as TTestMasters).ProductActive := False;
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EDispatchDraftInvalid);
  Assert.AreEqual(0, (FStore as TTestDraftStore).Attempts);
end;

procedure TDispatchDraftTests.DraftSavesCheckRevisionAndEditableState;
var
  Draft, Saved, Stale: TDispatchDraft;
begin
  Draft := NewDraftWithLine;
  Saved := FService.SaveDraft(Draft);
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EDispatchDraftConflict);
  Stale := Saved;
  Saved.Notes := 'Winning edit';
  Saved := FService.SaveDraft(Saved);
  Assert.AreEqual(2, Saved.Revision);
  Stale.Notes := 'Stale edit';
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Stale);
    end, EDispatchDraftConflict);
  Assert.AreEqual('Winning edit', (FStore as TTestDraftStore).Stored.Notes);

  (FStore as TTestDraftStore).Editable := False;
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Saved);
    end, EDispatchDraftConflict);
  Assert.AreEqual(2, (FStore as TTestDraftStore).Commits);
end;

procedure TDispatchDraftTests.RejectsDuplicateLineIDsAndInvalidDates;
var
  Draft: TDispatchDraft;
begin
  Draft := NewDraftWithLine;
  Draft.Lines := [Draft.Lines[0], Draft.Lines[0]];
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EDispatchDraftInvalid);
  Draft := NewDraftWithLine;
  Draft.DispatchDate := Draft.DispatchDate + 0.5;
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EDispatchDraftInvalid);
  Assert.AreEqual(0, (FStore as TTestDraftStore).Attempts);
end;

procedure TDispatchDraftTests.InvalidPackingPreventsTheWholeSave;
var
  Draft: TDispatchDraft;
  Limits: TDispatchDraftLimits;
begin
  Draft := NewDraftWithLine;
  Limits := TestLimits;
  Draft.Lines := [Draft.Lines[0], FService.NewLine(ProductID, 1500)];
  Draft.Lines[1].Boxes := PlanUniformPacking(1501, 1500, 4, Limits.Packing, True);
  Draft.Lines[1].PartialRollConfirmed := True;
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EPackingValidation);
  Assert.AreEqual(0, (FStore as TTestDraftStore).Attempts);
end;

procedure TDispatchDraftTests.CopiesNestedPackingOnSaveAndLoad;
var
  Draft, Saved, Loaded, Reloaded: TDispatchDraft;
  Limits: TDispatchDraftLimits;
begin
  Draft := NewDraftWithLine;
  Limits := TestLimits;
  Draft.Lines[0].Boxes := PlanUniformPacking(1500, 1500, 4, Limits.Packing, False);
  Saved := FService.SaveDraft(Draft);
  Draft.Lines[0].Boxes[0].Components[0].UnitsPerRoll := 1;
  Saved.Lines[0].Boxes[0].Components[0].UnitsPerRoll := 2;
  Assert.IsTrue(FService.TryLoadDraft(Saved.DraftID, Loaded));
  Assert.AreEqual<Int64>(1500, Loaded.Lines[0].Boxes[0].Components[0].UnitsPerRoll);
  Loaded.Lines[0].Boxes[0].Components[0].UnitsPerRoll := 3;
  Assert.IsTrue(FService.TryLoadDraft(Saved.DraftID, Reloaded));
  Assert.AreEqual<Int64>(1500, Reloaded.Lines[0].Boxes[0].Components[0].UnitsPerRoll);
end;

procedure TDispatchDraftTests.AnUnconfirmedCommitIsNotRetried;
var
  Draft, Loaded: TDispatchDraft;
begin
  Draft := NewDraftWithLine;
  (FStore as TTestDraftStore).UnconfirmedCommit := True;
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EDispatchDraftCommitUnknown);
  Assert.AreEqual(1, (FStore as TTestDraftStore).Attempts);
  Assert.AreEqual(0, Draft.Revision);
  Assert.IsTrue(FService.TryLoadDraft(Draft.DraftID, Loaded));
  Assert.AreEqual(1, Loaded.Revision);
end;

procedure TDispatchDraftTests.HeaderAndLineChangesPreserveIdentityAndOwnPacking;
var
  First, Second: TGUID;
  Draft: TDispatchDraft;
  Boxes: TArray<TPackingBox>;
  Limits: TDispatchDraftLimits;
begin
  First := StartEditorWithLine;
  Second := FEditor.AddLine(ProductID, 1500);
  Assert.IsFalse(IsEqualGUID(First, Second));
  Limits := TestLimits;
  Boxes := PlanUniformPacking(1500, 1500, 4, Limits.Packing, False);
  FEditor.SetManualPacking(Second, Boxes, False, False);
  Boxes[0].Components[0].UnitsPerRoll := 1;
  FEditor.MoveLine(Second, 0);
  Draft := FEditor.Draft;
  Assert.IsTrue(IsEqualGUID(Second, Draft.Lines[0].LineID));
  Assert.IsTrue(IsEqualGUID(First, Draft.Lines[1].LineID));
  Assert.AreEqual<Int64>(1500, Draft.Lines[0].Boxes[0].Components[0].UnitsPerRoll);
  Draft.Lines[0].Boxes[0].Components[0].UnitsPerRoll := 2;
  Draft.CustomerID := CustomerID + 1;
  FEditor.UpdateHeader(Draft);
  Draft := FEditor.Draft;
  Assert.AreEqual<Int64>(0, Draft.AddressID);
  Assert.AreEqual<Int64>(1500, Draft.Lines[0].Boxes[0].Components[0].UnitsPerRoll);
  FEditor.MoveLine(Second, 1);
  Draft := FEditor.Draft;
  Assert.IsTrue(IsEqualGUID(First, Draft.Lines[0].LineID));
  Assert.IsTrue(IsEqualGUID(Second, Draft.Lines[1].LineID));
end;

procedure TDispatchDraftTests.ReplacingPackingRequiresFreshConfirmation;
var
  Line: TGUID;
  Draft: TDispatchDraft;
begin
  Line := StartEditorWithLine;
  FEditor.GeneratePacking(Line, 1500, 4, False, True);
  Assert.WillRaise(
    procedure
    begin
      FEditor.GeneratePacking(Line, 1000, 4, False, True);
    end, EDispatchEditConfirmationRequired);
  Assert.WillRaise(
    procedure
    begin
      FEditor.GeneratePacking(Line, 1000, 4, True, False);
    end, EPartialRollConfirmationRequired);
  Assert.WillRaise(
    procedure
    begin
      FEditor.ChangeLine(Line, ProductID, 3000, False);
    end, EDispatchEditConfirmationRequired);
  Draft := FEditor.Draft;
  Assert.AreEqual<Int64>(1500, Draft.Lines[0].Boxes[0].Components[0].UnitsPerRoll);
  Assert.IsTrue(Draft.Lines[0].PartialRollConfirmed);
  FEditor.ChangeLine(Line, ProductID, 3000, True);
  Draft := FEditor.Draft;
  Assert.IsTrue(IsEqualGUID(Line, Draft.Lines[0].LineID));
  Assert.AreEqual<Int64>(3000, Draft.Lines[0].Quantity);
  Assert.AreEqual(0, Integer(Length(Draft.Lines[0].Boxes)));
  Assert.IsFalse(Draft.Lines[0].PartialRollConfirmed);
end;

procedure TDispatchDraftTests.ConflictedEditorPreservesChangesUntilReload;
var
  Draft, Winning: TDispatchDraft;
begin
  StartEditorWithLine;
  FEditor.Save;
  Draft := FEditor.Draft;
  Winning := FService.SaveDraft(Draft);
  Draft.Notes := 'Local changes';
  FEditor.UpdateHeader(Draft);
  Assert.WillRaise(
    procedure
    begin
      FEditor.Save;
    end, EDispatchDraftConflict);
  Assert.IsTrue(FEditor.State = deConflict);
  Assert.IsTrue(FEditor.Dirty);
  Draft := FEditor.Draft;
  Assert.AreEqual('Local changes', Draft.Notes);
  Assert.WillRaise(
    procedure
    begin
      FEditor.TryReload(False);
    end, EDispatchEditConfirmationRequired);
  Assert.IsTrue(FEditor.TryReload(True));
  Draft := FEditor.Draft;
  Assert.AreEqual(Winning.Revision, Draft.Revision);
  Assert.AreEqual(Winning.Notes, Draft.Notes);
  Assert.IsFalse(FEditor.Dirty);
  Assert.IsTrue(FEditor.State = deEditing);
end;

procedure TDispatchDraftTests.UnknownEditorCommitRequiresReconciliation;
var
  Draft, Reloaded: TDispatchDraft;
begin
  StartEditorWithLine;
  Draft := FEditor.Draft;
  (FStore as TTestDraftStore).UnconfirmedCommit := True;
  Assert.WillRaise(
    procedure
    begin
      FEditor.Save;
    end, EDispatchDraftCommitUnknown);
  Assert.IsTrue(FEditor.State = deCommitUnknown);
  Assert.WillRaise(
    procedure
    begin
      FEditor.Save;
    end, EDispatchDraftError);
  Assert.AreEqual(1, (FStore as TTestDraftStore).Attempts);
  (FStore as TTestDraftStore).Editable := False;
  Assert.IsFalse(FEditor.TryReload(True));
  Reloaded := FEditor.Draft;
  Assert.IsTrue(IsEqualGUID(Draft.DraftID, Reloaded.DraftID));
  Assert.AreEqual(0, Reloaded.Revision);
  Assert.IsTrue(FEditor.State = deCommitUnknown);
  (FStore as TTestDraftStore).Editable := True;
  Assert.IsTrue(FEditor.TryReload(True));
  Reloaded := FEditor.Draft;
  Assert.AreEqual(1, Reloaded.Revision);
  Assert.IsTrue(FEditor.State = deEditing);
  Assert.IsFalse(FEditor.Dirty);
  Assert.AreEqual(1, (FStore as TTestDraftStore).Attempts);
end;

procedure TDispatchDraftTests.PackedIssueDraftRequiresSavedCompletePacking;
var
  First, Second: TGUID;
  PackedDraft, Draft: TDispatchDraft;
begin
  First := StartEditorWithLine;
  FEditor.GeneratePacking(First, 1500, 4, False, True);
  Second := FEditor.AddLine(ProductID, 1500);
  FEditor.Save;
  Assert.WillRaise(
    procedure
    begin
      FEditor.PackedDraftForIssue;
    end, EDispatchDraftInvalid);
  FEditor.GeneratePacking(Second, 1500, 4, False, False);
  Assert.WillRaise(
    procedure
    begin
      FEditor.PackedDraftForIssue;
    end, EDispatchDraftInvalid);
  FEditor.Save;
  PackedDraft := FEditor.PackedDraftForIssue;
  Assert.AreEqual(2, PackedDraft.Revision);
  Assert.AreEqual(1, PackedDraft.Lines[0].Boxes[0].Number);
  Assert.AreEqual(1, PackedDraft.Lines[1].Boxes[0].Number);
  PackedDraft.Lines[0].Boxes[0].Quantity := 1;
  Draft := FEditor.Draft;
  Assert.AreEqual<Int64>(1501, Draft.Lines[0].Boxes[0].Quantity);
end;

procedure TDispatchDraftTests.EditorAppliesBoundsAndDiscardConfirmation;
var
  First, Other: TGUID;
  Draft, NewDraft: TDispatchDraft;
begin
  First := StartEditorWithLine;
  FEditor.AddLine(ProductID, 10);
  FEditor.AddLine(ProductID, 20);
  Assert.WillRaise(
    procedure
    begin
      FEditor.AddLine(ProductID, 30);
    end, EDispatchDraftInvalid);
  Assert.WillRaise(
    procedure
    begin
      FEditor.RemoveLine(First, False);
    end, EDispatchEditConfirmationRequired);
  FEditor.RemoveLine(First, True);
  Draft := FEditor.Draft;
  Assert.AreEqual(2, Integer(Length(Draft.Lines)));
  NewDraft := FService.NewDraft;
  Other := NewDraft.DraftID;
  Assert.WillRaise(
    procedure
    begin
      FEditor.TryOpen(Other, False);
    end, EDispatchEditConfirmationRequired);
  Assert.IsFalse(FEditor.TryOpen(Other, True));
  Assert.IsTrue(FEditor.Dirty);
  Draft := FEditor.Draft;
  Assert.AreEqual(2, Integer(Length(Draft.Lines)));
  FEditor.StartNew(True);
  Draft := FEditor.Draft;
  Assert.AreEqual(0, Integer(Length(Draft.Lines)));
end;

procedure TDispatchDraftTests.RejectsInvalidTextAndClearingRequiresConfirmation;
var
  Line: TGUID;
  Draft: TDispatchDraft;
  Boxes: TArray<TPackingBox>;
  Limits: TDispatchDraftLimits;
begin
  Line := StartEditorWithLine;
  Limits := TestLimits;
  Boxes := PlanUniformPacking(1501, 1500, 4, Limits.Packing, True);
  Boxes[0].Components[0].Description := 'bad' + #0 + 'text';
  Assert.WillRaise(
    procedure
    begin
      FEditor.SetManualPacking(Line, Boxes, False, True);
    end, EDispatchDraftInvalid);
  Boxes[0].Components[0].Description := 'Roll description';
  FEditor.SetManualPacking(Line, Boxes, False, True);
  Assert.WillRaise(
    procedure
    begin
      FEditor.ClearPacking(Line, False);
    end, EDispatchEditConfirmationRequired);
  Draft := FEditor.Draft;
  Assert.AreEqual(1, Integer(Length(Draft.Lines[0].Boxes)));
  FEditor.ClearPacking(Line, True);
  Draft := FEditor.Draft;
  Assert.AreEqual(0, Integer(Length(Draft.Lines[0].Boxes)));
  Assert.IsFalse(Draft.Lines[0].PartialRollConfirmed);
  Draft.Notes := 'bad' + #0;
  FEditor.UpdateHeader(Draft);
  Assert.WillRaise(
    procedure
    begin
      FEditor.Save;
    end, EDispatchDraftInvalid);
  Assert.AreEqual(0, (FStore as TTestDraftStore).Attempts);
end;

procedure TDispatchDraftTests.EditorRejectsOverlongPackingText;
var
  Line: TGUID;
  Boxes: TArray<TPackingBox>;
  Limits: TDispatchDraftLimits;
  Draft: TDispatchDraft;
begin
  Line := StartEditorWithLine;
  Limits := TestLimits;
  Boxes := PlanUniformPacking(1501, 1500, 4, Limits.Packing, True);
  Boxes[0].Components[0].Description := StringOfChar('X', 500);
  Assert.WillRaise(
    procedure
    begin
      FEditor.SetManualPacking(Line, Boxes, False, True);
    end, EDispatchDraftInvalid);
  Draft := FEditor.Draft;
  Assert.AreEqual(0, Integer(Length(Draft.Lines[0].Boxes)));
  Assert.AreEqual(0, (FStore as TTestDraftStore).Attempts);
end;

procedure TDispatchDraftTests.AutomaticDispatchNumberAndRequiredIssuePO;
var
  Draft, Saved: TDispatchDraft;
  Limits: TDispatchDraftLimits;
begin
  Draft := NewDraftWithLine;
  Draft.DispatchNumber := 'MANUAL';
  Assert.WillRaise(
    procedure
    begin
      FService.SaveDraft(Draft);
    end, EDispatchDraftInvalid);
  Draft.DispatchNumber := '';
  Draft.PONumber := '';
  Limits := TestLimits;
  Draft.Lines[0].Boxes := PlanUniformPacking(1500, 1500, 4, Limits.Packing, False);
  Saved := FService.SaveDraft(Draft);
  Assert.AreEqual('D-1', Saved.DispatchNumber);
  Assert.WillRaise(
    procedure
    begin
      FService.ValidatePackedDraft(Saved);
    end, EDispatchDraftInvalid);
  Saved.PONumber := '000000045';
  Saved := FService.SaveDraft(Saved);
  Assert.WillRaise(
    procedure
    begin
      FService.ValidatePackedDraft(Saved);
    end, EDispatchDraftInvalid);
  Saved.HasPODate := True;
  Saved.PODate := EncodeDate(2026, 12, 17);
  Saved := FService.SaveDraft(Saved);
  FService.ValidatePackedDraft(Saved);
  Assert.AreEqual('D-1', Saved.DispatchNumber);
end;

procedure TDispatchDraftTests.CorrectionUsesNewIdentityAndPreservesReason;
var
  Original, Correction: TDispatchDraft;
begin
  Original := FService.SaveDraft(NewDraftWithLine);
  (FStore as TTestDraftStore).Editable := False;
  Assert.WillRaise(
    procedure begin FEditor.CreateCorrection(Original.DraftID, ' ', False); end, EDispatchDraftInvalid);
  FEditor.CreateCorrection(Original.DraftID, ' Corrected packing ', False);
  Correction := FEditor.Draft;
  Assert.IsFalse(IsEqualGUID(Original.DraftID, Correction.DraftID));
  Assert.IsTrue(IsEqualGUID(Original.DraftID, Correction.SupersedesDraftID));
  Assert.IsFalse(IsEqualGUID(Original.Lines[0].LineID, Correction.Lines[0].LineID));
  Assert.AreEqual('Corrected packing', Correction.CorrectionReason);
  Assert.AreEqual('D-2', Correction.DispatchNumber);
  Assert.IsFalse(FEditor.Dirty);
  Correction.CorrectionReason := 'Attempted change';
  Correction.SupersedesDraftID := TGUID.Empty;
  FEditor.UpdateHeader(Correction);
  Correction := FEditor.Draft;
  Assert.AreEqual('Corrected packing', Correction.CorrectionReason);
  Assert.IsTrue(IsEqualGUID(Original.DraftID, Correction.SupersedesDraftID));
end;

procedure TDispatchDraftTests.UntouchedNewDraftHasNoWorkToLose;
begin
  FEditor.StartNew(True);
  Assert.IsTrue(FEditor.Dirty, 'A new draft is still unsaved');
  Assert.IsFalse(FEditor.HasWorkToLose);
end;

procedure TDispatchDraftTests.EnteredDraftHasWorkToLoseUntilSaved;
var
  Draft: TDispatchDraft;
begin
  StartEditorWithLine;
  Assert.IsTrue(FEditor.HasWorkToLose);
  FEditor.Save;
  Assert.IsFalse(FEditor.HasWorkToLose);
  Draft := FEditor.Draft;
  Draft.Notes := 'Changed after saving';
  FEditor.UpdateHeader(Draft);
  Assert.IsTrue(FEditor.HasWorkToLose);
end;

procedure TDispatchDraftTests.IssueTokenReplayAndUnknownCommit;
var
  Draft: TDispatchDraft;
  Service: TDispatchIssueService;
  StoreObject: TTestIssueStore;
  Store: IDispatchIssueStore;
  Request, Wrong: TDispatchIssueRequest;
  Receipt: TDispatchIssueReceipt;
  Line: TGUID;
begin
  Line := StartEditorWithLine;
  FEditor.GeneratePacking(Line, 1500, 4, False, True);
  FEditor.Save;
  Draft := FEditor.PackedDraftForIssue;
  StoreObject := TTestIssueStore.Create;
  Store := StoreObject;
  Service := TDispatchIssueService.Create(FService, Store, TTestIssueValidator.Create);
  try
    Request := Service.Prepare(Draft, 1);
    StoreObject.Unknown := True;
    Assert.WillRaise(procedure begin Service.Issue(Request); end, EDispatchDraftCommitUnknown);
    Assert.AreEqual(1, StoreObject.Attempts);
    Assert.IsTrue(Service.TryResolve(Request, Receipt));
    Assert.AreEqual<Int64>(19, Receipt.IssueID);
    Receipt := Service.Issue(Request);
    Assert.AreEqual<Int64>(19, Receipt.IssueID);
    Assert.AreEqual(1, StoreObject.Attempts);
    Wrong := Request;
    Inc(Wrong.ApprovedContextID);
    Assert.WillRaise(procedure begin Service.TryResolve(Wrong, Receipt); end, EDispatchDraftConflict);
    Assert.AreEqual(1, StoreObject.Attempts);
  finally
    Service.Free;
  end;
end;

procedure TDispatchDraftTests.NextStepFollowsTheScreenOrder;
var
  Draft: TDispatchDraft;
begin
  Draft := Default(TDispatchDraft);
  Assert.AreEqual('Choose the customer.', DispatchNextStep(Draft));
  Draft.CustomerID := 1;
  Assert.AreEqual('Choose the delivery address.', DispatchNextStep(Draft));
  Draft.AddressID := 1;
  Assert.AreEqual('Enter the dispatch date.', DispatchNextStep(Draft));
  Draft.HasDispatchDate := True;
  Assert.AreEqual('Add a product.', DispatchNextStep(Draft));
  SetLength(Draft.Lines, 1);
  SetLength(Draft.Lines[0].Boxes, 1);
  SetLength(Draft.Lines[0].Boxes[0].Components, 1);
  Assert.AreEqual('Enter the PO number.', DispatchNextStep(Draft));
  Draft.PONumber := 'PO-1';
  Assert.AreEqual('Enter the PO date.', DispatchNextStep(Draft));
  Draft.HasPODate := True;
  Assert.AreEqual('', DispatchNextStep(Draft));
end;

procedure TDispatchDraftTests.NextStepNamesTheUnpackedProduct;
var
  Draft: TDispatchDraft;
begin
  Draft := Default(TDispatchDraft);
  Draft.CustomerID := 1;
  Draft.AddressID := 1;
  Draft.HasDispatchDate := True;
  SetLength(Draft.Lines, 2);
  Draft.Lines[1].ProductCode := 'ROLL50';
  SetLength(Draft.Lines[0].Boxes, 1);
  SetLength(Draft.Lines[0].Boxes[0].Components, 1);
  Assert.AreEqual('Pack product 2 (ROLL50) into boxes.', DispatchNextStep(Draft));
  // A box without contents still needs packing.
  SetLength(Draft.Lines[1].Boxes, 1);
  Assert.AreEqual('Pack product 2 (ROLL50) into boxes.', DispatchNextStep(Draft));
end;

end.

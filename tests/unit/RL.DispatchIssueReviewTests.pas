unit RL.DispatchIssueReviewTests;

interface

uses
  System.SysUtils, DUnitX.TestFramework,
  RL.DispatchDrafts, RL.DispatchIssue, RL.DispatchIssueReview, RL.SlipRender, RL.Masters;

type
  [TestFixture]
  TDispatchIssueReviewTests = class
  private
    FMasters: IMastersOperations;
    FDraftStore: IDispatchDraftStore;
    FStore: IDispatchIssueStore;
    FSource: IDispatchIssueReviewSource;
    FFactory: ISlipProofDeviceFactory;
    FDrafts: TDispatchDraftService;
    FService: TDispatchIssueReviewService;
    function PackedDraft: TDispatchDraft;
  public
    [Setup] procedure SetUp;
    [TearDown] procedure TearDown;
    [Test] procedure ReviewedLabelsAreIssuedUnchanged;
    [Test] procedure ChangedFieldsAreRefusedAtCommit;
    [Test] procedure DifferentDrawingIsRefusedAtCommit;
    [Test] procedure ExtraLabelIsRefusedAtCommit;
    [Test] procedure UnqualifiedStockCannotBeReviewed;
    [Test] procedure ProblemLabelIsNamed;
    [Test] procedure DraftMustHavePurchaseOrderAndMatchingBoxes;
    [Test] procedure UnconfirmedIssueKeepsItsRequest;
    [Test] procedure ReviewSessionShowsTheReviewedLabels;
    [Test] procedure IssueWithoutReviewIsRefused;
  end;

implementation

uses
  RL.PackingPlanner, RL.FixedSlipModel, RL.FixedSlipLayout, RL.SlipGeometry, RL.SlipBitmap, RL.SlipPreviewData;

type
  TReviewDevice = class(TInterfacedObject, ISlipProofDevice)
  private
    FGeometry: TSlipGeometry;
    FShade: Byte;
  public
    constructor Create(const Geometry: TSlipGeometry; Shade: Byte);
    function ResolveFont(const Family: string): TSlipFontIdentity;
    function Measure(const Font: TSlipFontIdentity; const Text: string; CentiPt: Integer): TSlipTextMeasurement;
    function Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
  end;

  TReviewFactory = class(TInterfacedObject, ISlipProofDeviceFactory)
  public
    Shade: Byte;
    function OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
  end;

  // Stands for the database: the source reads and the store commits these rows.
  TReviewStore = class(TInterfacedObject, IDispatchIssueStore, IDispatchIssueReviewSource)
  public
    Rows: TArray<TDispatchIssueCandidate>;
    Proofs: TArray<TBytes>;
    Commits, Reads: Integer;
    LoseAnswer, Busy: Boolean;
    Saved: TDispatchIssueRequest;
    function ListContexts: TArray<TDispatchIssueContext>;
    function ReadCandidates(const Request: TDispatchIssueRequest): TArray<TDispatchIssueCandidate>;
    function TryResolveIssue(const Request: TDispatchIssueRequest; out Receipt: TDispatchIssueReceipt): Boolean;
    function CommitIssue(const Request: TDispatchIssueRequest;
      const Validator: IDispatchIssueLayoutValidator): TDispatchIssueReceipt;
  end;

  TNoMasters = class(TInterfacedObject, IMastersOperations)
  public
    function SaveCompany(Value: TCompanyMaster): TMasterKey;
    function SaveCustomer(Value: TCustomerMaster): TMasterKey;
    function SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
    function SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
    function SaveProduct(Value: TProductMaster): TMasterKey;
    function SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
    function SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
    function SearchDeliveryAddresses(CustomerID: Int64; Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
    function SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
    function SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
  end;

  TNoDraftStore = class(TInterfacedObject, IDispatchDraftStore)
  public
    function TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
    function TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
      out DispatchNumber: string): Boolean;
    function TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
      out Draft: TDispatchDraft): Boolean;
  end;

constructor TReviewDevice.Create(const Geometry: TSlipGeometry; Shade: Byte);
begin
  inherited Create;
  FGeometry := Geometry;
  FShade := Shade;
end;

function TReviewDevice.ResolveFont(const Family: string): TSlipFontIdentity;
begin
  Result.Family := Family;
  Result.SHA256 := StringOfChar('a', 64);
end;

function TReviewDevice.Measure(const Font: TSlipFontIdentity; const Text: string;
  CentiPt: Integer): TSlipTextMeasurement;
begin
  Result.WidthUm := Length(Text) * CentiPt;
  Result.HeightUm := 2 * CentiPt;
  Result.HasGlyphs := True;
end;

function TReviewDevice.Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
var
  Pixels: TBytes;
begin
  SetLength(Pixels, FGeometry.LogicalWidthDots * FGeometry.LogicalHeightDots * 4);
  FillChar(Pixels[0], Length(Pixels), $FF);
  FillChar(Pixels[0], 400, FShade);
  Result := EncodeMonochromeProof(FGeometry, @Pixels[0], Length(Pixels));
end;

function TReviewFactory.OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
begin
  Result := TReviewDevice.Create(Geometry, Shade);
end;

function TReviewStore.ListContexts: TArray<TDispatchIssueContext>;
begin
  Result := nil;
end;

function TReviewStore.ReadCandidates(const Request: TDispatchIssueRequest): TArray<TDispatchIssueCandidate>;
begin
  Inc(Reads);
  if Busy then raise EDispatchDraftConflict.Create('The row is locked.');
  Result := Copy(Rows);
end;

function TReviewStore.TryResolveIssue(const Request: TDispatchIssueRequest;
  out Receipt: TDispatchIssueReceipt): Boolean;
begin
  Receipt := Default(TDispatchIssueReceipt);
  Result := (Commits > 0) and IsEqualGUID(Request.OperationID, Saved.OperationID);
  if not Result then Exit;
  Receipt.IssueID := 5;
  Receipt.LabelCount := Length(Proofs);
end;

function TReviewStore.CommitIssue(const Request: TDispatchIssueRequest;
  const Validator: IDispatchIssueLayoutValidator): TDispatchIssueReceipt;
var
  Drawn: TArray<TBytes>;
  Row: TDispatchIssueCandidate;
begin
  Drawn := nil;
  for Row in Rows do Drawn := Drawn + [Validator.ValidateAndRenderProof(Row)];
  Proofs := Drawn;
  Saved := Request;
  Inc(Commits);
  if LoseAnswer then raise EDispatchDraftCommitUnknown.Create('The answer was lost.');
  Result.IssueID := 5;
  Result.LabelCount := Length(Proofs);
end;

function TNoMasters.SaveCompany(Value: TCompanyMaster): TMasterKey;
begin
  raise ENotSupportedException.Create('Not used.');
end;

function TNoMasters.SaveCustomer(Value: TCustomerMaster): TMasterKey;
begin
  raise ENotSupportedException.Create('Not used.');
end;

function TNoMasters.SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
begin
  raise ENotSupportedException.Create('Not used.');
end;

function TNoMasters.SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
begin
  raise ENotSupportedException.Create('Not used.');
end;

function TNoMasters.SaveProduct(Value: TProductMaster): TMasterKey;
begin
  raise ENotSupportedException.Create('Not used.');
end;

function TNoMasters.SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
begin
  Result := nil;
end;

function TNoMasters.SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
begin
  Result := nil;
end;

function TNoMasters.SearchDeliveryAddresses(CustomerID: Int64;
  Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
begin
  Result := nil;
end;

function TNoMasters.SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
begin
  Result := nil;
end;

function TNoMasters.SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
begin
  Result := nil;
end;

function TNoDraftStore.TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
begin
  Result := False;
end;

function TNoDraftStore.TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
  out DispatchNumber: string): Boolean;
begin
  Result := False;
end;

function TNoDraftStore.TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
  out Draft: TDispatchDraft): Boolean;
begin
  Result := False;
end;

function CandidateFor(Box, BoxTotal: Integer; const LabelName: string; Qualified: Boolean): TDispatchIssueCandidate;
var
  Data: TSlipPreviewData;
begin
  Data := SyntheticPreviewData;
  Result := Default(TDispatchIssueCandidate);
  Result.BoxID := 100 + Box;
  Result.TemplateVersionID := 1;
  Result.ProfileID := 1;
  Result.ProfileRevision := 1;
  Result.TemplateConfigJSON := Data.TemplateJSON;
  Result.ProfileConfigJSON := Data.StockJSON;
  if Qualified then
    Result.ProfileConfigJSON := StringReplace(Data.StockJSON, '"qualified":false', '"qualified":true', []);
  Result.LogoBytes := Data.LogoBytes;
  Result.LogoHash := SHA256Bytes(Data.LogoBytes);
  Result.MaxProofBytes := 3000000;
  Result.SnapshotFieldsJSON := Format('{"schemaVersion":1,"templateVersionId":1,"templateHash":"%s",' +
    '"customerName":"Example Customer","deliveryAddress":"Example Address","labelName":"%s","quantity":6000,' +
    '"packingText":"4 ROLL X 1500","boxNo":%d,"boxTotal":%d,"poNo":"000123","poDate":"2026-12-17",' +
    '"dispatchDate":"2026-12-24","companyName":"RADHE LABELS","location":"Sample location"}',
    [SHA256UTF8(Data.TemplateJSON), LabelName, Box, BoxTotal]);
  Result.FieldsHash := SHA256UTF8(Result.SnapshotFieldsJSON);
end;

function ReviewLimits: TDispatchDraftLimits;
begin
  Result.MaxLines := 3;
  Result.Packing.MaxItemQuantity := 100000;
  Result.Packing.MaxBoxesPerItem := 100;
  Result.Packing.MaxComponentsPerBox := 10;
end;

procedure TDispatchIssueReviewTests.SetUp;
var
  Store: TReviewStore;
begin
  FMasters := TNoMasters.Create;
  FDraftStore := TNoDraftStore.Create;
  FFactory := TReviewFactory.Create;
  Store := TReviewStore.Create;
  FStore := Store;
  FSource := Store;
  Store.Rows := [CandidateFor(1, 2, 'Reviewed label', True), CandidateFor(2, 2, 'Reviewed label', True)];
  FDrafts := TDispatchDraftService.Create(FMasters, FDraftStore, ReviewLimits);
  FService := TDispatchIssueReviewService.Create(FDrafts, FStore, FSource, FFactory);
end;

procedure TDispatchIssueReviewTests.TearDown;
begin
  FreeAndNil(FService);
  FreeAndNil(FDrafts);
  FSource := nil;
  FStore := nil;
  FFactory := nil;
  FDraftStore := nil;
  FMasters := nil;
end;

function TDispatchIssueReviewTests.PackedDraft: TDispatchDraft;
begin
  Result := FDrafts.NewDraft;
  Result.Revision := 3;
  Result.DispatchNumber := 'D-7';
  Result.CustomerID := 1;
  Result.AddressID := 1;
  Result.PONumber := '000123';
  Result.HasPODate := True;
  Result.PODate := EncodeDate(2026, 12, 17);
  Result.HasDispatchDate := True;
  Result.DispatchDate := EncodeDate(2026, 12, 24);
  SetLength(Result.Lines, 1);
  CreateGUID(Result.Lines[0].LineID);
  Result.Lines[0].ProductID := 1;
  Result.Lines[0].Quantity := 12000;
  Result.Lines[0].Boxes := PlanUniformPacking(12000, 1500, 4, ReviewLimits.Packing, False);
end;

procedure TDispatchIssueReviewTests.ReviewedLabelsAreIssuedUnchanged;
var
  Review: TDispatchIssueReview;
  Receipt: TDispatchIssueReceipt;
  Store: TReviewStore;
  Index: Integer;
begin
  Store := FStore as TReviewStore;
  Review := FService.Prepare(PackedDraft, 9);
  Assert.AreEqual(0, Store.Commits);
  Assert.AreEqual('D-7', Review.DispatchNumber);
  Assert.AreEqual(3, Review.Request.DraftRevision);
  Assert.AreEqual<Int64>(9, Review.Request.ApprovedContextID);
  Assert.AreEqual(2, Integer(Length(Review.Labels)));
  Receipt := FService.Issue(Review);
  Assert.AreEqual<Int64>(2, Receipt.LabelCount);
  Assert.AreEqual(1, Store.Commits);
  for Index := 0 to 1 do
    Assert.AreEqual(Review.Labels[Index].ProofSHA256, SHA256Bytes(Store.Proofs[Index]));
end;

procedure TDispatchIssueReviewTests.ChangedFieldsAreRefusedAtCommit;
var
  Review: TDispatchIssueReview;
begin
  Review := FService.Prepare(PackedDraft, 9);
  (FStore as TReviewStore).Rows[1] := CandidateFor(2, 2, 'Changed label', True);
  Assert.WillRaise(procedure begin FService.Issue(Review); end, EDispatchDraftConflict);
  Assert.AreEqual(0, (FStore as TReviewStore).Commits);
end;

procedure TDispatchIssueReviewTests.DifferentDrawingIsRefusedAtCommit;
var
  Review: TDispatchIssueReview;
begin
  Review := FService.Prepare(PackedDraft, 9);
  (FFactory as TReviewFactory).Shade := $FF;
  Assert.WillRaise(procedure begin FService.Issue(Review); end, EDispatchDraftConflict);
  Assert.AreEqual(0, (FStore as TReviewStore).Commits);
end;

procedure TDispatchIssueReviewTests.ExtraLabelIsRefusedAtCommit;
var
  Review: TDispatchIssueReview;
  Store: TReviewStore;
begin
  Store := FStore as TReviewStore;
  Review := FService.Prepare(PackedDraft, 9);
  Store.Rows := Store.Rows + [CandidateFor(3, 3, 'Reviewed label', True)];
  Assert.WillRaise(procedure begin FService.Issue(Review); end, EDispatchDraftConflict);
  Assert.AreEqual(0, Store.Commits);
end;

procedure TDispatchIssueReviewTests.UnqualifiedStockCannotBeReviewed;
begin
  (FStore as TReviewStore).Rows := [CandidateFor(1, 2, 'Reviewed label', False),
    CandidateFor(2, 2, 'Reviewed label', False)];
  Assert.WillRaise(procedure begin FService.Prepare(PackedDraft, 9); end, EDispatchDraftInvalid);
end;

procedure TDispatchIssueReviewTests.ProblemLabelIsNamed;
var
  MessageText: string;
begin
  (FStore as TReviewStore).Rows[1] := CandidateFor(2, 2, 'Reviewed label', False);
  try
    FService.Prepare(PackedDraft, 9);
  except
    on E: EDispatchDraftInvalid do MessageText := E.Message;
  end;
  Assert.IsTrue(MessageText.StartsWith('Label 2 of 2 cannot be issued: '), MessageText);
end;

procedure TDispatchIssueReviewTests.DraftMustHavePurchaseOrderAndMatchingBoxes;
var
  Draft: TDispatchDraft;
  Store: TReviewStore;
begin
  Store := FStore as TReviewStore;
  Draft := PackedDraft;
  Draft.PONumber := ' ';
  Assert.WillRaise(procedure begin FService.Prepare(Draft, 9); end, EDispatchDraftInvalid);
  Draft := PackedDraft;
  Draft.HasPODate := False;
  Assert.WillRaise(procedure begin FService.Prepare(Draft, 9); end, EDispatchDraftInvalid);
  Assert.AreEqual(0, Store.Reads);
  SetLength(Store.Rows, 1);
  Assert.WillRaise(procedure begin FService.Prepare(PackedDraft, 9); end, EDispatchDraftConflict);
end;

procedure TDispatchIssueReviewTests.UnconfirmedIssueKeepsItsRequest;
var
  Review: TDispatchIssueReview;
  Receipt: TDispatchIssueReceipt;
  Store: TReviewStore;
begin
  Store := FStore as TReviewStore;
  Review := FService.Prepare(PackedDraft, 9);
  Assert.IsFalse(FService.TryResolve(Review.Request, Receipt));
  // A commit still running elsewhere must not be reported as not issued.
  Store.Busy := True;
  Assert.WillRaise(procedure begin FService.TryResolve(Review.Request, Receipt); end, EDispatchDraftError);
  Store.Busy := False;
  Store.LoseAnswer := True;
  Assert.WillRaise(procedure begin FService.Issue(Review); end, EDispatchDraftCommitUnknown);
  Assert.IsTrue(FService.TryResolve(Review.Request, Receipt));
  Assert.AreEqual<Int64>(2, Receipt.LabelCount);
  Receipt := FService.Issue(Review);
  Assert.AreEqual<Int64>(5, Receipt.IssueID);
  Assert.AreEqual(1, Store.Commits);
end;

procedure TDispatchIssueReviewTests.ReviewSessionShowsTheReviewedLabels;
var
  Review: TDispatchIssueReview;
  Session: TSlipPreviewSession;
begin
  Review := FService.Prepare(PackedDraft, 9);
  Session := TSlipPreviewSession.CreateForIssue(Review, FFactory, 'Final labels');
  try
    Assert.AreEqual(2, Session.Count);
    Assert.AreEqual('Reviewed label', Session.FieldsAt(1).LabelName);
    Assert.AreEqual(Review.Labels[1].ProofSHA256, Session.RenderAt(1).SHA256);
    (FFactory as TReviewFactory).Shade := $FF;
    Assert.WillRaise(procedure begin Session.RenderAt(1); end, EFixedSlipError);
  finally
    Session.Free;
  end;
end;

procedure TDispatchIssueReviewTests.IssueWithoutReviewIsRefused;
var
  Review: TDispatchIssueReview;
begin
  Review := FService.Prepare(PackedDraft, 9);
  Review.Labels := nil;
  Assert.WillRaise(procedure begin FService.Issue(Review); end, EDispatchDraftInvalid);
  Assert.AreEqual(0, (FStore as TReviewStore).Commits);
end;

end.

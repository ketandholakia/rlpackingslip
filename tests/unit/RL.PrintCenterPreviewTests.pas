unit RL.PrintCenterPreviewTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.DispatchWorkflow,
  RL.FixedSlipModel,
  RL.IssuedLabelCatalog,
  RL.PrintRequestTypes,
  RL.PrintRequests,
  RL.PrintCenterModels,
  RL.PrintProofValidation,
  RL.PrintCenterController,
  RL.PrintCenterQueue,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPrintCenterPreviewTests = class
  private
    FCatalog: TPrintCenterTestCatalog;
    FRepo: TPrintCenterTestRepository;
    FWorkflowStore: TPrintCenterTestWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRequests: TPrintRequestService;
    FController: TPrintCenterController;
    function NewController: TPrintCenterController;
    procedure LoadDefault;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure PreviewIssuedProofIsImmutableAndPrintable;
    [Test] procedure PreviewMissingBitmapError;
    [Test] procedure PreviewInvalidChecksumError;
    [Test] procedure PreviewInvalidFieldsChecksumError;
    [Test] procedure PreviewCorruptedProofError;
    [Test] procedure PreviewCorruptedFieldsJsonError;
    [Test] procedure PreviewUnsupportedProfileError;
    [Test] procedure PreviewMissingStockDimensionsError;
    [Test] procedure PreviewUnqualifiedPrinterError;
    [Test] procedure PreviewSupersededDispatchError;
    [Test] procedure PreviewClosedDispatchIsHistorical;
    [Test] procedure PreviewNavigationUsesSelectedLabels;
    [Test] procedure PreviewDirectBoxNumberIsItemScoped;
    [Test] procedure PreviewInvalidItemBoxRejected;
    [Test] procedure PreviewCacheIsBounded;
    [Test] procedure ReleasePreviewResourcesClearsCache;
    [Test] procedure StalePreviewResultRejected;
    [Test] procedure StaleDispatchResultRejected;
    [Test] procedure DispatchChangeClearsSelectionAndCache;
    [Test] procedure FailedReadIsNotReportedAsProfileError;
    [Test] procedure MissingBindingIsNotReportedAsHeldQueue;
  end;

implementation

function TPrintCenterPreviewTests.NewController: TPrintCenterController;
begin
  Result := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    MakeCenterAuth('RL_SUPERVISOR'), MakeQualifiedPolicy);
  Result.SetApprovedBinding(MakeCenterBinding);
end;

procedure TPrintCenterPreviewTests.Setup;
begin
  FCatalog := TPrintCenterTestCatalog.Create;
  FRepo := TPrintCenterTestRepository.Create;
  FRepo.Supervisor := True;
  FWorkflowStore := TPrintCenterTestWorkflowStore.Create;
  FWorkflow := TDispatchWorkflowService.Create(FWorkflowStore, nil);
  FRequests := TPrintRequestService.Create(FCatalog, FRepo, FRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  FController := NewController;
end;

procedure TPrintCenterPreviewTests.TearDown;
begin
  FController.Free;
  FRequests.Free;
  FWorkflow.Free;
end;

procedure TPrintCenterPreviewTests.LoadDefault;
begin
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
end;

procedure TPrintCenterPreviewTests.PreviewIssuedProofIsImmutableAndPrintable;
var
  Preview: TPrintCenterProofPreview;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsTrue(Preview.Valid);
  Assert.IsTrue(Preview.Printable);
  Assert.AreEqual(Ord(pcpkPrintableIssued), Ord(Preview.Kind));
  Assert.AreEqual(Int64(800), Preview.LabelID);
  Assert.AreEqual('Frozen customer', Preview.CustomerName);
  Assert.AreEqual('000001', Preview.PONumber);
  Assert.AreEqual('Frozen label 100', Preview.LabelName);
  Assert.AreEqual(Int64(6000), Preview.Quantity);
  Assert.IsTrue(Length(Preview.BitmapBytes) > 62);
  Assert.AreEqual(SHA256Bytes(Preview.BitmapBytes), Preview.SHA256);
  Assert.IsTrue(Preview.Historical);
  Assert.IsTrue(Preview.Stock.Qualified);
  Assert.AreEqual(150000, Preview.Stock.WidthUm);
  Assert.AreEqual(100000, Preview.Stock.HeightUm);
  Assert.IsTrue(Preview.Geometry.PhysicalWidthDots > 0);
end;

procedure TPrintCenterPreviewTests.PreviewMissingBitmapError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 1);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsFalse(Preview.Valid);
  Assert.IsFalse(Preview.Printable);
  Assert.AreEqual('PREVIEW_MISSING_BITMAP', Preview.ErrorCode);
  Assert.AreEqual(0, Integer(Length(Preview.BitmapBytes)));
end;

procedure TPrintCenterPreviewTests.PreviewInvalidChecksumError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 3);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsFalse(Preview.Valid);
  Assert.AreEqual('PREVIEW_INVALID_CHECKSUM', Preview.ErrorCode);
end;

procedure TPrintCenterPreviewTests.PreviewInvalidFieldsChecksumError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 9);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsFalse(Preview.Valid);
  Assert.AreEqual('PREVIEW_INVALID_CHECKSUM', Preview.ErrorCode);
end;

procedure TPrintCenterPreviewTests.PreviewCorruptedProofError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 2);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsFalse(Preview.Valid);
  Assert.AreEqual('PREVIEW_CORRUPTED_PROOF', Preview.ErrorCode);
end;

procedure TPrintCenterPreviewTests.PreviewCorruptedFieldsJsonError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 7);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsFalse(Preview.Valid);
  Assert.AreEqual('PREVIEW_CORRUPTED_PROOF', Preview.ErrorCode);
end;

procedure TPrintCenterPreviewTests.PreviewUnsupportedProfileError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 4);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsFalse(Preview.Valid);
  Assert.AreEqual('PREVIEW_UNSUPPORTED_PROFILE', Preview.ErrorCode);
end;

procedure TPrintCenterPreviewTests.PreviewMissingStockDimensionsError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 6);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsFalse(Preview.Valid);
  Assert.AreEqual('PREVIEW_MISSING_STOCK_DIMENSIONS', Preview.ErrorCode);
end;

procedure TPrintCenterPreviewTests.PreviewUnqualifiedPrinterError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.SeedSingle;
  FCatalog.SetFault(800, 5);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsTrue(Preview.Valid);
  Assert.IsFalse(Preview.Printable);
  Assert.AreEqual('PREVIEW_UNQUALIFIED_PRINTER', Preview.ErrorCode);
  Assert.IsTrue(Length(Preview.BitmapBytes) > 0);
end;

procedure TPrintCenterPreviewTests.PreviewSupersededDispatchError;
var
  Preview: TPrintCenterProofPreview;
begin
  FCatalog.Rows[0].PrintEligible := False;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsTrue(Preview.Valid);
  Assert.IsFalse(Preview.Printable);
  Assert.AreEqual('PREVIEW_SUPERSEDED_DISPATCH', Preview.ErrorCode);
  Assert.AreEqual(Ord(pcpkHistorical), Ord(Preview.Kind));
end;

procedure TPrintCenterPreviewTests.PreviewClosedDispatchIsHistorical;
var
  I: Integer;
  Preview: TPrintCenterProofPreview;
begin
  for I := 0 to High(FCatalog.Rows) do
  begin
    FCatalog.Rows[I].State := 'CLOSED';
    FCatalog.Rows[I].PrintEligible := False;
  end;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Preview := FController.CurrentPreview;
  Assert.IsTrue(Preview.Valid);
  Assert.IsFalse(Preview.Printable);
  Assert.AreEqual(Ord(pcpkHistorical), Ord(Preview.Kind));
  Assert.AreEqual('', Preview.ErrorCode);
end;

procedure TPrintCenterPreviewTests.PreviewNavigationUsesSelectedLabels;
begin
  LoadDefault;
  FController.SetBoxSelected(20, 41, True);
  FController.SetBoxSelected(21, 42, True);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewFirst));
  Assert.AreEqual(Int64(801), FController.CurrentPreview.LabelID);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewNext));
  Assert.AreEqual(Int64(802), FController.CurrentPreview.LabelID);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewPrevious));
  Assert.AreEqual(Int64(801), FController.CurrentPreview.LabelID);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewLast));
  Assert.AreEqual(Int64(802), FController.CurrentPreview.LabelID);
end;

procedure TPrintCenterPreviewTests.PreviewDirectBoxNumberIsItemScoped;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(21, 2)));
  Assert.AreEqual(Int64(803), FController.CurrentPreview.LabelID);
  Assert.AreEqual(2, FController.CurrentPreview.BoxNumber);
  Assert.IsTrue(Pos('Frozen label', FController.CurrentPreview.LabelName) > 0);
end;

procedure TPrintCenterPreviewTests.PreviewInvalidItemBoxRejected;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoValidationFailed), Ord(FController.PreviewByItemBox(99, 1)));
  Assert.IsFalse(FController.CurrentPreview.Valid);
  Assert.AreEqual(0, FController.CachedPreviewCount);
end;

procedure TPrintCenterPreviewTests.PreviewCacheIsBounded;
var
  I: Integer;
begin
  FCatalog.SeedManyBoxes(40);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  for I := 0 to 39 do
    Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadPreviewLabel(800 + I)));
  Assert.AreEqual(40, FController.NavigationCount);
  Assert.IsTrue(FController.CachedPreviewCount <= PrintCenterMaxPreviewCacheEntries);
  Assert.AreEqual(Int64(839), FController.CurrentPreview.LabelID);
  Assert.IsTrue(FController.CurrentPreview.Valid);
end;

procedure TPrintCenterPreviewTests.ReleasePreviewResourcesClearsCache;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Assert.IsTrue(FController.CurrentPreview.Valid);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.ReleasePreviewResources));
  Assert.AreEqual(0, FController.CachedPreviewCount);
  Assert.IsFalse(FController.CurrentPreview.Valid);
  Assert.AreEqual(Int64(0), FController.CurrentPreviewLabelID);
end;

procedure TPrintCenterPreviewTests.StalePreviewResultRejected;
var
  Token: Int64;
  Preview: TPrintCenterProofPreview;
  Snapshot: TPrintCenterDispatchSnapshot;
begin
  LoadDefault;
  Snapshot := FController.ReadDispatchSnapshot(MakeCenterDispatchUUID);
  Token := FController.BeginRequest;
  Preview := FController.ReadProofPreview(Snapshot.Rows[0]);
  FController.CancelRequests;
  Assert.AreEqual(Ord(pcoStaleResult), Ord(FController.ApplyProofPreview(Token, Preview)));
  Assert.IsFalse(FController.CurrentPreview.Valid);
  Assert.AreEqual(0, FController.CachedPreviewCount);
end;

procedure TPrintCenterPreviewTests.StaleDispatchResultRejected;
var
  Token: Int64;
  Snapshot: TPrintCenterDispatchSnapshot;
begin
  Token := FController.BeginRequest;
  Snapshot := FController.ReadDispatchSnapshot(MakeCenterDispatchUUID);
  FController.CancelRequests;
  Assert.AreEqual(Ord(pcoStaleResult), Ord(FController.ApplyDispatchSnapshot(Token, Snapshot)));
  Assert.IsTrue(IsEqualGUID(FController.CurrentDispatch, TGUID.Empty));
  Assert.AreEqual(0, Integer(Length(FController.Boxes)));
end;

procedure TPrintCenterPreviewTests.FailedReadIsNotReportedAsProfileError;
begin
  FCatalog.SeedSingle;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  FCatalog.FailReadProof := True;
  FController.PreviewByItemBox(20, 1);
  Assert.AreEqual('PREVIEW_READ_FAILED', FController.CurrentPreview.ErrorCode);
  Assert.Contains(FController.CurrentPreview.Detail, 'database is unavailable');
  FCatalog.FailReadProof := False;
  FController.PreviewByItemBox(20, 1);
  Assert.IsTrue(FController.CurrentPreview.Valid, 'The preview must recover with the database');
end;

procedure TPrintCenterPreviewTests.MissingBindingIsNotReportedAsHeldQueue;
var
  Summary: TPrintCenterPrintSummary;

  function Warnings: string;
  begin
    Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
    Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectAll));
    Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildSummary(Summary)));
    Assert.IsFalse(Summary.ProductionSubmissionEnabled);
    Result := string.Join('|', Summary.Warnings);
  end;

begin
  FCatalog.SeedSingle;
  FController.SetApprovedBinding(Default(TPrintCenterApprovedBinding));
  Assert.IsFalse(Warnings.Contains('queue is held'), 'No binding was selected');
  Assert.Contains(Warnings, 'No approved printer binding is active');
  FCatalog.Binding.OnHold := True;
  FCatalog.Binding.Approved := True;
  FController.SetApprovedBinding(MakeCenterBinding);
  Assert.Contains(Warnings, 'Print queue is held');
end;

procedure TPrintCenterPreviewTests.DispatchChangeClearsSelectionAndCache;
var
  I: Integer;
  NewDispatch: TGUID;
  NewRows: TArray<TIssuedLabelRow>;
begin
  LoadDefault;
  FController.SetBoxSelected(20, 40, True);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Assert.IsTrue(FController.CachedPreviewCount > 0);
  NewDispatch := StringToGUID('{22345678-1234-4234-8234-123456789012}');
  SetLength(NewRows, Length(FCatalog.Rows));
  for I := 0 to High(FCatalog.Rows) do
  begin
    NewRows[I] := FCatalog.Rows[I];
    NewRows[I].DispatchUUID := NewDispatch;
  end;
  FCatalog.Rows := NewRows;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(NewDispatch)));
  Assert.AreEqual(0, FController.SelectedLabelCount);
  Assert.AreEqual(0, FController.CachedPreviewCount);
  Assert.IsFalse(FController.CurrentPreview.Valid);
  Assert.AreEqual(5, Integer(Length(FController.Boxes)));
  Assert.IsTrue(IsEqualGUID(NewDispatch, FController.CurrentDispatch));
end;

end.

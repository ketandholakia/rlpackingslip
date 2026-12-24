unit RL.PrintCenterSearchProductTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.DispatchWorkflow,
  RL.IssuedLabelCatalog,
  RL.PrintQueue,
  RL.PrintRequestTypes,
  RL.PrintProofValidation,
  RL.PrintRequests,
  RL.PrintCenterModels,
  RL.PrintCenterController,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPrintCenterSearchProductTests = class
  private
    FCatalog: TPrintCenterTestCatalog;
    FRepo: TPrintCenterTestRepository;
    FWorkflowStore: TPrintCenterTestWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRequests: TPrintRequestService;
    FController: TPrintCenterController;
    procedure BuildFixture;
    procedure LoadDefault;
    function MakeDispatchRow(ID: Int64; const Number: string;
      State: TDispatchState = dsIssued): TDispatchListRow;
    procedure SetSnapshot(Index: Integer; const Code, LabelName: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure SearchDispatchNumberForwardedTrimmed;
    [Test] procedure SearchEmptyDispatchNumberAllowed;
    [Test] procedure SearchRejectsOverlongDispatchNumber;
    [Test] procedure SearchDispatchNumberDoesNotClientFilterReturnedPage;
    [Test] procedure SearchPreservesBeforeIdAndHistoricalCriteria;
    [Test] procedure HistoricalProductSnapshotDisplayedInProductAndBoxRows;
    [Test] procedure MissingHistoricalProductFieldsClearlyUnavailable;
    [Test] procedure MissingCodeWithIssuedLabelNameIsDistinguished;
    [Test] procedure StableProductIdPreservedWithHistoricalCode;
    [Test] procedure RepeatedProductUsesHistoricalDisplayAcrossItems;
    [Test] procedure PreviewProofRetainsImmutableLabelName;
    [Test] procedure HistoricalProductDisplaySurvivesRefresh;
  end;

implementation

procedure TPrintCenterSearchProductTests.BuildFixture;
begin
  FCatalog := TPrintCenterTestCatalog.Create;
  FRepo := TPrintCenterTestRepository.Create;
  FRepo.Supervisor := True;
  FWorkflowStore := TPrintCenterTestWorkflowStore.Create;
  FWorkflow := TDispatchWorkflowService.Create(FWorkflowStore, nil);
  FRequests := TPrintRequestService.Create(FCatalog, FRepo, FRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  FController := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    MakeCenterAuth('RL_SUPERVISOR'), MakeQualifiedPolicy);
  FController.SetApprovedBinding(MakeCenterBinding);
end;

procedure TPrintCenterSearchProductTests.Setup;
begin
  BuildFixture;
end;

procedure TPrintCenterSearchProductTests.TearDown;
begin
  FController.Free;
  FRequests.Free;
  FWorkflow.Free;
end;

procedure TPrintCenterSearchProductTests.LoadDefault;
begin
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
end;

function TPrintCenterSearchProductTests.MakeDispatchRow(ID: Int64;
  const Number: string; State: TDispatchState): TDispatchListRow;
begin
  Result := Default(TDispatchListRow);
  Result.ID := ID;
  Result.DraftID := MakeCenterDispatchUUID;
  Result.DispatchNumber := Number;
  Result.Revision := 1;
  Result.State := State;
  Result.HasIssue := State in [dsIssued, dsClosed, dsCancelled];
end;

procedure TPrintCenterSearchProductTests.SetSnapshot(Index: Integer;
  const Code, LabelName: string);
begin
  FCatalog.Rows[Index].ProductCodeSnapshot := Code;
  FCatalog.Rows[Index].LabelNameSnapshot := LabelName;
  FCatalog.Rows[Index].UnitNameSnapshot := 'NOS';
  FCatalog.Rows[Index].HasHistoricalProduct := (Code <> '') and (LabelName <> '');
end;

procedure TPrintCenterSearchProductTests.SearchDispatchNumberForwardedTrimmed;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  SetLength(FWorkflowStore.Rows, 1);
  FWorkflowStore.Rows[0] := MakeDispatchRow(100, 'D-123');
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.DispatchNumber := '  D-123  ';
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SearchDispatches(Criteria, False, Rows)));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual('D-123', FWorkflowStore.LastCriteria.DispatchNumber);
  Assert.AreEqual(1, FWorkflowStore.SearchCalls);
end;

procedure TPrintCenterSearchProductTests.SearchEmptyDispatchNumberAllowed;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  FWorkflowStore.Rows := nil;
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.DispatchNumber := '';
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SearchDispatches(Criteria, False, Rows)));
  Assert.AreEqual('', FWorkflowStore.LastCriteria.DispatchNumber);
end;

procedure TPrintCenterSearchProductTests.SearchRejectsOverlongDispatchNumber;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.DispatchNumber := StringOfChar('D', 61);
  Assert.AreEqual(Ord(pcoValidationFailed), Ord(FController.SearchDispatches(Criteria, False, Rows)));
  Assert.AreEqual(0, FWorkflowStore.SearchCalls);
end;

procedure TPrintCenterSearchProductTests.SearchDispatchNumberDoesNotClientFilterReturnedPage;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  SetLength(FWorkflowStore.Rows, 1);
  FWorkflowStore.Rows[0] := MakeDispatchRow(99, 'D-999');
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.DispatchNumber := 'D-123';
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SearchDispatches(Criteria, False, Rows)));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual('D-999', Rows[0].DispatchNumber);
  Assert.AreEqual('D-123', FWorkflowStore.LastCriteria.DispatchNumber);
end;

procedure TPrintCenterSearchProductTests.SearchPreservesBeforeIdAndHistoricalCriteria;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  SetLength(FWorkflowStore.Rows, 1);
  FWorkflowStore.Rows[0] := MakeDispatchRow(499, 'D-499', dsClosed);
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.State := dsClosed;
  Criteria.BeforeID := 500;
  Criteria.DispatchNumber := 'D-499';
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SearchDispatches(Criteria, True, Rows)));
  Assert.AreEqual(Int64(500), FWorkflowStore.LastCriteria.BeforeID);
  Assert.AreEqual(Ord(dsClosed), Ord(FWorkflowStore.LastCriteria.State));
  Assert.AreEqual('D-499', FWorkflowStore.LastCriteria.DispatchNumber);
end;

procedure TPrintCenterSearchProductTests.HistoricalProductSnapshotDisplayedInProductAndBoxRows;
var
  Products: TArray<TPrintCenterProductRow>;
  Boxes: TArray<TPrintCenterBoxRow>;
begin
  SetSnapshot(0, 'HIST-CODE', 'Historical product label');
  SetSnapshot(1, 'HIST-CODE', 'Historical product label');
  LoadDefault;
  Products := FController.Products;
  Boxes := FController.Boxes;
  Assert.AreEqual('HIST-CODE', Products[0].ProductCode);
  Assert.AreEqual('Historical product label', Products[0].ProductName);
  Assert.AreEqual('HIST-CODE', Boxes[0].ProductCode);
  Assert.AreEqual('Historical product label', Boxes[0].ProductName);
  Assert.AreEqual('Frozen label 100', Boxes[0].LabelName);
end;

procedure TPrintCenterSearchProductTests.MissingHistoricalProductFieldsClearlyUnavailable;
var
  Products: TArray<TPrintCenterProductRow>;
  Boxes: TArray<TPrintCenterBoxRow>;
begin
  LoadDefault;
  Products := FController.Products;
  Boxes := FController.Boxes;
  Assert.AreEqual(Int64(100), Products[0].ProductID);
  Assert.IsTrue(Pos('Unavailable', Products[0].ProductCode) > 0);
  Assert.IsTrue(Pos('Unavailable', Products[0].ProductName) > 0);
  Assert.IsTrue(Pos('Unavailable', Boxes[0].ProductCode) > 0);
  Assert.IsTrue(Pos('Unavailable', Boxes[0].ProductName) > 0);
  Assert.AreEqual('Frozen label 100', Boxes[0].LabelName);
end;

procedure TPrintCenterSearchProductTests.MissingCodeWithIssuedLabelNameIsDistinguished;
var
  Products: TArray<TPrintCenterProductRow>;
  Boxes: TArray<TPrintCenterBoxRow>;
begin
  FCatalog.Rows[0].ProductCodeSnapshot := '';
  FCatalog.Rows[0].LabelNameSnapshot := 'Issued product label';
  FCatalog.Rows[0].HasHistoricalProduct := False;
  LoadDefault;
  Products := FController.Products;
  Boxes := FController.Boxes;
  Assert.IsTrue(Pos('Unavailable', Products[0].ProductCode) > 0);
  Assert.AreEqual('Issued product label', Products[0].ProductName);
  Assert.AreEqual('Issued product label', Boxes[0].ProductName);
  Assert.AreEqual('Frozen label 100', Boxes[0].LabelName);
end;

procedure TPrintCenterSearchProductTests.StableProductIdPreservedWithHistoricalCode;
var
  Products: TArray<TPrintCenterProductRow>;
begin
  SetSnapshot(0, 'CODE-OLD-100', 'Label 100');
  SetSnapshot(1, 'CODE-OLD-100', 'Label 100');
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetProductSelected(100, True)));
  Products := FController.Products;
  Assert.AreEqual(Int64(100), Products[0].ProductID);
  Assert.AreEqual('CODE-OLD-100', Products[0].ProductCode);
  Assert.AreEqual(4, FController.SelectedLabelCount);
end;

procedure TPrintCenterSearchProductTests.RepeatedProductUsesHistoricalDisplayAcrossItems;
var
  Products: TArray<TPrintCenterProductRow>;
begin
  SetSnapshot(0, 'REP-CODE', 'Repeated label');
  SetSnapshot(1, 'REP-CODE', 'Repeated label');
  SetSnapshot(2, 'REP-CODE', 'Repeated label');
  SetSnapshot(3, 'REP-CODE', 'Repeated label');
  LoadDefault;
  Products := FController.Products;
  Assert.AreEqual(3, Integer(Length(Products)));
  Assert.AreEqual('REP-CODE', Products[0].ProductCode);
  Assert.AreEqual('REP-CODE', Products[1].ProductCode);
  Assert.AreEqual('Repeated label', Products[0].ProductName);
  Assert.AreEqual('Repeated label', Products[1].ProductName);
end;

procedure TPrintCenterSearchProductTests.PreviewProofRetainsImmutableLabelName;
var
  Boxes: TArray<TPrintCenterBoxRow>;
begin
  SetSnapshot(0, 'SNAP-CODE', 'Snapshot product name');
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  Boxes := FController.Boxes;
  Assert.AreEqual('Frozen label 100', FController.CurrentPreview.LabelName);
  Assert.AreEqual('SNAP-CODE', Boxes[0].ProductCode);
end;

procedure TPrintCenterSearchProductTests.HistoricalProductDisplaySurvivesRefresh;
var
  Products: TArray<TPrintCenterProductRow>;
begin
  SetSnapshot(0, 'STABLE-CODE', 'Stable snapshot label');
  SetSnapshot(1, 'STABLE-CODE', 'Stable snapshot label');
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadCurrentDispatch));
  Products := FController.Products;
  Assert.AreEqual('STABLE-CODE', Products[0].ProductCode);
  Assert.AreEqual('Stable snapshot label', Products[0].ProductName);
end;

end.

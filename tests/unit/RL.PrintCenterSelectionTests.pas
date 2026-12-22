unit RL.PrintCenterSelectionTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.DispatchWorkflow,
  RL.IssuedLabelCatalog,
  RL.PrintQueue,
  RL.PrintRequestTypes,
  RL.PrintRequests,
  RL.PrintCenterModels,
  RL.PrintCenterController,
  RL.PrintCenterQueue,
  RL.PrintProofValidation,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPrintCenterSelectionTests = class
  private
    FCatalog: TPrintCenterTestCatalog;
    FRepo: TPrintCenterTestRepository;
    FWorkflowStore: TPrintCenterTestWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRequests: TPrintRequestService;
    FQueueReader: TPrintCenterTestQueueReader;
    FQueueReaderKeepAlive: IPrintCenterQueueReader;
    FAuth: TPrintCenterAuthorization;
    FController: TPrintCenterController;
    FQueueController: TPrintCenterQueueController;
    procedure CreateController(const Policy: TPrintCenterProductionPolicy;
      const RoleName: string = 'RL_SUPERVISOR');
    procedure LoadDefault;
    procedure SelectFirstBox;
    function QualifiedPolicy: TPrintCenterProductionPolicy;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure SearchDefaultsToIssuedEligible;
    [Test] procedure SearchHistoryExplicitPreservesCriteria;
    [Test] procedure SearchPermissionDeniedForUnsupportedRole;
    [Test] procedure DispatchLoadBuildsHeaderProductsAndBoxes;
    [Test] procedure DispatchEmptyCatalogIsNotSelectable;
    [Test] procedure SelectAllEligibleBoxes;
    [Test] procedure SetBoxSelectedTogglesStableIdentity;
    [Test] procedure SetItemSelectedSelectsAllBoxes;
    [Test] procedure SetItemSelectedFalseClearsItem;
    [Test] procedure SetProductSelectedRepeatedItems;
    [Test] procedure ProductPartialSelectionIndicator;
    [Test] procedure ProductAllSelectionIndicator;
    [Test] procedure DuplicateBoxNumbersRemainDistinct;
    [Test] procedure SelectBoxRangeAddsBoxes;
    [Test] procedure SelectBoxRangeRejectsReversedRange;
    [Test] procedure SelectBoxRangeRejectsGap;
    [Test] procedure SelectBoxRangeRejectsOverlappingSelection;
    [Test] procedure SetBoxRejectsForeignIdentity;
    [Test] procedure ClearSelectionClearsSelectionAndNavigation;
    [Test] procedure SelectionSurvivesHarmlessRefresh;
    [Test] procedure SelectionInvalidatedWhenLabelSuperseded;
    [Test] procedure CopiesDefaultToOne;
    [Test] procedure AdditionalCopiesRequireConfirmation;
    [Test] procedure ConfirmAdditionalCopiesUnlocksCopies;
    [Test] procedure CopiesRejectOutOfBounds;
    [Test] procedure CopiesRejectExpandedOverflow;
    [Test] procedure SummarySeparatesBoxesFromProductQuantities;
    [Test] procedure SummaryShowsProductionGateWarning;
    [Test] procedure ConfirmationContainsRequiredDetails;
    [Test] procedure ConfirmationDisabledByProductionPolicy;
    [Test] procedure ConfirmationDisabledWhenCopiesUnconfirmed;
    [Test] procedure SubmitBlockedByProductionPolicy;
    [Test] procedure SubmitBlockedByBackendUnavailable;
    [Test] procedure SubmitBlockedByQualificationOrBinding;
    [Test] procedure SubmitRequiresExplicitConfirmation;
    [Test] procedure SubmitQualifiedSelectionEnqueuesOnce;
    [Test] procedure SubmitReentrantGuardPreventsDuplicate;
    [Test] procedure SubmitUnknownOutcomePreventsAutomaticRetry;
    [Test] procedure BindingProfileMismatchWarnsAndBlocksConfirmation;
    [Test] procedure AgentStatusHonestUnavailableState;
    [Test] procedure RoleAuthorizationMatrix;
  end;

implementation

procedure TPrintCenterSelectionTests.CreateController(
  const Policy: TPrintCenterProductionPolicy; const RoleName: string);
begin
  FController.Free;
  FAuth := MakeCenterAuth(RoleName);
  FController := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    FAuth, Policy);
  FQueueController.Free;
  FQueueController := TPrintCenterQueueController.Create(FRequests, FQueueReader, FAuth);
end;

procedure TPrintCenterSelectionTests.Setup;
begin
  FCatalog := TPrintCenterTestCatalog.Create;
  FRepo := TPrintCenterTestRepository.Create;
  FRepo.Supervisor := True;
  FWorkflowStore := TPrintCenterTestWorkflowStore.Create;
  FWorkflow := TDispatchWorkflowService.Create(FWorkflowStore, nil);
  FRequests := TPrintRequestService.Create(FCatalog, FRepo, FRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  FQueueReader := TPrintCenterTestQueueReader.Create;
  FQueueReaderKeepAlive := FQueueReader;
  FController := nil;
  FQueueController := nil;
  CreateController(MakeQualifiedPolicy, 'RL_SUPERVISOR');
  FController.SetApprovedBinding(MakeCenterBinding);
end;

procedure TPrintCenterSelectionTests.TearDown;
begin
  FController.Free;
  FQueueController.Free;
  FRequests.Free;
  FWorkflow.Free;
  FQueueReaderKeepAlive := nil;
end;

function TPrintCenterSelectionTests.QualifiedPolicy: TPrintCenterProductionPolicy;
begin
  Result := MakeQualifiedPolicy;
end;

procedure TPrintCenterSelectionTests.LoadDefault;
begin
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
end;

procedure TPrintCenterSelectionTests.SelectFirstBox;
begin
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FController.SetBoxSelected(20, 40, True)));
end;

procedure TPrintCenterSelectionTests.SearchDefaultsToIssuedEligible;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
  Row: TDispatchListRow;
begin
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.State := dsAny;
  Row := Default(TDispatchListRow);
  Row.ID := 10;
  Row.DraftID := MakeCenterDispatchUUID;
  Row.DispatchNumber := 'D1';
  Row.Revision := 1;
  Row.State := dsIssued;
  SetLength(FWorkflowStore.Rows, 1);
  FWorkflowStore.Rows[0] := Row;
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FController.SearchDispatches(Criteria, False, Rows)));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual(Ord(dsIssued), Ord(FWorkflowStore.LastCriteria.State));
  Assert.AreEqual(1, FWorkflowStore.SearchCalls);
end;

procedure TPrintCenterSelectionTests.SearchHistoryExplicitPreservesCriteria;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  Criteria := Default(TDispatchSearchCriteria);
  Criteria.State := dsClosed;
  FWorkflowStore.Rows := nil;
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FController.SearchDispatches(Criteria, True, Rows)));
  Assert.AreEqual(Ord(dsClosed), Ord(FWorkflowStore.LastCriteria.State));
end;

procedure TPrintCenterSelectionTests.SearchPermissionDeniedForUnsupportedRole;
var
  Criteria: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  CreateController(QualifiedPolicy, 'RL_ADMIN');
  Criteria := Default(TDispatchSearchCriteria);
  Assert.AreEqual(Ord(pcoPermissionDenied),
    Ord(FController.SearchDispatches(Criteria, True, Rows)));
  Assert.AreEqual(0, FWorkflowStore.SearchCalls);
end;

procedure TPrintCenterSelectionTests.DispatchLoadBuildsHeaderProductsAndBoxes;
var
  Products: TArray<TPrintCenterProductRow>;
  Boxes: TArray<TPrintCenterBoxRow>;
begin
  LoadDefault;
  Assert.AreEqual('D1', FController.Header.DispatchNumber);
  Assert.AreEqual('Frozen customer', FController.Header.CustomerName);
  Assert.AreEqual('000001', FController.Header.PONumber);
  Assert.AreEqual(150000, FController.Header.WidthUm);
  Assert.AreEqual(100000, FController.Header.HeightUm);
  Assert.AreEqual(Ord(pceEligible), Ord(FController.Header.Eligibility));
  Products := FController.Products;
  Assert.AreEqual(3, Integer(Length(Products)));
  Assert.AreEqual(Int64(100), Products[0].ProductID);
  Assert.AreEqual(2, Products[0].BoxCount);
  Assert.AreEqual(Int64(12000), Products[0].TotalQuantity);
  Assert.AreEqual(Int64(22), Products[2].ItemID);
  Boxes := FController.Boxes;
  Assert.AreEqual(5, Integer(Length(Boxes)));
  Assert.AreEqual(2, Boxes[0].BoxTotal);
  Assert.AreEqual(Int64(6000), Boxes[0].Quantity);
  Assert.AreEqual('4 ROLL X 1500', Boxes[0].PackingText);
end;

procedure TPrintCenterSelectionTests.DispatchEmptyCatalogIsNotSelectable;
var
  Summary: TPrintCenterPrintSummary;
begin
  SetLength(FCatalog.Rows, 0);
  LoadDefault;
  Assert.AreEqual(0, Integer(Length(FController.Boxes)));
  Assert.AreEqual(0, FController.SelectedLabelCount);
  Assert.AreEqual(Ord(pcoEmptySelection),
    Ord(FController.BuildSummary(Summary)));
end;

procedure TPrintCenterSelectionTests.SelectAllEligibleBoxes;
var
  Summary: TPrintCenterPrintSummary;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectAll));
  Assert.AreEqual(5, FController.SelectedLabelCount);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildSummary(Summary)));
  Assert.AreEqual(5, Summary.SelectedBoxes);
  Assert.AreEqual(3, Summary.SelectedProducts);
end;

procedure TPrintCenterSelectionTests.SetBoxSelectedTogglesStableIdentity;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetBoxSelected(20, 40, True)));
  Assert.AreEqual(1, FController.SelectedLabelCount);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetBoxSelected(20, 40, True)));
  Assert.AreEqual(1, FController.SelectedLabelCount);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetBoxSelected(20, 40, False)));
  Assert.AreEqual(0, FController.SelectedLabelCount);
end;

procedure TPrintCenterSelectionTests.SetItemSelectedSelectsAllBoxes;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetItemSelected(21, True)));
  Assert.AreEqual(2, FController.SelectedLabelCount);
  Assert.AreEqual(Int64(802), FController.SelectedLabels[0]);
  Assert.AreEqual(Int64(803), FController.SelectedLabels[1]);
end;

procedure TPrintCenterSelectionTests.SetItemSelectedFalseClearsItem;
begin
  LoadDefault;
  FController.SetItemSelected(20, True);
  FController.SetBoxSelected(22, 44, True);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetItemSelected(20, False)));
  Assert.AreEqual(1, FController.SelectedLabelCount);
  Assert.AreEqual(Int64(804), FController.SelectedLabels[0]);
end;

procedure TPrintCenterSelectionTests.SetProductSelectedRepeatedItems;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetProductSelected(100, True)));
  Assert.AreEqual(4, FController.SelectedLabelCount);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetProductSelected(100, False)));
  Assert.AreEqual(0, FController.SelectedLabelCount);
end;

procedure TPrintCenterSelectionTests.ProductPartialSelectionIndicator;
var
  Products: TArray<TPrintCenterProductRow>;
begin
  LoadDefault;
  FController.SetBoxSelected(20, 40, True);
  Products := FController.Products;
  Assert.AreEqual(Ord(pcssPartial), Ord(Products[0].SelectionState));
  Assert.AreEqual(1, Products[0].SelectedBoxCount);
  Assert.AreEqual(2, Products[0].BoxCount);
end;

procedure TPrintCenterSelectionTests.ProductAllSelectionIndicator;
var
  Products: TArray<TPrintCenterProductRow>;
begin
  LoadDefault;
  FController.SetProductSelected(100, True);
  Products := FController.Products;
  Assert.AreEqual(Ord(pcssAll), Ord(Products[0].SelectionState));
  Assert.AreEqual(2, Products[0].SelectedBoxCount);
  Assert.AreEqual(Ord(pcssAll), Ord(Products[1].SelectionState));
  Assert.AreEqual(2, Products[1].SelectedBoxCount);
  // The third item belongs to ProductID 200, so selecting ProductID 100 must not affect it.
  Assert.AreEqual(Int64(200), Products[2].ProductID);
  Assert.AreEqual(Ord(pcssNone), Ord(Products[2].SelectionState));
  Assert.AreEqual(0, Products[2].SelectedBoxCount);
end;

procedure TPrintCenterSelectionTests.DuplicateBoxNumbersRemainDistinct;
var
  PreviewA, PreviewB: TPrintCenterProofPreview;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(20, 1)));
  PreviewA := FController.CurrentPreview;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.PreviewByItemBox(21, 1)));
  PreviewB := FController.CurrentPreview;
  Assert.AreEqual(Int64(800), PreviewA.LabelID);
  Assert.AreEqual(Int64(802), PreviewB.LabelID);
  Assert.AreEqual(1, PreviewA.BoxNumber);
  Assert.AreEqual(1, PreviewB.BoxNumber);
  Assert.AreNotEqual(PreviewA.LabelID, PreviewB.LabelID);
end;

procedure TPrintCenterSelectionTests.SelectBoxRangeAddsBoxes;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectBoxRange(20, 1, 2)));
  Assert.AreEqual(2, FController.SelectedLabelCount);
  Assert.AreEqual(Int64(800), FController.SelectedLabels[0]);
  Assert.AreEqual(Int64(801), FController.SelectedLabels[1]);
end;

procedure TPrintCenterSelectionTests.SelectBoxRangeRejectsReversedRange;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoInvalidRange), Ord(FController.SelectBoxRange(20, 2, 1)));
  Assert.AreEqual(0, FController.SelectedLabelCount);
end;

procedure TPrintCenterSelectionTests.SelectBoxRangeRejectsGap;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoInvalidRange), Ord(FController.SelectBoxRange(20, 1, 3)));
  Assert.AreEqual(0, FController.SelectedLabelCount);
end;

procedure TPrintCenterSelectionTests.SelectBoxRangeRejectsOverlappingSelection;
begin
  LoadDefault;
  FController.SetBoxSelected(20, 40, True);
  Assert.AreEqual(Ord(pcoValidationFailed), Ord(FController.SelectBoxRange(20, 1, 2)));
  Assert.AreEqual(1, FController.SelectedLabelCount);
end;

procedure TPrintCenterSelectionTests.SetBoxRejectsForeignIdentity;
begin
  LoadDefault;
  Assert.AreEqual(Ord(pcoValidationFailed), Ord(FController.SetBoxSelected(99, 99, True)));
  Assert.AreEqual(0, FController.SelectedLabelCount);
end;

procedure TPrintCenterSelectionTests.ClearSelectionClearsSelectionAndNavigation;
begin
  LoadDefault;
  FController.SelectAll;
  Assert.AreEqual(5, FController.NavigationCount);
  FController.ClearSelection;
  Assert.AreEqual(0, FController.SelectedLabelCount);
  Assert.AreEqual(5, FController.NavigationCount);
end;

procedure TPrintCenterSelectionTests.SelectionSurvivesHarmlessRefresh;
begin
  LoadDefault;
  FController.SetBoxSelected(20, 40, True);
  FController.SetBoxSelected(21, 42, True);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadCurrentDispatch));
  Assert.AreEqual(2, FController.SelectedLabelCount);
  Assert.AreEqual(Int64(800), FController.SelectedLabels[0]);
  Assert.AreEqual(Int64(802), FController.SelectedLabels[1]);
end;

procedure TPrintCenterSelectionTests.SelectionInvalidatedWhenLabelSuperseded;
begin
  LoadDefault;
  FController.SetBoxSelected(20, 40, True);
  FController.SetBoxSelected(21, 42, True);
  FCatalog.Rows[2].PrintEligible := False;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadCurrentDispatch));
  Assert.AreEqual(1, FController.SelectedLabelCount);
  Assert.AreEqual(Int64(800), FController.SelectedLabels[0]);
  Assert.IsTrue(Length(FController.Warnings) > 0);
end;

procedure TPrintCenterSelectionTests.CopiesDefaultToOne;
begin
  LoadDefault;
  Assert.AreEqual(1, FController.Copies);
  Assert.IsTrue(FController.CopiesConfirmed);
end;

procedure TPrintCenterSelectionTests.AdditionalCopiesRequireConfirmation;
var
  Outcome: TPrintCenterOutcome;
begin
  LoadDefault;
  SelectFirstBox;
  Outcome := FController.SetCopies(2);
  Assert.AreEqual(Ord(pcoConfirmationRequired), Ord(Outcome));
  Assert.AreEqual(2, FController.Copies);
  Assert.IsFalse(FController.CopiesConfirmed);
end;

procedure TPrintCenterSelectionTests.ConfirmAdditionalCopiesUnlocksCopies;
begin
  LoadDefault;
  SelectFirstBox;
  FController.SetCopies(2);
  Assert.AreEqual(Ord(pcoConfirmationRequired),
    Ord(FController.ConfirmAdditionalCopies(False)));
  Assert.AreEqual(Ord(pcoSuccess),
    Ord(FController.ConfirmAdditionalCopies(True)));
  Assert.IsTrue(FController.CopiesConfirmed);
end;

procedure TPrintCenterSelectionTests.CopiesRejectOutOfBounds;
begin
  LoadDefault;
  SelectFirstBox;
  Assert.AreEqual(Ord(pcoInvalidCopyCount), Ord(FController.SetCopies(0)));
  Assert.AreEqual(Ord(pcoInvalidCopyCount), Ord(FController.SetCopies(-1)));
  Assert.AreEqual(Ord(pcoInvalidCopyCount), Ord(FController.SetCopies(101)));
  Assert.AreEqual(1, FController.Copies);
end;

procedure TPrintCenterSelectionTests.CopiesRejectExpandedOverflow;
begin
  FCatalog.SeedManyBoxes(101);
  LoadDefault;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectAll));
  Assert.AreEqual(Ord(pcoInvalidCopyCount), Ord(FController.SetCopies(100)));
  Assert.AreEqual(1, FController.Copies);
end;

procedure TPrintCenterSelectionTests.SummarySeparatesBoxesFromProductQuantities;
var
  Summary: TPrintCenterPrintSummary;
begin
  LoadDefault;
  SelectFirstBox;
  FController.SetCopies(2);
  FController.ConfirmAdditionalCopies(True);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildSummary(Summary)));
  Assert.AreEqual(1, Summary.SelectedBoxes);
  Assert.AreEqual(1, Summary.SelectedProducts);
  Assert.AreEqual(2, Summary.CopiesPerLabel);
  Assert.AreEqual(Int64(2), Summary.TotalPhysicalLabels);
  Assert.IsTrue(Summary.AdditionalCopyConfirmationRequired);
  Assert.IsTrue(Summary.CopiesConfirmed);
end;

procedure TPrintCenterSelectionTests.SummaryShowsProductionGateWarning;
var
  Summary: TPrintCenterPrintSummary;
begin
  CreateController(DefaultPrintCenterProductionPolicy, 'RL_OPERATOR');
  FController.SetApprovedBinding(MakeCenterBinding);
  LoadDefault;
  SelectFirstBox;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildSummary(Summary)));
  Assert.IsFalse(Summary.ProductionSubmissionEnabled);
  Assert.AreEqual('PRODUCTION_PRINTING_DISABLED', Summary.ProductionGateCode);
  Assert.IsTrue(Pos('production', LowerCase(Summary.QualificationStatus)) > 0);
end;

procedure TPrintCenterSelectionTests.ConfirmationContainsRequiredDetails;
var
  Confirmation: TPrintCenterConfirmation;
begin
  LoadDefault;
  FCatalog.Rows[0].HasPrintHistory := True;
  FController.LoadCurrentDispatch;
  SelectFirstBox;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildConfirmation(Confirmation)));
  Assert.IsTrue(Confirmation.CanConfirm);
  Assert.AreEqual('', Confirmation.DisabledReason);
  Assert.AreEqual('D1', Confirmation.Header.DispatchNumber);
  Assert.AreEqual('Frozen customer', Confirmation.Header.CustomerName);
  Assert.AreEqual('000001', Confirmation.Header.PONumber);
  Assert.IsTrue(Pos('TSC-TTP-384MT', Confirmation.PrinterText) > 0);
  Assert.IsTrue(Pos('150000', Confirmation.ApprovedStockText) > 0);
  Assert.IsTrue(Pos('1 selected box', Confirmation.BoxScopeText) > 0);
  Assert.IsTrue(Pos('history', LowerCase(Confirmation.OriginalHistoryText)) > 0);
  Assert.IsTrue(Pos('supervisor', LowerCase(Confirmation.ReprintWarning)) > 0);
end;

procedure TPrintCenterSelectionTests.ConfirmationDisabledByProductionPolicy;
var
  Confirmation: TPrintCenterConfirmation;
begin
  CreateController(DefaultPrintCenterProductionPolicy, 'RL_OPERATOR');
  FController.SetApprovedBinding(MakeCenterBinding);
  LoadDefault;
  SelectFirstBox;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildConfirmation(Confirmation)));
  Assert.IsFalse(Confirmation.CanConfirm);
  Assert.IsTrue(Pos('PRODUCTION_PRINTING_DISABLED', Confirmation.DisabledReason) > 0);
end;

procedure TPrintCenterSelectionTests.ConfirmationDisabledWhenCopiesUnconfirmed;
var
  Confirmation: TPrintCenterConfirmation;
begin
  LoadDefault;
  SelectFirstBox;
  FController.SetCopies(2);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildConfirmation(Confirmation)));
  Assert.IsFalse(Confirmation.CanConfirm);
  Assert.IsTrue(Pos('Additional copies', Confirmation.DisabledReason) > 0);
end;

procedure TPrintCenterSelectionTests.SubmitBlockedByProductionPolicy;
var
  Result: TPrintResult;
begin
  CreateController(DefaultPrintCenterProductionPolicy, 'RL_OPERATOR');
  FController.SetApprovedBinding(MakeCenterBinding);
  LoadDefault;
  SelectFirstBox;
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poProductionPrintingDisabled), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.IsTrue(Pos('PRODUCTION_PRINTING_DISABLED', FController.LastDetail) > 0);
end;

procedure TPrintCenterSelectionTests.SubmitBlockedByBackendUnavailable;
var
  Policy: TPrintCenterProductionPolicy;
  Result: TPrintResult;
begin
  Policy := QualifiedPolicy;
  Policy.PhysicalBackendAvailable := False;
  CreateController(Policy, 'RL_SUPERVISOR');
  FController.SetApprovedBinding(MakeCenterBinding);
  LoadDefault;
  SelectFirstBox;
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poBackendUnavailable), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterSelectionTests.SubmitBlockedByQualificationOrBinding;
var
  Policy: TPrintCenterProductionPolicy;
  Result: TPrintResult;
begin
  Policy := QualifiedPolicy;
  Policy.RendererQualified := False;
  CreateController(Policy, 'RL_SUPERVISOR');
  FController.SetApprovedBinding(MakeCenterBinding);
  LoadDefault;
  SelectFirstBox;
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poQualificationRequired), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  CreateController(QualifiedPolicy, 'RL_SUPERVISOR');
  FController.SetApprovedBinding(Default(TPrintCenterApprovedBinding));
  LoadDefault;
  SelectFirstBox;
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poBindingUnavailable), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterSelectionTests.SubmitRequiresExplicitConfirmation;
var
  Result: TPrintResult;
begin
  LoadDefault;
  SelectFirstBox;
  Result := FController.SubmitSelected(False);
  Assert.AreEqual(Ord(poInvalidCopyCount), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.AreEqual(Ord(pcoConfirmationRequired), Ord(FController.LastOutcome));
end;

procedure TPrintCenterSelectionTests.SubmitQualifiedSelectionEnqueuesOnce;
var
  Result: TPrintResult;
begin
  LoadDefault;
  SelectFirstBox;
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.IsTrue(Result.Receipt.JobID > 0);
  Assert.AreEqual(1, FRepo.Enqueues);
  Assert.IsFalse(FRepo.HasPending);
  Assert.IsFalse(FController.RecoveryRequired);
  Assert.IsFalse(FController.Submitting);
  Assert.IsTrue(Pos('physical output remains separate', FController.LastDetail) > 0);
end;

procedure TPrintCenterSelectionTests.SubmitReentrantGuardPreventsDuplicate;
var
  Result: TPrintResult;
  InnerOutcome: TPrintOutcome;
begin
  LoadDefault;
  SelectFirstBox;
  InnerOutcome := poSuccess;
  FRepo.DuringEnqueue :=
    procedure
    begin
      InnerOutcome := FController.SubmitSelected(True).Outcome;
    end;
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.AreEqual(Ord(poOperationInProgress), Ord(InnerOutcome));
  Assert.AreEqual(1, FRepo.Enqueues);
end;

procedure TPrintCenterSelectionTests.SubmitUnknownOutcomePreventsAutomaticRetry;
var
  Result: TPrintResult;
begin
  LoadDefault;
  SelectFirstBox;
  FRepo.FailEnqueue := True;
  FRepo.EnqueueFailure := poCommitOutcomeUnknown;
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poRecoveryRequired), Ord(Result.Outcome));
  Assert.IsTrue(FController.RecoveryRequired);
  Assert.AreEqual(1, FRepo.Enqueues);
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poRecoveryRequired), Ord(Result.Outcome));
  Assert.AreEqual(1, FRepo.Enqueues);
end;

procedure TPrintCenterSelectionTests.BindingProfileMismatchWarnsAndBlocksConfirmation;
var
  Binding: TPrintCenterApprovedBinding;
  Summary: TPrintCenterPrintSummary;
  Confirmation: TPrintCenterConfirmation;
  Result: TPrintResult;
begin
  Binding := MakeCenterBinding;
  Binding.ProfileRevision := 2;
  FController.SetApprovedBinding(Binding);
  LoadDefault;
  SelectFirstBox;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildSummary(Summary)));
  Assert.IsTrue(Pos('does not match', LowerCase(Summary.Warnings[0])) > 0);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildConfirmation(Confirmation)));
  Assert.IsFalse(Confirmation.CanConfirm);
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poBindingUnavailable), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterSelectionTests.AgentStatusHonestUnavailableState;
var
  Status: TPrintCenterAgentStatus;
begin
  CreateController(DefaultPrintCenterProductionPolicy, 'RL_OPERATOR');
  FController.SetApprovedBinding(MakeCenterBinding);
  LoadDefault;
  Status := FController.BuildAgentStatus;
  Assert.IsTrue(Status.ConfiguredQueueKnown);
  Assert.AreEqual('TSC-TTP-384MT', Status.ConfiguredQueue);
  Assert.IsFalse(Status.AgentAvailabilityKnown);
  Assert.IsFalse(Status.LastHeartbeatKnown);
  Assert.IsTrue(Status.BackendAvailabilityKnown);
  Assert.IsFalse(Status.BackendAvailable);
  Assert.IsTrue(Pos('Disabled', Status.BackendState) > 0);
  Assert.IsTrue(Pos('contract gap', LowerCase(Status.ContractGapDetail)) > 0);
end;

procedure TPrintCenterSelectionTests.RoleAuthorizationMatrix;
var
  OperatorAuth, SupervisorAuth, AdminAuth: TPrintCenterAuthorization;
begin
  OperatorAuth := MakeCenterAuth('RL_OPERATOR');
  SupervisorAuth := MakeCenterAuth('RL_SUPERVISOR');
  AdminAuth := MakeCenterAuth('RL_ADMIN');
  Assert.IsTrue(OperatorAuth.CanPrepare);
  Assert.IsTrue(OperatorAuth.CanObservePhysical);
  Assert.IsFalse(OperatorAuth.CanCancel);
  Assert.IsFalse(OperatorAuth.CanReconcile);
  Assert.IsFalse(OperatorAuth.CanReissue);
  Assert.IsTrue(SupervisorAuth.CanCancel);
  Assert.IsTrue(SupervisorAuth.CanReconcile);
  Assert.IsTrue(SupervisorAuth.CanReissue);
  Assert.IsTrue(SupervisorAuth.CanResolveJournal);
  Assert.IsFalse(AdminAuth.CanSearch);
  Assert.IsFalse(AdminAuth.CanSubmit);
end;

end.

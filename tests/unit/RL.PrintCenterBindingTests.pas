unit RL.PrintCenterBindingTests;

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
  TPrintCenterBindingTests = class
  private
    FCatalog: TPrintCenterTestCatalog;
    FRepo: TPrintCenterTestRepository;
    FWorkflowStore: TPrintCenterTestWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRequests: TPrintRequestService;
    FReader: TPrintCenterTestBindingReader;
    FReaderIntf: IPrintCenterBindingReader;
    FController: TPrintCenterController;
    procedure BuildFixture;
    procedure LoadAndSelect;
    function HashOf(Ch: Char): string;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure BindingRefreshUnavailableWithoutReader;
    [Test] procedure BindingRefreshOneDoesNotAutoSelect;
    [Test] procedure BindingRefreshMultipleDoesNotSelectArbitrarily;
    [Test] procedure BindingRefreshIncludeInactiveAndCursor;
    [Test] procedure BindingRefreshRejectsOversizedPageRequest;
    [Test] procedure BindingSelectionRejectsInvalidHash;
    [Test] procedure BindingSelectionRejectsNotFound;
    [Test] procedure BindingSelectionRejectsRevoked;
    [Test] procedure BindingSelectionRejectsStaleApproval;
    [Test] procedure BindingSelectionIgnoresCallerSuppliedFlags;
    [Test] procedure BindingRoleRestrictionAdminDenied;
    [Test] procedure BindingProfileMismatchBlocksConfirmationAndSubmit;
    [Test] procedure BindingStockMismatchBlocksSubmission;
    [Test] procedure BindingRevocationAfterSelectionBlocksSubmit;
    [Test] procedure BindingRevalidateDetectsRevocation;
    [Test] procedure BindingRevalidateDetectsStaleApproval;
    [Test] procedure BindingDiscoveryFailureMapsUnavailable;
    [Test] procedure BindingReadFailureMapsUnavailable;
  end;

implementation

function TPrintCenterBindingTests.HashOf(Ch: Char): string;
begin
  Result := StringOfChar(Ch, 64);
end;

procedure TPrintCenterBindingTests.BuildFixture;
begin
  FCatalog := TPrintCenterTestCatalog.Create;
  FRepo := TPrintCenterTestRepository.Create;
  FRepo.Supervisor := True;
  FWorkflowStore := TPrintCenterTestWorkflowStore.Create;
  FWorkflow := TDispatchWorkflowService.Create(FWorkflowStore, nil);
  FRequests := TPrintRequestService.Create(FCatalog, FRepo, FRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  FReader := TPrintCenterTestBindingReader.Create;
  FReaderIntf := FReader;
  FController := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    MakeCenterAuth('RL_SUPERVISOR'), MakeQualifiedPolicy, FReaderIntf);
end;

procedure TPrintCenterBindingTests.Setup;
begin
  BuildFixture;
end;

procedure TPrintCenterBindingTests.TearDown;
begin
  FController.Free;
  FReaderIntf := nil;
  FRequests.Free;
  FWorkflow.Free;
end;

procedure TPrintCenterBindingTests.LoadAndSelect;
begin
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectBinding(HashOf('a'))));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetBoxSelected(20, 40, True)));
end;

procedure TPrintCenterBindingTests.BindingRefreshUnavailableWithoutReader;
var
  Local: TPrintCenterController;
  Outcome: TPrintCenterBindingOutcome;
begin
  Local := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    MakeCenterAuth('RL_SUPERVISOR'), MakeQualifiedPolicy);
  try
    Assert.IsFalse(Local.BindingReaderAvailable);
    Outcome := Local.RefreshBindings(False, '', 100);
    Assert.AreEqual(Ord(pboUnavailable), Ord(Outcome));
  finally
    Local.Free;
  end;
end;

procedure TPrintCenterBindingTests.BindingRefreshOneDoesNotAutoSelect;
var
  Outcome: TPrintCenterBindingOutcome;
  Binding: TPrintCenterApprovedBinding;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  Outcome := FController.RefreshBindings(False, '', 100);
  Assert.AreEqual(Ord(pboSuccess), Ord(Outcome));
  Assert.AreEqual(1, Integer(Length(FController.Bindings)));
  Assert.AreEqual('', FController.Binding.BindingHash);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectBinding(HashOf('a'))));
  Binding := FController.Binding;
  Assert.AreEqual(HashOf('a'), Binding.BindingHash);
  Assert.AreEqual('TSC-TTP-384MT', Binding.QueueName);
  Assert.IsTrue(Binding.Active);
end;

procedure TPrintCenterBindingTests.BindingRefreshMultipleDoesNotSelectArbitrarily;
var
  Outcome: TPrintCenterBindingOutcome;
begin
  SetLength(FReader.Bindings, 3);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FReader.Bindings[1] := MakeCenterBindingRecord(HashOf('b'));
  FReader.Bindings[1].QueueName := 'SECOND-QUEUE';
  FReader.Bindings[2] := MakeCenterBindingRecord(HashOf('c'));
  Outcome := FController.RefreshBindings(False, '', 100);
  Assert.AreEqual(Ord(pboSuccess), Ord(Outcome));
  Assert.AreEqual(3, Integer(Length(FController.Bindings)));
  Assert.AreEqual('', FController.Binding.BindingHash);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectBinding(HashOf('b'))));
  Assert.AreEqual(HashOf('b'), FController.Binding.BindingHash);
  Assert.AreEqual('SECOND-QUEUE', FController.Binding.QueueName);
end;

procedure TPrintCenterBindingTests.BindingRefreshIncludeInactiveAndCursor;
var
  Outcome: TPrintCenterBindingOutcome;
begin
  SetLength(FReader.Bindings, 2);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FReader.Bindings[1] := MakeCenterBindingRecord(HashOf('b'));
  FReader.Bindings[1].Active := False;
  FReader.Bindings[1].Revoked := True;
  FReader.Bindings[1].QualificationState := 'REVOKED';
  FReader.Bindings[1].ApprovalStatus := 'REVOKED';
  Outcome := FController.RefreshBindings(False, '', 100);
  Assert.AreEqual(Ord(pboSuccess), Ord(Outcome));
  Assert.AreEqual(1, Integer(Length(FController.Bindings)));
  Assert.IsFalse(FReader.LastIncludeInactive);
  Outcome := FController.RefreshBindings(True, HashOf('a'), 100);
  Assert.AreEqual(Ord(pboSuccess), Ord(Outcome));
  Assert.AreEqual(1, Integer(Length(FController.Bindings)));
  Assert.AreEqual(HashOf('b'), FController.Bindings[0].BindingHash);
  Assert.IsTrue(FReader.LastIncludeInactive);
  Assert.AreEqual(HashOf('a'), FReader.LastAfterHash);
end;

procedure TPrintCenterBindingTests.BindingRefreshRejectsOversizedPageRequest;
var
  Outcome: TPrintCenterBindingOutcome;
begin
  Outcome := FController.RefreshBindings(False, '', 101);
  Assert.AreEqual(Ord(pboValidationFailed), Ord(Outcome));
  Assert.AreEqual(0, FReader.ListCalls);
end;

procedure TPrintCenterBindingTests.BindingSelectionRejectsInvalidHash;
begin
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(FController.SelectBinding('')));
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(FController.SelectBinding('not-a-hash')));
  Assert.AreEqual(0, FReader.ReadCalls);
  Assert.AreEqual('', FController.Binding.BindingHash);
end;

procedure TPrintCenterBindingTests.BindingSelectionRejectsNotFound;
begin
  FReader.Bindings := nil;
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(FController.SelectBinding(HashOf('a'))));
  Assert.AreEqual(1, FReader.ReadCalls);
  Assert.AreEqual('', FController.Binding.BindingHash);
end;

procedure TPrintCenterBindingTests.BindingSelectionRejectsRevoked;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FReader.Bindings[0].Active := False;
  FReader.Bindings[0].Revoked := True;
  FReader.Bindings[0].QualificationState := 'REVOKED';
  FReader.Bindings[0].ApprovalStatus := 'REVOKED';
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(FController.SelectBinding(HashOf('a'))));
  Assert.AreEqual('', FController.Binding.BindingHash);
  Assert.IsTrue(Pos('revoked', LowerCase(FController.LastDetail)) > 0);
end;

procedure TPrintCenterBindingTests.BindingSelectionRejectsStaleApproval;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FReader.Bindings[0].Active := False;
  FReader.Bindings[0].QualificationState := 'PROFILE_HASH_MISMATCH';
  FReader.Bindings[0].ApprovalStatus := 'STALE';
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(FController.SelectBinding(HashOf('a'))));
  Assert.AreEqual('', FController.Binding.BindingHash);
end;

procedure TPrintCenterBindingTests.BindingSelectionIgnoresCallerSuppliedFlags;
var
  Caller: TPrintCenterApprovedBinding;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  Caller := MakeCenterBinding(HashOf('a'));
  Caller.QueueName := 'FAKE-QUEUE';
  Caller.ProfileRevision := 99;
  Caller.BindingHash := HashOf('a');
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetApprovedBinding(Caller)));
  Assert.AreEqual('TSC-TTP-384MT', FController.Binding.QueueName);
  Assert.AreEqual(1, FController.Binding.ProfileRevision);
  Assert.AreEqual(FReader.Bindings[0].ProfileHash, FController.Binding.ProfileHash);
  Assert.AreEqual(1, FReader.ReadCalls);
end;

procedure TPrintCenterBindingTests.BindingRoleRestrictionAdminDenied;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FController.ApplyAuthorization(MakeCenterAuth('RL_ADMIN'));
  Assert.AreEqual(Ord(pboPermissionDenied), Ord(FController.RefreshBindings(False, '', 100)));
  Assert.AreEqual(Ord(pcoPermissionDenied), Ord(FController.SelectBinding(HashOf('a'))));
  Assert.AreEqual(0, FReader.ListCalls);
  Assert.AreEqual(0, FReader.ReadCalls);
end;

procedure TPrintCenterBindingTests.BindingProfileMismatchBlocksConfirmationAndSubmit;
var
  Confirmation: TPrintCenterConfirmation;
  Summary: TPrintCenterPrintSummary;
  Result: TPrintResult;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FReader.Bindings[0].ProfileRevision := 2;
  LoadAndSelect;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildSummary(Summary)));
  Assert.IsTrue(Pos('does not match', LowerCase(Summary.Warnings[0])) > 0);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildConfirmation(Confirmation)));
  Assert.IsFalse(Confirmation.CanConfirm);
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poBindingUnavailable), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterBindingTests.BindingStockMismatchBlocksSubmission;
var
  Confirmation: TPrintCenterConfirmation;
  Result: TPrintResult;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FReader.Bindings[0].StockIdentity := 0;
  FReader.Bindings[0].StockRevision := 0;
  LoadAndSelect;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.BuildConfirmation(Confirmation)));
  Assert.IsFalse(Confirmation.CanConfirm);
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poQualificationRequired), Ord(Result.Outcome));
  Assert.IsTrue(Pos('STOCK_UNQUALIFIED', FController.LastDetail) > 0);
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterBindingTests.BindingRevocationAfterSelectionBlocksSubmit;
var
  Result: TPrintResult;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  LoadAndSelect;
  FReader.Bindings[0].Active := False;
  FReader.Bindings[0].Revoked := True;
  FReader.Bindings[0].QualificationState := 'REVOKED';
  FReader.Bindings[0].ApprovalStatus := 'REVOKED';
  Result := FController.SubmitSelected(True);
  Assert.AreEqual(Ord(poBindingUnavailable), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.AreEqual('', FController.Binding.BindingHash);
  Assert.IsTrue(Pos('revoked', LowerCase(FController.LastDetail)) > 0);
end;

procedure TPrintCenterBindingTests.BindingRevalidateDetectsRevocation;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectBinding(HashOf('a'))));
  FReader.Bindings[0].Active := False;
  FReader.Bindings[0].Revoked := True;
  FReader.Bindings[0].QualificationState := 'REVOKED';
  FReader.Bindings[0].ApprovalStatus := 'REVOKED';
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(FController.RevalidateSelectedBinding));
end;

procedure TPrintCenterBindingTests.BindingRevalidateDetectsStaleApproval;
begin
  SetLength(FReader.Bindings, 1);
  FReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectBinding(HashOf('a'))));
  FReader.Bindings[0].Active := False;
  FReader.Bindings[0].QualificationState := 'PROFILE_REVISION_MISMATCH';
  FReader.Bindings[0].ApprovalStatus := 'STALE';
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(FController.RevalidateSelectedBinding));
end;

procedure TPrintCenterBindingTests.BindingDiscoveryFailureMapsUnavailable;
begin
  FReader.FailList := True;
  Assert.AreEqual(Ord(pboDatabaseUnavailable), Ord(FController.RefreshBindings(False, '', 100)));
  Assert.IsTrue(Pos('failure', LowerCase(FController.LastDetail)) > 0);
end;

procedure TPrintCenterBindingTests.BindingReadFailureMapsUnavailable;
begin
  FReader.FailRead := True;
  Assert.AreEqual(Ord(pcoUnavailable), Ord(FController.SelectBinding(HashOf('a'))));
  Assert.IsTrue(Pos('DATABASE_UNAVAILABLE', FController.LastDetail) > 0);
end;

end.

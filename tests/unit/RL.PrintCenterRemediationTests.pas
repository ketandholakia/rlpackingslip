unit RL.PrintCenterRemediationTests;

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
  RL.PrintCenterQueue,
  RL.PrintCenterController,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPrintCenterRemediationTests = class
  private
    FCatalog: TPrintCenterTestCatalog;
    FRepo: TPrintCenterTestRepository;
    FWorkflowStore: TPrintCenterTestWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRequests: TPrintRequestService;
    FBindingReader: TPrintCenterTestBindingReader;
    FBindingReaderIntf: IPrintCenterBindingReader;
    FController: TPrintCenterController;
    FQueueReader: TPrintCenterTestQueueReader;
    FQueueReaderIntf: IPrintCenterQueueReader;
    function HashOf(Ch: Char): string;
    function PrepareReplacement: TPrintResult;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure QueueRefreshDeniedForUnsupportedRole;
    [Test] procedure QueueAuthorizationChangeInvalidatesToken;
    [Test] procedure PreparedReplacementRevalidatesBinding;
    [Test] procedure PreparedReplacementBlockedByQueueHold;
    [Test] procedure AuthorizationChangeInvalidatesPreparedRequest;
    [Test] procedure BindingChangeRejectedWhilePrepared;
    [Test] procedure SameAuthorizationKeepsPreparedRequest;
    [Test] procedure PreparedReplacementInvalidatedAfterSupersededDispatch;
  end;

implementation

function TPrintCenterRemediationTests.HashOf(Ch: Char): string;
begin
  Result := StringOfChar(Ch, 64);
end;

procedure TPrintCenterRemediationTests.Setup;
begin
  FCatalog := TPrintCenterTestCatalog.Create;
  FRepo := TPrintCenterTestRepository.Create;
  FRepo.Supervisor := True;
  FWorkflowStore := TPrintCenterTestWorkflowStore.Create;
  FWorkflow := TDispatchWorkflowService.Create(FWorkflowStore, nil);
  FRequests := TPrintRequestService.Create(FCatalog, FRepo, FRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  FBindingReader := TPrintCenterTestBindingReader.Create;
  SetLength(FBindingReader.Bindings, 2);
  FBindingReader.Bindings[0] := MakeCenterBindingRecord(HashOf('a'));
  FBindingReader.Bindings[1] := MakeCenterBindingRecord(HashOf('b'));
  FBindingReaderIntf := FBindingReader;
  FController := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    MakeCenterAuth('RL_SUPERVISOR'), MakeQualifiedPolicy, FBindingReaderIntf);
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SelectBinding(HashOf('a'))));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetBoxSelected(20, 40, True)));
  FQueueReader := TPrintCenterTestQueueReader.Create;
  FQueueReaderIntf := FQueueReader;
end;

procedure TPrintCenterRemediationTests.TearDown;
begin
  FController.Free;
  FQueueReaderIntf := nil;
  FBindingReaderIntf := nil;
  FRequests.Free;
  FWorkflow.Free;
end;

function TPrintCenterRemediationTests.PrepareReplacement: TPrintResult;
var
  Prior: TArray<TPrintSelection>;
begin
  SetLength(Prior, 1);
  Prior[0] := TPrintSelection.Original(800);
  Prior[0].PriorID := 55;
  Result := FController.PrepareReplacement('DAMAGED_LABEL', 'Torn label',
    'Photo evidence', Prior, True);
end;

procedure TPrintCenterRemediationTests.QueueRefreshDeniedForUnsupportedRole;
var
  QueueController: TPrintCenterQueueController;
  Page: TPrintCenterQueuePage;
  Detail: TPrintCenterQueueDetail;
begin
  QueueController := TPrintCenterQueueController.Create(FRequests, FQueueReaderIntf,
    MakeCenterAuth('RL_ADMIN'));
  try
    Page := QueueController.RefreshJobs(Default(TPrintCenterQueueFilter));
    Detail := QueueController.RefreshJobDetail(700, 0);
    Assert.AreEqual(Ord(pqoPermissionDenied), Ord(Page.Outcome));
    Assert.AreEqual(Ord(pqoPermissionDenied), Ord(Detail.Outcome));
    Assert.AreEqual(0, FQueueReader.ListCalls);
    Assert.AreEqual(0, FQueueReader.DetailCalls);
  finally
    QueueController.Free;
  end;
end;

procedure TPrintCenterRemediationTests.QueueAuthorizationChangeInvalidatesToken;
var
  QueueController: TPrintCenterQueueController;
  Token: Int64;
  Page: TPrintCenterQueuePage;
begin
  QueueController := TPrintCenterQueueController.Create(FRequests, FQueueReaderIntf,
    MakeCenterAuth('RL_SUPERVISOR'));
  try
    Token := QueueController.BeginRequest;
    QueueController.ApplyAuthorization(MakeCenterAuth('RL_OPERATOR'));
    Assert.IsFalse(QueueController.IsCurrentRequest(Token));
    Page := QueueController.ApplyJobs(Token, FQueueReader.Page);
    Assert.AreEqual(Ord(pqoStaleResult), Ord(Page.Outcome));
    Assert.AreEqual(0, Integer(Length(QueueController.LastPage.Jobs)));
  finally
    QueueController.Free;
  end;
end;

procedure TPrintCenterRemediationTests.PreparedReplacementRevalidatesBinding;
var
  Prepared, SubmitResult: TPrintResult;
begin
  Prepared := PrepareReplacement;
  Assert.AreEqual(Ord(poSuccess), Ord(Prepared.Outcome));
  Assert.IsFalse(IsEqualGUID(Prepared.UUID, TGUID.Empty));
  FBindingReader.Bindings[0].Active := False;
  FBindingReader.Bindings[0].Revoked := True;
  FBindingReader.Bindings[0].QualificationState := 'REVOKED';
  FBindingReader.Bindings[0].ApprovalStatus := 'REVOKED';
  SubmitResult := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poBindingUnavailable), Ord(SubmitResult.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.IsTrue(FRepo.HasPending);
  Assert.IsTrue(FController.RecoveryRequired);
  Assert.IsTrue(IsEqualGUID(FController.PreparedUUID, TGUID.Empty));
  SubmitResult := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poRecoveryRequired), Ord(SubmitResult.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterRemediationTests.PreparedReplacementBlockedByQueueHold;
var
  Prepared, SubmitResult: TPrintResult;
begin
  Prepared := PrepareReplacement;
  Assert.AreEqual(Ord(poSuccess), Ord(Prepared.Outcome));
  FCatalog.Binding.OnHold := True;
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  SubmitResult := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poQueueHeld), Ord(SubmitResult.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.IsTrue(FRepo.HasPending);
end;

procedure TPrintCenterRemediationTests.AuthorizationChangeInvalidatesPreparedRequest;
var
  Prepared, SubmitResult: TPrintResult;
begin
  Prepared := PrepareReplacement;
  Assert.AreEqual(Ord(poSuccess), Ord(Prepared.Outcome));
  Assert.IsFalse(IsEqualGUID(FController.PreparedUUID, TGUID.Empty));
  FController.ApplyAuthorization(MakeCenterAuth('RL_OPERATOR'));
  Assert.IsTrue(IsEqualGUID(FController.PreparedUUID, TGUID.Empty));
  Assert.IsTrue(FController.RecoveryRequired);
  SubmitResult := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poRecoveryRequired), Ord(SubmitResult.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterRemediationTests.BindingChangeRejectedWhilePrepared;
var
  Prepared: TPrintResult;
  Outcome: TPrintCenterOutcome;
begin
  Prepared := PrepareReplacement;
  Assert.AreEqual(Ord(poSuccess), Ord(Prepared.Outcome));
  Outcome := FController.SelectBinding(HashOf('b'));
  Assert.AreEqual(Ord(pcoBusy), Ord(Outcome));
  Assert.AreEqual(HashOf('a'), FController.Binding.BindingHash);
  Assert.IsFalse(IsEqualGUID(FController.PreparedUUID, TGUID.Empty));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterRemediationTests.PreparedReplacementInvalidatedAfterSupersededDispatch;
var
  Prepared, SubmitResult: TPrintResult;
begin
  Prepared := PrepareReplacement;
  Assert.AreEqual(Ord(poSuccess), Ord(Prepared.Outcome));
  FCatalog.Rows[0].PrintEligible := False;
  SubmitResult := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poDispatchSuperseded), Ord(SubmitResult.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.IsTrue(FRepo.HasPending);
  Assert.IsTrue(FController.RecoveryRequired);
  Assert.IsTrue(IsEqualGUID(FController.PreparedUUID, TGUID.Empty));
  SubmitResult := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poRecoveryRequired), Ord(SubmitResult.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterRemediationTests.SameAuthorizationKeepsPreparedRequest;
var
  Prepared, SubmitResult: TPrintResult;
begin
  Prepared := PrepareReplacement;
  Assert.AreEqual(Ord(poSuccess), Ord(Prepared.Outcome));
  FController.ApplyAuthorization(MakeCenterAuth('RL_SUPERVISOR'));
  Assert.IsFalse(IsEqualGUID(FController.PreparedUUID, TGUID.Empty));
  Assert.IsFalse(FController.RecoveryRequired);
  SubmitResult := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poSuccess), Ord(SubmitResult.Outcome));
  Assert.AreEqual(1, FRepo.Enqueues);
  Assert.IsFalse(FRepo.HasPending);
end;

end.

unit RL.PrintCenterQueueReaderTests;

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
  TPrintCenterQueueReaderTests = class
  private
    FCatalog: TPrintCenterTestCatalog;
    FRepo: TPrintCenterTestRepository;
    FWorkflowStore: TPrintCenterTestWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRequests: TPrintRequestService;
    FQueueRepo: TPrintCenterTestQueueRepository;
    FReader: TPrintCenterProtectedQueueReader;
    FQueueController: TPrintCenterQueueController;
    FController: TPrintCenterController;
    procedure BuildFixture;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ReaderListReturnsRepositoryPageAndFilter;
    [Test] procedure ReaderListDefaultsZeroMaxRowsToBoundedPage;
    [Test] procedure ReaderListRejectsNegativeJobAndCursor;
    [Test] procedure ReaderListRejectsMalformedRequestUUID;
    [Test] procedure ReaderListRejectsInvalidQueueState;
    [Test] procedure ReaderListRejectsOversizedRepositoryPage;
    [Test] procedure ReaderListRejectsInconsistentOrdering;
    [Test] procedure ReaderListMapsDatabaseFailure;
    [Test] procedure ReaderDetailPassesCursorsAndReturnsAttempts;
    [Test] procedure ReaderDetailRejectsInvalidIdentityOrCursor;
    [Test] procedure ReaderDetailRejectsOversizedOrUnorderedAttempts;
    [Test] procedure ReaderDetailMapsMissingJobWithoutLeakingExistence;
    [Test] procedure ReaderDetailMapsDatabaseFailure;
    [Test] procedure QueueControllerRefreshReentrancyRejected;
    [Test] procedure QueueControllerCursorFilterForwarded;
    [Test] procedure QueueControllerPermissionChangeDeniesSupervisorAction;
    [Test] procedure QueueControllerDisconnectAndReconnectStates;
    [Test] procedure QueueListPreservesCompleteHeaderAndSeparatePhysicalCount;
  end;

implementation

procedure TPrintCenterQueueReaderTests.BuildFixture;
begin
  FCatalog := TPrintCenterTestCatalog.Create;
  FRepo := TPrintCenterTestRepository.Create;
  FRepo.Supervisor := True;
  FWorkflowStore := TPrintCenterTestWorkflowStore.Create;
  FWorkflow := TDispatchWorkflowService.Create(FWorkflowStore, nil);
  FRequests := TPrintRequestService.Create(FCatalog, FRepo, FRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  FQueueRepo := TPrintCenterTestQueueRepository.Create;
  FReader := TPrintCenterProtectedQueueReader.Create(FQueueRepo);
  FQueueController := TPrintCenterQueueController.Create(FRequests, FReader,
    MakeCenterAuth('RL_SUPERVISOR'));
  FController := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    MakeCenterAuth('RL_SUPERVISOR'), MakeQualifiedPolicy);
  FController.SetApprovedBinding(MakeCenterBinding);
end;

procedure TPrintCenterQueueReaderTests.Setup;
begin
  BuildFixture;
end;

procedure TPrintCenterQueueReaderTests.TearDown;
begin
  FController.Free;
  FQueueController.Free;
  FReader.Free;
  FRequests.Free;
  FWorkflow.Free;
end;

procedure TPrintCenterQueueReaderTests.ReaderListReturnsRepositoryPageAndFilter;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
  Job: TPrintCenterQueueJob;
begin
  Job := MakeQueueJob(702, 'D-702', 'Customer 702');
  SetLength(FQueueRepo.Page.Jobs, 2);
  FQueueRepo.Page.Jobs[0] := Job;
  Job.JobID := 701;
  Job.DispatchNumber := 'D-701';
  FQueueRepo.Page.Jobs[1] := Job;
  Filter := Default(TPrintCenterQueueFilter);
  Filter.DispatchNumber := 'D-70';
  Filter.RequestUUID := '30000000-0000-4000-8000-000000000001';
  Filter.Requester := 'T05_OPERATOR';
  Filter.Status := 'SUBMITTED';
  Filter.MaxRows := 2;
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Page.Outcome));
  Assert.AreEqual(2, Integer(Length(Page.Jobs)));
  Assert.AreEqual(Int64(702), Page.Jobs[0].JobID);
  Assert.AreEqual('D-70', FQueueRepo.LastFilter.DispatchNumber);
  Assert.AreEqual('30000000-0000-4000-8000-000000000001', FQueueRepo.LastFilter.RequestUUID);
  Assert.AreEqual('T05_OPERATOR', FQueueRepo.LastFilter.Requester);
  Assert.AreEqual(2, FQueueRepo.LastFilter.MaxRows);
  Assert.IsTrue(Page.HasMore);
  Assert.AreEqual(Int64(701), Page.NextCursor);
end;

procedure TPrintCenterQueueReaderTests.ReaderListDefaultsZeroMaxRowsToBoundedPage;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  Filter := Default(TPrintCenterQueueFilter);
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Page.Outcome));
  Assert.AreEqual(PrintCenterMaxQueueRows, FQueueRepo.LastFilter.MaxRows);
  Assert.IsFalse(Page.HasMore);
end;

procedure TPrintCenterQueueReaderTests.ReaderListRejectsNegativeJobAndCursor;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  Filter := Default(TPrintCenterQueueFilter);
  Filter.JobID := -1;
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoValidationFailed), Ord(Page.Outcome));
  Assert.AreEqual(0, FQueueRepo.ListCalls);
  Filter := Default(TPrintCenterQueueFilter);
  Filter.AfterID := -1;
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoValidationFailed), Ord(Page.Outcome));
  Assert.AreEqual(0, FQueueRepo.ListCalls);
end;

procedure TPrintCenterQueueReaderTests.ReaderListRejectsMalformedRequestUUID;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  Filter := Default(TPrintCenterQueueFilter);
  Filter.RequestUUID := 'not-a-uuid';
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoValidationFailed), Ord(Page.Outcome));
  Assert.AreEqual(0, FQueueRepo.ListCalls);
end;

procedure TPrintCenterQueueReaderTests.ReaderListRejectsInvalidQueueState;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  Filter := Default(TPrintCenterQueueFilter);
  Filter.Status := 'FORCE_RESET';
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoValidationFailed), Ord(Page.Outcome));
  Assert.AreEqual(0, FQueueRepo.ListCalls);
end;

procedure TPrintCenterQueueReaderTests.ReaderListRejectsOversizedRepositoryPage;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
  Job: TPrintCenterQueueJob;
  I: Integer;
begin
  SetLength(FQueueRepo.Page.Jobs, 101);
  for I := 0 to 100 do
  begin
    Job := MakeQueueJob(1000 - I, 'D', 'Customer');
    FQueueRepo.Page.Jobs[I] := Job;
  end;
  Filter := Default(TPrintCenterQueueFilter);
  Filter.MaxRows := 100;
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoContractGap), Ord(Page.Outcome));
  Assert.AreEqual(0, Integer(Length(Page.Jobs)));
end;

procedure TPrintCenterQueueReaderTests.ReaderListRejectsInconsistentOrdering;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
  Job: TPrintCenterQueueJob;
begin
  SetLength(FQueueRepo.Page.Jobs, 2);
  FQueueRepo.Page.Jobs[0] := MakeQueueJob(700, 'D1', 'Customer');
  Job := MakeQueueJob(700, 'D1', 'Customer');
  FQueueRepo.Page.Jobs[1] := Job;
  Filter := Default(TPrintCenterQueueFilter);
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoContractGap), Ord(Page.Outcome));
  Assert.AreEqual(0, Integer(Length(Page.Jobs)));
end;

procedure TPrintCenterQueueReaderTests.ReaderListMapsDatabaseFailure;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  FQueueRepo.FailList := True;
  Filter := Default(TPrintCenterQueueFilter);
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoDatabaseUnavailable), Ord(Page.Outcome));
  Assert.IsTrue(Pos('failure', LowerCase(Page.Detail)) > 0);
end;

procedure TPrintCenterQueueReaderTests.ReaderDetailPassesCursorsAndReturnsAttempts;
var
  Detail: TPrintCenterQueueDetail;
begin
  FQueueRepo.Detail.Job := MakeQueueJob(700, 'D1', 'Customer');
  SetLength(FQueueRepo.Detail.Attempts, 2);
  FQueueRepo.Detail.Attempts[0] := MakeQueueAttempt(700, 11, 800, 'SUBMITTED');
  FQueueRepo.Detail.Attempts[1] := MakeQueueAttempt(700, 12, 801, 'UNKNOWN');
  Detail := FReader.ReadJobDetail(700, 10);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Detail.Outcome));
  Assert.AreEqual(Int64(700), FQueueRepo.LastJobID);
  Assert.AreEqual(Int64(10), FQueueRepo.LastAfterAttempt);
  Assert.AreEqual(PrintCenterMaxQueueRows, FQueueRepo.LastMaxRows);
  Assert.AreEqual(2, Integer(Length(Detail.Attempts)));
  Assert.IsTrue(Detail.Job.Known);
end;

procedure TPrintCenterQueueReaderTests.ReaderDetailRejectsInvalidIdentityOrCursor;
var
  Detail: TPrintCenterQueueDetail;
begin
  Detail := FReader.ReadJobDetail(0, 0);
  Assert.AreEqual(Ord(pqoValidationFailed), Ord(Detail.Outcome));
  Detail := FReader.ReadJobDetail(700, -1);
  Assert.AreEqual(Ord(pqoValidationFailed), Ord(Detail.Outcome));
  Assert.AreEqual(0, FQueueRepo.DetailCalls);
end;

procedure TPrintCenterQueueReaderTests.ReaderDetailRejectsOversizedOrUnorderedAttempts;
var
  Detail: TPrintCenterQueueDetail;
  I: Integer;
begin
  SetLength(FQueueRepo.Detail.Attempts, 2);
  FQueueRepo.Detail.Attempts[0] := MakeQueueAttempt(700, 20, 800, 'SUBMITTED');
  FQueueRepo.Detail.Attempts[1] := MakeQueueAttempt(700, 11, 801, 'UNKNOWN');
  Detail := FReader.ReadJobDetail(700, 0);
  Assert.AreEqual(Ord(pqoContractGap), Ord(Detail.Outcome));
  Assert.AreEqual(0, Integer(Length(Detail.Attempts)));
  SetLength(FQueueRepo.Detail.Attempts, 101);
  for I := 0 to 100 do
    FQueueRepo.Detail.Attempts[I] := MakeQueueAttempt(700, 1000 - I, 800, 'SUBMITTED');
  Detail := FReader.ReadJobDetail(700, 0);
  Assert.AreEqual(Ord(pqoContractGap), Ord(Detail.Outcome));
end;

procedure TPrintCenterQueueReaderTests.ReaderDetailMapsMissingJobWithoutLeakingExistence;
var
  Detail: TPrintCenterQueueDetail;
begin
  FQueueRepo.Detail.Job := Default(TPrintCenterQueueJob);
  FQueueRepo.Detail.Job.JobID := 700;
  FQueueRepo.Detail.Job.Known := False;
  FQueueRepo.Detail.Detail := '';
  Detail := FReader.ReadJobDetail(700, 0);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Detail.Outcome));
  Assert.IsFalse(Detail.Job.Known);
  Assert.IsTrue(Pos('not found or not visible', LowerCase(Detail.Detail)) > 0);
end;

procedure TPrintCenterQueueReaderTests.ReaderDetailMapsDatabaseFailure;
var
  Detail: TPrintCenterQueueDetail;
begin
  FQueueRepo.FailDetail := True;
  Detail := FReader.ReadJobDetail(700, 0);
  Assert.AreEqual(Ord(pqoDatabaseUnavailable), Ord(Detail.Outcome));
  Assert.IsTrue(Pos('failure', LowerCase(Detail.Detail)) > 0);
end;

procedure TPrintCenterQueueReaderTests.QueueControllerRefreshReentrancyRejected;
var
  Filter: TPrintCenterQueueFilter;
  Outer, Inner: TPrintCenterQueuePage;
begin
  FQueueRepo.Page.Jobs := nil;
  Filter := Default(TPrintCenterQueueFilter);
  Inner := Default(TPrintCenterQueuePage);
  FQueueRepo.OnList :=
    procedure
    begin
      FQueueRepo.OnList := nil;
      Inner := FQueueController.RefreshJobs(Filter);
    end;
  Outer := FQueueController.RefreshJobs(Filter);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Outer.Outcome));
  Assert.AreEqual(Ord(pqoBusy), Ord(Inner.Outcome));
  Assert.AreEqual(1, FQueueRepo.ListCalls);
end;

procedure TPrintCenterQueueReaderTests.QueueControllerCursorFilterForwarded;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  Filter := Default(TPrintCenterQueueFilter);
  Filter.AfterID := 700;
  Page := FQueueController.RefreshJobs(Filter);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Page.Outcome));
  Assert.AreEqual(Int64(700), FQueueRepo.LastFilter.AfterID);
end;

procedure TPrintCenterQueueReaderTests.QueueControllerPermissionChangeDeniesSupervisorAction;
var
  Outcome: TPrintOutcome;
begin
  Outcome := FQueueController.CancelRemaining(700, 'Supervisor cancel');
  Assert.AreEqual(Ord(poSuccess), Ord(Outcome));
  Assert.AreEqual(1, FRepo.Cancels);
  FQueueController.ApplyAuthorization(MakeCenterAuth('RL_OPERATOR'));
  Outcome := FQueueController.CancelRemaining(700, 'Operator cancel after role change');
  Assert.AreEqual(Ord(poPermissionDenied), Ord(Outcome));
  Assert.AreEqual(1, FRepo.Cancels);
end;

procedure TPrintCenterQueueReaderTests.QueueControllerDisconnectAndReconnectStates;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  Filter := Default(TPrintCenterQueueFilter);
  FQueueRepo.FailList := True;
  Page := FQueueController.RefreshJobs(Filter);
  Assert.AreEqual(Ord(pqoDatabaseUnavailable), Ord(Page.Outcome));
  FQueueRepo.FailList := False;
  SetLength(FQueueRepo.Page.Jobs, 1);
  FQueueRepo.Page.Jobs[0] := MakeQueueJob(700, 'D1', 'Customer');
  Page := FQueueController.RefreshJobs(Filter);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Page.Outcome));
  Assert.AreEqual(1, Integer(Length(Page.Jobs)));
end;

procedure TPrintCenterQueueReaderTests.QueueListPreservesCompleteHeaderAndSeparatePhysicalCount;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
  Job: TPrintCenterQueueJob;
begin
  Job := MakeQueueJob(700, 'D-700', 'Frozen customer');
  Job.RequestUUID := '30000000-0000-4000-8000-000000000700';
  Job.DispatchID := 900;
  Job.DispatchRevision := 2;
  Job.RequestType := 'REPRINT';
  Job.IsReplacement := True;
  Job.ReplacementCount := 1;
  Job.FirstPriorAttemptID := 55;
  Job.LabelCount := 1;
  Job.CopyCount := 2;
  Job.PreparedCount := 0;
  Job.ProcessingCount := 0;
  Job.PendingCount := 0;
  Job.SubmittedCount := 2;
  Job.UnknownCount := 0;
  Job.FailedSafeCount := 0;
  Job.CancelledCount := 0;
  Job.ConfirmedPhysicalCount := 1;
  Job.RecoveryRequired := False;
  Job.QueueState := 'SUBMITTED';
  Job.CurrentStatus := 'Submitted';
  Job.FailureCode := '';
  Job.FailureReason := 'no error';
  Job.FailureReasonKnown := True;
  SetLength(FQueueRepo.Page.Jobs, 1);
  FQueueRepo.Page.Jobs[0] := Job;
  Filter := Default(TPrintCenterQueueFilter);
  Filter.Status := 'SUBMITTED';
  Page := FReader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Page.Outcome));
  Assert.AreEqual('30000000-0000-4000-8000-000000000700', Page.Jobs[0].RequestUUID);
  Assert.IsTrue(Page.Jobs[0].IsReplacement);
  Assert.AreEqual(2, Page.Jobs[0].CopyCount);
  Assert.AreEqual(2, Page.Jobs[0].SubmittedCount);
  Assert.AreEqual(1, Page.Jobs[0].ConfirmedPhysicalCount);
  Assert.IsFalse(Page.Jobs[0].RecoveryRequired);
  Assert.IsTrue(Page.Jobs[0].FailureReasonKnown);
end;

end.

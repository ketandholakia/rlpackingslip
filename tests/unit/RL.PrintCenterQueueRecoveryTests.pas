unit RL.PrintCenterQueueRecoveryTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.DispatchWorkflow,
  RL.IssuedLabelCatalog,
  RL.PrintQueue,
  RL.PrintRequestTypes,
  RL.PrintRequestFingerprint,
  RL.PrintProofValidation,
  RL.PrintRequests,
  RL.PrintCenterModels,
  RL.PrintCenterController,
  RL.PrintCenterQueue,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPrintCenterQueueRecoveryTests = class
  private
    FCatalog: TPrintCenterTestCatalog;
    FRepo: TPrintCenterTestRepository;
    FWorkflowStore: TPrintCenterTestWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRequests: TPrintRequestService;
    FQueueReader: TPrintCenterTestQueueReader;
    FQueueReaderKeepAlive: IPrintCenterQueueReader;
    FQueueController: TPrintCenterQueueController;
    FController: TPrintCenterController;
    procedure CreateQueueController(const RoleName: string);
    procedure CreateCenterController(const RoleName: string;
      const Policy: TPrintCenterProductionPolicy);
    procedure LoadCenterDispatch;
    procedure SeedPending(Submitting: Boolean = False);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure QueueStatusMapsPreparedProcessingSubmitted;
    [Test] procedure QueueStatusMapsFailedSafeAndCancelled;
    [Test] procedure QueueStatusMapsUnresolvedUnknownToRecovery;
    [Test] procedure QueueStatusMapsResolvedUnknownSeparately;
    [Test] procedure QueueStatusMapsPhysicalConfirmationSeparately;
    [Test] procedure QueueStatusMapsHeldPreparedToRecovery;
    [Test] procedure QueueStatusLabelsAndPredicates;
    [Test] procedure ProtectedQueueListReportsExactContractGap;
    [Test] procedure ProtectedQueueDetailUsesExistingProtectedStatus;
    [Test] procedure ProtectedQueueDetailMapsDatabaseFailure;
    [Test] procedure QueueControllerRefreshJobsReturnsPage;
    [Test] procedure QueueControllerRefreshJobDetailReturnsAttempts;
    [Test] procedure QueueControllerStaleRefreshRejected;
    [Test] procedure QueueControllerStaleDetailRejected;
    [Test] procedure QueueControllerCancelRequiresSupervisor;
    [Test] procedure QueueControllerCancelSupervisorSuccess;
    [Test] procedure QueueControllerCancelRejectsInvalidReason;
    [Test] procedure QueueControllerReconcileRequiresSupervisor;
    [Test] procedure QueueControllerReconcileValidDecisions;
    [Test] procedure QueueControllerReconcileRejectsInvalidDecision;
    [Test] procedure QueueControllerObservationAllowedForOperator;
    [Test] procedure QueueControllerObservationRejectsInvalidEvent;
    [Test] procedure QueueControllerObservationDeniedSafely;
    [Test] procedure QueueControllerResolveJournalRequiresSupervisor;
    [Test] procedure QueueControllerResolveJournalSupervisorSuccess;
    [Test] procedure QueueControllerResolveJournalRequiresEvidence;
    [Test] procedure QueueControllerAgentStatusContractGap;
    [Test] procedure PrintOutcomeMappingForCenter;
    [Test] procedure ReplacementRequiresSupervisor;
    [Test] procedure ReplacementRequiresEvidenceAndPriorAttempt;
    [Test] procedure ReplacementQualifiedPreparesThenSubmits;
    [Test] procedure SubmitPreparedRequiresPreparedRequest;
    [Test] procedure ReplacementBlockedByProductionPolicy;
    [Test] procedure RecoverPendingUsesReadbackOnly;
    [Test] procedure QueueJobCanBuildFromSyntheticReader;
  end;

implementation

procedure TPrintCenterQueueRecoveryTests.Setup;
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
  FQueueController := nil;
  FController := nil;
  CreateQueueController('RL_SUPERVISOR');
  CreateCenterController('RL_SUPERVISOR', MakeQualifiedPolicy);
end;

procedure TPrintCenterQueueRecoveryTests.TearDown;
begin
  FController.Free;
  FQueueController.Free;
  FRequests.Free;
  FWorkflow.Free;
  FQueueReaderKeepAlive := nil;
end;

procedure TPrintCenterQueueRecoveryTests.CreateQueueController(const RoleName: string);
begin
  FQueueController.Free;
  FQueueController := TPrintCenterQueueController.Create(FRequests, FQueueReader,
    MakeCenterAuth(RoleName));
end;

procedure TPrintCenterQueueRecoveryTests.CreateCenterController(const RoleName: string;
  const Policy: TPrintCenterProductionPolicy);
begin
  FController.Free;
  FController := TPrintCenterController.Create(FWorkflow, FCatalog, FRequests,
    MakeCenterAuth(RoleName), Policy);
  FController.SetApprovedBinding(MakeCenterBinding);
end;

procedure TPrintCenterQueueRecoveryTests.LoadCenterDispatch;
begin
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.LoadDispatch(MakeCenterDispatchUUID)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(FController.SetBoxSelected(20, 40, True)));
end;

procedure TPrintCenterQueueRecoveryTests.SeedPending(Submitting: Boolean);
var
  Pending: TPendingPrintRequest;
begin
  Pending := Default(TPendingPrintRequest);
  with Pending.Command do
  begin
    DispatchUUID := MakeCenterDispatchUUID;
    CreateGUID(UUID);
    Scope := FRepo.Scope;
    Epoch := '00000000-0000-4000-8000-000000000001';
    Binding := StringOfChar('a', 64);
    Purpose := 'ORIGINAL';
    Reason := '';
    DispatchID := 10;
    ProfileID := 1;
    Revision := 1;
    ProfileRevision := 1;
    Confirmed := False;
    SetLength(Rows, 1);
    Rows[0] := TPrintSelection.Original(800, 1);
    Fingerprint := PrintRequestFingerprint(Pending.Command);
  end;
  Pending.Submitting := Submitting;
  FRepo.Pending := Pending;
  FRepo.HasPending := True;
end;

procedure TPrintCenterQueueRecoveryTests.QueueStatusMapsPreparedProcessingSubmitted;
begin
  Assert.AreEqual(Ord(pcsPrepared), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'PREPARED', ''))));
  Assert.AreEqual(Ord(pcsProcessing), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'SUBMITTING', ''))));
  Assert.AreEqual(Ord(pcsSubmitted), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'SUBMITTED', ''))));
end;

procedure TPrintCenterQueueRecoveryTests.QueueStatusMapsFailedSafeAndCancelled;
begin
  Assert.AreEqual(Ord(pcsFailedSafe), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'FAILED_SAFE', ''))));
  Assert.AreEqual(Ord(pcsCancelled), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'CANCELLED', ''))));
  Assert.AreEqual(Ord(pcsFailedSafe), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'VOID_WASTE', ''))));
end;

procedure TPrintCenterQueueRecoveryTests.QueueStatusMapsUnresolvedUnknownToRecovery;
begin
  Assert.AreEqual(Ord(pcsRecoveryRequired), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'UNKNOWN', ''))));
  Assert.IsTrue(QueueStatusRequiresRecovery(pcsRecoveryRequired));
end;

procedure TPrintCenterQueueRecoveryTests.QueueStatusMapsResolvedUnknownSeparately;
begin
  Assert.AreEqual(Ord(pcsUnknown), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'UNKNOWN', 'NO_REPRINT'))));
  Assert.IsFalse(QueueStatusRequiresRecovery(pcsUnknown));
end;

procedure TPrintCenterQueueRecoveryTests.QueueStatusMapsPhysicalConfirmationSeparately;
var
  Status: TPrintCenterQueueStatus;
begin
  Status := QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'CONFIRMED_PHYSICAL', ''));
  Assert.AreEqual(Ord(pcsPhysicallyConfirmed), Ord(Status));
  Assert.IsTrue(QueueStatusIsPhysical(Status));
  Assert.IsFalse(QueueStatusIsPhysical(pcsSubmitted));
end;

procedure TPrintCenterQueueRecoveryTests.QueueStatusMapsHeldPreparedToRecovery;
begin
  Assert.AreEqual(Ord(pcsRecoveryRequired), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'PREPARED', '', True))));
  Assert.AreEqual(Ord(pcsRecoveryRequired), Ord(QueueStatusFromCopyStatus(
    MakeCenterStatusRow(1, 800, 1, 1, 'SUBMITTING', '', True))));
end;

procedure TPrintCenterQueueRecoveryTests.QueueStatusLabelsAndPredicates;
begin
  Assert.AreEqual('Prepared', QueueStatusLabel(pcsPrepared));
  Assert.AreEqual('Processing', QueueStatusLabel(pcsProcessing));
  Assert.AreEqual('Submitted', QueueStatusLabel(pcsSubmitted));
  Assert.AreEqual('Failed safely', QueueStatusLabel(pcsFailedSafe));
  Assert.AreEqual('Unknown', QueueStatusLabel(pcsUnknown));
  Assert.AreEqual('Cancelled', QueueStatusLabel(pcsCancelled));
  Assert.AreEqual('Physically confirmed', QueueStatusLabel(pcsPhysicallyConfirmed));
  Assert.AreEqual('Recovery required', QueueStatusLabel(pcsRecoveryRequired));
  Assert.AreEqual('Unavailable', QueueStatusLabel(pcsUnavailable));
end;

procedure TPrintCenterQueueRecoveryTests.ProtectedQueueListReportsExactContractGap;
var
  Reader: IPrintCenterQueueReader;
  Repo: TPrintCenterTestQueueRepository;
  Page: TPrintCenterQueuePage;
  Filter: TPrintCenterQueueFilter;
begin
  Repo := TPrintCenterTestQueueRepository.Create;
  Repo.Page.Outcome := pqoContractGap;
  Repo.Page.Detail := 'Protected reader contract gap in synthetic repository.';
  Repo.Page.ContractGapDetail := 'Protected reader contract gap: no fabricated rows.';
  Reader := TPrintCenterProtectedQueueReader.Create(Repo);
  Filter := Default(TPrintCenterQueueFilter);
  Page := Reader.ListJobs(Filter);
  Assert.AreEqual(Ord(pqoContractGap), Ord(Page.Outcome));
  Assert.AreEqual(0, Integer(Length(Page.Jobs)));
  Assert.IsTrue(Pos('contract gap', LowerCase(Page.ContractGapDetail)) > 0);
  Assert.AreEqual(1, Repo.ListCalls);
end;

procedure TPrintCenterQueueRecoveryTests.ProtectedQueueDetailUsesExistingProtectedStatus;
var
  Reader: IPrintCenterQueueReader;
  Repo: TPrintCenterTestQueueRepository;
  Detail: TPrintCenterQueueDetail;
begin
  Repo := TPrintCenterTestQueueRepository.Create;
  Repo.Detail.Job := MakeQueueJob(700, 'D1', 'Frozen customer');
  Repo.Detail.Job.UnknownCount := 1;
  Repo.Detail.Job.PendingCount := 1;
  Repo.Detail.Job.SubmittedCount := 1;
  Repo.Detail.Job.RecoveryRequired := True;
  SetLength(Repo.Detail.Attempts, 3);
  Repo.Detail.Attempts[0] := MakeQueueAttempt(700, 11, 800, 'SUBMITTED');
  Repo.Detail.Attempts[1] := MakeQueueAttempt(700, 12, 800, 'UNKNOWN');
  Repo.Detail.Attempts[2] := MakeQueueAttempt(700, 13, 801, 'PREPARED');
  Repo.Detail.Attempts[1].RecoveryRequired := True;
  Reader := TPrintCenterProtectedQueueReader.Create(Repo);
  Detail := Reader.ReadJobDetail(700, 0);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Detail.Outcome));
  Assert.AreEqual(1, Repo.DetailCalls);
  Assert.AreEqual(3, Integer(Length(Detail.Attempts)));
  Assert.IsTrue(Detail.Job.Known);
  Assert.AreEqual(2, Detail.Job.LabelCount);
  Assert.AreEqual(1, Detail.Job.UnknownCount);
  Assert.AreEqual(1, Detail.Job.SubmittedCount);
  Assert.IsTrue(Detail.Job.RecoveryRequired);
  Assert.IsTrue(Detail.Attempts[0].ErrorReasonKnown);
  Assert.IsTrue(Detail.Attempts[1].RecoveryRequired);
end;

procedure TPrintCenterQueueRecoveryTests.ProtectedQueueDetailMapsDatabaseFailure;
var
  Reader: IPrintCenterQueueReader;
  Repo: TPrintCenterTestQueueRepository;
  Detail: TPrintCenterQueueDetail;
  Outcome: TPrintOutcome;
  Rows: TArray<TPrintCopyStatus>;
begin
  Repo := TPrintCenterTestQueueRepository.Create;
  Repo.FailDetail := True;
  Reader := TPrintCenterProtectedQueueReader.Create(Repo);
  Detail := Reader.ReadJobDetail(700, 0);
  Assert.AreEqual(Ord(pqoDatabaseUnavailable), Ord(Detail.Outcome));
  Assert.AreEqual(1, Repo.DetailCalls);
  FRepo.StatusFailure := poDatabaseUnavailable;
  Outcome := FRequests.RequestStatus(700, 0, Rows);
  Assert.AreEqual(Ord(poDatabaseUnavailable), Ord(Outcome));
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerRefreshJobsReturnsPage;
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  SetLength(FQueueReader.Page.Jobs, 1);
  FQueueReader.Page.Jobs[0] := MakeQueueJob(700, 'D1', 'Frozen customer');
  Filter := Default(TPrintCenterQueueFilter);
  Page := FQueueController.RefreshJobs(Filter);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Page.Outcome));
  Assert.AreEqual(1, Integer(Length(Page.Jobs)));
  Assert.AreEqual(1, FQueueReader.ListCalls);
  Assert.AreEqual(Int64(700), FQueueController.LastPage.Jobs[0].JobID);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerRefreshJobDetailReturnsAttempts;
var
  Detail: TPrintCenterQueueDetail;
begin
  SetLength(FQueueReader.Detail.Attempts, 1);
  FQueueReader.Detail.Attempts[0] := Default(TPrintCenterQueueAttempt);
  FQueueReader.Detail.Attempts[0].AttemptID := 11;
  FQueueReader.Detail.Job := MakeQueueJob(700, 'D1', 'Frozen customer');
  Detail := FQueueController.RefreshJobDetail(700, 0);
  Assert.AreEqual(Ord(pqoSuccess), Ord(Detail.Outcome));
  Assert.AreEqual(1, Integer(Length(Detail.Attempts)));
  Assert.AreEqual(1, FQueueReader.DetailCalls);
  Assert.AreEqual(Int64(11), FQueueController.LastJobDetail.Attempts[0].AttemptID);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerStaleRefreshRejected;
var
  Token: Int64;
  Page: TPrintCenterQueuePage;
begin
  Token := FQueueController.BeginRequest;
  FQueueController.CancelRequests;
  Page := FQueueController.ApplyJobs(Token, FQueueReader.Page);
  Assert.AreEqual(Ord(pqoStaleResult), Ord(Page.Outcome));
  Assert.AreEqual(0, Integer(Length(FQueueController.LastPage.Jobs)));
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerStaleDetailRejected;
var
  Token: Int64;
  Detail: TPrintCenterQueueDetail;
begin
  Token := FQueueController.BeginRequest;
  FQueueController.CancelRequests;
  Detail := FQueueController.ApplyJobDetail(Token, FQueueReader.Detail);
  Assert.AreEqual(Ord(pqoStaleResult), Ord(Detail.Outcome));
  Assert.AreEqual(0, Integer(Length(FQueueController.LastJobDetail.Attempts)));
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerCancelRequiresSupervisor;
var
  Outcome: TPrintOutcome;
begin
  CreateQueueController('RL_OPERATOR');
  Outcome := FQueueController.CancelRemaining(700, 'Operator tries cancel');
  Assert.AreEqual(Ord(poPermissionDenied), Ord(Outcome));
  Assert.AreEqual(0, FRepo.Cancels);
  Assert.IsTrue(Pos('Supervisor', FQueueController.LastDetail) > 0);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerCancelSupervisorSuccess;
var
  Outcome: TPrintOutcome;
begin
  Outcome := FQueueController.CancelRemaining(700, '  Cancel remaining prepared copies  ');
  Assert.AreEqual(Ord(poSuccess), Ord(Outcome));
  Assert.AreEqual(1, FRepo.Cancels);
  Assert.AreEqual(Int64(700), FRepo.LastCancelJob);
  Assert.AreEqual('Cancel remaining prepared copies', FRepo.LastCancelReason);
  Assert.AreEqual(Ord(poSuccess), Ord(FQueueController.LastOutcome));
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerCancelRejectsInvalidReason;
var
  Outcome: TPrintOutcome;
begin
  Outcome := FQueueController.CancelRemaining(700, '   ');
  Assert.AreEqual(Ord(poValidationFailed), Ord(Outcome));
  Assert.AreEqual(0, FRepo.Cancels);
  Outcome := FQueueController.CancelRemaining(0, 'valid reason');
  Assert.AreEqual(Ord(poValidationFailed), Ord(Outcome));
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerReconcileRequiresSupervisor;
var
  Outcome: TPrintOutcome;
begin
  CreateQueueController('RL_OPERATOR');
  Outcome := FQueueController.ReconcileUnknown(11, 'REPLACE', 'Observed damage');
  Assert.AreEqual(Ord(poPermissionDenied), Ord(Outcome));
  Assert.AreEqual(0, FRepo.Reconciles);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerReconcileValidDecisions;
var
  Outcome: TPrintOutcome;
begin
  Outcome := FQueueController.ReconcileUnknown(11, 'NO_REPRINT', 'Verified no output');
  Assert.AreEqual(Ord(poSuccess), Ord(Outcome));
  Assert.AreEqual(1, FRepo.Reconciles);
  Assert.AreEqual(Int64(11), FRepo.LastReconcileAttempt);
  Assert.AreEqual('NO_REPRINT', FRepo.LastReconcileDecision);
  Outcome := FQueueController.ReconcileUnknown(12, 'REPLACE', 'Verified missing label');
  Assert.AreEqual(Ord(poSuccess), Ord(Outcome));
  Assert.AreEqual(2, FRepo.Reconciles);
  Assert.AreEqual('REPLACE', FRepo.LastReconcileDecision);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerReconcileRejectsInvalidDecision;
var
  Outcome: TPrintOutcome;
begin
  Outcome := FQueueController.ReconcileUnknown(11, 'FORCE_RESET', 'Not allowed');
  Assert.AreEqual(Ord(poValidationFailed), Ord(Outcome));
  Assert.AreEqual(0, FRepo.Reconciles);
  Assert.IsTrue(Pos('NO_REPRINT/REPLACE', FQueueController.LastDetail) > 0);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerObservationAllowedForOperator;
var
  Outcome: TPrintOutcome;
begin
  CreateQueueController('RL_OPERATOR');
  Outcome := FQueueController.RecordPhysicalObservation(11, 'CONFIRMED_PHYSICAL',
    '  Operator inspected label  ');
  Assert.AreEqual(Ord(poSuccess), Ord(Outcome));
  Assert.AreEqual(1, FRepo.Observations);
  Assert.AreEqual(Int64(11), FRepo.LastObservationAttempt);
  Assert.AreEqual('CONFIRMED_PHYSICAL', FRepo.LastObservationEvent);
  Assert.AreEqual('Operator inspected label', FRepo.LastObservationReason);
  Assert.IsTrue(Pos('separately', FQueueController.LastDetail) > 0);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerObservationRejectsInvalidEvent;
var
  Outcome: TPrintOutcome;
begin
  Outcome := FQueueController.RecordPhysicalObservation(11, 'SPOOL_PRINTED', 'Invalid');
  Assert.AreEqual(Ord(poValidationFailed), Ord(Outcome));
  Assert.AreEqual(0, FRepo.Observations);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerObservationDeniedSafely;
var
  Outcome: TPrintOutcome;
begin
  CreateQueueController('RL_ADMIN');
  Outcome := FQueueController.RecordPhysicalObservation(11, 'VOID_WASTE', 'Admin denied');
  Assert.AreEqual(Ord(poPermissionDenied), Ord(Outcome));
  Assert.AreEqual(0, FRepo.Observations);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerResolveJournalRequiresSupervisor;
var
  Result: TPrintResult;
begin
  SeedPending(True);
  CreateQueueController('RL_OPERATOR');
  Result := FQueueController.ResolveRecoveryJournal(sraResolveVerifiedAbsent,
    'Operator attempts resolution');
  Assert.AreEqual(Ord(poPermissionDenied), Ord(Result.Outcome));
  Assert.IsTrue(Result.RecoveryRequiresSupervisor);
  Assert.IsTrue(FRepo.HasPending);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerResolveJournalSupervisorSuccess;
var
  Result: TPrintResult;
begin
  SeedPending(True);
  Result := FQueueController.ResolveRecoveryJournal(sraResolveVerifiedAbsent,
    '  Supervisor confirmed no receipt in protected lookup  ');
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.AreEqual(Ord(proCompletedWithEvidence), Ord(Result.Recovery));
  Assert.IsFalse(FRepo.HasPending);
  Assert.AreEqual('RESOLVE_VERIFIED_ABSENT', FRepo.LastEvidenceAction);
  Assert.IsTrue(Pos('Supervisor confirmed no receipt', FRepo.LastEvidence) > 0);
  Assert.IsTrue(Pos('SUPERVISOR', Result.RecoveryEvidence) > 0);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerResolveJournalRequiresEvidence;
var
  Result: TPrintResult;
begin
  SeedPending(True);
  Result := FQueueController.ResolveRecoveryJournal(sraResolveVerifiedAbsent, '  ');
  Assert.AreEqual(Ord(poValidationFailed), Ord(Result.Outcome));
  Assert.IsTrue(FRepo.HasPending);
  Assert.IsTrue(Pos('evidence', LowerCase(FQueueController.LastDetail)) > 0);
end;

procedure TPrintCenterQueueRecoveryTests.QueueControllerAgentStatusContractGap;
var
  Status: TPrintCenterAgentStatus;
begin
  Status := FQueueController.BuildAgentStatus(MakeCenterBinding,
    DefaultPrintCenterProductionPolicy, True, False, True, False);
  Assert.IsTrue(Status.ConfiguredQueueKnown);
  Assert.IsFalse(Status.AgentAvailabilityKnown);
  Assert.IsFalse(Status.LastHeartbeatKnown);
  Assert.IsFalse(Status.BackendAvailable);
  Assert.IsTrue(Status.QueueHoldKnown);
  Assert.IsFalse(Status.QueueHeld);
  Assert.IsTrue(Status.RecoveryRequiredKnown);
  Assert.IsTrue(Pos('contract gap', LowerCase(Status.ContractGapDetail)) > 0);
end;

procedure TPrintCenterQueueRecoveryTests.PrintOutcomeMappingForCenter;
begin
  Assert.AreEqual(Ord(pcoSuccess), Ord(PrintOutcomeToCenterOutcome(poSuccess)));
  Assert.AreEqual(Ord(pcoSuccess), Ord(PrintOutcomeToCenterOutcome(poIdempotentReplay)));
  Assert.AreEqual(Ord(pcoInvalidRange), Ord(PrintOutcomeToCenterOutcome(poInvalidRange)));
  Assert.AreEqual(Ord(pcoInvalidCopyCount), Ord(PrintOutcomeToCenterOutcome(poInvalidCopyCount)));
  Assert.AreEqual(Ord(pcoPermissionDenied), Ord(PrintOutcomeToCenterOutcome(poPermissionDenied)));
  Assert.AreEqual(Ord(pcoRecoveryRequired), Ord(PrintOutcomeToCenterOutcome(poRecoveryRequired)));
  Assert.AreEqual(Ord(pcoProductionDisabled), Ord(PrintOutcomeToCenterOutcome(poProductionPrintingDisabled)));
  Assert.AreEqual(Ord(pcoBackendUnavailable), Ord(PrintOutcomeToCenterOutcome(poBackendUnavailable)));
  Assert.AreEqual(Ord(pcoQualificationRequired), Ord(PrintOutcomeToCenterOutcome(poQualificationRequired)));
  Assert.AreEqual(Ord(pcoBindingUnavailable), Ord(PrintOutcomeToCenterOutcome(poBindingUnavailable)));
  Assert.AreEqual(Ord(pcoBusy), Ord(PrintOutcomeToCenterOutcome(poOperationInProgress)));
end;

procedure TPrintCenterQueueRecoveryTests.ReplacementRequiresSupervisor;
var
  Prior: TArray<TPrintSelection>;
  Result: TPrintResult;
begin
  CreateCenterController('RL_OPERATOR', MakeQualifiedPolicy);
  LoadCenterDispatch;
  SetLength(Prior, 1);
  Prior[0] := TPrintSelection.Original(800);
  Prior[0].PriorID := 55;
  Result := FController.PrepareReplacement('DAMAGED_LABEL', 'Torn label', 'Photo evidence',
    Prior, True);
  Assert.AreEqual(Ord(poSupervisorApprovalRequired), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.IsFalse(FRepo.HasPending);
end;

procedure TPrintCenterQueueRecoveryTests.ReplacementRequiresEvidenceAndPriorAttempt;
var
  Prior: TArray<TPrintSelection>;
  Result: TPrintResult;
begin
  LoadCenterDispatch;
  SetLength(Prior, 1);
  Prior[0] := TPrintSelection.Original(800);
  Prior[0].PriorID := 55;
  Result := FController.PrepareReplacement('DAMAGED_LABEL', 'Torn label', ' ',
    Prior, True);
  Assert.AreEqual(Ord(poValidationFailed), Ord(Result.Outcome));
  Result := FController.PrepareReplacement('OTHER', 'Torn label', 'Photo',
    Prior, True);
  Assert.AreEqual(Ord(poValidationFailed), Ord(Result.Outcome));
  Result := FController.PrepareReplacement('MISSING_LABEL', 'Missing', 'Checked',
    nil, True);
  Assert.AreEqual(Ord(poValidationFailed), Ord(Result.Outcome));
  Result := FController.PrepareReplacement('DAMAGED_LABEL', 'Torn label', 'Photo evidence',
    Prior, False);
  Assert.AreEqual(Ord(poInvalidCopyCount), Ord(Result.Outcome));
  Assert.IsFalse(FRepo.HasPending);
end;

procedure TPrintCenterQueueRecoveryTests.ReplacementQualifiedPreparesThenSubmits;
var
  Prior: TArray<TPrintSelection>;
  Result: TPrintResult;
begin
  LoadCenterDispatch;
  SetLength(Prior, 1);
  Prior[0] := TPrintSelection.Original(800);
  Prior[0].PriorID := 55;
  Result := FController.PrepareReplacement('DAMAGED_LABEL', 'Torn label', 'Photo evidence',
    Prior, True);
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.IsTrue(FRepo.HasPending);
  Assert.AreEqual('REPRINT', FRepo.Pending.Command.Purpose);
  Assert.AreEqual(Int64(55), FRepo.Pending.Command.Rows[0].PriorID);
  Assert.IsTrue(Pos('DAMAGED_LABEL', FRepo.Pending.Command.Reason) > 0);
  Assert.IsTrue(Pos('Photo evidence', FRepo.Pending.Command.Reason) > 0);
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.IsFalse(IsEqualGUID(FController.PreparedUUID, TGUID.Empty));
  Result := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poSuccess), Ord(Result.Outcome));
  Assert.AreEqual(1, FRepo.Enqueues);
  Assert.IsFalse(FRepo.HasPending);
  Assert.IsFalse(FController.RecoveryRequired);
end;

procedure TPrintCenterQueueRecoveryTests.SubmitPreparedRequiresPreparedRequest;
var
  Result: TPrintResult;
begin
  LoadCenterDispatch;
  Result := FController.SubmitPrepared;
  Assert.AreEqual(Ord(poRecoveryRequired), Ord(Result.Outcome));
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterQueueRecoveryTests.ReplacementBlockedByProductionPolicy;
var
  Prior: TArray<TPrintSelection>;
  Result: TPrintResult;
begin
  CreateCenterController('RL_SUPERVISOR', DefaultPrintCenterProductionPolicy);
  LoadCenterDispatch;
  SetLength(Prior, 1);
  Prior[0] := TPrintSelection.Original(800);
  Prior[0].PriorID := 55;
  Result := FController.PrepareReplacement('MISSING_LABEL', 'Missing', 'Shelf checked',
    Prior, True);
  Assert.AreEqual(Ord(poProductionPrintingDisabled), Ord(Result.Outcome));
  Assert.IsFalse(FRepo.HasPending);
  Assert.AreEqual(0, FRepo.Enqueues);
end;

procedure TPrintCenterQueueRecoveryTests.RecoverPendingUsesReadbackOnly;
var
  Result: TPrintResult;
begin
  SeedPending(True);
  FRepo.Receipt := Default(TPrintReceipt);
  FRepo.Receipt.JobID := 700;
  FRepo.Receipt.Fingerprint := FRepo.Pending.Command.Fingerprint;
  FRepo.Receipt.Epoch := FRepo.Pending.Command.Epoch;
  FRepo.Receipt.State := 'PREPARED';
  FRepo.Receipt.IsRequester := True;
  FRepo.HasReceipt := True;
  Result := FController.RecoverPending;
  Assert.AreEqual(Ord(poIdempotentReplay), Ord(Result.Outcome));
  Assert.AreEqual(Ord(proCompletedWithEvidence), Ord(Result.Recovery));
  Assert.IsFalse(FRepo.HasPending);
  Assert.AreEqual(0, FRepo.Enqueues);
  Assert.IsFalse(FController.RecoveryRequired);
end;

procedure TPrintCenterQueueRecoveryTests.QueueJobCanBuildFromSyntheticReader;
var
  Job: TPrintCenterQueueJob;
  Page: TPrintCenterQueuePage;
begin
  Job := MakeQueueJob(700, 'D1', 'Frozen customer');
  SetLength(FQueueReader.Page.Jobs, 1);
  FQueueReader.Page.Jobs[0] := Job;
  Page := FQueueController.RefreshJobs(Default(TPrintCenterQueueFilter));
  Assert.AreEqual(Ord(pqoSuccess), Ord(Page.Outcome));
  Assert.AreEqual('D1', Page.Jobs[0].DispatchNumber);
  Assert.AreEqual('Frozen customer', Page.Jobs[0].CustomerName);
  Assert.AreEqual('TEST_OPERATOR', Page.Jobs[0].RequestedBy);
  Assert.AreEqual(2, Page.Jobs[0].LabelCount);
  Assert.AreEqual(2, Page.Jobs[0].CopyCount);
  Assert.AreEqual(2, Page.Jobs[0].SubmittedCount);
end;

end.

unit RL.PrintCenterQueue;

interface

uses
  System.SysUtils,
  RL.PrintRequestTypes,
  RL.PrintRequests,
  RL.PrintCenterModels;

type
  IPrintCenterQueueReader = interface
    ['{C0A0A4A8-6F5B-4A4D-9D35-6C9F06D4B7E1}']
    function ListJobs(const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function ReadJobDetail(JobID, AfterAttempt: Int64): TPrintCenterQueueDetail;
  end;

  TPrintCenterProtectedQueueReader = class(TInterfacedObject, IPrintCenterQueueReader)
  private
    FRequests: TPrintRequestService;
  public
    constructor Create(const Requests: TPrintRequestService);
    function ListJobs(const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function ReadJobDetail(JobID, AfterAttempt: Int64): TPrintCenterQueueDetail;
  end;

  TPrintCenterQueueController = class
  private
    FRequests: TPrintRequestService;
    FReader: IPrintCenterQueueReader;
    FAuth: TPrintCenterAuthorization;
    FGeneration: Int64;
    FRefreshing, FActing: Boolean;
    FLastOutcome: TPrintOutcome;
    FLastDetail: string;
    FLastPage: TPrintCenterQueuePage;
    FLastJobDetail: TPrintCenterQueueDetail;
    function MapOutcome(Outcome: TPrintOutcome): TPrintCenterQueueOutcome;
  public
    constructor Create(const Requests: TPrintRequestService;
      const Reader: IPrintCenterQueueReader;
      const Auth: TPrintCenterAuthorization);
    function BeginRequest: Int64;
    procedure CancelRequests;
    function IsCurrentRequest(Token: Int64): Boolean;
    function ApplyJobs(Token: Int64; const Page: TPrintCenterQueuePage): TPrintCenterQueuePage;
    function ApplyJobDetail(Token: Int64; const Detail: TPrintCenterQueueDetail):
      TPrintCenterQueueDetail;
    function RefreshJobs(const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function RefreshJobDetail(JobID, AfterAttempt: Int64): TPrintCenterQueueDetail;
    function CancelRemaining(JobID: Int64; const Reason: string): TPrintOutcome;
    function ReconcileUnknown(AttemptID: Int64; const Decision, Reason: string):
      TPrintOutcome;
    function RecordPhysicalObservation(AttemptID: Int64; const EventCode,
      Reason: string): TPrintOutcome;
    function ResolveRecoveryJournal(Action: TSupervisorRecoveryAction;
      const Evidence: string): TPrintResult;
    function BuildAgentStatus(const Binding: TPrintCenterApprovedBinding;
      const Policy: TPrintCenterProductionPolicy; QueueHoldKnown, QueueHeld,
      RecoveryRequiredKnown, RecoveryRequired: Boolean): TPrintCenterAgentStatus;
    property LastOutcome: TPrintOutcome read FLastOutcome;
    property LastDetail: string read FLastDetail;
    property LastPage: TPrintCenterQueuePage read FLastPage;
    property LastJobDetail: TPrintCenterQueueDetail read FLastJobDetail;
  end;

implementation

uses
  RL.PrintQueue;

const
  QueueListGapDetail =
    'Protected queue contract gap: RL_PRINT_STATUS requires a known job identity ' +
    '(P_JOB) and returns attempt rows only; no operator/supervisor job-index ' +
    'procedure exposes dispatch number, customer, requesting operator, request ' +
    'timestamp or job aggregate counts. No direct table access or fabricated rows ' +
    'are used.';
  AttemptReasonGap =
    'Unavailable: protected RL_PRINT_STATUS does not expose attempt error/reason text.';

function ValidReasonText(const Value: string): Boolean;
begin
  Result := (Trim(Value) <> '') and (Length(Value) <= 500) and
    (Pos(#9, Value) = 0) and (Pos(#10, Value) = 0) and (Pos(#13, Value) = 0);
end;

function ContainsLabel(const Labels: TArray<Int64>; LabelID: Int64): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Labels) do
    if Labels[I] = LabelID then Exit(True);
  Result := False;
end;

constructor TPrintCenterProtectedQueueReader.Create(
  const Requests: TPrintRequestService);
begin
  inherited Create;
  FRequests := Requests;
end;

function TPrintCenterProtectedQueueReader.ListJobs(
  const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
begin
  Result := Default(TPrintCenterQueuePage);
  Result.Outcome := pqoContractGap;
  Result.Detail := QueueListGapDetail;
  Result.ContractGapDetail := QueueListGapDetail;
  SetLength(Result.Jobs, 0);
  Result.HasMore := False;
  Result.NextCursor := 0;
end;

function TPrintCenterProtectedQueueReader.ReadJobDetail(JobID,
  AfterAttempt: Int64): TPrintCenterQueueDetail;
var
  Rows: TArray<TPrintCopyStatus>;
  Outcome: TPrintOutcome;
  I: Integer;
  Row: TPrintCopyStatus;
  Attempt: TPrintCenterQueueAttempt;
  SeenLabels: TArray<Int64>;
begin
  Result := Default(TPrintCenterQueueDetail);
  if (FRequests = nil) or (JobID <= 0) or (AfterAttempt < 0) then
  begin
    Result.Outcome := pqoValidationFailed;
    Result.Detail := 'A positive job identity and nonnegative attempt cursor are required.';
    Result.ContractGapDetail := QueueListGapDetail;
    Exit;
  end;
  Outcome := FRequests.RequestStatus(JobID, AfterAttempt, Rows);
  if Outcome <> poSuccess then
  begin
    case Outcome of
      poValidationFailed: Result.Outcome := pqoValidationFailed;
      poPermissionDenied: Result.Outcome := pqoPermissionDenied;
      poRecoveryRequired, poTransactionConflict: Result.Outcome := pqoRecoveryRequired;
    else
      Result.Outcome := pqoDatabaseUnavailable;
    end;
    Result.Detail := 'Known-job status reader returned ' + PrintCenterOutcomeCode(
      PrintOutcomeToCenterOutcome(Outcome)) + '.';
    Result.ContractGapDetail := QueueListGapDetail;
    Exit;
  end;
  Result.Job := Default(TPrintCenterQueueJob);
  Result.Job.JobID := JobID;
  Result.Job.Known := False;
  Result.Job.MetadataUnavailable := True;
  Result.Job.ContractGapDetail := QueueListGapDetail;
  Result.ContractGapDetail := QueueListGapDetail;
  Result.Detail := 'Known-job attempt rows read through protected RL_PRINT_STATUS; ' +
    'job header metadata remains unavailable.';
  SetLength(SeenLabels, 0);
  for I := 0 to High(Rows) do
  begin
    Row := Rows[I];
    Attempt := Default(TPrintCenterQueueAttempt);
    Attempt.AttemptID := Row.AttemptID;
    Attempt.JobID := Row.JobID;
    Attempt.LabelID := Row.LabelID;
    Attempt.PriorID := Row.PriorID;
    Attempt.CopyNumber := Row.CopyNumber;
    Attempt.Outcome := Row.Outcome;
    Attempt.Disposition := Row.Disposition;
    Attempt.OnHold := Row.OnHold;
    Attempt.UpdatedUTC := Row.UpdatedUTC;
    Attempt.Status := QueueStatusFromCopyStatus(Row);
    Attempt.ErrorReasonKnown := False;
    Attempt.ErrorReason := AttemptReasonGap;
    if Length(Result.Attempts) = 0 then
      Result.Job.OnHold := Row.OnHold;
    SetLength(Result.Attempts, Length(Result.Attempts) + 1);
    Result.Attempts[High(Result.Attempts)] := Attempt;
    if Attempt.LabelID > 0 then
    begin
      if not ContainsLabel(SeenLabels, Attempt.LabelID) then
      begin
        SetLength(SeenLabels, Length(SeenLabels) + 1);
        SeenLabels[High(SeenLabels)] := Attempt.LabelID;
      end;
    end;
    Inc(Result.Job.CopyCount);
    case Attempt.Status of
      pcsSubmitted: Inc(Result.Job.SubmittedCount);
      pcsPhysicallyConfirmed:
        begin
          Inc(Result.Job.SubmittedCount);
          Inc(Result.Job.ConfirmedPhysicalCount);
        end;
      pcsFailedSafe: Inc(Result.Job.FailedSafeCount);
      pcsCancelled: Inc(Result.Job.CancelledCount);
      pcsUnknown: Inc(Result.Job.UnknownCount);
      pcsRecoveryRequired:
        begin
          Inc(Result.Job.UnknownCount);
          Result.Job.RecoveryRequired := True;
        end;
      pcsPrepared, pcsProcessing: Inc(Result.Job.PendingCount);
    end;
  end;
  Result.Job.LabelCount := Length(SeenLabels);
  if Length(Result.Attempts) > 0 then
    Result.Job.QueueName := Result.Attempts[0].QueueName;
  if Result.Job.RecoveryRequired then Result.Job.CurrentStatus := QueueStatusLabel(pcsRecoveryRequired)
  else if Result.Job.UnknownCount > 0 then Result.Job.CurrentStatus := QueueStatusLabel(pcsUnknown)
  else if Result.Job.FailedSafeCount > 0 then Result.Job.CurrentStatus := QueueStatusLabel(pcsFailedSafe)
  else if Result.Job.PendingCount > 0 then Result.Job.CurrentStatus := 'Pending'
  else if Result.Job.SubmittedCount > 0 then Result.Job.CurrentStatus := QueueStatusLabel(pcsSubmitted)
  else if Result.Job.CancelledCount > 0 then Result.Job.CurrentStatus := QueueStatusLabel(pcsCancelled)
  else Result.Job.CurrentStatus := 'No attempts visible';
  Result.Outcome := pqoSuccess;
end;

function TPrintCenterQueueController.MapOutcome(Outcome: TPrintOutcome):
  TPrintCenterQueueOutcome;
begin
  case Outcome of
    poSuccess, poIdempotentReplay: Result := pqoSuccess;
    poValidationFailed, poEmptySelection, poInvalidRange, poInvalidCopyCount,
    poDuplicateOriginal, poFingerprintConflict, poMissingImmutableProof,
    poInvalidBitmap, poUnqualifiedPrinterProfile, poIncompatibleStock,
    poDispatchCancelled, poDispatchSuperseded: Result := pqoValidationFailed;
    poPermissionDenied, poSupervisorApprovalRequired: Result := pqoPermissionDenied;
    poRecoveryRequired, poCommitOutcomeUnknown, poTransactionConflict,
    poOperationInProgress, poProductionPrintingDisabled, poBackendUnavailable,
    poQualificationRequired, poBindingUnavailable: Result := pqoRecoveryRequired;
  else
    Result := pqoDatabaseUnavailable;
  end;
end;

constructor TPrintCenterQueueController.Create(const Requests: TPrintRequestService;
  const Reader: IPrintCenterQueueReader; const Auth: TPrintCenterAuthorization);
begin
  inherited Create;
  FRequests := Requests;
  FReader := Reader;
  FAuth := Auth;
  FGeneration := 0;
  FRefreshing := False;
  FActing := False;
end;

function TPrintCenterQueueController.BeginRequest: Int64;
begin
  Inc(FGeneration);
  Result := FGeneration;
end;

procedure TPrintCenterQueueController.CancelRequests;
begin
  Inc(FGeneration);
end;

function TPrintCenterQueueController.IsCurrentRequest(Token: Int64): Boolean;
begin
  Result := (Token > 0) and (Token = FGeneration);
end;

function TPrintCenterQueueController.ApplyJobs(Token: Int64;
  const Page: TPrintCenterQueuePage): TPrintCenterQueuePage;
begin
  if not IsCurrentRequest(Token) then
  begin
    Result := Default(TPrintCenterQueuePage);
    Result.Outcome := pqoStaleResult;
    Result.Detail := 'A newer queue request or cancellation superseded this result.';
    Exit;
  end;
  FLastPage := Page;
  Result := Page;
end;

function TPrintCenterQueueController.ApplyJobDetail(Token: Int64;
  const Detail: TPrintCenterQueueDetail): TPrintCenterQueueDetail;
begin
  if not IsCurrentRequest(Token) then
  begin
    Result := Default(TPrintCenterQueueDetail);
    Result.Outcome := pqoStaleResult;
    Result.Detail := 'A newer queue request or cancellation superseded this detail.';
    Exit;
  end;
  FLastJobDetail := Detail;
  Result := Detail;
end;

function TPrintCenterQueueController.RefreshJobs(
  const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
var
  Token: Int64;
  Page: TPrintCenterQueuePage;
begin
  Result := Default(TPrintCenterQueuePage);
  if FRefreshing then
  begin
    Result.Outcome := pqoBusy;
    Result.Detail := 'A queue refresh is already in progress.';
    Exit;
  end;
  if FReader = nil then
  begin
    Result.Outcome := pqoContractGap;
    Result.ContractGapDetail := QueueListGapDetail;
    Result.Detail := QueueListGapDetail;
    Exit;
  end;
  FRefreshing := True;
  try
    Token := BeginRequest;
    Page := FReader.ListJobs(Filter);
    Result := ApplyJobs(Token, Page);
  finally
    FRefreshing := False;
  end;
end;

function TPrintCenterQueueController.RefreshJobDetail(JobID,
  AfterAttempt: Int64): TPrintCenterQueueDetail;
var
  Token: Int64;
  Detail: TPrintCenterQueueDetail;
begin
  Result := Default(TPrintCenterQueueDetail);
  if FRefreshing then
  begin
    Result.Outcome := pqoBusy;
    Result.Detail := 'A queue operation is already in progress.';
    Exit;
  end;
  if FReader = nil then
  begin
    Result.Outcome := pqoContractGap;
    Result.ContractGapDetail := QueueListGapDetail;
    Result.Detail := QueueListGapDetail;
    Exit;
  end;
  FRefreshing := True;
  try
    Token := BeginRequest;
    Detail := FReader.ReadJobDetail(JobID, AfterAttempt);
    Result := ApplyJobDetail(Token, Detail);
  finally
    FRefreshing := False;
  end;
end;

function TPrintCenterQueueController.CancelRemaining(JobID: Int64;
  const Reason: string): TPrintOutcome;
begin
  Result := poValidationFailed;
  FLastOutcome := Result;
  FLastDetail := '';
  if not FAuth.CanCancel then
  begin
    Result := poPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Supervisor authorization is required to cancel remaining prepared copies.';
    Exit;
  end;
  if FActing then
  begin
    Result := poOperationInProgress;
    FLastOutcome := Result;
    FLastDetail := 'A print recovery operation is already in progress.';
    Exit;
  end;
  if (FRequests = nil) or (JobID <= 0) or not ValidReasonText(Reason) then
  begin
    FLastDetail := 'A positive job identity and bounded non-empty reason are required.';
    Exit;
  end;
  if not FAuth.IsSupervisor then
  begin
    Result := poPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Supervisor authorization is required.';
    Exit;
  end;
  FActing := True;
  try
    Result := FRequests.Cancel(JobID, Reason);
    FLastOutcome := Result;
    if Result = poSuccess then FLastDetail := 'Cancellation request recorded; already submitted copies are not recalled.'
    else FLastDetail := 'Cancellation outcome: ' + PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(Result));
  finally
    FActing := False;
  end;
end;

function TPrintCenterQueueController.ReconcileUnknown(AttemptID: Int64;
  const Decision, Reason: string): TPrintOutcome;
begin
  Result := poValidationFailed;
  FLastOutcome := Result;
  FLastDetail := '';
  if not FAuth.CanReconcile then
  begin
    Result := poPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Supervisor authorization is required to reconcile an UNKNOWN attempt.';
    Exit;
  end;
  if FActing then
  begin
    Result := poOperationInProgress;
    FLastOutcome := Result;
    FLastDetail := 'A print recovery operation is already in progress.';
    Exit;
  end;
  if (FRequests = nil) or (AttemptID <= 0) or not ValidReasonText(Reason) or
     ((Decision <> 'NO_REPRINT') and (Decision <> 'REPLACE')) then
  begin
    FLastDetail := 'A positive attempt identity, NO_REPRINT/REPLACE decision and reason are required.';
    Exit;
  end;
  if not FAuth.IsSupervisor then
  begin
    Result := poPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Supervisor authorization is required.';
    Exit;
  end;
  FActing := True;
  try
    Result := FRequests.Reconcile(AttemptID, Decision, Reason);
    FLastOutcome := Result;
    if Result = poSuccess then
      FLastDetail := 'Reconciliation decision recorded; no print work was automatically replayed.'
    else FLastDetail := 'Reconciliation outcome: ' + PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(Result));
  finally
    FActing := False;
  end;
end;

function TPrintCenterQueueController.RecordPhysicalObservation(AttemptID: Int64;
  const EventCode, Reason: string): TPrintOutcome;
begin
  Result := poValidationFailed;
  FLastOutcome := Result;
  FLastDetail := '';
  if not FAuth.CanObservePhysical then
  begin
    Result := poPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Authorized operator or supervisor access is required to record physical observations.';
    Exit;
  end;
  if FActing then
  begin
    Result := poOperationInProgress;
    FLastOutcome := Result;
    FLastDetail := 'A print recovery operation is already in progress.';
    Exit;
  end;
  if (FRequests = nil) or (AttemptID <= 0) or not ValidReasonText(Reason) or
     ((EventCode <> 'CONFIRMED_PHYSICAL') and (EventCode <> 'VOID_WASTE')) then
  begin
    FLastDetail := 'A positive attempt, CONFIRMED_PHYSICAL/VOID_WASTE event and reason are required.';
    Exit;
  end;
  FActing := True;
  try
    Result := FRequests.Observe(AttemptID, EventCode, Reason);
    FLastOutcome := Result;
    if Result = poSuccess then
      FLastDetail := 'Physical observation recorded separately from spool state.'
    else FLastDetail := 'Observation outcome: ' + PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(Result));
  finally
    FActing := False;
  end;
end;

function TPrintCenterQueueController.ResolveRecoveryJournal(
  Action: TSupervisorRecoveryAction; const Evidence: string): TPrintResult;
begin
  Result := Default(TPrintResult);
  FLastOutcome := poValidationFailed;
  FLastDetail := '';
  if not FAuth.CanResolveJournal then
  begin
    Result.Outcome := poPermissionDenied;
    Result.Recovery := proSupervisorReconciliationRequired;
    Result.RecoveryRequiresSupervisor := True;
    FLastOutcome := Result.Outcome;
    FLastDetail := 'Supervisor authorization is required to resolve a recovery journal.';
    Exit;
  end;
  if FActing then
  begin
    Result.Outcome := poOperationInProgress;
    FLastOutcome := Result.Outcome;
    FLastDetail := 'A print recovery operation is already in progress.';
    Exit;
  end;
  if (FRequests = nil) or not ValidReasonText(Evidence) then
  begin
    FLastDetail := 'Bounded non-empty recovery evidence is required.';
    Exit;
  end;
  FActing := True;
  try
    Result := FRequests.ResolvePendingRecovery(Action, Evidence);
    FLastOutcome := Result.Outcome;
    if Result.Outcome = poSuccess then
      FLastDetail := 'Supervisor recovery evidence resolved the pending journal: ' + Result.RecoveryEvidence
    else FLastDetail := 'Recovery journal resolution outcome: ' + PrintCenterOutcomeCode(
      PrintOutcomeToCenterOutcome(Result.Outcome));
  finally
    FActing := False;
  end;
end;

function TPrintCenterQueueController.BuildAgentStatus(
  const Binding: TPrintCenterApprovedBinding;
  const Policy: TPrintCenterProductionPolicy; QueueHoldKnown, QueueHeld,
  RecoveryRequiredKnown, RecoveryRequired: Boolean): TPrintCenterAgentStatus;
begin
  Result := BuildPrintCenterAgentStatus(Binding, Policy, QueueHoldKnown, QueueHeld,
    RecoveryRequiredKnown, RecoveryRequired, QueueListGapDetail);
end;

end.

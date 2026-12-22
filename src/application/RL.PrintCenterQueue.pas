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

  IPrintCenterQueueRepository = interface
    ['{D4E7B89A-53A2-4A0F-9B1E-2F2C6D7E8A90}']
    function ListJobs(const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function ReadJobDetail(JobID, AfterAttempt, MaxRows: Integer):
      TPrintCenterQueueDetail;
  end;

  TPrintCenterProtectedQueueReader = class(TInterfacedObject, IPrintCenterQueueReader)
  private
    FRepository: IPrintCenterQueueRepository;
    function ValidateFilter(const Filter: TPrintCenterQueueFilter):
      TPrintCenterQueueOutcome;
  public
    constructor Create(const Repository: IPrintCenterQueueRepository);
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
    procedure ApplyAuthorization(const Auth: TPrintCenterAuthorization);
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
  QueueUnavailableDetail =
    'Protected queue reader is unavailable; No direct table access or fabricated rows are used.';
  AgentStatusGapDetail =
    'Live agent status contract gap: protected operator/supervisor readers do not expose live ' +
    'agent heartbeat, designated host, queue gate summary or live printer qualification status; ' +
    'no online/Ready state is fabricated.';

function ValidReasonText(const Value: string): Boolean;
begin
  Result := (Trim(Value) <> '') and (Length(Value) <= 500) and
    (Pos(#9, Value) = 0) and (Pos(#10, Value) = 0) and (Pos(#13, Value) = 0);
end;

function SameQueueAuthorization(const Left, Right: TPrintCenterAuthorization): Boolean;
begin
  Result :=
    (Left.RoleName = Right.RoleName) and
    (Left.IsSupervisor = Right.IsSupervisor) and
    (Left.CanSearch = Right.CanSearch) and
    (Left.CanSelect = Right.CanSelect) and
    (Left.CanPreview = Right.CanPreview) and
    (Left.CanPrepare = Right.CanPrepare) and
    (Left.CanSubmit = Right.CanSubmit) and
    (Left.CanCancel = Right.CanCancel) and
    (Left.CanReconcile = Right.CanReconcile) and
    (Left.CanReissue = Right.CanReissue) and
    (Left.CanResolveJournal = Right.CanResolveJournal) and
    (Left.CanObservePhysical = Right.CanObservePhysical);
end;

constructor TPrintCenterProtectedQueueReader.Create(
  const Repository: IPrintCenterQueueRepository);
begin
  inherited Create;
  FRepository := Repository;
end;

function TPrintCenterProtectedQueueReader.ValidateFilter(
  const Filter: TPrintCenterQueueFilter): TPrintCenterQueueOutcome;
begin
  Result := pqoValidationFailed;
  if (Filter.JobID < 0) or (Filter.AfterID < 0) then Exit;
  if (Length(Filter.DispatchNumber) > 60) or (Length(Filter.RequestUUID) > 36) or
     (Length(Filter.CustomerName) > 250) or (Length(Filter.Requester) > 80) or
     (Length(Filter.Status) > 24) then Exit;
  if (Filter.Status <> '') and (Filter.Status <> 'PREPARED') and
     (Filter.Status <> 'PROCESSING') and (Filter.Status <> 'SUBMITTED') and
     (Filter.Status <> 'FAILED_SAFE') and (Filter.Status <> 'UNKNOWN') and
     (Filter.Status <> 'CANCELLED') and (Filter.Status <> 'PHYSICALLY_CONFIRMED') and
     (Filter.Status <> 'RECOVERY_REQUIRED') then Exit;
  if Filter.HasFromDate and Filter.HasToDate and (Filter.FromDate > Filter.ToDate) then Exit;
  if (Filter.MaxRows <> 0) and ((Filter.MaxRows < 1) or
     (Filter.MaxRows > PrintCenterMaxQueueRows)) then Exit;
  if Filter.RequestUUID <> '' then
  begin
    if (Length(Filter.RequestUUID) <> 36) or (Filter.RequestUUID[9] <> '-') or
       (Filter.RequestUUID[14] <> '-') or (Filter.RequestUUID[19] <> '-') or
       (Filter.RequestUUID[24] <> '-') then Exit;
  end;
  Result := pqoSuccess;
end;

function TPrintCenterProtectedQueueReader.ListJobs(
  const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
var
  Effective: TPrintCenterQueueFilter;
  Validation: TPrintCenterQueueOutcome;
  I: Integer;
begin
  Result := Default(TPrintCenterQueuePage);
  if FRepository = nil then
  begin
    Result.Outcome := pqoContractGap;
    Result.Detail := QueueUnavailableDetail;
    Result.ContractGapDetail := QueueUnavailableDetail;
    Exit;
  end;
  Effective := Filter;
  if Effective.MaxRows = 0 then Effective.MaxRows := PrintCenterMaxQueueRows;
  Validation := ValidateFilter(Effective);
  if Validation <> pqoSuccess then
  begin
    Result.Outcome := Validation;
    Result.Detail := 'Queue filter is invalid or exceeds its bounded limits.';
    Exit;
  end;
  Result := FRepository.ListJobs(Effective);
  if Result.Outcome <> pqoSuccess then
  begin
    if Result.Detail = '' then
      Result.Detail := 'Queue list returned ' + PrintCenterQueueOutcomeCode(Result.Outcome) + '.';
    Exit;
  end;
  if Length(Result.Jobs) > Effective.MaxRows then
  begin
    Result.Outcome := pqoContractGap;
    Result.Detail := 'Protected queue reader returned an oversized page.';
    SetLength(Result.Jobs, 0);
    Exit;
  end;
  for I := 0 to High(Result.Jobs) do
    if (Result.Jobs[I].JobID <= 0) or
       ((I > 0) and (Result.Jobs[I].JobID >= Result.Jobs[I - 1].JobID)) then
    begin
      Result.Outcome := pqoContractGap;
      Result.Detail := 'Protected queue reader returned inconsistent identities or ordering.';
      SetLength(Result.Jobs, 0);
      Exit;
    end;
  if Length(Result.Jobs) > 0 then
  begin
    Result.NextCursor := Result.Jobs[High(Result.Jobs)].JobID;
    if not Result.HasMore and (Length(Result.Jobs) >= Effective.MaxRows) then
      Result.HasMore := True;
  end
  else
  begin
    Result.NextCursor := 0;
    Result.HasMore := False;
  end;
  Result.Detail := Format('Loaded %d protected queue row(s); spool submission is not physical confirmation.',
    [Length(Result.Jobs)]);
end;

function TPrintCenterProtectedQueueReader.ReadJobDetail(JobID,
  AfterAttempt: Int64): TPrintCenterQueueDetail;
var
  I: Integer;
begin
  Result := Default(TPrintCenterQueueDetail);
  if FRepository = nil then
  begin
    Result.Outcome := pqoContractGap;
    Result.Detail := QueueUnavailableDetail;
    Result.ContractGapDetail := QueueUnavailableDetail;
    Exit;
  end;
  if (JobID <= 0) or (AfterAttempt < 0) then
  begin
    Result.Outcome := pqoValidationFailed;
    Result.Detail := 'A positive job identity and nonnegative attempt cursor are required.';
    Exit;
  end;
  Result := FRepository.ReadJobDetail(JobID, AfterAttempt, PrintCenterMaxQueueRows);
  if Result.Outcome <> pqoSuccess then
  begin
    if Result.Detail = '' then
      Result.Detail := 'Queue detail returned ' + PrintCenterQueueOutcomeCode(Result.Outcome) + '.';
    Exit;
  end;
  if Length(Result.Attempts) > PrintCenterMaxQueueRows then
  begin
    Result.Outcome := pqoContractGap;
    Result.Detail := 'Protected job detail returned an oversized attempt page.';
    SetLength(Result.Attempts, 0);
    Exit;
  end;
  for I := 0 to High(Result.Attempts) do
    if (Result.Attempts[I].AttemptID <= 0) or
       ((I > 0) and (Result.Attempts[I].AttemptID <= Result.Attempts[I - 1].AttemptID)) then
    begin
      Result.Outcome := pqoContractGap;
      Result.Detail := 'Protected job detail returned inconsistent attempt identities or ordering.';
      SetLength(Result.Attempts, 0);
      Exit;
    end;
  if Result.Detail = '' then
  begin
    if Result.Job.Known then
      Result.Detail := Format('Loaded job %d with %d attempt row(s).',
        [Result.Job.JobID, Length(Result.Attempts)])
    else
      Result.Detail := 'Job not found or not visible to this account.';
  end;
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

procedure TPrintCenterQueueController.ApplyAuthorization(
  const Auth: TPrintCenterAuthorization);
var
  Changed: Boolean;
begin
  Changed := not SameQueueAuthorization(FAuth, Auth);
  FAuth := Auth;
  if Changed then
  begin
    CancelRequests;
    FLastPage := Default(TPrintCenterQueuePage);
    FLastJobDetail := Default(TPrintCenterQueueDetail);
  end;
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
  if not (FAuth.CanSearch or FAuth.CanPreview) then
  begin
    Result.Outcome := pqoPermissionDenied;
    Result.Detail := 'Authorized operator or supervisor access is required for queue status.';
    Exit;
  end;
  if FRefreshing then
  begin
    Result.Outcome := pqoBusy;
    Result.Detail := 'A queue refresh is already in progress.';
    Exit;
  end;
  if FReader = nil then
  begin
    Result.Outcome := pqoContractGap;
    Result.ContractGapDetail := QueueUnavailableDetail;
    Result.Detail := QueueUnavailableDetail;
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
  if not (FAuth.CanSearch or FAuth.CanPreview) then
  begin
    Result.Outcome := pqoPermissionDenied;
    Result.Detail := 'Authorized operator or supervisor access is required for queue detail.';
    Exit;
  end;
  if FRefreshing then
  begin
    Result.Outcome := pqoBusy;
    Result.Detail := 'A queue operation is already in progress.';
    Exit;
  end;
  if FReader = nil then
  begin
    Result.Outcome := pqoContractGap;
    Result.ContractGapDetail := QueueUnavailableDetail;
    Result.Detail := QueueUnavailableDetail;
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
  if (FRequests = nil) or not ValidReasonText(Evidence) or
     (not (Action in [sraResolveVerifiedReceipt, sraResolveVerifiedAbsent])) then
  begin
    FLastDetail := 'Bounded non-empty recovery evidence and a supported recovery action are required.';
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
    RecoveryRequiredKnown, RecoveryRequired, AgentStatusGapDetail);
end;

end.

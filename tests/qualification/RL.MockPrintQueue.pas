unit RL.MockPrintQueue;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  RL.PrintFailureInjection,
  RL.PrintRecovery;

type
  TMockQueueJob = record
    JobID, DispatchID, PriorAttemptID: Int64;
    RequestUUID, Fingerprint, State, Purpose, Reason, Epoch: string;
    LabelIDs: TArray<Int64>;
    Copies: TArray<Integer>;
    SupervisorApproved: Boolean;
  end;

  TMockQueueAttempt = record
    AttemptID, JobID, DispatchID, LabelID, PriorAttemptID: Int64;
    CopyNumber, AttemptNo: Integer;
    State: TQueueAttemptState;
    Epoch, BindingHash, FenceToken, DocumentTag, QueueName, ErrorText: string;
    Generation: Int64;
    ExternalJobID, BytesAccepted: Int64;
    Material: TQueuedPrintMaterial;
  end;

  TMockPrintQueue = class(TInterfacedObject, IPrintAgentQueuePort, IPrintQueueSupervisorPort)
  private
    FJobs: TArray<TMockQueueJob>;
    FAttempts: TArray<TMockQueueAttempt>;
    FSuperseded: TDictionary<Int64, Boolean>;
    FDecisions: TDictionary<Int64, string>;
    FGeneration, FNextJobID, FNextAttemptID, FenceCounter: Int64;
    FEpoch: string;
    FHeld: Boolean;
    FHoldReason: string;
    FFinishQueueErrorRaised: Boolean;
    FCheckpoints: TArray<string>;
    function FindAttempt(AttemptID: Int64): Integer;
    function FindJob(JobID: Int64): Integer;
    function HasLabel(LabelID: Int64): Boolean;
    procedure RefreshJob(JobID: Int64);
    procedure ValidateAgent(Generation: Int64; const Epoch: string; AllowHeld: Boolean);
    function MakeFence: string;
    procedure AppendCheckpoint(const Point: TPrintFailurePoint; const Detail: string);
  public
    Injector: IPrintFailureInjector;
    Barrier: IPrintSynchronizationBarrier;
    // Simulates a database that fails while committing the result after the
    // backend accepted the label: Finish raises a real EPrintQueueError
    // (not an injected failure) before persisting, and - when
    // FailAttemptStateAfterFinishFailure is set - every later AttemptState
    // read fails too, so the processor's error handler cannot recover the
    // persisted state.
    FailFinishWithQueueError: Boolean;
    FailAttemptStateAfterFinishFailure: Boolean;
    constructor Create(const Epoch: string; Generation: Int64);
    destructor Destroy; override;
    procedure Checkpoint(Point: TPrintFailurePoint; const Detail: string = '');
    function Enqueue(const Request: TQueueEnqueueRequest): TQueueEnqueueReceipt;
    function NextAttempt(Generation: Int64; out AttemptID: Int64): Boolean;
    function Claim(AttemptID: Int64; Generation: Int64; const Epoch: string): TQueueClaim;
    function ReadMaterial(const Claim: TQueueClaim; Generation: Int64): TQueuedPrintMaterial;
    function Arm(const Claim: TQueueClaim; Generation: Int64;
      const BindingHash: string): TQueueAuthorization;
    procedure Finish(const Claim: TQueueClaim; Generation: Int64;
      const Authorization: TQueueAuthorization; State: TQueueAttemptState;
      const QueueName, DocumentTag: string; ExternalJobID, BytesAccepted: Int64;
      const ErrorText: string);
    function TryStoredReceipt(const Claim: TQueueClaim; Generation: Int64): TQueueStoredReceipt;
    function AttemptState(AttemptID: Int64): TQueueAttemptState;
    function InspectAttempt(AttemptID: Int64): TQueueAttemptIdentity;
    function IsHeld: Boolean;
    function CurrentEpoch: string;
    function CurrentGeneration: Int64;
    function StoredReceipt(AttemptID: Int64): TQueueStoredReceipt;
    procedure Hold(const Reason: string);
    procedure Release(const Epoch: string; Generation: Int64; const Reason: string);
    procedure CancelRemaining(JobID: Int64; const Reason: string);
    procedure RecoverUnknown(AttemptID: Int64; Generation: Int64; const Epoch, Fence: string;
      const Reason: string);
    procedure ReconcileUnknown(AttemptID: Int64; const Decision, Reason: string);
    procedure RotateEpoch(const NewEpoch: string; ExpectedGeneration: Int64);
    procedure MarkDispatchSuperseded(DispatchID: Int64);
    function IsDispatchSuperseded(DispatchID: Int64): Boolean;
    function AttemptCountByState(State: TQueueAttemptState): Integer;
    function AttemptIDs: TArray<Int64>;
    function AttemptIDsForJob(JobID: Int64): TArray<Int64>;
    function AttemptJobID(AttemptID: Int64): Int64;
    function AttemptLabelID(AttemptID: Int64): Int64;
    function AttemptCopyNumber(AttemptID: Int64): Integer;
    function AttemptFence(AttemptID: Int64): string;
    function AttemptDocumentTag(AttemptID: Int64): string;
    function AttemptExternalJobID(AttemptID: Int64): Int64;
    function AttemptBytesAccepted(AttemptID: Int64): Int64;
    function AttemptPriorID(AttemptID: Int64): Int64;
    function AttemptErrorText(AttemptID: Int64): string;
    function AttemptQueueName(AttemptID: Int64): string;
    function AttemptMaterial(AttemptID: Int64): TQueuedPrintMaterial;
    function JobState(JobID: Int64): string;
    function JobAttemptCount(JobID: Int64): Integer;
    function DecisionFor(AttemptID: Int64): string;
    function HoldReason: string;
    function CheckpointLog: string;
  end;

implementation

constructor TMockPrintQueue.Create(const Epoch: string; Generation: Int64);
begin
  inherited Create;
  FEpoch := Epoch;
  FGeneration := Generation;
  FNextJobID := 1000;
  FNextAttemptID := 5000;
  FenceCounter := 0;
  FHeld := False;
  FSuperseded := TDictionary<Int64, Boolean>.Create;
  FDecisions := TDictionary<Int64, string>.Create;
end;

destructor TMockPrintQueue.Destroy;
begin
  FSuperseded.Free;
  FDecisions.Free;
  inherited;
end;

procedure TMockPrintQueue.AppendCheckpoint(const Point: TPrintFailurePoint;
  const Detail: string);
var
  Text: string;
begin
  Text := PrintFailurePointCode(Point);
  if Detail <> '' then Text := Text + ':' + Detail;
  SetLength(FCheckpoints, Length(FCheckpoints) + 1);
  FCheckpoints[High(FCheckpoints)] := Text;
end;

procedure TMockPrintQueue.Checkpoint(Point: TPrintFailurePoint; const Detail: string);
begin
  if Barrier <> nil then Barrier.Wait(PrintFailurePointCode(Point));
  if Injector <> nil then Injector.Checkpoint(Point, Detail);
  AppendCheckpoint(Point, Detail);
end;

function TMockPrintQueue.CheckpointLog: string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(FCheckpoints) do
  begin
    if I > 0 then Result := Result + ';';
    Result := Result + FCheckpoints[I];
  end;
end;

function TMockPrintQueue.FindAttempt(AttemptID: Int64): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FAttempts) do
    if FAttempts[I].AttemptID = AttemptID then Exit(I);
  Result := -1;
end;

function TMockPrintQueue.FindJob(JobID: Int64): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FJobs) do
    if FJobs[I].JobID = JobID then Exit(I);
  Result := -1;
end;

function TMockPrintQueue.HasLabel(LabelID: Int64): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(FAttempts) do
    if FAttempts[I].LabelID = LabelID then Exit(True);
  Result := False;
end;

function TMockPrintQueue.MakeFence: string;
begin
  Inc(FenceCounter);
  Result := Format('00000000-0000-4000-8000-%.12d', [FenceCounter]);
end;

procedure TMockPrintQueue.ValidateAgent(Generation: Int64; const Epoch: string;
  AllowHeld: Boolean);
begin
  if (Generation <= 0) or (Generation <> FGeneration) then
    raise EPrintQueueError.Create(qekStaleGeneration, 'Agent generation is stale.');
  if Epoch <> FEpoch then
    raise EPrintQueueError.Create(qekStaleEpoch, 'Restore epoch does not match.');
  if FHeld and not AllowHeld then
    raise EPrintQueueError.Create(qekHeld, 'Queue gate is held.');
end;

procedure TMockPrintQueue.RefreshJob(JobID: Int64);
var
  I, J, Pending, Busy, Alert, Sent, Cancelled, Total: Integer;
  Attempt: TMockQueueAttempt;
  HasDecision: Boolean;
begin
  J := FindJob(JobID);
  if J < 0 then Exit;
  Pending := 0; Busy := 0; Alert := 0; Sent := 0; Cancelled := 0; Total := 0;
  for I := 0 to High(FAttempts) do
  begin
    Attempt := FAttempts[I];
    if Attempt.JobID <> JobID then Continue;
    Inc(Total);
    case Attempt.State of
      qasPrepared: Inc(Pending);
      qasSubmitting: Inc(Busy);
      qasSubmitted: Inc(Sent);
      qasCancelled: Inc(Cancelled);
      qasFailedSafe: Inc(Alert);
      qasUnknown:
        begin
          HasDecision := FDecisions.ContainsKey(Attempt.AttemptID);
          if not HasDecision then Inc(Alert);
        end;
    end;
  end;
  if Alert > 0 then FJobs[J].State := 'ATTENTION'
  else if Busy + Pending > 0 then FJobs[J].State := 'RUNNING'
  else if Sent > 0 then FJobs[J].State := 'COMPLETE'
  else if (Cancelled > 0) and (Cancelled = Total) then FJobs[J].State := 'CANCELLED'
  else FJobs[J].State := 'ATTENTION';
end;

function TMockPrintQueue.Enqueue(const Request: TQueueEnqueueRequest): TQueueEnqueueReceipt;
var
  NormalizedUUID, Purpose, ReasonText, Decision: string;
  I, J, K, TotalCopies, CopyIndex: Integer;
  Copies: TArray<Integer>;
  LabelID: Int64;
  JobIndex, PriorIndex: Integer;
  Attempt: TMockQueueAttempt;
  Existing: TMockQueueJob;
begin
  NormalizedUUID := UpperCase(Trim(Request.RequestUUID));
  if (NormalizedUUID = '') or (Trim(Request.Fingerprint) = '') or (Request.DispatchID <= 0) then
    raise EPrintQueueError.Create(qekInvalidInput, 'Queue request identity is incomplete.');
  Purpose := Trim(Request.Purpose);
  if Purpose = '' then Purpose := 'ORIGINAL';
  if (Purpose <> 'ORIGINAL') and (Purpose <> 'REPRINT') then
    raise EPrintQueueError.Create(qekInvalidInput, 'Unknown print request purpose.');

  for I := 0 to High(FJobs) do
  begin
    Existing := FJobs[I];
    if UpperCase(Existing.RequestUUID) = NormalizedUUID then
    begin
      if Existing.Fingerprint <> Request.Fingerprint then
        raise EPrintQueueError.Create(qekConflict, 'Request UUID fingerprint changed.');
      Result.JobID := Existing.JobID;
      Result.AttemptIDs := AttemptIDsForJob(Existing.JobID);
      Exit;
    end;
  end;

  if FHeld then raise EPrintQueueError.Create(qekHeld, 'Queue gate is held.');
  if IsDispatchSuperseded(Request.DispatchID) then
    raise EPrintQueueError.Create(qekSuperseded, 'Dispatch is superseded.');
  if (Length(Request.Labels) = 0) or (Length(Request.Labels) > 10000) then
    raise EPrintQueueError.Create(qekInvalidInput, 'Selection is empty or too large.');
  SetLength(Copies, Length(Request.Labels));
  if Length(Request.Copies) = 0 then
    for I := 0 to High(Copies) do Copies[I] := 1
  else
  begin
    if Length(Request.Copies) <> Length(Request.Labels) then
      raise EPrintQueueError.Create(qekInvalidInput, 'Copy counts do not match labels.');
    Copies := Copy(Request.Copies);
  end;
  TotalCopies := 0;
  for I := 0 to High(Request.Labels) do
  begin
    if Request.Labels[I] <= 0 then
      raise EPrintQueueError.Create(qekInvalidInput, 'Label identity is invalid.');
    for J := 0 to I - 1 do
      if Request.Labels[J] = Request.Labels[I] then
        raise EPrintQueueError.Create(qekInvalidInput, 'Label selection is duplicated.');
    if (Copies[I] < 1) or (Copies[I] > 100) then
      raise EPrintQueueError.Create(qekInvalidInput, 'Copy count is outside bounds.');
    if (Copies[I] > 1) and not Request.Confirmed then
      raise EPrintQueueError.Create(qekInvalidInput, 'Additional copies require confirmation.');
    Inc(TotalCopies, Copies[I]);
  end;
  if TotalCopies > 10000 then
    raise EPrintQueueError.Create(qekInvalidInput, 'Expanded copy count is too large.');

  ReasonText := Trim(Request.Reason);
  if Purpose = 'ORIGINAL' then
  begin
    if Request.PriorAttemptID <> 0 then
      raise EPrintQueueError.Create(qekInvalidInput, 'Original request cannot link a prior attempt.');
    for I := 0 to High(Request.Labels) do
      if HasLabel(Request.Labels[I]) then
        raise EPrintQueueError.Create(qekDuplicateOriginal, 'An original request already exists for this label.');
  end
  else
  begin
    if not Request.Supervisor then
      raise EPrintQueueError.Create(qekPermissionDenied, 'Supervisor authority is required for reprint.');
    if (not Request.Confirmed) or (ReasonText = '') or
       (Pos(#9, Request.Reason) > 0) or (Pos(#10, Request.Reason) > 0) or
       (Pos(#13, Request.Reason) > 0) then
      raise EPrintQueueError.Create(qekInvalidInput, 'Reprint requires confirmation and a reason.');
    if (Length(Request.Labels) <> 1) or (Request.PriorAttemptID <= 0) or (Copies[0] <> 1) then
      raise EPrintQueueError.Create(qekInvalidInput, 'Reprint requires one linked copy and prior attempt.');
    PriorIndex := FindAttempt(Request.PriorAttemptID);
    if PriorIndex < 0 then
      raise EPrintQueueError.Create(qekConflict, 'Prior attempt was not found.');
    if FAttempts[PriorIndex].LabelID <> Request.Labels[0] then
      raise EPrintQueueError.Create(qekConflict, 'Prior attempt belongs to another label.');
    if not ((FAttempts[PriorIndex].State in [qasSubmitted, qasFailedSafe, qasCancelled]) or
            ((FAttempts[PriorIndex].State = qasUnknown) and
             FDecisions.TryGetValue(Request.PriorAttemptID, Decision) and (Decision = 'REPLACE'))) then
      raise EPrintQueueError.Create(qekConflict, 'Prior attempt is not eligible for replacement.');
    for I := 0 to High(FAttempts) do
      if FAttempts[I].PriorAttemptID = Request.PriorAttemptID then
        raise EPrintQueueError.Create(qekConflict, 'Prior attempt already has a linked replacement.');
  end;

  Result := Default(TQueueEnqueueReceipt);
  Result.JobID := FNextJobID;
  Inc(FNextJobID);
  JobIndex := Length(FJobs);
  SetLength(FJobs, JobIndex + 1);
  FJobs[JobIndex] := Default(TMockQueueJob);
  FJobs[JobIndex].JobID := Result.JobID;
  FJobs[JobIndex].DispatchID := Request.DispatchID;
  FJobs[JobIndex].PriorAttemptID := Request.PriorAttemptID;
  FJobs[JobIndex].RequestUUID := NormalizedUUID;
  FJobs[JobIndex].Fingerprint := Request.Fingerprint;
  FJobs[JobIndex].State := 'PREPARED';
  FJobs[JobIndex].Purpose := Purpose;
  FJobs[JobIndex].Reason := ReasonText;
  FJobs[JobIndex].Epoch := FEpoch;
  FJobs[JobIndex].LabelIDs := Copy(Request.Labels);
  FJobs[JobIndex].Copies := Copy(Copies);
  FJobs[JobIndex].SupervisorApproved := Request.Supervisor;

  for I := 0 to High(Request.Labels) do
  begin
    LabelID := Request.Labels[I];
    for CopyIndex := 1 to Copies[I] do
    begin
      Attempt := Default(TMockQueueAttempt);
      Attempt.AttemptID := FNextAttemptID;
      Inc(FNextAttemptID);
      Attempt.JobID := Result.JobID;
      Attempt.DispatchID := Request.DispatchID;
      Attempt.LabelID := LabelID;
      Attempt.PriorAttemptID := Request.PriorAttemptID;
      Attempt.CopyNumber := CopyIndex;
      Attempt.AttemptNo := 1;
      Attempt.State := qasPrepared;
      Attempt.Epoch := FEpoch;
      Attempt.Material := Request.Material;
      Attempt.Material.JobID := Attempt.JobID;
      Attempt.Material.AttemptID := Attempt.AttemptID;
      Attempt.Material.DispatchID := Attempt.DispatchID;
      Attempt.Material.LabelID := Attempt.LabelID;
      Attempt.Material.CopyNumber := Attempt.CopyNumber;
      K := Length(FAttempts);
      SetLength(FAttempts, K + 1);
      FAttempts[K] := Attempt;
      SetLength(Result.AttemptIDs, Length(Result.AttemptIDs) + 1);
      Result.AttemptIDs[High(Result.AttemptIDs)] := Attempt.AttemptID;
    end;
  end;
end;

function TMockPrintQueue.NextAttempt(Generation: Int64; out AttemptID: Int64): Boolean;
var
  I, J, K: Integer;
  Job: TMockQueueJob;
  Attempt: TMockQueueAttempt;
  OtherSubmitting: Boolean;
begin
  AttemptID := 0;
  if (Generation <= 0) or (Generation <> FGeneration) then
    raise EPrintQueueError.Create(qekStaleGeneration, 'Agent generation is stale.');
  if FHeld then raise EPrintQueueError.Create(qekHeld, 'Queue gate is held.');
  for I := 0 to High(FAttempts) do
  begin
    Attempt := FAttempts[I];
    if (Attempt.State <> qasPrepared) or (Attempt.AttemptNo <> 1) then Continue;
    J := FindJob(Attempt.JobID);
    if J < 0 then Continue;
    Job := FJobs[J];
    if not ((Job.State = 'PREPARED') or (Job.State = 'RUNNING')) then Continue;
    OtherSubmitting := False;
    for K := 0 to High(FAttempts) do
      if FAttempts[K].State = qasSubmitting then
      begin
        OtherSubmitting := True;
        Break;
      end;
    if OtherSubmitting then Exit(False);
    AttemptID := Attempt.AttemptID;
    Exit(True);
  end;
  Result := False;
end;

function TMockPrintQueue.Claim(AttemptID: Int64; Generation: Int64;
  const Epoch: string): TQueueClaim;
var
  Index, JobIndex, I: Integer;
  Attempt: TMockQueueAttempt;
  ClaimValue: TQueueClaim;
  Fence: string;
begin
  ValidateAgent(Generation, Epoch, False);
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  for I := 0 to High(FAttempts) do
    if FAttempts[I].State = qasSubmitting then
      raise EPrintQueueError.Create(qekConflict, 'Another attempt is already in flight.');
  Attempt := FAttempts[Index];
  if (Attempt.State <> qasPrepared) or (Attempt.AttemptNo <> 1) then
    raise EPrintQueueError.Create(qekConflict, 'Attempt is not claimable.');
  JobIndex := FindJob(Attempt.JobID);
  if (JobIndex < 0) or not ((FJobs[JobIndex].State = 'PREPARED') or
     (FJobs[JobIndex].State = 'RUNNING')) then
    raise EPrintQueueError.Create(qekConflict, 'Job is not claimable.');
  if IsDispatchSuperseded(Attempt.DispatchID) then
    raise EPrintQueueError.Create(qekSuperseded, 'Dispatch is superseded.');

  Fence := MakeFence;
  ClaimValue := Default(TQueueClaim);
  ClaimValue.JobID := Attempt.JobID;
  ClaimValue.AttemptID := Attempt.AttemptID;
  ClaimValue.DispatchID := Attempt.DispatchID;
  ClaimValue.LabelID := Attempt.LabelID;
  ClaimValue.CopyNumber := Attempt.CopyNumber;
  ClaimValue.DispatchRevision := 1;
  ClaimValue.ProfileID := Attempt.Material.ProfileID;
  ClaimValue.ProfileRevision := Attempt.Material.ProfileRevision;
  ClaimValue.Epoch := Epoch;
  ClaimValue.BindingHash := StringOfChar('b', 64);
  ClaimValue.FenceToken := Fence;
  ClaimValue.QueueName := Attempt.Material.QueueName;

  Checkpoint(fpAfterClaimBeforeCommit, IntToStr(AttemptID));

  FAttempts[Index].State := qasSubmitting;
  FAttempts[Index].Generation := Generation;
  FAttempts[Index].FenceToken := Fence;
  FAttempts[Index].BindingHash := ClaimValue.BindingHash;
  FAttempts[Index].QueueName := ClaimValue.QueueName;
  if JobIndex >= 0 then FJobs[JobIndex].State := 'RUNNING';
  Result := ClaimValue;
end;

function TMockPrintQueue.ReadMaterial(const Claim: TQueueClaim;
  Generation: Int64): TQueuedPrintMaterial;
var
  Index: Integer;
  Attempt: TMockQueueAttempt;
  JobIndex: Integer;
begin
  ValidateAgent(Generation, Claim.Epoch, False);
  Index := FindAttempt(Claim.AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Attempt := FAttempts[Index];
  if (Attempt.State <> qasSubmitting) or (Attempt.FenceToken <> Claim.FenceToken) then
    raise EPrintQueueError.Create(qekStaleFence, 'Attempt fence or state is invalid.');
  if Attempt.Generation <> Generation then
    raise EPrintQueueError.Create(qekStaleGeneration, 'Attempt generation changed.');
  JobIndex := FindJob(Attempt.JobID);
  if (JobIndex < 0) or (FJobs[JobIndex].State <> 'RUNNING') then
    raise EPrintQueueError.Create(qekConflict, 'Job is not in a claimable read state.');
  Result := Attempt.Material;
  Result.JobID := Attempt.JobID;
  Result.AttemptID := Attempt.AttemptID;
  Result.DispatchID := Attempt.DispatchID;
  Result.LabelID := Attempt.LabelID;
  Result.CopyNumber := Attempt.CopyNumber;
end;

function TMockPrintQueue.Arm(const Claim: TQueueClaim; Generation: Int64;
  const BindingHash: string): TQueueAuthorization;
var
  Index: Integer;
  Attempt: TMockQueueAttempt;
  Tag: string;
begin
  ValidateAgent(Generation, Claim.Epoch, False);
  Index := FindAttempt(Claim.AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Attempt := FAttempts[Index];
  if (Attempt.State <> qasSubmitting) or (Attempt.FenceToken <> Claim.FenceToken) or
     (Attempt.Generation <> Generation) then
    raise EPrintQueueError.Create(qekStaleFence, 'Attempt fence or generation is stale.');
  if IsDispatchSuperseded(Attempt.DispatchID) then
    raise EPrintQueueError.Create(qekSuperseded, 'Dispatch is superseded.');
  if (BindingHash <> Attempt.BindingHash) then
    raise EPrintQueueError.Create(qekConflict, 'Binding does not match the claimed attempt.');
  if Attempt.DocumentTag <> '' then
    raise EPrintQueueError.Create(qekConflict, 'Attempt was already authorized.');
  Tag := 'RL-' + FEpoch + '-' + IntToStr(Attempt.AttemptID) + '-' +
    Format('%.12d', [FenceCounter + 1]);
  Result := Default(TQueueAuthorization);
  Result.DocumentTag := Tag;
  Result.QueueName := Attempt.QueueName;
  Result.BindingHash := BindingHash;
  FAttempts[Index].DocumentTag := Tag;
  Checkpoint(fpAfterAuthorizationCommit, IntToStr(Attempt.AttemptID));
end;

procedure TMockPrintQueue.Finish(const Claim: TQueueClaim; Generation: Int64;
  const Authorization: TQueueAuthorization; State: TQueueAttemptState;
  const QueueName, DocumentTag: string; ExternalJobID, BytesAccepted: Int64;
  const ErrorText: string);
var
  Index: Integer;
  Attempt: TMockQueueAttempt;
  Text: string;
begin
  ValidateAgent(Generation, Claim.Epoch, True);
  Index := FindAttempt(Claim.AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Attempt := FAttempts[Index];
  if (Attempt.State <> qasSubmitting) or (Attempt.FenceToken <> Claim.FenceToken) or
     (Attempt.Generation <> Generation) then
    raise EPrintQueueError.Create(qekStaleFence, 'Attempt fence or generation is stale.');
  if not (State in [qasSubmitted, qasFailedSafe, qasUnknown]) then
    raise EPrintQueueError.Create(qekInvalidInput, 'Finish state is invalid.');
  if (Attempt.DocumentTag <> '') and (DocumentTag <> Attempt.DocumentTag) then
    raise EPrintQueueError.Create(qekInvalidInput, 'Document tag does not match authorization.');
  if (Attempt.DocumentTag = '') and (DocumentTag <> '') then
    raise EPrintQueueError.Create(qekInvalidInput, 'Unarmed attempt cannot supply a document tag.');
  if QueueName <> Attempt.QueueName then
    raise EPrintQueueError.Create(qekInvalidInput, 'Queue name does not match claim.');
  if (Attempt.DocumentTag <> '') and (Authorization.DocumentTag <> Attempt.DocumentTag) then
    raise EPrintQueueError.Create(qekInvalidInput, 'Authorization record does not match.');
  Text := Trim(ErrorText);
  if (State = qasSubmitted) and ((DocumentTag = '') or (ExternalJobID <= 0) or
     (BytesAccepted < 0)) then
    raise EPrintQueueError.Create(qekInvalidInput, 'Submitted receipt is incomplete.');
  if (State = qasFailedSafe) and ((DocumentTag <> '') or (ExternalJobID <> 0) or
     (BytesAccepted <> 0) or (Text = '')) then
    raise EPrintQueueError.Create(qekInvalidInput, 'FAILED_SAFE is only valid before arming with a reason.');
  if (State = qasUnknown) and (Text = '') then
    raise EPrintQueueError.Create(qekInvalidInput, 'UNKNOWN requires a reason.');

  Checkpoint(fpDuringDatabaseResultCommit, IntToStr(Attempt.AttemptID));

  if FailFinishWithQueueError then
  begin
    FFinishQueueErrorRaised := True;
    raise EPrintQueueError.Create(qekUnavailable,
      'Database unavailable while committing the print result.');
  end;

  FAttempts[Index].State := State;
  FAttempts[Index].QueueName := QueueName;
  FAttempts[Index].ExternalJobID := ExternalJobID;
  FAttempts[Index].BytesAccepted := BytesAccepted;
  FAttempts[Index].ErrorText := Text;
  if State = qasUnknown then
  begin
    FHeld := True;
    if FHoldReason = '' then FHoldReason := 'UNKNOWN attempt requires reconciliation.';
  end;
  RefreshJob(Attempt.JobID);

  Checkpoint(fpAfterDatabaseResultCommit, IntToStr(Attempt.AttemptID));
end;

function TMockPrintQueue.TryStoredReceipt(const Claim: TQueueClaim;
  Generation: Int64): TQueueStoredReceipt;
var
  Index: Integer;
  Attempt: TMockQueueAttempt;
  Decision: string;
begin
  ValidateAgent(Generation, Claim.Epoch, True);
  Index := FindAttempt(Claim.AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Attempt := FAttempts[Index];
  if (Attempt.FenceToken <> Claim.FenceToken) or (Attempt.Generation <> Generation) then
    raise EPrintQueueError.Create(qekStaleFence, 'Receipt fence is stale.');
  Result := Default(TQueueStoredReceipt);
  Result.Found := True;
  Result.State := Attempt.State;
  Result.ExternalJobID := Attempt.ExternalJobID;
  Result.BytesAccepted := Attempt.BytesAccepted;
  Result.QueueName := Attempt.QueueName;
  Result.DocumentTag := Attempt.DocumentTag;
  Result.ErrorText := Attempt.ErrorText;
  if FDecisions.TryGetValue(Attempt.AttemptID, Decision) then Result.Decision := Decision;
end;

function TMockPrintQueue.AttemptState(AttemptID: Int64): TQueueAttemptState;
var
  Index: Integer;
begin
  if FailAttemptStateAfterFinishFailure and FFinishQueueErrorRaised then
    raise EPrintQueueError.Create(qekUnavailable,
      'Database unavailable while reading the attempt state.');
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].State;
end;

function TMockPrintQueue.InspectAttempt(AttemptID: Int64): TQueueAttemptIdentity;
var
  Index: Integer;
  Attempt: TMockQueueAttempt;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Attempt := FAttempts[Index];
  Result := Default(TQueueAttemptIdentity);
  Result.AttemptID := Attempt.AttemptID;
  Result.JobID := Attempt.JobID;
  Result.JobItemID := Attempt.AttemptID;
  Result.LabelID := Attempt.LabelID;
  Result.DispatchID := Attempt.DispatchID;
  Result.DispatchRevision := 1;
  Result.CopyNumber := Attempt.CopyNumber;
  Result.ProfileID := Attempt.Material.ProfileID;
  Result.ProfileRevision := Attempt.Material.ProfileRevision;
  Result.State := Attempt.State;
  Result.QueueName := Attempt.QueueName;
  if Result.QueueName = '' then Result.QueueName := Attempt.Material.QueueName;
end;

function TMockPrintQueue.StoredReceipt(AttemptID: Int64): TQueueStoredReceipt;
var
  Index: Integer;
  Attempt: TMockQueueAttempt;
  Decision: string;
begin
  Result := Default(TQueueStoredReceipt);
  Index := FindAttempt(AttemptID);
  if Index < 0 then Exit;
  Attempt := FAttempts[Index];
  Result.Found := True;
  Result.State := Attempt.State;
  Result.ExternalJobID := Attempt.ExternalJobID;
  Result.BytesAccepted := Attempt.BytesAccepted;
  Result.QueueName := Attempt.QueueName;
  Result.DocumentTag := Attempt.DocumentTag;
  Result.ErrorText := Attempt.ErrorText;
  if FDecisions.TryGetValue(Attempt.AttemptID, Decision) then Result.Decision := Decision;
end;

function TMockPrintQueue.IsHeld: Boolean;
begin
  Result := FHeld;
end;

function TMockPrintQueue.CurrentEpoch: string;
begin
  Result := FEpoch;
end;

function TMockPrintQueue.CurrentGeneration: Int64;
begin
  Result := FGeneration;
end;

function TMockPrintQueue.HoldReason: string;
begin
  Result := FHoldReason;
end;

procedure TMockPrintQueue.Hold(const Reason: string);
begin
  if FHeld then raise EPrintQueueError.Create(qekConflict, 'Queue is already held.');
  FHeld := True;
  FHoldReason := Reason;
end;

procedure TMockPrintQueue.Release(const Epoch: string; Generation: Int64;
  const Reason: string);
var
  I, J: Integer;
  Attempt: TMockQueueAttempt;
begin
  if Trim(Reason) = '' then
    raise EPrintQueueError.Create(qekInvalidInput, 'Release reason is required.');
  if not FHeld then raise EPrintQueueError.Create(qekConflict, 'Queue is not held.');
  if Epoch <> FEpoch then raise EPrintQueueError.Create(qekStaleEpoch, 'Release epoch is stale.');
  if (Generation <= 0) or (Generation <> FGeneration) then
    raise EPrintQueueError.Create(qekStaleGeneration, 'Release generation is stale.');
  for I := 0 to High(FAttempts) do
  begin
    Attempt := FAttempts[I];
    if Attempt.State = qasSubmitting then
      raise EPrintQueueError.Create(qekConflict, 'A submission is still in flight.');
    if (Attempt.State = qasUnknown) and not FDecisions.ContainsKey(Attempt.AttemptID) then
      raise EPrintQueueError.Create(qekConflict, 'An UNKNOWN attempt still requires reconciliation.');
    if Attempt.State = qasPrepared then
    begin
      J := FindJob(Attempt.JobID);
      if (J >= 0) and (FJobs[J].Epoch <> Epoch) then
        raise EPrintQueueError.Create(qekConflict, 'Old-epoch pending work requires cancellation or review.');
    end;
  end;
  FHeld := False;
  FHoldReason := '';
end;

procedure TMockPrintQueue.CancelRemaining(JobID: Int64; const Reason: string);
var
  I, Count: Integer;
  Text: string;
begin
  Text := Trim(Reason);
  if Text = '' then
    raise EPrintQueueError.Create(qekInvalidInput, 'Cancellation reason is required.');
  if FindJob(JobID) < 0 then raise EPrintQueueError.Create(qekNotFound, 'Job not found.');
  Count := 0;
  for I := 0 to High(FAttempts) do
    if (FAttempts[I].JobID = JobID) and (FAttempts[I].State = qasPrepared) then
    begin
      FAttempts[I].State := qasCancelled;
      FAttempts[I].ErrorText := Text;
      Inc(Count);
    end;
  if Count = 0 then
    raise EPrintQueueError.Create(qekConflict, 'No remaining PREPARED attempts to cancel.');
  RefreshJob(JobID);
end;

procedure TMockPrintQueue.RecoverUnknown(AttemptID: Int64; Generation: Int64;
  const Epoch, Fence, Reason: string);
var
  Index: Integer;
  Attempt: TMockQueueAttempt;
begin
  if Trim(Reason) = '' then
    raise EPrintQueueError.Create(qekInvalidInput, 'Recovery reason is required.');
  if not FHeld then raise EPrintQueueError.Create(qekConflict, 'Queue must be held for recovery.');
  if Epoch <> FEpoch then raise EPrintQueueError.Create(qekStaleEpoch, 'Recovery epoch is stale.');
  if (Generation <= 0) or (Generation <> FGeneration) then
    raise EPrintQueueError.Create(qekStaleGeneration, 'Recovery generation is stale.');
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Attempt := FAttempts[Index];
  if (Attempt.State <> qasSubmitting) or (Attempt.FenceToken <> Fence) or
     (Attempt.Generation <> Generation) then
    raise EPrintQueueError.Create(qekStaleFence, 'Only a matching stale SUBMITTING attempt can be isolated.');
  Inc(FGeneration);
  FAttempts[Index].State := qasUnknown;
  FAttempts[Index].ErrorText := Trim(Reason);
  RefreshJob(Attempt.JobID);
end;

procedure TMockPrintQueue.ReconcileUnknown(AttemptID: Int64;
  const Decision, Reason: string);
var
  Index: Integer;
begin
  if Trim(Reason) = '' then
    raise EPrintQueueError.Create(qekInvalidInput, 'Reconciliation reason is required.');
  if not FHeld then raise EPrintQueueError.Create(qekConflict, 'Queue must be held for reconciliation.');
  if (Decision <> 'NO_REPRINT') and (Decision <> 'REPLACE') then
    raise EPrintQueueError.Create(qekInvalidInput, 'Unknown reconciliation decision.');
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  if FAttempts[Index].State <> qasUnknown then
    raise EPrintQueueError.Create(qekConflict, 'Attempt is not UNKNOWN.');
  if FDecisions.ContainsKey(AttemptID) then
    raise EPrintQueueError.Create(qekConflict, 'Attempt already has a disposition.');
  FDecisions.Add(AttemptID, Decision);
  RefreshJob(FAttempts[Index].JobID);
end;

procedure TMockPrintQueue.RotateEpoch(const NewEpoch: string;
  ExpectedGeneration: Int64);
var
  I: Integer;
begin
  if not FHeld then raise EPrintQueueError.Create(qekConflict, 'Queue must be held for epoch rotation.');
  if (Trim(NewEpoch) = '') or (NewEpoch = FEpoch) then
    raise EPrintQueueError.Create(qekInvalidInput, 'New restore epoch is invalid.');
  if (ExpectedGeneration <= 0) or (ExpectedGeneration <> FGeneration) then
    raise EPrintQueueError.Create(qekStaleGeneration, 'Rotation generation is stale.');
  for I := 0 to High(FJobs) do
    if FJobs[I].Epoch = NewEpoch then
      raise EPrintQueueError.Create(qekInvalidInput, 'Restore epoch was already used.');
  Inc(FGeneration);
  FEpoch := NewEpoch;
end;

procedure TMockPrintQueue.MarkDispatchSuperseded(DispatchID: Int64);
begin
  FSuperseded.AddOrSetValue(DispatchID, True);
end;

function TMockPrintQueue.IsDispatchSuperseded(DispatchID: Int64): Boolean;
begin
  Result := False;
  if FSuperseded.ContainsKey(DispatchID) then Result := FSuperseded[DispatchID];
end;

function TMockPrintQueue.AttemptCountByState(State: TQueueAttemptState): Integer;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(FAttempts) do
    if FAttempts[I].State = State then Inc(Result);
end;

function TMockPrintQueue.AttemptIDs: TArray<Int64>;
var
  I: Integer;
begin
  SetLength(Result, Length(FAttempts));
  for I := 0 to High(FAttempts) do Result[I] := FAttempts[I].AttemptID;
end;

function TMockPrintQueue.AttemptIDsForJob(JobID: Int64): TArray<Int64>;
var
  I, Count: Integer;
begin
  SetLength(Result, 0);
  Count := 0;
  for I := 0 to High(FAttempts) do
    if FAttempts[I].JobID = JobID then
    begin
      SetLength(Result, Count + 1);
      Result[Count] := FAttempts[I].AttemptID;
      Inc(Count);
    end;
end;

function TMockPrintQueue.AttemptJobID(AttemptID: Int64): Int64;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].JobID;
end;

function TMockPrintQueue.AttemptLabelID(AttemptID: Int64): Int64;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].LabelID;
end;

function TMockPrintQueue.AttemptCopyNumber(AttemptID: Int64): Integer;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].CopyNumber;
end;

function TMockPrintQueue.AttemptFence(AttemptID: Int64): string;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].FenceToken;
end;

function TMockPrintQueue.AttemptDocumentTag(AttemptID: Int64): string;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].DocumentTag;
end;

function TMockPrintQueue.AttemptExternalJobID(AttemptID: Int64): Int64;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].ExternalJobID;
end;

function TMockPrintQueue.AttemptBytesAccepted(AttemptID: Int64): Int64;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].BytesAccepted;
end;

function TMockPrintQueue.AttemptPriorID(AttemptID: Int64): Int64;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].PriorAttemptID;
end;

function TMockPrintQueue.AttemptErrorText(AttemptID: Int64): string;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].ErrorText;
end;

function TMockPrintQueue.AttemptQueueName(AttemptID: Int64): string;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].QueueName;
end;

function TMockPrintQueue.AttemptMaterial(AttemptID: Int64): TQueuedPrintMaterial;
var Index: Integer;
begin
  Index := FindAttempt(AttemptID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Attempt not found.');
  Result := FAttempts[Index].Material;
end;

function TMockPrintQueue.JobState(JobID: Int64): string;
var Index: Integer;
begin
  Index := FindJob(JobID);
  if Index < 0 then raise EPrintQueueError.Create(qekNotFound, 'Job not found.');
  Result := FJobs[Index].State;
end;

function TMockPrintQueue.JobAttemptCount(JobID: Int64): Integer;
var I: Integer;
begin
  Result := 0;
  for I := 0 to High(FAttempts) do
    if FAttempts[I].JobID = JobID then Inc(Result);
end;

function TMockPrintQueue.DecisionFor(AttemptID: Int64): string;
begin
  Result := '';
  FDecisions.TryGetValue(AttemptID, Result);
end;

end.

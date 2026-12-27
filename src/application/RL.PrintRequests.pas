unit RL.PrintRequests;
interface
uses System.SysUtils, RL.PrintRequestTypes, RL.IssuedLabelCatalog, RL.PrintQueue,
 RL.PhysicalTestMode;
type
 TPrintRequestService = class
 private
  FCatalog:IIssuedLabelCatalog; FRepository:IPrintRequestRepository;
  FJournal:IPrintRequestJournal; FProofs:IPrintProofValidator; FEpoch:string;
  FPhysicalTestGate:IPhysicalTestGate;
  function Resolve(const Pending:TPendingPrintRequest):TPrintResult;
  procedure EnsureReservedAndBound(const Command:TPrintCommand; JobID:Int64);
 public
  constructor Create(const Catalog:IIssuedLabelCatalog; const Repository:IPrintRequestRepository;
   const Journal:IPrintRequestJournal; const Proofs:IPrintProofValidator; const Epoch:string;
   const PhysicalTestGate:IPhysicalTestGate = nil);
  function Prepare(const Dispatch:TGUID; const Selection:TPrintSelectionSpec;
   const Binding:string; const PriorAttempts:TArray<TPrintSelection>; const Reason:string):TPrintResult;
  function SubmitPending:TPrintResult;
  function RecoverPending:TPrintResult;
  function SupervisorResolveUnresolved(const UUID:TGUID; const Fingerprint,Evidence:string;
   Action:TSupervisorRecoveryAction):TPrintResult;
  function RequestStatus(JobID,AfterAttempt:Int64; out Rows:TArray<TPrintCopyStatus>):TPrintOutcome;
  function Cancel(JobID:Int64; const Reason:string):TPrintOutcome;
  function Reconcile(AttemptID:Int64; const Decision,Reason:string):TPrintOutcome;
  function Observe(AttemptID:Int64; const EventCode,Reason:string):TPrintOutcome;
  function ResolvePendingRecovery(Action:TSupervisorRecoveryAction; const Evidence:string):TPrintResult;
 end;
implementation
uses RL.PrintSelection, RL.PrintRequestFingerprint, RL.FixedSlipModel, RL.DispatchWorkflow;
function ValidReason(const Reason:string):Boolean;
begin Result:=(SQLSpaceTrim(Reason)<>'') and (Length(Reason)<=500) and
 (Pos(#9,Reason)=0) and (Pos(#10,Reason)=0) and (Pos(#13,Reason)=0); end;
procedure ApplyOutcome(var R:TPrintResult; Outcome:TPrintOutcome);
begin
 R.Outcome:=Outcome;
 case Outcome of
  poDatabaseUnavailable:R.Recovery:=proDatabaseUnavailable;
  poFingerprintConflict:begin R.Recovery:=proFoundMismatch; R.RecoveryRequiresSupervisor:=True; end;
  poPermissionDenied:begin R.Recovery:=proNotVisible; R.RecoveryRequiresSupervisor:=True; end;
  poSupervisorApprovalRequired:begin R.Recovery:=proSupervisorReconciliationRequired; R.RecoveryRequiresSupervisor:=True; end;
  poRecoveryRequired:begin R.Recovery:=proExistenceUnknown; R.RecoveryRequiresSupervisor:=True; end;
 else R.Recovery:=proNone;
 end;
end;
function ReceiptEvidence(const Receipt:TPrintReceipt):string;
begin Result:='job='+IntToStr(Receipt.JobID)+';state='+Receipt.State+';epoch='+Receipt.Epoch+
 ';fingerprint='+Receipt.Fingerprint+';requester='+IntToStr(Ord(Receipt.IsRequester)); end;
function SameDatabaseScope(const LeftScope,RightScope:string):Boolean;
var I,J:Integer;
begin I:=Pos('|',LeftScope); J:=Pos('|',RightScope);
 Result:=(I>1) and (J>1) and (Copy(LeftScope,1,I-1)=Copy(RightScope,1,J-1)); end;
constructor TPrintRequestService.Create(const Catalog:IIssuedLabelCatalog;
 const Repository:IPrintRequestRepository; const Journal:IPrintRequestJournal;
 const Proofs:IPrintProofValidator; const Epoch:string;
 const PhysicalTestGate:IPhysicalTestGate);
var Canonical:string;
begin
 inherited Create;
 PrintRequire((Catalog<>nil) and (Repository<>nil) and (Journal<>nil) and (Proofs<>nil),poValidationFailed);
 Canonical:='';
 try Canonical:=UpperCase(Copy(GUIDToString(StringToGUID('{'+Epoch+'}')),2,36));
 except on E:Exception do PrintRequire(False,poValidationFailed); end;
 PrintRequire(Canonical=Epoch,poValidationFailed);
 FCatalog:=Catalog; FRepository:=Repository;
 FJournal:=Journal; FProofs:=Proofs; FEpoch:=Epoch;
 FPhysicalTestGate:=PhysicalTestGate;
end;
function BuildPhysicalTestReservation(const Command:TPrintCommand):TPhysicalTestReservation;
var I,J,K:Integer; Row:TPrintSelection;
 function RequestText(const U:TGUID):string;
 begin Result:=UpperCase(Copy(GUIDToString(U),2,36)); end;
begin
 Result:=Default(TPhysicalTestReservation);
 Result.RequestUUID:=RequestText(Command.UUID);
 Result.Fingerprint:=Command.Fingerprint;
 Result.DispatchID:=Command.DispatchID; Result.DispatchRevision:=Command.Revision;
 Result.ProfileID:=Command.ProfileID; Result.ProfileRevision:=Command.ProfileRevision;
 Result.BindingHash:=Command.Binding; Result.JobID:=0;
 for I:=0 to High(Command.Rows) do begin
  Row:=Command.Rows[I];
  for J:=1 to Row.Copies do begin
   K:=Length(Result.Labels); SetLength(Result.Labels,K+1);
   Result.Labels[K].LabelID:=Row.LabelID; Result.Labels[K].CopyNumber:=J;
   Result.Labels[K].Sent:=False;
  end;
 end;
end;
procedure TPrintRequestService.EnsureReservedAndBound(const Command:TPrintCommand;
 JobID:Int64);
var Reservation:TPhysicalTestReservation;
begin
 if FPhysicalTestGate=nil then Exit;
 Reservation:=BuildPhysicalTestReservation(Command);
 FPhysicalTestGate.ReserveSubmission(Reservation);
 FPhysicalTestGate.BindSubmission(Reservation.RequestUUID,Reservation.Fingerprint,JobID);
end;
function TPrintRequestService.Prepare(const Dispatch:TGUID; const Selection:TPrintSelectionSpec;
 const Binding:string; const PriorAttempts:TArray<TPrintSelection>; const Reason:string):TPrintResult;
var Lease:IInterface; Pending,Old:TPendingPrintRequest; C:TPrintCommand;
 Catalog:TArray<TIssuedLabelRow>; B:TPrintBinding; R:TIssuedLabelRow;
 I,J,Matches:Integer; Summary:TPrintSummary;
begin
 Result:=Default(TPrintResult);
 try
  Lease:=FJournal.AcquireOperation;
  PrintRequire(not FJournal.TryLoad(Old),poRecoveryRequired);
  Catalog:=FCatalog.ReadCatalog(Dispatch); ValidateIssuedCatalog(Dispatch,Catalog);
  C:=Default(TPrintCommand); C.DispatchUUID:=Dispatch; C.Rows:=ResolvePrintSelection(Catalog,Selection);
  C.Purpose:='ORIGINAL'; C.Reason:=SQLSpaceTrim(Reason); C.Confirmed:=Selection.Confirmed;
  if Length(PriorAttempts)>0 then begin
   PrintRequire(FRepository.IsSupervisor,poSupervisorApprovalRequired); C.Purpose:='REPRINT';
   PrintRequire(Length(PriorAttempts)=Length(C.Rows),poValidationFailed);
   for I:=0 to High(C.Rows) do begin
    Matches:=0;
    for J:=0 to High(PriorAttempts) do if C.Rows[I].LabelID=PriorAttempts[J].LabelID then begin
     C.Rows[I].PriorID:=PriorAttempts[J].PriorID; Inc(Matches);
    end;
    PrintRequire(Matches=1,poValidationFailed);
   end;
  end;
  ValidatePrintSelection(C.Rows,C.Confirmed,C.Purpose='REPRINT',C.Reason);
  C.Scope:=FRepository.Scope; C.Epoch:=FEpoch; C.Binding:=Binding;
  C.DispatchID:=Catalog[0].DispatchID; C.Revision:=Catalog[0].Revision;
  C.ProfileID:=Catalog[0].ProfileID; C.ProfileRevision:=Catalog[0].ProfileRevision;
  B:=FCatalog.ReadBinding(Dispatch,Binding);
  PrintRequire(not B.OnHold,poQueueHeld); PrintRequire(B.Approved,poUnqualifiedPrinterProfile);
  Summary:=Default(TPrintSummary); Summary.DispatchNumber:=Catalog[0].DispatchNumber;
  Summary.ProfileID:=C.ProfileID; Summary.ProfileRevision:=C.ProfileRevision;
  Summary.ReprintReason:=C.Reason; Summary.AdditionalCopyConfirmationRequired:=Selection.Copies>1;
  SetLength(Summary.Labels,Length(C.Rows));
  for I:=0 to High(C.Rows) do begin
   Matches:=0;
   for R in Catalog do if R.LabelID=C.Rows[I].LabelID then begin
    Inc(Matches);
    PrintRequire((C.Purpose<>'ORIGINAL') or not R.HasPrintHistory,poDuplicateOriginal);
    Summary.Labels[I].ItemID:=R.ItemID; Summary.Labels[I].ProductID:=R.ProductID;
    Summary.Labels[I].BoxID:=R.BoxID; Summary.Labels[I].LabelID:=R.LabelID;
    Summary.Labels[I].BoxNumber:=R.BoxNumber; Summary.Labels[I].BoxTotal:=R.BoxTotal;
    Summary.Labels[I].Copies:=C.Rows[I].Copies;
    FProofs.Validate(R,FCatalog.ReadProof(Dispatch,R),B,Summary,I);
    Inc(Summary.TotalLabels,C.Rows[I].Copies);
   end;
   PrintRequire(Matches=1,poValidationFailed);
  end;
  Summary.QualificationStatus:='Stored proof and protected approval verified; physical printing disabled';
  C.Fingerprint:=PrintRequestFingerprint(C); CreateGUID(C.UUID);
  Pending:=Default(TPendingPrintRequest); Pending.Command:=ClonePrintCommand(C);
  FJournal.Remember(Pending);
  Result.Outcome:=poSuccess; Result.UUID:=C.UUID; Result.Summary:=Summary;
 except
  on E:EPrintRequest do ApplyOutcome(Result,E.Outcome);
  on E:EPrintSelection do Result.Outcome:=poValidationFailed;
  on E:EIssuedCatalog do Result.Outcome:=poValidationFailed;
  on E:EIssuedSlipMissingProof do Result.Outcome:=poMissingImmutableProof;
  on E:Exception do Result.Outcome:=poDatabaseUnavailable;
 end;
end;
function TPrintRequestService.Resolve(const Pending:TPendingPrintRequest):TPrintResult;
var Receipt:TPrintReceipt; Computed:string;
begin
 Result:=Default(TPrintResult); Result.UUID:=Pending.Command.UUID;
 try
  if Pending.Command.Scope<>FRepository.Scope then begin
   Result.Outcome:=poPermissionDenied; Result.Recovery:=proNotVisible;
   Result.RecoveryRequiresSupervisor:=True; Exit;
  end;
  Computed:='';
  try Computed:=PrintRequestFingerprint(Pending.Command);
  except on E:Exception do begin
   Result.Outcome:=poFingerprintConflict; Result.Recovery:=proFoundMismatch; Exit;
  end; end;
  if Computed<>Pending.Command.Fingerprint then begin
   Result.Outcome:=poFingerprintConflict; Result.Recovery:=proFoundMismatch; Exit;
  end;
  Receipt:=FRepository.Lookup(Pending.Command.UUID);
  Result.Receipt:=Receipt;
  if Receipt.JobID=0 then begin
   Result.Outcome:=poRecoveryRequired; Result.Recovery:=proExistenceUnknown;
   Result.RecoveryRequiresSupervisor:=True; Exit;
  end;
  if not Receipt.IsRequester then begin
   Result.Outcome:=poPermissionDenied; Result.Recovery:=proNotVisible;
   Result.RecoveryRequiresSupervisor:=True; Exit;
  end;
  if (Receipt.Fingerprint<>Pending.Command.Fingerprint) or (Receipt.Epoch<>Pending.Command.Epoch) then begin
   Result.Outcome:=poFingerprintConflict; Result.Recovery:=proFoundMismatch;
   Result.RecoveryRequiresSupervisor:=True; Exit;
  end;
  Result.Recovery:=proFoundMatch;
  if FPhysicalTestGate<>nil then
   EnsureReservedAndBound(Pending.Command,Receipt.JobID);
  try
   FJournal.Clear(Pending.Command.UUID);
   Result.Outcome:=poIdempotentReplay; Result.Recovery:=proCompletedWithEvidence;
   Result.RecoveryEvidence:='RECEIPT|'+ReceiptEvidence(Receipt);
  except
   on E:EPrintRequest do begin
    ApplyOutcome(Result,E.Outcome); Result.Recovery:=proFoundMatch;
    Result.RecoveryRequiresSupervisor:=True;
    Result.RecoveryEvidence:='RECEIPT|'+ReceiptEvidence(Receipt);
   end;
   on E:Exception do begin
    Result.Outcome:=poRecoveryRequired; Result.Recovery:=proFoundMatch;
    Result.RecoveryRequiresSupervisor:=True;
    Result.RecoveryEvidence:='RECEIPT|'+ReceiptEvidence(Receipt);
   end;
  end;
 except
  on E:EPrintRequest do begin
   ApplyOutcome(Result,E.Outcome);
   if Result.Recovery=proNone then begin
    Result.Recovery:=proExistenceUnknown; Result.RecoveryRequiresSupervisor:=True;
   end;
  end;
  on E:Exception do begin
   Result.Outcome:=poRecoveryRequired; Result.Recovery:=proExistenceUnknown;
   Result.RecoveryRequiresSupervisor:=True;
  end;
 end;
end;
function TPrintRequestService.SubmitPending:TPrintResult;
var Lease:IInterface; Pending:TPendingPrintRequest; Receipt:TPrintReceipt;
 Catalog:TArray<TIssuedLabelRow>; R:TIssuedLabelRow; Selected:TPrintSelection;
 Binding:TPrintBinding; Found:Boolean;
begin
 Result:=Default(TPrintResult);
 try
  Lease:=FJournal.AcquireOperation;
  PrintRequire(FJournal.TryLoad(Pending),poRecoveryRequired);
  Result.UUID:=Pending.Command.UUID;
  PrintRequire(Pending.Command.Scope=FRepository.Scope,poPermissionDenied);
  PrintRequire(Pending.Command.Fingerprint=PrintRequestFingerprint(Pending.Command),poFingerprintConflict);
  if Pending.Submitting then Exit(Resolve(Pending));
  Receipt:=FRepository.Lookup(Pending.Command.UUID);
  if Receipt.JobID<>0 then Exit(Resolve(Pending));
  Catalog:=FCatalog.ReadCatalog(Pending.Command.DispatchUUID);
  ValidateIssuedCatalog(Pending.Command.DispatchUUID,Catalog);
  for Selected in Pending.Command.Rows do begin
   Found:=False;
   for R in Catalog do if R.LabelID=Selected.LabelID then begin
    Found:=True;
    PrintRequire((R.DispatchID=Pending.Command.DispatchID) and (R.Revision=Pending.Command.Revision) and
     (R.ProfileID=Pending.Command.ProfileID) and (R.ProfileRevision=Pending.Command.ProfileRevision),poValidationFailed);
    PrintRequire(R.State<>'CANCELLED',poDispatchCancelled);
    if not R.PrintEligible then
     if R.State='ISSUED' then PrintRequire(False,poDispatchSuperseded)
     else PrintRequire(False,poValidationFailed);
    PrintRequire(R.PrintEligible,poValidationFailed);
    PrintRequire((Pending.Command.Purpose<>'ORIGINAL') or not R.HasPrintHistory,poDuplicateOriginal);
   end;
   PrintRequire(Found,poMissingImmutableProof);
  end;
  Binding:=FCatalog.ReadBinding(Pending.Command.DispatchUUID,Pending.Command.Binding);
  PrintRequire(not Binding.OnHold,poQueueHeld);
  PrintRequire(Binding.Approved,poUnqualifiedPrinterProfile);
  if FPhysicalTestGate<>nil then
   FPhysicalTestGate.ReserveSubmission(BuildPhysicalTestReservation(Pending.Command));
  // Durable intent BEFORE entering the DB transaction. An interrupted attempt is readback-only.
  Pending.Submitting:=True; FJournal.Remember(Pending);
  try Receipt:=FRepository.Enqueue(Pending.Command);
  except
   on E:EPrintRequest do begin
    if E.Outcome=poCommitOutcomeUnknown then Exit(Resolve(Pending));
    raise;
   end;
  end;
  PrintRequire(Receipt.JobID>0,poRecoveryRequired);
  PrintRequire(Receipt.Fingerprint=Pending.Command.Fingerprint,poFingerprintConflict);
  Result.Receipt:=Receipt;
  if FPhysicalTestGate<>nil then
   try
    EnsureReservedAndBound(Pending.Command,Receipt.JobID);
   except
    on E:Exception do begin
     Result.Outcome:=poRecoveryRequired; Result.Recovery:=proExistenceUnknown;
     Result.RecoveryRequiresSupervisor:=True;
     Result.RecoveryEvidence:='RECEIPT|'+ReceiptEvidence(Receipt);
     Exit;
    end;
   end;
  try
   FJournal.Clear(Pending.Command.UUID);
   Result.Outcome:=poSuccess; Result.Recovery:=proNone;
  except
   on E:Exception do begin
    Result.Outcome:=poRecoveryRequired; Result.Recovery:=proFoundMatch;
    Result.RecoveryRequiresSupervisor:=True;
    Result.RecoveryEvidence:='RECEIPT|'+ReceiptEvidence(Receipt);
   end;
  end;
 except
  on E:EPrintRequest do ApplyOutcome(Result,E.Outcome);
  on E:EPhysicalTestRefused do begin
   Result.Outcome:=poProductionPrintingDisabled; Result.Recovery:=proNone;
   Result.RecoveryRequiresSupervisor:=False;
  end;
  on E:Exception do begin
   Result.Outcome:=poRecoveryRequired; Result.Recovery:=proExistenceUnknown;
   Result.RecoveryRequiresSupervisor:=True;
  end;
 end;
end;
function TPrintRequestService.RecoverPending:TPrintResult;
var Lease:IInterface; P:TPendingPrintRequest;
begin
 Result:=Default(TPrintResult);
 try
  Lease:=FJournal.AcquireOperation;
  if not FJournal.TryLoad(P) then begin
   Result.Outcome:=poSuccess; Result.Recovery:=proNone; Exit;
  end;
  Result:=Resolve(P);
 except
  on E:EPrintRequest do begin
   ApplyOutcome(Result,E.Outcome);
   if Result.Recovery=proNone then begin
    Result.Recovery:=proExistenceUnknown; Result.RecoveryRequiresSupervisor:=True;
   end;
  end;
  on E:Exception do begin
   Result.Outcome:=poRecoveryRequired; Result.Recovery:=proExistenceUnknown;
   Result.RecoveryRequiresSupervisor:=True;
  end;
 end;
end;
function TPrintRequestService.SupervisorResolveUnresolved(const UUID:TGUID;
 const Fingerprint,Evidence:string; Action:TSupervisorRecoveryAction):TPrintResult;
var Lease:IInterface; P:TPendingPrintRequest; Receipt:TPrintReceipt; ActionCode:string;
begin
 Result:=Default(TPrintResult); Result.UUID:=UUID;
 try
  Lease:=FJournal.AcquireOperation;
  if not FJournal.TryLoad(P) then begin
   Result.Outcome:=poValidationFailed; Result.Recovery:=proNone; Exit;
  end;
  Result.UUID:=P.Command.UUID;
  PrintRequire(FRepository.IsSupervisor,poSupervisorApprovalRequired);
  PrintRequire(IsEqualGUID(UUID,P.Command.UUID) and (Fingerprint=P.Command.Fingerprint),poFingerprintConflict);
  PrintRequire(ValidReason(Evidence),poValidationFailed);
  PrintRequire(SameDatabaseScope(P.Command.Scope,FRepository.Scope),poPermissionDenied);
  ActionCode:=SupervisorRecoveryActionCode(Action);
  Receipt:=FRepository.Lookup(P.Command.UUID);
  Result.Receipt:=Receipt;
  case Action of
   sraResolveVerifiedReceipt:begin
    PrintRequire(Receipt.JobID>0,poRecoveryRequired);
    if (Receipt.Fingerprint<>P.Command.Fingerprint) or (Receipt.Epoch<>P.Command.Epoch) then
     PrintRequire(False,poFingerprintConflict);
    if FPhysicalTestGate<>nil then
     EnsureReservedAndBound(P.Command,Receipt.JobID);
   end;
   sraResolveVerifiedAbsent:begin
    if Receipt.JobID<>0 then begin
     Result.Outcome:=poValidationFailed; Result.Recovery:=proFoundMatch;
     Result.RecoveryRequiresSupervisor:=True; Exit;
    end;
   end;
  end;
  FJournal.ClearWithEvidence(P.Command.UUID,P.Command.Fingerprint,ActionCode,SQLSpaceTrim(Evidence));
  Result.Outcome:=poSuccess; Result.Recovery:=proCompletedWithEvidence;
  Result.RecoveryEvidence:='SUPERVISOR|action='+ActionCode+';'+ReceiptEvidence(Receipt)+
   ';evidence='+SQLSpaceTrim(Evidence);
 except
  on E:EPrintRequest do begin
   Result.Outcome:=E.Outcome;
   case E.Outcome of
    poSupervisorApprovalRequired:Result.Recovery:=proSupervisorReconciliationRequired;
    poFingerprintConflict:Result.Recovery:=proFoundMismatch;
    poPermissionDenied:Result.Recovery:=proNotVisible;
    poDatabaseUnavailable:Result.Recovery:=proDatabaseUnavailable;
    poRecoveryRequired:Result.Recovery:=proExistenceUnknown;
   else Result.Recovery:=proNone;
   end;
   Result.RecoveryRequiresSupervisor:=(E.Outcome<>poDatabaseUnavailable) and (E.Outcome<>poValidationFailed);
  end;
  on E:Exception do begin
   Result.Outcome:=poRecoveryRequired; Result.Recovery:=proExistenceUnknown;
   Result.RecoveryRequiresSupervisor:=True;
  end;
 end;
end;
function TPrintRequestService.RequestStatus(JobID,AfterAttempt:Int64; out Rows:TArray<TPrintCopyStatus>):TPrintOutcome;
begin
 Rows:=nil;
 try PrintRequire((JobID>0) and (AfterAttempt>=0),poValidationFailed);
  Rows:=FRepository.Status(JobID,AfterAttempt); Result:=poSuccess;
 except on E:EPrintRequest do Result:=E.Outcome; on E:Exception do Result:=poDatabaseUnavailable; end;
end;
function TPrintRequestService.Cancel(JobID:Int64; const Reason:string):TPrintOutcome;
begin
 try PrintRequire(FRepository.IsSupervisor,poSupervisorApprovalRequired);
  PrintRequire((JobID>0) and ValidReason(Reason),poValidationFailed);
  FRepository.Cancel(JobID,SQLSpaceTrim(Reason)); Result:=poSuccess;
 except on E:EPrintRequest do begin Result:=E.Outcome; if Result=poCommitOutcomeUnknown then Result:=poRecoveryRequired; end;
  on E:Exception do Result:=poRecoveryRequired; end;
end;
function TPrintRequestService.Reconcile(AttemptID:Int64; const Decision,Reason:string):TPrintOutcome;
begin
 try PrintRequire(FRepository.IsSupervisor,poSupervisorApprovalRequired);
  PrintRequire((AttemptID>0) and ValidReason(Reason) and ((Decision='NO_REPRINT') or (Decision='REPLACE')),poValidationFailed);
  FRepository.Reconcile(AttemptID,Decision,SQLSpaceTrim(Reason)); Result:=poSuccess;
 except on E:EPrintRequest do begin Result:=E.Outcome; if Result=poCommitOutcomeUnknown then Result:=poRecoveryRequired; end;
  on E:Exception do Result:=poRecoveryRequired; end;
end;
function TPrintRequestService.Observe(AttemptID:Int64; const EventCode,Reason:string):TPrintOutcome;
begin
 try PrintRequire((AttemptID>0) and ValidReason(Reason) and
   ((EventCode='CONFIRMED_PHYSICAL') or (EventCode='VOID_WASTE')),poValidationFailed);
  FRepository.RecordObservation(AttemptID,EventCode,SQLSpaceTrim(Reason)); Result:=poSuccess;
 except on E:EPrintRequest do begin Result:=E.Outcome; if Result=poCommitOutcomeUnknown then Result:=poRecoveryRequired; end;
  on E:Exception do Result:=poRecoveryRequired; end;
end;
function TPrintRequestService.ResolvePendingRecovery(Action:TSupervisorRecoveryAction;
 const Evidence:string):TPrintResult;
var P:TPendingPrintRequest;
begin
 Result:=Default(TPrintResult);
 try
  PrintRequire(FJournal.TryLoad(P),poValidationFailed);
  Result:=SupervisorResolveUnresolved(P.Command.UUID,P.Command.Fingerprint,Evidence,Action);
 except
  on E:EPrintRequest do begin
   Result.Outcome:=E.Outcome;
   if (E.Outcome=poRecoveryRequired) or (E.Outcome=poDatabaseUnavailable) then
    Result.Recovery:=proExistenceUnknown else Result.Recovery:=proNone;
   Result.RecoveryRequiresSupervisor:=True;
  end;
  on E:Exception do begin
   Result.Outcome:=poRecoveryRequired; Result.Recovery:=proExistenceUnknown;
   Result.RecoveryRequiresSupervisor:=True;
  end;
 end;
end;
end.

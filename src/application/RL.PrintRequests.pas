unit RL.PrintRequests;
interface
uses System.SysUtils, RL.PrintRequestTypes, RL.IssuedLabelCatalog, RL.PrintQueue;
type
 TPrintRequestService = class
 private
  FCatalog:IIssuedLabelCatalog; FRepository:IPrintRequestRepository;
  FJournal:IPrintRequestJournal; FProofs:IPrintProofValidator; FEpoch:string;
  function Resolve(const Pending:TPendingPrintRequest):TPrintResult;
 public
  constructor Create(const Catalog:IIssuedLabelCatalog; const Repository:IPrintRequestRepository;
   const Journal:IPrintRequestJournal; const Proofs:IPrintProofValidator; const Epoch:string);
  function Prepare(const Dispatch:TGUID; const Selection:TPrintSelectionSpec;
   const Binding:string; const PriorAttempts:TArray<TPrintSelection>; const Reason:string):TPrintResult;
  function SubmitPending:TPrintResult;
  function RecoverPending:TPrintResult;
  function RequestStatus(JobID,AfterAttempt:Int64; out Rows:TArray<TPrintCopyStatus>):TPrintOutcome;
  function Cancel(JobID:Int64; const Reason:string):TPrintOutcome;
  function Reconcile(AttemptID:Int64; const Decision,Reason:string):TPrintOutcome;
 end;
implementation
uses RL.PrintSelection, RL.PrintRequestFingerprint, RL.FixedSlipModel;
constructor TPrintRequestService.Create(const Catalog:IIssuedLabelCatalog;
 const Repository:IPrintRequestRepository; const Journal:IPrintRequestJournal;
 const Proofs:IPrintProofValidator; const Epoch:string);
begin
 inherited Create;
 PrintRequire((Catalog<>nil) and (Repository<>nil) and (Journal<>nil) and (Proofs<>nil),poValidationFailed);
 StringToGUID('{'+Epoch+'}'); FCatalog:=Catalog; FRepository:=Repository;
 FJournal:=Journal; FProofs:=Proofs; FEpoch:=Epoch;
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
  on E:EPrintRequest do Result.Outcome:=E.Outcome;
  on E:EPrintSelection do Result.Outcome:=poValidationFailed;
  on E:EIssuedCatalog do Result.Outcome:=poValidationFailed;
  on E:Exception do Result.Outcome:=poDatabaseUnavailable;
 end;
end;
function TPrintRequestService.Resolve(const Pending:TPendingPrintRequest):TPrintResult;
var Receipt:TPrintReceipt;
begin
 Result:=Default(TPrintResult); Result.UUID:=Pending.Command.UUID;
 try
  PrintRequire(Pending.Command.Scope=FRepository.Scope,poPermissionDenied);
  PrintRequire(Pending.Command.Fingerprint=PrintRequestFingerprint(Pending.Command),poFingerprintConflict);
  Receipt:=FRepository.Lookup(Pending.Command.UUID);
  Result.Receipt:=Receipt;
  if Receipt.JobID=0 then Result.Outcome:=poRecoveryRequired
  else if not Receipt.IsRequester then Result.Outcome:=poPermissionDenied
  else if (Receipt.Fingerprint<>Pending.Command.Fingerprint) or (Receipt.Epoch<>Pending.Command.Epoch) then
   Result.Outcome:=poFingerprintConflict
  else begin FJournal.Clear(Pending.Command.UUID); Result.Outcome:=poIdempotentReplay; end;
 except
  on E:EPrintRequest do Result.Outcome:=E.Outcome;
  on E:Exception do Result.Outcome:=poRecoveryRequired;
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
    PrintRequire(R.PrintEligible,poValidationFailed);
    PrintRequire((Pending.Command.Purpose<>'ORIGINAL') or not R.HasPrintHistory,poDuplicateOriginal);
   end;
   PrintRequire(Found,poMissingImmutableProof);
  end;
  Binding:=FCatalog.ReadBinding(Pending.Command.DispatchUUID,Pending.Command.Binding);
  PrintRequire(not Binding.OnHold,poQueueHeld);
  PrintRequire(Binding.Approved,poUnqualifiedPrinterProfile);
  // Durable intent BEFORE entering the DB transaction. An interrupted attempt is readback-only.
  Pending.Submitting:=True; FJournal.Remember(Pending);
  try Receipt:=FRepository.Enqueue(Pending.Command);
  except
   on E:EPrintRequest do begin
    if E.Outcome=poCommitOutcomeUnknown then Exit(Resolve(Pending));
    raise;
   end;
  end;
  PrintRequire(Receipt.Fingerprint=Pending.Command.Fingerprint,poFingerprintConflict);
  Result.Receipt:=Receipt; FJournal.Clear(Pending.Command.UUID); Result.Outcome:=poSuccess;
 except
  on E:EPrintRequest do Result.Outcome:=E.Outcome;
  on E:Exception do Result.Outcome:=poRecoveryRequired;
 end;
end;
function TPrintRequestService.RecoverPending:TPrintResult;
var Lease:IInterface; P:TPendingPrintRequest;
begin
 Result:=Default(TPrintResult); Result.Outcome:=poRecoveryRequired;
 try Lease:=FJournal.AcquireOperation; if FJournal.TryLoad(P) then Result:=Resolve(P);
 except on E:Exception do Result.Outcome:=poRecoveryRequired; end;
end;
function TPrintRequestService.RequestStatus(JobID,AfterAttempt:Int64; out Rows:TArray<TPrintCopyStatus>):TPrintOutcome;
begin
 Rows:=nil;
 try PrintRequire((JobID>0) and (AfterAttempt>=0),poValidationFailed);
  Rows:=FRepository.Status(JobID,AfterAttempt); Result:=poSuccess;
 except on E:EPrintRequest do Result:=E.Outcome; on E:Exception do Result:=poDatabaseUnavailable; end;
end;
function ValidReason(const Reason:string):Boolean;
begin Result:=(SQLSpaceTrim(Reason)<>'') and (Length(Reason)<=500) and
 (Pos(#9,Reason)=0) and (Pos(#10,Reason)=0) and (Pos(#13,Reason)=0); end;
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
end.

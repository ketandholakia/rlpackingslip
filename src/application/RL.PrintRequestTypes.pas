unit RL.PrintRequestTypes;
interface
uses System.SysUtils, RL.PrintQueue, RL.IssuedLabelCatalog, RL.DispatchWorkflow;
type
 TPrintOutcome = (poSuccess,poValidationFailed,poEmptySelection,poInvalidRange,
  poInvalidCopyCount,poDuplicateOriginal,poIdempotentReplay,poFingerprintConflict,
  poPermissionDenied,poMissingImmutableProof,poInvalidBitmap,poUnqualifiedPrinterProfile,
  poIncompatibleStock,poDispatchCancelled,poQueueHeld,poDatabaseUnavailable,
  poTransactionConflict,poCommitOutcomeUnknown,poSupervisorApprovalRequired,poRecoveryRequired,
  poDispatchSuperseded,poProductionPrintingDisabled,poBackendUnavailable,poQualificationRequired,
  poBindingUnavailable,poOperationInProgress);
 TPrintRecoveryOutcome = (proNone,proFoundMatch,proFoundMismatch,proNotVisible,
  proDatabaseUnavailable,proExistenceUnknown,proSupervisorReconciliationRequired,
  proCompletedWithEvidence);
 TSupervisorRecoveryAction = (sraResolveVerifiedReceipt,sraResolveVerifiedAbsent);
 EPrintRequest = class(Exception)
 private FOutcome: TPrintOutcome;
 public constructor Create(Outcome: TPrintOutcome); property Outcome:TPrintOutcome read FOutcome;
 end;
 TPrintSelectionMode = (psDispatch,psItems,psProducts,psBoxes,psRange);
 TBoxIdentity = record ItemID,BoxID:Int64; end;
 TPrintSelectionSpec = record
  Mode:TPrintSelectionMode;
  IDs:TArray<Int64>;
  Boxes:TArray<TBoxIdentity>;
  RangeItem:Int64; FirstBox,LastBox:Integer;
  Copies:Int64; Confirmed:Boolean;
 end;
 TPrintReceipt = record
  JobID:Int64; Fingerprint,Epoch,State:string; IsRequester:Boolean;
 end;
 TPrintCopyStatus = record
  JobID,LabelID,AttemptID,PriorID:Int64; CopyNumber:Integer;
  Outcome,Disposition:string; OnHold:Boolean; UpdatedUTC:TDateTime;
 end;
 TPrintCommand = record
  UUID,DispatchUUID:TGUID; Scope,Epoch,Binding,Purpose,Reason,Fingerprint:string;
  DispatchID,ProfileID:Int64; Revision,ProfileRevision:Integer;
  Confirmed:Boolean; Rows:TArray<TPrintSelection>;
 end;
 TPendingPrintRequest = record Command:TPrintCommand; Submitting:Boolean; end;
 TPrintSummaryLabel = record
  ItemID,ProductID,BoxID,LabelID:Int64; BoxNumber,BoxTotal,Copies:Integer;
  ProductName:string;
 end;
 TPrintSummary = record
  DispatchNumber,CustomerName,PONumber,ReprintReason,QualificationStatus:string;
  ProfileID:Int64; ProfileRevision,WidthUm,HeightUm,TotalLabels:Integer;
  Labels:TArray<TPrintSummaryLabel>; Warnings:TArray<string>;
  AdditionalCopyConfirmationRequired:Boolean;
 end;
 TPrintResult = record
  Outcome:TPrintOutcome; UUID:TGUID; Receipt:TPrintReceipt; Summary:TPrintSummary;
  Recovery:TPrintRecoveryOutcome; RecoveryRequiresSupervisor:Boolean;
  RecoveryEvidence:string;
 end;
 IPrintRequestDiagnostics = interface
  ['{B09E736B-E012-4BD7-9812-324552906D86}']
  procedure RecordFailure(Outcome:TPrintOutcome; const Category,Code:string);
 end;
 IPrintRequestJournal = interface
  ['{62739184-E1B0-46F5-9A01-521668F657CF}']
  function AcquireOperation:IInterface;
  function TryLoad(out Pending:TPendingPrintRequest):Boolean;
  procedure Remember(const Pending:TPendingPrintRequest);
  procedure Clear(const UUID:TGUID);
  procedure ClearWithEvidence(const UUID:TGUID; const Fingerprint,Action,Evidence:string);
 end;
 IPrintRequestRepository = interface
  ['{5275B410-A78B-4B5A-BCF4-060BC445D65A}']
  function Scope:string;
  function IsSupervisor:Boolean;
  function Lookup(const UUID:TGUID):TPrintReceipt;
  function Enqueue(const Command:TPrintCommand):TPrintReceipt;
  function Status(JobID,AfterAttempt:Int64):TArray<TPrintCopyStatus>;
  procedure Cancel(JobID:Int64; const Reason:string);
  procedure Reconcile(AttemptID:Int64; const Decision,Reason:string);
  procedure RecordObservation(AttemptID:Int64; const EventCode,Reason:string);
 end;
 IPrintProofValidator = interface
  ['{754191E6-7358-4FD4-94B1-FE6FE0A45CEF}']
  procedure Validate(const Row:TIssuedLabelRow; const Proof:TIssuedSlipSnapshot;
    const Binding:TPrintBinding; var Summary:TPrintSummary; Index:Integer);
 end;
function DefaultPrintSelection:TPrintSelectionSpec;
function ClonePrintCommand(const C:TPrintCommand):TPrintCommand;
procedure PrintRequire(Condition:Boolean; Outcome:TPrintOutcome);
function SQLSpaceTrim(const S:string):string;
function SupervisorRecoveryActionCode(Action:TSupervisorRecoveryAction):string;
function MapPrintDatabaseErrorCode(ErrorCode:Integer):TPrintOutcome;
implementation
function DefaultPrintSelection:TPrintSelectionSpec;
begin Result:=Default(TPrintSelectionSpec); Result.Mode:=psDispatch; Result.Copies:=1; end;
constructor EPrintRequest.Create(Outcome:TPrintOutcome);
begin
 if Outcome=poDatabaseUnavailable then
  inherited Create('The database is unavailable or did not complete the request. Check the connection and try again.')
 else inherited Create('The print request could not be completed.');
 FOutcome:=Outcome;
end;
procedure PrintRequire(Condition:Boolean; Outcome:TPrintOutcome);
begin if not Condition then raise EPrintRequest.Create(Outcome); end;
function ClonePrintCommand(const C:TPrintCommand):TPrintCommand;
begin Result:=C; Result.Rows:=Copy(C.Rows); end;
function SQLSpaceTrim(const S:string):string;
var A,B:Integer;
begin A:=1; B:=Length(S); while (A<=B) and (S[A]=' ') do Inc(A);
 while (B>=A) and (S[B]=' ') do Dec(B); Result:=Copy(S,A,B-A+1); end;
function SupervisorRecoveryActionCode(Action:TSupervisorRecoveryAction):string;
begin
 case Action of
  sraResolveVerifiedReceipt:Result:='RESOLVE_VERIFIED_RECEIPT';
  sraResolveVerifiedAbsent:Result:='RESOLVE_VERIFIED_ABSENT';
 else raise EPrintRequest.Create(poValidationFailed);
 end;
end;
function MapPrintDatabaseErrorCode(ErrorCode:Integer):TPrintOutcome;
begin
 case ErrorCode of
  335544352:Result:=poPermissionDenied;
  335544336,335544345,335544451:Result:=poTransactionConflict;
  // Firebird user-defined exceptions share one engine code. Individual
  // RL_* names are not structurally distinguishable without matching localized
  // server text, so preserve the conservative conflict classification.
  335544517:Result:=poTransactionConflict;
 else Result:=poDatabaseUnavailable;
 end;
end;
end.

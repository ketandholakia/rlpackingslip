unit RL.PrintRequestHardeningTests;
interface
uses System.SysUtils, DUnitX.TestFramework, RL.PrintRequestTypes, RL.IssuedLabelCatalog,
 RL.PrintQueue, RL.DispatchWorkflow, RL.PrintRequests, RL.PrintRequestFingerprint;
type
 THardeningMock=class(TInterfacedObject,IIssuedLabelCatalog,IPrintRequestRepository,IPrintRequestJournal)
 public
  Catalog:TArray<TIssuedLabelRow>; Binding:TPrintBinding; Pending:TPendingPrintRequest;
  HasPending,Supervisor,HasReceipt,MissingProof,LookupFails,TryLoadFails:Boolean;
  LookupFailure,TryLoadFailure:TPrintOutcome;
  Receipt:TPrintReceipt; Enqueues,Lookups,Clears,EvidencedClears:Integer;
  LastAction,LastEvidence,ScopeValue:string;
  function ReadCatalog(const Dispatch:TGUID):TArray<TIssuedLabelRow>;
  function ReadProof(const Dispatch:TGUID; const Row:TIssuedLabelRow):TIssuedSlipSnapshot;
  function ReadBinding(const Dispatch:TGUID; const Value:string):TPrintBinding;
  function Scope:string; function IsSupervisor:Boolean;
  function Lookup(const UUID:TGUID):TPrintReceipt;
  function Enqueue(const Command:TPrintCommand):TPrintReceipt;
  function Status(JobID,AfterAttempt:Int64):TArray<TPrintCopyStatus>;
  procedure Cancel(JobID:Int64; const Reason:string);
  procedure Reconcile(AttemptID:Int64; const Decision,Reason:string);
  procedure RecordObservation(AttemptID:Int64; const EventCode,Reason:string);
  function AcquireOperation:IInterface;
  function TryLoad(out Value:TPendingPrintRequest):Boolean;
  procedure Remember(const Value:TPendingPrintRequest);
  procedure Clear(const UUID:TGUID);
  procedure ClearWithEvidence(const UUID:TGUID; const Fingerprint,Action,Evidence:string);
 end;
 TAcceptProofValidator=class(TInterfacedObject,IPrintProofValidator)
 public
  procedure Validate(const Row:TIssuedLabelRow; const Proof:TIssuedSlipSnapshot;
   const Binding:TPrintBinding; var Summary:TPrintSummary; Index:Integer);
 end;
 [TestFixture] TPrintRequestHardeningTests=class
 private
  M:THardeningMock; S:TPrintRequestService;
  procedure SeedCatalog(Superseded:Boolean=False);
  procedure PrepareOne;
  procedure SeedReceipt(Matching:Boolean=True);
  function MakePending(const ScopeName:string; Submitting:Boolean=False):TPendingPrintRequest;
  function TempRoot:string;
  procedure RemoveRoot(const Root:string);
  function JournalPath(const Root,Scope:string):string;
  function CatchOutcome(const Work:TProc):TPrintOutcome;
 public
  [Setup] procedure Setup;
  [TearDown] procedure TearDown;
  [Test] procedure SupersededDispatchTyped;
  [Test] procedure SubmitRechecksSupersession;
  [Test] procedure MissingProofReaderClassified;
  [Test] procedure InvalidEpochRejected;
  [Test] procedure DatabaseErrorClassification;
  [Test] procedure RecoveryDatabaseUnavailable;
  [Test] procedure RecoveryAbsentExistenceUnknown;
  [Test] procedure RecoveryFingerprintMismatch;
  [Test] procedure RecoveryNotRequesterNotVisible;
  [Test] procedure RecoveryFoundMatchEvidence;
  [Test] procedure RecoveryScopeMismatchNotVisible;
  [Test] procedure RecoveryNoPending;
  [Test] procedure JournalLoadFailurePreserved;
  [Test] procedure SupervisorRequiresAuthorization;
  [Test] procedure SupervisorRequiresEvidence;
  [Test] procedure SupervisorRequiresIdentity;
  [Test] procedure SupervisorAbsentRejectsReceipt;
  [Test] procedure SupervisorVerifiedReceiptClears;
  [Test] procedure SupervisorAbsentInvestigationClears;
  [Test] procedure SupervisorDatabaseUnavailableRefused;
  [Test] procedure SupervisorCrossDatabaseRefused;
  [Test] procedure JournalRoundTripAndEvidence;
  [Test] procedure JournalRejectsCorruptTruncated;
  [Test] procedure JournalRejectsUnsupportedVersionAndUuid;
  [Test] procedure JournalFingerprintMismatchPreserved;
  [Test] procedure JournalScopesIsolated;
  [Test] procedure JournalMissingDirectoryAndScopeRejected;
  [Test] procedure JournalRememberRejectsDowngrade;
  [Test] procedure JournalClearWrongUuidPreserved;
 end;
implementation
uses System.IOUtils, RL.FixedSlipModel, RL.PrintRequestJournalFile;
function THardeningMock.ReadCatalog(const Dispatch:TGUID):TArray<TIssuedLabelRow>;
begin Result:=Copy(Catalog); end;
function THardeningMock.ReadProof(const Dispatch:TGUID; const Row:TIssuedLabelRow):TIssuedSlipSnapshot;
begin
 if MissingProof then raise EIssuedSlipMissingProof.Create('missing immutable proof');
 Result:=Default(TIssuedSlipSnapshot);
end;
function THardeningMock.ReadBinding(const Dispatch:TGUID; const Value:string):TPrintBinding;
begin Result:=Binding; end;
function THardeningMock.Scope:string; begin Result:=ScopeValue; end;
function THardeningMock.IsSupervisor:Boolean; begin Result:=Supervisor; end;
function THardeningMock.Lookup(const UUID:TGUID):TPrintReceipt;
begin
 Inc(Lookups);
 if LookupFails then raise EPrintRequest.Create(LookupFailure);
 Result:=Default(TPrintReceipt); if HasReceipt then Result:=Receipt;
end;
function THardeningMock.Enqueue(const Command:TPrintCommand):TPrintReceipt;
begin Inc(Enqueues); Result:=Receipt; end;
function THardeningMock.Status(JobID,AfterAttempt:Int64):TArray<TPrintCopyStatus>;
begin Result:=nil; end;
procedure THardeningMock.Cancel(JobID:Int64; const Reason:string);
begin end;
procedure THardeningMock.Reconcile(AttemptID:Int64; const Decision,Reason:string);
begin end;
procedure THardeningMock.RecordObservation(AttemptID:Int64; const EventCode,Reason:string);
begin
end;
function THardeningMock.AcquireOperation:IInterface;
begin Result:=TInterfacedObject.Create; end;
function THardeningMock.TryLoad(out Value:TPendingPrintRequest):Boolean;
begin
 if TryLoadFails then raise EPrintRequest.Create(TryLoadFailure);
 Result:=HasPending; Value:=Pending; Value.Command:=ClonePrintCommand(Pending.Command);
end;
procedure THardeningMock.Remember(const Value:TPendingPrintRequest);
begin Pending:=Value; Pending.Command:=ClonePrintCommand(Value.Command); HasPending:=True; end;
procedure THardeningMock.Clear(const UUID:TGUID);
begin
 if not HasPending or not IsEqualGUID(UUID,Pending.Command.UUID) then raise EPrintRequest.Create(poRecoveryRequired);
 HasPending:=False; Inc(Clears);
end;
procedure THardeningMock.ClearWithEvidence(const UUID:TGUID; const Fingerprint,Action,Evidence:string);
begin
 if not HasPending or not IsEqualGUID(UUID,Pending.Command.UUID) or (Fingerprint<>Pending.Command.Fingerprint) then
  raise EPrintRequest.Create(poFingerprintConflict);
 LastAction:=Action; LastEvidence:=Evidence; Inc(EvidencedClears); HasPending:=False;
end;
procedure TAcceptProofValidator.Validate(const Row:TIssuedLabelRow; const Proof:TIssuedSlipSnapshot;
 const Binding:TPrintBinding; var Summary:TPrintSummary; Index:Integer);
begin
 if Index=0 then begin
  Summary.CustomerName:='Frozen customer'; Summary.PONumber:='PO1';
  Summary.WidthUm:=100; Summary.HeightUm:=50;
 end;
 Summary.Labels[Index].ProductName:='Frozen label';
end;
procedure TPrintRequestHardeningTests.Setup;
begin
 M:=THardeningMock.Create; M.ScopeValue:='DB|TEST_OPERATOR'; M.Binding.Approved:=True;
 SeedCatalog;
 S:=TPrintRequestService.Create(M,M,M,TAcceptProofValidator.Create,'00000000-0000-4000-8000-000000000001');
end;
procedure TPrintRequestHardeningTests.TearDown;
begin S.Free; end;
procedure TPrintRequestHardeningTests.SeedCatalog(Superseded:Boolean);
var R:TIssuedLabelRow;
begin
 R:=Default(TIssuedLabelRow);
 R.DispatchUUID:=StringToGUID('{12345678-1234-4234-8234-123456789012}');
 R.DispatchID:=10; R.ItemID:=20; R.ProductID:=30; R.BoxID:=40; R.LabelID:=800;
 R.IssueID:=60; R.TemplateVersionID:=1; R.ProfileID:=1; R.Revision:=1;
 R.LineNumber:=1; R.BoxNumber:=1; R.BoxTotal:=1; R.ProfileRevision:=1;
 R.DispatchNumber:='D1'; R.State:='ISSUED'; R.PrintEligible:=not Superseded;
 R.HasPrintHistory:=False; SetLength(M.Catalog,1); M.Catalog[0]:=R;
end;
procedure TPrintRequestHardeningTests.PrepareOne;
var ResultValue:TPrintResult;
begin
 ResultValue:=S.Prepare(M.Catalog[0].DispatchUUID,DefaultPrintSelection,StringOfChar('a',64),nil,'');
 Assert.AreEqual(Ord(poSuccess),Ord(ResultValue.Outcome));
end;
procedure TPrintRequestHardeningTests.SeedReceipt(Matching:Boolean);
begin
 M.HasReceipt:=True; M.Receipt:=Default(TPrintReceipt);
 M.Receipt.JobID:=90; M.Receipt.State:='PREPARED'; M.Receipt.IsRequester:=True;
 M.Receipt.Epoch:=M.Pending.Command.Epoch;
 if Matching then M.Receipt.Fingerprint:=M.Pending.Command.Fingerprint
 else M.Receipt.Fingerprint:=StringOfChar('0',64);
end;
function TPrintRequestHardeningTests.MakePending(const ScopeName:string; Submitting:Boolean):TPendingPrintRequest;
begin
 Result:=Default(TPendingPrintRequest);
 with Result.Command do begin
  DispatchUUID:=StringToGUID('{12345678-1234-4234-8234-123456789012}');
  CreateGUID(UUID); Scope:=ScopeName; Epoch:='00000000-0000-4000-8000-000000000001';
  Binding:=StringOfChar('a',64); Purpose:='ORIGINAL'; Reason:='';
  DispatchID:=10; ProfileID:=1; Revision:=1; ProfileRevision:=1; Confirmed:=False;
  SetLength(Rows,1); Rows[0]:=TPrintSelection.Original(800,1);
  Fingerprint:=PrintRequestFingerprint(Result.Command);
 end;
 Result.Submitting:=Submitting;
end;
function TPrintRequestHardeningTests.TempRoot:string;
var ID:TGUID;
begin
 CreateGUID(ID); Result:=TPath.Combine(TPath.GetTempPath,'RLPrintJournalTest-'+Copy(GUIDToString(ID),2,36));
 TDirectory.CreateDirectory(Result);
end;
procedure TPrintRequestHardeningTests.RemoveRoot(const Root:string);
begin
 if TDirectory.Exists(Root) then TDirectory.Delete(Root,True);
end;
function TPrintRequestHardeningTests.JournalPath(const Root,Scope:string):string;
begin Result:=TPath.Combine(Root,'print-request-'+SHA256UTF8(Scope)+'.json'); end;
function TPrintRequestHardeningTests.CatchOutcome(const Work:TProc):TPrintOutcome;
begin
 Result:=poSuccess;
 try Work(); except on E:EPrintRequest do Result:=E.Outcome; end;
end;
procedure TPrintRequestHardeningTests.SupersededDispatchTyped;
begin
 SeedCatalog(True);
 Assert.AreEqual(Ord(poDispatchSuperseded),Ord(
  S.Prepare(M.Catalog[0].DispatchUUID,DefaultPrintSelection,StringOfChar('a',64),nil,'').Outcome));
 Assert.IsFalse(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SubmitRechecksSupersession;
begin
 PrepareOne;
 M.Catalog[0].PrintEligible:=False;
 Assert.AreEqual(Ord(poDispatchSuperseded),Ord(S.SubmitPending.Outcome));
 Assert.AreEqual(0,M.Enqueues); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.MissingProofReaderClassified;
begin
 M.MissingProof:=True;
 Assert.AreEqual(Ord(poMissingImmutableProof),Ord(
  S.Prepare(M.Catalog[0].DispatchUUID,DefaultPrintSelection,StringOfChar('a',64),nil,'').Outcome));
 Assert.IsFalse(M.HasPending);
end;
procedure TPrintRequestHardeningTests.InvalidEpochRejected;
var Bad:TPrintRequestService; Outcome:TPrintOutcome; C:TPrintCommand;
begin
 Outcome:=poSuccess; Bad:=nil;
 try Bad:=TPrintRequestService.Create(M,M,M,TAcceptProofValidator.Create,'00000000-0000-4000-8000-00000000000a');
 except on E:EPrintRequest do Outcome:=E.Outcome; end;
 Bad.Free; Assert.AreEqual(Ord(poValidationFailed),Ord(Outcome));
 PrepareOne; C:=ClonePrintCommand(M.Pending.Command);
 C.Epoch:=LowerCase('00000000-0000-4000-8000-00000000000A');
 Assert.AreEqual(Ord(poValidationFailed),Ord(CatchOutcome(procedure begin PrintRequestFingerprint(C); end)));
end;
procedure TPrintRequestHardeningTests.DatabaseErrorClassification;
begin
 Assert.AreEqual(Ord(poPermissionDenied),Ord(MapPrintDatabaseErrorCode(335544352)));
 Assert.AreEqual(Ord(poTransactionConflict),Ord(MapPrintDatabaseErrorCode(335544336)));
 Assert.AreEqual(Ord(poTransactionConflict),Ord(MapPrintDatabaseErrorCode(335544345)));
 Assert.AreEqual(Ord(poTransactionConflict),Ord(MapPrintDatabaseErrorCode(335544451)));
 Assert.AreEqual(Ord(poTransactionConflict),Ord(MapPrintDatabaseErrorCode(335544517)));
 Assert.AreEqual(Ord(poDatabaseUnavailable),Ord(MapPrintDatabaseErrorCode(999999)));
end;
procedure TPrintRequestHardeningTests.RecoveryDatabaseUnavailable;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.LookupFails:=True; M.LookupFailure:=poDatabaseUnavailable;
 R:=S.RecoverPending;
 Assert.AreEqual(Ord(poDatabaseUnavailable),Ord(R.Outcome));
 Assert.AreEqual(Ord(proDatabaseUnavailable),Ord(R.Recovery));
 Assert.AreEqual(1,M.Lookups); Assert.IsTrue(M.HasPending); Assert.AreEqual(0,M.Clears);
end;
procedure TPrintRequestHardeningTests.RecoveryAbsentExistenceUnknown;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; R:=S.RecoverPending;
 Assert.AreEqual(Ord(poRecoveryRequired),Ord(R.Outcome));
 Assert.AreEqual(Ord(proExistenceUnknown),Ord(R.Recovery));
 Assert.IsTrue(R.RecoveryRequiresSupervisor); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.RecoveryFingerprintMismatch;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; SeedReceipt(False); R:=S.RecoverPending;
 Assert.AreEqual(Ord(poFingerprintConflict),Ord(R.Outcome));
 Assert.AreEqual(Ord(proFoundMismatch),Ord(R.Recovery));
 Assert.IsTrue(R.RecoveryRequiresSupervisor); Assert.IsTrue(M.HasPending); Assert.AreEqual(0,M.Clears);
end;
procedure TPrintRequestHardeningTests.RecoveryNotRequesterNotVisible;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; SeedReceipt(True); M.Receipt.IsRequester:=False; R:=S.RecoverPending;
 Assert.AreEqual(Ord(poPermissionDenied),Ord(R.Outcome));
 Assert.AreEqual(Ord(proNotVisible),Ord(R.Recovery));
 Assert.IsTrue(R.RecoveryRequiresSupervisor); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.RecoveryFoundMatchEvidence;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; SeedReceipt(True); R:=S.RecoverPending;
 Assert.AreEqual(Ord(poIdempotentReplay),Ord(R.Outcome));
 Assert.AreEqual(Ord(proCompletedWithEvidence),Ord(R.Recovery));
 Assert.IsTrue(Pos('job=90',R.RecoveryEvidence)>0); Assert.IsFalse(M.HasPending); Assert.AreEqual(1,M.Clears);
end;
procedure TPrintRequestHardeningTests.RecoveryScopeMismatchNotVisible;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Pending.Command.Scope:='DB|OTHER'; R:=S.RecoverPending;
 Assert.AreEqual(Ord(poPermissionDenied),Ord(R.Outcome));
 Assert.AreEqual(Ord(proNotVisible),Ord(R.Recovery));
 Assert.AreEqual(0,M.Lookups); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.RecoveryNoPending;
var R:TPrintResult;
begin
 R:=S.RecoverPending;
 Assert.AreEqual(Ord(poSuccess),Ord(R.Outcome)); Assert.AreEqual(Ord(proNone),Ord(R.Recovery));
end;
procedure TPrintRequestHardeningTests.JournalLoadFailurePreserved;
var R:TPrintResult; P:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.TryLoadFails:=True; M.TryLoadFailure:=poRecoveryRequired;
 R:=S.RecoverPending;
 Assert.AreEqual(Ord(poRecoveryRequired),Ord(R.Outcome));
 Assert.AreEqual(Ord(proExistenceUnknown),Ord(R.Recovery));
 Assert.IsTrue(R.RecoveryRequiresSupervisor); Assert.IsTrue(M.HasPending);
 P:=S.Prepare(M.Catalog[0].DispatchUUID,DefaultPrintSelection,StringOfChar('a',64),nil,'');
 Assert.AreEqual(Ord(poRecoveryRequired),Ord(P.Outcome)); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorRequiresAuthorization;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; SeedReceipt(True);
 R:=S.SupervisorResolveUnresolved(M.Pending.Command.UUID,M.Pending.Command.Fingerprint,
  'investigated',sraResolveVerifiedReceipt);
 // The supervisor check runs before any evidence or clear action.
 Assert.AreEqual(Ord(poSupervisorApprovalRequired),Ord(R.Outcome));
 Assert.AreEqual(Ord(proSupervisorReconciliationRequired),Ord(R.Recovery));
 Assert.AreEqual(0,M.EvidencedClears); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorRequiresEvidence;
var R:TPrintResult; U:TGUID; F:string;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Supervisor:=True; SeedReceipt(True);
 U:=M.Pending.Command.UUID; F:=M.Pending.Command.Fingerprint;
 R:=S.SupervisorResolveUnresolved(U,F,' ',sraResolveVerifiedReceipt);
 Assert.AreEqual(Ord(poValidationFailed),Ord(R.Outcome));
 R:=S.SupervisorResolveUnresolved(U,F,'bad'+ #9 +'evidence',sraResolveVerifiedReceipt);
 Assert.AreEqual(Ord(poValidationFailed),Ord(R.Outcome));
 Assert.AreEqual(0,M.EvidencedClears); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorRequiresIdentity;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Supervisor:=True; SeedReceipt(True);
 R:=S.SupervisorResolveUnresolved(M.Pending.Command.UUID,StringOfChar('0',64),
  'investigated',sraResolveVerifiedReceipt);
 Assert.AreEqual(Ord(poFingerprintConflict),Ord(R.Outcome));
 Assert.AreEqual(Ord(proFoundMismatch),Ord(R.Recovery));
 Assert.AreEqual(0,M.EvidencedClears); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorAbsentRejectsReceipt;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Supervisor:=True; SeedReceipt(True);
 R:=S.SupervisorResolveUnresolved(M.Pending.Command.UUID,M.Pending.Command.Fingerprint,
  'investigated',sraResolveVerifiedAbsent);
 Assert.AreEqual(Ord(poValidationFailed),Ord(R.Outcome));
 Assert.AreEqual(Ord(proFoundMatch),Ord(R.Recovery));
 Assert.AreEqual(0,M.EvidencedClears); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorVerifiedReceiptClears;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Supervisor:=True; M.ScopeValue:='DB|SUPERVISOR';
 SeedReceipt(True); M.Receipt.IsRequester:=False;
 R:=S.SupervisorResolveUnresolved(M.Pending.Command.UUID,M.Pending.Command.Fingerprint,
  '  checked backup and receipt  ',sraResolveVerifiedReceipt);
 Assert.AreEqual(Ord(poSuccess),Ord(R.Outcome));
 Assert.AreEqual(Ord(proCompletedWithEvidence),Ord(R.Recovery));
 Assert.AreEqual(1,M.EvidencedClears); Assert.AreEqual('RESOLVE_VERIFIED_RECEIPT',M.LastAction);
 Assert.AreEqual('checked backup and receipt',M.LastEvidence); Assert.IsFalse(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorAbsentInvestigationClears;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Supervisor:=True;
 R:=S.SupervisorResolveUnresolved(M.Pending.Command.UUID,M.Pending.Command.Fingerprint,
  'investigated queue and backup',sraResolveVerifiedAbsent);
 Assert.AreEqual(Ord(poSuccess),Ord(R.Outcome));
 Assert.AreEqual(Ord(proCompletedWithEvidence),Ord(R.Recovery));
 Assert.AreEqual(1,M.EvidencedClears); Assert.AreEqual('RESOLVE_VERIFIED_ABSENT',M.LastAction);
 Assert.IsFalse(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorDatabaseUnavailableRefused;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Supervisor:=True;
 M.LookupFails:=True; M.LookupFailure:=poDatabaseUnavailable;
 R:=S.SupervisorResolveUnresolved(M.Pending.Command.UUID,M.Pending.Command.Fingerprint,
  'investigated',sraResolveVerifiedAbsent);
 Assert.AreEqual(Ord(poDatabaseUnavailable),Ord(R.Outcome));
 Assert.AreEqual(Ord(proDatabaseUnavailable),Ord(R.Recovery));
 Assert.AreEqual(0,M.EvidencedClears); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.SupervisorCrossDatabaseRefused;
var R:TPrintResult;
begin
 PrepareOne; M.Pending.Submitting:=True; M.Supervisor:=True; M.ScopeValue:='OTHERDB|SUPERVISOR';
 R:=S.SupervisorResolveUnresolved(M.Pending.Command.UUID,M.Pending.Command.Fingerprint,
  'investigated',sraResolveVerifiedReceipt);
 Assert.AreEqual(Ord(poPermissionDenied),Ord(R.Outcome));
 Assert.AreEqual(Ord(proNotVisible),Ord(R.Recovery));
 Assert.AreEqual(0,M.Lookups); Assert.IsTrue(M.HasPending);
end;
procedure TPrintRequestHardeningTests.JournalRoundTripAndEvidence;
var Root,Path:string; J:TPrintRequestJournalFile; P,Loaded:TPendingPrintRequest; Audit:string;
begin
 Root:=TempRoot; J:=nil;
 try
  Path:=JournalPath(Root,'DB|TEST_OPERATOR');
  J:=TPrintRequestJournalFile.Create(Root,'DB|TEST_OPERATOR');
  P:=MakePending('DB|TEST_OPERATOR',True);
  J.Remember(P);
  Assert.IsTrue(J.TryLoad(Loaded));
  Assert.IsTrue(IsEqualGUID(P.Command.UUID,Loaded.Command.UUID));
  Assert.AreEqual(P.Command.Fingerprint,Loaded.Command.Fingerprint);
  Assert.IsTrue(Loaded.Submitting);
  J.ClearWithEvidence(P.Command.UUID,P.Command.Fingerprint,'RESOLVE_VERIFIED_ABSENT','investigated queue');
  Assert.IsFalse(TFile.Exists(Path));
  Audit:=Path+'.resolution.log';
  Assert.IsTrue(TFile.Exists(Audit));
  Audit:=TFile.ReadAllText(Audit,TEncoding.UTF8);
  Assert.IsTrue(Pos('RESOLVE_VERIFIED_ABSENT',Audit)>0);
  Assert.IsTrue(Pos('investigated queue',Audit)>0);
  Assert.IsTrue(Pos(GUIDToString(P.Command.UUID),Audit)>0);
  Assert.IsFalse(J.TryLoad(Loaded));
 finally J.Free; RemoveRoot(Root); end;
end;
procedure TPrintRequestHardeningTests.JournalRejectsCorruptTruncated;
var Root,Path:string; J:TPrintRequestJournalFile; P,Loaded:TPendingPrintRequest;
begin
 Root:=TempRoot; J:=nil;
 try
  Path:=JournalPath(Root,'DB|TEST_OPERATOR');
  J:=TPrintRequestJournalFile.Create(Root,'DB|TEST_OPERATOR');
  P:=MakePending('DB|TEST_OPERATOR'); J.Remember(P);
  TFile.WriteAllText(Path,'{"version":1',TEncoding.UTF8);
  Assert.AreEqual(Ord(poRecoveryRequired),Ord(CatchOutcome(procedure begin J.TryLoad(Loaded); end)));
  Assert.IsTrue(TFile.Exists(Path));
 finally J.Free; RemoveRoot(Root); end;
end;
procedure TPrintRequestHardeningTests.JournalRejectsUnsupportedVersionAndUuid;
var Root,Path,Text:string; J:TPrintRequestJournalFile; P,Loaded:TPendingPrintRequest;
begin
 Root:=TempRoot; J:=nil;
 try
  J:=TPrintRequestJournalFile.Create(Root,'DB|VERSION');
  P:=MakePending('DB|VERSION'); J.Remember(P);
  Path:=JournalPath(Root,'DB|VERSION');
  Text:=StringReplace(TFile.ReadAllText(Path,TEncoding.UTF8),'"version":1','"version":2',[]);
  TFile.WriteAllText(Path,Text,TEncoding.UTF8);
  Assert.AreEqual(Ord(poRecoveryRequired),Ord(CatchOutcome(procedure begin J.TryLoad(Loaded); end)));
  J.Free; J:=TPrintRequestJournalFile.Create(Root,'DB|UUID');
  P:=MakePending('DB|UUID'); J.Remember(P);
  Path:=JournalPath(Root,'DB|UUID');
  Text:=StringReplace(TFile.ReadAllText(Path,TEncoding.UTF8),GUIDToString(P.Command.UUID),'not-a-guid',[]);
  TFile.WriteAllText(Path,Text,TEncoding.UTF8);
  Assert.AreEqual(Ord(poRecoveryRequired),Ord(CatchOutcome(procedure begin J.TryLoad(Loaded); end)));
 finally J.Free; RemoveRoot(Root); end;
end;
procedure TPrintRequestHardeningTests.JournalFingerprintMismatchPreserved;
var Root,Path,Text:string; J:TPrintRequestJournalFile; P,Loaded:TPendingPrintRequest;
begin
 Root:=TempRoot; J:=nil;
 try
  Path:=JournalPath(Root,'DB|TEST_OPERATOR');
  J:=TPrintRequestJournalFile.Create(Root,'DB|TEST_OPERATOR');
  P:=MakePending('DB|TEST_OPERATOR'); J.Remember(P);
  Text:=StringReplace(TFile.ReadAllText(Path,TEncoding.UTF8),P.Command.Fingerprint,
   StringOfChar('0',64),[]);
  TFile.WriteAllText(Path,Text,TEncoding.UTF8);
  Assert.AreEqual(Ord(poFingerprintConflict),Ord(CatchOutcome(procedure begin J.TryLoad(Loaded); end)));
  Assert.IsTrue(TFile.Exists(Path));
 finally J.Free; RemoveRoot(Root); end;
end;
procedure TPrintRequestHardeningTests.JournalScopesIsolated;
var Root,PathA,PathB:string; A,B:TPrintRequestJournalFile; PA,PB,LA,LB:TPendingPrintRequest;
begin
 Root:=TempRoot; A:=nil; B:=nil;
 try
  PathA:=JournalPath(Root,'DB|A'); PathB:=JournalPath(Root,'DB|B');
  A:=TPrintRequestJournalFile.Create(Root,'DB|A');
  B:=TPrintRequestJournalFile.Create(Root,'DB|B');
  PA:=MakePending('DB|A'); PB:=MakePending('DB|B');
  A.Remember(PA); B.Remember(PB);
  Assert.IsTrue(TFile.Exists(PathA)); Assert.IsTrue(TFile.Exists(PathB));
  Assert.IsTrue(A.TryLoad(LA)); Assert.IsTrue(B.TryLoad(LB));
  Assert.IsTrue(IsEqualGUID(PA.Command.UUID,LA.Command.UUID));
  Assert.IsTrue(IsEqualGUID(PB.Command.UUID,LB.Command.UUID));
  A.Clear(PA.Command.UUID);
  Assert.IsFalse(A.TryLoad(LA)); Assert.IsTrue(B.TryLoad(LB));
 finally B.Free; A.Free; RemoveRoot(Root); end;
end;
procedure TPrintRequestHardeningTests.JournalMissingDirectoryAndScopeRejected;
var Root,Missing:string; J:TPrintRequestJournalFile;
begin
 Root:=TempRoot; J:=nil; Missing:=TPath.Combine(Root,'missing');
 try
  Assert.AreEqual(Ord(poRecoveryRequired),Ord(CatchOutcome(procedure begin
   J:=TPrintRequestJournalFile.Create(Missing,'DB|TEST');
  end)));
  J.Free; J:=nil;
  Assert.AreEqual(Ord(poRecoveryRequired),Ord(CatchOutcome(procedure begin
   J:=TPrintRequestJournalFile.Create(Root,'');
  end)));
  J.Free;
 finally J.Free; RemoveRoot(Root); end;
end;
procedure TPrintRequestHardeningTests.JournalRememberRejectsDowngrade;
var Root:string; J:TPrintRequestJournalFile; P,Downgraded,Loaded:TPendingPrintRequest;
begin
 Root:=TempRoot; J:=nil;
 try
  J:=TPrintRequestJournalFile.Create(Root,'DB|TEST_OPERATOR');
  P:=MakePending('DB|TEST_OPERATOR',True); J.Remember(P);
  Downgraded:=P; Downgraded.Submitting:=False;
  Assert.AreEqual(Ord(poRecoveryRequired),Ord(CatchOutcome(procedure begin J.Remember(Downgraded); end)));
  Assert.IsTrue(J.TryLoad(Loaded)); Assert.IsTrue(Loaded.Submitting);
 finally J.Free; RemoveRoot(Root); end;
end;
procedure TPrintRequestHardeningTests.JournalClearWrongUuidPreserved;
var Root:string; J:TPrintRequestJournalFile; P,Loaded:TPendingPrintRequest; Other:TGUID;
begin
 Root:=TempRoot; J:=nil;
 try
  J:=TPrintRequestJournalFile.Create(Root,'DB|TEST_OPERATOR');
  P:=MakePending('DB|TEST_OPERATOR'); J.Remember(P);
  CreateGUID(Other);
  Assert.AreEqual(Ord(poRecoveryRequired),Ord(CatchOutcome(procedure begin J.Clear(Other); end)));
  Assert.IsTrue(J.TryLoad(Loaded));
 finally J.Free; RemoveRoot(Root); end;
end;
end.

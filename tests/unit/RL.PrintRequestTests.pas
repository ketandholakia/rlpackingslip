unit RL.PrintRequestTests;
interface
uses System.SysUtils, DUnitX.TestFramework, RL.PrintRequestTypes,
 RL.IssuedLabelCatalog, RL.PrintQueue, RL.DispatchWorkflow, RL.PrintRequests;
type
 TPrintRequestMock=class(TInterfacedObject,IIssuedLabelCatalog,IPrintRequestRepository,IPrintRequestJournal)
 public
  Catalog:TArray<TIssuedLabelRow>; Binding:TPrintBinding; Pending:TPendingPrintRequest;
  HasPending,Supervisor,Unavailable,FailEnqueue,PersistOnError,HasReceipt,FailLookup:Boolean;
  EnqueueFailure:TPrintOutcome; Receipt:TPrintReceipt;
  Enqueues,Decisions,ProofFault:Integer; Bytes:TBytes; TemplateJSON,StockJSON:string;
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
  procedure SeedReceipt;
 end;
 [TestFixture] TPrintRequestTests=class
 private
  B:TPrintRequestMock; Service:TPrintRequestService;
  Spec:TPrintSelectionSpec; Priors:TArray<TPrintSelection>; Reason:string; Last:TPrintResult;
  procedure Expect(Outcome:TPrintOutcome);
  procedure OneBox;
  procedure ExpandCatalog(Count:Integer);
 public
  [Setup] procedure Setup;
  [TearDown] procedure TearDown;
  [Test] procedure CompleteDispatch;
  [Test] procedure SelectedItems;
  [Test] procedure SingleProduct;
  [Test] procedure SingleBox;
  [Test] procedure MultipleBoxes;
  [Test] procedure ValidRange;
  [Test] procedure ReversedRange;
  [Test] procedure EmptySelection;
  [Test] procedure DuplicateSelection;
  [Test] procedure SameBoxNumberDifferentItems;
  [Test] procedure ForeignDispatchBox;
  [Test] procedure MissingBoxIdentity;
  [Test] procedure RangeGap;
  [Test] procedure OverlappingModes;
  [Test] procedure DefaultCopies;
  [Test] procedure ConfirmedAdditionalCopies;
  [Test] procedure MissingCopyConfirmation;
  [Test] procedure ZeroCopies;
  [Test] procedure NegativeCopies;
  [Test] procedure MaximumCopies;
  [Test] procedure ExcessiveCopies;
  [Test] procedure ExpandedAtLimit;
  [Test] procedure ExpandedOverLimit;
  [Test] procedure IntegerOverflowInput;
  [Test] procedure ValidIssuedProof;
  [Test] procedure MissingProof;
  [Test] procedure CorruptedBitmap;
  [Test] procedure BadProofChecksum;
  [Test] procedure IncompatibleStock;
  [Test] procedure UnqualifiedRenderer;
  [Test] procedure UnqualifiedPrinter;
  [Test] procedure CancelledDispatch;
  [Test] procedure ClosedDispatch;
  [Test] procedure IdenticalUUIDFingerprint;
  [Test] procedure UUIDFingerprintMismatch;
  [Test] procedure NumericLabelOrdering;
  [Test] procedure RegionalInvariantUTF8;
  [Test] procedure DuplicateOriginalUUIDs;
  [Test] procedure UnavailableBeforeEnqueue;
  [Test] procedure ConnectionLostDuringCommit;
  [Test] procedure ExistingReceiptReconciled;
  [Test] procedure LookupUnavailable;
  [Test] procedure LookupAbsentOrInvisible;
  [Test] procedure UnauthorizedReprint;
  [Test] procedure AuthorizedReplacement;
  [Test] procedure MissingReplacementReason;
  [Test] procedure QueueHeld;
  [Test] procedure SupervisorReconciliation;
  [Test] procedure RoleSubstitution;
  [Test] procedure UnavailableDatabaseIsNamedInMessage;
 end;
implementation
uses RL.PrintSelection, RL.PrintRequestFingerprint, RL.PrintProofValidation,
 RL.FixedSlipModel, RL.SlipPreviewData, RL.SlipGeometry, RL.SlipBitmap;
function TPrintRequestMock.ReadCatalog(const Dispatch:TGUID):TArray<TIssuedLabelRow>;
begin if Unavailable then raise EPrintRequest.Create(poDatabaseUnavailable); Result:=Copy(Catalog); end;
function TPrintRequestMock.ReadProof(const Dispatch:TGUID; const Row:TIssuedLabelRow):TIssuedSlipSnapshot;
begin
 Result:=Default(TIssuedSlipSnapshot); Result.LabelID:=Row.LabelID; Result.TemplateVersionID:=1;
 Result.ProfileID:=1; Result.ProfileRevision:=1; Result.TemplateJSON:=TemplateJSON; Result.StockJSON:=StockJSON;
 Result.FieldsJSON:='{"schemaVersion":1,"labelId":'+IntToStr(Row.LabelID)+',"templateVersionId":1,"templateHash":"'+
 SHA256UTF8(TemplateJSON)+'","companyName":"RADHE LABELS","location":"Sample location",'+
 '"customerName":"Frozen customer","deliveryAddress":"Frozen address","labelName":"Frozen label",'+
 '"quantity":6000,"packingText":"4 ROLL X 1500","boxNo":'+IntToStr(Row.BoxNumber)+',"boxTotal":'+IntToStr(Row.BoxTotal)+
 ',"poNo":"000001","poDate":"2026-10-27","dispatchDate":"2026-11-05"}';
 Result.FieldsSHA256:=SHA256UTF8(Result.FieldsJSON); Result.ProofBytes:=Copy(Bytes); Result.ProofSHA256:=SHA256Bytes(Bytes);
 case ProofFault of
  1:Result.ProofBytes:=nil;
  2:Result.ProofBytes[0]:=0;
  3:Result.ProofSHA256:=StringOfChar('0',64);
  4:Result.StockJSON:=StringReplace(StockJSON,'"revision":1','"revision":2',[]);
  5:Result.StockJSON:=StringReplace(StockJSON,'"qualified":true','"qualified":false',[]);
 end;
end;
function TPrintRequestMock.ReadBinding(const Dispatch:TGUID; const Value:string):TPrintBinding;
begin Result:=Binding; end;
function TPrintRequestMock.Scope:string; begin Result:='DISPOSABLE-ID|TEST_OPERATOR'; end;
function TPrintRequestMock.IsSupervisor:Boolean; begin Result:=Supervisor; end;
function TPrintRequestMock.Lookup(const UUID:TGUID):TPrintReceipt;
begin if FailLookup then raise EPrintRequest.Create(poDatabaseUnavailable);
 Result:=Default(TPrintReceipt); if HasReceipt then Result:=Receipt; end;
procedure TPrintRequestMock.SeedReceipt;
begin Receipt.JobID:=90; Receipt.Fingerprint:=Pending.Command.Fingerprint;
 Receipt.Epoch:=Pending.Command.Epoch; Receipt.IsRequester:=True; Receipt.State:='PREPARED'; HasReceipt:=True; end;
function TPrintRequestMock.Enqueue(const Command:TPrintCommand):TPrintReceipt;
begin Inc(Enqueues); if PersistOnError or not FailEnqueue then SeedReceipt;
 if FailEnqueue then raise EPrintRequest.Create(EnqueueFailure); Result:=Receipt; end;
function TPrintRequestMock.Status(JobID,AfterAttempt:Int64):TArray<TPrintCopyStatus>;
begin Result:=nil; end;
procedure TPrintRequestMock.Cancel(JobID:Int64; const Reason:string);
begin PrintRequire(Supervisor,poPermissionDenied); Inc(Decisions); end;
procedure TPrintRequestMock.Reconcile(AttemptID:Int64; const Decision,Reason:string);
begin PrintRequire(Supervisor,poPermissionDenied); Inc(Decisions); end;
procedure TPrintRequestMock.RecordObservation(AttemptID:Int64; const EventCode,Reason:string);
begin
end;
function TPrintRequestMock.AcquireOperation:IInterface;
begin Result:=TInterfacedObject.Create; end;
function TPrintRequestMock.TryLoad(out Value:TPendingPrintRequest):Boolean;
begin Result:=HasPending; Value:=Pending; Value.Command:=ClonePrintCommand(Pending.Command); end;
procedure TPrintRequestMock.Remember(const Value:TPendingPrintRequest);
begin Pending:=Value; Pending.Command:=ClonePrintCommand(Value.Command); HasPending:=True; end;
procedure TPrintRequestMock.Clear(const UUID:TGUID);
begin Assert.IsTrue(IsEqualGUID(UUID,Pending.Command.UUID)); HasPending:=False; end;
procedure TPrintRequestMock.ClearWithEvidence(const UUID:TGUID; const Fingerprint,Action,Evidence:string);
begin Assert.IsTrue(Fingerprint=Pending.Command.Fingerprint); Clear(UUID); end;
procedure TPrintRequestTests.ExpandCatalog(Count:Integer);
var I:Integer; Base:TIssuedLabelRow;
begin
 Base:=B.Catalog[0]; SetLength(B.Catalog,Count);
 for I:=0 to Count-1 do begin B.Catalog[I]:=Base; B.Catalog[I].BoxID:=40+I;
  B.Catalog[I].LabelID:=800+I; B.Catalog[I].BoxNumber:=I+1; B.Catalog[I].BoxTotal:=Count; end;
end;
procedure TPrintRequestTests.Setup;
var I:Integer; Data:TSlipPreviewData; G:TSlipGeometry; Pixels:TBytes;
begin
 B:=TPrintRequestMock.Create; Data:=SyntheticPreviewData; B.TemplateJSON:=Data.TemplateJSON;
 B.StockJSON:=StringReplace(Data.StockJSON,'"qualified":false','"qualified":true',[]);
 G:=MakeSlipGeometry(ReadSlipTemplate(B.TemplateJSON),ReadSlipStock(B.StockJSON));
 SetLength(Pixels,G.LogicalWidthDots*G.LogicalHeightDots*4); FillChar(Pixels[0],Length(Pixels),$FF);
 B.Bytes:=EncodeMonochromeProof(G,@Pixels[0],Length(Pixels)); B.Binding.Approved:=True;
 B.Binding.BitmapSize:=Length(B.Bytes); for I:=0 to 61 do B.Binding.BitmapHeader:=B.Binding.BitmapHeader+IntToHex(B.Bytes[I],2);
 SetLength(B.Catalog,3);
 for I:=0 to 2 do begin
  B.Catalog[I].DispatchUUID:=StringToGUID('{12345678-1234-4234-8234-123456789012}');
  B.Catalog[I].DispatchID:=10; B.Catalog[I].ItemID:=20; B.Catalog[I].ProductID:=30;
  B.Catalog[I].BoxID:=40+I; B.Catalog[I].LabelID:=800+I; B.Catalog[I].IssueID:=60;
  B.Catalog[I].TemplateVersionID:=1; B.Catalog[I].ProfileID:=1; B.Catalog[I].Revision:=1;
  B.Catalog[I].ProfileRevision:=1; B.Catalog[I].LineNumber:=1; B.Catalog[I].BoxNumber:=I+1;
  B.Catalog[I].BoxTotal:=2; B.Catalog[I].DispatchNumber:='D1'; B.Catalog[I].State:='ISSUED'; B.Catalog[I].PrintEligible:=True;
 end;
 B.Catalog[2].ItemID:=21; B.Catalog[2].LineNumber:=2; B.Catalog[2].BoxNumber:=1; B.Catalog[2].BoxTotal:=1;
 Spec:=DefaultPrintSelection; Priors:=nil; Reason:='';
 Service:=TPrintRequestService.Create(B,B,B,TStoredPrintProofValidator.Create,'00000000-0000-4000-8000-000000000001');
end;
procedure TPrintRequestTests.TearDown; begin Service.Free; end;
procedure TPrintRequestTests.OneBox;
begin Spec.Mode:=psBoxes; SetLength(Spec.Boxes,1); Spec.Boxes[0].ItemID:=20; Spec.Boxes[0].BoxID:=40; end;
procedure TPrintRequestTests.Expect(Outcome:TPrintOutcome);
begin
 Last:=Service.Prepare(B.Catalog[0].DispatchUUID,Spec,StringOfChar('a',64),Priors,Reason);
 Assert.AreEqual(Ord(Outcome),Ord(Last.Outcome)); if Outcome<>poSuccess then Assert.IsFalse(B.HasPending);
end;
procedure TPrintRequestTests.CompleteDispatch;
begin
 Expect(poSuccess); Assert.AreEqual(3,Integer(Length(B.Pending.Command.Rows)));
end;
procedure TPrintRequestTests.SelectedItems;
begin
 Spec.Mode:=psItems; Spec.IDs:=[Int64(20)]; Expect(poSuccess); Assert.AreEqual(2,Integer(Length(B.Pending.Command.Rows)));
end;
procedure TPrintRequestTests.SingleProduct;
begin
 Spec.Mode:=psProducts; Spec.IDs:=[Int64(30)]; Expect(poSuccess); Assert.AreEqual(3,Integer(Length(B.Pending.Command.Rows)));
end;
procedure TPrintRequestTests.SingleBox;
begin
 OneBox; Expect(poSuccess); Assert.AreEqual(Int64(800),B.Pending.Command.Rows[0].LabelID);
end;
procedure TPrintRequestTests.MultipleBoxes;
begin
 Spec.Mode:=psBoxes; SetLength(Spec.Boxes,2); Spec.Boxes[0].ItemID:=20; Spec.Boxes[0].BoxID:=40; Spec.Boxes[1].ItemID:=21; Spec.Boxes[1].BoxID:=42; Expect(poSuccess); Assert.AreEqual(2,Integer(Length(B.Pending.Command.Rows)));
end;
procedure TPrintRequestTests.ValidRange;
begin
 Spec.Mode:=psRange; Spec.RangeItem:=20; Spec.FirstBox:=1; Spec.LastBox:=2; Expect(poSuccess); Assert.AreEqual(2,Integer(Length(B.Pending.Command.Rows)));
end;
procedure TPrintRequestTests.ReversedRange;
begin
 Spec.Mode:=psRange; Spec.RangeItem:=20; Spec.FirstBox:=2; Spec.LastBox:=1; Expect(poInvalidRange);
end;
procedure TPrintRequestTests.EmptySelection;
begin
 Spec.Mode:=psItems; Spec.IDs:=nil; Expect(poEmptySelection);
end;
procedure TPrintRequestTests.DuplicateSelection;
begin
 Spec.Mode:=psItems; Spec.IDs:=[Int64(20),Int64(20)]; Expect(poValidationFailed);
end;
procedure TPrintRequestTests.SameBoxNumberDifferentItems;
begin
 Expect(poSuccess); Assert.AreEqual(1,B.Catalog[0].BoxNumber); Assert.AreEqual(1,B.Catalog[2].BoxNumber); Assert.AreNotEqual(B.Pending.Command.Rows[0].LabelID,B.Pending.Command.Rows[2].LabelID);
end;
procedure TPrintRequestTests.ForeignDispatchBox;
begin
 OneBox; Spec.Boxes[0].ItemID:=999; Expect(poValidationFailed);
end;
procedure TPrintRequestTests.MissingBoxIdentity;
begin
 OneBox; Spec.Boxes[0].BoxID:=0; Expect(poValidationFailed);
end;
procedure TPrintRequestTests.RangeGap;
begin
 Spec.Mode:=psRange; Spec.RangeItem:=20; Spec.FirstBox:=1; Spec.LastBox:=3; Expect(poInvalidRange);
end;
procedure TPrintRequestTests.OverlappingModes;
begin
 OneBox; SetLength(Spec.Boxes,2); Spec.Boxes[1]:=Spec.Boxes[0]; Expect(poValidationFailed);
end;
procedure TPrintRequestTests.DefaultCopies;
begin
 Expect(poSuccess); Assert.AreEqual(1,B.Pending.Command.Rows[0].Copies);
end;
procedure TPrintRequestTests.ConfirmedAdditionalCopies;
begin
 Spec.Copies:=2; Spec.Confirmed:=True; Expect(poSuccess); Assert.AreEqual(6,Last.Summary.TotalLabels); Assert.AreEqual(2,B.Catalog[0].BoxTotal);
end;
procedure TPrintRequestTests.MissingCopyConfirmation;
begin
 Spec.Copies:=2; Expect(poInvalidCopyCount);
end;
procedure TPrintRequestTests.ZeroCopies;
begin
 Spec.Copies:=0; Expect(poInvalidCopyCount);
end;
procedure TPrintRequestTests.NegativeCopies;
begin
 Spec.Copies:=-1; Expect(poInvalidCopyCount);
end;
procedure TPrintRequestTests.MaximumCopies;
begin
 Spec.Copies:=100; Spec.Confirmed:=True; Expect(poSuccess); Assert.AreEqual(300,Last.Summary.TotalLabels);
end;
procedure TPrintRequestTests.ExcessiveCopies;
begin
 Spec.Copies:=101; Spec.Confirmed:=True; Expect(poInvalidCopyCount);
end;
procedure TPrintRequestTests.ExpandedAtLimit;
begin
 ExpandCatalog(100); Spec.Copies:=100; Spec.Confirmed:=True; Assert.AreEqual(100,Integer(Length(ResolvePrintSelection(B.Catalog,Spec))));
end;
procedure TPrintRequestTests.ExpandedOverLimit;
begin
 ExpandCatalog(101); Spec.Copies:=100; Spec.Confirmed:=True; Assert.WillRaise(procedure begin ResolvePrintSelection(B.Catalog,Spec); end,EPrintRequest); Assert.IsFalse(B.HasPending);
end;
procedure TPrintRequestTests.IntegerOverflowInput;
begin
 Spec.Copies:=High(Int64); Spec.Confirmed:=True; Expect(poInvalidCopyCount);
end;
procedure TPrintRequestTests.ValidIssuedProof;
begin
 OneBox; Expect(poSuccess); Assert.AreEqual('Frozen customer',Last.Summary.CustomerName); Assert.AreEqual('Frozen label',Last.Summary.Labels[0].ProductName);
end;
procedure TPrintRequestTests.MissingProof;
begin
 B.ProofFault:=1; Expect(poMissingImmutableProof);
end;
procedure TPrintRequestTests.CorruptedBitmap;
begin
 B.ProofFault:=2; Expect(poInvalidBitmap);
end;
procedure TPrintRequestTests.BadProofChecksum;
begin
 B.ProofFault:=3; Expect(poInvalidBitmap);
end;
procedure TPrintRequestTests.IncompatibleStock;
begin
 B.ProofFault:=4; Expect(poIncompatibleStock);
end;
procedure TPrintRequestTests.UnqualifiedRenderer;
begin
 B.Binding.Approved:=False; Expect(poUnqualifiedPrinterProfile);
end;
procedure TPrintRequestTests.UnqualifiedPrinter;
begin
 B.ProofFault:=5; Expect(poUnqualifiedPrinterProfile);
end;
procedure TPrintRequestTests.CancelledDispatch;
begin
 B.Catalog[0].State:='CANCELLED'; B.Catalog[1].State:='CANCELLED'; B.Catalog[2].State:='CANCELLED'; B.Catalog[0].PrintEligible:=False; B.Catalog[1].PrintEligible:=False; B.Catalog[2].PrintEligible:=False; Expect(poDispatchCancelled);
end;
procedure TPrintRequestTests.ClosedDispatch;
begin
 B.Catalog[0].State:='CLOSED'; B.Catalog[1].State:='CLOSED'; B.Catalog[2].State:='CLOSED'; B.Catalog[0].PrintEligible:=False; B.Catalog[1].PrintEligible:=False; B.Catalog[2].PrintEligible:=False; Expect(poValidationFailed);
end;
procedure TPrintRequestTests.IdenticalUUIDFingerprint;
begin
 Expect(poSuccess); B.SeedReceipt; Last:=Service.SubmitPending; Assert.AreEqual(Ord(poIdempotentReplay),Ord(Last.Outcome)); Assert.AreEqual(0,B.Enqueues);
end;
procedure TPrintRequestTests.UUIDFingerprintMismatch;
begin
 Expect(poSuccess); B.SeedReceipt; B.Receipt.Fingerprint:=StringOfChar('0',64); Last:=Service.SubmitPending; Assert.AreEqual(Ord(poFingerprintConflict),Ord(Last.Outcome)); Assert.IsTrue(B.HasPending);
end;
procedure TPrintRequestTests.NumericLabelOrdering;
var C:TPrintCommand; H:string;
begin
 Expect(poSuccess); C:=ClonePrintCommand(B.Pending.Command); SetLength(C.Rows,2); C.Rows[0]:=TPrintSelection.Original(10); C.Rows[1]:=TPrintSelection.Original(2); H:=PrintRequestFingerprint(C); C.Rows[0]:=TPrintSelection.Original(2); C.Rows[1]:=TPrintSelection.Original(10); Assert.AreEqual(H,PrintRequestFingerprint(C));
end;
procedure TPrintRequestTests.RegionalInvariantUTF8;
var C:TPrintCommand; H:string; Saved:TFormatSettings;
begin
 Expect(poSuccess); C:=ClonePrintCommand(B.Pending.Command); C.Reason:='  '+#$00E9+'|copy  '; H:=PrintRequestFingerprint(C); Assert.AreEqual('aff14a2894528c56e60bd12a3355ca063f1d66805c0a17a80925a396d46b15fb',H); Saved:=FormatSettings; try FormatSettings.DecimalSeparator:=','; FormatSettings.ThousandSeparator:='.'; Assert.AreEqual(H,PrintRequestFingerprint(C)); C.Reason:=#$00E9+'|copy'; Assert.AreEqual(H,PrintRequestFingerprint(C)); finally FormatSettings:=Saved; end;
end;
procedure TPrintRequestTests.DuplicateOriginalUUIDs;
begin
 B.Catalog[0].HasPrintHistory:=True; Expect(poDuplicateOriginal); Assert.AreEqual(0,B.Enqueues);
end;
procedure TPrintRequestTests.UnavailableBeforeEnqueue;
begin
 B.Unavailable:=True; Expect(poDatabaseUnavailable); Assert.AreEqual(0,B.Enqueues);
end;
procedure TPrintRequestTests.ConnectionLostDuringCommit;
var U:TGUID;
begin
 Expect(poSuccess); U:=B.Pending.Command.UUID; B.FailEnqueue:=True; B.EnqueueFailure:=poCommitOutcomeUnknown; Last:=Service.SubmitPending; Assert.AreEqual(Ord(poRecoveryRequired),Ord(Last.Outcome)); Assert.IsTrue(IsEqualGUID(U,B.Pending.Command.UUID)); Assert.AreEqual(1,B.Enqueues);
end;
procedure TPrintRequestTests.ExistingReceiptReconciled;
begin
 Expect(poSuccess); B.FailEnqueue:=True; B.EnqueueFailure:=poCommitOutcomeUnknown; B.PersistOnError:=True; Last:=Service.SubmitPending; Assert.AreEqual(Ord(poIdempotentReplay),Ord(Last.Outcome)); Assert.IsFalse(B.HasPending);
end;
procedure TPrintRequestTests.LookupUnavailable;
begin
 Expect(poSuccess); B.Pending.Submitting:=True; B.FailLookup:=True; Last:=Service.RecoverPending;
 Assert.AreEqual(Ord(poDatabaseUnavailable),Ord(Last.Outcome));
 Assert.AreEqual(Ord(proDatabaseUnavailable),Ord(Last.Recovery));
 Assert.AreEqual(0,B.Enqueues);
end;
procedure TPrintRequestTests.LookupAbsentOrInvisible;
begin
 Expect(poSuccess); B.Pending.Submitting:=True; Last:=Service.SubmitPending; Assert.AreEqual(Ord(poRecoveryRequired),Ord(Last.Outcome)); Last:=Service.SubmitPending; Assert.AreEqual(Ord(poRecoveryRequired),Ord(Last.Outcome)); Assert.AreEqual(0,B.Enqueues);
end;
procedure TPrintRequestTests.UnauthorizedReprint;
begin
 OneBox; SetLength(Priors,1); Priors[0]:=TPrintSelection.Original(800); Priors[0].PriorID:=90; Spec.Confirmed:=True; Reason:='Damaged'; Expect(poSupervisorApprovalRequired);
end;
procedure TPrintRequestTests.AuthorizedReplacement;
begin
 OneBox; B.Supervisor:=True; SetLength(Priors,1); Priors[0]:=TPrintSelection.Original(800); Priors[0].PriorID:=90; Spec.Confirmed:=True; Reason:='Damaged'; Expect(poSuccess); Assert.AreEqual('REPRINT',B.Pending.Command.Purpose); Assert.AreEqual(Int64(90),B.Pending.Command.Rows[0].PriorID);
end;
procedure TPrintRequestTests.MissingReplacementReason;
begin
 OneBox; B.Supervisor:=True; SetLength(Priors,1); Priors[0]:=TPrintSelection.Original(800); Priors[0].PriorID:=90; Spec.Confirmed:=True; Reason:=' '; Expect(poValidationFailed);
end;
procedure TPrintRequestTests.QueueHeld;
begin
 B.Binding.OnHold:=True; Expect(poQueueHeld); Assert.AreEqual(0,B.Enqueues);
end;
procedure TPrintRequestTests.SupervisorReconciliation;
begin
 B.Supervisor:=True; Assert.AreEqual(Ord(poSuccess),Ord(Service.Reconcile(90,'REPLACE','Observed damage'))); Assert.AreEqual(1,B.Decisions); Assert.AreEqual(0,B.Enqueues);
end;
procedure TPrintRequestTests.UnavailableDatabaseIsNamedInMessage;
var E:EPrintRequest;
begin
 E:=EPrintRequest.Create(poDatabaseUnavailable);
 try Assert.Contains(E.Message,'database is unavailable'); finally E.Free; end;
 E:=EPrintRequest.Create(poQueueHeld);
 try Assert.AreEqual('The print request could not be completed.',E.Message); finally E.Free; end;
end;
procedure TPrintRequestTests.RoleSubstitution;
begin
 Expect(poSuccess); B.SeedReceipt; B.Receipt.IsRequester:=False; Last:=Service.SubmitPending; Assert.AreEqual(Ord(poPermissionDenied),Ord(Last.Outcome)); Assert.AreEqual(0,B.Enqueues);
end;
end.

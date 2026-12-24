unit RL.FireDACPrintRequests;
interface
uses RL.DatabaseConnections, RL.PrintRequestTypes, RL.IssuedLabelCatalog;
procedure CreateFireDACPrintRequestRepositories(const Profile:TDatabaseProfile;
 const Credentials:IDatabaseCredentialProvider; out Catalog:IIssuedLabelCatalog;
 out Requests:IPrintRequestRepository; const Diagnostics:IPrintRequestDiagnostics = nil);
implementation
uses System.SysUtils, System.Classes, System.Generics.Collections, Data.DB,
 FireDAC.Comp.Client, FireDAC.Stan.Option, FireDAC.Stan.Param, FireDAC.Stan.Error,
 RL.FireDACConnector, RL.FireDACDispatchDrafts, RL.DispatchWorkflow,
 RL.MigrationManifest, RL.PrintQueue, RL.PrintRequestFingerprint;
type
 IRequestTransaction=interface
  ['{0F2BDB32-5A79-4B33-B80D-0A0DC1F243FE}']
  procedure Run(const Work:TProc<TFDConnection>; WriteOperation:Boolean);
 end;
 TRequestSession=class(TFireDACSession,IRequestTransaction)
 public procedure Run(const Work:TProc<TFDConnection>; WriteOperation:Boolean); end;
 TRequestConnector=class(TFireDACConnector)
 public function Open(const Profile:TDatabaseProfile; const Credential:TDatabaseCredential):IDatabaseConnection; override; end;
 TRequestRepository=class(TInterfacedObject,IPrintRequestRepository,IIssuedLabelCatalog)
 private
  FConnections:IDatabaseConnectionFactory; FProofReader:IIssuedSlipReader;
  FProfile:TDatabaseProfile; FDiagnostics:IPrintRequestDiagnostics;
  procedure Run(const Work:TProc<TFDConnection>; WriteOperation:Boolean=False);
 public
  constructor Create(const Connections:IDatabaseConnectionFactory; const ProofReader:IIssuedSlipReader; const Profile:TDatabaseProfile; const Diagnostics:IPrintRequestDiagnostics);
  function Scope:string;
  function IsSupervisor:Boolean;
  function ReadCatalog(const Dispatch:TGUID):TArray<TIssuedLabelRow>;
  function ReadProof(const Dispatch:TGUID; const Row:TIssuedLabelRow):TIssuedSlipSnapshot;
  function ReadBinding(const Dispatch:TGUID; const Binding:string):TPrintBinding;
  function Lookup(const UUID:TGUID):TPrintReceipt;
  function Enqueue(const Command:TPrintCommand):TPrintReceipt;
  function Status(JobID,AfterAttempt:Int64):TArray<TPrintCopyStatus>;
  procedure Cancel(JobID:Int64; const Reason:string);
  procedure Reconcile(AttemptID:Int64; const Decision,Reason:string);
  procedure RecordObservation(AttemptID:Int64; const EventCode,Reason:string);
 end;
function UUIDText(const UUID:TGUID):string;
begin Result:=UpperCase(Copy(GUIDToString(UUID),2,36)); end;
function Query(DB:TFDConnection; const SQL:string):TFDQuery;
begin Result:=TFDQuery.Create(nil); try Result.Connection:=DB; Result.SQL.Text:=SQL;
 except Result.Free; raise; end; end;
function PrepareStoredProc(DB:TFDConnection; const Name:string):TFDStoredProc;
begin Result:=TFDStoredProc.Create(nil);
 try Result.Connection:=DB; Result.FetchOptions.Items:=Result.FetchOptions.Items+[fiMeta];
  Result.StoredProcName:=Name; Result.Prepare;
 except Result.Free; raise; end;
end;
procedure TRequestSession.Run(const Work:TProc<TFDConnection>; WriteOperation:Boolean);
begin
 PrintRequire(not FConnection.InTransaction,poTransactionConflict);
 // Firebird 5 invoker actor helpers use SELECT WITH LOCK, which Firebird
 // rejects in a read-only transaction. Read paths remain rollback-only.
 FConnection.TxOptions.ReadOnly := False;
 FConnection.TxOptions.AutoCommit:=False; FConnection.TxOptions.AutoStart:=False;
 FConnection.TxOptions.AutoStop:=False; FConnection.TxOptions.EnableNested:=False;
 FConnection.TxOptions.Isolation:=xiReadCommitted; FConnection.StartTransaction;
 try Work(FConnection);
 except
  // Preserve the original failure even if the broken transport cannot roll back.
  try if FConnection.InTransaction then FConnection.Rollback; except end;
  raise;
 end;
 if WriteOperation then begin
  try CommitAndVerify(FConnection); except raise EPrintRequest.Create(poCommitOutcomeUnknown); end;
 end else FConnection.Rollback;
end;
function TRequestConnector.Open(const Profile:TDatabaseProfile; const Credential:TDatabaseCredential):IDatabaseConnection;
var DB:TFDConnection;
begin
 PrintRequire((Profile.RoleName='RL_OPERATOR') or (Profile.RoleName='RL_SUPERVISOR'),poPermissionDenied);
 DB:=OpenVerifiedTransport(Profile,Credential,False);
 try Result:=TRequestSession.Create(DB,Self); except DB.Free; raise; end;
end;
procedure CreateFireDACPrintRequestRepositories(const Profile:TDatabaseProfile;
 const Credentials:IDatabaseCredentialProvider; out Catalog:IIssuedLabelCatalog; out Requests:IPrintRequestRepository; const Diagnostics:IPrintRequestDiagnostics);
var Connections:IDatabaseConnectionFactory; Connector:IDatabaseConnector; Repo:TRequestRepository;
 Canonical:string;
begin
 ValidateDatabaseProfile(Profile);
 PrintRequire((Profile.RoleName='RL_OPERATOR') or (Profile.RoleName='RL_SUPERVISOR'),poPermissionDenied);
 Canonical:='';
 try Canonical:=UpperCase(Copy(GUIDToString(StringToGUID('{'+Profile.RestoreEpoch+'}')),2,36));
 except on E:Exception do PrintRequire(False,poValidationFailed); end;
 PrintRequire(Canonical=Profile.RestoreEpoch,poValidationFailed);
 Connector:=TRequestConnector.Create(Profile.VendorLibraryPath);
 Connections:=TVerifiedDatabaseConnectionFactory.Create(Profile,CurrentMigrationManifest,Credentials,Connector);
 Repo:=TRequestRepository.Create(Connections,CreateFireDACIssuedSlipReader(Profile,Credentials),Profile,Diagnostics);
 Catalog:=Repo; Requests:=Repo;
end;
constructor TRequestRepository.Create(const Connections:IDatabaseConnectionFactory;
 const ProofReader:IIssuedSlipReader; const Profile:TDatabaseProfile; const Diagnostics:IPrintRequestDiagnostics);
begin inherited Create; FConnections:=Connections; FProofReader:=ProofReader; FProfile:=Profile; FDiagnostics:=Diagnostics; end;
procedure TRequestRepository.Run(const Work:TProc<TFDConnection>; WriteOperation:Boolean);
var Connection:IDatabaseConnection; Transaction:IRequestTransaction; I:Integer; Outcome:TPrintOutcome;
begin
 try
  Connection:=FConnections.OpenConnection;
  PrintRequire(Supports(Connection,IRequestTransaction,Transaction),poDatabaseUnavailable);
  Transaction.Run(Work,WriteOperation);
 except
  on E:EPrintRequest do raise;
  on E:EFDDBEngineException do begin
   if FDiagnostics<>nil then
    for I:=0 to E.ErrorCount-1 do
     try FDiagnostics.RecordFailure(poDatabaseUnavailable,'Firebird',IntToStr(E.Errors[I].ErrorCode)); except end;
   for I:=0 to E.ErrorCount-1 do begin
    Outcome:=MapPrintDatabaseErrorCode(E.Errors[I].ErrorCode);
    if Outcome<>poDatabaseUnavailable then raise EPrintRequest.Create(Outcome);
   end;
   raise EPrintRequest.Create(poDatabaseUnavailable);
  end;
  on E:Exception do raise EPrintRequest.Create(poDatabaseUnavailable);
 end;
end;
function TRequestRepository.Scope:string;
var Value:string;
begin
 Value:=''; Run(procedure(DB:TFDConnection) var Q:TFDQuery;
 begin Q:=Query(DB,'select current_user as PRINCIPAL from rdb$database');
  try Q.Open; Value:=FProfile.ExpectedDatabaseIdentity+'|'+Trim(Q.FieldByName('PRINCIPAL').AsString); finally Q.Free; end;
 end); Result:=Value;
end;
function TRequestRepository.IsSupervisor:Boolean;
begin Result:=FProfile.RoleName='RL_SUPERVISOR'; end;
function TRequestRepository.ReadCatalog(const Dispatch:TGUID):TArray<TIssuedLabelRow>;
var Rows:TList<TIssuedLabelRow>;
begin
 Rows:=TList<TIssuedLabelRow>.Create;
 try
  Run(procedure(DB:TFDConnection)
   var Q:TFDQuery; R:TIssuedLabelRow; Line,Box,Count:Integer;
   begin
    Line:=0; Box:=0;
    Q:=Query(DB,'select * from RL_READ_ISSUED_CATALOG_V2(:P_UUID,:P_ITEM,:P_PRODUCT,:P_AFTER_LINE,:P_AFTER_BOX)');
    try
     repeat
      Q.Close; Q.ParamByName('P_UUID').AsString:=UUIDText(Dispatch);
      Q.ParamByName('P_ITEM').DataType:=ftLargeint; Q.ParamByName('P_ITEM').Clear; Q.ParamByName('P_ITEM').Bound:=True;
      Q.ParamByName('P_PRODUCT').DataType:=ftLargeint; Q.ParamByName('P_PRODUCT').Clear; Q.ParamByName('P_PRODUCT').Bound:=True;
      Q.ParamByName('P_AFTER_LINE').AsInteger:=Line; Q.ParamByName('P_AFTER_BOX').AsInteger:=Box;
      Q.Open; Count:=0;
      while not Q.Eof do begin
       PrintRequire(Rows.Count<10000,poValidationFailed); R:=Default(TIssuedLabelRow);
       R.DispatchUUID:=StringToGUID('{'+Trim(Q.FieldByName('DISPATCH_UUID').AsString)+'}');
       R.DispatchID:=Q.FieldByName('DISPATCH_ID').AsLargeInt; R.ItemID:=Q.FieldByName('ITEM_ID').AsLargeInt;
       R.ProductID:=Q.FieldByName('PRODUCT_ID').AsLargeInt; R.BoxID:=Q.FieldByName('BOX_ID').AsLargeInt;
       R.LabelID:=Q.FieldByName('LABEL_ID').AsLargeInt; R.IssueID:=Q.FieldByName('ISSUE_ID').AsLargeInt;
       R.TemplateVersionID:=Q.FieldByName('TEMPLATE_VERSION_ID').AsLargeInt;
       R.ProfileID:=Q.FieldByName('PROFILE_ID').AsLargeInt; R.Revision:=Q.FieldByName('DISPATCH_REVISION').AsInteger;
       R.ProfileRevision:=Q.FieldByName('PROFILE_REVISION').AsInteger;
       R.LineNumber:=Q.FieldByName('LINE_NO').AsInteger; R.BoxNumber:=Q.FieldByName('BOX_NO').AsInteger;
       R.BoxTotal:=Q.FieldByName('BOX_TOTAL').AsInteger;
       R.DispatchNumber:=Q.FieldByName('DISPATCH_NUMBER').AsWideString; R.State:=Trim(Q.FieldByName('DISPATCH_STATE').AsString);
       R.PrintEligible:=Q.FieldByName('PRINT_ELIGIBLE').AsInteger=1;
       R.HasPrintHistory:=Q.FieldByName('HAS_PRINT_HISTORY').AsInteger=1;
       if not Q.FieldByName('PRODUCT_CODE_SNAPSHOT').IsNull then
        R.ProductCodeSnapshot:=Q.FieldByName('PRODUCT_CODE_SNAPSHOT').AsWideString;
       if not Q.FieldByName('LABEL_NAME_SNAPSHOT').IsNull then
        R.LabelNameSnapshot:=Q.FieldByName('LABEL_NAME_SNAPSHOT').AsWideString;
       if not Q.FieldByName('UNIT_NAME_SNAPSHOT').IsNull then
        R.UnitNameSnapshot:=Q.FieldByName('UNIT_NAME_SNAPSHOT').AsWideString;
       R.HasHistoricalProduct:=Q.FieldByName('HISTORICAL_PRODUCT_CAPTURED').AsInteger=1;
       PrintRequire((R.LineNumber>Line) or ((R.LineNumber=Line) and (R.BoxNumber>Box)),poValidationFailed);
       Rows.Add(R); Line:=R.LineNumber; Box:=R.BoxNumber; Inc(Count); Q.Next;
      end;
     until Count<100;
    finally Q.Free; end;
   end);
  Result:=Rows.ToArray; ValidateIssuedCatalog(Dispatch,Result);
 finally Rows.Free; end;
end;
function TRequestRepository.ReadProof(const Dispatch:TGUID; const Row:TIssuedLabelRow):TIssuedSlipSnapshot;
begin
 PrintRequire(IsEqualGUID(Dispatch,Row.DispatchUUID),poValidationFailed);
 Result:=FProofReader.ReadBox(Dispatch,Row.ItemID,Row.BoxNumber);
 PrintRequire(Result.LabelID=Row.LabelID,poMissingImmutableProof);
end;
function TRequestRepository.ReadBinding(const Dispatch:TGUID; const Binding:string):TPrintBinding;
var B:TPrintBinding;
begin
 B:=Default(TPrintBinding); B.OnHold:=True;
 Run(procedure(DB:TFDConnection) var P:TFDStoredProc;
 begin
  P:=PrepareStoredProc(DB,'RL_READ_PRINT_BINDING_V1');
  try
   P.ParamByName('P_UUID').AsString:=UUIDText(Dispatch); P.ParamByName('P_BINDING').AsString:=Binding;
   P.ExecProc;
   if not P.ParamByName('ON_HOLD').IsNull then B.OnHold:=P.ParamByName('ON_HOLD').AsInteger<>0;
   if not P.ParamByName('BINDING_APPROVED').IsNull then B.Approved:=P.ParamByName('BINDING_APPROVED').AsInteger=1;
   if not P.ParamByName('BMP_HEADER').IsNull then B.BitmapHeader:=Trim(P.ParamByName('BMP_HEADER').AsString);
   if not P.ParamByName('BMP_SIZE').IsNull then B.BitmapSize:=P.ParamByName('BMP_SIZE').AsInteger;
  finally P.Free; end;
 end); Result:=B;
end;
function TRequestRepository.Lookup(const UUID:TGUID):TPrintReceipt;
var Receipt:TPrintReceipt;
begin
 Receipt:=Default(TPrintReceipt);
 Run(procedure(DB:TFDConnection) var P:TFDStoredProc;
 begin
  P:=PrepareStoredProc(DB,'RL_PRINT_LOOKUP_V1');
  try
   P.ParamByName('P_UUID').AsString:=UUIDText(UUID); P.ExecProc;
   if not P.ParamByName('JOB_ID').IsNull then begin
    Receipt.JobID:=P.ParamByName('JOB_ID').AsLargeInt;
    if not P.ParamByName('FINGERPRINT').IsNull then Receipt.Fingerprint:=Trim(P.ParamByName('FINGERPRINT').AsString);
    if not P.ParamByName('JOB_EPOCH').IsNull then Receipt.Epoch:=Trim(P.ParamByName('JOB_EPOCH').AsString);
    if not P.ParamByName('JOB_STATE').IsNull then Receipt.State:=Trim(P.ParamByName('JOB_STATE').AsString);
    if not P.ParamByName('IS_REQUESTER').IsNull then Receipt.IsRequester:=P.ParamByName('IS_REQUESTER').AsInteger=1;
   end;
  finally P.Free; end;
 end); Result:=Receipt;
end;
function TRequestRepository.Enqueue(const Command:TPrintCommand):TPrintReceipt;
var Receipt:TPrintReceipt;
begin
 PrintRequire(Command.Scope=Scope,poPermissionDenied);
 PrintRequire(Command.Fingerprint=PrintRequestFingerprint(Command),poFingerprintConflict);
 Receipt:=Default(TPrintReceipt);
 Run(procedure(DB:TFDConnection) var Q:TFDQuery; P:TFDStoredProc; R:TPrintSelection;
 begin
  Q:=Query(DB,'select current_user as PRINCIPAL from rdb$database');
  try Q.Open; PrintRequire(Command.Scope=FProfile.ExpectedDatabaseIdentity+'|'+Trim(Q.FieldByName('PRINCIPAL').AsString),poPermissionDenied);
  finally Q.Free; end;
  Q:=Query(DB,'insert into RL_PRINT_SELECTION(LABEL_ID,COPIES,PRIOR_ID) values(:LABEL_ID,:COPIES,:PRIOR_ID)');
  try for R in Command.Rows do begin
   Q.ParamByName('LABEL_ID').AsLargeInt:=R.LabelID; Q.ParamByName('COPIES').AsInteger:=R.Copies;
   Q.ParamByName('PRIOR_ID').DataType:=ftLargeint;
   if R.PriorID=0 then begin Q.ParamByName('PRIOR_ID').Clear; Q.ParamByName('PRIOR_ID').Bound:=True; end
   else Q.ParamByName('PRIOR_ID').AsLargeInt:=R.PriorID;
   Q.ExecSQL;
  end; finally Q.Free; end;
  P:=PrepareStoredProc(DB,'RL_PRINT_ENQUEUE');
  try
   P.ParamByName('P_UUID').AsString:=UUIDText(Command.UUID); P.ParamByName('P_EPOCH').AsString:=Command.Epoch;
   P.ParamByName('P_DISPATCH').AsLargeInt:=Command.DispatchID; P.ParamByName('P_REV').AsInteger:=Command.Revision;
   P.ParamByName('P_PROFILE').AsLargeInt:=Command.ProfileID; P.ParamByName('P_VERSION').AsInteger:=Command.ProfileRevision;
   P.ParamByName('P_BINDING').AsString:=Command.Binding; P.ParamByName('P_PURPOSE').AsString:=Command.Purpose;
   P.ParamByName('P_REASON').AsWideString:=Command.Reason; P.ParamByName('P_CONFIRMED').AsSmallInt:=Ord(Command.Confirmed);
   P.ExecProc;
   if not P.ParamByName('JOB_ID').IsNull then Receipt.JobID:=P.ParamByName('JOB_ID').AsLargeInt;
   if not P.ParamByName('FINGERPRINT').IsNull then Receipt.Fingerprint:=Trim(P.ParamByName('FINGERPRINT').AsString);
   PrintRequire(Receipt.JobID>0,poRecoveryRequired);
   PrintRequire(Receipt.Fingerprint=Command.Fingerprint,poFingerprintConflict);
   Receipt.Epoch:=Command.Epoch; Receipt.State:='PREPARED'; Receipt.IsRequester:=True;
  finally P.Free; end;
 end,True); Result:=Receipt;
end;
function TRequestRepository.Status(JobID,AfterAttempt:Int64):TArray<TPrintCopyStatus>;
var Rows:TList<TPrintCopyStatus>;
begin
 PrintRequire((JobID>0) and (AfterAttempt>=0),poValidationFailed); Rows:=TList<TPrintCopyStatus>.Create;
 try Run(procedure(DB:TFDConnection) var Q:TFDQuery; R:TPrintCopyStatus;
  begin Q:=Query(DB,'select * from RL_PRINT_STATUS(:P_JOB,:P_AFTER)');
   try Q.ParamByName('P_JOB').AsLargeInt:=JobID; Q.ParamByName('P_AFTER').AsLargeInt:=AfterAttempt; Q.Open;
    while not Q.Eof do begin
     PrintRequire(Rows.Count<100,poValidationFailed); R:=Default(TPrintCopyStatus);
     R.JobID:=Q.FieldByName('JOB_ID').AsLargeInt; R.LabelID:=Q.FieldByName('LABEL_ID').AsLargeInt;
     R.AttemptID:=Q.FieldByName('ATTEMPT_ID').AsLargeInt; R.PriorID:=Q.FieldByName('PRIOR_ID').AsLargeInt;
     R.CopyNumber:=Q.FieldByName('COPY_NO').AsInteger; R.Outcome:=Trim(Q.FieldByName('OUTCOME').AsString);
     R.Disposition:=Trim(Q.FieldByName('DISPOSITION').AsString); R.OnHold:=Q.FieldByName('ON_HOLD').AsInteger=1;
     R.UpdatedUTC:=Q.FieldByName('UPDATED_UTC').AsDateTime; Rows.Add(R); Q.Next;
    end;
   finally Q.Free; end;
  end); Result:=Rows.ToArray;
 finally Rows.Free; end;
end;
procedure TRequestRepository.Cancel(JobID:Int64; const Reason:string);
begin
 PrintRequire(IsSupervisor,poSupervisorApprovalRequired);
 Run(procedure(DB:TFDConnection) var P:TFDStoredProc;
 begin P:=PrepareStoredProc(DB,'RL_PRINT_CANCEL');
  try P.ParamByName('P_JOB').AsLargeInt:=JobID; P.ParamByName('P_EPOCH').AsString:=FProfile.RestoreEpoch;
   P.ParamByName('P_REASON').AsWideString:=Reason; P.ExecProc; finally P.Free; end;
 end,True);
end;
procedure TRequestRepository.Reconcile(AttemptID:Int64; const Decision,Reason:string);
begin
 PrintRequire(IsSupervisor,poSupervisorApprovalRequired);
 Run(procedure(DB:TFDConnection) var P:TFDStoredProc;
 begin P:=PrepareStoredProc(DB,'RL_PRINT_RECONCILE');
  try P.ParamByName('P_ATTEMPT').AsLargeInt:=AttemptID; P.ParamByName('P_EPOCH').AsString:=FProfile.RestoreEpoch;
   P.ParamByName('P_DECISION').AsString:=Decision; P.ParamByName('P_REASON').AsWideString:=Reason;
   P.ExecProc; finally P.Free; end;
 end,True);
end;
procedure TRequestRepository.RecordObservation(AttemptID:Int64; const EventCode,Reason:string);
begin
 PrintRequire(AttemptID>0,poValidationFailed);
 Run(procedure(DB:TFDConnection) var P:TFDStoredProc;
 begin P:=PrepareStoredProc(DB,'RL_PRINT_OBSERVE');
  try P.ParamByName('P_ATTEMPT').AsLargeInt:=AttemptID;
   P.ParamByName('P_EVENT').AsString:=EventCode; P.ParamByName('P_REASON').AsWideString:=Reason;
   P.ExecProc; finally P.Free; end;
 end,True);
end;
end.

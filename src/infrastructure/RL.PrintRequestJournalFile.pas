unit RL.PrintRequestJournalFile;
interface
uses System.SysUtils, RL.PrintRequestTypes;
type
 TPrintRequestJournalFile=class(TInterfacedObject,IPrintRequestJournal)
 private
  FPath,FScope:string;
  function Lock(const Suffix:string):IInterface;
  function LoadUnlocked(out Pending:TPendingPrintRequest):Boolean;
 public
  constructor Create(const LocalDirectory,Scope:string);
  function AcquireOperation:IInterface;
  function TryLoad(out Pending:TPendingPrintRequest):Boolean;
  procedure Remember(const Pending:TPendingPrintRequest);
  procedure Clear(const UUID:TGUID);
  procedure ClearWithEvidence(const UUID:TGUID; const Fingerprint,Action,Evidence:string);
 end;
implementation
uses Winapi.Windows, System.Classes, System.Generics.Collections, System.IOUtils, System.JSON,
 RL.FixedSlipModel, RL.DatabaseProfileFile, RL.PrintQueue, RL.PrintRequestFingerprint;
function ExtendedPath(const Path:string):string;
begin
 if (Length(Path)>=3) and (Path[2]=':') and (Path[3]='\') then Result:='\\?\'+Path else Result:=Path;
end;
type
 TPrintJournalLease=class(TInterfacedObject)
 private FHandle:THandle;
 public constructor Create(Handle:THandle); destructor Destroy; override; end;
constructor TPrintJournalLease.Create(Handle:THandle);
begin inherited Create; FHandle:=Handle; end;
destructor TPrintJournalLease.Destroy;
begin CloseHandle(FHandle); inherited; end;
function RequiredJSONString(O:TJSONObject; const Name:string):string;
var V:TJSONValue;
begin
 V:=O.GetValue(Name); if not (V is TJSONString) then raise EPrintRequest.Create(poRecoveryRequired);
 Result:=V.Value;
end;
function RequiredJSONBool(O:TJSONObject; const Name:string):Boolean;
var V:TJSONValue;
begin
 V:=O.GetValue(Name); if not (V is TJSONBool) then raise EPrintRequest.Create(poRecoveryRequired);
 Result:=TJSONBool(V).AsBoolean;
end;
function RequiredJSONInt64(O:TJSONObject; const Name:string):Int64;
var V:TJSONValue;
begin
 V:=O.GetValue(Name); if not (V is TJSONNumber) then raise EPrintRequest.Create(poRecoveryRequired);
 if not TryStrToInt64(V.Value,Result) then raise EPrintRequest.Create(poRecoveryRequired);
end;
function RequiredJSONInteger(O:TJSONObject; const Name:string):Integer;
var Value:Int64;
begin
 Value:=RequiredJSONInt64(O,Name);
 if (Value<Low(Integer)) or (Value>High(Integer)) then raise EPrintRequest.Create(poRecoveryRequired);
 Result:=Integer(Value);
end;
function ParseJournalGUID(const Text:string):TGUID;
begin
 Result:=TGUID.Empty;
 try Result:=StringToGUID(Text);
 except on E:Exception do raise EPrintRequest.Create(poRecoveryRequired); end;
end;
function ValidJournalText(const Text:string; MaxLength:Integer):Boolean;
begin Result:=(SQLSpaceTrim(Text)<>'') and (Length(Text)<=MaxLength) and
 (Pos(#9,Text)=0) and (Pos(#10,Text)=0) and (Pos(#13,Text)=0); end;
constructor TPrintRequestJournalFile.Create(const LocalDirectory,Scope:string);
begin
 inherited Create;
 PrintRequire(IsFixedDrivePath(LocalDirectory) and DirectoryExists(LocalDirectory) and (Scope<>''),poRecoveryRequired);
 FScope:=Scope; FPath:=TPath.Combine(LocalDirectory,'print-request-'+SHA256UTF8(Scope)+'.json');
end;
function TPrintRequestJournalFile.Lock(const Suffix:string):IInterface;
var H:THandle;
begin
 H:=CreateFile(PChar(ExtendedPath(FPath+Suffix)),GENERIC_READ or GENERIC_WRITE,0,nil,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,0);
 PrintRequire(H<>INVALID_HANDLE_VALUE,poRecoveryRequired);
 try Result:=TPrintJournalLease.Create(H); except CloseHandle(H); raise; end;
end;
function TPrintRequestJournalFile.AcquireOperation:IInterface;
begin Result:=Lock('.operation.lock'); end;
function TPrintRequestJournalFile.LoadUnlocked(out Pending:TPendingPrintRequest):Boolean;
var Text,Computed:string; V:TJSONValue; O,R:TJSONObject; A:TJSONArray; I:Integer; S:TFileStream;
 Bytes:TBytes; DispatchValue,UUIDValue:TGUID;
begin
 Pending:=Default(TPendingPrintRequest); Result:=False; V:=nil;
 if not FileExists(ExtendedPath(FPath)) then Exit;
 try
  try
   S:=TFileStream.Create(ExtendedPath(FPath),fmOpenRead or fmShareDenyWrite);
   try
    PrintRequire((S.Size>0) and (S.Size<=2*1024*1024),poRecoveryRequired);
    SetLength(Bytes,Integer(S.Size)); S.ReadBuffer(Bytes,Length(Bytes));
   finally S.Free; end;
   Text:=TEncoding.UTF8.GetString(Bytes);
   if (Length(Text)>0) and (Text[1]=#$FEFF) then Delete(Text,1,1);
   V:=TJSONObject.ParseJSONValue(Text);
   PrintRequire(V is TJSONObject,poRecoveryRequired); O:=TJSONObject(V);
   PrintRequire(RequiredJSONInteger(O,'version')=1,poRecoveryRequired);
   Pending.Submitting:=RequiredJSONBool(O,'submitting');
   with Pending.Command do begin
    Scope:=RequiredJSONString(O,'scope');
    PrintRequire(Scope<>'',poRecoveryRequired);
    PrintRequire(Scope=FScope,poPermissionDenied);
    DispatchValue:=ParseJournalGUID(RequiredJSONString(O,'dispatchUUID'));
    UUIDValue:=ParseJournalGUID(RequiredJSONString(O,'uuid'));
    PrintRequire(not IsEqualGUID(DispatchValue,TGUID.Empty) and not IsEqualGUID(UUIDValue,TGUID.Empty),poRecoveryRequired);
    DispatchUUID:=DispatchValue; UUID:=UUIDValue;
    Epoch:=RequiredJSONString(O,'epoch'); Binding:=RequiredJSONString(O,'binding');
    Purpose:=RequiredJSONString(O,'purpose'); Reason:=RequiredJSONString(O,'reason');
    Fingerprint:=RequiredJSONString(O,'fingerprint');
    DispatchID:=RequiredJSONInt64(O,'dispatch'); ProfileID:=RequiredJSONInt64(O,'profile');
    Revision:=RequiredJSONInteger(O,'revision'); ProfileRevision:=RequiredJSONInteger(O,'profileRevision');
    Confirmed:=RequiredJSONBool(O,'confirmed');
    if not (O.GetValue('rows') is TJSONArray) then raise EPrintRequest.Create(poRecoveryRequired);
    A:=TJSONArray(O.GetValue('rows'));
    PrintRequire((A.Count>0) and (A.Count<=10000),poRecoveryRequired);
    SetLength(Rows,A.Count);
    for I:=0 to A.Count-1 do begin
     PrintRequire(A.Items[I] is TJSONObject,poRecoveryRequired); R:=TJSONObject(A.Items[I]);
     Rows[I].LabelID:=RequiredJSONInt64(R,'label'); Rows[I].PriorID:=RequiredJSONInt64(R,'prior');
     Rows[I].Copies:=RequiredJSONInteger(R,'copies');
    end;
   end;
   Computed:='';
   try Computed:=PrintRequestFingerprint(Pending.Command);
   except on E:Exception do raise EPrintRequest.Create(poRecoveryRequired); end;
   PrintRequire(Computed=Pending.Command.Fingerprint,poFingerprintConflict);
   Result:=True;
  finally V.Free; end;
 except
  on E:EPrintRequest do raise;
  on E:Exception do raise EPrintRequest.Create(poRecoveryRequired);
 end;
end;
function TPrintRequestJournalFile.TryLoad(out Pending:TPendingPrintRequest):Boolean;
var Lease:IInterface;
begin Lease:=Lock('.lock'); Result:=LoadUnlocked(Pending); end;
procedure TPrintRequestJournalFile.Remember(const Pending:TPendingPrintRequest);
var Lease:IInterface; Old:TPendingPrintRequest; O,R:TJSONObject; A:TJSONArray;
 Row:TPrintSelection; Bytes:TBytes; Stream:TFileStream; Temp,Computed:string;
begin
 Lease:=Lock('.lock');
 try
  PrintRequire((Pending.Command.Scope=FScope) and not IsEqualGUID(Pending.Command.UUID,TGUID.Empty),poPermissionDenied);
  Computed:='';
  try Computed:=PrintRequestFingerprint(Pending.Command);
  except on E:Exception do raise EPrintRequest.Create(poValidationFailed); end;
  PrintRequire(Computed=Pending.Command.Fingerprint,poFingerprintConflict);
  if LoadUnlocked(Old) then begin
   PrintRequire(IsEqualGUID(Old.Command.UUID,Pending.Command.UUID) and
    IsEqualGUID(Old.Command.DispatchUUID,Pending.Command.DispatchUUID) and
    (Old.Command.Fingerprint=Pending.Command.Fingerprint),poRecoveryRequired);
   PrintRequire(not Old.Submitting or Pending.Submitting,poRecoveryRequired);
  end;
  Temp:='';
  try
   O:=TJSONObject.Create;
   try
    O.AddPair('version',TJSONNumber.Create(1)); O.AddPair('submitting',TJSONBool.Create(Pending.Submitting));
    with Pending.Command do begin
     O.AddPair('dispatchUUID',GUIDToString(DispatchUUID)); O.AddPair('scope',Scope); O.AddPair('uuid',GUIDToString(UUID)); O.AddPair('epoch',Epoch);
     O.AddPair('binding',Binding); O.AddPair('purpose',Purpose); O.AddPair('reason',Reason);
     O.AddPair('fingerprint',Fingerprint); O.AddPair('dispatch',TJSONNumber.Create(DispatchID));
     O.AddPair('profile',TJSONNumber.Create(ProfileID)); O.AddPair('revision',TJSONNumber.Create(Revision));
     O.AddPair('profileRevision',TJSONNumber.Create(ProfileRevision)); O.AddPair('confirmed',TJSONBool.Create(Confirmed));
     A:=TJSONArray.Create; O.AddPair('rows',A);
     for Row in Rows do begin
      R:=TJSONObject.Create; A.AddElement(R); R.AddPair('label',TJSONNumber.Create(Row.LabelID));
      R.AddPair('prior',TJSONNumber.Create(Row.PriorID)); R.AddPair('copies',TJSONNumber.Create(Row.Copies));
     end;
    end;
    Bytes:=TEncoding.UTF8.GetBytes(O.ToJSON);
   finally O.Free; end;
   Temp:=ChangeFileExt(FPath,'.tmp');
   Stream:=TFileStream.Create(ExtendedPath(Temp),fmCreate or fmShareExclusive);
   try
    if Length(Bytes)>0 then Stream.WriteBuffer(Bytes[0],Length(Bytes));
    PrintRequire(FlushFileBuffers(Stream.Handle),poRecoveryRequired);
   finally Stream.Free; end;
   PrintRequire(MoveFileEx(PChar(ExtendedPath(Temp)),PChar(ExtendedPath(FPath)),MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH),poRecoveryRequired);
   Temp:='';
  finally
   if Temp<>'' then try System.SysUtils.DeleteFile(ExtendedPath(Temp)); except end;
  end;
 except
  on E:EPrintRequest do raise;
  on E:Exception do raise EPrintRequest.Create(poRecoveryRequired);
 end;
end;
procedure TPrintRequestJournalFile.Clear(const UUID:TGUID);
var Lease:IInterface; Old:TPendingPrintRequest;
begin
 Lease:=Lock('.lock');
 try
  if not LoadUnlocked(Old) then Exit;
  PrintRequire(IsEqualGUID(UUID,Old.Command.UUID),poRecoveryRequired);
  PrintRequire(System.SysUtils.DeleteFile(ExtendedPath(FPath)),poRecoveryRequired);
 except
  on E:EPrintRequest do raise;
  on E:Exception do raise EPrintRequest.Create(poRecoveryRequired);
 end;
end;
procedure TPrintRequestJournalFile.ClearWithEvidence(const UUID:TGUID;
 const Fingerprint,Action,Evidence:string);
var Lease:IInterface; Old:TPendingPrintRequest; AuditPath:string; Audit:TJSONObject;
 Stream:TFileStream; Bytes:TBytes;
begin
 Lease:=Lock('.lock');
 try
  PrintRequire(LoadUnlocked(Old),poRecoveryRequired);
  PrintRequire(IsEqualGUID(UUID,Old.Command.UUID) and (Fingerprint=Old.Command.Fingerprint),poFingerprintConflict);
  PrintRequire((Action<>'') and (Length(Action)<=40) and ValidJournalText(Action,40),poValidationFailed);
  PrintRequire(ValidJournalText(Evidence,500),poValidationFailed);
  AuditPath:=FPath+'.resolution.log';
  Audit:=TJSONObject.Create;
  try
   Audit.AddPair('version',TJSONNumber.Create(1));
   Audit.AddPair('recordedLocal',FormatDateTime('yyyy-mm-dd"T"hh:nn:ss.zzz',Now));
   Audit.AddPair('scope',FScope);
   Audit.AddPair('uuid',GUIDToString(Old.Command.UUID));
   Audit.AddPair('fingerprint',Old.Command.Fingerprint);
   Audit.AddPair('action',Action);
   Audit.AddPair('evidence',SQLSpaceTrim(Evidence));
   Bytes:=TEncoding.UTF8.GetBytes(Audit.ToJSON+#13#10);
  finally Audit.Free; end;
  if FileExists(ExtendedPath(AuditPath)) then
   Stream:=TFileStream.Create(ExtendedPath(AuditPath),fmOpenReadWrite or fmShareExclusive)
  else
   Stream:=TFileStream.Create(ExtendedPath(AuditPath),fmCreate or fmShareExclusive);
  try
   Stream.Seek(0,soEnd);
   Stream.WriteBuffer(Bytes[0],Length(Bytes));
   PrintRequire(FlushFileBuffers(Stream.Handle),poRecoveryRequired);
  finally Stream.Free; end;
  PrintRequire(System.SysUtils.DeleteFile(ExtendedPath(FPath)),poRecoveryRequired);
 except
  on E:EPrintRequest do raise;
  on E:Exception do raise EPrintRequest.Create(poRecoveryRequired);
 end;
end;
end.

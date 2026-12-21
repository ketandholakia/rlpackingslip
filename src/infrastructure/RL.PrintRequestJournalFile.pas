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
 end;
implementation
uses Winapi.Windows, System.Classes, System.IOUtils, System.JSON,
 RL.FixedSlipModel, RL.DatabaseProfileFile, RL.PrintQueue, RL.PrintRequestFingerprint;
type
 TPrintJournalLease=class(TInterfacedObject)
 private FHandle:THandle;
 public constructor Create(Handle:THandle); destructor Destroy; override; end;
constructor TPrintJournalLease.Create(Handle:THandle);
begin inherited Create; FHandle:=Handle; end;
destructor TPrintJournalLease.Destroy;
begin CloseHandle(FHandle); inherited; end;
constructor TPrintRequestJournalFile.Create(const LocalDirectory,Scope:string);
begin
 inherited Create;
 PrintRequire(IsFixedDrivePath(LocalDirectory) and DirectoryExists(LocalDirectory) and (Scope<>''),poRecoveryRequired);
 FScope:=Scope; FPath:=TPath.Combine(LocalDirectory,'print-request-'+SHA256UTF8(Scope)+'.json');
end;
function TPrintRequestJournalFile.Lock(const Suffix:string):IInterface;
var H:THandle;
begin
 H:=CreateFile(PChar(FPath+Suffix),GENERIC_READ or GENERIC_WRITE,0,nil,OPEN_ALWAYS,FILE_ATTRIBUTE_NORMAL,0);
 PrintRequire(H<>INVALID_HANDLE_VALUE,poRecoveryRequired);
 try Result:=TPrintJournalLease.Create(H); except CloseHandle(H); raise; end;
end;
function TPrintRequestJournalFile.AcquireOperation:IInterface;
begin Result:=Lock('.operation.lock'); end;
function TPrintRequestJournalFile.LoadUnlocked(out Pending:TPendingPrintRequest):Boolean;
var Text:string; V:TJSONValue; O,R:TJSONObject; A:TJSONArray; I:Integer; S:TFileStream;
begin
 Pending:=Default(TPendingPrintRequest); Result:=FileExists(FPath); if not Result then Exit;
 S:=TFileStream.Create(FPath,fmOpenRead or fmShareDenyWrite);
 try PrintRequire(S.Size<=2*1024*1024,poRecoveryRequired); finally S.Free; end;
 Text:=TFile.ReadAllText(FPath,TEncoding.UTF8); V:=TJSONObject.ParseJSONValue(Text);
 try
  PrintRequire(V is TJSONObject,poRecoveryRequired); O:=TJSONObject(V);
  PrintRequire(O.GetValue<Integer>('version')=1,poRecoveryRequired);
  Pending.Submitting:=O.GetValue<Boolean>('submitting');
  with Pending.Command do begin
   Scope:=O.GetValue<string>('scope'); PrintRequire(Scope=FScope,poPermissionDenied);
   DispatchUUID:=StringToGUID(O.GetValue<string>('dispatchUUID')); UUID:=StringToGUID(O.GetValue<string>('uuid')); PrintRequire(not IsEqualGUID(UUID,TGUID.Empty),poRecoveryRequired);
   Epoch:=O.GetValue<string>('epoch'); Binding:=O.GetValue<string>('binding'); Purpose:=O.GetValue<string>('purpose');
   Reason:=O.GetValue<string>('reason'); Fingerprint:=O.GetValue<string>('fingerprint');
   DispatchID:=O.GetValue<Int64>('dispatch'); ProfileID:=O.GetValue<Int64>('profile');
   Revision:=O.GetValue<Integer>('revision'); ProfileRevision:=O.GetValue<Integer>('profileRevision');
   Confirmed:=O.GetValue<Boolean>('confirmed');
   A:=O.GetValue<TJSONArray>('rows'); PrintRequire((A<>nil) and (A.Count>0) and (A.Count<=10000),poRecoveryRequired);
   SetLength(Rows,A.Count);
   for I:=0 to A.Count-1 do begin
    PrintRequire(A.Items[I] is TJSONObject,poRecoveryRequired); R:=TJSONObject(A.Items[I]);
    Rows[I].LabelID:=R.GetValue<Int64>('label'); Rows[I].PriorID:=R.GetValue<Int64>('prior');
    Rows[I].Copies:=R.GetValue<Integer>('copies');
   end;
  end;
  PrintRequire(Pending.Command.Fingerprint=PrintRequestFingerprint(Pending.Command),poFingerprintConflict);
 finally V.Free; end;
end;
function TPrintRequestJournalFile.TryLoad(out Pending:TPendingPrintRequest):Boolean;
var Lease:IInterface;
begin Lease:=Lock('.lock'); Result:=LoadUnlocked(Pending); end;
procedure TPrintRequestJournalFile.Remember(const Pending:TPendingPrintRequest);
var Lease:IInterface; Old:TPendingPrintRequest; O,R:TJSONObject; A:TJSONArray;
 Row:TPrintSelection; Bytes:TBytes; Stream:TFileStream; Temp:string;
begin
 Lease:=Lock('.lock');
 PrintRequire((Pending.Command.Scope=FScope) and not IsEqualGUID(Pending.Command.UUID,TGUID.Empty),poPermissionDenied);
 PrintRequire(Pending.Command.Fingerprint=PrintRequestFingerprint(Pending.Command),poFingerprintConflict);
 if LoadUnlocked(Old) then begin
  PrintRequire(IsEqualGUID(Old.Command.UUID,Pending.Command.UUID) and
   (Old.Command.Fingerprint=Pending.Command.Fingerprint),poRecoveryRequired);
  PrintRequire(not Old.Submitting or Pending.Submitting,poRecoveryRequired);
 end;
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
 Temp:=FPath+'.new';
 Stream:=TFileStream.Create(Temp,fmCreate);
 try
  if Length(Bytes)>0 then Stream.WriteBuffer(Bytes[0],Length(Bytes));
  PrintRequire(FlushFileBuffers(Stream.Handle),poRecoveryRequired);
 finally Stream.Free; end;
 PrintRequire(MoveFileEx(PChar(Temp),PChar(FPath),MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH),poRecoveryRequired);
end;
procedure TPrintRequestJournalFile.Clear(const UUID:TGUID);
var Lease:IInterface; Old:TPendingPrintRequest;
begin
 Lease:=Lock('.lock'); if not LoadUnlocked(Old) then Exit;
 PrintRequire(IsEqualGUID(UUID,Old.Command.UUID),poRecoveryRequired);
 PrintRequire(System.SysUtils.DeleteFile(FPath),poRecoveryRequired);
end;
end.

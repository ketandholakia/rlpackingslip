unit RL.DispatchTransitionJournalFile;

interface

uses
  System.SysUtils,
  Winapi.Windows,
  RL.DatabaseConnections,
  RL.DispatchWorkflow;

type
  TDispatchTransitionJournalFile = class(TInterfacedObject, IDispatchTransitionJournal)
  private
    FDirectory, FPath: string;
    function LockFile(const Suffix: string): THandle;
    function LockJournal: THandle;
    function ReadUnlocked(out Request: TDispatchTransitionRequest): Boolean;
  public
    constructor Create(const Profile: TDatabaseProfile; const LocalRootOverride: string = '');
    function AcquireOperation: IInterface;
    function TryLoad(out Request: TDispatchTransitionRequest): Boolean;
    procedure Remember(const Request: TDispatchTransitionRequest);
    procedure Clear(const Request: TDispatchTransitionRequest);
  end;

implementation

uses
  System.Classes, System.Hash, System.IOUtils, System.JSON,
  RL.DatabaseProfileFile, RL.DispatchDrafts;

function ExtendedPath(const Path: string): string;
begin
  if (Length(Path) >= 3) and (Path[2] = ':') and (Path[3] = '\') then
    Result := '\\?\' + Path
  else
    Result := Path;
end;

type
  TJournalOperationLease = class(TInterfacedObject)
  private
    FHandle: THandle;
  public
    constructor Create(Handle: THandle);
    destructor Destroy; override;
  end;

constructor TJournalOperationLease.Create(Handle: THandle);
begin
  inherited Create;
  FHandle := Handle;
end;

destructor TJournalOperationLease.Destroy;
begin
  CloseHandle(FHandle);
  inherited;
end;

constructor TDispatchTransitionJournalFile.Create(const Profile: TDatabaseProfile; const LocalRootOverride: string);
var
  LocalRoot, Key: string;
begin
  inherited Create;
  LocalRoot := LocalRootOverride;
  if LocalRoot = '' then LocalRoot := GetEnvironmentVariable('LOCALAPPDATA');
  if not IsFixedDrivePath(LocalRoot) or not DirectoryExists(LocalRoot) then Exit;
  FDirectory := TPath.Combine(LocalRoot, 'RadheLabels\Lifecycle');
  Key := THashSHA2.GetHashString(UpperCase(Profile.ExpectedDatabaseIdentity) + #10 +
    LowerCase(Profile.CredentialKey));
  FPath := TPath.Combine(FDirectory, Key + '.json');
end;

function TDispatchTransitionJournalFile.LockFile(const Suffix: string): THandle;
begin
  if FDirectory = '' then
    raise EDispatchDraftError.Create('A local per-user lifecycle recovery directory is required.');
  if not ForceDirectories(FDirectory) then
    raise EDispatchDraftError.Create('Could not create the local lifecycle recovery directory.');
  Result := CreateFile(PChar(ExtendedPath(FPath + Suffix)), GENERIC_READ or GENERIC_WRITE, 0, nil,
    OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
  if Result = INVALID_HANDLE_VALUE then
    raise EDispatchDraftError.Create('The local lifecycle recovery record is busy or unavailable.');
end;

function TDispatchTransitionJournalFile.LockJournal: THandle;
begin
  Result := LockFile('.lock');
end;

function TDispatchTransitionJournalFile.AcquireOperation: IInterface;
var
  Handle: THandle;
begin
  Handle := LockFile('.operation.lock');
  try
    Result := TJournalOperationLease.Create(Handle);
  except
    CloseHandle(Handle);
    raise;
  end;
end;

function RequiredString(Obj: TJSONObject; const Name: string): string;
var
  Value: TJSONValue;
begin
  Value := Obj.GetValue(Name);
  if not (Value is TJSONString) then raise EDispatchDraftError.Create('Invalid lifecycle recovery record.');
  Result := Value.Value;
end;

function TDispatchTransitionJournalFile.ReadUnlocked(out Request: TDispatchTransitionRequest): Boolean;
var
  Stream: TFileStream;
  Bytes: TBytes;
  JSON: TJSONValue;
  Obj: TJSONObject;
  Text: string;
begin
  Request := Default(TDispatchTransitionRequest);
  if not FileExists(ExtendedPath(FPath)) then Exit(False);
  try
    Stream := TFileStream.Create(ExtendedPath(FPath), fmOpenRead or fmShareDenyWrite);
    try
      if (Stream.Size <= 0) or (Stream.Size > 16384) then
        raise EDispatchDraftError.Create('Invalid lifecycle recovery record size.');
      SetLength(Bytes, Integer(Stream.Size));
      Stream.ReadBuffer(Bytes, Length(Bytes));
    finally
      Stream.Free;
    end;
    JSON := TJSONObject.ParseJSONValue(TEncoding.UTF8.GetString(Bytes));
    try
      if not (JSON is TJSONObject) then raise EDispatchDraftError.Create('Invalid lifecycle recovery record.');
      Obj := TJSONObject(JSON);
      Request.DraftID := StringToGUID(RequiredString(Obj, 'draft'));
      Request.OperationID := StringToGUID(RequiredString(Obj, 'operation'));
      if not TryStrToInt(RequiredString(Obj, 'revision'), Request.ExpectedRevision) then
        raise EDispatchDraftError.Create('Invalid lifecycle recovery revision.');
      Request.ExpectedState := ParseDispatchState(RequiredString(Obj, 'state'));
      Text := RequiredString(Obj, 'action');
      if Text = 'CANCEL' then Request.Action := dtCancel
      else if Text = 'CLOSE' then Request.Action := dtClose
      else raise EDispatchDraftError.Create('Invalid lifecycle recovery action.');
      Request.Reason := RequiredString(Obj, 'reason');
    finally
      JSON.Free;
    end;
  except
    on E: EDispatchDraftError do raise;
    else raise EDispatchDraftError.Create('Could not read the local lifecycle recovery record.');
  end;
  Result := True;
end;

function TDispatchTransitionJournalFile.TryLoad(out Request: TDispatchTransitionRequest): Boolean;
var
  Handle: THandle;
begin
  Handle := LockJournal;
  try
    Result := ReadUnlocked(Request);
  finally
    CloseHandle(Handle);
  end;
end;

procedure TDispatchTransitionJournalFile.Remember(const Request: TDispatchTransitionRequest);
var
  Handle: THandle;
  Existing: TDispatchTransitionRequest;
  JSON: TJSONObject;
  Temp: string;
  Bytes: TBytes;
  Stream: TFileStream;
begin
  Handle := LockJournal;
  Temp := '';
  try
    if ReadUnlocked(Existing) then
      raise EDispatchDraftConflict.Create('A saved lifecycle action requires reconciliation first.');
    Temp := ChangeFileExt(FPath, '.tmp');
    try
      JSON := TJSONObject.Create;
      try
        JSON.AddPair('draft', GUIDToString(Request.DraftID));
        JSON.AddPair('operation', GUIDToString(Request.OperationID));
        JSON.AddPair('revision', IntToStr(Request.ExpectedRevision));
        JSON.AddPair('state', DispatchStateCode(Request.ExpectedState));
        JSON.AddPair('action', DispatchActionCode(Request.Action));
        JSON.AddPair('reason', Request.Reason);
        Bytes := TEncoding.UTF8.GetBytes(JSON.ToJSON);
      finally
        JSON.Free;
      end;
      if Length(Bytes) > 16384 then raise EDispatchDraftError.Create('The lifecycle recovery record exceeds its size limit.');
      Stream := TFileStream.Create(ExtendedPath(Temp), fmCreate or fmShareExclusive);
      try
        Stream.WriteBuffer(Bytes, Length(Bytes));
        if not FlushFileBuffers(Stream.Handle) then
          raise EDispatchDraftError.Create('Could not flush the lifecycle recovery record.');
      finally
        Stream.Free;
      end;
      if not MoveFileEx(PChar(ExtendedPath(Temp)), PChar(ExtendedPath(FPath)), MOVEFILE_WRITE_THROUGH) then
        raise EDispatchDraftError.Create('Could not publish the lifecycle recovery record.');
      Temp := '';
    finally
      if (Temp <> '') and FileExists(ExtendedPath(Temp)) then System.SysUtils.DeleteFile(ExtendedPath(Temp));
    end;
  finally
    CloseHandle(Handle);
  end;
end;

procedure TDispatchTransitionJournalFile.Clear(const Request: TDispatchTransitionRequest);
var
  Handle: THandle;
  Existing: TDispatchTransitionRequest;
begin
  Handle := LockJournal;
  try
    if not ReadUnlocked(Existing) then Exit;
    if not IsEqualGUID(Existing.OperationID, Request.OperationID) or not IsEqualGUID(Existing.DraftID, Request.DraftID)
       or (Existing.ExpectedRevision <> Request.ExpectedRevision) or (Existing.ExpectedState <> Request.ExpectedState)
       or (Existing.Action <> Request.Action) or (Existing.Reason <> Request.Reason) then
      raise EDispatchDraftConflict.Create('A different lifecycle recovery record remains pending.');
    if not System.SysUtils.DeleteFile(ExtendedPath(FPath)) then raise EDispatchDraftError.Create('Could not clear the resolved lifecycle recovery record.');
  finally
    CloseHandle(Handle);
  end;
end;

end.

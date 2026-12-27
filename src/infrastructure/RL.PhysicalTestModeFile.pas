unit RL.PhysicalTestModeFile;

interface

uses
  System.SysUtils,
  RL.PrintBackend,
  RL.PhysicalTestMode;

type
  TPhysicalTestLedger = record
    SessionSHA256: string;
    DatabaseGuid: string;
    Host: string;
    QueueName: string;
    ProfileID: Int64;
    ProfileRevision: Integer;
    BindingHash: string;
    SentLabels: Integer;
    MaxLabels: Integer;
    Unresolved: Boolean;
    LastAttemptID: Int64;
    LastDetail: string;
    Reservations: TArray<TPhysicalTestReservation>;
    RecordSHA256: string;
  end;

  TPhysicalTestGuard = class(TInterfacedObject, IPhysicalTestGate)
  private
    FSessionFileName: string;
    FRecordDirectory: string;
    FExpected: TPhysicalTestExpected;
    FClock: IPrinterClock;
    FMemoryUnresolved: Boolean;
    procedure LockRecordForSession(const Session: TPhysicalTestSession;
      out Lease: IInterface);
    procedure ReadBothUnlocked(const Session: TPhysicalTestSession;
      out Ledger: TPhysicalTestLedger);
    procedure LoadLockedState(out Session: TPhysicalTestSession;
      out Ledger: TPhysicalTestLedger);
    procedure LoadSessionForConfirmation(out Session: TPhysicalTestSession);
    procedure WriteBoth(const Ledger: TPhysicalTestLedger);
  public
    constructor Create(const SessionFileName: string;
      const Expected: TPhysicalTestExpected; const Clock: IPrinterClock;
      const RecordDirectory: string = '');
    function Active: Boolean;
    function NoticeText: string;
    function SessionSnapshot: TPhysicalTestSession;
    procedure CheckSession;
    procedure CheckBinding(const QueueName, HostName: string;
      ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
    procedure CheckBeforeClaim;
    procedure CheckTarget(const QueueName: string; ProfileID: Int64;
      ProfileRevision: Integer; const BindingHash: string);
    procedure CheckSubmission(const QueueName, HostName: string;
      ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string;
      LabelCount: Integer; const RequestUUID: string);
    procedure ReserveSubmission(const Reservation: TPhysicalTestReservation);
    procedure BindSubmission(const RequestUUID, Fingerprint: string; JobID: Int64);
    procedure CheckCandidateAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure CheckClaimedAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure BeginSend(const Target: TPhysicalTestAttemptTarget);
    procedure ConfirmAccepted(AttemptID: Int64);
    procedure ConfirmUnknown(AttemptID: Int64; const Detail: string);
    function Status: TPhysicalTestStatus;
  end;

function LoadPhysicalTestSession(const FileName: string): TPhysicalTestSession;
procedure InitializePhysicalTestLedger(const SessionFileName: string;
  const NowUtc: TDateTime; const RecordDirectory: string = '');
function DefaultPhysicalTestRecordDirectory: string;

implementation

uses
  Winapi.Windows,
  System.Classes,
  System.IOUtils,
  System.JSON,
  System.Generics.Collections,
  RL.FixedSlipModel;

type
  TPhysicalTestLedgerLease = class(TInterfacedObject)
  private
    FHandle: THandle;
  public
    constructor Create(Handle: THandle);
    destructor Destroy; override;
  end;

const
  SessionMaxBytes = 65536;
  RecordMaxBytes = 131072;

function Refused(Code, Detail: string): EPhysicalTestRefused;
begin
  Result := EPhysicalTestRefused.Create(Code, Detail);
end;

function ExtendedPath(const Path: string): string;
begin
  if (Length(Path) >= 3) and (Path[2] = ':') and (Path[3] = '\') then
    Result := '\\?\' + Path
  else
    Result := Path;
end;

function IsLocalFixedPath(const Path: string): Boolean;
begin
  Result := (Length(Path) >= 4) and (Copy(Path, 2, 2) = ':\') and
    (GetDriveType(PChar(Copy(Path, 1, 3))) = DRIVE_FIXED);
end;

function DefaultPhysicalTestRecordDirectory: string;
var
  Base: string;
begin
  Base := Trim(GetEnvironmentVariable('ProgramData'));
  if Base = '' then Base := 'C:\ProgramData';
  Result := IncludeTrailingPathDelimiter(Base) +
    'RadheLabels\PhysicalTest\Records';
  Result := IncludeTrailingPathDelimiter(ExpandFileName(Result));
end;

function ResolveRecordDirectory(const Value: string): string;
var
  Directory: string;
begin
  try
    if Trim(Value) = '' then Directory := DefaultPhysicalTestRecordDirectory
    else Directory := ExpandFileName(Trim(Value));
    Result := IncludeTrailingPathDelimiter(Directory);
    if not IsLocalFixedPath(Result) then
      raise Refused('TEST_RECORD_DIRECTORY',
        'The fixed per-computer test record folder must be on a local fixed drive.');
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_RECORD_DIRECTORY',
        'The fixed per-computer test record folder could not be resolved.');
  end;
end;

function LedgerPath(const SessionFileName: string): string;
begin
  Result := SessionFileName + '.ledger.json';
end;

function LedgerTempPath(const SessionFileName: string): string;
begin
  Result := SessionFileName + '.ledger.tmp';
end;

function RecordFilePath(const RecordDirectory, SessionSHA256: string): string;
begin
  Result := RecordDirectory + LowerCase(SessionSHA256) + '.json';
end;

function RecordTempPath(const RecordDirectory, SessionSHA256: string): string;
begin
  Result := RecordDirectory + LowerCase(SessionSHA256) + '.tmp';
end;

function RecordLockPath(const RecordDirectory, SessionSHA256: string): string;
begin
  Result := RecordDirectory + LowerCase(SessionSHA256) + '.lock';
end;

constructor TPhysicalTestLedgerLease.Create(Handle: THandle);
begin
  inherited Create;
  FHandle := Handle;
end;

destructor TPhysicalTestLedgerLease.Destroy;
begin
  CloseHandle(FHandle);
  inherited;
end;

function LockFile(const LockFileName: string): IInterface;
var
  Handle: THandle;
begin
  try
    Handle := CreateFile(PChar(ExtendedPath(LockFileName)),
      GENERIC_READ or GENERIC_WRITE, 0, nil, OPEN_ALWAYS, FILE_ATTRIBUTE_NORMAL, 0);
    if Handle = INVALID_HANDLE_VALUE then
      raise Refused('TEST_LEDGER_UNAVAILABLE', 'The local test record lock could not be opened.');
    try
      Result := TPhysicalTestLedgerLease.Create(Handle);
    except
      CloseHandle(Handle);
      raise;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE', 'The local test record lock could not be opened.');
  end;
end;

function ReadLocalBytes(const FileName, MissingCode: string; MaxBytes: Integer): TBytes;
var
  Stream: TFileStream;
begin
  try
    if not IsLocalFixedPath(FileName) then
      raise Refused('TEST_LOCAL_FILE_REQUIRED', 'The test file must be on an existing local fixed drive.');
    if not FileExists(ExtendedPath(FileName)) then
      raise Refused(MissingCode, 'The required local test file is missing.');
    Stream := TFileStream.Create(ExtendedPath(FileName), fmOpenRead or fmShareDenyWrite);
    try
      if (Stream.Size <= 0) or (Stream.Size > MaxBytes) then
        raise Refused('TEST_FILE_SIZE', 'The local test file size is outside supported bounds.');
      SetLength(Result, Integer(Stream.Size));
      Stream.ReadBuffer(Result[0], Length(Result));
    finally
      Stream.Free;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_FILE_UNREADABLE', 'The local test file could not be read.');
  end;
end;

function RequiredString(O: TJSONObject; const Name: string): string;
var
  Value: TJSONValue;
begin
  Value := O.GetValue(Name);
  if not (Value is TJSONString) then
    raise Refused('TEST_SESSION_INVALID', 'A required session value is missing or is not text.');
  Result := TJSONString(Value).Value;
end;

function RequiredInt64(O: TJSONObject; const Name: string): Int64;
var
  Value: TJSONValue;
begin
  Value := O.GetValue(Name);
  if not (Value is TJSONNumber) or not TryStrToInt64(Value.Value, Result) then
    raise Refused('TEST_SESSION_INVALID', 'A required session number is missing or invalid.');
end;

function RequiredInteger(O: TJSONObject; const Name: string): Integer;
var
  Value: Int64;
begin
  Value := RequiredInt64(O, Name);
  if (Value < Low(Integer)) or (Value > High(Integer)) then
    raise Refused('TEST_SESSION_INVALID', 'A required session number is out of range.');
  Result := Integer(Value);
end;

function ParseUtcText(const Text, Name: string): TDateTime;
var
  Y, M, D, H, N, S: Integer;
  DatePart, TimePart: TDateTime;
begin
  if (Length(Text) <> 20) or (Text[5] <> '-') or (Text[8] <> '-') or
     (Text[11] <> 'T') or (Text[14] <> ':') or (Text[17] <> ':') or
     (Text[20] <> 'Z') then
    raise Refused('TEST_SESSION_INVALID', Name + ' must be an exact UTC timestamp (yyyy-mm-ddThh:nn:ssZ).');
  if not TryStrToInt(Copy(Text, 1, 4), Y) or not TryStrToInt(Copy(Text, 6, 2), M) or
     not TryStrToInt(Copy(Text, 9, 2), D) or not TryStrToInt(Copy(Text, 12, 2), H) or
     not TryStrToInt(Copy(Text, 15, 2), N) or not TryStrToInt(Copy(Text, 18, 2), S) then
    raise Refused('TEST_SESSION_INVALID', Name + ' is not a valid UTC timestamp.');
  try
    DatePart := EncodeDate(Y, M, D);
    TimePart := EncodeTime(H, N, S, 0);
  except
    on E: Exception do
      raise Refused('TEST_SESSION_INVALID', Name + ' is not a valid UTC timestamp.');
  end;
  Result := DatePart + TimePart;
  if FormatDateTime('yyyy"-"mm"-"dd"T"hh":"nn":"ss"Z', Result) <> Text then
    raise Refused('TEST_SESSION_INVALID', Name + ' is not a valid UTC timestamp.');
end;

function LoadPhysicalTestSession(const FileName: string): TPhysicalTestSession;
var
  Bytes: TBytes;
  Text: string;
  Value: TJSONValue;
  O: TJSONObject;
  Session: TPhysicalTestSession;
begin
  Bytes := ReadLocalBytes(FileName, 'TEST_SESSION_MISSING', SessionMaxBytes);
  Value := nil;
  try
    try
      Text := TEncoding.UTF8.GetString(Bytes);
      if (Length(Text) > 0) and (Text[1] = #$FEFF) then Delete(Text, 1, 1);
      Value := TJSONObject.ParseJSONValue(Text);
      if not (Value is TJSONObject) then
        raise Refused('TEST_SESSION_INVALID', 'The session file must contain one JSON object.');
      O := TJSONObject(Value);
      Session := Default(TPhysicalTestSession);
      Session.Version := RequiredInteger(O, 'version');
      if Session.Version = PhysicalTestModeVersion then
      begin
        if O.Count <> 10 then
          raise Refused('TEST_SESSION_INVALID', 'The session file contains missing or unexpected fields.');
      end
      else if Session.Version = PhysicalTestModeVersionNetwork then
      begin
        if O.Count <> 12 then
          raise Refused('TEST_SESSION_INVALID', 'The session file contains missing or unexpected fields.');
        Session.ConnectionType := RequiredString(O, 'connectionType');
        Session.PrinterAddress := RequiredString(O, 'printerAddress');
      end
      else
        raise Refused('TEST_SESSION_INVALID', 'The session version is unsupported.');
      Session.DatabaseGuid := CanonicalDatabaseIdentity(RequiredString(O, 'databaseGuid'));
      Session.Host := RequiredString(O, 'host');
      Session.QueueName := RequiredString(O, 'queue');
      Session.ProfileID := RequiredInt64(O, 'profileId');
      Session.ProfileRevision := RequiredInteger(O, 'profileRevision');
      Session.BindingHash := CanonicalBindingHash(RequiredString(O, 'bindingHash'));
      Session.IssuedUtc := ParseUtcText(RequiredString(O, 'issuedUtc'), 'issuedUtc');
      Session.ExpiresUtc := ParseUtcText(RequiredString(O, 'expiresUtc'), 'expiresUtc');
      Session.MaxLabels := RequiredInteger(O, 'maxLabels');
      Session.SourceSHA256 := SHA256Bytes(Bytes);
      ValidatePhysicalTestSessionStatic(Session);
      Result := Session;
    except
      on E: EPhysicalTestRefused do raise;
      on E: Exception do
        raise Refused('TEST_SESSION_INVALID', 'The session file is invalid.');
    end;
  finally
    Value.Free;
  end;
end;

function LedgerBoolText(const Value: Boolean): string;
begin
  if Value then Result := 'True' else Result := 'False';
end;

function HashField(const Value: string): string;
begin
  Result := IntToStr(Length(Value)) + ':' + Value;
end;

function ComputeLedgerHash(const Ledger: TPhysicalTestLedger): string;
var
  Text: string;
  R, L: Integer;
  Reservation: TPhysicalTestReservation;
begin
  Text := '2|' + HashField(Ledger.SessionSHA256) + '|' +
    HashField(Ledger.DatabaseGuid) + '|' + HashField(Ledger.Host) + '|' +
    HashField(Ledger.QueueName) + '|' + IntToStr(Ledger.ProfileID) + '|' +
    IntToStr(Ledger.ProfileRevision) + '|' + HashField(Ledger.BindingHash) + '|' +
    IntToStr(Ledger.SentLabels) + '|' + IntToStr(Ledger.MaxLabels) + '|' +
    LedgerBoolText(Ledger.Unresolved) + '|' + IntToStr(Ledger.LastAttemptID) + '|' +
    HashField(Ledger.LastDetail) + '|' + IntToStr(Length(Ledger.Reservations));
  for R := 0 to High(Ledger.Reservations) do
  begin
    Reservation := Ledger.Reservations[R];
    Text := Text + '|R' + HashField(Reservation.RequestUUID) + '|' +
      HashField(Reservation.Fingerprint) + '|' + IntToStr(Reservation.DispatchID) + '|' +
      IntToStr(Reservation.DispatchRevision) + '|' + IntToStr(Reservation.ProfileID) + '|' +
      IntToStr(Reservation.ProfileRevision) + '|' + HashField(Reservation.BindingHash) + '|' +
      IntToStr(Reservation.JobID) + '|' + IntToStr(Length(Reservation.Labels));
    for L := 0 to High(Reservation.Labels) do
      Text := Text + '|L' + IntToStr(Reservation.Labels[L].LabelID) + ',' +
        IntToStr(Reservation.Labels[L].CopyNumber) + ',' +
        LedgerBoolText(Reservation.Labels[L].Sent);
  end;
  Result := SHA256UTF8(Text);
end;

function RecordString(O: TJSONObject; const Name, Code: string): string;
var
  Value: TJSONValue;
begin
  Value := O.GetValue(Name);
  if not (Value is TJSONString) then
    raise Refused(Code, 'A required test record value is missing or is not text.');
  Result := TJSONString(Value).Value;
end;

function RecordInt64(O: TJSONObject; const Name, Code: string): Int64;
var
  Value: TJSONValue;
begin
  Value := O.GetValue(Name);
  if not (Value is TJSONNumber) or not TryStrToInt64(Value.Value, Result) then
    raise Refused(Code, 'A required test record number is missing or invalid.');
end;

function RecordInteger(O: TJSONObject; const Name, Code: string): Integer;
var
  Value: Int64;
begin
  Value := RecordInt64(O, Name, Code);
  if (Value < Low(Integer)) or (Value > High(Integer)) then
    raise Refused(Code, 'A required test record number is out of range.');
  Result := Integer(Value);
end;

function RecordBoolean(O: TJSONObject; const Name, Code: string): Boolean;
var
  Value: TJSONValue;
begin
  Value := O.GetValue(Name);
  if not (Value is TJSONBool) then
    raise Refused(Code, 'A required test record value is missing or is not boolean.');
  Result := TJSONBool(Value).AsBoolean;
end;

function ParseRecordText(const Text, InvalidCode, ChangedCode: string): TPhysicalTestLedger;
var
  Value: TJSONValue;
  O, RO, LO: TJSONObject;
  ResArray, LabelArray: TJSONArray;
  Ledger: TPhysicalTestLedger;
  R, L, K: Integer;
  Reservation: TPhysicalTestReservation;
  ResLabel: TPhysicalTestReservedLabel;
  Unsent: Integer;
  GuidText, BindingText: string;
  DuplicateValue: Boolean;
begin
  Value := nil;
  try
    try
      Value := TJSONObject.ParseJSONValue(Text);
      if not (Value is TJSONObject) then
        raise Refused(InvalidCode, 'The test record must contain one JSON object.');
      O := TJSONObject(Value);
      if O.Count <> 15 then
        raise Refused(InvalidCode, 'The test record contains missing or unexpected fields.');
      if RecordInteger(O, 'version', InvalidCode) <> PhysicalTestRecordVersion then
        raise Refused(InvalidCode, 'The test record version is unsupported.');
      Ledger := Default(TPhysicalTestLedger);
      Ledger.SessionSHA256 := RecordString(O, 'sessionSha256', InvalidCode);
      Ledger.DatabaseGuid := RecordString(O, 'databaseGuid', InvalidCode);
      Ledger.Host := RecordString(O, 'host', InvalidCode);
      Ledger.QueueName := RecordString(O, 'queue', InvalidCode);
      Ledger.ProfileID := RecordInt64(O, 'profileId', InvalidCode);
      Ledger.ProfileRevision := RecordInteger(O, 'profileRevision', InvalidCode);
      Ledger.BindingHash := RecordString(O, 'bindingHash', InvalidCode);
      Ledger.MaxLabels := RecordInteger(O, 'maxLabels', InvalidCode);
      Ledger.SentLabels := RecordInteger(O, 'sentLabels', InvalidCode);
      Ledger.Unresolved := RecordBoolean(O, 'unresolved', InvalidCode);
      Ledger.LastAttemptID := RecordInt64(O, 'lastAttemptId', InvalidCode);
      Ledger.LastDetail := RecordString(O, 'lastDetail', InvalidCode);
      Ledger.RecordSHA256 := RecordString(O, 'recordSha256', InvalidCode);

      if not IsSHA256(Ledger.SessionSHA256) then
        raise Refused(InvalidCode, 'The test record session checksum is invalid.');
      try
        GuidText := CanonicalDatabaseIdentity(Ledger.DatabaseGuid);
        BindingText := CanonicalBindingHash(Ledger.BindingHash);
      except
        on E: Exception do
          raise Refused(InvalidCode, 'The test record identity is invalid.');
      end;
      if (GuidText <> Ledger.DatabaseGuid) or (BindingText <> Ledger.BindingHash) then
        raise Refused(InvalidCode, 'The test record identity is not canonical.');
      if IsTrialDatabaseIdentity(Ledger.DatabaseGuid, '') then
        raise Refused(InvalidCode, 'The trial database is forbidden in a test record.');
      if not ValidPhysicalTestIdentityText(Ledger.Host, 255) or
         not ValidPhysicalTestIdentityText(Ledger.QueueName, 500) then
        raise Refused(InvalidCode, 'The test record target is invalid.');
      if (Ledger.ProfileID <= 0) or (Ledger.ProfileRevision <= 0) then
        raise Refused(InvalidCode, 'The test record profile identity is invalid.');
      if (Ledger.MaxLabels <> PhysicalTestMaxLabelsFirst) and
         (Ledger.MaxLabels <> PhysicalTestMaxLabelsSecond) then
        raise Refused(InvalidCode, 'The test record label maximum is invalid.');
      if (Ledger.SentLabels < 0) or (Ledger.SentLabels > Ledger.MaxLabels) or
         (Ledger.LastAttemptID < 0) or (Length(Ledger.LastDetail) > 200) then
        raise Refused(InvalidCode, 'The test record accounting values are invalid.');

      if not (O.GetValue('reservations') is TJSONArray) then
        raise Refused(InvalidCode, 'The test record reservations are invalid.');
      ResArray := TJSONArray(O.GetValue('reservations'));
      SetLength(Ledger.Reservations, ResArray.Count);
      for R := 0 to ResArray.Count - 1 do
      begin
        if not (ResArray.Items[R] is TJSONObject) then
          raise Refused(InvalidCode, 'A test record reservation is invalid.');
        RO := TJSONObject(ResArray.Items[R]);
        if RO.Count <> 9 then
          raise Refused(InvalidCode, 'A test record reservation contains missing or unexpected fields.');
        Reservation := Default(TPhysicalTestReservation);
        try
          Reservation.RequestUUID := CanonicalPhysicalTestRequestUUID(
            RecordString(RO, 'requestUuid', InvalidCode));
        except
          on E: EPhysicalTestRefused do
            raise Refused(InvalidCode, 'A test record reservation request UUID is invalid.');
        end;
        Reservation.Fingerprint := LowerCase(RecordString(RO, 'fingerprint', InvalidCode));
        if not IsSHA256(Reservation.Fingerprint) then
          raise Refused(InvalidCode, 'A test record reservation fingerprint is invalid.');
        Reservation.DispatchID := RecordInt64(RO, 'dispatchId', InvalidCode);
        Reservation.DispatchRevision := RecordInteger(RO, 'dispatchRevision', InvalidCode);
        Reservation.ProfileID := RecordInt64(RO, 'profileId', InvalidCode);
        Reservation.ProfileRevision := RecordInteger(RO, 'profileRevision', InvalidCode);
        Reservation.BindingHash := RecordString(RO, 'bindingHash', InvalidCode);
        Reservation.JobID := RecordInt64(RO, 'jobId', InvalidCode);
        if (Reservation.DispatchID <= 0) or (Reservation.DispatchRevision <= 0) or
           (Reservation.ProfileID <> Ledger.ProfileID) or
           (Reservation.ProfileRevision <> Ledger.ProfileRevision) or
           (Reservation.BindingHash <> Ledger.BindingHash) or (Reservation.JobID < 0) then
          raise Refused(InvalidCode, 'A test record reservation identity is invalid.');
        if not (RO.GetValue('labels') is TJSONArray) then
          raise Refused(InvalidCode, 'A test record reservation label list is invalid.');
        LabelArray := TJSONArray(RO.GetValue('labels'));
        if LabelArray.Count < 1 then
          raise Refused(InvalidCode, 'A test record reservation must contain labels.');
        SetLength(Reservation.Labels, LabelArray.Count);
        for L := 0 to LabelArray.Count - 1 do
        begin
          if not (LabelArray.Items[L] is TJSONObject) then
            raise Refused(InvalidCode, 'A test record reservation label is invalid.');
          LO := TJSONObject(LabelArray.Items[L]);
          if LO.Count <> 3 then
            raise Refused(InvalidCode, 'A test record reservation label contains missing or unexpected fields.');
          ResLabel := Default(TPhysicalTestReservedLabel);
          ResLabel.LabelID := RecordInt64(LO, 'labelId', InvalidCode);
          ResLabel.CopyNumber := RecordInteger(LO, 'copyNumber', InvalidCode);
          ResLabel.Sent := RecordBoolean(LO, 'sent', InvalidCode);
          if (ResLabel.LabelID <= 0) or (ResLabel.CopyNumber <= 0) then
            raise Refused(InvalidCode, 'A test record reservation label identity is invalid.');
          DuplicateValue := False;
          for K := 0 to L - 1 do
            if (Reservation.Labels[K].LabelID = ResLabel.LabelID) and
               (Reservation.Labels[K].CopyNumber = ResLabel.CopyNumber) then
              DuplicateValue := True;
          if DuplicateValue then
            raise Refused(InvalidCode, 'A test record reservation contains a duplicate label copy.');
          Reservation.Labels[L] := ResLabel;
        end;
        Ledger.Reservations[R] := Reservation;
      end;

      Unsent := 0;
      for R := 0 to High(Ledger.Reservations) do
        for L := 0 to High(Ledger.Reservations[R].Labels) do
          if not Ledger.Reservations[R].Labels[L].Sent then Inc(Unsent);
      if Ledger.SentLabels + Unsent > Ledger.MaxLabels then
        raise Refused(InvalidCode, 'The test record reserved labels exceed the session maximum.');
      if (Length(Ledger.RecordSHA256) <> 64) or
         (not IsSHA256(Ledger.RecordSHA256)) then
        raise Refused(InvalidCode, 'The test record integrity value is invalid.');
      if Ledger.RecordSHA256 <> ComputeLedgerHash(Ledger) then
        raise Refused(ChangedCode, 'The test record failed its integrity check.');
      Result := Ledger;
    except
      on E: EPhysicalTestRefused do raise;
      on E: Exception do
        raise Refused(InvalidCode, 'The test record is invalid or corrupted.');
    end;
  finally
    Value.Free;
  end;
end;

function LoadRecordData(const FileName, MissingCode, InvalidCode,
  ChangedCode: string): TPhysicalTestLedger;
var
  Bytes: TBytes;
  Text: string;
begin
  Bytes := ReadLocalBytes(FileName, MissingCode, RecordMaxBytes);
  try
    Text := TEncoding.UTF8.GetString(Bytes);
  except
    on E: Exception do
      raise Refused(InvalidCode, 'The test record could not be decoded.');
  end;
  if (Length(Text) > 0) and (Text[1] = #$FEFF) then Delete(Text, 1, 1);
  Result := ParseRecordText(Text, InvalidCode, ChangedCode);
end;

procedure ValidateLedgerForSession(const Ledger: TPhysicalTestLedger;
  const Session: TPhysicalTestSession; const MismatchCode: string);
begin
  if Ledger.SessionSHA256 <> Session.SourceSHA256 then
    raise Refused(MismatchCode, 'The test record belongs to different session content.');
  if (Ledger.DatabaseGuid <> Session.DatabaseGuid) or
     (Ledger.Host <> Session.Host) or (Ledger.QueueName <> Session.QueueName) or
     (Ledger.ProfileID <> Session.ProfileID) or
     (Ledger.ProfileRevision <> Session.ProfileRevision) or
     (Ledger.BindingHash <> Session.BindingHash) or
     (Ledger.MaxLabels <> Session.MaxLabels) then
    raise Refused(MismatchCode, 'The test record disagrees with the session file.');
end;

function LoadRecordForSession(const FileName: string;
  const Session: TPhysicalTestSession; const MissingCode, InvalidCode,
  ChangedCode, MismatchCode: string): TPhysicalTestLedger;
begin
  Result := LoadRecordData(FileName, MissingCode, InvalidCode, ChangedCode);
  ValidateLedgerForSession(Result, Session, MismatchCode);
end;

function SameLedger(const Left, Right: TPhysicalTestLedger): Boolean;
var
  R, L: Integer;
begin
  Result := SameText(Left.SessionSHA256, Right.SessionSHA256) and
    (Left.DatabaseGuid = Right.DatabaseGuid) and (Left.Host = Right.Host) and
    (Left.QueueName = Right.QueueName) and (Left.ProfileID = Right.ProfileID) and
    (Left.ProfileRevision = Right.ProfileRevision) and
    (Left.BindingHash = Right.BindingHash) and (Left.SentLabels = Right.SentLabels) and
    (Left.MaxLabels = Right.MaxLabels) and (Left.Unresolved = Right.Unresolved) and
    (Left.LastAttemptID = Right.LastAttemptID) and (Left.LastDetail = Right.LastDetail) and
    (Left.RecordSHA256 = Right.RecordSHA256) and
    (Length(Left.Reservations) = Length(Right.Reservations));
  if not Result then Exit;
  for R := 0 to High(Left.Reservations) do
  begin
    if (Left.Reservations[R].RequestUUID <> Right.Reservations[R].RequestUUID) or
       (Left.Reservations[R].Fingerprint <> Right.Reservations[R].Fingerprint) or
       (Left.Reservations[R].DispatchID <> Right.Reservations[R].DispatchID) or
       (Left.Reservations[R].DispatchRevision <> Right.Reservations[R].DispatchRevision) or
       (Left.Reservations[R].ProfileID <> Right.Reservations[R].ProfileID) or
       (Left.Reservations[R].ProfileRevision <> Right.Reservations[R].ProfileRevision) or
       (Left.Reservations[R].BindingHash <> Right.Reservations[R].BindingHash) or
       (Left.Reservations[R].JobID <> Right.Reservations[R].JobID) or
       (Length(Left.Reservations[R].Labels) <> Length(Right.Reservations[R].Labels)) then
      Exit(False);
    for L := 0 to High(Left.Reservations[R].Labels) do
      if (Left.Reservations[R].Labels[L].LabelID <> Right.Reservations[R].Labels[L].LabelID) or
         (Left.Reservations[R].Labels[L].CopyNumber <> Right.Reservations[R].Labels[L].CopyNumber) or
         (Left.Reservations[R].Labels[L].Sent <> Right.Reservations[R].Labels[L].Sent) then
        Exit(False);
  end;
end;

function UnsentReservedCount(const Ledger: TPhysicalTestLedger;
  const ExcludeRequestUUID: string): Integer;
var
  R, L: Integer;
  Exclude: string;
begin
  Result := 0;
  Exclude := UpperCase(Trim(ExcludeRequestUUID));
  for R := 0 to High(Ledger.Reservations) do
  begin
    if (Exclude <> '') and SameText(Ledger.Reservations[R].RequestUUID, Exclude) then
      Continue;
    for L := 0 to High(Ledger.Reservations[R].Labels) do
      if not Ledger.Reservations[R].Labels[L].Sent then Inc(Result);
  end;
end;

procedure WriteFileAtomic(const Path, TempPath: string; const Bytes: TBytes);
var
  Stream: TFileStream;
  TempExists: Boolean;
begin
  TempExists := False;
  try
    try
      Stream := TFileStream.Create(ExtendedPath(TempPath), fmCreate or fmShareExclusive);
      TempExists := True;
      try
        if Length(Bytes) > 0 then Stream.WriteBuffer(Bytes[0], Length(Bytes));
        if not FlushFileBuffers(Stream.Handle) then
          raise Refused('TEST_LEDGER_UNAVAILABLE', 'The test record could not be flushed to disk.');
      finally
        Stream.Free;
      end;
      if not MoveFileEx(PChar(ExtendedPath(TempPath)), PChar(ExtendedPath(Path)),
        MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH) then
        raise Refused('TEST_LEDGER_UNAVAILABLE', 'The test record could not be replaced atomically.');
      TempExists := False;
    except
      on E: EPhysicalTestRefused do raise;
      on E: Exception do
        raise Refused('TEST_LEDGER_UNAVAILABLE', 'The test record could not be written.');
    end;
  finally
    if TempExists then
      try
        System.SysUtils.DeleteFile(ExtendedPath(TempPath));
      except
        on E: Exception do ;
      end;
  end;
end;

function LedgerToJSON(const Ledger: TPhysicalTestLedger): string;
var
  O, RO, LO: TJSONObject;
  Reservations, Labels: TJSONArray;
  R, L: Integer;
begin
  O := TJSONObject.Create;
  try
    O.AddPair('version', TJSONNumber.Create(PhysicalTestRecordVersion));
    O.AddPair('sessionSha256', Ledger.SessionSHA256);
    O.AddPair('databaseGuid', Ledger.DatabaseGuid);
    O.AddPair('host', Ledger.Host);
    O.AddPair('queue', Ledger.QueueName);
    O.AddPair('profileId', TJSONNumber.Create(Ledger.ProfileID));
    O.AddPair('profileRevision', TJSONNumber.Create(Ledger.ProfileRevision));
    O.AddPair('bindingHash', Ledger.BindingHash);
    O.AddPair('maxLabels', TJSONNumber.Create(Ledger.MaxLabels));
    O.AddPair('sentLabels', TJSONNumber.Create(Ledger.SentLabels));
    O.AddPair('unresolved', TJSONBool.Create(Ledger.Unresolved));
    O.AddPair('lastAttemptId', TJSONNumber.Create(Ledger.LastAttemptID));
    O.AddPair('lastDetail', Ledger.LastDetail);
    Reservations := TJSONArray.Create;
    for R := 0 to High(Ledger.Reservations) do
    begin
      RO := TJSONObject.Create;
      RO.AddPair('requestUuid', Ledger.Reservations[R].RequestUUID);
      RO.AddPair('fingerprint', Ledger.Reservations[R].Fingerprint);
      RO.AddPair('dispatchId', TJSONNumber.Create(Ledger.Reservations[R].DispatchID));
      RO.AddPair('dispatchRevision', TJSONNumber.Create(Ledger.Reservations[R].DispatchRevision));
      RO.AddPair('profileId', TJSONNumber.Create(Ledger.Reservations[R].ProfileID));
      RO.AddPair('profileRevision', TJSONNumber.Create(Ledger.Reservations[R].ProfileRevision));
      RO.AddPair('bindingHash', Ledger.Reservations[R].BindingHash);
      RO.AddPair('jobId', TJSONNumber.Create(Ledger.Reservations[R].JobID));
      Labels := TJSONArray.Create;
      for L := 0 to High(Ledger.Reservations[R].Labels) do
      begin
        LO := TJSONObject.Create;
        LO.AddPair('labelId', TJSONNumber.Create(Ledger.Reservations[R].Labels[L].LabelID));
        LO.AddPair('copyNumber', TJSONNumber.Create(Ledger.Reservations[R].Labels[L].CopyNumber));
        LO.AddPair('sent', TJSONBool.Create(Ledger.Reservations[R].Labels[L].Sent));
        Labels.AddElement(LO);
      end;
      RO.AddPair('labels', Labels);
      Reservations.AddElement(RO);
    end;
    O.AddPair('reservations', Reservations);
    O.AddPair('recordSha256', Ledger.RecordSHA256);
    Result := O.ToJSON;
  finally
    O.Free;
  end;
end;

procedure WriteBothRecordFiles(const RecordDirectory, SessionFileName: string;
  const Ledger: TPhysicalTestLedger);
var
  Stored: TPhysicalTestLedger;
  Text: string;
  Bytes: TBytes;
begin
  try
    Stored := Ledger;
    Stored.RecordSHA256 := ComputeLedgerHash(Stored);
    Text := LedgerToJSON(Stored);
    Bytes := TEncoding.UTF8.GetBytes(Text);
    WriteFileAtomic(LedgerPath(SessionFileName), LedgerTempPath(SessionFileName), Bytes);
    WriteFileAtomic(RecordFilePath(RecordDirectory, Stored.SessionSHA256),
      RecordTempPath(RecordDirectory, Stored.SessionSHA256), Bytes);
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE', 'The test record could not be serialized or written.');
  end;
end;

procedure CheckPriorUnresolved(const RecordDirectory: string;
  const CurrentSession: TPhysicalTestSession);
var
  Files: TArray<string>;
  I: Integer;
  Name: string;
  RecordFile: string;
  Prior: TPhysicalTestLedger;
begin
  if not DirectoryExists(RecordDirectory) then
    raise Refused('TEST_RECORD_MISSING', 'The fixed per-computer test record folder is missing.');
  try
    Files := TDirectory.GetFiles(RecordDirectory, '*.json');
  except
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE', 'The fixed per-computer test record folder could not be read.');
  end;
  for I := 0 to High(Files) do
  begin
    RecordFile := Files[I];
    Name := ExtractFileName(RecordFile);
    if Length(Name) <> 69 then Continue;
    if SameText(Name, LowerCase(CurrentSession.SourceSHA256) + '.json') then Continue;
    Prior := LoadRecordData(RecordFile, 'TEST_RECORD_MISSING',
      'TEST_RECORD_INVALID', 'TEST_RECORD_CHANGED');
    if SameText(Prior.DatabaseGuid, CurrentSession.DatabaseGuid) and
       SameText(Prior.BindingHash, CurrentSession.BindingHash) and
       Prior.Unresolved then
      raise Refused('TEST_PRIOR_UNRESOLVED',
        'An earlier test session for this database and binding has an unresolved label result.');
  end;
end;

procedure InitializePhysicalTestLedger(const SessionFileName: string;
  const NowUtc: TDateTime; const RecordDirectory: string);
var
  Session: TPhysicalTestSession;
  Directory: string;
  Lease: IInterface;
  Ledger: TPhysicalTestLedger;
begin
  try
    Session := LoadPhysicalTestSession(SessionFileName);
    ValidatePhysicalTestSessionTime(Session, NowUtc);
    Directory := ResolveRecordDirectory(RecordDirectory);
    if not DirectoryExists(Directory) then
      try
        TDirectory.CreateDirectory(Directory);
      except
        on E: Exception do
          raise Refused('TEST_RECORD_DIRECTORY', 'The fixed per-computer test record folder could not be created.');
      end;
    Lease := LockFile(RecordLockPath(Directory, Session.SourceSHA256));
    try
      if FileExists(ExtendedPath(LedgerPath(SessionFileName))) or
         FileExists(ExtendedPath(RecordFilePath(Directory, Session.SourceSHA256))) then
        raise Refused('TEST_LEDGER_EXISTS',
          'A label ledger already exists for this session; use a new session file instead of resetting it.');
      CheckPriorUnresolved(Directory, Session);
      Ledger := Default(TPhysicalTestLedger);
      Ledger.SessionSHA256 := Session.SourceSHA256;
      Ledger.DatabaseGuid := Session.DatabaseGuid;
      Ledger.Host := Session.Host;
      Ledger.QueueName := Session.QueueName;
      Ledger.ProfileID := Session.ProfileID;
      Ledger.ProfileRevision := Session.ProfileRevision;
      Ledger.BindingHash := Session.BindingHash;
      Ledger.SentLabels := 0;
      Ledger.MaxLabels := Session.MaxLabels;
      Ledger.Unresolved := False;
      Ledger.LastAttemptID := 0;
      Ledger.LastDetail := 'INITIALIZED';
      WriteBothRecordFiles(Directory, SessionFileName, Ledger);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE', 'The test session record could not be prepared.');
  end;
end;

function SanitizeLedgerDetail(const Detail: string): string;
var
  I: Integer;
begin
  Result := Trim(Detail);
  for I := 1 to Length(Result) do
    if Ord(Result[I]) < 32 then Result[I] := ' ';
  if Length(Result) > 160 then SetLength(Result, 160);
end;

constructor TPhysicalTestGuard.Create(const SessionFileName: string;
  const Expected: TPhysicalTestExpected; const Clock: IPrinterClock;
  const RecordDirectory: string);
begin
  inherited Create;
  if (Trim(SessionFileName) = '') or (Clock = nil) then
    raise Refused('TEST_MODE_CONFIGURATION', 'A local session file and clock are required for test mode.');
  if IsTrialDatabaseIdentity(Expected.DatabaseGuid, Expected.DatabaseAlias) then
    raise Refused('TEST_TRIAL_DATABASE', 'The trial database is forbidden for test printing.');
  FSessionFileName := SessionFileName;
  FExpected := Expected;
  FClock := Clock;
  FRecordDirectory := ResolveRecordDirectory(RecordDirectory);
  FMemoryUnresolved := False;
  // Fail at composition on a missing, invalid or trial session file.
  LoadPhysicalTestSession(FSessionFileName);
end;

function TPhysicalTestGuard.Active: Boolean;
begin
  Result := True;
end;

function TPhysicalTestGuard.NoticeText: string;
begin
  Result := PhysicalTestNoticeText;
end;

function TPhysicalTestGuard.SessionSnapshot: TPhysicalTestSession;
begin
  Result := LoadPhysicalTestSession(FSessionFileName);
end;

procedure TPhysicalTestGuard.LockRecordForSession(
  const Session: TPhysicalTestSession; out Lease: IInterface);
begin
  if not DirectoryExists(FRecordDirectory) then
    raise Refused('TEST_RECORD_MISSING',
      'The fixed per-computer test record folder is missing; prepare the session before starting.');
  Lease := LockFile(RecordLockPath(FRecordDirectory, Session.SourceSHA256));
end;

procedure TPhysicalTestGuard.ReadBothUnlocked(const Session: TPhysicalTestSession;
  out Ledger: TPhysicalTestLedger);
var
  FixedRecord: TPhysicalTestLedger;
begin
  Ledger := LoadRecordForSession(LedgerPath(FSessionFileName), Session,
    'TEST_LEDGER_MISSING', 'TEST_LEDGER_INVALID', 'TEST_LEDGER_CHANGED',
    'TEST_SESSION_CHANGED');
  FixedRecord := LoadRecordForSession(
    RecordFilePath(FRecordDirectory, Session.SourceSHA256), Session,
    'TEST_RECORD_MISSING', 'TEST_RECORD_INVALID', 'TEST_RECORD_CHANGED',
    'TEST_RECORD_MISMATCH');
  if not SameLedger(Ledger, FixedRecord) then
    raise Refused('TEST_RECORD_MISMATCH',
      'The session ledger and the fixed per-computer record do not agree.');
end;

procedure TPhysicalTestGuard.WriteBoth(const Ledger: TPhysicalTestLedger);
begin
  WriteBothRecordFiles(FRecordDirectory, FSessionFileName, Ledger);
end;

procedure TPhysicalTestGuard.LoadLockedState(out Session: TPhysicalTestSession;
  out Ledger: TPhysicalTestLedger);
var
  Lease: IInterface;
begin
  Session := LoadPhysicalTestSession(FSessionFileName);
  ValidatePhysicalTestSessionTime(Session, FClock.NowUtc);
  ValidatePhysicalTestSessionExpected(Session, FExpected);
  if FMemoryUnresolved then
    raise Refused('TEST_OUTCOME_UNRESOLVED',
      'A previous test print has an unclear result; inspect it and do not retry.');
  try
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
      CheckPriorUnresolved(FRecordDirectory, Session);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE',
        'The local test ledger or fixed record could not be read.');
  end;
end;

procedure TPhysicalTestGuard.LoadSessionForConfirmation(
  out Session: TPhysicalTestSession);
begin
  Session := LoadPhysicalTestSession(FSessionFileName);
  ValidatePhysicalTestSessionStatic(Session);
  ValidatePhysicalTestSessionExpected(Session, FExpected);
end;

procedure TPhysicalTestGuard.CheckSession;
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  Lease: IInterface;
begin
  Session := LoadPhysicalTestSession(FSessionFileName);
  ValidatePhysicalTestSessionTime(Session, FClock.NowUtc);
  ValidatePhysicalTestSessionExpected(Session, FExpected);
  try
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
      CheckPriorUnresolved(FRecordDirectory, Session);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE',
        'The local test ledger or fixed record could not be read.');
  end;
end;

procedure TPhysicalTestGuard.CheckBinding(const QueueName, HostName: string;
  ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
var
  Session: TPhysicalTestSession;
begin
  CheckSession;
  Session := LoadPhysicalTestSession(FSessionFileName);
  ValidatePhysicalTestTarget(Session, QueueName, HostName, ProfileID,
    ProfileRevision, BindingHash);
end;

procedure TPhysicalTestGuard.CheckBeforeClaim;
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
begin
  LoadLockedState(Session, Ledger);
  if Ledger.Unresolved then
    raise Refused('TEST_OUTCOME_UNRESOLVED',
      'A previous test print has an unclear result; inspect it and do not retry.');
  if Ledger.SentLabels >= Session.MaxLabels then
    raise Refused('TEST_LABEL_LIMIT_REACHED', 'The maximum number of test labels has been sent.');
  if UnsentReservedCount(Ledger, '') <= 0 then
    raise Refused('TEST_NO_RESERVATION',
      'No test labels are reserved for this session; submit a request from test-mode Print Center first.');
end;

procedure TPhysicalTestGuard.CheckTarget(const QueueName: string;
  ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
begin
  LoadLockedState(Session, Ledger);
  if Ledger.Unresolved then
    raise Refused('TEST_OUTCOME_UNRESOLVED',
      'A previous test print has an unclear result; inspect it and do not retry.');
  if Ledger.SentLabels >= Session.MaxLabels then
    raise Refused('TEST_LABEL_LIMIT_REACHED', 'The maximum number of test labels has been sent.');
  ValidatePhysicalTestTarget(Session, QueueName, '', ProfileID,
    ProfileRevision, BindingHash);
end;

procedure TPhysicalTestGuard.CheckSubmission(const QueueName, HostName: string;
  ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string;
  LabelCount: Integer; const RequestUUID: string);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  ExcludeUUID: string;
  Reserved: Integer;
begin
  LoadLockedState(Session, Ledger);
  ValidatePhysicalTestTarget(Session, QueueName, HostName, ProfileID,
    ProfileRevision, BindingHash);
  if Ledger.Unresolved then
    raise Refused('TEST_OUTCOME_UNRESOLVED',
      'A previous test print has an unclear result; inspect it and do not retry.');
  ExcludeUUID := '';
  if Trim(RequestUUID) <> '' then
    ExcludeUUID := CanonicalPhysicalTestRequestUUID(RequestUUID);
  Reserved := UnsentReservedCount(Ledger, ExcludeUUID);
  if (LabelCount <= 0) or
     (Ledger.SentLabels + Reserved + LabelCount > Session.MaxLabels) then
    raise Refused('TEST_LABEL_LIMIT_REACHED',
      'The requested test labels exceed the session maximum or remaining allowance.');
end;

procedure TPhysicalTestGuard.ReserveSubmission(
  const Reservation: TPhysicalTestReservation);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  Lease: IInterface;
  Normalized: TPhysicalTestReservation;
  Index, I, J: Integer;
begin
  try
    LoadLockedState(Session, Ledger);
    if Ledger.Unresolved then
      raise Refused('TEST_OUTCOME_UNRESOLVED',
        'A previous test print has an unclear result; inspect it and do not retry.');
    Normalized := Default(TPhysicalTestReservation);
    Normalized.RequestUUID := CanonicalPhysicalTestRequestUUID(Reservation.RequestUUID);
    Normalized.Fingerprint := LowerCase(Trim(Reservation.Fingerprint));
    if not IsSHA256(Normalized.Fingerprint) then
      raise Refused('TEST_RESERVATION_INVALID', 'The reserved request fingerprint is invalid.');
    if (Reservation.DispatchID <= 0) or (Reservation.DispatchRevision <= 0) or
       (Reservation.ProfileID <= 0) or (Reservation.ProfileRevision <= 0) then
      raise Refused('TEST_RESERVATION_INVALID', 'The reserved request identity is incomplete.');
    Normalized.DispatchID := Reservation.DispatchID;
    Normalized.DispatchRevision := Reservation.DispatchRevision;
    Normalized.ProfileID := Reservation.ProfileID;
    Normalized.ProfileRevision := Reservation.ProfileRevision;
    Normalized.BindingHash := CanonicalBindingHash(Reservation.BindingHash);
    if (Normalized.BindingHash <> Session.BindingHash) or
       (Normalized.ProfileID <> Session.ProfileID) or
       (Normalized.ProfileRevision <> Session.ProfileRevision) then
      raise Refused('TEST_BINDING_MISMATCH',
        'The reserved request does not match the test session target.');
    Normalized.JobID := 0;
    if Length(Reservation.Labels) < 1 then
      raise Refused('TEST_RESERVATION_INVALID', 'A test reservation must contain at least one label.');
    SetLength(Normalized.Labels, Length(Reservation.Labels));
    for I := 0 to High(Reservation.Labels) do
    begin
      if (Reservation.Labels[I].LabelID <= 0) or
         (Reservation.Labels[I].CopyNumber <= 0) or
         Reservation.Labels[I].Sent then
        raise Refused('TEST_RESERVATION_INVALID', 'A reserved label identity is invalid.');
      for J := 0 to I - 1 do
        if (Normalized.Labels[J].LabelID = Reservation.Labels[I].LabelID) and
           (Normalized.Labels[J].CopyNumber = Reservation.Labels[I].CopyNumber) then
          raise Refused('TEST_RESERVATION_INVALID',
            'A test reservation contains a duplicate label copy.');
      Normalized.Labels[I].LabelID := Reservation.Labels[I].LabelID;
      Normalized.Labels[I].CopyNumber := Reservation.Labels[I].CopyNumber;
      Normalized.Labels[I].Sent := False;
    end;
    Index := -1;
    for I := 0 to High(Ledger.Reservations) do
      if SameText(Ledger.Reservations[I].RequestUUID, Normalized.RequestUUID) then
      begin
        Index := I;
        Break;
      end;
    if Index >= 0 then
    begin
      if (Ledger.Reservations[Index].Fingerprint <> Normalized.Fingerprint) or
         (Ledger.Reservations[Index].DispatchID <> Normalized.DispatchID) or
         (Ledger.Reservations[Index].DispatchRevision <> Normalized.DispatchRevision) or
         (Ledger.Reservations[Index].ProfileID <> Normalized.ProfileID) or
         (Ledger.Reservations[Index].ProfileRevision <> Normalized.ProfileRevision) or
         (Ledger.Reservations[Index].BindingHash <> Normalized.BindingHash) or
         (Length(Ledger.Reservations[Index].Labels) <> Length(Normalized.Labels)) then
        raise Refused('TEST_RESERVATION_MISMATCH',
          'A different request already uses the reserved request identity.');
      for I := 0 to High(Normalized.Labels) do
        if (Ledger.Reservations[Index].Labels[I].LabelID <> Normalized.Labels[I].LabelID) or
           (Ledger.Reservations[Index].Labels[I].CopyNumber <> Normalized.Labels[I].CopyNumber) then
          raise Refused('TEST_RESERVATION_MISMATCH',
            'A different request already uses the reserved request identity.');
      Exit;
    end;
    if Ledger.SentLabels + UnsentReservedCount(Ledger, '') +
       Length(Normalized.Labels) > Session.MaxLabels then
      raise Refused('TEST_LABEL_LIMIT_REACHED',
        'The reserved test labels exceed the session maximum or remaining allowance.');
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
      CheckPriorUnresolved(FRecordDirectory, Session);
      if Ledger.Unresolved then
        raise Refused('TEST_OUTCOME_UNRESOLVED',
          'A previous test print has an unclear result; inspect it and do not retry.');
      // Re-check under the lock so concurrent reservations cannot exceed the limit.
      Index := -1;
      for I := 0 to High(Ledger.Reservations) do
        if SameText(Ledger.Reservations[I].RequestUUID, Normalized.RequestUUID) then
        begin
          Index := I;
          Break;
        end;
      if Index >= 0 then
      begin
        if (Ledger.Reservations[Index].Fingerprint <> Normalized.Fingerprint) or
           (Ledger.Reservations[Index].DispatchID <> Normalized.DispatchID) or
           (Ledger.Reservations[Index].DispatchRevision <> Normalized.DispatchRevision) or
           (Ledger.Reservations[Index].ProfileID <> Normalized.ProfileID) or
           (Ledger.Reservations[Index].ProfileRevision <> Normalized.ProfileRevision) or
           (Ledger.Reservations[Index].BindingHash <> Normalized.BindingHash) or
           (Length(Ledger.Reservations[Index].Labels) <> Length(Normalized.Labels)) then
          raise Refused('TEST_RESERVATION_MISMATCH',
            'A different request already uses the reserved request identity.');
        for I := 0 to High(Normalized.Labels) do
          if (Ledger.Reservations[Index].Labels[I].LabelID <> Normalized.Labels[I].LabelID) or
             (Ledger.Reservations[Index].Labels[I].CopyNumber <> Normalized.Labels[I].CopyNumber) then
            raise Refused('TEST_RESERVATION_MISMATCH',
              'A different request already uses the reserved request identity.');
        Exit;
      end;
      if Ledger.SentLabels + UnsentReservedCount(Ledger, '') +
         Length(Normalized.Labels) > Session.MaxLabels then
        raise Refused('TEST_LABEL_LIMIT_REACHED',
          'The reserved test labels exceed the session maximum or remaining allowance.');
      SetLength(Ledger.Reservations, Length(Ledger.Reservations) + 1);
      Ledger.Reservations[High(Ledger.Reservations)] := Normalized;
      Ledger.LastDetail := 'RESERVED';
      WriteBoth(Ledger);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE', 'The test reservation could not be recorded.');
  end;
end;

procedure TPhysicalTestGuard.BindSubmission(const RequestUUID,
  Fingerprint: string; JobID: Int64);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  Lease: IInterface;
  UUID, FP: string;
  Index, I: Integer;
begin
  try
    LoadLockedState(Session, Ledger);
    if JobID <= 0 then
      raise Refused('TEST_RESERVATION_INVALID', 'A positive database job identity is required.');
    UUID := CanonicalPhysicalTestRequestUUID(RequestUUID);
    FP := LowerCase(Trim(Fingerprint));
    if not IsSHA256(FP) then
      raise Refused('TEST_RESERVATION_INVALID', 'The request fingerprint is invalid.');
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
      if Ledger.Unresolved then
        raise Refused('TEST_OUTCOME_UNRESOLVED',
          'A previous test print has an unclear result; inspect it and do not retry.');
      Index := -1;
      for I := 0 to High(Ledger.Reservations) do
        if SameText(Ledger.Reservations[I].RequestUUID, UUID) then
        begin
          Index := I;
          Break;
        end;
      if Index < 0 then
        raise Refused('TEST_RESERVATION_MISSING', 'The reserved request was not found.');
      if Ledger.Reservations[Index].Fingerprint <> FP then
        raise Refused('TEST_RESERVATION_MISMATCH', 'The reservation fingerprint does not match the request.');
      if Ledger.Reservations[Index].JobID <> 0 then
      begin
        if Ledger.Reservations[Index].JobID = JobID then Exit;
        raise Refused('TEST_RESERVATION_MISMATCH',
          'The reservation is already bound to a different database job.');
      end;
      for I := 0 to High(Ledger.Reservations) do
        if (I <> Index) and (Ledger.Reservations[I].JobID = JobID) then
          raise Refused('TEST_RESERVATION_MISMATCH',
            'The database job is already bound to a different reservation.');
      Ledger.Reservations[Index].JobID := JobID;
      Ledger.LastDetail := 'BOUND';
      WriteBoth(Ledger);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE', 'The test reservation could not be bound.');
  end;
end;

function FindReservedLabel(const Ledger: TPhysicalTestLedger;
  const Session: TPhysicalTestSession; const Target: TPhysicalTestAttemptTarget;
  RequireBinding: Boolean; out ReservationIndex, LabelIndex: Integer): Boolean;
var
  R, L: Integer;
begin
  ReservationIndex := -1;
  LabelIndex := -1;
  if Target.QueueName <> Session.QueueName then
    raise Refused('TEST_QUEUE_MISMATCH', 'The waiting label queue does not match the test session.');
  if Target.ProfileID <> Session.ProfileID then
    raise Refused('TEST_PROFILE_MISMATCH', 'The waiting label profile does not match the test session.');
  if Target.ProfileRevision <> Session.ProfileRevision then
    raise Refused('TEST_PROFILE_MISMATCH', 'The waiting label profile revision does not match the test session.');
  if RequireBinding and
     (CanonicalBindingHash(Target.BindingHash) <> Session.BindingHash) then
    raise Refused('TEST_BINDING_MISMATCH', 'The claimed printer binding does not match the test session.');
  Result := False;
  if (Target.JobID <= 0) or (Target.LabelID <= 0) or (Target.CopyNumber <= 0) or
     (Target.DispatchID <= 0) or (Target.DispatchRevision <= 0) then
    Exit;
  for R := 0 to High(Ledger.Reservations) do
  begin
    if (Ledger.Reservations[R].JobID <= 0) or
       (Ledger.Reservations[R].JobID <> Target.JobID) or
       (Ledger.Reservations[R].DispatchID <> Target.DispatchID) or
       (Ledger.Reservations[R].DispatchRevision <> Target.DispatchRevision) or
       (Ledger.Reservations[R].ProfileID <> Target.ProfileID) or
       (Ledger.Reservations[R].ProfileRevision <> Target.ProfileRevision) or
       (Ledger.Reservations[R].BindingHash <> Session.BindingHash) then
      Continue;
    for L := 0 to High(Ledger.Reservations[R].Labels) do
      if (Ledger.Reservations[R].Labels[L].LabelID = Target.LabelID) and
         (Ledger.Reservations[R].Labels[L].CopyNumber = Target.CopyNumber) and
         (not Ledger.Reservations[R].Labels[L].Sent) then
      begin
        ReservationIndex := R;
        LabelIndex := L;
        Exit(True);
      end;
  end;
end;

procedure TPhysicalTestGuard.CheckCandidateAttempt(
  const Target: TPhysicalTestAttemptTarget);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  R, L: Integer;
begin
  LoadLockedState(Session, Ledger);
  if Ledger.Unresolved then
    raise Refused('TEST_OUTCOME_UNRESOLVED',
      'A previous test print has an unclear result; inspect it and do not retry.');
  if Ledger.SentLabels >= Session.MaxLabels then
    raise Refused('TEST_LABEL_LIMIT_REACHED', 'The maximum number of test labels has been sent.');
  if not FindReservedLabel(Ledger, Session, Target, False, R, L) then
    raise Refused('TEST_UNRESERVED_LABEL',
      'A waiting label is not part of a reserved test print request; it was left unchanged.');
end;

procedure TPhysicalTestGuard.CheckClaimedAttempt(
  const Target: TPhysicalTestAttemptTarget);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  R, L: Integer;
begin
  LoadLockedState(Session, Ledger);
  if Ledger.Unresolved then
    raise Refused('TEST_OUTCOME_UNRESOLVED',
      'A previous test print has an unclear result; inspect it and do not retry.');
  if Ledger.SentLabels >= Session.MaxLabels then
    raise Refused('TEST_LABEL_LIMIT_REACHED', 'The maximum number of test labels has been sent.');
  if not FindReservedLabel(Ledger, Session, Target, True, R, L) then
    raise Refused('TEST_UNRESERVED_LABEL',
      'The claimed label is not part of a reserved test print request.');
end;

procedure TPhysicalTestGuard.BeginSend(const Target: TPhysicalTestAttemptTarget);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  Lease: IInterface;
  R, L: Integer;
begin
  try
    Session := LoadPhysicalTestSession(FSessionFileName);
    ValidatePhysicalTestSessionTime(Session, FClock.NowUtc);
    ValidatePhysicalTestSessionExpected(Session, FExpected);
    if FMemoryUnresolved then
      raise Refused('TEST_OUTCOME_UNRESOLVED',
        'A previous test print has an unclear result; inspect it and do not retry.');
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
      CheckPriorUnresolved(FRecordDirectory, Session);
      if Ledger.Unresolved then
        raise Refused('TEST_OUTCOME_UNRESOLVED',
          'A previous test print has an unclear result; inspect it and do not retry.');
      if Ledger.SentLabels >= Session.MaxLabels then
        raise Refused('TEST_LABEL_LIMIT_REACHED', 'The maximum number of test labels has been sent.');
      if not FindReservedLabel(Ledger, Session, Target, True, R, L) then
        raise Refused('TEST_UNRESERVED_LABEL',
          'The label was not reserved for this test print request.');
      if Target.AttemptID <= 0 then
        raise Refused('TEST_SESSION_INVALID', 'A positive attempt identity is required.');
      Ledger.Reservations[R].Labels[L].Sent := True;
      Inc(Ledger.SentLabels);
      Ledger.Unresolved := True;
      Ledger.LastAttemptID := Target.AttemptID;
      Ledger.LastDetail := 'SENDING';
      WriteBoth(Ledger);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do
    begin
      FMemoryUnresolved := True;
      raise;
    end;
    on E: Exception do
    begin
      FMemoryUnresolved := True;
      raise Refused('TEST_LEDGER_UNAVAILABLE',
        'The test ledger could not be updated before sending.');
    end;
  end;
end;

procedure TPhysicalTestGuard.ConfirmAccepted(AttemptID: Int64);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  Lease: IInterface;
begin
  try
    LoadSessionForConfirmation(Session);
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
      if (not Ledger.Unresolved) or (Ledger.LastAttemptID <> AttemptID) then
        raise Refused('TEST_LEDGER_STATE', 'The label ledger does not match the accepted test attempt.');
      Ledger.Unresolved := False;
      Ledger.LastDetail := 'ACCEPTED';
      WriteBoth(Ledger);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE',
        'The accepted test result could not be recorded.');
  end;
end;

procedure TPhysicalTestGuard.ConfirmUnknown(AttemptID: Int64;
  const Detail: string);
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  Lease: IInterface;
begin
  try
    LoadSessionForConfirmation(Session);
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
      if (not Ledger.Unresolved) or (Ledger.LastAttemptID <> AttemptID) then
        raise Refused('TEST_LEDGER_STATE', 'The label ledger does not match the unclear test attempt.');
      Ledger.LastDetail := 'UNKNOWN';
      if SanitizeLedgerDetail(Detail) <> '' then
        Ledger.LastDetail := Ledger.LastDetail + ':' + SanitizeLedgerDetail(Detail);
      WriteBoth(Ledger);
    finally
      Lease := nil;
    end;
  except
    on E: EPhysicalTestRefused do raise;
    on E: Exception do
      raise Refused('TEST_LEDGER_UNAVAILABLE',
        'The unclear test result could not be recorded.');
  end;
end;

function TPhysicalTestGuard.Status: TPhysicalTestStatus;
var
  Session: TPhysicalTestSession;
  Ledger: TPhysicalTestLedger;
  Lease: IInterface;
begin
  Result := Default(TPhysicalTestStatus);
  try
    Session := LoadPhysicalTestSession(FSessionFileName);
    ValidatePhysicalTestSessionTime(Session, FClock.NowUtc);
    ValidatePhysicalTestSessionExpected(Session, FExpected);
    Result.SessionValid := True;
    Result.MaxLabels := Session.MaxLabels;
    Result.SessionExpiresUtc := Session.ExpiresUtc;
    LockRecordForSession(Session, Lease);
    try
      ReadBothUnlocked(Session, Ledger);
    finally
      Lease := nil;
    end;
    Result.LedgerReady := True;
    Result.SentLabels := Ledger.SentLabels;
    Result.ReservedLabels := UnsentReservedCount(Ledger, '');
    Result.Unresolved := Ledger.Unresolved or FMemoryUnresolved;
    if FMemoryUnresolved then Result.Detail := 'TEST_OUTCOME_UNRESOLVED'
    else Result.Detail := Ledger.LastDetail;
  except
    on E: EPhysicalTestRefused do Result.Detail := E.Message;
    on E: Exception do Result.Detail := 'TEST_LEDGER_UNAVAILABLE: ' + E.Message;
  end;
end;

end.

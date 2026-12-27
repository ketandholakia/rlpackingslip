unit RL.PhysicalTestMode;

interface

uses
  System.SysUtils,
  RL.PrintBackend,
  RL.PrinterPlatform;

const
  PhysicalTestModeVersion = 1;
  PhysicalTestModeVersionNetwork = 2;
  PhysicalTestConnectionUsb = 'USB';
  PhysicalTestConnectionDirectNetwork = 'DIRECT_NETWORK';
  PhysicalTestRecordVersion = 2;
  PhysicalTestMaxSessionSeconds = 4 * 60 * 60;
  PhysicalTestMaxLabelsFirst = 1;
  PhysicalTestMaxLabelsSecond = 3;
  PhysicalTestMaxLabelsLimit = 3;
  PhysicalTestToleranceMm = 0.5;
  TrialDatabaseIdentity = '{CDE88CD4-6262-46FF-A57B-793CEBCEE119}';
  TrialDatabaseAlias = 'RL_TRIAL';

type
  EPhysicalTestRefused = class(Exception)
  private
    FCode: string;
  public
    constructor Create(const Code, Detail: string); reintroduce; overload;
    property Code: string read FCode;
  end;

  TPhysicalTestSession = record
    Version: Integer;
    DatabaseGuid: string;
    Host: string;
    QueueName: string;
    ProfileID: Int64;
    ProfileRevision: Integer;
    BindingHash: string;
    IssuedUtc: TDateTime;
    ExpiresUtc: TDateTime;
    MaxLabels: Integer;
    ConnectionType: string;
    PrinterAddress: string;
    SourceSHA256: string;
  end;

  TPhysicalTestExpected = record
    DatabaseGuid: string;
    DatabaseAlias: string;
    Host: string;
    QueueName: string;
    BindingHash: string;
    ProfileID: Int64;
    ProfileRevision: Integer;
  end;

  TPhysicalTestReservedLabel = record
    LabelID: Int64;
    CopyNumber: Integer;
    Sent: Boolean;
  end;

  TPhysicalTestReservation = record
    RequestUUID: string;
    Fingerprint: string;
    DispatchID: Int64;
    DispatchRevision: Integer;
    ProfileID: Int64;
    ProfileRevision: Integer;
    BindingHash: string;
    JobID: Int64;
    Labels: TArray<TPhysicalTestReservedLabel>;
  end;

  TPhysicalTestAttemptTarget = record
    AttemptID: Int64;
    JobID: Int64;
    LabelID: Int64;
    DispatchID: Int64;
    DispatchRevision: Integer;
    CopyNumber: Integer;
    ProfileID: Int64;
    ProfileRevision: Integer;
    QueueName: string;
    BindingHash: string;
  end;

  TPhysicalTestStatus = record
    LedgerReady: Boolean;
    SessionValid: Boolean;
    SessionExpiresUtc: TDateTime;
    SentLabels: Integer;
    ReservedLabels: Integer;
    MaxLabels: Integer;
    Unresolved: Boolean;
    Detail: string;
  end;

  IPhysicalTestGate = interface
    ['{B8C5E1D7-4A63-4E72-9C41-5F0A7D3B6E19}']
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
      LabelCount: Integer; const RequestUUID: string = '');
    procedure ReserveSubmission(const Reservation: TPhysicalTestReservation);
    procedure BindSubmission(const RequestUUID, Fingerprint: string; JobID: Int64);
    procedure CheckCandidateAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure CheckClaimedAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure BeginSend(const Target: TPhysicalTestAttemptTarget);
    procedure ConfirmAccepted(AttemptID: Int64);
    procedure ConfirmUnknown(AttemptID: Int64; const Detail: string);
    function Status: TPhysicalTestStatus;
  end;

function IsTrialDatabaseIdentity(const DatabaseGuid, DatabaseAlias: string): Boolean;
function CanonicalDatabaseIdentity(const Value: string): string;
function CanonicalBindingHash(const Value: string): string;
function CanonicalPhysicalTestRequestUUID(const Value: string): string;
function ValidPhysicalTestIdentityText(const Value: string; MaxLength: Integer): Boolean;
procedure ValidatePhysicalTestSessionStatic(const Session: TPhysicalTestSession);
procedure ValidatePhysicalTestSessionTime(const Session: TPhysicalTestSession;
  const NowUtc: TDateTime);
procedure ValidatePhysicalTestSessionExpected(const Session: TPhysicalTestSession;
  const Expected: TPhysicalTestExpected);
procedure ValidatePhysicalTestTarget(const Session: TPhysicalTestSession;
  const QueueName, HostName: string; ProfileID: Int64; ProfileRevision: Integer;
  const BindingHash: string);
function PrinterConnectionApprovalFromSession(
  const Session: TPhysicalTestSession): TPrinterConnectionApproval;
procedure RequireDirectNetworkSession(const Session: TPhysicalTestSession);
function PhysicalTestSessionLabelCapacity(const Session: TPhysicalTestSession;
  SentLabels: Integer): Integer;
function PhysicalTestNoticeText: string;

implementation

uses
  RL.FixedSlipModel;

constructor EPhysicalTestRefused.Create(const Code, Detail: string);
begin
  if Trim(Detail) = '' then inherited Create(Code)
  else inherited Create(Code + ': ' + Detail);
  FCode := Code;
end;

function IsTrialDatabaseIdentity(const DatabaseGuid, DatabaseAlias: string): Boolean;
begin
  Result := SameText(Trim(DatabaseAlias), TrialDatabaseAlias);
  if Result then Exit;
  try
    Result := SameText(CanonicalDatabaseIdentity(DatabaseGuid), TrialDatabaseIdentity);
  except
    on E: Exception do Result := False;
  end;
end;

function CanonicalDatabaseIdentity(const Value: string): string;
var
  Identity: TGUID;
  Text: string;
begin
  Text := Trim(Value);
  if Text = '' then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The database GUID is missing.');
  try
    Identity := StringToGUID(Text);
    Result := UpperCase(GUIDToString(Identity));
  except
    on E: Exception do
      raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The database GUID is invalid.');
  end;
  if IsEqualGUID(Identity, TGUID.Empty) then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The database GUID is empty.');
end;

function CanonicalBindingHash(const Value: string): string;
var
  Hash: string;
  C: Char;
begin
  Hash := LowerCase(Trim(Value));
  if Length(Hash) <> 64 then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The binding hash must be 64 hexadecimal characters.');
  for C in Hash do
    if not CharInSet(C, ['0'..'9', 'a'..'f']) then
      raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The binding hash must be 64 hexadecimal characters.');
  Result := Hash;
end;

function CanonicalPhysicalTestRequestUUID(const Value: string): string;
var
  Identity: TGUID;
  Text: string;
begin
  Text := UpperCase(Trim(Value));
  if (Length(Text) = 38) and (Text[1] = '{') and (Text[38] = '}') then
    Text := Copy(Text, 2, 36);
  if Length(Text) <> 36 then
    raise EPhysicalTestRefused.Create('TEST_RESERVATION_INVALID',
      'The reserved request UUID is invalid.');
  try
    Identity := StringToGUID('{' + Text + '}');
    Result := UpperCase(Copy(GUIDToString(Identity), 2, 36));
  except
    on E: Exception do
      raise EPhysicalTestRefused.Create('TEST_RESERVATION_INVALID',
        'The reserved request UUID is invalid.');
  end;
  if IsEqualGUID(Identity, TGUID.Empty) or (Result <> Text) then
    raise EPhysicalTestRefused.Create('TEST_RESERVATION_INVALID',
      'The reserved request UUID is invalid.');
end;

function ValidPhysicalTestIdentityText(const Value: string; MaxLength: Integer): Boolean;
var
  C: Char;
begin
  if (Value = '') or (Length(Value) > MaxLength) or (Trim(Value) <> Value) then
    Exit(False);
  for C in Value do
    if Ord(C) < 32 then Exit(False);
  Result := True;
end;

procedure ValidatePhysicalTestSessionStatic(const Session: TPhysicalTestSession);
var
  DatabaseGuid: string;
  SpanMs: Int64;
begin
  if Session.Version = PhysicalTestModeVersion then
  begin
    // Version 1 sessions carry no connection approval and stay USB-only; they
    // are never treated as approving a direct network connection.
    if (Session.ConnectionType <> '') or (Session.PrinterAddress <> '') then
      raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID',
        'A version 1 test session cannot carry a connection approval.');
  end
  else if Session.Version = PhysicalTestModeVersionNetwork then
  begin
    if Session.ConnectionType = PhysicalTestConnectionUsb then
    begin
      if Session.PrinterAddress <> '' then
        raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID',
          'A USB test session must not name a printer address.');
    end
    else if Session.ConnectionType = PhysicalTestConnectionDirectNetwork then
    begin
      if not IsValidIPv4Address(Session.PrinterAddress) then
        raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID',
          'The approved printer address must be an exact IPv4 address.');
    end
    else
      raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID',
        'The session connection type is unsupported.');
  end
  else
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session version is unsupported.');
  DatabaseGuid := CanonicalDatabaseIdentity(Session.DatabaseGuid);
  if DatabaseGuid <> Session.DatabaseGuid then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session database GUID is not canonical.');
  if IsTrialDatabaseIdentity(DatabaseGuid, '') then
    raise EPhysicalTestRefused.Create('TEST_TRIAL_DATABASE', 'The trial database is forbidden for test printing.');
  if not ValidPhysicalTestIdentityText(Session.Host, 255) then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session host is invalid.');
  if not ValidPhysicalTestIdentityText(Session.QueueName, 500) then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session queue is invalid.');
  if Session.ProfileID <= 0 then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session profile identity must be positive.');
  if Session.ProfileRevision <= 0 then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session profile revision must be positive.');
  if CanonicalBindingHash(Session.BindingHash) <> Session.BindingHash then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session binding hash is not canonical.');
  if not IsSHA256(Session.SourceSHA256) then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session file checksum is invalid.');
  if (Session.MaxLabels <> PhysicalTestMaxLabelsFirst) and
     (Session.MaxLabels <> PhysicalTestMaxLabelsSecond) then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID',
      'The session label maximum must be 1 for the first test or 3 for the second test.');
  if not ((Session.IssuedUtc >= EncodeDate(1, 1, 1)) and
          (Session.ExpiresUtc > Session.IssuedUtc)) then
    raise EPhysicalTestRefused.Create('TEST_SESSION_INVALID', 'The session issue or expiry time is invalid.');
  SpanMs := Round((Session.ExpiresUtc - Session.IssuedUtc) * MSecsPerDay);
  if (SpanMs <= 0) or (SpanMs > Int64(PhysicalTestMaxSessionSeconds) * 1000) then
    raise EPhysicalTestRefused.Create('TEST_SESSION_EXPIRY_TOO_LONG',
      'A test session may last at most 4 hours.');
end;

procedure ValidatePhysicalTestSessionTime(const Session: TPhysicalTestSession;
  const NowUtc: TDateTime);
begin
  ValidatePhysicalTestSessionStatic(Session);
  if NowUtc < Session.IssuedUtc then
    raise EPhysicalTestRefused.Create('TEST_SESSION_NOT_YET_VALID', 'The test session is not valid yet.');
  if NowUtc >= Session.ExpiresUtc then
    raise EPhysicalTestRefused.Create('TEST_SESSION_EXPIRED', 'The test session has expired.');
end;

procedure ValidatePhysicalTestSessionExpected(const Session: TPhysicalTestSession;
  const Expected: TPhysicalTestExpected);
var
  ExpectedGuid: string;
begin
  if IsTrialDatabaseIdentity(Expected.DatabaseGuid, Expected.DatabaseAlias) then
    raise EPhysicalTestRefused.Create('TEST_TRIAL_DATABASE', 'The trial database is forbidden for test printing.');
  ExpectedGuid := CanonicalDatabaseIdentity(Expected.DatabaseGuid);
  if not SameText(Session.DatabaseGuid, ExpectedGuid) then
    raise EPhysicalTestRefused.Create('TEST_DATABASE_MISMATCH',
      'The test session names a different database from the configured profile.');
  if (Expected.Host <> '') and (not SameText(Session.Host, Expected.Host)) then
    raise EPhysicalTestRefused.Create('TEST_HOST_MISMATCH', 'The test session host does not match the configured host.');
  if (Expected.QueueName <> '') and (Session.QueueName <> Expected.QueueName) then
    raise EPhysicalTestRefused.Create('TEST_QUEUE_MISMATCH', 'The test session queue does not match the expected queue.');
  if (Expected.BindingHash <> '') and
     (Session.BindingHash <> CanonicalBindingHash(Expected.BindingHash)) then
    raise EPhysicalTestRefused.Create('TEST_BINDING_MISMATCH', 'The test session binding does not match the expected binding.');
  if (Expected.ProfileID > 0) and (Session.ProfileID <> Expected.ProfileID) then
    raise EPhysicalTestRefused.Create('TEST_PROFILE_MISMATCH', 'The test session profile does not match the configured profile.');
  if (Expected.ProfileRevision > 0) and (Session.ProfileRevision <> Expected.ProfileRevision) then
    raise EPhysicalTestRefused.Create('TEST_PROFILE_MISMATCH', 'The test session profile revision does not match the configured profile.');
end;

procedure ValidatePhysicalTestTarget(const Session: TPhysicalTestSession;
  const QueueName, HostName: string; ProfileID: Int64; ProfileRevision: Integer;
  const BindingHash: string);
begin
  if (HostName <> '') and (not SameText(Session.Host, HostName)) then
    raise EPhysicalTestRefused.Create('TEST_HOST_MISMATCH', 'The actual host does not match the test session.');
  if Session.QueueName <> QueueName then
    raise EPhysicalTestRefused.Create('TEST_QUEUE_MISMATCH', 'The actual printer queue does not match the test session.');
  if Session.ProfileID <> ProfileID then
    raise EPhysicalTestRefused.Create('TEST_PROFILE_MISMATCH', 'The actual profile does not match the test session.');
  if Session.ProfileRevision <> ProfileRevision then
    raise EPhysicalTestRefused.Create('TEST_PROFILE_MISMATCH', 'The actual profile revision does not match the test session.');
  if Session.BindingHash <> CanonicalBindingHash(BindingHash) then
    raise EPhysicalTestRefused.Create('TEST_BINDING_MISMATCH', 'The actual printer binding does not match the test session.');
end;

function PrinterConnectionApprovalFromSession(
  const Session: TPhysicalTestSession): TPrinterConnectionApproval;
begin
  Result := Default(TPrinterConnectionApproval);
  Result.ConnectionType := pctUsb;
  Result.ApprovedAddress := '';
  if Session.Version = PhysicalTestModeVersionNetwork then
    if Session.ConnectionType = PhysicalTestConnectionDirectNetwork then
    begin
      Result.ConnectionType := pctDirectNetwork;
      Result.ApprovedAddress := Session.PrinterAddress;
    end;
end;

procedure RequireDirectNetworkSession(const Session: TPhysicalTestSession);
var
  Approval: TPrinterConnectionApproval;
begin
  Approval := PrinterConnectionApprovalFromSession(Session);
  if (Approval.ConnectionType <> pctDirectNetwork) or
     (not IsValidIPv4Address(Approval.ApprovedAddress)) then
    raise EPhysicalTestRefused.Create('TEST_CONNECTION_NOT_APPROVED',
      'This test session does not approve direct network printing; issue a new ' +
      'session with the approved connection type and exact printer address.');
end;

function PhysicalTestSessionLabelCapacity(const Session: TPhysicalTestSession;
  SentLabels: Integer): Integer;
begin
  Result := Session.MaxLabels - SentLabels;
  if Result < 0 then Result := 0;
end;

function PhysicalTestNoticeText: string;
begin
  Result := 'TEST PRINTING';
end;

end.

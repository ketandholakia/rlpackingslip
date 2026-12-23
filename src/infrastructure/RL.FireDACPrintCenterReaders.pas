unit RL.FireDACPrintCenterReaders;

interface

uses
  RL.DatabaseConnections,
  RL.PrintCenterModels,
  RL.PrintCenterQueue;

function CreateFireDACPrintCenterQueueRepository(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintCenterQueueRepository;

function CreateFireDACPrintCenterBindingReader(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintCenterBindingReader;

implementation

uses
  System.SysUtils,
  System.Classes,
  Data.DB,
  FireDAC.Comp.Client,
  FireDAC.Stan.Error,
  FireDAC.Stan.Option,
  FireDAC.Stan.Param,
  RL.FireDACConnector,
  RL.MigrationManifest,
  RL.PrintRequestTypes;

type
  IPrintCenterReadTransaction = interface
    ['{9A43D6E1-6B7C-4A2F-9D6E-4C1B8A7F2E35}']
    procedure Run(const Work: TProc<TFDConnection>);
  end;

  TPrintCenterReadSession = class(TFireDACSession, IPrintCenterReadTransaction)
  public
    procedure Run(const Work: TProc<TFDConnection>);
  end;

  TPrintCenterReadConnector = class(TFireDACConnector)
  public
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection; override;
  end;

  TPrintCenterFireDACReaders = class(TInterfacedObject,
    IPrintCenterQueueRepository, IPrintCenterBindingReader)
  private
    FConnections: IDatabaseConnectionFactory;
    procedure Run(const Work: TProc<TFDConnection>);
    function ListJobsInTransaction(Connection: TFDConnection;
      const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function ReadJobDetailInTransaction(Connection: TFDConnection;
      JobID, AfterAttempt, MaxRows: Integer): TPrintCenterQueueDetail;
    function ListBindingsInTransaction(Connection: TFDConnection;
      IncludeInactive: Boolean; const AfterHash: string;
      MaxRows: Integer): TPrintCenterBindingPage;
    function ReadBindingInTransaction(Connection: TFDConnection;
      const BindingHash: string): TPrintCenterBindingRead;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function ListJobs(const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function ReadJobDetail(JobID, AfterAttempt, MaxRows: Integer):
      TPrintCenterQueueDetail;
    function ListBindings(IncludeInactive: Boolean; const AfterHash: string;
      MaxRows: Integer): TPrintCenterBindingPage;
    function ReadBinding(const BindingHash: string): TPrintCenterBindingRead;
  end;

function NormalizeHash(const Value: string): string;
begin
  Result := LowerCase(Trim(Value));
end;

function IsHexHash(const Value: string): Boolean;
var
  C: Char;
begin
  Result := Length(Value) = 64;
  if not Result then Exit;
  for C in Value do
    if not CharInSet(C, ['0'..'9', 'a'..'f']) then Exit(False);
end;

function QueueStateDisplay(const StateCode: string): string;
begin
  if StateCode = 'PREPARED' then Result := 'Prepared'
  else if StateCode = 'PROCESSING' then Result := 'Processing'
  else if StateCode = 'SUBMITTED' then Result := 'Submitted'
  else if StateCode = 'FAILED_SAFE' then Result := 'Failed safely'
  else if StateCode = 'UNKNOWN' then Result := 'Unknown'
  else if StateCode = 'CANCELLED' then Result := 'Cancelled'
  else if StateCode = 'PHYSICALLY_CONFIRMED' then Result := 'Physically confirmed'
  else if StateCode = 'RECOVERY_REQUIRED' then Result := 'Recovery required'
  else if StateCode = 'NO_ATTEMPTS' then Result := 'No attempts'
  else if Trim(StateCode) = '' then Result := 'Unavailable'
  else Result := StateCode;
end;

procedure BindNullableTimestamp(Param: TFDParam; Present: Boolean;
  const Value: TDateTime);
begin
  Param.DataType := ftDateTime;
  if Present then
    Param.AsDateTime := Value
  else
  begin
    Param.Clear;
    Param.Bound := True;
  end;
end;

function ReadText(Query: TFDQuery; const FieldName: string): string;
var
  Field: TField;
begin
  Field := Query.FieldByName(FieldName);
  if Field.IsNull then Result := ''
  else Result := Field.AsWideString;
end;

function ReadInt64(Query: TFDQuery; const FieldName: string): Int64;
var
  Field: TField;
begin
  Field := Query.FieldByName(FieldName);
  if Field.IsNull then Result := 0
  else Result := Field.AsLargeInt;
end;

function ReadInteger(Query: TFDQuery; const FieldName: string): Integer;
var
  Field: TField;
begin
  Field := Query.FieldByName(FieldName);
  if Field.IsNull then Result := 0
  else Result := Field.AsInteger;
end;

function ReadBoolean(Query: TFDQuery; const FieldName: string): Boolean;
var
  Field: TField;
begin
  Field := Query.FieldByName(FieldName);
  Result := (not Field.IsNull) and (Field.AsInteger = 1);
end;

function ReadDateTime(Query: TFDQuery; const FieldName: string;
  out Present: Boolean): TDateTime;
var
  Field: TField;
begin
  Field := Query.FieldByName(FieldName);
  Present := not Field.IsNull;
  if Present then Result := Field.AsDateTime
  else Result := 0;
end;

function IsDeniedDatabaseError(E: EFDDBEngineException): Boolean;
var
  I: Integer;
begin
  Result := False;
  for I := 0 to E.ErrorCount - 1 do
    case E.Errors[I].ErrorCode of
      335544352, 335544517: Exit(True);
    end;
end;

procedure TPrintCenterReadSession.Run(const Work: TProc<TFDConnection>);
begin
  if FConnection.InTransaction then
    raise EDatabaseConnection.Create('The Print Center read session already has an active transaction.');
  // Firebird 5 invoker actor helpers use SELECT WITH LOCK, which Firebird
  // rejects in a read-only transaction. This session always rolls back.
  FConnection.TxOptions.ReadOnly := False;
  FConnection.TxOptions.AutoCommit := False;
  FConnection.TxOptions.AutoStart := False;
  FConnection.TxOptions.AutoStop := False;
  FConnection.TxOptions.EnableNested := False;
  FConnection.TxOptions.Isolation := xiReadCommitted;
  FConnection.TxOptions.Params.Text := 'nowait';
  FConnection.StartTransaction;
  try
    Work(FConnection);
    if FConnection.InTransaction then FConnection.Rollback;
  except
    try
      if FConnection.InTransaction then FConnection.Rollback;
    except
      // The connection is discarded after a failed transaction.
    end;
    raise;
  end;
end;

function TPrintCenterReadConnector.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
var
  Connection: TFDConnection;
begin
  if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
    raise EDatabaseConnection.Create('A Print Center reader profile requires an operator or supervisor role.');
  Connection := OpenVerifiedTransport(Profile, Credential, False);
  try
    Result := TPrintCenterReadSession.Create(Connection, Self);
  except
    Connection.Free;
    raise;
  end;
end;

function BuildReadConnections(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IDatabaseConnectionFactory;
var
  Connector: IDatabaseConnector;
begin
  ValidateDatabaseProfile(Profile);
  if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
    raise EDatabaseConnection.Create('A Print Center reader profile requires an operator or supervisor role.');
  Connector := TPrintCenterReadConnector.Create(Profile.VendorLibraryPath);
  Result := TVerifiedDatabaseConnectionFactory.Create(Profile,
    CurrentMigrationManifest, Credentials, Connector);
end;

function CreateFireDACPrintCenterQueueRepository(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintCenterQueueRepository;
begin
  Result := TPrintCenterFireDACReaders.Create(BuildReadConnections(Profile, Credentials));
end;

function CreateFireDACPrintCenterBindingReader(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IPrintCenterBindingReader;
begin
  Result := TPrintCenterFireDACReaders.Create(BuildReadConnections(Profile, Credentials));
end;

constructor TPrintCenterFireDACReaders.Create(
  const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

procedure TPrintCenterFireDACReaders.Run(const Work: TProc<TFDConnection>);
var
  Connection: IDatabaseConnection;
  Transaction: IPrintCenterReadTransaction;
begin
  Connection := FConnections.OpenConnection;
  if not Supports(Connection, IPrintCenterReadTransaction, Transaction) then
    raise EDatabaseConnection.Create('The verified session does not expose a Print Center read transaction.');
  Transaction.Run(Work);
end;

function TPrintCenterFireDACReaders.ListJobs(
  const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
var
  ResultPage: TPrintCenterQueuePage;
begin
  ResultPage := Default(TPrintCenterQueuePage);
  try
    Run(
      procedure(Connection: TFDConnection)
      begin
        ResultPage := ListJobsInTransaction(Connection, Filter);
      end);
    Result := ResultPage;
  except
    on E: EFDDBEngineException do
    begin
      Result := Default(TPrintCenterQueuePage);
      if IsDeniedDatabaseError(E) then
      begin
        Result.Outcome := pqoPermissionDenied;
        Result.Detail := 'Protected queue list denied for this account.';
      end
      else
      begin
        Result.Outcome := pqoDatabaseUnavailable;
        Result.Detail := 'Protected queue list could not be read.';
      end;
    end;
    on E: Exception do
    begin
      Result := Default(TPrintCenterQueuePage);
      Result.Outcome := pqoDatabaseUnavailable;
      Result.Detail := 'Protected queue list could not be read.';
    end;
  end;
end;

function TPrintCenterFireDACReaders.ListJobsInTransaction(
  Connection: TFDConnection; const Filter: TPrintCenterQueueFilter):
  TPrintCenterQueuePage;
var
  Query: TFDQuery;
  Job: TPrintCenterQueueJob;
  Count: Integer;
  MaxRows: Integer;
  Present: Boolean;
begin
  Result := Default(TPrintCenterQueuePage);
  MaxRows := Filter.MaxRows;
  if MaxRows = 0 then MaxRows := PrintCenterMaxQueueRows;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.FetchOptions.Mode := fmOnDemand;
    Query.SQL.Text := 'select * from RL_PRINT_QUEUE_LIST_V1(:P_JOB,:P_DISPATCH_NO,' +
      ':P_REQUEST_UUID,:P_FROM_UTC,:P_TO_UTC,:P_STATE,:P_RECOVERY,:P_REQUESTER,' +
      ':P_AFTER_JOB,:P_MAX_ROWS)';
    Query.ParamByName('P_JOB').AsLargeInt := Filter.JobID;
    Query.ParamByName('P_DISPATCH_NO').AsWideString := Trim(Filter.DispatchNumber);
    Query.ParamByName('P_REQUEST_UUID').AsString := UpperCase(Trim(Filter.RequestUUID));
    BindNullableTimestamp(Query.ParamByName('P_FROM_UTC'), Filter.HasFromDate, Filter.FromDate);
    BindNullableTimestamp(Query.ParamByName('P_TO_UTC'), Filter.HasToDate, Filter.ToDate);
    Query.ParamByName('P_STATE').AsString := UpperCase(Trim(Filter.Status));
    Query.ParamByName('P_RECOVERY').AsSmallInt := Ord(Filter.RecoveryRequiredOnly);
    Query.ParamByName('P_REQUESTER').AsWideString := Trim(Filter.Requester);
    Query.ParamByName('P_AFTER_JOB').AsLargeInt := Filter.AfterID;
    Query.ParamByName('P_MAX_ROWS').AsInteger := MaxRows;
    Query.Open;
    Count := 0;
    while not Query.Eof do
    begin
      if Count >= MaxRows then
      begin
        Result.Outcome := pqoContractGap;
        Result.Detail := 'Protected queue reader returned an oversized page.';
        SetLength(Result.Jobs, 0);
        Exit;
      end;
      Job := Default(TPrintCenterQueueJob);
      Job.Known := True;
      Job.JobID := ReadInt64(Query, 'JOB_ID');
      Job.RequestUUID := Trim(ReadText(Query, 'REQUEST_UUID'));
      Job.DispatchID := ReadInt64(Query, 'DISPATCH_ID');
      Job.DispatchNumber := ReadText(Query, 'DISPATCH_NUMBER');
      Job.DispatchRevision := ReadInteger(Query, 'DISPATCH_REVISION');
      Job.CustomerID := ReadInt64(Query, 'CUSTOMER_ID');
      Job.CustomerCode := ReadText(Query, 'CUSTOMER_CODE');
      Job.CustomerName := ReadText(Query, 'CUSTOMER_NAME');
      Job.RequestedUTC := ReadDateTime(Query, 'REQUESTED_UTC', Present);
      Job.RequesterID := ReadInt64(Query, 'REQUESTER_ID');
      Job.RequestedBy := ReadText(Query, 'REQUESTER_LOGIN');
      Job.RequestType := ReadText(Query, 'REQUEST_TYPE');
      Job.IsReplacement := ReadBoolean(Query, 'IS_REPLACEMENT');
      Job.ReplacementCount := ReadInteger(Query, 'REPLACEMENT_COUNT');
      Job.FirstPriorAttemptID := ReadInt64(Query, 'FIRST_PRIOR_ATTEMPT_ID');
      Job.LabelCount := ReadInteger(Query, 'REQUESTED_LABEL_COUNT');
      Job.CopyCount := ReadInteger(Query, 'EXPANDED_COPY_COUNT');
      Job.PreparedCount := ReadInteger(Query, 'PREPARED_COUNT');
      Job.ProcessingCount := ReadInteger(Query, 'PROCESSING_COUNT');
      Job.PendingCount := Job.PreparedCount + Job.ProcessingCount;
      Job.SubmittedCount := ReadInteger(Query, 'SUBMITTED_COUNT');
      Job.FailedSafeCount := ReadInteger(Query, 'FAILED_SAFE_COUNT');
      Job.UnknownCount := ReadInteger(Query, 'UNKNOWN_COUNT');
      Job.CancelledCount := ReadInteger(Query, 'CANCELLED_COUNT');
      Job.ConfirmedPhysicalCount := ReadInteger(Query, 'CONFIRMED_PHYSICAL_COUNT');
      Job.RecoveryRequired := ReadBoolean(Query, 'RECOVERY_REQUIRED');
      Job.OnHold := ReadBoolean(Query, 'ON_HOLD');
      Job.FailureCode := ReadText(Query, 'FAILURE_CODE');
      Job.FailureReason := ReadText(Query, 'FAILURE_REASON');
      Job.FailureReasonKnown := Trim(Job.FailureReason) <> '';
      Job.QueueState := ReadText(Query, 'QUEUE_STATE');
      Job.CurrentStatus := QueueStateDisplay(Job.QueueState);
      Job.LastActivityUTC := ReadDateTime(Query, 'LAST_ACTIVITY_UTC', Present);
      Job.MetadataUnavailable := False;
      SetLength(Result.Jobs, Count + 1);
      Result.Jobs[Count] := Job;
      Inc(Count);
      Query.Next;
    end;
    Result.Outcome := pqoSuccess;
    Result.HasMore := Length(Result.Jobs) >= MaxRows;
    if Length(Result.Jobs) > 0 then
      Result.NextCursor := Result.Jobs[High(Result.Jobs)].JobID;
  finally
    Query.Free;
  end;
end;

function TPrintCenterFireDACReaders.ReadJobDetail(JobID, AfterAttempt,
  MaxRows: Integer): TPrintCenterQueueDetail;
var
  Detail: TPrintCenterQueueDetail;
begin
  Detail := Default(TPrintCenterQueueDetail);
  try
    Run(
      procedure(Connection: TFDConnection)
      begin
        Detail := ReadJobDetailInTransaction(Connection, JobID, AfterAttempt, MaxRows);
      end);
    Result := Detail;
  except
    on E: EFDDBEngineException do
    begin
      Result := Default(TPrintCenterQueueDetail);
      if IsDeniedDatabaseError(E) then
      begin
        Result.Outcome := pqoPermissionDenied;
        Result.Detail := 'Protected job detail denied for this account.';
      end
      else
      begin
        Result.Outcome := pqoDatabaseUnavailable;
        Result.Detail := 'Protected job detail could not be read.';
      end;
    end;
    on E: Exception do
    begin
      Result := Default(TPrintCenterQueueDetail);
      Result.Outcome := pqoDatabaseUnavailable;
      Result.Detail := 'Protected job detail could not be read.';
    end;
  end;
end;

function TPrintCenterFireDACReaders.ReadJobDetailInTransaction(
  Connection: TFDConnection; JobID, AfterAttempt, MaxRows: Integer):
  TPrintCenterQueueDetail;
var
  Header, Query: TFDQuery;
  Job: TPrintCenterQueueJob;
  Attempt: TPrintCenterQueueAttempt;
  CopyStatus: TPrintCopyStatus;
  Present: Boolean;
  Count: Integer;
begin
  Result := Default(TPrintCenterQueueDetail);
  if MaxRows < 1 then MaxRows := PrintCenterMaxQueueRows;
  if MaxRows > PrintCenterMaxQueueRows then MaxRows := PrintCenterMaxQueueRows;
  Header := TFDQuery.Create(nil);
  Query := nil;
  try
    Header.Connection := Connection;
    Header.FetchOptions.Mode := fmOnDemand;
    Header.SQL.Text := 'select * from RL_PRINT_QUEUE_LIST_V1(:P_JOB,'''','''',' +
      'cast(null as timestamp),cast(null as timestamp),'''',0,'''',0,1)';
    Header.ParamByName('P_JOB').AsLargeInt := JobID;
    Header.Open;
    if Header.Eof then
    begin
      Result.Outcome := pqoSuccess;
      Result.Job.JobID := JobID;
      Result.Job.Known := False;
      Result.Detail := 'Job not found or not visible to this account.';
      Exit;
    end;
    Job := Default(TPrintCenterQueueJob);
    Job.Known := True;
    Job.JobID := ReadInt64(Header, 'JOB_ID');
    Job.RequestUUID := Trim(ReadText(Header, 'REQUEST_UUID'));
    Job.DispatchID := ReadInt64(Header, 'DISPATCH_ID');
    Job.DispatchNumber := ReadText(Header, 'DISPATCH_NUMBER');
    Job.DispatchRevision := ReadInteger(Header, 'DISPATCH_REVISION');
    Job.CustomerID := ReadInt64(Header, 'CUSTOMER_ID');
    Job.CustomerCode := ReadText(Header, 'CUSTOMER_CODE');
    Job.CustomerName := ReadText(Header, 'CUSTOMER_NAME');
    Job.RequestedUTC := ReadDateTime(Header, 'REQUESTED_UTC', Present);
    Job.RequesterID := ReadInt64(Header, 'REQUESTER_ID');
    Job.RequestedBy := ReadText(Header, 'REQUESTER_LOGIN');
    Job.RequestType := ReadText(Header, 'REQUEST_TYPE');
    Job.IsReplacement := ReadBoolean(Header, 'IS_REPLACEMENT');
    Job.ReplacementCount := ReadInteger(Header, 'REPLACEMENT_COUNT');
    Job.FirstPriorAttemptID := ReadInt64(Header, 'FIRST_PRIOR_ATTEMPT_ID');
    Job.LabelCount := ReadInteger(Header, 'REQUESTED_LABEL_COUNT');
    Job.CopyCount := ReadInteger(Header, 'EXPANDED_COPY_COUNT');
    Job.PreparedCount := ReadInteger(Header, 'PREPARED_COUNT');
    Job.ProcessingCount := ReadInteger(Header, 'PROCESSING_COUNT');
    Job.PendingCount := Job.PreparedCount + Job.ProcessingCount;
    Job.SubmittedCount := ReadInteger(Header, 'SUBMITTED_COUNT');
    Job.FailedSafeCount := ReadInteger(Header, 'FAILED_SAFE_COUNT');
    Job.UnknownCount := ReadInteger(Header, 'UNKNOWN_COUNT');
    Job.CancelledCount := ReadInteger(Header, 'CANCELLED_COUNT');
    Job.ConfirmedPhysicalCount := ReadInteger(Header, 'CONFIRMED_PHYSICAL_COUNT');
    Job.RecoveryRequired := ReadBoolean(Header, 'RECOVERY_REQUIRED');
    Job.OnHold := ReadBoolean(Header, 'ON_HOLD');
    Job.FailureCode := ReadText(Header, 'FAILURE_CODE');
    Job.FailureReason := ReadText(Header, 'FAILURE_REASON');
    Job.FailureReasonKnown := Trim(Job.FailureReason) <> '';
    Job.QueueState := ReadText(Header, 'QUEUE_STATE');
    Job.CurrentStatus := QueueStateDisplay(Job.QueueState);
    Job.LastActivityUTC := ReadDateTime(Header, 'LAST_ACTIVITY_UTC', Present);
    Job.MetadataUnavailable := False;
    Result.Job := Job;
    Header.Close;

    Query := TFDQuery.Create(nil);
    Query.Connection := Connection;
    Query.FetchOptions.Mode := fmOnDemand;
    Query.SQL.Text := 'select * from RL_PRINT_JOB_ATTEMPTS_V1(:P_JOB,:P_AFTER_ATTEMPT,:P_MAX_ROWS)';
    Query.ParamByName('P_JOB').AsLargeInt := JobID;
    Query.ParamByName('P_AFTER_ATTEMPT').AsLargeInt := AfterAttempt;
    Query.ParamByName('P_MAX_ROWS').AsInteger := MaxRows;
    Query.Open;
    Count := 0;
    while not Query.Eof do
    begin
      if Count >= MaxRows then
      begin
        Result.Outcome := pqoContractGap;
        Result.Detail := 'Protected job detail returned an oversized attempt page.';
        SetLength(Result.Attempts, 0);
        Exit;
      end;
      Attempt := Default(TPrintCenterQueueAttempt);
      Attempt.AttemptID := ReadInt64(Query, 'ATTEMPT_ID');
      Attempt.JobID := ReadInt64(Query, 'JOB_ID');
      Attempt.JobItemID := ReadInt64(Query, 'JOB_ITEM_ID');
      Attempt.LabelID := ReadInt64(Query, 'LABEL_ID');
      Attempt.CopyNumber := ReadInteger(Query, 'COPY_NO');
      Attempt.AttemptNumber := ReadInteger(Query, 'ATTEMPT_NO');
      Attempt.Outcome := ReadText(Query, 'STATE_CODE');
      Attempt.Disposition := ReadText(Query, 'DECISION_DISPOSITION');
      Attempt.DecisionReason := ReadText(Query, 'DECISION_REASON');
      Attempt.ErrorReason := ReadText(Query, 'ERROR_TEXT');
      if Trim(Attempt.ErrorReason) = '' then
        Attempt.ErrorReason := Attempt.DecisionReason;
      Attempt.ErrorReasonKnown := True;
      if Trim(Attempt.ErrorReason) = '' then
        Attempt.ErrorReason := 'No failure/decision reason recorded for this attempt.';
      Attempt.PriorID := ReadInt64(Query, 'PRIOR_ATTEMPT_ID');
      Attempt.IsReplacement := ReadBoolean(Query, 'IS_REPLACEMENT');
      Attempt.ConfirmedPhysical := ReadBoolean(Query, 'CONFIRMED_PHYSICAL');
      Attempt.VoidWaste := ReadBoolean(Query, 'VOID_WASTE');
      Attempt.ObservationCount := ReadInteger(Query, 'OBSERVATION_COUNT');
      Attempt.LastObservationEvent := ReadText(Query, 'LAST_OBSERVATION_EVENT');
      Attempt.LastObservationReason := ReadText(Query, 'LAST_OBSERVATION_REASON');
      Attempt.HasLastObservationUTC := not Query.FieldByName('LAST_OBSERVATION_UTC').IsNull;
      if Attempt.HasLastObservationUTC then
        Attempt.LastObservationUTC := Query.FieldByName('LAST_OBSERVATION_UTC').AsDateTime;
      Attempt.RecoveryRequired := ReadBoolean(Query, 'RECOVERY_REQUIRED');
      Attempt.DocumentTag := ReadText(Query, 'DOCUMENT_TAG');
      Attempt.QueueName := ReadText(Query, 'QUEUE_NAME');
      Attempt.SpoolID := ReadInt64(Query, 'SPOOL_ID');
      Attempt.ByteCount := ReadInt64(Query, 'BYTE_COUNT');
      Attempt.UpdatedUTC := Query.FieldByName('UPDATED_UTC').AsDateTime;
      Attempt.OnHold := Job.OnHold;
      CopyStatus := Default(TPrintCopyStatus);
      CopyStatus.JobID := Attempt.JobID;
      CopyStatus.LabelID := Attempt.LabelID;
      CopyStatus.CopyNumber := Attempt.CopyNumber;
      CopyStatus.AttemptID := Attempt.AttemptID;
      CopyStatus.PriorID := Attempt.PriorID;
      CopyStatus.Outcome := Attempt.Outcome;
      CopyStatus.Disposition := Attempt.Disposition;
      CopyStatus.OnHold := Attempt.OnHold;
      CopyStatus.UpdatedUTC := Attempt.UpdatedUTC;
      Attempt.Status := QueueStatusFromCopyStatus(CopyStatus);
      if Trim(Result.Job.QueueName) = '' then
        Result.Job.QueueName := Attempt.QueueName;
      SetLength(Result.Attempts, Count + 1);
      Result.Attempts[Count] := Attempt;
      Inc(Count);
      Query.Next;
    end;
    Result.Outcome := pqoSuccess;
    if Result.Job.ConfirmedPhysicalCount > 0 then
      Result.Detail := Format('Loaded job %d with %d attempt row(s); physical confirmation is an explicit observation, separate from spool state.',
        [JobID, Count])
    else
      Result.Detail := Format('Loaded job %d with %d attempt row(s).', [JobID, Count]);
  finally
    Query.Free;
    Header.Free;
  end;
end;

function TPrintCenterFireDACReaders.ListBindings(IncludeInactive: Boolean;
  const AfterHash: string; MaxRows: Integer): TPrintCenterBindingPage;
var
  Page: TPrintCenterBindingPage;
begin
  Page := Default(TPrintCenterBindingPage);
  try
    Run(
      procedure(Connection: TFDConnection)
      begin
        Page := ListBindingsInTransaction(Connection, IncludeInactive, AfterHash, MaxRows);
      end);
    Result := Page;
  except
    on E: EFDDBEngineException do
    begin
      Result := Default(TPrintCenterBindingPage);
      if IsDeniedDatabaseError(E) then
      begin
        Result.Outcome := pboPermissionDenied;
        Result.Detail := 'Protected binding discovery denied for this account.';
      end
      else
      begin
        Result.Outcome := pboDatabaseUnavailable;
        Result.Detail := 'Protected binding discovery could not be read.';
      end;
    end;
    on E: Exception do
    begin
      Result := Default(TPrintCenterBindingPage);
      Result.Outcome := pboDatabaseUnavailable;
      Result.Detail := 'Protected binding discovery could not be read.';
    end;
  end;
end;

function TPrintCenterFireDACReaders.ListBindingsInTransaction(
  Connection: TFDConnection; IncludeInactive: Boolean; const AfterHash: string;
  MaxRows: Integer): TPrintCenterBindingPage;
var
  Query: TFDQuery;
  Item: TPrintCenterBindingRecord;
  Count, EffectiveMax: Integer;
  Present: Boolean;
begin
  Result := Default(TPrintCenterBindingPage);
  EffectiveMax := MaxRows;
  if EffectiveMax < 1 then EffectiveMax := PrintCenterMaxQueueRows;
  if EffectiveMax > PrintCenterMaxQueueRows then EffectiveMax := PrintCenterMaxQueueRows;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.FetchOptions.Mode := fmOnDemand;
    Query.SQL.Text := 'select * from RL_LIST_PRINT_BINDINGS_V1(:P_INCLUDE_INACTIVE,' +
      ':P_AFTER_HASH,:P_MAX_ROWS)';
    Query.ParamByName('P_INCLUDE_INACTIVE').AsSmallInt := Ord(IncludeInactive);
    Query.ParamByName('P_AFTER_HASH').AsString := NormalizeHash(AfterHash);
    Query.ParamByName('P_MAX_ROWS').AsInteger := EffectiveMax;
    Query.Open;
    Count := 0;
    while not Query.Eof do
    begin
      if Count >= EffectiveMax then
      begin
        Result.Outcome := pboContractGap;
        Result.Detail := 'Protected binding reader returned an oversized page.';
        SetLength(Result.Items, 0);
        Exit;
      end;
      Item := EmptyPrintCenterBindingRecord;
      Item.BindingHash := NormalizeHash(ReadText(Query, 'BINDING_HASH'));
      Item.ContextID := ReadInt64(Query, 'CONTEXT_ID');
      Item.ProfileID := ReadInt64(Query, 'PROFILE_ID');
      Item.ProfileRevision := ReadInteger(Query, 'PROFILE_REVISION');
      Item.ProfileHash := NormalizeHash(ReadText(Query, 'PROFILE_HASH'));
      Item.ProfileName := ReadText(Query, 'PROFILE_NAME');
      Item.QueueName := ReadText(Query, 'QUEUE_NAME');
      Item.StockIdentity := ReadInt64(Query, 'STOCK_IDENTITY');
      Item.StockRevision := ReadInteger(Query, 'STOCK_REVISION');
      Item.Active := ReadBoolean(Query, 'ACTIVE');
      Item.Revoked := ReadBoolean(Query, 'REVOKED');
      Item.QualificationState := ReadText(Query, 'QUALIFICATION_STATE');
      Item.ApprovalStatus := ReadText(Query, 'APPROVAL_STATUS');
      Item.ApprovedUTC := ReadDateTime(Query, 'APPROVED_UTC', Present);
      if not IsHexHash(Item.BindingHash) then
      begin
        Result.Outcome := pboContractGap;
        Result.Detail := 'Protected binding reader returned an invalid binding identity.';
        SetLength(Result.Items, 0);
        Exit;
      end;
      SetLength(Result.Items, Count + 1);
      Result.Items[Count] := Item;
      Inc(Count);
      Query.Next;
    end;
    Result.Outcome := pboSuccess;
    Result.HasMore := Length(Result.Items) >= EffectiveMax;
    if Length(Result.Items) > 0 then
      Result.NextHash := Result.Items[High(Result.Items)].BindingHash;
  finally
    Query.Free;
  end;
end;

function TPrintCenterFireDACReaders.ReadBinding(
  const BindingHash: string): TPrintCenterBindingRead;
var
  BindingRead: TPrintCenterBindingRead;
begin
  BindingRead := Default(TPrintCenterBindingRead);
  try
    Run(
      procedure(Connection: TFDConnection)
      begin
        BindingRead := ReadBindingInTransaction(Connection, BindingHash);
      end);
    Result := BindingRead;
  except
    on E: EFDDBEngineException do
    begin
      Result := Default(TPrintCenterBindingRead);
      if IsDeniedDatabaseError(E) then
      begin
        Result.Outcome := pboPermissionDenied;
        Result.Detail := 'Protected binding read denied for this account.';
      end
      else
      begin
        Result.Outcome := pboDatabaseUnavailable;
        Result.Detail := 'Protected binding read could not be completed.';
      end;
    end;
    on E: Exception do
    begin
      Result := Default(TPrintCenterBindingRead);
      Result.Outcome := pboDatabaseUnavailable;
      Result.Detail := 'Protected binding read could not be completed.';
    end;
  end;
end;

function TPrintCenterFireDACReaders.ReadBindingInTransaction(
  Connection: TFDConnection; const BindingHash: string):
  TPrintCenterBindingRead;
var
  Query: TFDQuery;
  Item: TPrintCenterBindingRecord;
  Present: Boolean;
  Hash: string;
begin
  Result := Default(TPrintCenterBindingRead);
  Hash := NormalizeHash(BindingHash);
  if not IsHexHash(Hash) then
  begin
    Result.Outcome := pboValidationFailed;
    Result.Detail := 'An exact 64-character approved binding hash is required.';
    Exit;
  end;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.FetchOptions.Mode := fmOnDemand;
    Query.SQL.Text := 'select * from RL_READ_PRINT_BINDING_V2(:P_BINDING)';
    Query.ParamByName('P_BINDING').AsString := Hash;
    Query.Open;
    if Query.Eof then
    begin
      Result.Outcome := pboSuccess;
      Result.Found := False;
      Result.Detail := 'Approved binding was not found; no substitute binding was selected.';
      Exit;
    end;
    Item := EmptyPrintCenterBindingRecord;
    Item.BindingHash := NormalizeHash(ReadText(Query, 'BINDING_HASH'));
    Item.ContextID := ReadInt64(Query, 'CONTEXT_ID');
    Item.ProfileID := ReadInt64(Query, 'PROFILE_ID');
    Item.ProfileRevision := ReadInteger(Query, 'PROFILE_REVISION');
    Item.ProfileHash := NormalizeHash(ReadText(Query, 'PROFILE_HASH'));
    Item.ProfileName := ReadText(Query, 'PROFILE_NAME');
    Item.QueueName := ReadText(Query, 'QUEUE_NAME');
    Item.StockIdentity := ReadInt64(Query, 'STOCK_IDENTITY');
    Item.StockRevision := ReadInteger(Query, 'STOCK_REVISION');
    Item.Active := ReadBoolean(Query, 'ACTIVE');
    Item.Revoked := ReadBoolean(Query, 'REVOKED');
    Item.QualificationState := ReadText(Query, 'QUALIFICATION_STATE');
    Item.ApprovalStatus := ReadText(Query, 'APPROVAL_STATUS');
    Item.ApprovedUTC := ReadDateTime(Query, 'APPROVED_UTC', Present);
    Result.Outcome := pboSuccess;
    Result.Found := True;
    Result.Binding := Item;
    Result.Detail := 'Approved binding metadata read from protected discovery.';
  finally
    Query.Free;
  end;
end;

end.

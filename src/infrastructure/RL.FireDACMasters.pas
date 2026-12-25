unit RL.FireDACMasters;

interface

uses
  System.SysUtils,
  FireDAC.Comp.Client,
  RL.DatabaseConnections,
  RL.Masters,
  RL.SchemaCompatibility;

function CreateFireDACMastersService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IMastersOperations; overload;
function CreateFireDACMastersService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider;
  const Manifest: TArray<TMigrationStamp>): IMastersOperations; overload;

// Shared by the other administrator screens: one verified session and one
// transaction, with database errors reported as EMastersError.
function CreateMastersConnections(const Profile: TDatabaseProfile; const Credentials: IDatabaseCredentialProvider;
  const Manifest: TArray<TMigrationStamp>): IDatabaseConnectionFactory;
procedure RunMastersTransaction(const Connections: IDatabaseConnectionFactory;
  const Work: TProc<TFDConnection>; WriteOperation: Boolean);

implementation

uses
  System.Generics.Collections,
  Data.DB,
  FireDAC.Stan.Error,
  FireDAC.Stan.Option,
  FireDAC.Stan.Param,
  RL.FireDACConnector,
  RL.MigrationManifest;

type
  IMastersTransaction = interface
    ['{9B86F578-AC08-47EE-B856-C5A254647D16}']
    procedure Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
  end;

  TFireDACMastersSession = class(TFireDACSession, IMastersTransaction)
  public
    procedure Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
  end;

  TFireDACMastersConnector = class(TFireDACConnector)
  public
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection; override;
  end;

  TFireDACMastersRepository = class(TInterfacedObject, IMastersOperations)
  private
    FConnections: IDatabaseConnectionFactory;
    procedure Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
    function Save(Name, IDParam: string; State: TMasterState;
      Bind: TProc<TFDStoredProc>): TMasterKey;
    function Search<T>(Sql: string; Criteria: TMasterSearch;
      ReadRow: TFunc<TFDQuery, T>; Bind: TProc<TFDQuery> = nil): TArray<T>;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function SaveCompany(Value: TCompanyMaster): TMasterKey;
    function SaveCustomer(Value: TCustomerMaster): TMasterKey;
    function SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
    function SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
    function SaveProduct(Value: TProductMaster): TMasterKey;
    function SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
    function SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
    function SearchDeliveryAddresses(CustomerID: Int64;
      Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
    function SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
    function SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
  end;

function CreateFireDACMastersService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IMastersOperations;
begin
  Result := CreateFireDACMastersService(Profile, Credentials, CurrentMigrationManifest);
end;

function CreateMastersConnections(const Profile: TDatabaseProfile; const Credentials: IDatabaseCredentialProvider;
  const Manifest: TArray<TMigrationStamp>): IDatabaseConnectionFactory;
var
  Connector: IDatabaseConnector;
begin
  ValidateDatabaseProfile(Profile);
  if (Profile.RoleName <> 'RL_ADMIN') and (Profile.RoleName <> 'RL_OPERATOR') and
     (Profile.RoleName <> 'RL_SUPERVISOR') then
    raise EMastersAccessDenied.Create('A named Masters application role is required.');
  Connector := TFireDACMastersConnector.Create(Profile.VendorLibraryPath);
  Result := TVerifiedDatabaseConnectionFactory.Create(Profile, Manifest,
    Credentials, Connector);
end;

function CreateFireDACMastersService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider;
  const Manifest: TArray<TMigrationStamp>): IMastersOperations;
begin
  Result := CreateMastersService(TFireDACMastersRepository.Create(
    CreateMastersConnections(Profile, Credentials, Manifest)));
end;

function TFireDACMastersConnector.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
var
  Connection: TFDConnection;
begin
  // The protected lookup routines lock the named actor row.
  Connection := OpenVerifiedTransport(Profile, Credential, False);
  try
    Result := TFireDACMastersSession.Create(Connection, Self);
  except
    Connection.Free;
    raise;
  end;
end;

procedure TFireDACMastersSession.Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
begin
  if FConnection.InTransaction then
    raise EMastersError.Create('The Masters session already has an active transaction.');
  FConnection.TxOptions.AutoCommit := False;
  FConnection.TxOptions.AutoStart := False;
  FConnection.TxOptions.AutoStop := False;
  FConnection.TxOptions.EnableNested := False;
  FConnection.TxOptions.Isolation := xiReadCommitted;
  FConnection.TxOptions.Params.Text := 'nowait';
  FConnection.StartTransaction;
  try
    Work(FConnection);
    if not FConnection.InTransaction then
    begin
      if WriteOperation then
        raise EMastersCommitUnknown.Create('The save outcome is unknown. Reload and reconcile before saving again.');
      raise EMastersError.Create('The Masters lookup transaction ended unexpectedly.');
    end;
    if WriteOperation then
      try
        CommitAndVerify(FConnection);
      except
        raise EMastersCommitUnknown.Create('The save outcome is unknown. Reload and reconcile before saving again.');
      end
    else
      FConnection.Rollback;
  except
    try
      if FConnection.InTransaction then
        FConnection.Rollback;
    except
      // Preserve the failure that caused cleanup. The session is discarded.
    end;
    raise;
  end;
end;

constructor TFireDACMastersRepository.Create(const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

procedure RaiseMastersDatabaseError(const Error: EFDDBEngineException);
const
  NoPermission = 335544352;
  UserException = 335544517;
  LockConflict = 335544345;
  UpdateConflict = 335544451;
var
  Index: Integer;
  MarkerText: string;
begin
  if Error.Kind = ekUKViolated then
    raise EMastersDuplicate.Create('A record with that unique code or name already exists.');
  if Error.Kind in [ekRecordLocked, ekFKViolated] then
    raise EMastersConflict.Create('The record is busy or a related master changed. Reload before saving.');
  for Index := 0 to Error.ErrorCount - 1 do
    case Error.Errors[Index].ErrorCode of
      NoPermission:
        raise EMastersAccessDenied.Create('Your account cannot perform this Masters operation.');
      LockConflict, UpdateConflict:
        raise EMastersConflict.Create('The record is busy or has changed. Reload before saving.');
      UserException:
        begin
          // Interpret known Firebird exceptions without returning the driver text or parameters.
          MarkerText := UpperCase(Error.Errors[Index].Message);
          if Pos('RL_ACCESS_DENIED', MarkerText) <> 0 then
            raise EMastersAccessDenied.Create('Your account cannot perform this Masters operation.');
          if Pos('RL_INVALID_INPUT', MarkerText) <> 0 then
            raise EMastersInvalidInput.Create('The database rejected the master values.');
          if Pos('RL_CONFLICT', MarkerText) <> 0 then
            raise EMastersConflict.Create('The record or a related master changed. Reload before saving.');
        end;
    end;
  raise EMastersError.Create('The database could not complete the Masters operation.');
end;

procedure RunMastersTransaction(const Connections: IDatabaseConnectionFactory;
  const Work: TProc<TFDConnection>; WriteOperation: Boolean);
var
  Connection: IDatabaseConnection;
  Transaction: IMastersTransaction;
begin
  try
    Connection := Connections.OpenConnection;
    if not Supports(Connection, IMastersTransaction, Transaction) then
      raise EMastersError.Create('The verified database session does not support Masters operations.');
    Transaction.Run(Work, WriteOperation);
  except
    on EMastersError do
      raise;
    on Error: EFDDBEngineException do
      RaiseMastersDatabaseError(Error);
    else
      raise EMastersError.Create('The database could not be reached or did not accept the request. ' +
        'Check the connection and try again.');
  end;
end;

procedure TFireDACMastersRepository.Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
begin
  RunMastersTransaction(FConnections, Work, WriteOperation);
end;

procedure BindOptionalID(Param: TFDParam; ID: Int64);
begin
  if ID = 0 then
  begin
    Param.DataType := ftLargeint;
    Param.Clear;
    Param.Bound := True;
  end
  else
    Param.AsLargeInt := ID;
end;

function ReadState(Query: TFDQuery; const IDField: string): TMasterState;
begin
  Result.Key.ID := Query.FieldByName(IDField).AsLargeInt;
  Result.Key.Revision := Query.FieldByName('REVISION').AsInteger;
  Result.Active := Query.FieldByName('ACTIVE').AsInteger = 1;
end;

function TFireDACMastersRepository.Save(Name, IDParam: string; State: TMasterState;
  Bind: TProc<TFDStoredProc>): TMasterKey;
var
  Saved: TMasterKey;
begin
  Run(
    procedure(Connection: TFDConnection)
    var
      Command: TFDStoredProc;
      Revision: TFDParam;
    begin
      Command := TFDStoredProc.Create(nil);
      try
        Command.Connection := Connection;
        Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
        Command.StoredProcName := Name;
        Command.Prepare;
        BindOptionalID(Command.ParamByName('P_ID'), State.Key.ID);
        Revision := Command.ParamByName('P_REVISION');
        if State.Key.Revision = 0 then
        begin
          Revision.DataType := ftInteger;
          Revision.Clear;
          Revision.Bound := True;
        end
        else
          Revision.AsInteger := State.Key.Revision;
        Command.ParamByName('P_ACTIVE').AsSmallInt := Ord(State.Active);
        Bind(Command);
        Command.ExecProc;
        Saved.ID := Command.ParamByName(IDParam).AsLargeInt;
        Saved.Revision := Command.ParamByName('NEW_REVISION').AsInteger;
        if (Saved.ID <= 0) or ((State.Key.ID <> 0) and (Saved.ID <> State.Key.ID)) or
           (Saved.Revision <> Int64(State.Key.Revision) + 1) then
          raise EMastersError.Create('The database returned an invalid master ID or revision.');
      finally
        Command.Free;
      end;
    end, True);
  Result := Saved;
end;

function TFireDACMastersRepository.Search<T>(Sql: string; Criteria: TMasterSearch;
  ReadRow: TFunc<TFDQuery, T>; Bind: TProc<TFDQuery>): TArray<T>;
var
  Rows: TList<T>;
begin
  Rows := TList<T>.Create;
  try
    Run(
      procedure(Connection: TFDConnection)
      var
        Query: TFDQuery;
      begin
        Query := TFDQuery.Create(nil);
        try
          Query.Connection := Connection;
          Query.SQL.Text := Sql;
          Query.ParamByName('P_TERM').AsWideString := Criteria.Term;
          Query.ParamByName('P_AFTER_ID').AsLargeInt := Criteria.AfterID;
          Query.ParamByName('P_INCLUDE_INACTIVE').AsSmallInt := Ord(Criteria.IncludeInactive);
          if Assigned(Bind) then
            Bind(Query);
          Query.Open;
          while not Query.Eof do
          begin
            Rows.Add(ReadRow(Query));
            Query.Next;
          end;
        finally
          Query.Free;
        end;
      end, False);
    Result := Rows.ToArray;
  finally
    Rows.Free;
  end;
end;

function TFireDACMastersRepository.SaveCompany(Value: TCompanyMaster): TMasterKey;
begin
  Result := Save('RL_SAVE_COMPANY', 'COMPANY_ID', Value.State,
    procedure(Command: TFDStoredProc)
    begin
      Command.ParamByName('P_NAME').AsWideString := Value.Name;
      Command.ParamByName('P_LOCATION').AsWideString := Value.Location;
    end);
end;

function TFireDACMastersRepository.SaveCustomer(Value: TCustomerMaster): TMasterKey;
begin
  Result := Save('RL_SAVE_CUSTOMER', 'CUSTOMER_ID', Value.State,
    procedure(Command: TFDStoredProc)
    begin
      Command.ParamByName('P_CODE').AsWideString := Value.Code;
      Command.ParamByName('P_NAME').AsWideString := Value.Name;
    end);
end;

function TFireDACMastersRepository.SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
begin
  Result := Save('RL_SAVE_DELIVERY_ADDRESS', 'ADDRESS_ID', Value.State,
    procedure(Command: TFDStoredProc)
    begin
      Command.ParamByName('P_CUSTOMER_ID').AsLargeInt := Value.CustomerID;
      Command.ParamByName('P_TEXT').AsWideString := Value.AddressText;
    end);
end;

function TFireDACMastersRepository.SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
begin
  Result := Save('RL_SAVE_PACKING_PROFILE', 'PROFILE_ID', Value.State,
    procedure(Command: TFDStoredProc)
    begin
      Command.ParamByName('P_NAME').AsWideString := Value.Name;
      Command.ParamByName('P_UNITS_PER_ROLL').AsLargeInt := Value.UnitsPerRoll;
      Command.ParamByName('P_ROLLS_PER_BOX').AsLargeInt := Value.RollsPerBox;
    end);
end;

function TFireDACMastersRepository.SaveProduct(Value: TProductMaster): TMasterKey;
begin
  Result := Save('RL_SAVE_PRODUCT', 'PRODUCT_ID', Value.State,
    procedure(Command: TFDStoredProc)
    begin
      Command.ParamByName('P_CODE').AsWideString := Value.Code;
      Command.ParamByName('P_LABEL').AsWideString := Value.LabelName;
      Command.ParamByName('P_UNIT').AsWideString := Value.UnitName;
      BindOptionalID(Command.ParamByName('P_PROFILE_ID'), Value.PackingProfileID);
    end);
end;

function TFireDACMastersRepository.SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
begin
  Result := Search<TCompanyMaster>('select COMPANY_ID, COMPANY_NAME, LOCATION_TEXT, ACTIVE, REVISION ' +
    'from RL_SEARCH_COMPANIES(:P_TERM, :P_AFTER_ID, :P_INCLUDE_INACTIVE) order by COMPANY_ID', Criteria,
    function(Query: TFDQuery): TCompanyMaster
    begin
      Result.State := ReadState(Query, 'COMPANY_ID');
      Result.Name := Query.FieldByName('COMPANY_NAME').AsWideString;
      Result.Location := Query.FieldByName('LOCATION_TEXT').AsWideString;
    end);
end;

function TFireDACMastersRepository.SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
begin
  Result := Search<TCustomerMaster>('select CUSTOMER_ID, CUSTOMER_CODE, CUSTOMER_NAME, ACTIVE, REVISION ' +
    'from RL_SEARCH_CUSTOMERS(:P_TERM, :P_AFTER_ID, :P_INCLUDE_INACTIVE) order by CUSTOMER_ID', Criteria,
    function(Query: TFDQuery): TCustomerMaster
    begin
      Result.State := ReadState(Query, 'CUSTOMER_ID');
      Result.Code := Query.FieldByName('CUSTOMER_CODE').AsWideString;
      Result.Name := Query.FieldByName('CUSTOMER_NAME').AsWideString;
    end);
end;

function TFireDACMastersRepository.SearchDeliveryAddresses(CustomerID: Int64;
  Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
begin
  Result := Search<TDeliveryAddressMaster>('select ADDRESS_ID, ADDRESS_TEXT, ACTIVE, REVISION ' +
    'from RL_SEARCH_DELIVERY_ADDRESSES(:P_CUSTOMER_ID, :P_TERM, :P_AFTER_ID, :P_INCLUDE_INACTIVE) order by ADDRESS_ID',
    Criteria,
    function(Query: TFDQuery): TDeliveryAddressMaster
    begin
      Result.State := ReadState(Query, 'ADDRESS_ID');
      Result.CustomerID := CustomerID;
      Result.AddressText := Query.FieldByName('ADDRESS_TEXT').AsWideString;
    end,
    procedure(Query: TFDQuery)
    begin
      Query.ParamByName('P_CUSTOMER_ID').AsLargeInt := CustomerID;
    end);
end;

function TFireDACMastersRepository.SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
begin
  Result := Search<TPackingProfileMaster>(
    'select PROFILE_ID, PROFILE_NAME, UNITS_PER_ROLL, ROLLS_PER_BOX, ACTIVE, REVISION ' +
    'from RL_SEARCH_PACKING_PROFILES(:P_TERM, :P_AFTER_ID, :P_INCLUDE_INACTIVE) order by PROFILE_ID', Criteria,
    function(Query: TFDQuery): TPackingProfileMaster
    begin
      Result.State := ReadState(Query, 'PROFILE_ID');
      Result.Name := Query.FieldByName('PROFILE_NAME').AsWideString;
      Result.UnitsPerRoll := Query.FieldByName('UNITS_PER_ROLL').AsLargeInt;
      Result.RollsPerBox := Query.FieldByName('ROLLS_PER_BOX').AsLargeInt;
    end);
end;

function TFireDACMastersRepository.SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
begin
  Result := Search<TProductMaster>(
    'select PRODUCT_ID, PRODUCT_CODE, LABEL_NAME, UNIT_NAME, PACK_PROFILE_ID, PROFILE_ACTIVE, ACTIVE, REVISION ' +
    'from RL_SEARCH_PRODUCTS(:P_TERM, :P_AFTER_ID, :P_INCLUDE_INACTIVE) order by PRODUCT_ID', Criteria,
    function(Query: TFDQuery): TProductMaster
    begin
      Result.State := ReadState(Query, 'PRODUCT_ID');
      Result.Code := Query.FieldByName('PRODUCT_CODE').AsWideString;
      Result.LabelName := Query.FieldByName('LABEL_NAME').AsWideString;
      Result.UnitName := Query.FieldByName('UNIT_NAME').AsWideString;
      Result.PackingProfileID := Query.FieldByName('PACK_PROFILE_ID').AsLargeInt;
      Result.PackingProfileActive := Query.FieldByName('PROFILE_ACTIVE').AsInteger = 1;
    end);
end;

end.

unit RL.T02FirebirdTests;

interface

uses
  DUnitX.TestFramework,
  FireDAC.Comp.Client,
  RL.DatabaseConnections,
  RL.FireDACConnector,
  RL.Masters;

type
  TT02Account = (taOwner, taAdmin, taSecondAdmin, taOperator, taSupervisor, taDisabled, taAgent);

  TT02Connector = class(TFireDACConnector)
  public
    function OpenFixture(const Profile: TDatabaseProfile; const Credential: TDatabaseCredential;
      ReadOnly: Boolean): TFDConnection;
  end;

  [TestFixture]
  TT02FirebirdTests = class
  private
    FProfiles: array[TT02Account] of TDatabaseProfile;
    FCredentials: IDatabaseCredentialProvider;
    FDriver: TT02Connector;
    FDriverOwner: IDatabaseConnector;
    FObserver: TFDConnection;
    FTag: string;
    function OpenFixture(Account: TT02Account; ReadOnly: Boolean): TFDConnection;
    function Masters(Account: TT02Account): IMastersOperations;
    function CreateCustomer(const Service: IMastersOperations; const Code: string): TCustomerMaster;
    function CreateAddress(const Service: IMastersOperations; CustomerID: Int64): TDeliveryAddressMaster;
    function AuditCount: Int64;
    function EventCount(const EventName: string; ID: Int64; Account: TT02Account): Int64;
  public
    [Setup] procedure LoadScenario;
    [TearDown] procedure ReleaseFixture;
    [Test] procedure CustomerAndAddressCRUD;
    [Test] procedure CompanyProductAndPackingProfileCRUD;
    [Test] procedure RoleDenialsAndActiveLookup;
    [Test] procedure AddressOwnershipAndInactiveCustomer;
    [Test] procedure InactiveProfileReferencesArePreserved;
    [Test] procedure OverlappingEditsRejectTheLosingRevision;
  end;

implementation

uses
  System.SysUtils,
  System.Classes,
  System.IniFiles,
  System.Variants,
  FireDAC.Stan.Error,
  FireDAC.Stan.Param,
  FireDAC.Stan.Option,
  RL.DatabaseProfileFile,
  RL.FireDACMasters,
  RL.MigrationManifest,
  RL.SchemaCompatibility,
  RL.WindowsCredentials;

const
  FixtureAlias = 'RL_T02_MASTERS';
  FixturePort = 43050;
  FixturePrefix = '000-T02-';
  NoPermission = 335544352;
  ProfileKeys: array[TT02Account] of string =
    ('Owner', 'Admin', 'SecondAdmin', 'Operator', 'Supervisor', 'DisabledAdmin', 'Agent');
  FixtureLogins: array[TT02Account] of string =
    ('T02_OWNER', 'T02_ADMIN_A', 'T02_ADMIN_B', 'T02_OPERATOR', 'T02_SUPERVISOR', 'T02_DISABLED_ADMIN', 'T02_AGENT');
  FixtureRoles: array[TT02Account] of string =
    ('', 'RL_ADMIN', 'RL_ADMIN', 'RL_OPERATOR', 'RL_SUPERVISOR', 'RL_ADMIN', 'RL_AGENT');

function Scalar(Connection: TFDConnection; const SQL: string; const Args: array of Variant): Variant;
var
  Query: TFDQuery;
  Index: Integer;
begin
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.SQL.Text := SQL;
    Assert.AreEqual(Integer(Length(Args)), Query.Params.Count, 'Unexpected fixture parameter count.');
    for Index := 0 to High(Args) do
      Query.Params[Index].Value := Args[Index];
    Query.Open;
    Assert.IsFalse(Query.Eof, 'Expected a fixture scalar row.');
    Result := Query.Fields[0].Value;
  finally
    Query.Free;
  end;
end;

function SearchTerm(const Term: string; IncludeInactive: Boolean = False): TMasterSearch;
begin
  Result := Default(TMasterSearch);
  Result.Term := Term;
  Result.IncludeInactive := IncludeInactive;
end;

procedure StartWrite(Connection: TFDConnection);
begin
  Assert.IsFalse(Connection.InTransaction, 'A prior fixture transaction is still open.');
  Connection.TxOptions.AutoCommit := False;
  Connection.TxOptions.AutoStart := False;
  Connection.TxOptions.AutoStop := False;
  Connection.TxOptions.EnableNested := False;
  Connection.TxOptions.Isolation := xiReadCommitted;
  Connection.TxOptions.Params.Text := 'nowait';
  Connection.StartTransaction;
end;

procedure ExpectNativeDenial(Connection: TFDConnection; const SQL: string; ID: Int64; ReadRows: Boolean);
var
  Query: TFDQuery;
  Index: Integer;
  Denied: Boolean;
begin
  StartWrite(Connection);
  try
    Query := TFDQuery.Create(nil);
    try
      Query.Connection := Connection;
      Query.SQL.Text := SQL;
      if Query.Params.Count <> 0 then
        Query.ParamByName('ID').AsLargeInt := ID;
      Denied := False;
      try
        if ReadRows then
        begin
          Query.Open;
          Query.FetchAll;
        end
        else
          Query.ExecSQL;
      except
        on E: EFDDBEngineException do
        begin
          for Index := 0 to E.ErrorCount - 1 do
            Denied := Denied or (E.Errors[Index].ErrorCode = NoPermission);
          Assert.IsTrue(Denied, Format('Expected native privilege denial, received %d.', [E.ErrorCode]));
        end;
      end;
      Assert.IsTrue(Denied, 'A native role unexpectedly bypassed the procedure grants.');
    finally
      Query.Free;
    end;
  finally
    if Connection.InTransaction then
      Connection.Rollback;
  end;
end;

function SaveCustomerInTransaction(Connection: TFDConnection; const Customer: TCustomerMaster): TMasterKey;
var
  Command: TFDStoredProc;
begin
  Command := TFDStoredProc.Create(nil);
  try
    Command.Connection := Connection;
    Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
    Command.StoredProcName := 'RL_SAVE_CUSTOMER';
    Command.Prepare;
    Command.ParamByName('P_ID').AsLargeInt := Customer.State.Key.ID;
    Command.ParamByName('P_REVISION').AsInteger := Customer.State.Key.Revision;
    Command.ParamByName('P_CODE').AsWideString := Customer.Code;
    Command.ParamByName('P_NAME').AsWideString := Customer.Name;
    Command.ParamByName('P_ACTIVE').AsSmallInt := Ord(Customer.State.Active);
    Command.ExecProc;
    Result.ID := Command.ParamByName('CUSTOMER_ID').AsLargeInt;
    Result.Revision := Command.ParamByName('NEW_REVISION').AsInteger;
  finally
    Command.Free;
  end;
end;

function TT02Connector.OpenFixture(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential; ReadOnly: Boolean): TFDConnection;
begin
  Result := OpenVerifiedTransport(Profile, Credential, ReadOnly);
end;

procedure TT02FirebirdTests.LoadScenario;
var
  Ini: TMemIniFile;
  Account, Other: TT02Account;
  Credential: TDatabaseCredential;
  UniqueID: TGUID;
begin
  Assert.IsTrue(IsFixedDrivePath(ParamStr(2)) and FileExists(ParamStr(2)), 'Supply a local T02 scenario.');
  Ini := TMemIniFile.Create(ParamStr(2), TEncoding.UTF8);
  try
    for Account := Low(TT02Account) to High(TT02Account) do
    begin
      FProfiles[Account] := ReadDatabaseProfile(Ini.ReadString('T02', ProfileKeys[Account], ''));
      Assert.IsTrue((FProfiles[Account].Host = '127.0.0.1') and
        (FProfiles[Account].Port = FixturePort) and (FProfiles[Account].DatabaseAlias = FixtureAlias) and
        (FProfiles[Account].RoleName = FixtureRoles[Account]),
        'T02 requires its dedicated loopback port, disposable alias and named roles.');
      Assert.IsTrue(FProfiles[Account].ExpectedDatabaseIdentity = FProfiles[taOwner].ExpectedDatabaseIdentity,
        'All profiles must identify the same approved T02 database.');
      Assert.IsTrue(SameText(FProfiles[Account].VendorLibraryPath, FProfiles[taOwner].VendorLibraryPath),
        'All profiles must use the same qualified client.');
      for Other := Low(TT02Account) to High(TT02Account) do
        if Ord(Other) < Ord(Account) then
          Assert.IsFalse(SameText(FProfiles[Account].CredentialKey, FProfiles[Other].CredentialKey),
            'T02 requires independent credential targets.');
    end;
  finally
    Ini.Free;
  end;

  FCredentials := TWindowsCredentialProvider.Create;
  for Account := Low(TT02Account) to High(TT02Account) do
  begin
    Credential := FCredentials.ReadCredential(FProfiles[Account].CredentialKey);
    try
      Assert.IsTrue((Credential.UserName = FixtureLogins[Account]) and (Credential.Password <> ''),
        'The credential store must supply the named T02 fixture login.');
    finally
      Credential := Default(TDatabaseCredential);
    end;
  end;

  FDriver := TT02Connector.Create(FProfiles[taOwner].VendorLibraryPath);
  FDriverOwner := FDriver;
  try
    FObserver := OpenFixture(taOwner, True);
    Assert.AreEqual(FixtureLogins[taOwner],
      Trim(VarToStr(Scalar(FObserver, 'select MON$OWNER from MON$DATABASE', []))), 'T02 observer must be the owner.');
    for Account := taAdmin to taAgent do
      Assert.AreEqual<Int64>(1, Int64(Scalar(FObserver,
        'select count(*) from APP_USER where LOGIN_NAME = :LOGIN and ROLE_CODE = :ROLE and ACTIVE = :ACTIVE',
        [FixtureLogins[Account], Copy(FixtureRoles[Account], 4, MaxInt), Ord(Account <> taDisabled)])),
        'The expected T02 actor mapping and active state are required.');
    if CreateGUID(UniqueID) <> 0 then
      raise Exception.Create('Could not allocate a T02 fixture identifier.');
    FTag := FixturePrefix + GUIDToString(UniqueID);
  except
    ReleaseFixture;
    raise;
  end;
end;

procedure TT02FirebirdTests.ReleaseFixture;
begin
  try
    FreeAndNil(FObserver);
  finally
    FDriver := nil;
    FDriverOwner := nil;
    FCredentials := nil;
  end;
end;

function TT02FirebirdTests.OpenFixture(Account: TT02Account; ReadOnly: Boolean): TFDConnection;
var
  Credential: TDatabaseCredential;
begin
  Credential := FCredentials.ReadCredential(FProfiles[Account].CredentialKey);
  try
    Assert.IsTrue((Credential.UserName = FixtureLogins[Account]) and (Credential.Password <> ''),
      'Wrong credential target for the T02 attachment.');
    Result := FDriver.OpenFixture(FProfiles[Account], Credential, ReadOnly);
  finally
    Credential := Default(TDatabaseCredential);
  end;
  try
    Assert.AreEqual(FProfiles[Account].ExpectedDatabaseIdentity, UpperCase(Trim(VarToStr(Scalar(Result,
      'select RDB$GET_CONTEXT(''SYSTEM'', ''DB_GUID'') from RDB$DATABASE', [])))), 'Wrong T02 database GUID.');
    Assert.AreEqual(FixtureLogins[Account], Trim(VarToStr(Scalar(Result,
      'select CURRENT_USER from RDB$DATABASE', []))), 'Wrong T02 database login.');
    Assert.IsTrue(CheckSchemaCompatibility(MastersMigrationManifest,
      ReadFireDACMigrationInventory(Result)) = scCompatible, 'T02 requires the exact migrations 001 through 004.');
  except
    Result.Free;
    raise;
  end;
end;

function TT02FirebirdTests.Masters(Account: TT02Account): IMastersOperations;
begin
  Result := CreateFireDACMastersService(FProfiles[Account], FCredentials, MastersMigrationManifest);
end;

function TT02FirebirdTests.CreateCustomer(const Service: IMastersOperations;
  const Code: string): TCustomerMaster;
begin
  Result := Default(TCustomerMaster);
  Result.State.Active := True;
  Result.Code := Code;
  Result.Name := 'ગ્રાહક';
  Result.State.Key := Service.SaveCustomer(Result);
  Assert.IsTrue(Result.State.Key.ID > 0);
  Assert.AreEqual(1, Result.State.Key.Revision);
end;

function TT02FirebirdTests.CreateAddress(const Service: IMastersOperations; CustomerID: Int64): TDeliveryAddressMaster;
begin
  Result := Default(TDeliveryAddressMaster);
  Result.State.Active := True;
  Result.CustomerID := CustomerID;
  Result.AddressText := FTag + ' અમદાવાદ';
  Result.State.Key := Service.SaveDeliveryAddress(Result);
  Assert.IsTrue(Result.State.Key.ID > 0);
  Assert.AreEqual(1, Result.State.Key.Revision);
end;

function TT02FirebirdTests.AuditCount: Int64;
begin
  Result := Scalar(FObserver, 'select count(*) from AUDIT_EVENT', []);
end;

function TT02FirebirdTests.EventCount(const EventName: string; ID: Int64; Account: TT02Account): Int64;
begin
  Result := Scalar(FObserver,
    'select count(*) from AUDIT_EVENT A join APP_USER U on U.ID = A.ACTOR_ID ' +
    'where A.EVENT_CODE = :EVENT_NAME and A.CORRELATION_ID = :RECORD_ID and U.LOGIN_NAME = :LOGIN',
    [EventName, IntToStr(ID), FixtureLogins[Account]]);
end;

procedure TT02FirebirdTests.CustomerAndAddressCRUD;
var
  Admin: IMastersOperations;
  Customer: TCustomerMaster;
  Address, Stale: TDeliveryAddressMaster;
  Customers: TArray<TCustomerMaster>;
  Addresses: TArray<TDeliveryAddressMaster>;
  Before: Int64;
begin
  Admin := Masters(taAdmin);
  Customer := CreateCustomer(Admin, FTag);
  Address := CreateAddress(Admin, Customer.State.Key.ID);
  Customers := Admin.SearchCustomers(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Customers)));
  Assert.AreEqual(FTag, Customers[0].Code);
  Assert.AreEqual('ગ્રાહક', Customers[0].Name);
  Addresses := Admin.SearchDeliveryAddresses(Customer.State.Key.ID, SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Addresses)));
  Assert.AreEqual(Address.AddressText, Addresses[0].AddressText);
  Assert.AreEqual<Int64>(Customer.State.Key.ID, Addresses[0].CustomerID);

  Customer.Name := 'ગ્રાહક સુધારેલ';
  Address.AddressText := FTag + ' સુરત';
  Customer.State.Key := Admin.SaveCustomer(Customer);
  Address.State.Key := Admin.SaveDeliveryAddress(Address);
  Assert.AreEqual(2, Customer.State.Key.Revision);
  Assert.AreEqual(2, Address.State.Key.Revision);
  Customers := Admin.SearchCustomers(SearchTerm(FTag));
  Addresses := Admin.SearchDeliveryAddresses(Customer.State.Key.ID, SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Customers)));
  Assert.AreEqual(1, Integer(Length(Addresses)));
  Assert.AreEqual(Customer.Name, Customers[0].Name);
  Assert.AreEqual(Address.AddressText, Addresses[0].AddressText);

  Before := AuditCount;
  Stale := Address;
  Stale.State.Key.Revision := 1;
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveDeliveryAddress(Stale);
    end, EMastersConflict);
  Assert.AreEqual<Int64>(Before, AuditCount);

  Address.State.Active := False;
  Address.State.Key := Admin.SaveDeliveryAddress(Address);
  Assert.AreEqual(0, Integer(Length(Admin.SearchDeliveryAddresses(Customer.State.Key.ID, SearchTerm(FTag)))));
  Addresses := Admin.SearchDeliveryAddresses(Customer.State.Key.ID, SearchTerm(FTag, True));
  Assert.AreEqual(1, Integer(Length(Addresses)));
  Assert.AreEqual<Int64>(Address.State.Key.ID, Addresses[0].State.Key.ID);
  Assert.IsFalse(Addresses[0].State.Active);
  Customer.State.Active := False;
  Customer.State.Key := Admin.SaveCustomer(Customer);
  Assert.AreEqual(0, Integer(Length(Admin.SearchCustomers(SearchTerm(FTag)))));
  Customers := Admin.SearchCustomers(SearchTerm(FTag, True));
  Assert.AreEqual(1, Integer(Length(Customers)));
  Assert.AreEqual<Int64>(Customer.State.Key.ID, Customers[0].State.Key.ID);
  Assert.IsFalse(Customers[0].State.Active);

  Assert.AreEqual<Int64>(1, EventCount('CUSTOMER_CREATED', Customer.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(2, EventCount('CUSTOMER_UPDATED', Customer.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(1, EventCount('DELIVERY_ADDRESS_CREATED', Address.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(2, EventCount('DELIVERY_ADDRESS_UPDATED', Address.State.Key.ID, taAdmin));
end;

procedure TT02FirebirdTests.CompanyProductAndPackingProfileCRUD;
var
  Admin: IMastersOperations;
  Company: TCompanyMaster;
  Profile: TPackingProfileMaster;
  Product, Duplicate: TProductMaster;
  Companies: TArray<TCompanyMaster>;
  Profiles: TArray<TPackingProfileMaster>;
  Products: TArray<TProductMaster>;
  Before: Int64;
begin
  Admin := Masters(taAdmin);
  Company := Default(TCompanyMaster);
  Company.State.Active := True;
  Company.Name := FTag + ' કંપની';
  Company.Location := 'અમદાવાદ';
  Company.State.Key := Admin.SaveCompany(Company);
  Profile := Default(TPackingProfileMaster);
  Profile.State.Active := True;
  Profile.Name := FTag;
  Profile.UnitsPerRoll := High(Int64);
  Profile.RollsPerBox := 1;
  Profile.State.Key := Admin.SavePackingProfile(Profile);
  Product := Default(TProductMaster);
  Product.State.Active := True;
  Product.Code := FTag;
  Product.LabelName := 'પેકિંગ';
  Product.PackingProfileID := Profile.State.Key.ID;
  Product.State.Key := Admin.SaveProduct(Product);

  Companies := Admin.SearchCompanies(SearchTerm(FTag));
  Profiles := Admin.SearchPackingProfiles(SearchTerm(FTag));
  Products := Admin.SearchProducts(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Companies)));
  Assert.AreEqual(1, Integer(Length(Profiles)));
  Assert.AreEqual(1, Integer(Length(Products)));
  Assert.AreEqual(Company.Name, Companies[0].Name);
  Assert.AreEqual(Company.Location, Companies[0].Location);
  Assert.AreEqual<Int64>(High(Int64), Profiles[0].UnitsPerRoll);
  Assert.AreEqual(FTag, Products[0].Code);
  Assert.AreEqual(Product.LabelName, Products[0].LabelName);
  Assert.AreEqual('NOS', Products[0].UnitName);
  Assert.AreEqual<Int64>(Profile.State.Key.ID, Products[0].PackingProfileID);
  Assert.IsTrue(Products[0].PackingProfileActive);

  Before := AuditCount;
  Profile.RollsPerBox := 2;
  Assert.WillRaise(
    procedure
    begin
      Admin.SavePackingProfile(Profile);
    end, EMastersInvalidInput);
  Duplicate := Product;
  Duplicate.State.Key := Default(TMasterKey);
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveProduct(Duplicate);
    end, EMastersDuplicate);
  Assert.AreEqual<Int64>(Before, AuditCount);

  Company.Location := 'સુરત';
  Company.State.Key := Admin.SaveCompany(Company);
  Profile.UnitsPerRoll := 1500;
  Profile.RollsPerBox := 4;
  Profile.State.Key := Admin.SavePackingProfile(Profile);
  Product.UnitName := 'ROLL';
  Product.State.Key := Admin.SaveProduct(Product);
  Assert.AreEqual(2, Company.State.Key.Revision);
  Assert.AreEqual(2, Profile.State.Key.Revision);
  Assert.AreEqual(2, Product.State.Key.Revision);
  Companies := Admin.SearchCompanies(SearchTerm(FTag));
  Profiles := Admin.SearchPackingProfiles(SearchTerm(FTag));
  Products := Admin.SearchProducts(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Companies)));
  Assert.AreEqual(1, Integer(Length(Profiles)));
  Assert.AreEqual(1, Integer(Length(Products)));
  Assert.AreEqual(Company.Location, Companies[0].Location);
  Assert.AreEqual<Int64>(1500, Profiles[0].UnitsPerRoll);
  Assert.AreEqual<Int64>(4, Profiles[0].RollsPerBox);
  Assert.AreEqual('ROLL', Products[0].UnitName);

  Company.State.Active := False;
  Company.State.Key := Admin.SaveCompany(Company);
  Product.State.Active := False;
  Product.State.Key := Admin.SaveProduct(Product);
  Profile.State.Active := False;
  Profile.State.Key := Admin.SavePackingProfile(Profile);
  Assert.AreEqual(0, Integer(Length(Admin.SearchCompanies(SearchTerm(FTag)))));
  Assert.AreEqual(0, Integer(Length(Admin.SearchProducts(SearchTerm(FTag)))));
  Assert.AreEqual(0, Integer(Length(Admin.SearchPackingProfiles(SearchTerm(FTag)))));
  Companies := Admin.SearchCompanies(SearchTerm(FTag, True));
  Products := Admin.SearchProducts(SearchTerm(FTag, True));
  Profiles := Admin.SearchPackingProfiles(SearchTerm(FTag, True));
  Assert.AreEqual(1, Integer(Length(Companies)));
  Assert.AreEqual(1, Integer(Length(Products)));
  Assert.AreEqual(1, Integer(Length(Profiles)));
  Assert.AreEqual<Int64>(Company.State.Key.ID, Companies[0].State.Key.ID);
  Assert.AreEqual<Int64>(Product.State.Key.ID, Products[0].State.Key.ID);
  Assert.AreEqual<Int64>(Profile.State.Key.ID, Profiles[0].State.Key.ID);
  Assert.IsFalse(Companies[0].State.Active);
  Assert.IsFalse(Products[0].State.Active);
  Assert.IsFalse(Profiles[0].State.Active);
  Assert.AreEqual<Int64>(1, EventCount('COMPANY_CREATED', Company.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(2, EventCount('COMPANY_UPDATED', Company.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(1, EventCount('PRODUCT_CREATED', Product.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(2, EventCount('PRODUCT_UPDATED', Product.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(1, EventCount('PACKING_PROFILE_CREATED', Profile.State.Key.ID, taAdmin));
  Assert.AreEqual<Int64>(2, EventCount('PACKING_PROFILE_UPDATED', Profile.State.Key.ID, taAdmin));
end;

procedure TT02FirebirdTests.RoleDenialsAndActiveLookup;
var
  Admin, OperatorService, Supervisor, Disabled: IMastersOperations;
  Customer: TCustomerMaster;
  Address: TDeliveryAddressMaster;
  Company: TCompanyMaster;
  Profile: TPackingProfileMaster;
  Product: TProductMaster;
  Connection: TFDConnection;
  Before: Int64;
begin
  Admin := Masters(taAdmin);
  OperatorService := Masters(taOperator);
  Supervisor := Masters(taSupervisor);
  Disabled := Masters(taDisabled);
  Customer := CreateCustomer(Admin, FTag);
  Address := CreateAddress(Admin, Customer.State.Key.ID);
  Company := Default(TCompanyMaster);
  Company.State.Active := True;
  Company.Name := FTag;
  Profile := Default(TPackingProfileMaster);
  Profile.State.Active := True;
  Profile.Name := FTag;
  Profile.UnitsPerRoll := 1;
  Profile.RollsPerBox := 1;
  Product := Default(TProductMaster);
  Product.State.Active := True;
  Product.Code := FTag;
  Product.LabelName := 'Denied fixture product';
  Assert.AreEqual(1, Integer(Length(OperatorService.SearchCustomers(SearchTerm(FTag)))));
  Assert.AreEqual(1, Integer(Length(Supervisor.SearchDeliveryAddresses(Customer.State.Key.ID, SearchTerm(FTag)))));
  Before := AuditCount;

  Assert.WillRaise(
    procedure
    begin
      OperatorService.SaveCustomer(Customer);
    end, EMastersAccessDenied);
  Assert.WillRaise(
    procedure
    begin
      Supervisor.SaveDeliveryAddress(Address);
    end, EMastersAccessDenied);
  Assert.WillRaise(
    procedure
    begin
      OperatorService.SaveCompany(Company);
    end, EMastersAccessDenied);
  Assert.WillRaise(
    procedure
    begin
      Supervisor.SavePackingProfile(Profile);
    end, EMastersAccessDenied);
  Assert.WillRaise(
    procedure
    begin
      Disabled.SaveProduct(Product);
    end, EMastersAccessDenied);
  Assert.WillRaise(
    procedure
    begin
      OperatorService.SearchCustomers(SearchTerm(FTag, True));
    end, EMastersAccessDenied);
  Assert.WillRaise(
    procedure
    begin
      Disabled.SearchCustomers(SearchTerm(FTag));
    end, EMastersAccessDenied);
  Assert.WillRaise(
    procedure
    begin
      Disabled.SaveCustomer(Customer);
    end, EMastersAccessDenied);

  Connection := OpenFixture(taAdmin, False);
  try
    ExpectNativeDenial(Connection, 'update CUSTOMER set ACTIVE = 0 where ID = :ID',
      Customer.State.Key.ID, False);
    ExpectNativeDenial(Connection, 'update DELIVERY_ADDRESS set ACTIVE = 0 where ID = :ID',
      Address.State.Key.ID, False);
  finally
    Connection.Free;
  end;
  Connection := OpenFixture(taAgent, False);
  try
    ExpectNativeDenial(Connection, 'select CUSTOMER_ID from RL_SEARCH_CUSTOMERS('''', 0, 0)', 0, True);
    ExpectNativeDenial(Connection, 'select ID from CUSTOMER where ID = :ID', Customer.State.Key.ID, True);
  finally
    Connection.Free;
  end;
  Assert.AreEqual<Int64>(Before, AuditCount, 'Denied operations must not append audit rows.');

  Customer.State.Active := False;
  Customer.State.Key := Admin.SaveCustomer(Customer);
  Assert.AreEqual(0, Integer(Length(OperatorService.SearchCustomers(SearchTerm(FTag)))));
  Assert.AreEqual(0, Integer(Length(Supervisor.SearchDeliveryAddresses(Customer.State.Key.ID, SearchTerm(FTag)))));
  Assert.AreEqual(1, Integer(Length(Admin.SearchDeliveryAddresses(Customer.State.Key.ID, SearchTerm(FTag, True)))));
end;

procedure TT02FirebirdTests.AddressOwnershipAndInactiveCustomer;
var
  Admin: IMastersOperations;
  Parent, OtherParent: TCustomerMaster;
  Address, Proposed: TDeliveryAddressMaster;
  Rows: TArray<TDeliveryAddressMaster>;
  Before: Int64;
begin
  Admin := Masters(taAdmin);
  Parent := CreateCustomer(Admin, FTag + '-A');
  OtherParent := CreateCustomer(Admin, FTag + '-B');
  Address := CreateAddress(Admin, Parent.State.Key.ID);

  Before := AuditCount;
  Assert.AreEqual(0, Integer(Length(Admin.SearchDeliveryAddresses(OtherParent.State.Key.ID, SearchTerm(FTag)))));
  Proposed := Address;
  Proposed.CustomerID := OtherParent.State.Key.ID;
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveDeliveryAddress(Proposed);
    end, EMastersConflict);
  Assert.AreEqual<Int64>(Before, AuditCount);
  Rows := Admin.SearchDeliveryAddresses(Parent.State.Key.ID, SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual<Int64>(Parent.State.Key.ID, Rows[0].CustomerID);
  Assert.AreEqual<Int64>(Address.State.Key.ID, Rows[0].State.Key.ID);
  Assert.AreEqual(1, Rows[0].State.Key.Revision);

  Parent.State.Active := False;
  Parent.State.Key := Admin.SaveCustomer(Parent);
  Before := AuditCount;
  Proposed := Address;
  Proposed.State.Key := Default(TMasterKey);
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveDeliveryAddress(Proposed);
    end, EMastersConflict);
  Assert.AreEqual<Int64>(Before, AuditCount);
  Assert.AreEqual(0, Integer(Length(Admin.SearchDeliveryAddresses(Parent.State.Key.ID, SearchTerm(FTag)))));
  Rows := Admin.SearchDeliveryAddresses(Parent.State.Key.ID, SearchTerm(FTag, True));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual<Int64>(Address.State.Key.ID, Rows[0].State.Key.ID);
  Assert.IsTrue(Rows[0].State.Active, 'Deactivating a customer preserves the underlying address.');
end;

procedure TT02FirebirdTests.InactiveProfileReferencesArePreserved;
var
  Admin: IMastersOperations;
  Product, Proposed, Unlinked: TProductMaster;
  Profile: TPackingProfileMaster;
  Rows: TArray<TProductMaster>;
  Before: Int64;
begin
  Admin := Masters(taAdmin);
  Profile := Default(TPackingProfileMaster);
  Profile.State.Active := True;
  Profile.Name := FTag;
  Profile.UnitsPerRoll := 1500;
  Profile.RollsPerBox := 4;
  Profile.State.Key := Admin.SavePackingProfile(Profile);
  Product := Default(TProductMaster);
  Product.State.Active := True;
  Product.Code := FTag;
  Product.LabelName := 'Synthetic product';
  Product.PackingProfileID := Profile.State.Key.ID;
  Product.State.Key := Admin.SaveProduct(Product);
  Unlinked := Product;
  Unlinked.State.Key := Default(TMasterKey);
  Unlinked.Code := 'UNLINKED-' + Copy(FTag, Length(FixturePrefix) + 1, MaxInt);
  Unlinked.PackingProfileID := 0;
  Unlinked.State.Key := Admin.SaveProduct(Unlinked);
  Profile.State.Active := False;
  Profile.State.Key := Admin.SavePackingProfile(Profile);

  Rows := Admin.SearchProducts(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual<Int64>(Profile.State.Key.ID, Rows[0].PackingProfileID);
  Assert.IsFalse(Rows[0].PackingProfileActive);
  Assert.AreEqual(0, Integer(Length(Admin.SearchPackingProfiles(SearchTerm(FTag)))));

  Before := AuditCount;
  Proposed := Product;
  Proposed.State.Key := Default(TMasterKey);
  Proposed.Code := FTag + '-NEW';
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveProduct(Proposed);
    end, EMastersConflict);
  Proposed.PackingProfileID := High(Int64);
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveProduct(Proposed);
    end, EMastersConflict);
  Unlinked.PackingProfileID := Profile.State.Key.ID;
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveProduct(Unlinked);
    end, EMastersConflict);
  Assert.AreEqual<Int64>(Before, AuditCount);
  Assert.AreEqual(0, Integer(Length(Admin.SearchProducts(SearchTerm(Proposed.Code, True)))));

  Product.LabelName := 'Revised label with retained profile';
  Product.State.Key := Admin.SaveProduct(Product);
  Rows := Admin.SearchProducts(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual<Int64>(Profile.State.Key.ID, Rows[0].PackingProfileID);
  Assert.AreEqual(Product.LabelName, Rows[0].LabelName);
  Product.State.Active := False;
  Product.State.Key := Admin.SaveProduct(Product);

  Before := AuditCount;
  Proposed := Product;
  Proposed.State.Active := True;
  Assert.WillRaise(
    procedure
    begin
      Admin.SaveProduct(Proposed);
    end, EMastersConflict);
  Assert.AreEqual<Int64>(Before, AuditCount);

  Product.State.Active := True;
  Product.PackingProfileID := 0;
  Product.State.Key := Admin.SaveProduct(Product);
  Rows := Admin.SearchProducts(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual<Int64>(0, Rows[0].PackingProfileID);
  Assert.IsFalse(Rows[0].PackingProfileActive);
end;

procedure TT02FirebirdTests.OverlappingEditsRejectTheLosingRevision;
var
  Admin, SecondAdmin: IMastersOperations;
  Winner, Contender: TCustomerMaster;
  Rows: TArray<TCustomerMaster>;
  First: TFDConnection;
  Saved: TMasterKey;
  Before: Int64;
begin
  Admin := Masters(taAdmin);
  SecondAdmin := Masters(taSecondAdmin);
  Winner := CreateCustomer(Admin, FTag);
  Rows := SecondAdmin.SearchCustomers(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Contender := Rows[0];
  Assert.AreEqual<Int64>(Winner.State.Key.ID, Contender.State.Key.ID);
  Assert.AreEqual(Winner.State.Key.Revision, Contender.State.Key.Revision);
  Winner.Name := 'Acknowledged winner';
  Contender.Name := 'Rejected contender';
  Before := AuditCount;

  First := OpenFixture(taAdmin, False);
  try
    StartWrite(First);
    Saved := SaveCustomerInTransaction(First, Winner);
    Assert.AreEqual(Winner.State.Key.Revision + 1, Saved.Revision);
    First.Rollback;
    Assert.AreEqual<Int64>(Before, AuditCount);
    Rows := SecondAdmin.SearchCustomers(SearchTerm(FTag));
    Assert.AreEqual(1, Integer(Length(Rows)));
    Assert.AreEqual(Contender.State.Key.Revision, Rows[0].State.Key.Revision);
    Assert.AreEqual('ગ્રાહક', Rows[0].Name);

    StartWrite(First);
    Saved := SaveCustomerInTransaction(First, Winner);
    Assert.AreEqual<Int64>(Winner.State.Key.ID, Saved.ID);
    Assert.AreEqual(Winner.State.Key.Revision + 1, Saved.Revision);
    Assert.IsTrue(First.InTransaction, 'The winning revision must still be uncommitted.');
    Assert.WillRaise(
      procedure
      begin
        SecondAdmin.SaveCustomer(Contender);
      end, EMastersConflict);
    Assert.IsTrue(First.InTransaction, 'The attachments must overlap until the contender returns.');
    First.Commit;
  finally
    try
      if First.InTransaction then
        First.Rollback;
    finally
      First.Free;
    end;
  end;

  Assert.WillRaise(
    procedure
    begin
      SecondAdmin.SaveCustomer(Contender);
    end, EMastersConflict);
  Rows := SecondAdmin.SearchCustomers(SearchTerm(FTag));
  Assert.AreEqual(1, Integer(Length(Rows)));
  Assert.AreEqual(Saved.Revision, Rows[0].State.Key.Revision);
  Assert.AreEqual(Winner.Name, Rows[0].Name);
  Assert.AreEqual<Int64>(Before + 1, AuditCount);
  Assert.AreEqual<Int64>(1, EventCount('CUSTOMER_UPDATED', Saved.ID, taAdmin));
  Assert.AreEqual<Int64>(0, EventCount('CUSTOMER_UPDATED', Saved.ID, taSecondAdmin));
end;

end.

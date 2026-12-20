unit RL.DatabaseConnections;

interface

uses
  System.SysUtils,
  RL.SchemaCompatibility;

type
  EDatabaseConnection = class(Exception);

  TDatabaseProfile = record
    Host: string;
    Port: Word;
    DatabaseAlias: string;
    ExpectedDatabaseIdentity: string;
    VendorLibraryPath: string;
    CredentialKey: string;
    RoleName: string;
    RestoreEpoch: string;
    ConnectTimeoutSeconds: Integer;
    CommandTimeoutSeconds: Integer;
  end;

  TDatabaseCredential = record
    UserName: string;
    Password: string;
  end;

  IDatabaseCredentialProvider = interface
    // Resolve the key from the approved credential store. Errors must omit
    // credential values.
    function ReadCredential(const Key: string): TDatabaseCredential;
  end;

  IDatabaseConnection = interface
    // Return an independently provisioned identity from the connected
    // database, rather than echoing the requested alias.
    function ReadDatabaseIdentity: string;
    // Return the persisted ledger in ascending migration version order.
    function ReadMigrationInventory: TArray<TMigrationStamp>;
  end;

  IDatabaseConnector = interface
    // Open a worker-owned connection with both timeout values, required
    // wire encryption and the explicit qualified VendorLib. Disable prompts,
    // automatic reconnect and automatic command retry. Errors must omit
    // credentials. Releasing the returned interface closes the session.
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection;
  end;

  IDatabaseConnectionFactory = interface
    // Call again to reconnect. Resolve any uncertain operation separately
    // using its original operation token before deciding whether to retry.
    function OpenConnection: IDatabaseConnection;
  end;

  TVerifiedDatabaseConnectionFactory = class(TInterfacedObject, IDatabaseConnectionFactory)
  private
    FProfile: TDatabaseProfile;
    FExpected: TArray<TMigrationStamp>;
    FCredentials: IDatabaseCredentialProvider;
    FConnector: IDatabaseConnector;
  public
    constructor Create(const Profile: TDatabaseProfile; const Expected: TArray<TMigrationStamp>;
      const Credentials: IDatabaseCredentialProvider; const Connector: IDatabaseConnector);
    function OpenConnection: IDatabaseConnection;
  end;

procedure ValidateDatabaseProfile(const Profile: TDatabaseProfile);

implementation

procedure ValidateDatabaseProfile(const Profile: TDatabaseProfile);
var
  AliasChar: Char;
begin
  if (Trim(Profile.Host) = '') or (Profile.Port = 0) or (Profile.DatabaseAlias = '') or
     (Trim(Profile.ExpectedDatabaseIdentity) = '') or (Trim(Profile.VendorLibraryPath) = '') or
     (Trim(Profile.CredentialKey) = '') or (Profile.ConnectTimeoutSeconds <= 0) or
     (Profile.CommandTimeoutSeconds <= 0) then
    raise EDatabaseConnection.Create('Database connection profile is incomplete.');
  for AliasChar in Profile.DatabaseAlias do
    if not CharInSet(AliasChar, ['0'..'9', 'a'..'z', 'A'..'Z', '_', '-', '.']) then
      raise EDatabaseConnection.Create('Database alias must be a server alias.');
  if (Profile.DatabaseAlias = '.') or (Profile.DatabaseAlias = '..') then
    raise EDatabaseConnection.Create('Database alias must be a server alias.');
  if (Profile.RoleName <> '') and (Profile.RoleName <> 'RL_OPERATOR') and
     (Profile.RoleName <> 'RL_SUPERVISOR') and (Profile.RoleName <> 'RL_ADMIN') and
     (Profile.RoleName <> 'RL_AGENT') then
    raise EDatabaseConnection.Create('The database role is not an application role.');
  if (Length(Profile.VendorLibraryPath) < 4) or
     not CharInSet(Profile.VendorLibraryPath[1], ['a'..'z', 'A'..'Z']) or
     (Copy(Profile.VendorLibraryPath, 2, 2) <> ':\') or
     not SameText(ExtractFileName(Profile.VendorLibraryPath), 'fbclient.dll') then
    raise EDatabaseConnection.Create('VendorLib must name the qualified local fbclient.dll.');
end;

constructor TVerifiedDatabaseConnectionFactory.Create(const Profile: TDatabaseProfile;
  const Expected: TArray<TMigrationStamp>; const Credentials: IDatabaseCredentialProvider;
  const Connector: IDatabaseConnector);
begin
  inherited Create;
  ValidateDatabaseProfile(Profile);
  if (Credentials = nil) or (Connector = nil) or
     (CheckSchemaCompatibility(Expected, []) = scIncompatible) then
    raise EDatabaseConnection.Create('Database connection dependencies are invalid.');

  FProfile := Profile;
  FExpected := Copy(Expected);
  FCredentials := Credentials;
  FConnector := Connector;
end;

function TVerifiedDatabaseConnectionFactory.OpenConnection: IDatabaseConnection;
var
  Credential: TDatabaseCredential;
  Connection: IDatabaseConnection;
begin
  Credential := FCredentials.ReadCredential(FProfile.CredentialKey);
  try
    if (Trim(Credential.UserName) = '') or SameText(Trim(Credential.UserName), 'SYSDBA') or
       (Credential.Password = '') then
      raise EDatabaseConnection.Create('A named application credential is required.');
    Connection := FConnector.Open(FProfile, Credential);
  finally
    Credential := Default(TDatabaseCredential);
  end;

  if (Connection = nil) or (Connection.ReadDatabaseIdentity <> FProfile.ExpectedDatabaseIdentity) then
    raise EDatabaseConnection.Create('Connected database identity could not be verified.');
  case CheckSchemaCompatibility(FExpected, Connection.ReadMigrationInventory) of
    scUpgradeRequired:
      raise EDatabaseConnection.Create('The database requires an operator-managed upgrade.');
    scIncompatible:
      raise EDatabaseConnection.Create('The database schema is incompatible.');
  end;
  Result := Connection;
end;

end.

unit RL.DatabaseConnectionsTests;

interface

uses
  DUnitX.TestFramework,
  RL.DatabaseConnections,
  RL.SchemaCompatibility;

type
  [TestFixture]
  TDatabaseConnectionsTests = class
  public
    [Test] procedure EveryOpenVerifiesIdentityAndSchema;
    [Test] procedure MismatchedIdentityRejectsBeforeSchemaRead;
    [Test] procedure OlderSchemaPreventsUse;
    [Test] procedure AdministrativeLoginIsRejectedBeforeOpening;
  end;

implementation

uses
  RL.MigrationManifest;

type
  TConnectionBackend = class(TInterfacedObject, IDatabaseCredentialProvider,
    IDatabaseConnector, IDatabaseConnection)
  public
    Identity, UserName: string;
    Applied: TArray<TMigrationStamp>;
    OpenCount, IdentityReads, SchemaReads: Integer;
    function ReadCredential(const Key: string): TDatabaseCredential;
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection;
    function ReadDatabaseIdentity: string;
    function ReadMigrationInventory: TArray<TMigrationStamp>;
  end;

function TestFactory(out Backend: TConnectionBackend): IDatabaseConnectionFactory;
var
  Profile: TDatabaseProfile;
  Expected: TArray<TMigrationStamp>;
  Credentials: IDatabaseCredentialProvider;
begin
  Profile.Host := 'test.invalid';
  Profile.Port := 3050;
  Profile.DatabaseAlias := 'radhe_test';
  Profile.ExpectedDatabaseIdentity := 'fixture-db-1';
  Profile.VendorLibraryPath := 'C:\fixtures\fbclient.dll';
  Profile.CredentialKey := 'fixture-key';
  Profile.ConnectTimeoutSeconds := 5;
  Profile.CommandTimeoutSeconds := 10;
  Expected := FoundationMigrationManifest;
  Backend := TConnectionBackend.Create;
  Credentials := Backend;
  Backend.Identity := Profile.ExpectedDatabaseIdentity;
  Backend.UserName := 'fixture-user';
  Backend.Applied := Copy(Expected);
  Result := TVerifiedDatabaseConnectionFactory.Create(Profile, Expected, Credentials, Backend);
end;

function TConnectionBackend.ReadCredential(const Key: string): TDatabaseCredential;
begin
  Result.UserName := UserName;
  Result.Password := 'test-double';
end;

function TConnectionBackend.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
begin
  Inc(OpenCount);
  Result := Self;
end;

function TConnectionBackend.ReadDatabaseIdentity: string;
begin
  Inc(IdentityReads);
  Result := Identity;
end;

function TConnectionBackend.ReadMigrationInventory: TArray<TMigrationStamp>;
begin
  Inc(SchemaReads);
  Result := Copy(Applied);
end;

procedure TDatabaseConnectionsTests.EveryOpenVerifiesIdentityAndSchema;
var
  Backend: TConnectionBackend;
  Factory: IDatabaseConnectionFactory;
  Session: IDatabaseConnection;
begin
  Factory := TestFactory(Backend);
  Session := Factory.OpenConnection;
  Assert.IsTrue(Session <> nil);
  Session := nil;
  Session := Factory.OpenConnection;
  Assert.IsTrue(Session <> nil);
  Assert.AreEqual(2, Backend.OpenCount);
  Assert.AreEqual(2, Backend.IdentityReads);
  Assert.AreEqual(2, Backend.SchemaReads);
end;

procedure TDatabaseConnectionsTests.MismatchedIdentityRejectsBeforeSchemaRead;
var
  Backend: TConnectionBackend;
  Factory: IDatabaseConnectionFactory;
begin
  Factory := TestFactory(Backend);
  Backend.Identity := 'another-db';
  Assert.WillRaise(procedure begin Factory.OpenConnection; end, EDatabaseConnection);
  Assert.AreEqual(0, Backend.SchemaReads);
end;

procedure TDatabaseConnectionsTests.OlderSchemaPreventsUse;
var
  Backend: TConnectionBackend;
  Factory: IDatabaseConnectionFactory;
begin
  Factory := TestFactory(Backend);
  Backend.Applied := nil;
  Assert.WillRaise(procedure begin Factory.OpenConnection; end, EDatabaseConnection);
  Assert.AreEqual(1, Backend.SchemaReads);
end;

procedure TDatabaseConnectionsTests.AdministrativeLoginIsRejectedBeforeOpening;
var
  Backend: TConnectionBackend;
  Factory: IDatabaseConnectionFactory;
begin
  Factory := TestFactory(Backend);
  Backend.UserName := 'sysdba';
  Assert.WillRaise(procedure begin Factory.OpenConnection; end, EDatabaseConnection);
  Assert.AreEqual(0, Backend.OpenCount);
end;

end.

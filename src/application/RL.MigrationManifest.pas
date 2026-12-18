unit RL.MigrationManifest;

interface

uses
  RL.SchemaCompatibility;

const
  InitialMigrationFile = 'database/001_initial.sql';
  InitialMigrationSHA256 = '4e9ef8ac18f2a3ed86d6941eb689fe8e8caaa1ec42337fd892a7a6f37fc3c8aa';
  AuthorizationMigrationFile = 'database/002_authorization.sql';
  AuthorizationMigrationSHA256 = '185be0c4fbba77a604e94c8b87beb16d32309d7bf7652246a1f80466129bcef1';
  CustomerMastersMigrationFile = 'database/003_customer_masters.sql';
  CustomerMastersMigrationSHA256 = 'ebff4499b334e2e3011104ba6dcb43e2d438d74b64060c25ce760d51bed5f983';
  CatalogMastersMigrationFile = 'database/004_catalog_masters.sql';
  CatalogMastersMigrationSHA256 = '1937de92b283a4bc374d2892f0f51ddaf0caefb38c84a8b8310e662494605e56';

function FoundationMigrationManifest: TArray<TMigrationStamp>;
function CurrentMigrationManifest: TArray<TMigrationStamp>;

implementation

function FoundationMigrationManifest: TArray<TMigrationStamp>;
begin
  SetLength(Result, 2);
  Result[0].Version := 1;
  Result[0].Checksum := InitialMigrationSHA256;
  Result[1].Version := 2;
  Result[1].Checksum := AuthorizationMigrationSHA256;
end;

function CurrentMigrationManifest: TArray<TMigrationStamp>;
begin
  Result := FoundationMigrationManifest;
  SetLength(Result, 4);
  Result[2].Version := 3;
  Result[2].Checksum := CustomerMastersMigrationSHA256;
  Result[3].Version := 4;
  Result[3].Checksum := CatalogMastersMigrationSHA256;
end;

end.

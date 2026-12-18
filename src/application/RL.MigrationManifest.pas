unit RL.MigrationManifest;

interface

uses
  RL.SchemaCompatibility;

const
  InitialMigrationFile = 'database/001_initial.sql';
  InitialMigrationSHA256 = '4e9ef8ac18f2a3ed86d6941eb689fe8e8caaa1ec42337fd892a7a6f37fc3c8aa';
  AuthorizationMigrationFile = 'database/002_authorization.sql';
  AuthorizationMigrationSHA256 = '185be0c4fbba77a604e94c8b87beb16d32309d7bf7652246a1f80466129bcef1';

function FoundationMigrationManifest: TArray<TMigrationStamp>;

implementation

function FoundationMigrationManifest: TArray<TMigrationStamp>;
begin
  SetLength(Result, 2);
  Result[0].Version := 1;
  Result[0].Checksum := InitialMigrationSHA256;
  Result[1].Version := 2;
  Result[1].Checksum := AuthorizationMigrationSHA256;
end;

end.

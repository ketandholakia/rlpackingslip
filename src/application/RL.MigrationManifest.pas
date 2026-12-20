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
  DispatchDraftsMigrationFile = 'database/005_dispatch_drafts.sql';
  DispatchDraftsMigrationSHA256 = '91c101d5a0fa7b360f65e698da54743b3f87922c12262d1d8c17c5a0ff2b71f7';
  DispatchIssueMigrationFile = 'database/006_dispatch_issue.sql';
  DispatchIssueMigrationSHA256 = '1121e569c8e667c23981ea768b14179738920fc4225a3878882cfb9dff3ad90c';
  DispatchLifecycleMigrationFile = 'database/007_dispatch_lifecycle.sql';
  DispatchLifecycleMigrationSHA256 = '245d774278611f4119b55929ac029ad1f30c6756b6429cf4ead32117339e6354';

  IssuedSlipPreviewMigrationFile = 'database/008_issued_slip_preview.sql';
  IssuedSlipPreviewMigrationSHA256 = '5392880c976d7479c588adcf2bd3cca3fadd25c75fbbb8d834ccbc4aa64dafdf';

function FoundationMigrationManifest: TArray<TMigrationStamp>;
function MastersMigrationManifest: TArray<TMigrationStamp>;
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

function MastersMigrationManifest: TArray<TMigrationStamp>;
begin
  Result := FoundationMigrationManifest;
  SetLength(Result, 4);
  Result[2].Version := 3;
  Result[2].Checksum := CustomerMastersMigrationSHA256;
  Result[3].Version := 4;
  Result[3].Checksum := CatalogMastersMigrationSHA256;
end;

function CurrentMigrationManifest: TArray<TMigrationStamp>;
begin
  Result := MastersMigrationManifest;
  SetLength(Result, 8);
  Result[4].Version := 5;
  Result[4].Checksum := DispatchDraftsMigrationSHA256;
  Result[5].Version := 6;
  Result[5].Checksum := DispatchIssueMigrationSHA256;
  Result[6].Version := 7;
  Result[6].Checksum := DispatchLifecycleMigrationSHA256;
  Result[7].Version := 8;
  Result[7].Checksum := IssuedSlipPreviewMigrationSHA256;
end;

end.

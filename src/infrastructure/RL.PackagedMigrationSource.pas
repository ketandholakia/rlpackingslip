unit RL.PackagedMigrationSource;

interface

uses
  System.SysUtils,
  RL.MigrationRunner;

type
  TPackagedMigrationSource = class(TInterfacedObject, IMigrationSource)
  private
    FRoot: string;
  public
    constructor Create(const Root: string);
    function ReadMigration(Version: Integer): TBytes;
  end;

implementation

uses
  System.IOUtils,
  RL.DatabaseProfileFile,
  RL.MigrationManifest;

constructor TPackagedMigrationSource.Create(const Root: string);
begin
  inherited Create;
  if not IsFixedDrivePath(Root) or not DirectoryExists(Root) then
    raise EMigrationError.Create('A local migration package directory is required.');
  FRoot := Root;
end;

function TPackagedMigrationSource.ReadMigration(Version: Integer): TBytes;
begin
  case Version of
    1: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, InitialMigrationFile));
    2: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, AuthorizationMigrationFile));
    3: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, CustomerMastersMigrationFile));
    4: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, CatalogMastersMigrationFile));
    5: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, DispatchDraftsMigrationFile));
    6: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, DispatchIssueMigrationFile));
    7: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, DispatchLifecycleMigrationFile));
    8: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, IssuedSlipPreviewMigrationFile));
  else
    raise EMigrationError.Create('Migration version is missing from the package.');
  end;
end;

end.

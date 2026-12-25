unit RL.PackagedMigrationSource;

interface

uses
  System.SysUtils,
  RL.MigrationRunner, RL.StagedMigrations;

type
  TPackagedMigrationSource = class(TInterfacedObject, IMigrationSource, IMigrationStageSource)
  private
    FRoot: string;
  public
    constructor Create(const Root: string);
    function ReadStageLedger: TBytes;
    function ReadStageAccess: TBytes;
    function ReadStageBackfill: TBytes;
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

function TPackagedMigrationSource.ReadStageLedger: TBytes;
begin
  Result := TFile.ReadAllBytes(TPath.Combine(FRoot, StageLedgerFile));
end;

function TPackagedMigrationSource.ReadStageAccess: TBytes;
begin
  Result := TFile.ReadAllBytes(TPath.Combine(FRoot, StageAccessFile));
end;

function TPackagedMigrationSource.ReadStageBackfill: TBytes;
begin
  Result := TFile.ReadAllBytes(TPath.Combine(FRoot, StageBackfillFile));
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
    9: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, ProtectedQueueMigrationFile));
    10: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, ModuleLocksMigrationFile));
    11: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, IssuedCatalogMigrationFile));
    12: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, PrintSupersessionMigrationFile));
    13: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, ProtectedAgentQueueContractFile));
    14: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, PrintCenterReadersMigrationFile));
    15: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, OperationalStatusMigrationFile));
    16: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, ProtectedIssueMigrationFile));
    17: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, LabelSetupMigrationFile));
    18: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, DispatchImportMigrationFile));
  else
    raise EMigrationError.Create('Migration version is missing from the package.');
  end;
end;

end.

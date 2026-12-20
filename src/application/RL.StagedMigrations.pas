unit RL.StagedMigrations;

interface

uses
  System.SysUtils, RL.SchemaCompatibility;

type
  EStageMigration = class(Exception);
  EStageCommitUncertain = class(EStageMigration);
  TMigrationStage = (msAbsent, msProvisioned, msMetadata, msComplete);

  IMigrationStageSource = interface
    ['{64AD3835-4119-44B6-BB07-8794FBC79126}']
    function ReadStageLedger: TBytes;
    function ReadStageAccess: TBytes;
    function ReadStageBackfill: TBytes;
  end;

  IStagedMigrationSession = interface
    ['{F733085E-29EB-4AC6-A391-51A951B447BF}']
    // Validate all persisted stage rows and their binding to the ledger.
    function ReadStage: TMigrationStage;
    procedure BeginWork;
    procedure Execute(const Sql: TBytes);
    procedure WriteStage(Complete: Boolean);
    procedure RecordVersion(const Stamp: TMigrationStamp);
    procedure VerifyPrefix(const Expected: array of TMigrationStamp);
    procedure VerifyMetadata(const Sql: TBytes);
    procedure VerifyBackfill;
    procedure CommitWork;
    procedure RollbackWork;
  end;

procedure ApplyStagedPackage(const Expected, Applied: array of TMigrationStamp;
  const Scripts: array of TBytes; const Ledger, Access, Backfill: TBytes;
  const Session: IStagedMigrationSession);
procedure CheckMigrationStage(Stage: TMigrationStage; AppliedCount: Integer;
  AllowIncomplete: Boolean);
function DecodeMigrationStage(Version: Integer; const PackageHash, BackfillHash,
  Code: string): TMigrationStage;

implementation

uses RL.MigrationManifest;

procedure CheckMigrationStage(Stage: TMigrationStage; AppliedCount: Integer;
  AllowIncomplete: Boolean);
begin
  if ((Stage = msAbsent) and (AppliedCount >= 5)) or
     ((Stage in [msProvisioned, msMetadata]) and ((AppliedCount <> 4) or not AllowIncomplete)) or
     ((Stage = msComplete) and (AppliedCount < 5)) then
    raise EStageMigration.Create('Migration stage and ledger are inconsistent or incomplete.');
end;

function DecodeMigrationStage(Version: Integer; const PackageHash, BackfillHash,
  Code: string): TMigrationStage;
begin
  if (Version <> 5) or (PackageHash <> DispatchDraftsMigrationSHA256) or
     (BackfillHash <> StageBackfillSHA256) then
    raise EStageMigration.Create('Unexpected migration stage or checksum.');
  if Code = 'DDL_COMMITTED' then Result := msMetadata
  else if Code = 'COMPLETE' then Result := msComplete
  else raise EStageMigration.Create('Unknown migration stage.');
end;

procedure ApplyStagedPackage(const Expected, Applied: array of TMigrationStamp;
  const Scripts: array of TBytes; const Ledger, Access, Backfill: TBytes;
  const Session: IStagedMigrationSession);
var
  Index, J: Integer;
  Prefix: TArray<TMigrationStamp>;
  Stage: TMigrationStage;

  procedure CommitBoundary;
  begin
    try
      Session.CommitWork;
    except
      raise EStageCommitUncertain.Create('Migration commit is uncertain. Reconnect under maintenance and inspect the ledger and stage.');
    end;
  end;

begin
  if (Session = nil) or (Length(Scripts) <> Length(Expected)-Length(Applied)) or
     (CheckSchemaCompatibility(Expected, Applied) = scIncompatible) then
    raise EStageMigration.Create('Invalid staged migration package.');
  Stage := Session.ReadStage;
  CheckMigrationStage(Stage, Length(Applied), True);
  SetLength(Prefix, Length(Applied));
  for J := 0 to High(Applied) do Prefix[J] := Applied[J];
  for Index := Length(Applied) to High(Expected) do
  begin
    if (Expected[Index].Version = 5) and (Stage = msAbsent) then
    begin
      // Bootstrap the stage relation before DML can address it in Firebird.
      Session.BeginWork;
      try
        Session.Execute(Ledger);
        Session.Execute(Access);
        Session.VerifyPrefix(Prefix);
      except
        Session.RollbackWork;
        raise;
      end;
      CommitBoundary;
      Stage := msProvisioned;
    end;
    if (Expected[Index].Version = 5) and (Stage = msProvisioned) then
    begin
      Session.BeginWork;
      try
        Session.Execute(Scripts[Index-Length(Applied)]);
        Session.WriteStage(False);
        Session.VerifyMetadata(Scripts[Index-Length(Applied)]);
        Session.VerifyPrefix(Prefix);
      except
        Session.RollbackWork;
        raise;
      end;
      CommitBoundary;
      Stage := msMetadata;
    end;
    Session.BeginWork;
    try
      if Expected[Index].Version = 5 then
      begin
        // Revalidate committed metadata when resuming a previous process.
        Session.VerifyMetadata(Scripts[Index-Length(Applied)]);
        Session.Execute(Backfill);
        Session.VerifyBackfill;
        Session.WriteStage(True);
      end
      else
        Session.Execute(Scripts[Index-Length(Applied)]);
      Session.RecordVersion(Expected[Index]);
      SetLength(Prefix, Index+1);
      Prefix[Index] := Expected[Index];
      Session.VerifyPrefix(Prefix);
    except
      Session.RollbackWork;
      raise;
    end;
    CommitBoundary;
  end;
end;

end.

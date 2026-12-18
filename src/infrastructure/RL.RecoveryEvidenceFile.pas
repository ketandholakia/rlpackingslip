unit RL.RecoveryEvidenceFile;

interface

uses
  RL.RecoveryEvidence,
  RL.SchemaCompatibility;

type
  TRecoveryEvidenceFile = class(TInterfacedObject, IRecoveryEvidence)
  private
    FFileName: string;
  public
    constructor Create(const FileName: string);
    function Verify(const DatabaseIdentity: string;
      const Applied, Expected: array of TMigrationStamp): IInterface;
  end;

implementation

uses
  System.Classes,
  System.Hash,
  System.IniFiles,
  System.SysUtils,
  RL.DatabaseProfileFile,
  RL.MigrationRunner;

type
  TVerifiedBackup = class(TInterfacedObject)
  private
    FStream: TFileStream;
  public
    constructor Create(const FileName, ExpectedHash: string);
    destructor Destroy; override;
  end;

function InventoryText(const Inventory: array of TMigrationStamp): string;
var
  Index: Integer;
begin
  Result := '';
  for Index := 0 to High(Inventory) do
  begin
    if Index > 0 then
      Result := Result + ',';
    Result := Result + IntToStr(Inventory[Index].Version) + ':' + Inventory[Index].Checksum;
  end;
end;

constructor TVerifiedBackup.Create(const FileName, ExpectedHash: string);
begin
  inherited Create;
  if not IsFixedDrivePath(FileName) or not SameText(ExtractFileExt(FileName), '.fbk') then
    raise EMigrationError.Create('Recovery evidence must reference a local Firebird backup.');
  FStream := TFileStream.Create(FileName, fmOpenRead or fmShareDenyWrite);
  if (FStream.Size = 0) or not SameText(THashSHA2.GetHashString(FStream), ExpectedHash) then
    raise EMigrationError.Create('Recovery backup checksum could not be verified.');
end;

destructor TVerifiedBackup.Destroy;
begin
  FStream.Free;
  inherited;
end;

constructor TRecoveryEvidenceFile.Create(const FileName: string);
begin
  inherited Create;
  FFileName := FileName;
end;

function TRecoveryEvidenceFile.Verify(const DatabaseIdentity: string;
  const Applied, Expected: array of TMigrationStamp): IInterface;
const
  Section = 'Recovery';
var
  Settings: TMemIniFile;
  TargetGuid, RehearsalGuid: string;
begin
  try
    if not IsFixedDrivePath(FFileName) or not FileExists(FFileName) then
      raise EMigrationError.Create('Recovery evidence file is required.');
    Settings := TMemIniFile.Create(FFileName, TEncoding.UTF8);
    try
      TargetGuid := GUIDToString(StringToGUID(Trim(Settings.ReadString(Section, 'TargetGuid', ''))));
      RehearsalGuid := GUIDToString(StringToGUID(Trim(Settings.ReadString(Section, 'RehearsalGuid', ''))));
      if not SameText(TargetGuid, DatabaseIdentity) or SameText(TargetGuid, RehearsalGuid) or
         not Settings.ValueExists(Section, 'Applied') or
         not SameText(Settings.ReadString(Section, 'Applied', ''), InventoryText(Applied)) or
         not SameText(Settings.ReadString(Section, 'Expected', ''), InventoryText(Expected)) then
        raise EMigrationError.Create('Recovery evidence does not match the migration target and inventory.');

      if (Trim(Settings.ReadString(Section, 'ApprovedBy', '')) = '') or
         (Trim(Settings.ReadString(Section, 'BackupRecord', '')) = '') or
         (Trim(Settings.ReadString(Section, 'RehearsalRecord', '')) = '') or
         (Trim(Settings.ReadString(Section, 'RestoreVerificationRecord', '')) = '') or
         (Trim(Settings.ReadString(Section, 'RecoveryPlan', '')) = '') or
         (Trim(Settings.ReadString(Section, 'RecoveryOwner', '')) = '') then
        raise EMigrationError.Create('Recovery evidence is incomplete.');

      Result := TVerifiedBackup.Create(Trim(Settings.ReadString(Section, 'BackupPath', '')),
        Trim(Settings.ReadString(Section, 'BackupSHA256', '')));
    finally
      Settings.Free;
    end;
  except
    on EMigrationError do
      raise;
    else
      raise EMigrationError.Create('Recovery evidence or its backup could not be read.');
  end;
end;

end.

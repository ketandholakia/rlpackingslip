unit RL.RecoveryEvidenceTests;

interface

uses
  DUnitX.TestFramework,
  RL.SchemaCompatibility;

type
  [TestFixture]
  TRecoveryEvidenceTests = class
  private
    FDirectory: string;
    FBackup: string;
    FEvidence: string;
    FExpected: TArray<TMigrationStamp>;
    procedure SetValue(const Name, Value: string);
  public
    [Setup] procedure Setup;
    [TearDown] procedure CleanUp;
    [Test] procedure MatchingEvidenceKeepsBackupOpen;
    [Test] procedure ChangedBackupIsRejected;
    [Test] procedure WrongTargetOrInventoryIsRejected;
    [Test] procedure MissingRecoveryRecordIsRejected;
  end;

implementation

uses
  System.Classes,
  System.IniFiles,
  System.IOUtils,
  System.SysUtils,
  RL.MigrationManifest,
  RL.MigrationRunner,
  RL.RecoveryEvidence,
  RL.RecoveryEvidenceFile;

const
  TargetGuid = '{01BA491F-47F8-4628-9DFF-9DFCDDF26531}';
  CopyGuid = '{E5472499-24E8-40B4-9607-4800B7899690}';
  FixtureHash = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

procedure TRecoveryEvidenceTests.SetValue(const Name, Value: string);
var
  Ini: TMemIniFile;
begin
  Ini := TMemIniFile.Create(FEvidence, TEncoding.UTF8);
  try
    Ini.WriteString('Recovery', Name, Value);
    Ini.UpdateFile;
  finally
    Ini.Free;
  end;
end;

procedure TRecoveryEvidenceTests.Setup;
var
  RunId: TGUID;
begin
  CreateGUID(RunId);
  FDirectory := TPath.Combine(TPath.GetTempPath, GUIDToString(RunId));
  TDirectory.CreateDirectory(FDirectory);
  FBackup := TPath.Combine(FDirectory, 'fixture.fbk');
  FEvidence := TPath.Combine(FDirectory, 'evidence.ini');
  TFile.WriteAllBytes(FBackup, TEncoding.UTF8.GetBytes('abc'));
  FExpected := FoundationMigrationManifest;
  SetValue('TargetGuid', TargetGuid);
  SetValue('RehearsalGuid', CopyGuid);
  SetValue('Applied', '');
  SetValue('Expected', '1:' + InitialMigrationSHA256 + ',2:' + AuthorizationMigrationSHA256);
  SetValue('ApprovedBy', 'Fixture operator');
  SetValue('BackupRecord', 'Fixture backup record');
  SetValue('RehearsalRecord', 'Fixture rehearsal record');
  SetValue('RestoreVerificationRecord', 'Fixture restore record');
  SetValue('RecoveryPlan', 'Fixture recovery procedure');
  SetValue('RecoveryOwner', 'Fixture recovery contact');
  SetValue('BackupPath', FBackup);
  SetValue('BackupSHA256', FixtureHash);
end;

procedure TRecoveryEvidenceTests.CleanUp;
begin
  if TFile.Exists(FEvidence) then
    TFile.Delete(FEvidence);
  if TFile.Exists(FBackup) then
    TFile.Delete(FBackup);
  if TDirectory.Exists(FDirectory) then
    TDirectory.Delete(FDirectory);
end;

procedure TRecoveryEvidenceTests.MatchingEvidenceKeepsBackupOpen;
var
  Evidence: IRecoveryEvidence;
  Hold: IInterface;
begin
  Evidence := TRecoveryEvidenceFile.Create(FEvidence);
  Hold := Evidence.Verify(TargetGuid, [], FExpected);
  Assert.IsTrue(Hold <> nil);
  Assert.WillRaise(
    procedure
    var
      Writer: TFileStream;
    begin
      Writer := TFileStream.Create(FBackup, fmOpenWrite or fmShareExclusive);
      Writer.Free;
    end, EFOpenError);
end;

procedure TRecoveryEvidenceTests.ChangedBackupIsRejected;
var
  Evidence: IRecoveryEvidence;
begin
  TFile.WriteAllBytes(FBackup, TEncoding.UTF8.GetBytes('changed'));
  Evidence := TRecoveryEvidenceFile.Create(FEvidence);
  Assert.WillRaise(procedure begin Evidence.Verify(TargetGuid, [], FExpected); end, EMigrationError);
end;

procedure TRecoveryEvidenceTests.WrongTargetOrInventoryIsRejected;
var
  Evidence: IRecoveryEvidence;
begin
  Evidence := TRecoveryEvidenceFile.Create(FEvidence);
  Assert.WillRaise(procedure begin Evidence.Verify(CopyGuid, [], FExpected); end, EMigrationError);
  FExpected[0].Checksum := FixtureHash;
  Assert.WillRaise(procedure begin Evidence.Verify(TargetGuid, [], FExpected); end, EMigrationError);
end;

procedure TRecoveryEvidenceTests.MissingRecoveryRecordIsRejected;
var
  Evidence: IRecoveryEvidence;
begin
  SetValue('RestoreVerificationRecord', '');
  Evidence := TRecoveryEvidenceFile.Create(FEvidence);
  Assert.WillRaise(procedure begin Evidence.Verify(TargetGuid, [], FExpected); end, EMigrationError);
end;

end.

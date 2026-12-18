unit RL.MigrationRunnerTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.SchemaCompatibility,
  RL.MigrationRunner;

type
  [TestFixture]
  TMigrationRunnerTests = class
  public
    [Test] procedure FreshTargetAppliesThroughOneTransaction;
    [Test] procedure UpgradeAppliesOnlyMissingVersions;
    [Test] procedure RejectsChangedScriptBeforeOpeningTransaction;
    [Test] procedure MissingRecoveryEvidencePreventsTransaction;
    [Test] procedure SchemaFailureRollsBack;
    [Test] procedure UncertainCommitIsNotRetried;
  end;

implementation

const
  // SHA-256 of the fixture bytes 'abc'. No SQL is executed by this fake.
  FixtureHash = 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad';

type
  TMigrationBackend = class(TInterfacedObject, IMigrationSource, IMigrationTarget,
    IMigrationMaintenance, IMigrationTransaction)
  public
    Log: string;
    Applied: TArray<TMigrationStamp>;
    Script: string;
    RecoveryMissing, SchemaInvalid, CommitUncertain: Boolean;
    constructor Create;
    function ReadMigration(Version: Integer): TBytes;
    function AcquireExclusiveMaintenance: IMigrationMaintenance;
    function TryReadInventory(out Stamps: TArray<TMigrationStamp>): Boolean;
    procedure RequireRecoveryEvidence(const Current, Expected: array of TMigrationStamp);
    function BeginTransaction: IMigrationTransaction;
    procedure ExecuteDdl(const Sql: TBytes);
    procedure RecordApplied(const Stamp: TMigrationStamp);
    procedure VerifySchema(const Expected: array of TMigrationStamp);
    procedure Commit;
    procedure Rollback;
  end;

function Stamp(Version: Integer): TMigrationStamp;
begin
  Result.Version := Version;
  Result.Checksum := FixtureHash;
end;

constructor TMigrationBackend.Create;
begin
  inherited Create;
  Script := 'abc';
end;

function TMigrationBackend.ReadMigration(Version: Integer): TBytes;
begin
  Log := Log + 'read' + IntToStr(Version) + ' ';
  Result := TEncoding.UTF8.GetBytes(Script);
end;

function TMigrationBackend.AcquireExclusiveMaintenance: IMigrationMaintenance;
begin
  Log := Log + 'lock ';
  Result := Self;
end;

function TMigrationBackend.TryReadInventory(out Stamps: TArray<TMigrationStamp>): Boolean;
begin
  Log := Log + 'inventory ';
  Stamps := Copy(Applied);
  Result := True;
end;

procedure TMigrationBackend.RequireRecoveryEvidence(const Current, Expected: array of TMigrationStamp);
begin
  Log := Log + 'recovery ';
  if RecoveryMissing then
    raise EMigrationError.Create('Missing recovery evidence.');
end;

function TMigrationBackend.BeginTransaction: IMigrationTransaction;
begin
  Log := Log + 'begin ';
  Result := Self;
end;

procedure TMigrationBackend.ExecuteDdl(const Sql: TBytes);
begin
  Log := Log + 'ddl ';
end;

procedure TMigrationBackend.RecordApplied(const Stamp: TMigrationStamp);
begin
  Log := Log + 'record' + IntToStr(Stamp.Version) + ' ';
end;

procedure TMigrationBackend.VerifySchema(const Expected: array of TMigrationStamp);
begin
  Log := Log + 'verify ';
  if SchemaInvalid then
    raise EMigrationError.Create('Invalid schema.');
end;

procedure TMigrationBackend.Commit;
begin
  Log := Log + 'commit ';
  if CommitUncertain then
    raise EMigrationError.Create('Connection lost.');
end;

procedure TMigrationBackend.Rollback;
begin
  Log := Log + 'rollback ';
end;

procedure TMigrationRunnerTests.FreshTargetAppliesThroughOneTransaction;
var
  Backend: TMigrationBackend;
  Target: IMigrationTarget;
begin
  Backend := TMigrationBackend.Create;
  Target := Backend;
  Assert.IsTrue(ApplyMigrations([Stamp(1), Stamp(2)], Backend, Target) = mrApplied);
  Assert.AreEqual('lock inventory read1 read2 recovery begin ddl record1 ddl record2 verify commit ',
    Backend.Log);
end;

procedure TMigrationRunnerTests.UpgradeAppliesOnlyMissingVersions;
var
  Backend: TMigrationBackend;
  Target: IMigrationTarget;
begin
  Backend := TMigrationBackend.Create;
  Target := Backend;
  Backend.Applied := TArray<TMigrationStamp>.Create(Stamp(1));
  Assert.IsTrue(ApplyMigrations([Stamp(1), Stamp(2)], Backend, Target) = mrApplied);
  Assert.AreEqual('lock inventory read2 recovery begin ddl record2 verify commit ', Backend.Log);
  Backend.Applied := TArray<TMigrationStamp>.Create(Stamp(1), Stamp(2));
  Backend.Log := '';
  Assert.IsTrue(ApplyMigrations([Stamp(1), Stamp(2)], Backend, Target) = mrAlreadyCurrent);
  Assert.AreEqual('lock inventory ', Backend.Log);
end;

procedure TMigrationRunnerTests.RejectsChangedScriptBeforeOpeningTransaction;
var
  Backend: TMigrationBackend;
  Target: IMigrationTarget;
begin
  Backend := TMigrationBackend.Create;
  Target := Backend;
  Backend.Script := 'changed';
  Assert.WillRaise(
    procedure begin ApplyMigrations([Stamp(1)], Backend, Target); end, EMigrationError);
  Assert.AreEqual('lock inventory read1 ', Backend.Log);
end;

procedure TMigrationRunnerTests.MissingRecoveryEvidencePreventsTransaction;
var
  Backend: TMigrationBackend;
  Target: IMigrationTarget;
begin
  Backend := TMigrationBackend.Create;
  Target := Backend;
  Backend.RecoveryMissing := True;
  Assert.WillRaise(
    procedure begin ApplyMigrations([Stamp(1)], Backend, Target); end, EMigrationError);
  Assert.AreEqual('lock inventory read1 recovery ', Backend.Log);
end;

procedure TMigrationRunnerTests.SchemaFailureRollsBack;
var
  Backend: TMigrationBackend;
  Target: IMigrationTarget;
begin
  Backend := TMigrationBackend.Create;
  Target := Backend;
  Backend.SchemaInvalid := True;
  Assert.WillRaise(
    procedure begin ApplyMigrations([Stamp(1)], Backend, Target); end, EMigrationError);
  Assert.AreEqual('lock inventory read1 recovery begin ddl record1 verify rollback ', Backend.Log);
end;

procedure TMigrationRunnerTests.UncertainCommitIsNotRetried;
var
  Backend: TMigrationBackend;
  Target: IMigrationTarget;
begin
  Backend := TMigrationBackend.Create;
  Target := Backend;
  Backend.CommitUncertain := True;
  Assert.WillRaise(
    procedure begin ApplyMigrations([Stamp(1)], Backend, Target); end, EMigrationCommitUncertain);
  Assert.AreEqual('lock inventory read1 recovery begin ddl record1 verify commit ', Backend.Log);
end;

end.

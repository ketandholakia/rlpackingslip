unit RL.SchemaCompatibilityTests;

interface

uses
  DUnitX.TestFramework,
  RL.SchemaCompatibility;

type
  [TestFixture]
  TSchemaCompatibilityTests = class
  private
    function Stamp(Version: Integer; Digit: Char): TMigrationStamp;
  public
    [Test] procedure MatchingInventoryAllowsStartup;
    [Test] procedure FreshAndOlderDatabasesRequireUpgrade;
    [Test] procedure ChangedChecksumRejectsStartup;
    [Test] procedure MissingOrUnknownVersionRejectsStartup;
    [Test] procedure EmptyOrInvalidManifestRejectsStartup;
  end;

implementation

function TSchemaCompatibilityTests.Stamp(Version: Integer; Digit: Char): TMigrationStamp;
begin
  Result.Version := Version;
  Result.Checksum := StringOfChar(Digit, 64);
end;

procedure TSchemaCompatibilityTests.MatchingInventoryAllowsStartup;
begin
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'a'), Stamp(2, 'b')],
    [Stamp(1, 'A'), Stamp(2, 'b')]) = scCompatible);
end;

procedure TSchemaCompatibilityTests.FreshAndOlderDatabasesRequireUpgrade;
begin
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'a')], []) = scUpgradeRequired);
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'a'), Stamp(2, 'b')],
    [Stamp(1, 'a')]) = scUpgradeRequired);
end;

procedure TSchemaCompatibilityTests.ChangedChecksumRejectsStartup;
begin
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'a')],
    [Stamp(1, 'b')]) = scIncompatible);
end;

procedure TSchemaCompatibilityTests.MissingOrUnknownVersionRejectsStartup;
begin
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'a'), Stamp(2, 'b')],
    [Stamp(2, 'b')]) = scIncompatible);
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'a')],
    [Stamp(1, 'a'), Stamp(2, 'b')]) = scIncompatible);
end;

procedure TSchemaCompatibilityTests.EmptyOrInvalidManifestRejectsStartup;
begin
  Assert.IsTrue(CheckSchemaCompatibility([], []) = scIncompatible);
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'z')], []) = scIncompatible);
  Assert.IsTrue(CheckSchemaCompatibility([Stamp(1, 'a'), Stamp(1, 'a')],
    []) = scIncompatible);
end;

end.

unit RL.PackagedMigrationSqlTests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TPackagedMigrationSqlTests = class
  public
    [Test] procedure KeepsPsqlSemicolonsInsideSingleCommand;
    [Test] procedure RecognizesUniqueIndexAsMetadataIndex;
    [Test] procedure RecognizesAddedActiveColumn;
    [Test] procedure RejectsUnexpectedTransactionCommandsAndCombinedDdl;
  end;

implementation

uses
  System.SysUtils,
  RL.MigrationRunner,
  RL.PackagedMigrationSql;

procedure TPackagedMigrationSqlTests.KeepsPsqlSemicolonsInsideSingleCommand;
var
  Statements: TArray<TPackagedStatement>;
begin
  Statements := ParsePackagedMigration(TEncoding.UTF8.GetBytes(
    '-- @statement'#10'CREATE PROCEDURE TEST_P (VAL INTEGER)'#10'AS'#10'BEGIN'#10 +
    '  UPDATE EXAMPLE SET N = :VAL;'#10'END;'#10 +
    '-- @statement'#10'GRANT EXECUTE ON PROCEDURE TEST_P TO ROLE TEST_ROLE;'));
  Assert.AreEqual(2, Length(Statements));
  Assert.AreEqual('PROCEDURE', Statements[0].ObjectKind);
  Assert.IsTrue(Statements[0].Sql.Contains(':VAL;'#10'END'));
  Assert.AreEqual('GRANT EXECUTE ON PROCEDURE TEST_P TO ROLE TEST_ROLE', Statements[1].Sql);
end;

procedure TPackagedMigrationSqlTests.RecognizesUniqueIndexAsMetadataIndex;
var
  Statements: TArray<TPackagedStatement>;
begin
  Statements := ParsePackagedMigration(TEncoding.UTF8.GetBytes(
    '-- @statement'#10'CREATE UNIQUE INDEX TEST_INDEX ON EXAMPLE (N);'));
  Assert.AreEqual('INDEX', Statements[0].ObjectKind);
  Assert.AreEqual('TEST_INDEX', Statements[0].ObjectName);
end;

procedure TPackagedMigrationSqlTests.RecognizesAddedActiveColumn;
var
  Statements: TArray<TPackagedStatement>;
begin
  Statements := ParsePackagedMigration(TEncoding.UTF8.GetBytes('-- @statement'#10 +
    'ALTER TABLE COMPANY ADD ACTIVE SMALLINT DEFAULT 1 NOT NULL CHECK (ACTIVE IN (0,1));'));
  Assert.AreEqual(1, Length(Statements));
  Assert.AreEqual('COLUMN', Statements[0].ObjectKind);
  Assert.AreEqual('COMPANY.ACTIVE', Statements[0].ObjectName);
end;

procedure TPackagedMigrationSqlTests.RejectsUnexpectedTransactionCommandsAndCombinedDdl;
begin
  Assert.WillRaise(
    procedure
    begin
      ParsePackagedMigration(TEncoding.UTF8.GetBytes('-- @statement'#10'COMMIT;'));
    end, EMigrationError);
  Assert.WillRaise(
    procedure
    begin
      ParsePackagedMigration(TEncoding.UTF8.GetBytes(
        '-- @statement'#10'CREATE ROLE TEST_A; CREATE ROLE TEST_B;'));
    end, EMigrationError);
  Assert.WillRaise(
    procedure
    begin
      ParsePackagedMigration(TEncoding.UTF8.GetBytes('-- @statement'#10 +
        'ALTER TABLE COMPANY ADD ACTIVE SMALLINT DEFAULT 1 NOT NULL CHECK (ACTIVE IN (0,1)), DROP REVISION;'));
    end, EMigrationError);
end;

end.

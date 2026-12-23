unit RL.PackagedMigrationSqlTests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TPackagedMigrationSqlTests = class
  public
    [Test] procedure AcceptsFixedBackfill;
    [Test] procedure RejectsArbitraryUpdate;
    [Test] procedure KeepsPsqlSemicolonsInsideSingleCommand;
    [Test] procedure RecognizesUniqueIndexAsMetadataIndex;
    [Test] procedure RecognizesAddedActiveColumn;
    [Test] procedure RecognizesDispatchMigrationStatements;
    [Test] procedure RejectsUnexpectedTransactionCommandsAndCombinedDdl;
  end;

implementation

uses
  System.SysUtils,
  RL.MigrationRunner,
  RL.PackagedMigrationSql;

procedure TPackagedMigrationSqlTests.AcceptsFixedBackfill;
var
  S: TArray<TPackagedStatement>;
begin
  S := ParsePackagedMigration(TEncoding.UTF8.GetBytes(
    'UPDATE DISPATCH_ITEM SET LINE_UUID = UPPER(UUID_TO_CHAR(GEN_UUID())) WHERE LINE_UUID IS NULL;'));
  Assert.AreEqual(1,Integer(Length(S)));
end;

procedure TPackagedMigrationSqlTests.RejectsArbitraryUpdate;
begin
  Assert.WillRaise(procedure begin
    ParsePackagedMigration(TEncoding.UTF8.GetBytes('UPDATE PRINT_JOB SET STATE_CODE = ''PREPARED'';'));
  end,EMigrationError);
end;

procedure TPackagedMigrationSqlTests.KeepsPsqlSemicolonsInsideSingleCommand;
var
  Statements: TArray<TPackagedStatement>;
begin
  Statements := ParsePackagedMigration(TEncoding.UTF8.GetBytes(
    '-- @statement'#10'CREATE PROCEDURE TEST_P (VAL INTEGER)'#10'AS'#10'BEGIN'#10 +
    '  UPDATE EXAMPLE SET N = :VAL;'#10'END;'#10 +
    '-- @statement'#10'CREATE OR ALTER PROCEDURE TEST_P2 (VAL INTEGER)'#10'AS'#10'BEGIN'#10 +
    '  UPDATE EXAMPLE SET N = :VAL;'#10'END;'#10 +
    '-- @statement'#10'GRANT EXECUTE ON PROCEDURE TEST_P TO ROLE TEST_ROLE;'));
  Assert.AreEqual(3, Integer(Length(Statements)));
  Assert.AreEqual('PROCEDURE', Statements[0].ObjectKind);
  Assert.IsTrue(Statements[0].Sql.Contains(':VAL;'#10'END'));
  Assert.AreEqual('PROCEDURE', Statements[1].ObjectKind);
  Assert.AreEqual('TEST_P2', Statements[1].ObjectName);
  Assert.AreEqual('GRANT EXECUTE ON PROCEDURE TEST_P TO ROLE TEST_ROLE', Statements[2].Sql);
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
  Assert.AreEqual(1, Integer(Length(Statements)));
  Assert.AreEqual('COLUMN', Statements[0].ObjectKind);
  Assert.AreEqual('COMPANY.ACTIVE', Statements[0].ObjectName);
end;

procedure TPackagedMigrationSqlTests.RecognizesDispatchMigrationStatements;
var
  Statements: TArray<TPackagedStatement>;
begin
  Statements := ParsePackagedMigration(TEncoding.UTF8.GetBytes(
    '-- @statement'#10'ALTER TABLE DISPATCH ALTER PO_DATE DROP NOT NULL;'#10 +
    '-- @statement'#10'ALTER TABLE DISPATCH ADD NOTES_TEXT VARCHAR(2000);'#10 +
    '-- @statement'#10'CREATE GLOBAL TEMPORARY TABLE RL_STAGE (ID INTEGER) ON COMMIT DELETE ROWS;'#10 +
    '-- @statement'#10'EXECUTE BLOCK AS'#10'BEGIN'#10'  UPDATE TEST_T SET N = 1;'#10'END;'#10 +
    '-- @statement'#10'REVOKE EXECUTE ON PROCEDURE TEST_P FROM ROLE TEST_ROLE;'));
  Assert.AreEqual(5, Integer(Length(Statements)));
  Assert.AreEqual('NULLABLE_COLUMN', Statements[0].ObjectKind);
  Assert.AreEqual('DISPATCH.PO_DATE', Statements[0].ObjectName);
  Assert.AreEqual('NULLABLE_COLUMN', Statements[1].ObjectKind);
  Assert.AreEqual('DISPATCH.NOTES_TEXT', Statements[1].ObjectName);
  Assert.AreEqual('TEMP_TABLE', Statements[2].ObjectKind);
  Assert.AreEqual('RL_STAGE', Statements[2].ObjectName);
  Assert.IsTrue(Statements[3].Sql.Contains('SET N = 1;'#10'END'));
  Assert.AreEqual('REVOKE EXECUTE ON PROCEDURE TEST_P FROM ROLE TEST_ROLE', Statements[4].Sql);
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

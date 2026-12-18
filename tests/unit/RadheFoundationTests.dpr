program RadheFoundationTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  RL.SchemaCompatibility in '..\..\src\application\RL.SchemaCompatibility.pas',
  RL.MigrationManifest in '..\..\src\application\RL.MigrationManifest.pas',
  RL.MigrationRunner in '..\..\src\application\RL.MigrationRunner.pas',
  RL.DatabaseConnections in '..\..\src\application\RL.DatabaseConnections.pas',
  RL.RecoveryEvidence in '..\..\src\application\RL.RecoveryEvidence.pas',
  RL.PackagedMigrationSql in '..\..\src\application\RL.PackagedMigrationSql.pas',
  RL.PrintAgent in '..\..\src\application\RL.PrintAgent.pas',
  RL.Masters in '..\..\src\application\RL.Masters.pas',
  RL.MastersViewData in '..\..\src\presentation\RL.MastersViewData.pas',
  RL.DatabaseProfileFile in '..\..\src\infrastructure\RL.DatabaseProfileFile.pas',
  RL.RecoveryEvidenceFile in '..\..\src\infrastructure\RL.RecoveryEvidenceFile.pas',
  RL.SchemaCompatibilityTests in 'RL.SchemaCompatibilityTests.pas',
  RL.MigrationRunnerTests in 'RL.MigrationRunnerTests.pas',
  RL.DatabaseConnectionsTests in 'RL.DatabaseConnectionsTests.pas',
  RL.RecoveryEvidenceTests in 'RL.RecoveryEvidenceTests.pas',
  RL.PackagedMigrationSqlTests in 'RL.PackagedMigrationSqlTests.pas',
  RL.PrintAgentTests in 'RL.PrintAgentTests.pas',
  RL.MastersTests in 'RL.MastersTests.pas';

var
  Runner: ITestRunner;
  Results: IRunResults;

begin
  try
    TDUnitX.RegisterTestFixture(TSchemaCompatibilityTests);
    TDUnitX.RegisterTestFixture(TMigrationRunnerTests);
    TDUnitX.RegisterTestFixture(TDatabaseConnectionsTests);
    TDUnitX.RegisterTestFixture(TRecoveryEvidenceTests);
    TDUnitX.RegisterTestFixture(TPackagedMigrationSqlTests);
    TDUnitX.RegisterTestFixture(TPrintAgentTests);
    TDUnitX.RegisterTestFixture(TMastersTests);
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
    Results := Runner.Execute;
    if not Results.AllPassed then
      ExitCode := 1;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := 2;
    end;
  end;
end.

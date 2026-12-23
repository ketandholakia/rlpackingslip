program RadheT02Integration;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  FireDAC.Stan.Intf,
  FireDAC.Stan.Option,
  FireDAC.Stan.Error,
  FireDAC.Stan.Def,
  FireDAC.Stan.Pool,
  FireDAC.Stan.Async,
  FireDAC.Stan.Param,
  FireDAC.DatS,
  FireDAC.DApt.Intf,
  FireDAC.DApt,
  FireDAC.Comp.Client,
  FireDAC.Phys.Intf,
  FireDAC.Phys,
  FireDAC.Phys.FB,
  FireDAC.Phys.FBDef,
  FireDAC.ConsoleUI.Wait,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  RL.SchemaCompatibility in '..\..\src\application\RL.SchemaCompatibility.pas',
  RL.StagedMigrations in '..\..\src\application\RL.StagedMigrations.pas',
  RL.MigrationManifest in '..\..\src\application\RL.MigrationManifest.pas',
  RL.DatabaseConnections in '..\..\src\application\RL.DatabaseConnections.pas',
  RL.Masters in '..\..\src\application\RL.Masters.pas',
  RL.DatabaseProfileFile in '..\..\src\infrastructure\RL.DatabaseProfileFile.pas',
  RL.FireDACConnector in '..\..\src\infrastructure\RL.FireDACConnector.pas',
  RL.FireDACMasters in '..\..\src\infrastructure\RL.FireDACMasters.pas',
  RL.WindowsCredentials in '..\..\src\infrastructure\RL.WindowsCredentials.pas',
  RL.T02FirebirdTests in 'RL.T02FirebirdTests.pas';

procedure Run;
const
  ExpectedPassCount = 6;
var
  Runner: ITestRunner;
  Results: IRunResults;
  Scenario, ReportPath: string;
begin
  Scenario := ParamStr(2);
  ReportPath := ParamStr(3);
  if (ParamCount <> 3) or not SameText(ParamStr(1), '--disposable') or
     not IsFixedDrivePath(Scenario) or not FileExists(Scenario) or
     not IsFixedDrivePath(ReportPath) or not SameText(ExtractFileExt(ReportPath), '.xml') or
     not DirectoryExists(ExtractFileDir(ReportPath)) or FileExists(ReportPath) then
  begin
    Writeln('Usage: RadheT02Integration --disposable <local-scenario.ini> <new-local-report.xml>');
    ExitCode := 2;
    Exit;
  end;
  try
    TDUnitX.RegisterTestFixture(TT02FirebirdTests);
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
    Runner.AddLogger(TDUnitXXMLNUnitFileLogger.Create(ReportPath));
    Results := Runner.Execute;
    if not Results.AllPassed or (Results.PassCount <> ExpectedPassCount) then
      ExitCode := 1;
  except
    Writeln('T02 integration runner failed. Check the disposable scenario setup.');
    ExitCode := 2;
  end;
end;

begin
  Run;
end.

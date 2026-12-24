program RadheT03Integration;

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
  RL.PackingPlanner in '..\..\src\application\RL.PackingPlanner.pas',
  RL.DispatchDrafts in '..\..\src\application\RL.DispatchDrafts.pas',
  RL.DispatchEditor in '..\..\src\application\RL.DispatchEditor.pas',
  RL.DispatchIssue in '..\..\src\application\RL.DispatchIssue.pas',
  RL.DispatchIssueReview in '..\..\src\application\RL.DispatchIssueReview.pas',
  RL.DispatchWorkflow in '..\..\src\application\RL.DispatchWorkflow.pas',
  RL.FixedSlipModel in '..\..\src\application\RL.FixedSlipModel.pas',
  RL.FixedSlipLayout in '..\..\src\application\RL.FixedSlipLayout.pas',
  RL.SlipGeometry in '..\..\src\application\RL.SlipGeometry.pas',
  RL.SlipBitmap in '..\..\src\application\RL.SlipBitmap.pas',
  RL.SlipRender in '..\..\src\application\RL.SlipRender.pas',
  RL.SlipPreviewData in '..\..\src\application\RL.SlipPreviewData.pas',
  RL.LabelSetup in '..\..\src\application\RL.LabelSetup.pas',
  RL.DatabaseProfileFile in '..\..\src\infrastructure\RL.DatabaseProfileFile.pas',
  RL.FireDACConnector in '..\..\src\infrastructure\RL.FireDACConnector.pas',
  RL.FireDACMasters in '..\..\src\infrastructure\RL.FireDACMasters.pas',
  RL.FireDACLabelSetup in '..\..\src\infrastructure\RL.FireDACLabelSetup.pas',
  RL.ImportXml in '..\..\src\application\RL.ImportXml.pas',
  RL.ImportTable in '..\..\src\application\RL.ImportTable.pas',
  RL.ImportXlsx in '..\..\src\application\RL.ImportXlsx.pas',
  RL.DispatchImport in '..\..\src\application\RL.DispatchImport.pas',
  RL.ImportFixtures in '..\unit\RL.ImportFixtures.pas',
  RL.FireDACDispatchDrafts in '..\..\src\infrastructure\RL.FireDACDispatchDrafts.pas',
  RL.FireDACDispatchImport in '..\..\src\infrastructure\RL.FireDACDispatchImport.pas',
  RL.DispatchTransitionJournalFile in '..\..\src\infrastructure\RL.DispatchTransitionJournalFile.pas',
  RL.WindowsCredentials in '..\..\src\infrastructure\RL.WindowsCredentials.pas',
  RL.T03FirebirdTests in 'RL.T03FirebirdTests.pas';

procedure Run;
var
  Runner: ITestRunner;
  Results: IRunResults;
begin
  if (ParamCount <> 3) or not SameText(ParamStr(1), '--disposable') or
     not IsFixedDrivePath(ParamStr(2)) or not FileExists(ParamStr(2)) or
     not IsFixedDrivePath(ParamStr(3)) or not SameText(ExtractFileExt(ParamStr(3)), '.xml') or
     not DirectoryExists(ExtractFileDir(ParamStr(3))) or FileExists(ParamStr(3)) then
  begin
    Writeln('Usage: RadheT03Integration --disposable <local-scenario.ini> <new-local-report.xml>');
    ExitCode := 2;
    Exit;
  end;
  try
    TDUnitX.RegisterTestFixture(TT03FirebirdTests);
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
    Runner.AddLogger(TDUnitXXMLNUnitFileLogger.Create(ParamStr(3)));
    Results := Runner.Execute;
    if not Results.AllPassed or (Results.PassCount <> 12) then
      ExitCode := 1;
  except
    Writeln('T03 integration runner failed. Check the disposable scenario setup.');
    ExitCode := 2;
  end;
end;

begin
  Run;
end.

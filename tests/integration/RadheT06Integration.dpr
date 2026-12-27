program RadheT06Integration;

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
  RL.AgentTestDoubles in '..\..\tests\qualification\RL.AgentTestDoubles.pas',
  RL.DatabaseConnections in '..\..\src\application\RL.DatabaseConnections.pas',
  RL.DatabaseProfileFile in '..\..\src\infrastructure\RL.DatabaseProfileFile.pas',
  RL.DispatchDrafts in '..\..\src\application\RL.DispatchDrafts.pas',
  RL.DispatchIssue in '..\..\src\application\RL.DispatchIssue.pas',
  RL.DispatchIssueReview in '..\..\src\application\RL.DispatchIssueReview.pas',
  RL.DispatchTransitionJournalFile in '..\..\src\infrastructure\RL.DispatchTransitionJournalFile.pas',
  RL.DispatchWorkflow in '..\..\src\application\RL.DispatchWorkflow.pas',
  RL.FireDACConnector in '..\..\src\infrastructure\RL.FireDACConnector.pas',
  RL.FireDACDispatchDrafts in '..\..\src\infrastructure\RL.FireDACDispatchDrafts.pas',
  RL.FireDACMasters in '..\..\src\infrastructure\RL.FireDACMasters.pas',
  RL.FireDACPrintAgentQueue in '..\..\src\infrastructure\RL.FireDACPrintAgentQueue.pas',
  RL.FireDACPrintRequests in '..\..\src\infrastructure\RL.FireDACPrintRequests.pas',
  RL.FixedSlipLayout in '..\..\src\application\RL.FixedSlipLayout.pas',
  RL.FixedSlipModel in '..\..\src\application\RL.FixedSlipModel.pas',
  RL.IssuedLabelCatalog in '..\..\src\application\RL.IssuedLabelCatalog.pas',
  RL.Masters in '..\..\src\application\RL.Masters.pas',
  RL.MigrationManifest in '..\..\src\application\RL.MigrationManifest.pas',
  RL.MockPrinterBackend in '..\..\tests\qualification\RL.MockPrinterBackend.pas',
  RL.MockPrintQueue in '..\..\tests\qualification\RL.MockPrintQueue.pas',
  RL.PackingPlanner in '..\..\src\application\RL.PackingPlanner.pas',
  RL.PhysicalTestMode in '..\..\src\application\RL.PhysicalTestMode.pas',
  RL.PhysicalTestModeFile in '..\..\src\infrastructure\RL.PhysicalTestModeFile.pas',
  RL.PrintAgent in '..\..\src\application\RL.PrintAgent.pas',
  RL.PrintAgentConfig in '..\..\src\application\RL.PrintAgentConfig.pas',
  RL.PrintAgentDiagnostics in '..\..\src\application\RL.PrintAgentDiagnostics.pas',
  RL.PrintAgentLifecycle in '..\..\src\application\RL.PrintAgentLifecycle.pas',
  RL.PrintAgentPorts in '..\..\src\application\RL.PrintAgentPorts.pas',
  RL.PrintAgentQueueContract in '..\..\src\application\RL.PrintAgentQueueContract.pas',
  RL.PrintAgentRuntime in '..\..\src\application\RL.PrintAgentRuntime.pas',
  RL.PrintAgentStatus in '..\..\src\application\RL.PrintAgentStatus.pas',
  RL.PrintBackend in '..\..\src\application\RL.PrintBackend.pas',
  RL.PrintFailureInjection in '..\..\src\application\RL.PrintFailureInjection.pas',
  RL.PrintProofValidation in '..\..\src\application\RL.PrintProofValidation.pas',
  RL.PrintQueue in '..\..\src\application\RL.PrintQueue.pas',
  RL.PrintRecovery in '..\..\src\application\RL.PrintRecovery.pas',
  RL.PrintRequestFingerprint in '..\..\src\application\RL.PrintRequestFingerprint.pas',
  RL.PrintRequestJournalFile in '..\..\src\infrastructure\RL.PrintRequestJournalFile.pas',
  RL.PrintRequests in '..\..\src\application\RL.PrintRequests.pas',
  RL.PrintRequestTypes in '..\..\src\application\RL.PrintRequestTypes.pas',
  RL.PrintSelection in '..\..\src\application\RL.PrintSelection.pas',
  RL.SchemaCompatibility in '..\..\src\application\RL.SchemaCompatibility.pas',
  RL.SlipBitmap in '..\..\src\application\RL.SlipBitmap.pas',
  RL.SlipGeometry in '..\..\src\application\RL.SlipGeometry.pas',
  RL.SlipRender in '..\..\src\application\RL.SlipRender.pas',
  RL.StagedMigrations in '..\..\src\application\RL.StagedMigrations.pas',
  RL.WindowsCredentials in '..\..\src\infrastructure\RL.WindowsCredentials.pas',
  RL.T06PhysicalTestTests in 'RL.T06PhysicalTestTests.pas';

procedure Run;
const
  ExpectedPassCount = 8;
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
    Writeln('Usage: RadheT06Integration --disposable <local-scenario.ini> <new-local-report.xml>');
    ExitCode := 2;
    Exit;
  end;
  try
    TDUnitX.RegisterTestFixture(TT06PhysicalTestTests);
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
    Runner.AddLogger(TDUnitXXMLNUnitFileLogger.Create(ReportPath));
    Results := Runner.Execute;
    if not Results.AllPassed or (Results.PassCount <> ExpectedPassCount) then
      ExitCode := 1;
  except
    Writeln('T06 integration runner failed. Check the disposable scenario setup.');
    ExitCode := 2;
  end;
end;

begin
  Run;
end.

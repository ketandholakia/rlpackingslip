program RadheFoundationTests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  RL.IssuedLabelCatalog in '..\..\src\application\RL.IssuedLabelCatalog.pas',
  RL.PrintRequestTypes in '..\..\src\application\RL.PrintRequestTypes.pas',
  RL.PrintSelection in '..\..\src\application\RL.PrintSelection.pas',
  RL.PrintRequestFingerprint in '..\..\src\application\RL.PrintRequestFingerprint.pas',
  RL.PrintRequests in '..\..\src\application\RL.PrintRequests.pas',
  RL.PrintProofValidation in '..\..\src\application\RL.PrintProofValidation.pas',
  RL.IssuedLabelCatalogTests in 'RL.IssuedLabelCatalogTests.pas',
  RL.PrintRequestTests in 'RL.PrintRequestTests.pas',
  RL.PrintRequestHardeningTests in 'RL.PrintRequestHardeningTests.pas',
  RL.PrintFailureInjection in '..\..\src\application\RL.PrintFailureInjection.pas',
  RL.PrintBackend in '..\..\src\application\RL.PrintBackend.pas',
  RL.PrintRecovery in '..\..\src\application\RL.PrintRecovery.pas',
  RL.PhysicalTestMode in '..\..\src\application\RL.PhysicalTestMode.pas',
  RL.SupervisedTestExit in '..\..\src\application\RL.SupervisedTestExit.pas',
  RL.PhysicalTestModeFile in '..\..\src\infrastructure\RL.PhysicalTestModeFile.pas',
  RL.MockPrinterBackend in '..\qualification\RL.MockPrinterBackend.pas',
  RL.MockPrintQueue in '..\qualification\RL.MockPrintQueue.pas',
  RL.PrintTestFixtures in '..\qualification\RL.PrintTestFixtures.pas',
  RL.AgentTestDoubles in '..\qualification\RL.AgentTestDoubles.pas',
  RL.PrintBackendTests in 'RL.PrintBackendTests.pas',
  RL.PrintRecoveryTests in 'RL.PrintRecoveryTests.pas',
  RL.PrintBatchTests in 'RL.PrintBatchTests.pas',
  RL.PrintAgentConfigTests in 'RL.PrintAgentConfigTests.pas',
  RL.PrintAgentLifecycleTests in 'RL.PrintAgentLifecycleTests.pas',
  RL.PrintAgentQueueContractTests in 'RL.PrintAgentQueueContractTests.pas',
  RL.PrintAgentDiagnosticsStatusTests in 'RL.PrintAgentDiagnosticsStatusTests.pas',
  RL.PrintAgentRuntimeTests in 'RL.PrintAgentRuntimeTests.pas',
  RL.PrintAgentReconnectTests in 'RL.PrintAgentReconnectTests.pas',
  RL.PrintAgentV2ContractTests in 'RL.PrintAgentV2ContractTests.pas',
  RL.PrintAgentStartupV2Tests in 'RL.PrintAgentStartupV2Tests.pas',
  RL.SchemaCompatibility in '..\..\src\application\RL.SchemaCompatibility.pas',
  RL.StagedMigrations in '..\..\src\application\RL.StagedMigrations.pas',
  RL.MigrationManifest in '..\..\src\application\RL.MigrationManifest.pas',
  RL.MigrationRunner in '..\..\src\application\RL.MigrationRunner.pas',
  RL.DatabaseConnections in '..\..\src\application\RL.DatabaseConnections.pas',
  RL.RecoveryEvidence in '..\..\src\application\RL.RecoveryEvidence.pas',
  RL.PackagedMigrationSql in '..\..\src\application\RL.PackagedMigrationSql.pas',
  RL.PrintAgent in '..\..\src\application\RL.PrintAgent.pas',
  RL.PrintAgentConfig in '..\..\src\application\RL.PrintAgentConfig.pas',
  RL.PrintAgentDiagnostics in '..\..\src\application\RL.PrintAgentDiagnostics.pas',
  RL.PrintAgentLifecycle in '..\..\src\application\RL.PrintAgentLifecycle.pas',
  RL.PrintAgentPorts in '..\..\src\application\RL.PrintAgentPorts.pas',
  RL.PrintAgentQueueContract in '..\..\src\application\RL.PrintAgentQueueContract.pas',
  RL.PrintAgentRuntime in '..\..\src\application\RL.PrintAgentRuntime.pas',
  RL.PrintAgentStatus in '..\..\src\application\RL.PrintAgentStatus.pas',
  RL.PrinterProfile in '..\..\src\application\RL.PrinterProfile.pas',
  RL.PrinterPlatform in '..\..\src\application\RL.PrinterPlatform.pas',
  RL.PrinterFailure in '..\..\src\application\RL.PrinterFailure.pas',
  RL.PrinterGeometry in '..\..\src\application\RL.PrinterGeometry.pas',
  RL.PrinterSubmission in '..\..\src\application\RL.PrinterSubmission.pas',
  RL.PrinterSpool in '..\..\src\application\RL.PrinterSpool.pas',
  RL.WindowsPrintBackend in '..\..\src\infrastructure\RL.WindowsPrintBackend.pas',
  RL.PhysicalTestPrintBackend in '..\..\src\infrastructure\RL.PhysicalTestPrintBackend.pas',
  RL.WindowsPrintApi in '..\..\src\infrastructure\RL.WindowsPrintApi.pas',
  RL.FakeWindowsPrintApi in '..\qualification\RL.FakeWindowsPrintApi.pas',
  RL.WindowsPrinterTestFixtures in '..\qualification\RL.WindowsPrinterTestFixtures.pas',
  RL.PrinterProfileTests in 'RL.PrinterProfileTests.pas',
  RL.PrinterPlatformTests in 'RL.PrinterPlatformTests.pas',
  RL.PrinterGeometryTests in 'RL.PrinterGeometryTests.pas',
  RL.PrinterSpoolTests in 'RL.PrinterSpoolTests.pas',
  RL.WindowsPrintBackendTests in 'RL.WindowsPrintBackendTests.pas',
  RL.Masters in '..\..\src\application\RL.Masters.pas',
  RL.PackingPlanner in '..\..\src\application\RL.PackingPlanner.pas',
  RL.DispatchDrafts in '..\..\src\application\RL.DispatchDrafts.pas',
  RL.DispatchEditor in '..\..\src\application\RL.DispatchEditor.pas',
  RL.DispatchIssue in '..\..\src\application\RL.DispatchIssue.pas',
  RL.DispatchIssueReview in '..\..\src\application\RL.DispatchIssueReview.pas',
  RL.DispatchWorkflow in '..\..\src\application\RL.DispatchWorkflow.pas',
  RL.PrintCenterModels in '..\..\src\application\RL.PrintCenterModels.pas',
  RL.PrintCenterQueue in '..\..\src\application\RL.PrintCenterQueue.pas',
  RL.PrintCenterController in '..\..\src\application\RL.PrintCenterController.pas',
  RL.PrintOperationalStatus in '..\..\src\application\RL.PrintOperationalStatus.pas',
  RL.PrintReadiness in '..\..\src\application\RL.PrintReadiness.pas',
  RL.PrintStatusController in '..\..\src\application\RL.PrintStatusController.pas',
  RL.PrintCenterTestDoubles in '..\qualification\RL.PrintCenterTestDoubles.pas',
  RL.PrintCenterSelectionTests in 'RL.PrintCenterSelectionTests.pas',
  RL.PrintCenterPreviewTests in 'RL.PrintCenterPreviewTests.pas',
  RL.PrintCenterQueueRecoveryTests in 'RL.PrintCenterQueueRecoveryTests.pas',
  RL.PrintCenterQueueReaderTests in 'RL.PrintCenterQueueReaderTests.pas',
  RL.PrintCenterSearchProductTests in 'RL.PrintCenterSearchProductTests.pas',
  RL.PrintCenterBindingTests in 'RL.PrintCenterBindingTests.pas',
  RL.PrintCenterRemediationTests in 'RL.PrintCenterRemediationTests.pas',
  RL.PrintOperationalStatusTests in 'RL.PrintOperationalStatusTests.pas',
  RL.PrintStatusControllerTests in 'RL.PrintStatusControllerTests.pas',
  RL.PrintCenterForm in '..\..\src\presentation\RL.PrintCenterForm.pas',
  RL.PrintCenterFormTests in 'RL.PrintCenterFormTests.pas',
  RL.PhysicalTestModeTests in 'RL.PhysicalTestModeTests.pas',
  RL.SupervisedTestExitTests in 'RL.SupervisedTestExitTests.pas',
  RL.MastersViewData in '..\..\src\presentation\RL.MastersViewData.pas',
  RL.DatabaseProfileFile in '..\..\src\infrastructure\RL.DatabaseProfileFile.pas',
  RL.RecoveryEvidenceFile in '..\..\src\infrastructure\RL.RecoveryEvidenceFile.pas',
  RL.DispatchTransitionJournalFile in '..\..\src\infrastructure\RL.DispatchTransitionJournalFile.pas',
  RL.SchemaCompatibilityTests in 'RL.SchemaCompatibilityTests.pas',
  RL.MigrationRunnerTests in 'RL.MigrationRunnerTests.pas',
  RL.DatabaseConnectionsTests in 'RL.DatabaseConnectionsTests.pas',
  RL.RecoveryEvidenceTests in 'RL.RecoveryEvidenceTests.pas',
  RL.PackagedMigrationSqlTests in 'RL.PackagedMigrationSqlTests.pas',
  RL.PrintAgentTests in 'RL.PrintAgentTests.pas',
  RL.MastersTests in 'RL.MastersTests.pas',
  RL.PackingPlannerTests in 'RL.PackingPlannerTests.pas',
  RL.DispatchDraftTests in 'RL.DispatchDraftTests.pas',
  RL.FixedSlipModel in '..\..\src\application\RL.FixedSlipModel.pas',
  RL.FixedSlipLayout in '..\..\src\application\RL.FixedSlipLayout.pas',
  RL.SlipGeometry in '..\..\src\application\RL.SlipGeometry.pas',
  RL.SlipBitmap in '..\..\src\application\RL.SlipBitmap.pas',
  RL.SlipRender in '..\..\src\application\RL.SlipRender.pas',
  RL.SlipPreviewData in '..\..\src\application\RL.SlipPreviewData.pas',
  RL.WindowsSlipProof in '..\..\src\infrastructure\RL.WindowsSlipProof.pas',
  RL.PrintQueue in '..\..\src\application\RL.PrintQueue.pas',
  RL.StagedMigrationTests in 'RL.StagedMigrationTests.pas',
  RL.PrintQueueTests in 'RL.PrintQueueTests.pas',
  RL.FixedSlipTests in 'RL.FixedSlipTests.pas',
  RL.LabelSetup in '..\..\src\application\RL.LabelSetup.pas',
  RL.LabelSetupTests in 'RL.LabelSetupTests.pas',
  RL.ImportXml in '..\..\src\application\RL.ImportXml.pas',
  RL.ImportTable in '..\..\src\application\RL.ImportTable.pas',
  RL.ImportXlsx in '..\..\src\application\RL.ImportXlsx.pas',
  RL.DispatchImport in '..\..\src\application\RL.DispatchImport.pas',
  RL.ImportFixtures in 'RL.ImportFixtures.pas',
  RL.DispatchImportTests in 'RL.DispatchImportTests.pas',
  RL.DispatchIssueReviewTests in 'RL.DispatchIssueReviewTests.pas',
  RL.DispatchWorkflowTests in 'RL.DispatchWorkflowTests.pas';

var
  Runner: ITestRunner;
  Results: IRunResults;

begin
  if (ParamCount <> 1) or not IsFixedDrivePath(ParamStr(1)) or
     not SameText(ExtractFileExt(ParamStr(1)), '.xml') or
     not DirectoryExists(ExtractFileDir(ParamStr(1))) or FileExists(ParamStr(1)) then
  begin
    Writeln('Usage: RadheFoundationTests <new-local-report.xml>');
    ExitCode := 2;
    Exit;
  end;
  try
    TDUnitX.RegisterTestFixture(TSchemaCompatibilityTests);
    TDUnitX.RegisterTestFixture(TMigrationRunnerTests);
    TDUnitX.RegisterTestFixture(TDatabaseConnectionsTests);
    TDUnitX.RegisterTestFixture(TRecoveryEvidenceTests);
    TDUnitX.RegisterTestFixture(TPackagedMigrationSqlTests);
    TDUnitX.RegisterTestFixture(TPrintAgentTests);
    TDUnitX.RegisterTestFixture(TMastersTests);
    TDUnitX.RegisterTestFixture(TPackingPlannerTests);
    TDUnitX.RegisterTestFixture(TDispatchDraftTests);
    TDUnitX.RegisterTestFixture(TDispatchWorkflowTests);
    TDUnitX.RegisterTestFixture(TFixedSlipTests);
    TDUnitX.RegisterTestFixture(TDispatchIssueReviewTests);
    TDUnitX.RegisterTestFixture(TLabelSetupTests);
    TDUnitX.RegisterTestFixture(TImportReaderTests);
    TDUnitX.RegisterTestFixture(TDispatchImportTests);
    TDUnitX.RegisterTestFixture(TPrintQueueTests);
    TDUnitX.RegisterTestFixture(TStagedMigrationTests);
    TDUnitX.RegisterTestFixture(TIssuedLabelCatalogTests);
    TDUnitX.RegisterTestFixture(TPrintRequestTests);
    TDUnitX.RegisterTestFixture(TPrintRequestHardeningTests);
    TDUnitX.RegisterTestFixture(TPrintBackendTests);
    TDUnitX.RegisterTestFixture(TPrintRecoveryTests);
    TDUnitX.RegisterTestFixture(TPrintBatchTests);
    TDUnitX.RegisterTestFixture(TPrintAgentConfigTests);
    TDUnitX.RegisterTestFixture(TPrintAgentLifecycleTests);
    TDUnitX.RegisterTestFixture(TPrintAgentQueueContractTests);
    TDUnitX.RegisterTestFixture(TPrintAgentDiagnosticsStatusTests);
    TDUnitX.RegisterTestFixture(TPrintAgentRuntimeTests);
    TDUnitX.RegisterTestFixture(TPrintAgentReconnectTests);
    TDUnitX.RegisterTestFixture(TPrintAgentV2ContractTests);
    TDUnitX.RegisterTestFixture(TPrintAgentStartupV2Tests);
    TDUnitX.RegisterTestFixture(TPrinterProfileTests);
    TDUnitX.RegisterTestFixture(TPrinterPlatformTests);
    TDUnitX.RegisterTestFixture(TPrinterGeometryTests);
    TDUnitX.RegisterTestFixture(TPrinterSpoolTests);
    TDUnitX.RegisterTestFixture(TWindowsPrintBackendTests);
    TDUnitX.RegisterTestFixture(TPrintCenterSelectionTests);
    TDUnitX.RegisterTestFixture(TPrintCenterPreviewTests);
    TDUnitX.RegisterTestFixture(TPrintCenterQueueRecoveryTests);
    TDUnitX.RegisterTestFixture(TPrintCenterQueueReaderTests);
    TDUnitX.RegisterTestFixture(TPrintCenterSearchProductTests);
    TDUnitX.RegisterTestFixture(TPrintCenterBindingTests);
    TDUnitX.RegisterTestFixture(TPrintCenterRemediationTests);
    TDUnitX.RegisterTestFixture(TPrintOperationalStatusTests);
    TDUnitX.RegisterTestFixture(TPrintStatusControllerTests);
    TDUnitX.RegisterTestFixture(TPrintCenterFormTests);
    TDUnitX.RegisterTestFixture(TPhysicalTestModeTests);
    TDUnitX.RegisterTestFixture(TSupervisedTestExitTests);
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;
    Runner.AddLogger(TDUnitXConsoleLogger.Create(True));
    Runner.AddLogger(TDUnitXXMLNUnitFileLogger.Create(ParamStr(1)));
    Results := Runner.Execute;
    if not Results.AllPassed or (Results.PassCount <> 1007) then
      ExitCode := 1;
  except
    on E: Exception do
    begin
      Writeln(E.ClassName, ': ', E.Message);
      ExitCode := 2;
    end;
  end;
end.

program RadheLabels;

uses
  RL.IssuedLabelCatalog in '..\application\RL.IssuedLabelCatalog.pas',
  RL.PrintRequestTypes in '..\application\RL.PrintRequestTypes.pas',
  RL.PrintSelection in '..\application\RL.PrintSelection.pas',
  RL.PrintRequestFingerprint in '..\application\RL.PrintRequestFingerprint.pas',
  RL.PrintRequests in '..\application\RL.PrintRequests.pas',
  RL.PrintProofValidation in '..\application\RL.PrintProofValidation.pas',
  RL.PrintCenterModels in '..\application\RL.PrintCenterModels.pas',
  RL.PrintCenterQueue in '..\application\RL.PrintCenterQueue.pas',
  RL.PrintCenterController in '..\application\RL.PrintCenterController.pas',
  RL.PrintOperationalStatus in '..\application\RL.PrintOperationalStatus.pas',
  RL.PrintReadiness in '..\application\RL.PrintReadiness.pas',
  RL.PrintStatusController in '..\application\RL.PrintStatusController.pas',
  RL.FireDACPrintRequests in '..\infrastructure\RL.FireDACPrintRequests.pas',
  RL.FireDACPrintCenterReaders in '..\infrastructure\RL.FireDACPrintCenterReaders.pas',
  RL.FireDACPrintOperationalStatus in '..\infrastructure\RL.FireDACPrintOperationalStatus.pas',
  RL.PrintRequestJournalFile in '..\infrastructure\RL.PrintRequestJournalFile.pas',
  RL.PrintBackend in '..\application\RL.PrintBackend.pas',
  RL.PhysicalTestMode in '..\application\RL.PhysicalTestMode.pas',
  RL.PhysicalTestModeFile in '..\infrastructure\RL.PhysicalTestModeFile.pas',
  RL.PrintAgentPorts in '..\application\RL.PrintAgentPorts.pas',
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.Dialogs,
  Vcl.Forms,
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
  RL.SchemaCompatibility in '..\application\RL.SchemaCompatibility.pas',
  RL.StagedMigrations in '..\application\RL.StagedMigrations.pas',
  RL.MigrationManifest in '..\application\RL.MigrationManifest.pas',
  RL.DatabaseConnections in '..\application\RL.DatabaseConnections.pas',
  RL.DatabaseStartupStatus in '..\application\RL.DatabaseStartupStatus.pas',
  RL.Masters in '..\application\RL.Masters.pas',
  RL.PackingPlanner in '..\application\RL.PackingPlanner.pas',
  RL.DispatchDrafts in '..\application\RL.DispatchDrafts.pas',
  RL.DispatchEditor in '..\application\RL.DispatchEditor.pas',
  RL.DispatchIssue in '..\application\RL.DispatchIssue.pas',
  RL.DispatchIssueReview in '..\application\RL.DispatchIssueReview.pas',
  RL.DispatchWorkflow in '..\application\RL.DispatchWorkflow.pas',
  RL.FixedSlipModel in '..\application\RL.FixedSlipModel.pas',
  RL.FixedSlipLayout in '..\application\RL.FixedSlipLayout.pas',
  RL.SlipGeometry in '..\application\RL.SlipGeometry.pas',
  RL.SlipBitmap in '..\application\RL.SlipBitmap.pas',
  RL.SlipRender in '..\application\RL.SlipRender.pas',
  RL.SlipPreviewData in '..\application\RL.SlipPreviewData.pas',
  RL.WindowsSlipProof in '..\infrastructure\RL.WindowsSlipProof.pas',
  RL.LabelSetup in '..\application\RL.LabelSetup.pas',
  RL.FireDACLabelSetup in '..\infrastructure\RL.FireDACLabelSetup.pas',
  RL.LabelSetupForm in '..\presentation\RL.LabelSetupForm.pas',
  RL.ImportXml in '..\application\RL.ImportXml.pas',
  RL.ImportTable in '..\application\RL.ImportTable.pas',
  RL.ImportXlsx in '..\application\RL.ImportXlsx.pas',
  RL.DispatchImport in '..\application\RL.DispatchImport.pas',
  RL.FireDACDispatchImport in '..\infrastructure\RL.FireDACDispatchImport.pas',
  RL.ChooseRow in '..\presentation\RL.ChooseRow.pas',
  RL.PackingDialogs in '..\presentation\RL.PackingDialogs.pas',
  RL.ImportForm in '..\presentation\RL.ImportForm.pas',
  RL.SlipPreviewForm in '..\presentation\RL.SlipPreviewForm.pas',
  RL.DatabaseProfileFile in '..\infrastructure\RL.DatabaseProfileFile.pas',
  RL.FireDACConnector in '..\infrastructure\RL.FireDACConnector.pas',
  RL.FireDACMasters in '..\infrastructure\RL.FireDACMasters.pas',
  RL.FireDACDispatchDrafts in '..\infrastructure\RL.FireDACDispatchDrafts.pas',
  RL.DispatchTransitionJournalFile in '..\infrastructure\RL.DispatchTransitionJournalFile.pas',
  RL.WindowsCredentials in '..\infrastructure\RL.WindowsCredentials.pas',
  RL.DatabaseStartup in '..\infrastructure\RL.DatabaseStartup.pas',
  RL.FoundationForm in '..\presentation\RL.FoundationForm.pas',
  RL.MastersViewData in '..\presentation\RL.MastersViewData.pas',
  RL.MastersForm in '..\presentation\RL.MastersForm.pas',
  RL.DispatchForm in '..\presentation\RL.DispatchForm.pas',
  RL.DispatchListForm in '..\presentation\RL.DispatchListForm.pas',
  RL.PrintCenterForm in '..\presentation\RL.PrintCenterForm.pas';

// Links the project manifest: Windows visual styles and per-monitor DPI.
{$R *.res}

function MastersFactory(Profile: TDatabaseProfile): TFunc<IMastersOperations>;
begin
  Result :=
    function: IMastersOperations
    begin
      Result := CreateFireDACMastersService(Profile, TWindowsCredentialProvider.Create);
    end;
end;

function DispatchFactory(Profile: TDatabaseProfile): TFunc<TDispatchDraftService>;
begin
  Result :=
    function: TDispatchDraftService
    begin
      Result := CreateFireDACDispatchDraftService(Profile, TWindowsCredentialProvider.Create);
    end;
end;

function DispatchWorkflowFactory(Profile: TDatabaseProfile): TFunc<TDispatchWorkflowService>;
begin
  Result :=
    function: TDispatchWorkflowService
    begin
      Result := CreateFireDACDispatchWorkflowService(Profile, TWindowsCredentialProvider.Create);
    end;
end;

function DispatchIssueFactory(Profile: TDatabaseProfile): TFunc<TDispatchDraftService, TDispatchIssueReviewService>;
begin
  Result :=
    function(Drafts: TDispatchDraftService): TDispatchIssueReviewService
    begin
      Result := TDispatchIssueReviewService.Create(Drafts,
        CreateFireDACDispatchIssueStore(Profile, TWindowsCredentialProvider.Create),
        CreateFireDACDispatchIssueReviewSource(Profile, TWindowsCredentialProvider.Create),
        CreateWindowsSlipProofFactory);
    end;
end;

procedure RunPrintCenter(const ProfileFile: string; const InitialDispatch: TGUID);
var
  Profile: TDatabaseProfile;
  Catalog: IIssuedLabelCatalog;
  Repository: IPrintRequestRepository;
  Journal: IPrintRequestJournal;
  Workflow: TDispatchWorkflowService;
  Service: TPrintRequestService;
  Auth: TPrintCenterAuthorization;
  Policy: TPrintCenterProductionPolicy;
  Binding: TPrintCenterApprovedBinding;
  Controller: TPrintCenterController;
  QueueReader: IPrintCenterQueueReader;
  BindingReader: IPrintCenterBindingReader;
  QueueController: TPrintCenterQueueController;
  StatusReader: IPrintOperationalStatusReader;
  StatusController: TPrintStatusController;
  PrintCenterForm: TPrintCenterForm;
  OwnedByForm: Boolean;
begin
  Profile := Default(TDatabaseProfile);
  Catalog := nil;
  Repository := nil;
  Journal := nil;
  Workflow := nil;
  Service := nil;
  Controller := nil;
  QueueReader := nil;
  BindingReader := nil;
  QueueController := nil;
  StatusReader := nil;
  StatusController := nil;
  OwnedByForm := False;
  try
    Profile := ReadDatabaseProfile(ProfileFile);
    if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
      raise EDatabaseConnection.Create('A Print Center profile requires an operator or supervisor role.');
    CreateFireDACPrintRequestRepositories(Profile, TWindowsCredentialProvider.Create,
      Catalog, Repository);
    Workflow := CreateFireDACDispatchWorkflowService(Profile, TWindowsCredentialProvider.Create);
    Journal := TPrintRequestJournalFile.Create(ExtractFileDir(ExpandFileName(ProfileFile)),
      Repository.Scope);
    Service := TPrintRequestService.Create(Catalog, Repository, Journal,
      TStoredPrintProofValidator.Create, Profile.RestoreEpoch);
    Auth := PrintCenterAuthorizationForRole(Profile.RoleName);
    Policy := DefaultPrintCenterProductionPolicy;
    Binding := Default(TPrintCenterApprovedBinding);
    BindingReader := CreateFireDACPrintCenterBindingReader(Profile, TWindowsCredentialProvider.Create);
    Controller := TPrintCenterController.Create(Workflow, Catalog, Service, Auth, Policy, BindingReader);
    Controller.SetApprovedBinding(Binding);
    QueueReader := TPrintCenterProtectedQueueReader.Create(
      CreateFireDACPrintCenterQueueRepository(Profile, TWindowsCredentialProvider.Create));
    QueueController := TPrintCenterQueueController.Create(Service, QueueReader, Auth);
    StatusReader := CreateFireDACPrintOperationalStatusReader(Profile,
      TWindowsCredentialProvider.Create);
    StatusController := TPrintStatusController.Create(StatusReader, Auth, Policy,
      Profile.RestoreEpoch);
    PrintCenterForm := TPrintCenterForm.Create(Application);
    PrintCenterForm.Configure(Controller, QueueController, StatusController);
    OwnedByForm := True;
    if not IsEqualGUID(InitialDispatch, TGUID.Empty) then
      PrintCenterForm.RequestDispatch(InitialDispatch);
    PrintCenterForm.ShowModal;
    PrintCenterForm.Free;
  except
    on E: EDatabaseConnection do
      MessageDlg(E.Message, mtError, [mbOK], 0);
    on E: EPrintRequest do
      MessageDlg('Print Center could not be opened: ' + E.Message, mtError, [mbOK], 0);
    on E: Exception do
      MessageDlg('Print Center could not be opened. Check the approved profile and credentials.',
        mtError, [mbOK], 0);
  end;
  if not OwnedByForm then
  begin
    StatusController.Free;
    QueueController.Free;
    Controller.Free;
  end;
  Service.Free;
  Workflow.Free;
end;

procedure RunTestPrintCenter(const ProfileFile, SessionFile: string);
var
  Profile: TDatabaseProfile;
  Catalog: IIssuedLabelCatalog;
  Repository: IPrintRequestRepository;
  Journal: IPrintRequestJournal;
  Workflow: TDispatchWorkflowService;
  Service: TPrintRequestService;
  Auth: TPrintCenterAuthorization;
  Policy: TPrintCenterProductionPolicy;
  Binding: TPrintCenterApprovedBinding;
  Controller: TPrintCenterController;
  QueueReader: IPrintCenterQueueReader;
  BindingReader: IPrintCenterBindingReader;
  QueueController: TPrintCenterQueueController;
  StatusReader: IPrintOperationalStatusReader;
  StatusController: TPrintStatusController;
  PrintCenterForm: TPrintCenterForm;
  OwnedByForm: Boolean;
  Expected: TPhysicalTestExpected;
  Guard: IPhysicalTestGate;
  Session: TPhysicalTestSession;
  Clock: IPrinterClock;
  SelectOutcome: TPrintCenterOutcome;
begin
  Profile := Default(TDatabaseProfile);
  Catalog := nil;
  Repository := nil;
  Journal := nil;
  Workflow := nil;
  Service := nil;
  Controller := nil;
  QueueReader := nil;
  BindingReader := nil;
  QueueController := nil;
  StatusReader := nil;
  StatusController := nil;
  Guard := nil;
  OwnedByForm := False;
  try
    Profile := ReadDatabaseProfile(ProfileFile);
    if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
      raise EDatabaseConnection.Create('A Print Center profile requires an operator or supervisor role.');
    Clock := TSystemUtcClock.Create;
    Expected := Default(TPhysicalTestExpected);
    Expected.DatabaseGuid := Profile.ExpectedDatabaseIdentity;
    Expected.DatabaseAlias := Profile.DatabaseAlias;
    Guard := TPhysicalTestGuard.Create(SessionFile, Expected, Clock);
    Guard.CheckSession;
    Session := Guard.SessionSnapshot;
    CreateFireDACPrintRequestRepositories(Profile, TWindowsCredentialProvider.Create,
      Catalog, Repository);
    Workflow := CreateFireDACDispatchWorkflowService(Profile, TWindowsCredentialProvider.Create);
    Journal := TPrintRequestJournalFile.Create(ExtractFileDir(ExpandFileName(ProfileFile)),
      Repository.Scope);
    Service := TPrintRequestService.Create(Catalog, Repository, Journal,
      TStoredPrintProofValidator.Create, Profile.RestoreEpoch, Guard);
    Auth := PrintCenterAuthorizationForRole(Profile.RoleName);
    Policy := PhysicalTestPrintCenterPolicy(Guard <> nil);
    Binding := Default(TPrintCenterApprovedBinding);
    BindingReader := CreateFireDACPrintCenterBindingReader(Profile, TWindowsCredentialProvider.Create);
    Controller := TPrintCenterController.Create(Workflow, Catalog, Service, Auth, Policy,
      BindingReader, Guard);
    Controller.SetApprovedBinding(Binding);
    QueueReader := TPrintCenterProtectedQueueReader.Create(
      CreateFireDACPrintCenterQueueRepository(Profile, TWindowsCredentialProvider.Create));
    QueueController := TPrintCenterQueueController.Create(Service, QueueReader, Auth);
    StatusReader := CreateFireDACPrintOperationalStatusReader(Profile,
      TWindowsCredentialProvider.Create);
    StatusController := TPrintStatusController.Create(StatusReader, Auth, Policy,
      Profile.RestoreEpoch);
    SelectOutcome := Controller.SelectBinding(Session.BindingHash);
    if SelectOutcome <> pcoSuccess then
      raise EPhysicalTestRefused.Create('TEST_BINDING_UNAVAILABLE', Controller.LastDetail);
    Guard.CheckBinding(Controller.Binding.QueueName, Controller.Binding.HostName,
      Controller.Binding.ProfileID, Controller.Binding.ProfileRevision,
      Controller.Binding.BindingHash);
    PrintCenterForm := TPrintCenterForm.Create(Application);
    PrintCenterForm.Configure(Controller, QueueController, StatusController);
    OwnedByForm := True;
    PrintCenterForm.ShowModal;
    PrintCenterForm.Free;
  except
    on E: EPhysicalTestRefused do
      MessageDlg('TEST PRINTING refused: ' + E.Message, mtError, [mbOK], 0);
    on E: EDatabaseConnection do
      MessageDlg(E.Message, mtError, [mbOK], 0);
    on E: EPrintRequest do
      MessageDlg('Print Center could not be opened: ' + E.Message, mtError, [mbOK], 0);
    on E: Exception do
      MessageDlg('Print Center could not be opened. Check the approved profile, test session and credentials.',
        mtError, [mbOK], 0);
  end;
  if not OwnedByForm then
  begin
    StatusController.Free;
    QueueController.Free;
    Controller.Free;
  end;
  Service.Free;
  Workflow.Free;
end;

procedure RunImport(const Profile: TDatabaseProfile);
var
  ImportForm: TImportForm;
begin
  ImportForm := TImportForm.CreateForService(
    function: TDispatchImportService
    var
      Drafts: TDispatchDraftService;
    begin
      Drafts := CreateFireDACDispatchDraftService(Profile, TWindowsCredentialProvider.Create);
      try
        Result := TDispatchImportService.Create(Drafts,
          CreateFireDACDispatchImportStore(Profile, TWindowsCredentialProvider.Create, Drafts.Limits));
      except
        Drafts.Free;
        raise;
      end;
    end);
  try
    ImportForm.ShowModal;
  finally
    ImportForm.Free;
  end;
end;

// Lookup only: a dispatch profile never has the administrator role.
procedure RunMastersLookup(const Profile: TDatabaseProfile);
var
  MastersForm: TMastersForm;
begin
  MastersForm := TMastersForm.Create(nil);
  try
    MastersForm.Configure(MastersFactory(Profile), False);
    MastersForm.ShowModal;
  finally
    MastersForm.Free;
  end;
end;

procedure RunDispatch(const ProfileFile: string);
var
  Profile: TDatabaseProfile;
  DispatchForm: TDispatchForm;
begin
  try
    Profile := ReadDatabaseProfile(ProfileFile);
    if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
      raise EDatabaseConnection.Create('A dispatch profile requires an operator or supervisor role.');
  except
    on E: EDatabaseConnection do
    begin
      MessageDlg(E.Message, mtError, [mbOK], 0);
      Exit;
    end;
    else
    begin
      MessageDlg('The dispatch database profile could not be read.', mtError, [mbOK], 0);
      Exit;
    end;
  end;
  Application.CreateForm(TDispatchForm, DispatchForm);
  DispatchForm.Configure(DispatchFactory(Profile), DispatchWorkflowFactory(Profile), Profile.RoleName = 'RL_SUPERVISOR',
    CreateWindowsSlipProofFactory, CreateFireDACIssuedSlipReader(Profile, TWindowsCredentialProvider.Create));
  // The database also refuses to issue for any other role.
  if Profile.RoleName = 'RL_SUPERVISOR' then
    DispatchForm.SetIssueFactory(DispatchIssueFactory(Profile));
  DispatchForm.SetImportHandler(
    procedure
    begin
      RunImport(Profile);
    end);
  DispatchForm.SetMastersHandler(
    procedure
    begin
      RunMastersLookup(Profile);
    end);
  DispatchForm.SetPrintCenterHandler(
    procedure(DispatchID: TGUID)
    begin
      RunPrintCenter(ProfileFile, DispatchID);
    end);
  Application.Run;
end;

procedure RunLabelSetups(const Profile: TDatabaseProfile);
var
  SetupForm: TLabelSetupForm;
begin
  SetupForm := TLabelSetupForm.CreateForService(TLabelSetupService.Create(
    CreateFireDACLabelSetupStore(Profile, TWindowsCredentialProvider.Create), CreateWindowsSlipProofFactory));
  try
    SetupForm.ShowModal;
  finally
    SetupForm.Free;
  end;
end;

procedure RunMasters(const ProfileFile: string);
var
  Profile: TDatabaseProfile;
  MastersForm: TMastersForm;
begin
  try
    Profile := ReadDatabaseProfile(ProfileFile);
    if (Profile.RoleName <> 'RL_ADMIN') and (Profile.RoleName <> 'RL_OPERATOR') and
       (Profile.RoleName <> 'RL_SUPERVISOR') then
      raise EDatabaseConnection.Create('A Masters profile requires an administrator, operator or supervisor role.');
  except
    on E: EDatabaseConnection do
    begin
      MessageDlg(E.Message, mtError, [mbOK], 0);
      Exit;
    end;
    else
    begin
      MessageDlg('The Masters database profile could not be read.', mtError, [mbOK], 0);
      Exit;
    end;
  end;
  Application.CreateForm(TMastersForm, MastersForm);
  MastersForm.Configure(MastersFactory(Profile), Profile.RoleName = 'RL_ADMIN');
  // The database also refuses label setups for any other role.
  if Profile.RoleName = 'RL_ADMIN' then
    MastersForm.SetLabelSetupHandler(
      procedure
      begin
        RunLabelSetups(Profile);
      end);
  Application.Run;
end;

procedure RunFoundation;
var
  MainForm: TFoundationForm;
  ProfileFile: string;
  Worker: TThread;
begin
  Worker := nil;
  Application.CreateForm(TFoundationForm, MainForm);
  try
    if ReadDatabaseCheckArgument(ProfileFile) then
      MainForm.WatchDatabaseCheck(BeginDatabaseCheck(ProfileFile, Worker))
    else if ParamCount <> 0 then
      MainForm.ShowDatabaseStatus(dsFailed);
    Application.Run;
  finally
    // Keep FireDAC units initialized until the worker releases its session.
    if Worker <> nil then
    begin
      Worker.WaitFor;
      Worker.Free;
      Worker := nil;
    end;
  end;
end;

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'Radhe Labels';
  if (ParamCount = 2) and SameText(ParamStr(1), '--masters') then
    RunMasters(ParamStr(2))
  else if (ParamCount = 2) and SameText(ParamStr(1), '--dispatch') then
    RunDispatch(ParamStr(2))
  else if (ParamCount = 2) and SameText(ParamStr(1), '--print-center') then
    RunPrintCenter(ParamStr(2), TGUID.Empty)
  else if (ParamCount = 3) and SameText(ParamStr(1), '--test-print-center') then
    RunTestPrintCenter(ParamStr(2), ParamStr(3))
  else
    RunFoundation;
end.

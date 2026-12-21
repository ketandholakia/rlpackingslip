program RadheLabels;

uses
  RL.IssuedLabelCatalog in '..\application\RL.IssuedLabelCatalog.pas',
  RL.PrintRequestTypes in '..\application\RL.PrintRequestTypes.pas',
  RL.PrintSelection in '..\application\RL.PrintSelection.pas',
  RL.PrintRequestFingerprint in '..\application\RL.PrintRequestFingerprint.pas',
  RL.PrintRequests in '..\application\RL.PrintRequests.pas',
  RL.PrintProofValidation in '..\application\RL.PrintProofValidation.pas',
  RL.FireDACPrintRequests in '..\infrastructure\RL.FireDACPrintRequests.pas',
  RL.PrintRequestJournalFile in '..\infrastructure\RL.PrintRequestJournalFile.pas',
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.Dialogs,
  Vcl.Forms,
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
  RL.DispatchWorkflow in '..\application\RL.DispatchWorkflow.pas',
  RL.FixedSlipModel in '..\application\RL.FixedSlipModel.pas',
  RL.FixedSlipLayout in '..\application\RL.FixedSlipLayout.pas',
  RL.SlipGeometry in '..\application\RL.SlipGeometry.pas',
  RL.SlipBitmap in '..\application\RL.SlipBitmap.pas',
  RL.SlipRender in '..\application\RL.SlipRender.pas',
  RL.SlipPreviewData in '..\application\RL.SlipPreviewData.pas',
  RL.WindowsSlipProof in '..\infrastructure\RL.WindowsSlipProof.pas',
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
  RL.DispatchListForm in '..\presentation\RL.DispatchListForm.pas';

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
  Application.Run;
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
    Worker.Free;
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
  else
    RunFoundation;
end.

program RadheLabels;

uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Vcl.Dialogs,
  Vcl.Forms,
  FireDAC.ConsoleUI.Wait,
  RL.SchemaCompatibility in '..\application\RL.SchemaCompatibility.pas',
  RL.MigrationManifest in '..\application\RL.MigrationManifest.pas',
  RL.DatabaseConnections in '..\application\RL.DatabaseConnections.pas',
  RL.DatabaseStartupStatus in '..\application\RL.DatabaseStartupStatus.pas',
  RL.Masters in '..\application\RL.Masters.pas',
  RL.DatabaseProfileFile in '..\infrastructure\RL.DatabaseProfileFile.pas',
  RL.FireDACConnector in '..\infrastructure\RL.FireDACConnector.pas',
  RL.FireDACMasters in '..\infrastructure\RL.FireDACMasters.pas',
  RL.WindowsCredentials in '..\infrastructure\RL.WindowsCredentials.pas',
  RL.DatabaseStartup in '..\infrastructure\RL.DatabaseStartup.pas',
  RL.FoundationForm in '..\presentation\RL.FoundationForm.pas',
  RL.MastersViewData in '..\presentation\RL.MastersViewData.pas',
  RL.MastersForm in '..\presentation\RL.MastersForm.pas';

function MastersFactory(Profile: TDatabaseProfile): TFunc<IMastersOperations>;
begin
  Result :=
    function: IMastersOperations
    begin
      Result := CreateFireDACMastersService(Profile, TWindowsCredentialProvider.Create);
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
  else
    RunFoundation;
end.

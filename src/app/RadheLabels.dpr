program RadheLabels;

uses
  System.Classes,
  Vcl.Forms,
  FireDAC.ConsoleUI.Wait,
  RL.SchemaCompatibility in '..\application\RL.SchemaCompatibility.pas',
  RL.MigrationManifest in '..\application\RL.MigrationManifest.pas',
  RL.DatabaseConnections in '..\application\RL.DatabaseConnections.pas',
  RL.DatabaseStartupStatus in '..\application\RL.DatabaseStartupStatus.pas',
  RL.DatabaseProfileFile in '..\infrastructure\RL.DatabaseProfileFile.pas',
  RL.FireDACConnector in '..\infrastructure\RL.FireDACConnector.pas',
  RL.WindowsCredentials in '..\infrastructure\RL.WindowsCredentials.pas',
  RL.DatabaseStartup in '..\infrastructure\RL.DatabaseStartup.pas',
  RL.FoundationForm in '..\presentation\RL.FoundationForm.pas';

var
  MainForm: TFoundationForm;
  ProfileFile: string;
  Worker: TThread;

begin
  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'Radhe Labels';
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
end.

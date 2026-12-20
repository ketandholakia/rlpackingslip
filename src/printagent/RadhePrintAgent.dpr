program RadhePrintAgent;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Winapi.Windows,
  FireDAC.ConsoleUI.Wait,
  RL.SchemaCompatibility in '..\application\RL.SchemaCompatibility.pas',
  RL.StagedMigrations in '..\application\RL.StagedMigrations.pas',
  RL.MigrationManifest in '..\application\RL.MigrationManifest.pas',
  RL.DatabaseConnections in '..\application\RL.DatabaseConnections.pas',
  RL.DatabaseStartupStatus in '..\application\RL.DatabaseStartupStatus.pas',
  RL.DatabaseProfileFile in '..\infrastructure\RL.DatabaseProfileFile.pas',
  RL.FireDACConnector in '..\infrastructure\RL.FireDACConnector.pas',
  RL.WindowsCredentials in '..\infrastructure\RL.WindowsCredentials.pas',
  RL.DatabaseStartup in '..\infrastructure\RL.DatabaseStartup.pas',
  RL.PrintAgent in '..\application\RL.PrintAgent.pas',
  RL.WindowsPrintAgentLock in '..\infrastructure\RL.WindowsPrintAgentLock.pas',
  RL.FireDACPrintAgentQueue in '..\infrastructure\RL.FireDACPrintAgentQueue.pas';

const
  HeartbeatIntervalMs = 5000;

procedure ShowUsage;
begin
  Writeln('RadhePrintAgent --check-database <local-profile.ini>');
  Writeln('RadhePrintAgent --heartbeat <local-profile.ini> <generation> <count>');
  Writeln('RadhePrintAgent --probe-claim <local-profile.ini> <generation>');
  ExitCode := 2;
end;

procedure Run;
var
  ProfileFile: string;
  Profile: TDatabaseProfile;
  Agent: TPrintAgent;
  Generation: Int64;
  Count, Index: Integer;
  Probe, SendHeartbeats: Boolean;
begin
  if ReadDatabaseCheckArgument(ProfileFile) then
  begin
    if CheckDatabaseStartup(ProfileFile) = dsVerified then
      Writeln('Database verified.')
    else
    begin
      Writeln('Database verification failed. Check the approved profile and credentials.');
      ExitCode := 1;
    end;
    Exit;
  end;

  Probe := (ParamCount = 3) and SameText(ParamStr(1), '--probe-claim');
  SendHeartbeats := (ParamCount = 4) and SameText(ParamStr(1), '--heartbeat');
  if (not Probe and not SendHeartbeats) or
     not TryStrToInt64(ParamStr(3), Generation) or (Generation <= 0) then
  begin
    ShowUsage;
    Exit;
  end;
  Count := 0;
  if SendHeartbeats and (not TryStrToInt(ParamStr(4), Count) or (Count <= 0)) then
  begin
    ShowUsage;
    Exit;
  end;

  try
    Profile := ReadDatabaseProfile(ParamStr(2));
    Agent := TPrintAgent.Create(TWindowsPrintAgentLock.Create,
      CreateFireDACPrintAgentQueueFactory(Profile, TWindowsCredentialProvider.Create), Generation);
    try
      if Probe then
      begin
        case Agent.ProbeClaim of
          cpNoCandidate: Writeln('No eligible print attempt.');
          cpRolledBack: Writeln('Fenced claim verified and rolled back.');
        end;
      end
      else
      begin
        for Index := 1 to Count do
        begin
          if Index > 1 then
            Sleep(HeartbeatIntervalMs);
          Agent.Heartbeat;
        end;
        Writeln('Requested heartbeats acknowledged.');
      end;
    finally
      Agent.Free;
    end;
  except
    on E: EPrintAgentAlreadyRunning do
    begin
      Writeln(E.Message);
      ExitCode := 3;
    end;
    on E: EPrintAgentError do
    begin
      Writeln(E.Message);
      ExitCode := 1;
    end;
    else
    begin
      Writeln('Print agent stopped. Check the approved profile and database setup.');
      ExitCode := 1;
    end;
  end;
end;

begin
  Run;
end.

program RadhePrintAgent;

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
  RL.PrintAgentConfig in '..\application\RL.PrintAgentConfig.pas',
  RL.PrintAgentConfigFile in '..\infrastructure\RL.PrintAgentConfigFile.pas',
  RL.PrintAgentDiagnostics in '..\application\RL.PrintAgentDiagnostics.pas',
  RL.PrintAgentLifecycle in '..\application\RL.PrintAgentLifecycle.pas',
  RL.PrintAgentPorts in '..\application\RL.PrintAgentPorts.pas',
  RL.PrintAgentQueueContract in '..\application\RL.PrintAgentQueueContract.pas',
  RL.PrintAgentRuntime in '..\application\RL.PrintAgentRuntime.pas',
  RL.PrintAgentStatus in '..\application\RL.PrintAgentStatus.pas',
  RL.PrintBackend in '..\application\RL.PrintBackend.pas',
  RL.PrintFailureInjection in '..\application\RL.PrintFailureInjection.pas',
  RL.PrintRecovery in '..\application\RL.PrintRecovery.pas',
  RL.PhysicalTestMode in '..\application\RL.PhysicalTestMode.pas',
  RL.PhysicalTestModeFile in '..\infrastructure\RL.PhysicalTestModeFile.pas',
  RL.WindowsPrintAgentLock in '..\infrastructure\RL.WindowsPrintAgentLock.pas',
  RL.FireDACPrintAgentQueue in '..\infrastructure\RL.FireDACPrintAgentQueue.pas';

const
  HeartbeatIntervalMs = 5000;

procedure ShowUsage;
begin
  Writeln('RadhePrintAgent --check-database <local-profile.ini>');
  Writeln('RadhePrintAgent --heartbeat <local-profile.ini> <generation> <count>');
  Writeln('RadhePrintAgent --probe-claim <local-profile.ini> <generation>');
  Writeln('RadhePrintAgent --agent <local-profile.ini>');
  Writeln('RadhePrintAgent --prepare-test-session <local-test-session.json>');
  Writeln('RadhePrintAgent --test-agent <agent-config.ini> <local-test-session.json>');
  ExitCode := 2;
end;

procedure Run;
var
  ProfileFile: string;
  Profile: TDatabaseProfile;
  Agent: TPrintAgent;
  Generation: Int64;
  Count, Index: Integer;
  Probe, SendHeartbeats, RunAgent, RunTestAgent, PrepareTest: Boolean;
  Config: TAgentConfiguration;
  Runtime: TPrintAgentRuntime;
  Outcome: TAgentStartOutcome;
  Delay: IPrintAgentDelay;
  Expected: TPhysicalTestExpected;
  Guard: IPhysicalTestGate;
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

  PrepareTest := (ParamCount = 2) and SameText(ParamStr(1), '--prepare-test-session');
  if PrepareTest then
  begin
    try
      InitializePhysicalTestLedger(ParamStr(2), TSystemUtcClock.Create.NowUtc);
      Writeln('Test session label ledger prepared.');
    except
      on E: EPhysicalTestRefused do
      begin
        Writeln('TEST PRINTING refused: ', E.Message);
        ExitCode := 6;
      end;
      on E: Exception do
      begin
        Writeln('The test session ledger could not be prepared.');
        ExitCode := 1;
      end;
    end;
    Exit;
  end;

  RunTestAgent := (ParamCount = 3) and SameText(ParamStr(1), '--test-agent');
  if RunTestAgent then
  begin
    try
      Config := ReadAgentConfiguration(ParamStr(2));
      Expected := Default(TPhysicalTestExpected);
      Expected.DatabaseGuid := Config.DatabaseProfile.ExpectedDatabaseIdentity;
      Expected.DatabaseAlias := Config.DatabaseProfile.DatabaseAlias;
      Expected.Host := Config.HostIdentity;
      Expected.ProfileID := Config.PrinterProfileID;
      Expected.ProfileRevision := Config.PrinterProfileRevision;
      Guard := TPhysicalTestGuard.Create(ParamStr(3), Expected, TSystemUtcClock.Create);
      Runtime := TPrintAgentRuntime.Create(Config, TWindowsPrintAgentLock.Create,
        CreateFireDACPrintAgentQueueConnectionFactory(Config.DatabaseProfile,
          TWindowsCredentialProvider.Create), nil, TSystemUtcClock.Create,
        nil, nil, Guard);
      try
        Outcome := Runtime.Start;
        Writeln('Agent start outcome: ', AgentStartOutcomeCode(Outcome));
        Writeln('Agent lifecycle state: ', AgentLifecycleStateCode(Runtime.State));
        if Outcome = asoTestModeRefused then
        begin
          Writeln('TEST PRINTING refused before opening any job; check the test session, expiry, host, profile, binding and label ledger.');
          ExitCode := 6;
        end
        else if Outcome = asoBackendUnavailable then
        begin
          Writeln('Test session accepted, but no physical test printer backend is wired in Stage 1; real printer details and a separately approved test backend are required.');
          ExitCode := 4;
        end
        else if Outcome <> asoReady then
          ExitCode := 1;
      finally
        Runtime.Stop;
        Runtime.Free;
      end;
    except
      on E: EPhysicalTestRefused do
      begin
        Writeln('TEST PRINTING refused: ', E.Message);
        ExitCode := 6;
      end;
      on E: EPrintAgentConfig do
      begin
        Writeln('Agent configuration failed: ', E.Message);
        ExitCode := 1;
      end;
      on E: EPrintAgentError do
      begin
        Writeln(E.Message);
        ExitCode := 1;
      end;
      else
      begin
        Writeln('Print agent stopped. Check the approved configuration and test session.');
        ExitCode := 1;
      end;
    end;
    Exit;
  end;

  RunAgent := (ParamCount = 2) and SameText(ParamStr(1), '--agent');
  if RunAgent then
  begin
    try
      Config := ReadAgentConfiguration(ParamStr(2));
      Runtime := TPrintAgentRuntime.Create(Config, TWindowsPrintAgentLock.Create,
        CreateFireDACPrintAgentQueueConnectionFactory(Config.DatabaseProfile,
          TWindowsCredentialProvider.Create), nil, TSystemUtcClock.Create);
      try
        Outcome := Runtime.Start;
        Writeln('Agent start outcome: ', AgentStartOutcomeCode(Outcome));
        Writeln('Agent lifecycle state: ', AgentLifecycleStateCode(Runtime.State));
        if Outcome = asoBackendUnavailable then
        begin
          Writeln('BackendUnavailable: no qualified production printer backend; submission disabled.');
          ExitCode := 4;
        end
        else if Outcome = asoContractGap then
        begin
          Writeln('ContractGap: protected queue surface is insufficient for safe processing.');
          ExitCode := 5;
        end
        else if Outcome <> asoReady then
          ExitCode := 1;
      finally
        Runtime.Stop;
        Runtime.Free;
      end;
    except
      on E: EPrintAgentConfig do
      begin
        Writeln('Agent configuration failed: ', E.Message);
        ExitCode := 1;
      end;
      on E: EPrintAgentError do
      begin
        Writeln(E.Message);
        ExitCode := 1;
      end;
      else
      begin
        Writeln('Print agent stopped. Check the approved configuration and database setup.');
        ExitCode := 1;
      end;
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
        Delay := TEventAgentDelay.Create;
        for Index := 1 to Count do
        begin
          if Index > 1 then
            Delay.Wait(HeartbeatIntervalMs, nil);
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

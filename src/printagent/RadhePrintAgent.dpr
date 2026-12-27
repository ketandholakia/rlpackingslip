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
  RL.SupervisedTestExit in '..\application\RL.SupervisedTestExit.pas',
  RL.PhysicalTestModeFile in '..\infrastructure\RL.PhysicalTestModeFile.pas',
  RL.PhysicalTestPrintBackend in '..\infrastructure\RL.PhysicalTestPrintBackend.pas',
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
  Clock: IPrinterClock;
  Runner: IPhysicalTestDiscoveryRunner;
  Provider: IPhysicalTestBackendProvider;
  Iteration: TAgentIterationResult;
  Verdict: TSupervisedTestVerdict;
  LastWait: TAgentIterationOutcome;
  StartedUtc: TDateTime;
  RemainingMs, DelayMs: Integer;
  StopLoop, NoAttempt: Boolean;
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
      Clock := TSystemUtcClock.Create;
      Guard := TPhysicalTestGuard.Create(ParamStr(3), Expected, Clock);
      // The supervised test path resolves one real Windows print backend per
      // attempt, after the gate accepts the claim and before authorization, so
      // every refusal lands in the safe ledger. Discovery work runs on the
      // detached runner under the configured attempt budgets. Production
      // starts never wire a backend or a provider.
      Runner := TPhysicalTestDiscoveryRunner.Create;
      Provider := TPhysicalTestBackendProvider.Create(Guard, Clock,
        Config.HostIdentity, Config.TestPreOpenJobBudgetMs,
        Config.TestRecheckBudgetMs, Runner);
      Runtime := TPrintAgentRuntime.Create(Config, TWindowsPrintAgentLock.Create,
        CreateFireDACPrintAgentQueueConnectionFactory(Config.DatabaseProfile,
          TWindowsCredentialProvider.Create), nil, Clock,
        nil, nil, Guard, Provider);
      try
        Outcome := Runtime.Start;
        Writeln('Agent start outcome: ', AgentStartOutcomeCode(Outcome));
        Writeln('Agent lifecycle state: ', AgentLifecycleStateCode(Runtime.State));
        if Outcome = asoTestModeRefused then
        begin
          Writeln('TEST PRINTING refused before opening any job; check the test session, expiry, host, profile, binding and label ledger.');
          ExitCode := 6;
        end
        else if Outcome = asoReady then
        begin
          // One supervised attempt only: poll until the first claim settles or
          // the approved wait window expires. No background worker is started,
          // and the first non-idle outcome ends the run.
          Delay := TEventAgentDelay.Create;
          StartedUtc := Clock.NowUtc;
          StopLoop := False;
          NoAttempt := False;
          LastWait := aioIdle;
          while not StopLoop do
          begin
            Iteration := Runtime.RunSingleIteration;
            case Iteration.Outcome of
              aioIdle, aioNoCandidate, aioQueueHeld:
                begin
                  LastWait := Iteration.Outcome;
                  RemainingMs := Config.TestAttemptWaitMs -
                    Round((Clock.NowUtc - StartedUtc) * MSecsPerDay);
                  if RemainingMs <= 0 then
                  begin
                    StopLoop := True;
                    NoAttempt := True;
                  end
                  else
                  begin
                    DelayMs := Config.IdlePollMs;
                    if DelayMs > RemainingMs then DelayMs := RemainingMs;
                    Delay.Wait(DelayMs, nil);
                  end;
                end;
            else
              begin
                StopLoop := True;
                Writeln('Agent iteration outcome: ',
                  AgentIterationOutcomeCode(Iteration.Outcome));
                if Iteration.Detail <> '' then
                  Writeln('Detail: ', Iteration.Detail);
                if Iteration.Outcome in [aioProcessed, aioTestModeRefused,
                  aioRecoveryRequired] then
                  Writeln('Test attempt outcome: ',
                    AttemptOutcomeCode(Iteration.Attempt.Outcome));
                Verdict := SupervisedTestSettledVerdict(Iteration, Guard.Status);
                Writeln(Verdict.Summary);
                if Verdict.Guidance <> '' then
                  Writeln(Verdict.Guidance);
                ExitCode := Verdict.ExitCode;
              end;
            end;
          end;
          if NoAttempt then
          begin
            Verdict := SupervisedTestWaitExpiredVerdict(LastWait, Guard.Status);
            Writeln(Verdict.Summary);
            if Verdict.Guidance <> '' then
              Writeln(Verdict.Guidance);
            ExitCode := Verdict.ExitCode;
          end;
        end
        else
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

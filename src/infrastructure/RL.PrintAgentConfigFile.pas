unit RL.PrintAgentConfigFile;

interface

uses
  RL.PrintAgentConfig;

function ReadAgentConfiguration(const FileName: string): TAgentConfiguration;

implementation

uses
  System.SysUtils,
  System.IniFiles,
  RL.DatabaseProfileFile;

function ReadAgentConfiguration(const FileName: string): TAgentConfiguration;
const
  Section = 'Agent';
var
  Settings: TMemIniFile;
  Generation, ProfileID: Int64;
  ProfileRevision: Integer;
begin
  Result := DefaultAgentConfiguration;
  Result.DatabaseProfile := ReadDatabaseProfile(FileName);
  Settings := TMemIniFile.Create(FileName, TEncoding.UTF8);
  try
    Result.AgentIdentity := Trim(Settings.ReadString(Section, 'AgentIdentity', ''));
    Result.HostIdentity := Trim(Settings.ReadString(Section, 'HostIdentity', ''));
    Generation := 0;
    if not TryStrToInt64(Trim(Settings.ReadString(Section, 'Generation', '')), Generation) then
      Generation := 0;
    Result.Generation := Generation;
    ProfileID := 0;
    if not TryStrToInt64(Trim(Settings.ReadString(Section, 'PrinterProfileID', '')), ProfileID) then
      ProfileID := 0;
    Result.PrinterProfileID := ProfileID;
    ProfileRevision := 0;
    if not TryStrToInt(Trim(Settings.ReadString(Section, 'PrinterProfileRevision', '')), ProfileRevision) then
      ProfileRevision := 0;
    Result.PrinterProfileRevision := ProfileRevision;
    Result.PollIntervalMs := Settings.ReadInteger(Section, 'PollIntervalMs', Result.PollIntervalMs);
    Result.IdlePollMs := Settings.ReadInteger(Section, 'IdlePollMs', Result.IdlePollMs);
    Result.HeartbeatIntervalMs := Settings.ReadInteger(Section, 'HeartbeatIntervalMs', Result.HeartbeatIntervalMs);
    Result.HeartbeatStaleMs := Settings.ReadInteger(Section, 'HeartbeatStaleMs', Result.HeartbeatStaleMs);
    Result.ReconnectInitialMs := Settings.ReadInteger(Section, 'ReconnectInitialMs', Result.ReconnectInitialMs);
    Result.ReconnectMaxMs := Settings.ReadInteger(Section, 'ReconnectMaxMs', Result.ReconnectMaxMs);
    Result.ConnectTimeoutMs := Settings.ReadInteger(Section, 'ConnectTimeoutMs', Result.ConnectTimeoutMs);
    Result.ShutdownTimeoutMs := Settings.ReadInteger(Section, 'ShutdownTimeoutMs', Result.ShutdownTimeoutMs);
    Result.DiagnosticsEnabled := Settings.ReadBool(Section, 'DiagnosticsEnabled', Result.DiagnosticsEnabled);
    Result.DiagnosticsLimit := Settings.ReadInteger(Section, 'DiagnosticsLimit', Result.DiagnosticsLimit);
    Result.TestPreOpenJobBudgetMs := Settings.ReadInteger(Section, 'TestPreOpenJobBudgetMs',
      Result.TestPreOpenJobBudgetMs);
    Result.TestRecheckBudgetMs := Settings.ReadInteger(Section, 'TestRecheckBudgetMs',
      Result.TestRecheckBudgetMs);
    Result.TestAttemptWaitMs := Settings.ReadInteger(Section, 'TestAttemptWaitMs',
      Result.TestAttemptWaitMs);
  finally
    Settings.Free;
  end;
  ValidateAgentConfiguration(Result);
end;

end.

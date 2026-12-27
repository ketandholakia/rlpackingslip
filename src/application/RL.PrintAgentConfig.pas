unit RL.PrintAgentConfig;

interface

uses
  System.SysUtils,
  RL.DatabaseConnections;

type
  EPrintAgentConfig = class(Exception);

  TAgentConfiguration = record
    DatabaseProfile: TDatabaseProfile;
    AgentIdentity: string;
    HostIdentity: string;
    Generation: Int64;
    PrinterProfileID: Int64;
    PrinterProfileRevision: Integer;
    PollIntervalMs: Integer;
    IdlePollMs: Integer;
    HeartbeatIntervalMs: Integer;
    HeartbeatStaleMs: Integer;
    ReconnectInitialMs: Integer;
    ReconnectMaxMs: Integer;
    ConnectTimeoutMs: Integer;
    ShutdownTimeoutMs: Integer;
    DiagnosticsEnabled: Boolean;
    DiagnosticsLimit: Integer;
    // Supervised physical test path only. Zero disables a discovery budget;
    // the production agent never consults them.
    TestPreOpenJobBudgetMs: Integer;
    TestRecheckBudgetMs: Integer;
    TestAttemptWaitMs: Integer;
  end;

function DefaultAgentConfiguration: TAgentConfiguration;
procedure ValidateAgentConfiguration(const Configuration: TAgentConfiguration);
function HeartbeatWindowCompatible(const Configuration: TAgentConfiguration): Boolean;

implementation

const
  MinPollMs = 10;
  MaxPollMs = 60000;
  MinHeartbeatMs = 1000;
  MaxHeartbeatMs = 15000;
  MaxHeartbeatStaleMs = 120000;
  MaxReconnectMs = 300000;
  MaxTimeoutMs = 300000;
  MaxDiagnosticsLimit = 10000;
  MinTestBudgetMs = 100;
  MaxTestBudgetMs = 120000;
  MinTestAttemptWaitMs = 1000;
  MaxTestAttemptWaitMs = 3600000;

function DefaultAgentConfiguration: TAgentConfiguration;
begin
  Result := Default(TAgentConfiguration);
  Result.PollIntervalMs := 1000;
  Result.IdlePollMs := 2000;
  Result.HeartbeatIntervalMs := 5000;
  Result.HeartbeatStaleMs := 20000;
  Result.ReconnectInitialMs := 1000;
  Result.ReconnectMaxMs := 30000;
  Result.ConnectTimeoutMs := 10000;
  Result.ShutdownTimeoutMs := 15000;
  Result.DiagnosticsEnabled := True;
  Result.DiagnosticsLimit := 256;
  Result.TestPreOpenJobBudgetMs := 12000;
  Result.TestRecheckBudgetMs := 3000;
  Result.TestAttemptWaitMs := 60000;
end;

function IsSafeIdentity(const Value: string; MaxLength: Integer): Boolean;
var
  C: Char;
begin
  if (Value = '') or (Length(Value) > MaxLength) then Exit(False);
  for C in Value do
    if not CharInSet(C, ['0'..'9', 'A'..'Z', 'a'..'z', '.', '-', '_', '@']) then Exit(False);
  Result := True;
end;

function CanonicalEpoch(const Value: string): Boolean;
var
  Canonical: string;
begin
  Result := False;
  if Length(Value) <> 36 then Exit;
  try
    Canonical := UpperCase(Copy(GUIDToString(StringToGUID('{' + Value + '}')), 2, 36));
    Result := Canonical = Value;
  except
    on E: Exception do Result := False;
  end;
end;

procedure ValidateAgentConfiguration(const Configuration: TAgentConfiguration);
begin
  if Configuration.DatabaseProfile.RoleName <> 'RL_AGENT' then
    raise EPrintAgentConfig.Create('An RL_AGENT database profile is required.');
  try
    ValidateDatabaseProfile(Configuration.DatabaseProfile);
  except
    on E: Exception do raise EPrintAgentConfig.Create('The database profile is invalid.');
  end;
  if not CanonicalEpoch(Configuration.DatabaseProfile.RestoreEpoch) then
    raise EPrintAgentConfig.Create('A canonical restore epoch is required.');
  if not IsSafeIdentity(Configuration.AgentIdentity, 80) then
    raise EPrintAgentConfig.Create('The agent identity is invalid.');
  if not IsSafeIdentity(Configuration.HostIdentity, 255) then
    raise EPrintAgentConfig.Create('The designated host identity is invalid.');
  if Configuration.Generation <= 0 then
    raise EPrintAgentConfig.Create('The approved agent generation must be positive.');
  if (Configuration.PrinterProfileID <= 0) or (Configuration.PrinterProfileRevision <= 0) then
    raise EPrintAgentConfig.Create('The approved printer profile identity and revision must be positive.');
  if (Configuration.PollIntervalMs < MinPollMs) or (Configuration.PollIntervalMs > MaxPollMs) then
    raise EPrintAgentConfig.Create('The poll interval is outside supported bounds.');
  if (Configuration.IdlePollMs < MinPollMs) or (Configuration.IdlePollMs > MaxPollMs) then
    raise EPrintAgentConfig.Create('The idle poll interval is outside supported bounds.');
  if (Configuration.HeartbeatIntervalMs < MinHeartbeatMs) or
     (Configuration.HeartbeatIntervalMs > MaxHeartbeatMs) then
    raise EPrintAgentConfig.Create('The heartbeat interval is outside supported bounds.');
  if (Configuration.HeartbeatStaleMs < MinHeartbeatMs) or
     (Configuration.HeartbeatStaleMs > MaxHeartbeatStaleMs) then
    raise EPrintAgentConfig.Create('The heartbeat stale window is outside supported bounds.');
  if not HeartbeatWindowCompatible(Configuration) then
    raise EPrintAgentConfig.Create('The heartbeat interval must fit at least three times inside the stale window.');
  if (Configuration.ReconnectInitialMs < MinPollMs) or
     (Configuration.ReconnectInitialMs > Configuration.ReconnectMaxMs) or
     (Configuration.ReconnectMaxMs > MaxReconnectMs) then
    raise EPrintAgentConfig.Create('The reconnect backoff bounds are invalid.');
  if (Configuration.ConnectTimeoutMs < MinPollMs) or
     (Configuration.ConnectTimeoutMs > MaxTimeoutMs) or
     (Configuration.ShutdownTimeoutMs < MinPollMs) or
     (Configuration.ShutdownTimeoutMs > MaxTimeoutMs) then
    raise EPrintAgentConfig.Create('The agent timeouts are outside supported bounds.');
  if (Configuration.DiagnosticsLimit < 1) or
     (Configuration.DiagnosticsLimit > MaxDiagnosticsLimit) then
    raise EPrintAgentConfig.Create('The diagnostics limit is outside supported bounds.');
  // The physical test budgets are optional: zero disables a budget. A nonzero
  // pre-OpenJob budget must leave the whole recheck budget inside the
  // heartbeat stale window so a bounded attempt can never expire the agent's
  // own freshness while it waits for discovery.
  if (Configuration.TestPreOpenJobBudgetMs < 0) or
     (Configuration.TestPreOpenJobBudgetMs > MaxTestBudgetMs) or
     (Configuration.TestRecheckBudgetMs < 0) or
     (Configuration.TestRecheckBudgetMs > MaxTestBudgetMs) then
    raise EPrintAgentConfig.Create('The physical test budgets are outside supported bounds.');
  if (Configuration.TestPreOpenJobBudgetMs > 0) and
     (Configuration.TestPreOpenJobBudgetMs >=
       Configuration.HeartbeatStaleMs - Configuration.TestRecheckBudgetMs) then
    raise EPrintAgentConfig.Create('The physical test pre-OpenJob budget must be shorter than the heartbeat stale window less the recheck budget.');
  if (Configuration.TestAttemptWaitMs < MinTestAttemptWaitMs) or
     (Configuration.TestAttemptWaitMs > MaxTestAttemptWaitMs) then
    raise EPrintAgentConfig.Create('The physical test attempt wait window is outside supported bounds.');
end;

function HeartbeatWindowCompatible(const Configuration: TAgentConfiguration): Boolean;
begin
  Result := (Configuration.HeartbeatIntervalMs > 0) and
    (Configuration.HeartbeatStaleMs > 0) and
    (Int64(Configuration.HeartbeatIntervalMs) * 3 <= Configuration.HeartbeatStaleMs);
end;

end.

unit RL.PrintAgentConfigTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintAgentConfig,
  RL.AgentTestDoubles;

type
  [TestFixture]
  TPrintAgentConfigTests = class
  private
    procedure ExpectInvalid(const Config: TAgentConfiguration);
  public
    [Test] procedure DefaultsAreDeterministic;
    [Test] procedure ValidConfigurationAccepted;
    [Test] procedure NonAgentRoleRejected;
    [Test] procedure InvalidDatabaseProfileRejected;
    [Test] procedure NonCanonicalEpochRejected;
    [Test] procedure InvalidAgentIdentityRejected;
    [Test] procedure InvalidHostIdentityRejected;
    [Test] procedure GenerationMustBePositive;
    [Test] procedure PrinterProfileIdentityMustBePositive;
    [Test] procedure PollIntervalsBounded;
    [Test] procedure HeartbeatIntervalsBounded;
    [Test] procedure HeartbeatWindowRequiresThreeIntervals;
    [Test] procedure ReconnectBoundsValidated;
    [Test] procedure TimeoutsAndDiagnosticsValidated;
    [Test] procedure IdentityAllowsSafeCharactersOnly;
  end;

implementation

procedure TPrintAgentConfigTests.ExpectInvalid(const Config: TAgentConfiguration);
begin
  Assert.WillRaise(procedure begin ValidateAgentConfiguration(Config); end, EPrintAgentConfig);
end;

procedure TPrintAgentConfigTests.DefaultsAreDeterministic;
var
  Config: TAgentConfiguration;
begin
  Config := DefaultAgentConfiguration;
  Assert.AreEqual(1000, Config.PollIntervalMs);
  Assert.AreEqual(2000, Config.IdlePollMs);
  Assert.AreEqual(5000, Config.HeartbeatIntervalMs);
  Assert.AreEqual(20000, Config.HeartbeatStaleMs);
  Assert.AreEqual(1000, Config.ReconnectInitialMs);
  Assert.AreEqual(30000, Config.ReconnectMaxMs);
  Assert.AreEqual(10000, Config.ConnectTimeoutMs);
  Assert.AreEqual(15000, Config.ShutdownTimeoutMs);
  Assert.AreEqual(256, Config.DiagnosticsLimit);
  Assert.IsTrue(Config.DiagnosticsEnabled);
  Assert.IsTrue(HeartbeatWindowCompatible(Config));
end;

procedure TPrintAgentConfigTests.ValidConfigurationAccepted;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  ValidateAgentConfiguration(Config);
  Assert.IsTrue(HeartbeatWindowCompatible(Config));
end;

procedure TPrintAgentConfigTests.NonAgentRoleRejected;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.DatabaseProfile.RoleName := 'RL_OPERATOR';
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.InvalidDatabaseProfileRejected;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.DatabaseProfile.Host := '';
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.NonCanonicalEpochRejected;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.DatabaseProfile.RestoreEpoch := '10000000-0000-4000-8000-00000000000a';
  ExpectInvalid(Config);
  Config.DatabaseProfile.RestoreEpoch := 'not-an-epoch';
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.InvalidAgentIdentityRejected;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.AgentIdentity := '';
  ExpectInvalid(Config);
  Config.AgentIdentity := 'agent bad';
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.InvalidHostIdentityRejected;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.HostIdentity := '';
  ExpectInvalid(Config);
  Config.HostIdentity := StringOfChar('h', 256);
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.GenerationMustBePositive;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.Generation := 0;
  ExpectInvalid(Config);
  Config.Generation := -1;
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.PrinterProfileIdentityMustBePositive;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.PrinterProfileID := 0;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.PrinterProfileRevision := 0;
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.PollIntervalsBounded;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.PollIntervalMs := 9;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.PollIntervalMs := 60001;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.IdlePollMs := 9;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.IdlePollMs := 60001;
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.HeartbeatIntervalsBounded;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.HeartbeatIntervalMs := 999;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.HeartbeatIntervalMs := 15001;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.HeartbeatStaleMs := 999;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.HeartbeatStaleMs := 120001;
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.HeartbeatWindowRequiresThreeIntervals;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.HeartbeatIntervalMs := 5000;
  Config.HeartbeatStaleMs := 14999;
  ExpectInvalid(Config);
  Config.HeartbeatStaleMs := 15000;
  ValidateAgentConfiguration(Config);
  Assert.IsTrue(HeartbeatWindowCompatible(Config));
end;

procedure TPrintAgentConfigTests.ReconnectBoundsValidated;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.ReconnectInitialMs := 0;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.ReconnectInitialMs := 500;
  Config.ReconnectMaxMs := 400;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.ReconnectMaxMs := 300001;
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.TimeoutsAndDiagnosticsValidated;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.ConnectTimeoutMs := 0;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.ShutdownTimeoutMs := 300001;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.DiagnosticsLimit := 0;
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.DiagnosticsLimit := 10001;
  ExpectInvalid(Config);
end;

procedure TPrintAgentConfigTests.IdentityAllowsSafeCharactersOnly;
var
  Config: TAgentConfiguration;
begin
  Config := ExampleAgentConfiguration;
  Config.AgentIdentity := 'agent-01_A@host.example';
  Config.HostIdentity := 'PRINT-HOST_01.example';
  ValidateAgentConfiguration(Config);
  Config.AgentIdentity := 'agent/01';
  ExpectInvalid(Config);
  Config := ExampleAgentConfiguration;
  Config.HostIdentity := 'host;drop';
  ExpectInvalid(Config);
end;

end.

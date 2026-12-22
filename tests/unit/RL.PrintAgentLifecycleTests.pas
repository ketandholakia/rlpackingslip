unit RL.PrintAgentLifecycleTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintAgentLifecycle;

type
  [TestFixture]
  TPrintAgentLifecycleTests = class
  public
    [Test] procedure StartsStopped;
    [Test] procedure StartupPathToReady;
    [Test] procedure PollingAndProcessingCycle;
    [Test] procedure InvalidDirectTransitionRaises;
    [Test] procedure TryTransitionFailurePreservesState;
    [Test] procedure CanProcessOnlyReadyAndPolling;
    [Test] procedure TerminalStatesClassified;
    [Test] procedure BackendUnavailablePath;
    [Test] procedure ContractGapPath;
    [Test] procedure RecoveryRequiredOnlyPausesOrStops;
    [Test] procedure DisconnectedCanReconnect;
    [Test] procedure PausedPath;
    [Test] procedure FaultedOnlyStops;
    [Test] procedure AllStateCodesAreStable;
  end;

implementation

procedure TPrintAgentLifecycleTests.StartsStopped;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Assert.AreEqual(Ord(alsStopped), Ord(Lifecycle.State));
    Assert.IsFalse(Lifecycle.CanProcess);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.StartupPathToReady;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting);
    Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsConnecting);
    Lifecycle.Transition(alsAuthenticating);
    Lifecycle.Transition(alsRegistering);
    Lifecycle.Transition(alsReady);
    Assert.AreEqual(Ord(alsReady), Ord(Lifecycle.State));
    Assert.IsTrue(Lifecycle.CanProcess);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.PollingAndProcessingCycle;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting);
    Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsConnecting);
    Lifecycle.Transition(alsAuthenticating);
    Lifecycle.Transition(alsRegistering);
    Lifecycle.Transition(alsReady);
    Lifecycle.Transition(alsPolling);
    Assert.AreEqual(Ord(alsPolling), Ord(Lifecycle.State));
    Lifecycle.Transition(alsProcessing);
    Assert.AreEqual(Ord(alsProcessing), Ord(Lifecycle.State));
    Assert.IsFalse(Lifecycle.CanProcess);
    Lifecycle.Transition(alsPolling);
    Lifecycle.Transition(alsReady);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.InvalidDirectTransitionRaises;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Assert.WillRaise(procedure begin Lifecycle.Transition(alsReady); end,
      EPrintAgentLifecycle);
    Assert.AreEqual(Ord(alsStopped), Ord(Lifecycle.State));
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.TryTransitionFailurePreservesState;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Assert.IsFalse(Lifecycle.TryTransition(alsProcessing));
    Assert.AreEqual(Ord(alsStopped), Ord(Lifecycle.State));
    Assert.IsTrue(Lifecycle.TryTransition(alsStarting));
    Assert.AreEqual(Ord(alsStarting), Ord(Lifecycle.State));
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.CanProcessOnlyReadyAndPolling;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Assert.IsFalse(Lifecycle.CanProcess);
    Lifecycle.Transition(alsStarting);
    Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsConnecting);
    Lifecycle.Transition(alsAuthenticating);
    Lifecycle.Transition(alsRegistering);
    Assert.IsFalse(Lifecycle.CanProcess);
    Lifecycle.Transition(alsReady);
    Assert.IsTrue(Lifecycle.CanProcess);
    Lifecycle.Transition(alsPolling);
    Assert.IsTrue(Lifecycle.CanProcess);
    Lifecycle.Transition(alsProcessing);
    Assert.IsFalse(Lifecycle.CanProcess);
    Lifecycle.Transition(alsPaused);
    Assert.IsFalse(Lifecycle.CanProcess);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.TerminalStatesClassified;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Assert.IsTrue(Lifecycle.IsTerminal);
    Lifecycle.Transition(alsStarting);
    Assert.IsFalse(Lifecycle.IsTerminal);
    Lifecycle.Transition(alsStopping);
    Assert.IsTrue(Lifecycle.IsTerminal);
    Lifecycle.Transition(alsFaulted);
    Assert.IsTrue(Lifecycle.IsTerminal);
    Lifecycle.Transition(alsStopped);
    Assert.IsTrue(Lifecycle.IsTerminal);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.BackendUnavailablePath;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting);
    Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsBackendUnavailable);
    Assert.IsFalse(Lifecycle.CanProcess);
    Lifecycle.Transition(alsReady);
    Assert.IsTrue(Lifecycle.CanProcess);
    Lifecycle.Transition(alsStopping);
    Lifecycle.Transition(alsStopped);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.ContractGapPath;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting);
    Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsContractGap);
    Assert.IsTrue(Lifecycle.IsTerminal);
    Assert.IsFalse(Lifecycle.CanTransition(alsReady));
    Lifecycle.Transition(alsStopping);
    Lifecycle.Transition(alsStopped);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.RecoveryRequiredOnlyPausesOrStops;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting); Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsConnecting); Lifecycle.Transition(alsAuthenticating);
    Lifecycle.Transition(alsRegistering); Lifecycle.Transition(alsReady);
    Lifecycle.Transition(alsRecoveryRequired);
    Assert.IsFalse(Lifecycle.CanTransition(alsReady));
    Assert.IsFalse(Lifecycle.CanTransition(alsPolling));
    Assert.IsTrue(Lifecycle.CanTransition(alsPaused));
    Assert.IsTrue(Lifecycle.CanTransition(alsStopping));
    Lifecycle.Transition(alsDisconnected);
    Assert.AreEqual(Ord(alsDisconnected), Ord(Lifecycle.State));
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.DisconnectedCanReconnect;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting); Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsConnecting);
    Assert.IsTrue(Lifecycle.CanTransition(alsContractGap));
    Assert.IsTrue(Lifecycle.CanTransition(alsRecoveryRequired));
    Assert.IsTrue(Lifecycle.CanTransition(alsPaused));
    Lifecycle.Transition(alsDisconnected);
    Lifecycle.Transition(alsConnecting);
    Assert.AreEqual(Ord(alsConnecting), Ord(Lifecycle.State));
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.PausedPath;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting); Lifecycle.Transition(alsInitializing);
    Lifecycle.Transition(alsConnecting); Lifecycle.Transition(alsAuthenticating);
    Lifecycle.Transition(alsRegistering); Lifecycle.Transition(alsReady);
    Lifecycle.Transition(alsPaused);
    Assert.IsFalse(Lifecycle.CanProcess);
    Assert.IsTrue(Lifecycle.CanTransition(alsReady));
    Assert.IsTrue(Lifecycle.CanTransition(alsContractGap));
    Assert.IsTrue(Lifecycle.CanTransition(alsStopping));
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.FaultedOnlyStops;
var
  Lifecycle: TPrintAgentLifecycle;
begin
  Lifecycle := TPrintAgentLifecycle.Create;
  try
    Lifecycle.Transition(alsStarting);
    Lifecycle.Transition(alsFaulted);
    Assert.IsFalse(Lifecycle.CanTransition(alsReady));
    Assert.IsFalse(Lifecycle.CanTransition(alsStopping));
    Assert.IsTrue(Lifecycle.CanTransition(alsStopped));
    Lifecycle.Transition(alsStopped);
  finally
    Lifecycle.Free;
  end;
end;

procedure TPrintAgentLifecycleTests.AllStateCodesAreStable;
var
  State: TAgentLifecycleState;
  Code: string;
begin
  for State := Low(TAgentLifecycleState) to High(TAgentLifecycleState) do
  begin
    Code := AgentLifecycleStateCode(State);
    Assert.IsTrue(Code <> '', 'Empty lifecycle code.');
    Assert.AreEqual(UpperCase(Code), Code);
  end;
  Assert.AreEqual('STOPPED', AgentLifecycleStateCode(alsStopped));
  Assert.AreEqual('BACKEND_UNAVAILABLE', AgentLifecycleStateCode(alsBackendUnavailable));
  Assert.AreEqual('CONTRACT_GAP', AgentLifecycleStateCode(alsContractGap));
end;

end.

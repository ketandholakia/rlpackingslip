unit RL.PrintAgentDiagnosticsStatusTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintAgentDiagnostics,
  RL.PrintAgentLifecycle,
  RL.PrintAgentStatus,
  RL.PrintRecovery;

type
  [TestFixture]
  TPrintAgentDiagnosticsStatusTests = class
  private
    function Event(const Code, MessageText: string): TAgentDiagnosticEvent;
  public
    [Test] procedure DiagnosticKindCodesAreStable;
    [Test] procedure PublishAssignsIncreasingSequence;
    [Test] procedure RingCapacityRetainsLatestEvents;
    [Test] procedure SafeTextRemovesControlsAndBoundsLength;
    [Test] procedure ClearResetsEventBuffer;
    [Test] procedure EventAtOutOfRangeRaises;
    [Test] procedure InvalidDiagnosticCapacityRaises;
    [Test] procedure StatusInitialSnapshotIsStopped;
    [Test] procedure StatusIdentityLifecycleAndClock;
    [Test] procedure StatusBackendAndContractGap;
    [Test] procedure StatusQueueFlagsAndDiagnostic;
    [Test] procedure StatusHeartbeatIterationAndShutdown;
    [Test] procedure StatusAttemptCounters;
    [Test] procedure AttemptOutcomeCodesAreStable;
  end;

implementation

function TPrintAgentDiagnosticsStatusTests.Event(const Code,
  MessageText: string): TAgentDiagnosticEvent;
begin
  Result := Default(TAgentDiagnosticEvent);
  Result.Utc := EncodeDate(2026, 12, 21) + 0.5;
  Result.Kind := adkLifecycle;
  Result.LifecycleState := 'READY';
  Result.Code := Code;
  Result.Message := MessageText;
end;

procedure TPrintAgentDiagnosticsStatusTests.DiagnosticKindCodesAreStable;
var
  Kind: TAgentDiagnosticKind;
  Code: string;
begin
  for Kind := Low(TAgentDiagnosticKind) to High(TAgentDiagnosticKind) do
  begin
    Code := AgentDiagnosticKindCode(Kind);
    Assert.IsTrue(Code <> '');
  end;
  Assert.AreEqual('LIFECYCLE', AgentDiagnosticKindCode(adkLifecycle));
  Assert.AreEqual('BACKEND_UNAVAILABLE', AgentDiagnosticKindCode(adkBackendUnavailable));
  Assert.AreEqual('CONTRACT_GAP', AgentDiagnosticKindCode(adkContractGap));
end;

procedure TPrintAgentDiagnosticsStatusTests.PublishAssignsIncreasingSequence;
var
  Diagnostics: TPrintAgentDiagnostics;
begin
  Diagnostics := TPrintAgentDiagnostics.Create(4);
  try
    Diagnostics.Publish(Event('ONE', 'first'));
    Diagnostics.Publish(Event('TWO', 'second'));
    Assert.AreEqual(2, Diagnostics.Count);
    Assert.AreEqual(Int64(1), Diagnostics.EventAt(0).Sequence);
    Assert.AreEqual(Int64(2), Diagnostics.EventAt(1).Sequence);
    Assert.AreEqual('ONE', Diagnostics.EventAt(0).Code);
  finally
    Diagnostics.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.RingCapacityRetainsLatestEvents;
var
  Diagnostics: TPrintAgentDiagnostics;
  I: Integer;
begin
  Diagnostics := TPrintAgentDiagnostics.Create(2);
  try
    for I := 1 to 4 do
      Diagnostics.Publish(Event('E' + IntToStr(I), 'message'));
    Assert.AreEqual(2, Diagnostics.Count);
    Assert.AreEqual('E3', Diagnostics.EventAt(0).Code);
    Assert.AreEqual('E4', Diagnostics.EventAt(1).Code);
    Assert.AreEqual(Int64(4), Diagnostics.EventAt(1).Sequence);
  finally
    Diagnostics.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.SafeTextRemovesControlsAndBoundsLength;
var
  Text: string;
begin
  Text := SafeDiagnosticText(#0'a'#1'b'#9#10#13'cd'#127, 20);
  Assert.AreEqual('ab   cd', Text);
  Assert.IsTrue(Pos(#0, Text) = 0);
  Assert.IsTrue(Pos(#127, Text) = 0);
  Text := SafeDiagnosticText('abcdefghij', 5);
  Assert.AreEqual('abcde', Text);
  Assert.AreEqual(5, Integer(Length(Text)));
  Assert.AreEqual('', SafeDiagnosticText('x', 0));
end;

procedure TPrintAgentDiagnosticsStatusTests.ClearResetsEventBuffer;
var
  Diagnostics: TPrintAgentDiagnostics;
begin
  Diagnostics := TPrintAgentDiagnostics.Create(3);
  try
    Diagnostics.Publish(Event('ONE', 'first'));
    Assert.AreEqual(1, Diagnostics.Count);
    Diagnostics.Clear;
    Assert.AreEqual(0, Diagnostics.Count);
    Diagnostics.Publish(Event('TWO', 'second'));
    Assert.AreEqual(1, Diagnostics.Count);
    Assert.AreEqual(Int64(2), Diagnostics.EventAt(0).Sequence);
  finally
    Diagnostics.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.EventAtOutOfRangeRaises;
var
  Diagnostics: TPrintAgentDiagnostics;
begin
  Diagnostics := TPrintAgentDiagnostics.Create(2);
  try
    Assert.WillRaise(procedure begin Diagnostics.EventAt(0); end, Exception);
    Diagnostics.Publish(Event('ONE', 'first'));
    Assert.WillRaise(procedure begin Diagnostics.EventAt(1); end, Exception);
    Assert.WillRaise(procedure begin Diagnostics.EventAt(-1); end, Exception);
  finally
    Diagnostics.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.InvalidDiagnosticCapacityRaises;
begin
  Assert.WillRaise(procedure begin TPrintAgentDiagnostics.Create(0).Free; end, Exception);
  Assert.WillRaise(procedure begin TPrintAgentDiagnostics.Create(10001).Free; end, Exception);
end;

procedure TPrintAgentDiagnosticsStatusTests.StatusInitialSnapshotIsStopped;
var
  Status: TPrintAgentStatusTracker;
  Snap: TAgentStatusSnapshot;
begin
  Status := TPrintAgentStatusTracker.Create;
  try
    Snap := Status.Snapshot;
    Assert.AreEqual('STOPPED', Snap.LifecycleState);
    Assert.AreEqual(Int64(0), Snap.Generation);
    Assert.IsFalse(Snap.BackendAvailable);
    Assert.IsFalse(Snap.QueueContractGap);
    Assert.IsFalse(Snap.QueueHeld);
    Assert.IsFalse(Snap.RecoveryRequired);
    Assert.IsFalse(Snap.CleanShutdown);
  finally
    Status.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.StatusIdentityLifecycleAndClock;
var
  Status: TPrintAgentStatusTracker;
  Snap: TAgentStatusSnapshot;
  NowUtc: TDateTime;
begin
  Status := TPrintAgentStatusTracker.Create;
  try
    NowUtc := EncodeDate(2026, 12, 21) + 0.5;
    Status.SetIdentity('agent-01', 'host-01', '10000000-0000-4000-8000-000000000001', 7);
    Status.SetLifecycle(alsStarting, NowUtc);
    Snap := Status.Snapshot;
    Assert.AreEqual('agent-01', Snap.AgentIdentity);
    Assert.AreEqual('host-01', Snap.HostIdentity);
    Assert.AreEqual(Int64(7), Snap.Generation);
    Assert.AreEqual('STARTING', Snap.LifecycleState);
    Assert.AreEqual(NowUtc, Snap.LastTransitionUtc);
  finally
    Status.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.StatusBackendAndContractGap;
var
  Status: TPrintAgentStatusTracker;
  Snap: TAgentStatusSnapshot;
  NowUtc: TDateTime;
begin
  Status := TPrintAgentStatusTracker.Create;
  try
    NowUtc := EncodeDate(2026, 12, 21);
    Status.SetBackend(False, 'WINDOWS_PRINTER_BACKEND_NOT_IMPLEMENTED', NowUtc);
    Snap := Status.Snapshot;
    Assert.IsFalse(Snap.BackendAvailable);
    Assert.AreEqual('WINDOWS_PRINTER_BACKEND_NOT_IMPLEMENTED', Snap.ContractDetail);
    Status.SetContractGap('MISSING_ATTEMPT_STATE_QUERY', NowUtc);
    Snap := Status.Snapshot;
    Assert.IsTrue(Snap.QueueContractGap);
    Assert.AreEqual('MISSING_ATTEMPT_STATE_QUERY', Snap.ContractDetail);
  finally
    Status.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.StatusQueueFlagsAndDiagnostic;
var
  Status: TPrintAgentStatusTracker;
  Snap: TAgentStatusSnapshot;
begin
  Status := TPrintAgentStatusTracker.Create;
  try
    Status.SetQueueFlags(True, True);
    Status.RecordDiagnostic('HEARTBEAT_FAILED', 'no confirmation');
    Snap := Status.Snapshot;
    Assert.IsTrue(Snap.QueueHeld);
    Assert.IsTrue(Snap.RecoveryRequired);
    Assert.AreEqual('HEARTBEAT_FAILED', Snap.LastDiagnosticCode);
    Assert.AreEqual('no confirmation', Snap.LastDiagnosticMessage);
  finally
    Status.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.StatusHeartbeatIterationAndShutdown;
var
  Status: TPrintAgentStatusTracker;
  Snap: TAgentStatusSnapshot;
  NowUtc: TDateTime;
begin
  Status := TPrintAgentStatusTracker.Create;
  try
    NowUtc := EncodeDate(2026, 12, 21) + 0.25;
    Status.RecordHeartbeat(NowUtc);
    Status.RecordIteration;
    Status.RecordIteration;
    Status.RecordShutdown(True, NowUtc);
    Snap := Status.Snapshot;
    Assert.AreEqual(1, Snap.Heartbeats);
    Assert.AreEqual(2, Snap.Iterations);
    Assert.AreEqual(NowUtc, Snap.LastHeartbeatUtc);
    Assert.AreEqual(NowUtc, Snap.LastShutdownUtc);
    Assert.IsTrue(Snap.CleanShutdown);
  finally
    Status.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.StatusAttemptCounters;
var
  Status: TPrintAgentStatusTracker;
  Attempt: TPrintAttemptResult;
  Snap: TAgentStatusSnapshot;
begin
  Status := TPrintAgentStatusTracker.Create;
  try
    Attempt := Default(TPrintAttemptResult);
    Attempt.Processed := True;
    Attempt.AttemptID := 5001;
    Attempt.Outcome := paoSubmitted;
    Status.RecordAttempt(Attempt, EncodeDate(2026, 12, 21));
    Attempt.AttemptID := 5002;
    Attempt.Outcome := paoFailedSafe;
    Status.RecordAttempt(Attempt, EncodeDate(2026, 12, 21));
    Attempt.AttemptID := 5003;
    Attempt.Outcome := paoUnknown;
    Status.RecordAttempt(Attempt, EncodeDate(2026, 12, 21));
    Attempt.AttemptID := 5004;
    Attempt.Outcome := paoInterruptedAfterReceipt;
    Attempt.Processed := False;
    Status.RecordAttempt(Attempt, EncodeDate(2026, 12, 21));
    Snap := Status.Snapshot;
    Assert.AreEqual(3, Snap.AttemptsProcessed);
    Assert.AreEqual(1, Snap.Submitted);
    Assert.AreEqual(1, Snap.FailedSafe);
    Assert.AreEqual(1, Snap.Unknown);
    Assert.AreEqual(1, Snap.Interrupted);
    Assert.AreEqual(Int64(5004), Snap.LastAttemptID);
    Assert.AreEqual('INTERRUPTED_AFTER_RECEIPT', Snap.LastAttemptOutcome);
  finally
    Status.Free;
  end;
end;

procedure TPrintAgentDiagnosticsStatusTests.AttemptOutcomeCodesAreStable;
var
  Outcome: TPrintAttemptOutcome;
  Code: string;
begin
  for Outcome := Low(TPrintAttemptOutcome) to High(TPrintAttemptOutcome) do
  begin
    Code := AttemptOutcomeCode(Outcome);
    Assert.IsTrue(Code <> '');
  end;
  Assert.AreEqual('SUBMITTED', AttemptOutcomeCode(paoSubmitted));
  Assert.AreEqual('UNKNOWN', AttemptOutcomeCode(paoUnknown));
  Assert.AreEqual('NO_CANDIDATE', AttemptOutcomeCode(paoNoCandidate));
  Assert.AreEqual('INTERRUPTED_PERSISTENCE', AttemptOutcomeCode(paoInterruptedPersistence));
end;

end.

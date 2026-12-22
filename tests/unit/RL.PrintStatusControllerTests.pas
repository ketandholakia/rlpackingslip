unit RL.PrintStatusControllerTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintRequestTypes,
  RL.PrintCenterModels,
  RL.PrintOperationalStatus,
  RL.PrintReadiness,
  RL.PrintStatusController,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPrintStatusControllerTests = class
  private
    FReader: TPrintCenterTestStatusReader;
    FReaderIntf: IPrintOperationalStatusReader;
    FAuth: TPrintCenterAuthorization;
    FPolicy: TPrintCenterProductionPolicy;
    FBinding: TPrintCenterApprovedBinding;
    FController: TPrintStatusController;
    function HashOf(Ch: Char): string;
    function QualifiedSnapshot(const Hash: string): TPrintOperationalSnapshot;
    procedure BuildFixture;
    function HasBlocker(const Readiness: TPrintReadiness; const Code: string): Boolean;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ConstructorRejectsNilReader;
    [Test] procedure RefreshSuccessStoresSnapshotAndNormalizesInputs;
    [Test] procedure PermissionDeniedWithoutAuthorizationSkipsReader;
    [Test] procedure DatabaseUnavailableMapsOutcome;
    [Test] procedure ExceptionReturnsSanitizedUnavailable;
    [Test] procedure CancelledTokenRejectedBeforeRead;
    [Test] procedure TokenChangedDuringReadRejected;
    [Test] procedure FailureAfterSuccessKeepsSnapshotStale;
    [Test] procedure MissingObservedUTCMapsContractGap;
    [Test] procedure AuthorizationChangeInvalidatesSnapshot;
    [Test] procedure SameAuthorizationDoesNotInvalidate;
    [Test] procedure LocalBindingChangeInvalidatesSnapshot;
    [Test] procedure BackoffGrowsAndIsBounded;
    [Test] procedure SuccessResetsBackoffAndFailures;
    [Test] procedure BusyRejectedDuringRefresh;
  end;

implementation

uses
  System.DateUtils;

function TPrintStatusControllerTests.HashOf(Ch: Char): string;
begin
  Result := StringOfChar(Ch, 64);
end;

function TPrintStatusControllerTests.HasBlocker(const Readiness: TPrintReadiness;
  const Code: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Readiness.BlockingCodes) do
    if Readiness.BlockingCodes[I] = Code then Exit(True);
  Result := False;
end;

function TPrintStatusControllerTests.QualifiedSnapshot(
  const Hash: string): TPrintOperationalSnapshot;
begin
  Result := EmptyOperationalSnapshotFor(posoSuccess);
  Result.DatabaseServerObserved := True;
  Result.ObservedUTC := EncodeDate(2026, 12, 22) + EncodeTime(12, 0, 0, 0);
  Result.QueueGateAvailable := True;
  Result.QueueState := pqosOpen;
  Result.QueueHoldCategory := 'NONE';
  Result.RestoreEpochPresent := True;
  Result.RestoreEpochValid := True;
  Result.RestoreEpochMatchKnown := True;
  Result.RestoreEpochMatch := True;
  Result.AgentConfigured := True;
  Result.AgentActive := True;
  Result.AgentPrincipalActive := True;
  Result.AgentRoleValid := True;
  Result.AgentGenerationValid := True;
  Result.AgentAuthorizationValid := True;
  Result.AgentHostDisplay := 'TEST-HOST';
  Result.HasHeartbeat := True;
  Result.AgentHeartbeatUTC := Result.ObservedUTC -
    (5 / OperationalStatusSecondsPerDay);
  Result.HasHeartbeatAge := True;
  Result.HeartbeatAgeSeconds := 5;
  Result.HeartbeatTimeoutSeconds := OperationalStatusHeartbeatTimeoutSeconds;
  Result.AgentState := paosHeartbeatCurrent;
  Result.ApprovedBindingCount := 1;
  Result.BindingSelected := True;
  Result.BindingHash := Hash;
  Result.BindingState := pbosApproved;
  Result.BindingQueueName := 'TSC-TTP-384MT';
  Result.BindingProfileID := 1;
  Result.BindingProfileRevision := 1;
  Result.ProfileApproved := True;
  Result.ProfileApprovalState := ppasApproved;
  Result.StockQualificationAvailable := True;
  Result.HasStockQualified := True;
  Result.StockQualified := True;
  Result.StockQualificationState := psosQualified;
  Result.BackendQualificationAvailable := True;
  Result.HasBackendQualified := True;
  Result.BackendQualified := True;
  Result.BackendState := pbkosQualified;
  Result.PrinterAvailabilityKnown := True;
  Result.HasPrinterVerifiedAvailable := True;
  Result.PrinterVerifiedAvailable := True;
  Result.PrinterState := pposVerifiedAvailable;
end;

procedure TPrintStatusControllerTests.BuildFixture;
begin
  FReader := TPrintCenterTestStatusReader.Create;
  FReaderIntf := FReader;
  FAuth := MakeCenterAuth('RL_OPERATOR');
  FPolicy := MakeQualifiedPolicy;
  FBinding := MakeCenterBinding(HashOf('a'));
  FController := TPrintStatusController.Create(FReaderIntf, FAuth, FPolicy,
    ' 10000000-0000-4000-8000-000000000001 ');
end;

procedure TPrintStatusControllerTests.Setup;
begin
  BuildFixture;
end;

procedure TPrintStatusControllerTests.TearDown;
begin
  FController.Free;
  FReaderIntf := nil;
end;

procedure TPrintStatusControllerTests.ConstructorRejectsNilReader;
begin
  Assert.WillRaise(
    procedure
    begin
      TPrintStatusController.Create(nil, FAuth, FPolicy, '').Free;
    end, EPrintRequest);
end;

procedure TPrintStatusControllerTests.RefreshSuccessStoresSnapshotAndNormalizesInputs;
var
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest('  ' + StringOfChar('A', 64) + '  ');
  Outcome := FController.RefreshStatus(Token, '  ' + StringOfChar('A', 64) + '  ',
    FBinding, Readiness);
  Assert.AreEqual(Ord(posoSuccess), Ord(Outcome));
  Assert.AreEqual(Ord(posoSuccess), Ord(FController.LastOutcome));
  Assert.IsTrue(FController.HasLastSuccessfulRefresh);
  Assert.IsFalse(FController.IsSnapshotStale);
  Assert.IsFalse(FController.Refreshing);
  Assert.AreEqual(0, FController.ConsecutiveFailures);
  Assert.AreEqual(Int64(1), FReader.ReadCalls);
  Assert.AreEqual(HashOf('a'), FReader.LastBindingHash);
  Assert.AreEqual('10000000-0000-4000-8000-000000000001', FReader.LastExpectedEpoch);
  Assert.AreEqual('10000000-0000-4000-8000-000000000001',
    FController.ExpectedEpoch);
  Assert.IsTrue(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintStatusControllerTests.PermissionDeniedWithoutAuthorizationSkipsReader;
var
  Local: TPrintStatusController;
  LocalAuth: TPrintCenterAuthorization;
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  LocalAuth := Default(TPrintCenterAuthorization);
  LocalAuth.RoleName := 'RL_OPERATOR';
  Local := TPrintStatusController.Create(FReaderIntf, LocalAuth, FPolicy,
    '10000000-0000-4000-8000-000000000001');
  try
    Token := Local.BeginRequest(HashOf('a'));
    Outcome := Local.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
    Assert.AreEqual(Ord(posoPermissionDenied), Ord(Outcome));
    Assert.AreEqual(Ord(posoPermissionDenied), Ord(Local.LastOutcome));
    Assert.AreEqual(0, FReader.ReadCalls);
    Assert.IsFalse(Local.HasLastSuccessfulRefresh);
    Assert.IsTrue(Local.IsSnapshotStale);
    Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
    Assert.IsTrue(HasBlocker(Readiness, 'OPERATIONAL_STATUS_PERMISSION_DENIED'));
  finally
    Local.Free;
  end;
end;

procedure TPrintStatusControllerTests.DatabaseUnavailableMapsOutcome;
var
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := EmptyOperationalSnapshotFor(posoDatabaseUnavailable);
  FReader.Snapshot.SafeDetail := 'Database operational status is unavailable.';
  Token := FController.BeginRequest(HashOf('a'));
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoDatabaseUnavailable), Ord(Outcome));
  Assert.AreEqual(Ord(posoDatabaseUnavailable), Ord(FController.LastOutcome));
  Assert.IsFalse(FController.HasLastSuccessfulRefresh);
  Assert.IsTrue(FController.IsSnapshotStale);
  Assert.AreEqual(Ord(pdosUnavailable), Ord(Readiness.DatabaseState));
  Assert.IsTrue(HasBlocker(Readiness, 'DATABASE_UNAVAILABLE'));
end;

procedure TPrintStatusControllerTests.ExceptionReturnsSanitizedUnavailable;
var
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.FailWithException := True;
  Token := FController.BeginRequest(HashOf('a'));
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoUnavailable), Ord(Outcome));
  Assert.AreEqual(0, Pos('Synthetic status reader failure', FController.LastDetail));
  Assert.IsTrue(Pos('Operational status', FController.LastDetail) > 0);
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
  Assert.IsFalse(FController.Refreshing);
end;

procedure TPrintStatusControllerTests.CancelledTokenRejectedBeforeRead;
var
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  Token := FController.BeginRequest(HashOf('a'));
  FController.CancelRequests;
  Assert.IsFalse(FController.IsCurrentRequest(Token));
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoStaleResult), Ord(Outcome));
  Assert.AreEqual(0, FReader.ReadCalls);
  Assert.IsFalse(FController.HasLastSuccessfulRefresh);
end;

procedure TPrintStatusControllerTests.TokenChangedDuringReadRejected;
var
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest(HashOf('a'));
  FReader.OnRead :=
    procedure
    begin
      FController.CancelRequests;
    end;
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoStaleResult), Ord(Outcome));
  Assert.AreEqual(1, FReader.ReadCalls);
  Assert.IsFalse(FController.HasLastSuccessfulRefresh);
  Assert.IsFalse(FController.Refreshing);
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintStatusControllerTests.FailureAfterSuccessKeepsSnapshotStale;
var
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
  PreviousObserved: TDateTime;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest(HashOf('a'));
  FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  PreviousObserved := FController.LastSnapshot.ObservedUTC;
  Assert.IsTrue(FController.HasLastSuccessfulRefresh);
  FReader.Snapshot := EmptyOperationalSnapshotFor(posoDatabaseUnavailable);
  Token := FController.BeginRequest(HashOf('a'));
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoStaleResult), Ord(Outcome));
  Assert.AreEqual(Ord(posoStaleResult), Ord(FController.LastOutcome));
  Assert.IsTrue(FController.HasLastSuccessfulRefresh);
  Assert.IsTrue(FController.IsSnapshotStale);
  Assert.IsTrue(FController.LastSnapshot.ObservedUTC = PreviousObserved);
  Assert.IsTrue(Readiness.SnapshotStale);
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintStatusControllerTests.MissingObservedUTCMapsContractGap;
var
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  FReader.Snapshot.DatabaseServerObserved := False;
  FReader.Snapshot.ObservedUTC := 0;
  Token := FController.BeginRequest(HashOf('a'));
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoContractGap), Ord(Outcome));
  Assert.AreEqual(Ord(posoContractGap), Ord(FController.LastOutcome));
  Assert.IsTrue(FController.IsSnapshotStale);
  Assert.AreEqual(Ord(pdosUnknown), Ord(Readiness.DatabaseState));
  Assert.IsTrue(HasBlocker(Readiness, 'DATABASE_STATUS_UNKNOWN'));
end;

procedure TPrintStatusControllerTests.AuthorizationChangeInvalidatesSnapshot;
var
  Changed: TPrintCenterAuthorization;
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest(HashOf('a'));
  FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Token := FController.BeginRequest(HashOf('a'));
  Changed := FAuth;
  Changed.CanPreview := False;
  FController.ApplyAuthorization(Changed);
  Assert.IsFalse(FController.IsCurrentRequest(Token));
  Assert.IsTrue(FController.IsSnapshotStale);
  Assert.AreEqual(Ord(posoStaleResult), Ord(FController.LastOutcome));
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoStaleResult), Ord(Outcome));
end;

procedure TPrintStatusControllerTests.SameAuthorizationDoesNotInvalidate;
var
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest(HashOf('a'));
  FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Token := FController.BeginRequest(HashOf('a'));
  FController.ApplyAuthorization(FAuth);
  Assert.IsTrue(FController.IsCurrentRequest(Token));
  Assert.IsFalse(FController.IsSnapshotStale);
  Assert.AreEqual(Ord(posoSuccess), Ord(FController.LastOutcome));
end;

procedure TPrintStatusControllerTests.LocalBindingChangeInvalidatesSnapshot;
var
  ChangedBinding: TPrintCenterApprovedBinding;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest(HashOf('a'));
  FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Token := FController.BeginRequest(HashOf('a'));
  ChangedBinding := MakeCenterBinding(HashOf('b'));
  FController.ApplyLocalBindingChange(ChangedBinding);
  Assert.IsFalse(FController.IsCurrentRequest(Token));
  Assert.IsTrue(FController.IsSnapshotStale);
  Assert.AreEqual(Ord(posoStaleResult), Ord(FController.LastOutcome));
  Assert.IsTrue(FController.LastReadiness.SnapshotStale);
  Assert.IsFalse(FController.LastReadiness.SubmissionPreflightAvailable);
end;

procedure TPrintStatusControllerTests.BackoffGrowsAndIsBounded;
var
  I: Integer;
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := EmptyOperationalSnapshotFor(posoDatabaseUnavailable);
  Assert.AreEqual(OperationalStatusBasePollIntervalMs,
    FController.SuggestedPollIntervalMs);
  for I := 1 to 7 do
  begin
    Token := FController.BeginRequest(HashOf('a'));
    Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
    Assert.AreEqual(Ord(posoDatabaseUnavailable), Ord(Outcome));
    if I = 2 then
      Assert.AreEqual(10000, FController.SuggestedPollIntervalMs);
    if I = 4 then
      Assert.AreEqual(40000, FController.SuggestedPollIntervalMs);
    if I >= 5 then
      Assert.AreEqual(OperationalStatusMaxPollIntervalMs,
        FController.SuggestedPollIntervalMs);
  end;
  Assert.AreEqual(7, FController.ConsecutiveFailures);
end;

procedure TPrintStatusControllerTests.SuccessResetsBackoffAndFailures;
var
  I: Integer;
  Outcome: TPrintOperationalReadOutcome;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := EmptyOperationalSnapshotFor(posoDatabaseUnavailable);
  for I := 1 to 3 do
  begin
    Token := FController.BeginRequest(HashOf('a'));
    FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  end;
  Assert.AreEqual(3, FController.ConsecutiveFailures);
  Assert.AreEqual(20000, FController.SuggestedPollIntervalMs);
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest(HashOf('a'));
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoSuccess), Ord(Outcome));
  Assert.AreEqual(0, FController.ConsecutiveFailures);
  Assert.AreEqual(OperationalStatusBasePollIntervalMs,
    FController.SuggestedPollIntervalMs);
  Assert.IsFalse(FController.IsSnapshotStale);
end;

procedure TPrintStatusControllerTests.BusyRejectedDuringRefresh;
var
  NestedOutcome: TPrintOperationalReadOutcome;
  Outcome: TPrintOperationalReadOutcome;
  NestedReadiness: TPrintReadiness;
  Readiness: TPrintReadiness;
  Token: Int64;
begin
  FReader.Snapshot := QualifiedSnapshot(HashOf('a'));
  Token := FController.BeginRequest(HashOf('a'));
  FReader.OnRead :=
    procedure
    begin
      NestedOutcome := FController.RefreshStatus(Token, HashOf('a'), FBinding,
        NestedReadiness);
    end;
  Outcome := FController.RefreshStatus(Token, HashOf('a'), FBinding, Readiness);
  Assert.AreEqual(Ord(posoSuccess), Ord(Outcome));
  Assert.AreEqual(Ord(posoBusy), Ord(NestedOutcome));
  Assert.AreEqual(1, FReader.ReadCalls);
  Assert.IsFalse(NestedReadiness.SubmissionPreflightAvailable);
  Assert.IsFalse(FController.Refreshing);
end;

end.

unit RL.PrintOperationalStatusTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintCenterModels,
  RL.PrintOperationalStatus,
  RL.PrintReadiness,
  RL.PrintCenterTestDoubles;

type
  [TestFixture]
  TPrintOperationalStatusTests = class
  private
    function HashOf(Ch: Char): string;
    function BaseSnapshot(const BindingHash: string): TPrintOperationalSnapshot;
    function QualifiedSnapshot(const BindingHash: string): TPrintOperationalSnapshot;
    procedure SetQualifiedProcess(var Snapshot: TPrintOperationalSnapshot);
    function EvaluateBase(const Snapshot: TPrintOperationalSnapshot;
      const BindingHash: string): TPrintReadiness;
    function HasBlocker(const Readiness: TPrintReadiness; const Code: string): Boolean;
  public
    [Test] procedure OutcomeAndStateCodesAreReadable;
    [Test] procedure SafeTextSanitizesControlsAndBoundsLength;
    [Test] procedure SafeCodeAndBindingHashNormalization;
    [Test] procedure FailureSnapshotsFailClosed;
    [Test] procedure FullyQualifiedPreflightBecomesAvailable;
    [Test] procedure HeartbeatAtTimeoutBoundaryIsCurrent;
    [Test] procedure HeartbeatBeyondTimeoutBoundaryIsStale;
    [Test] procedure HeartbeatNeverObservedBlocks;
    [Test] procedure HeartbeatFutureTimestampIsClockAnomaly;
    [Test] procedure HeartbeatServerAgeConflictIsUnknown;
    [Test] procedure HeartbeatInvalidTimeoutBlocks;
    [Test] procedure HeartbeatDoesNotImplyPrinterReadiness;
    [Test] procedure QueueOpenDoesNotImplyBindingApproval;
    [Test] procedure QueueHeldBlocks;
    [Test] procedure QueueRecoveryRequiredBlocks;
    [Test] procedure QueueRestoreHoldBlocks;
    [Test] procedure QueueGateUnavailableBlocks;
    [Test] procedure RestoreEpochMissingBlocks;
    [Test] procedure RestoreEpochMismatchBlocks;
    [Test] procedure AgentUnauthorizedBlocks;
    [Test] procedure BindingRevokedBlocks;
    [Test] procedure BindingStaleBlocks;
    [Test] procedure BindingProfileMismatchBlocks;
    [Test] procedure BindingChangedDuringRefreshBlocks;
    [Test] procedure MissingExpectedBindingBlocks;
    [Test] procedure ProfileNotApprovedBlocks;
    [Test] procedure StockUnavailableBlocksQualification;
    [Test] procedure BackendUnavailableBlocksQualification;
    [Test] procedure PrinterVerifiedUnavailableBlocks;
    [Test] procedure ProductionPolicyDisabledBlocks;
    [Test] procedure ProductionPolicyQualificationRequiredState;
    [Test] procedure ProductionPolicyEligibleState;
    [Test] procedure HeartbeatAgeCalculatorRejectsInvalidTimestamps;
  end;

implementation

uses
  System.DateUtils, System.Math;

function TPrintOperationalStatusTests.HashOf(Ch: Char): string;
begin
  Result := StringOfChar(Ch, 64);
end;

function TPrintOperationalStatusTests.HasBlocker(const Readiness: TPrintReadiness;
  const Code: string): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Readiness.BlockingCodes) do
    if Readiness.BlockingCodes[I] = Code then Exit(True);
  Result := False;
end;

function TPrintOperationalStatusTests.BaseSnapshot(
  const BindingHash: string): TPrintOperationalSnapshot;
begin
  Result := EmptyOperationalSnapshotFor(posoSuccess);
  Result.DatabaseServerObserved := True;
  Result.ObservedUTC := EncodeDate(2026, 12, 22) + EncodeTime(12, 0, 0, 0);
  Result.QueueGateAvailable := True;
  Result.QueueState := pqosOpen;
  Result.QueueHoldCategory := 'NONE';
  Result.RecoveryRequired := False;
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
  Result.AgentHeartbeatUTC := Result.ObservedUTC - (5 / OperationalStatusSecondsPerDay);
  Result.HasHeartbeatAge := True;
  Result.HeartbeatAgeSeconds := 5;
  Result.HeartbeatTimeoutSeconds := OperationalStatusHeartbeatTimeoutSeconds;
  Result.AgentState := paosHeartbeatCurrent;
  Result.ApprovedBindingCount := 1;
  Result.BindingSelected := True;
  Result.BindingHash := BindingHash;
  Result.BindingState := pbosApproved;
  Result.BindingQueueName := 'TSC-TTP-384MT';
  Result.BindingProfileID := 1;
  Result.BindingProfileRevision := 1;
  Result.ProfileApproved := True;
  Result.ProfileApprovalState := ppasApproved;
  Result.StockQualificationAvailable := False;
  Result.StockQualificationState := psosUnavailable;
  Result.BackendQualificationAvailable := False;
  Result.BackendState := pbkosUnavailable;
  Result.PrinterAvailabilityKnown := False;
  Result.PrinterState := pposUnknown;
end;

procedure TPrintOperationalStatusTests.SetQualifiedProcess(
  var Snapshot: TPrintOperationalSnapshot);
begin
  Snapshot.StockQualificationAvailable := True;
  Snapshot.HasStockQualified := True;
  Snapshot.StockQualified := True;
  Snapshot.StockQualificationState := psosQualified;
  Snapshot.BackendQualificationAvailable := True;
  Snapshot.HasBackendQualified := True;
  Snapshot.BackendQualified := True;
  Snapshot.BackendState := pbkosQualified;
  Snapshot.PrinterAvailabilityKnown := True;
  Snapshot.HasPrinterVerifiedAvailable := True;
  Snapshot.PrinterVerifiedAvailable := True;
  Snapshot.PrinterState := pposVerifiedAvailable;
end;

function TPrintOperationalStatusTests.QualifiedSnapshot(
  const BindingHash: string): TPrintOperationalSnapshot;
begin
  Result := BaseSnapshot(BindingHash);
  SetQualifiedProcess(Result);
end;

function TPrintOperationalStatusTests.EvaluateBase(
  const Snapshot: TPrintOperationalSnapshot;
  const BindingHash: string): TPrintReadiness;
begin
  Result := EvaluatePrintReadiness(Snapshot, MakeQualifiedPolicy,
    MakeCenterBinding(BindingHash), BindingHash, False);
end;

procedure TPrintOperationalStatusTests.OutcomeAndStateCodesAreReadable;
begin
  Assert.AreEqual('SUCCESS', PrintOperationalReadOutcomeCode(posoSuccess));
  Assert.AreEqual('STALE_RESULT', PrintOperationalReadOutcomeCode(posoStaleResult));
  Assert.AreEqual('CONNECTED', DatabaseOperationalStateCode(pdosConnected));
  Assert.AreEqual('HEARTBEAT_CURRENT', AgentOperationalStateCode(paosHeartbeatCurrent));
  Assert.AreEqual('RECOVERY_REQUIRED', QueueOperationalStateCode(pqosRecoveryRequired));
  Assert.AreEqual('APPROVED', BindingOperationalStateCode(pbosApproved));
  Assert.AreEqual('APPROVED', ProfileApprovalStateCode(ppasApproved));
  Assert.AreEqual('UNAVAILABLE', StockOperationalStateCode(psosUnavailable));
  Assert.AreEqual('UNKNOWN', BackendOperationalStateCode(pbkosUnknown));
  Assert.AreEqual('UNKNOWN', PrinterOperationalStateCode(pposUnknown));
  Assert.AreEqual('DISABLED', ProductionPolicyStateCode(pppsDisabled));
  Assert.AreEqual('ELIGIBLE_SUBJECT_TO_CHECKS',
    ProductionPolicyStateCode(pppsEligibleSubjectToChecks));
end;

procedure TPrintOperationalStatusTests.SafeTextSanitizesControlsAndBoundsLength;
var
  Text: string;
begin
  Text := SafeOperationalText('  line1'#13#10'line2'#9'tab  ', 12);
  Assert.AreEqual('line1 line2', Text);
  Assert.AreEqual(5, Integer(Length(SafeOperationalText('abcdefghij', 5))));
  Assert.IsTrue(SafeOperationalText('', 10) = '');
end;

procedure TPrintOperationalStatusTests.SafeCodeAndBindingHashNormalization;
begin
  Assert.IsTrue(IsSafeOperationalCode('RESTORE_HOLD'));
  Assert.IsTrue(IsSafeOperationalCode('STATUS_OBSERVED'));
  Assert.IsFalse(IsSafeOperationalCode(''));
  Assert.IsFalse(IsSafeOperationalCode('lowercase'));
  Assert.IsFalse(IsSafeOperationalCode('WITH SPACE'));
  Assert.AreEqual(HashOf('a'), NormalizeBindingHash('  ' + HashOf('A') + '  '));
end;

procedure TPrintOperationalStatusTests.FailureSnapshotsFailClosed;
var
  Outcome: TPrintOperationalReadOutcome;
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  for Outcome := Low(TPrintOperationalReadOutcome) to High(TPrintOperationalReadOutcome) do
    if Outcome <> posoSuccess then
    begin
      Snapshot := EmptyOperationalSnapshotFor(Outcome);
      Readiness := EvaluateBase(Snapshot, HashOf('a'));
      Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
      Assert.IsTrue(Length(Readiness.BlockingCodes) > 0);
    end;
end;

procedure TPrintOperationalStatusTests.FullyQualifiedPreflightBecomesAvailable;
var
  Hash: string;
  Readiness: TPrintReadiness;
begin
  Hash := HashOf('a');
  Readiness := EvaluateBase(QualifiedSnapshot(Hash), Hash);
  Assert.IsTrue(Readiness.SubmissionPreflightAvailable);
  Assert.AreEqual(0, Integer(Length(Readiness.BlockingCodes)));
  Assert.AreEqual('PREFLIGHT_CHECKS_SATISFIED', Readiness.PrimaryBlockingCode);
  Assert.IsTrue(Readiness.HeartbeatAgeKnown);
  Assert.AreEqual(Int64(5), Readiness.HeartbeatAgeSeconds);
end;

procedure TPrintOperationalStatusTests.HeartbeatAtTimeoutBoundaryIsCurrent;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.AgentHeartbeatUTC := Snapshot.ObservedUTC - (20 / OperationalStatusSecondsPerDay);
  Snapshot.HeartbeatAgeSeconds := 20;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(paosHeartbeatCurrent), Ord(Readiness.AgentState));
  Assert.IsFalse(HasBlocker(Readiness, 'AGENT_HEARTBEAT_STALE'));
end;

procedure TPrintOperationalStatusTests.HeartbeatBeyondTimeoutBoundaryIsStale;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.AgentHeartbeatUTC := Snapshot.ObservedUTC - (21 / OperationalStatusSecondsPerDay);
  Snapshot.HeartbeatAgeSeconds := 21;
  Snapshot.AgentState := paosHeartbeatStale;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(paosHeartbeatStale), Ord(Readiness.AgentState));
  Assert.IsTrue(HasBlocker(Readiness, 'AGENT_HEARTBEAT_STALE'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.HeartbeatNeverObservedBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.HasHeartbeat := False;
  Snapshot.HasHeartbeatAge := False;
  Snapshot.AgentHeartbeatUTC := 0;
  Snapshot.AgentState := paosNeverObserved;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(paosNeverObserved), Ord(Readiness.AgentState));
  Assert.IsFalse(Readiness.HeartbeatAgeKnown);
  Assert.IsTrue(HasBlocker(Readiness, 'AGENT_HEARTBEAT_MISSING'));
end;

procedure TPrintOperationalStatusTests.HeartbeatFutureTimestampIsClockAnomaly;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.AgentHeartbeatUTC := Snapshot.ObservedUTC + (1 / OperationalStatusSecondsPerDay);
  Snapshot.HasHeartbeatAge := False;
  Snapshot.AgentState := paosClockAnomaly;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(paosClockAnomaly), Ord(Readiness.AgentState));
  Assert.IsTrue(HasBlocker(Readiness, 'AGENT_HEARTBEAT_CLOCK_ANOMALY'));
end;

procedure TPrintOperationalStatusTests.HeartbeatServerAgeConflictIsUnknown;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.HeartbeatAgeSeconds := 15;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(paosUnknown), Ord(Readiness.AgentState));
  Assert.IsTrue(HasBlocker(Readiness, 'AGENT_STATUS_INCONSISTENT'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.HeartbeatInvalidTimeoutBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.HeartbeatTimeoutSeconds := 0;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(paosUnknown), Ord(Readiness.AgentState));
  Assert.IsTrue(HasBlocker(Readiness, 'AGENT_HEARTBEAT_TIMEOUT_INVALID'));
end;

procedure TPrintOperationalStatusTests.HeartbeatDoesNotImplyPrinterReadiness;
var
  Readiness: TPrintReadiness;
begin
  Readiness := EvaluateBase(BaseSnapshot(HashOf('a')), HashOf('a'));
  Assert.AreEqual(Ord(paosHeartbeatCurrent), Ord(Readiness.AgentState));
  Assert.AreEqual(Ord(pposUnknown), Ord(Readiness.PrinterState));
  Assert.IsTrue(HasBlocker(Readiness, 'PRINTER_VERIFICATION_REQUIRED'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.QueueOpenDoesNotImplyBindingApproval;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot('');
  Snapshot.BindingSelected := False;
  Snapshot.BindingState := pbosMissing;
  Snapshot.ProfileApproved := False;
  Snapshot.ProfileApprovalState := ppasMissing;
  Readiness := EvaluatePrintReadiness(Snapshot, MakeQualifiedPolicy,
    Default(TPrintCenterApprovedBinding), '', False);
  Assert.AreEqual(Ord(pqosOpen), Ord(Readiness.QueueState));
  Assert.AreEqual(Ord(pbosMissing), Ord(Readiness.BindingState));
  Assert.IsTrue(HasBlocker(Readiness, 'BINDING_REQUIRED'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.QueueHeldBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.QueueOnHold := True;
  Snapshot.QueueState := pqosHeld;
  Snapshot.QueueHoldCategory := 'ADMINISTRATIVE';
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pqosHeld), Ord(Readiness.QueueState));
  Assert.IsTrue(HasBlocker(Readiness, 'QUEUE_HELD'));
end;

procedure TPrintOperationalStatusTests.QueueRecoveryRequiredBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.RecoveryRequired := True;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pqosRecoveryRequired), Ord(Readiness.QueueState));
  Assert.IsTrue(HasBlocker(Readiness, 'QUEUE_RECOVERY_REQUIRED'));
end;

procedure TPrintOperationalStatusTests.QueueRestoreHoldBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.QueueState := pqosRestoreHold;
  Snapshot.QueueOnHold := True;
  Snapshot.QueueHoldCategory := 'RESTORE';
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pqosRestoreHold), Ord(Readiness.QueueState));
  Assert.IsTrue(HasBlocker(Readiness, 'QUEUE_RESTORE_HOLD'));
end;

procedure TPrintOperationalStatusTests.QueueGateUnavailableBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.QueueGateAvailable := False;
  Snapshot.QueueState := pqosUnavailable;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pqosUnavailable), Ord(Readiness.QueueState));
  Assert.IsTrue(HasBlocker(Readiness, 'QUEUE_GATE_UNAVAILABLE'));
end;

procedure TPrintOperationalStatusTests.RestoreEpochMissingBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.RestoreEpochPresent := False;
  Snapshot.RestoreEpochValid := False;
  Snapshot.RestoreEpochMatchKnown := False;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.IsTrue(HasBlocker(Readiness, 'RESTORE_EPOCH_INVALID'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.RestoreEpochMismatchBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.RestoreEpochValid := False;
  Snapshot.RestoreEpochMatchKnown := True;
  Snapshot.RestoreEpochMatch := False;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.IsTrue(HasBlocker(Readiness, 'RESTORE_EPOCH_INVALID'));
end;

procedure TPrintOperationalStatusTests.AgentUnauthorizedBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.AgentActive := False;
  Snapshot.AgentAuthorizationValid := False;
  Snapshot.AgentState := paosUnauthorized;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(paosUnauthorized), Ord(Readiness.AgentState));
  Assert.IsTrue(HasBlocker(Readiness, 'AGENT_UNAUTHORIZED'));
end;

procedure TPrintOperationalStatusTests.BindingRevokedBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.BindingState := pbosRevoked;
  Snapshot.ProfileApproved := False;
  Snapshot.ProfileApprovalState := ppasRevoked;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pbosRevoked), Ord(Readiness.BindingState));
  Assert.IsTrue(HasBlocker(Readiness, 'BINDING_REVOKED'));
end;

procedure TPrintOperationalStatusTests.BindingStaleBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.BindingState := pbosStale;
  Snapshot.ProfileApproved := False;
  Snapshot.ProfileApprovalState := ppasStale;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pbosStale), Ord(Readiness.BindingState));
  Assert.IsTrue(HasBlocker(Readiness, 'BINDING_STALE'));
end;

procedure TPrintOperationalStatusTests.BindingProfileMismatchBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Binding: TPrintCenterApprovedBinding;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.BindingProfileRevision := 2;
  Binding := MakeCenterBinding(HashOf('a'));
  Binding.ProfileRevision := 1;
  Readiness := EvaluatePrintReadiness(Snapshot, MakeQualifiedPolicy, Binding,
    HashOf('a'), False);
  Assert.AreEqual(Ord(pbosMismatched), Ord(Readiness.BindingState));
  Assert.IsTrue(HasBlocker(Readiness, 'BINDING_MISMATCHED'));
end;

procedure TPrintOperationalStatusTests.BindingChangedDuringRefreshBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Readiness := EvaluateBase(Snapshot, HashOf('b'));
  Assert.IsTrue(HasBlocker(Readiness, 'BINDING_CHANGED_DURING_REFRESH'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.MissingExpectedBindingBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Readiness := EvaluatePrintReadiness(Snapshot, MakeQualifiedPolicy,
    Default(TPrintCenterApprovedBinding), '', False);
  Assert.IsTrue(HasBlocker(Readiness, 'BINDING_CHANGED_DURING_REFRESH'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.ProfileNotApprovedBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.ProfileApproved := False;
  Snapshot.ProfileApprovalState := ppasMismatched;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(ppasMismatched), Ord(Readiness.ProfileApprovalState));
  Assert.IsTrue(HasBlocker(Readiness, 'PROFILE_NOT_APPROVED'));
end;

procedure TPrintOperationalStatusTests.StockUnavailableBlocksQualification;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.StockQualificationAvailable := False;
  Snapshot.StockQualificationState := psosUnavailable;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(psosUnavailable), Ord(Readiness.StockState));
  Assert.IsTrue(HasBlocker(Readiness, 'STOCK_QUALIFICATION_UNAVAILABLE'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.BackendUnavailableBlocksQualification;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.BackendQualificationAvailable := False;
  Snapshot.BackendState := pbkosUnavailable;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pbkosUnavailable), Ord(Readiness.BackendState));
  Assert.IsTrue(HasBlocker(Readiness, 'BACKEND_QUALIFICATION_UNAVAILABLE'));
end;

procedure TPrintOperationalStatusTests.PrinterVerifiedUnavailableBlocks;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
begin
  Snapshot := QualifiedSnapshot(HashOf('a'));
  Snapshot.PrinterVerifiedAvailable := False;
  Snapshot.PrinterState := pposVerifiedUnavailable;
  Readiness := EvaluateBase(Snapshot, HashOf('a'));
  Assert.AreEqual(Ord(pposVerifiedUnavailable), Ord(Readiness.PrinterState));
  Assert.IsTrue(HasBlocker(Readiness, 'PRINTER_VERIFIED_UNAVAILABLE'));
end;

procedure TPrintOperationalStatusTests.ProductionPolicyDisabledBlocks;
var
  Readiness: TPrintReadiness;
  Policy: TPrintCenterProductionPolicy;
begin
  Policy := DefaultPrintCenterProductionPolicy;
  Readiness := EvaluatePrintReadiness(QualifiedSnapshot(HashOf('a')), Policy,
    MakeCenterBinding(HashOf('a')), HashOf('a'), False);
  Assert.AreEqual(Ord(pppsDisabled), Ord(Readiness.ProductionPolicyState));
  Assert.IsTrue(HasBlocker(Readiness, 'PRODUCTION_PRINTING_DISABLED'));
  Assert.IsFalse(Readiness.SubmissionPreflightAvailable);
end;

procedure TPrintOperationalStatusTests.ProductionPolicyQualificationRequiredState;
var
  Policy: TPrintCenterProductionPolicy;
begin
  Policy := Default(TPrintCenterProductionPolicy);
  Policy.SubmissionQualified := True;
  Assert.AreEqual(Ord(pppsQualificationRequired),
    Ord(ProductionPolicyReadinessState(Policy)));
end;

procedure TPrintOperationalStatusTests.ProductionPolicyEligibleState;
begin
  Assert.AreEqual(Ord(pppsEligibleSubjectToChecks),
    Ord(ProductionPolicyReadinessState(MakeQualifiedPolicy)));
end;

procedure TPrintOperationalStatusTests.HeartbeatAgeCalculatorRejectsInvalidTimestamps;
var
  Age: Int64;
  Observed: TDateTime;
begin
  Observed := EncodeDate(2026, 12, 22) + EncodeTime(12, 0, 0, 0);
  Assert.IsFalse(CalculateHeartbeatAgeSeconds(0, Observed, Age));
  Assert.IsFalse(CalculateHeartbeatAgeSeconds(Observed, 0, Age));
  Assert.IsFalse(CalculateHeartbeatAgeSeconds(Observed, Observed + (1 / OperationalStatusSecondsPerDay), Age));
  Assert.IsTrue(CalculateHeartbeatAgeSeconds(Observed, Observed - (20 / OperationalStatusSecondsPerDay), Age));
  Assert.AreEqual(Int64(20), Age);
end;

end.

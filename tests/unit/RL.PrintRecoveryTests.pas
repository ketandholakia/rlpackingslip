unit RL.PrintRecoveryTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.PrintRecovery,
  RL.PhysicalTestMode,
  RL.MockPrinterBackend,
  RL.MockPrintQueue,
  RL.PrintTestFixtures,
  RL.PrinterProfile,
  RL.WindowsPrintBackend,
  RL.FakeWindowsPrintApi,
  RL.WindowsPrinterTestFixtures;

type
  [TestFixture]
  TPrintRecoveryTests = class
  private
    FClockImpl: TMockPrinterClock;
    FInjector: TMockFailureInjector;
    FBarrier: TMockSynchronizationBarrier;
    FQueueImpl: TMockPrintQueue;
    FBackendImpl: TMockPrinterBackend;
    FAgent: IPrintAgentQueuePort;
    FSupervisor: IPrintQueueSupervisorPort;
    FBackend: IPrinterBackend;
    FClock: IPrinterClock;
    FProcessor: TPrintAttemptProcessor;
    FCoordinator: TPrintRecoveryCoordinator;
    FGeometry: TSlipGeometry;
    FProof: TBytes;
    FMaterial: TQueuedPrintMaterial;
    function OneLabelFixture(LabelID: Int64; Copies: Integer = 1): TBatchFixture;
    function TwoLabelFixture: TBatchFixture;
    function SeedRequest(const UUID, Fingerprint: string; const Fixture: TBatchFixture;
      const Material: TQueuedPrintMaterial; const Purpose: string = 'ORIGINAL';
      PriorAttemptID: Int64 = 0; Supervisor: Boolean = False;
      const Reason: string = ''): TQueueEnqueueReceipt;
    function SeedOne(const UUID: string = '10000000-0000-4000-8000-000000000101';
      LabelID: Int64 = 9001; Copies: Integer = 1): TQueueEnqueueReceipt;
    function RequestForAttempt(AttemptID: Int64; const Tag: string): TPrintSubmissionRequest;
    procedure ExpectQueueErrorKind(const Action: TProc; Kind: TQueueErrorKind);
    procedure FailAt(Point: TPrintFailurePoint; Occurrence: Integer = 1);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure FailurePointCodesCoverAllNamedPoints;
    [Test] procedure NoCandidateReturnsUnprocessed;
    [Test] procedure SuccessfulSubmissionTransitionsToSubmitted;
    [Test] procedure TurnedLabelPassesProcessorAndWindowsBackend;
    [Test] procedure PreflightUnavailableFinishesFailedSafe;
    [Test] procedure InvalidProofPreflightFinishesFailedSafe;
    [Test] procedure RejectedBehaviorAfterAuthorizationIsUnknown;
    [Test] procedure FailureBeforeQueueClaimLeavesPrepared;
    [Test] procedure FailureAfterClaimBeforeCommitRollsBack;
    [Test] procedure FailureAfterClaimCommitLeavesSubmitting;
    [Test] procedure FailureBeforeSubmissionAuthorizationFinishesFailedSafe;
    [Test] procedure FailureAfterAuthorizationCommitLeavesArmedSubmitting;
    [Test] procedure FailureBeforeBackendInvocationFinishesUnknown;
    [Test] procedure FailureDuringTransmissionFinishesUnknown;
    [Test] procedure FailureAfterExternalAcceptancePreservesAcceptance;
    [Test] procedure FailureBeforeReceiptDeliveryFinishesUnknown;
    [Test] procedure FailureAfterReceiptDeliveryLeavesSubmittingForRecovery;
    [Test] procedure FailureBeforeDatabaseResultPersistenceLeavesSubmitting;
    [Test] procedure FailureDuringDatabaseResultCommitRollsBack;
    [Test] procedure FailureAfterDatabaseResultCommitKeepsTerminalState;
    [Test] procedure TimeoutFinishesUnknownAndHolds;
    [Test] procedure LostAcknowledgementNoDuplicateOnRetry;
    [Test] procedure UnknownReconcileBeforeRelease;
    [Test] procedure RecoverStaleAttemptIsolatesGeneration;
    [Test] procedure StaleFenceAndGenerationRejected;
    [Test] procedure QueueHoldPreventsAuthorization;
    [Test] procedure RestoreEpochRotationInvalidatesOldAgent;
    [Test] procedure CancelBeforeSubmissionPreventsBackendCall;
    [Test] procedure CancelAfterAcceptanceDoesNotRewriteSubmitted;
    [Test] procedure SupersededPendingCannotBeClaimed;
    [Test] procedure SupersededUnarmedCannotArm;
    [Test] procedure AlreadyAuthorizedWorkNotRecalled;
    [Test] procedure DuplicateUuidReplaysSameReceipt;
    [Test] procedure ChangedFingerprintConflicts;
    [Test] procedure DifferentUuidSameOriginalRejected;
    [Test] procedure MultipleConfirmedCopiesExpand;
    [Test] procedure OverlappingClaimRejected;
    [Test] procedure RepeatedAgentPollingNoDuplicate;
    [Test] procedure SupervisorReplacementRetainsPriorLink;
    [Test] procedure SpoolObservationAbsentDoesNotDowngradeSubmitted;
    [Test] procedure ProcessorBarrierRecordsNamedPoints;
    [Test] procedure ProviderRefusalFinishesFailedSafeBeforeAuthorization;
    [Test] procedure ProviderBackendUsedForPreflightAndSubmit;
    [Test] procedure ProviderRequiresGateFailsClosed;
    [Test] procedure BackendRequiredUnlessProviderSupplied;
  end;

implementation

type
  // Local no-op gate and provider doubles for the provider seam tests. The
  // gate accepts every check; the providers either refuse with a detail or
  // hand out one specific backend.
  TPassThroughPhysicalTestGate = class(TInterfacedObject, IPhysicalTestGate)
  public
    function Active: Boolean;
    function NoticeText: string;
    function SessionSnapshot: TPhysicalTestSession;
    procedure CheckSession;
    procedure CheckBinding(const QueueName, HostName: string;
      ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
    procedure CheckBeforeClaim;
    procedure CheckTarget(const QueueName: string; ProfileID: Int64;
      ProfileRevision: Integer; const BindingHash: string);
    procedure CheckSubmission(const QueueName, HostName: string;
      ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string;
      LabelCount: Integer; const RequestUUID: string = '');
    procedure ReserveSubmission(const Reservation: TPhysicalTestReservation);
    procedure BindSubmission(const RequestUUID, Fingerprint: string; JobID: Int64);
    procedure CheckCandidateAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure CheckClaimedAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure BeginSend(const Target: TPhysicalTestAttemptTarget);
    procedure ConfirmAccepted(AttemptID: Int64);
    procedure ConfirmUnknown(AttemptID: Int64; const Detail: string);
    function Status: TPhysicalTestStatus;
  end;

  TRefusingTestProvider = class(TInterfacedObject, IPhysicalTestBackendProvider)
  public
    function ResolveBackend(const Claim: TQueueClaim;
      const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
      out Detail: string): Boolean;
  end;

  TProvidingTestProvider = class(TInterfacedObject, IPhysicalTestBackendProvider)
  private
    FBackend: IPrinterBackend;
  public
    constructor Create(const Backend: IPrinterBackend);
    function ResolveBackend(const Claim: TQueueClaim;
      const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
      out Detail: string): Boolean;
  end;

function TPassThroughPhysicalTestGate.Active: Boolean;
begin
  Result := True;
end;

function TPassThroughPhysicalTestGate.NoticeText: string;
begin
  Result := '';
end;

function TPassThroughPhysicalTestGate.SessionSnapshot: TPhysicalTestSession;
begin
  Result := Default(TPhysicalTestSession);
end;

procedure TPassThroughPhysicalTestGate.CheckSession;
begin
end;

procedure TPassThroughPhysicalTestGate.CheckBinding(const QueueName,
  HostName: string; ProfileID: Int64; ProfileRevision: Integer;
  const BindingHash: string);
begin
end;

procedure TPassThroughPhysicalTestGate.CheckBeforeClaim;
begin
end;

procedure TPassThroughPhysicalTestGate.CheckTarget(const QueueName: string;
  ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
begin
end;

procedure TPassThroughPhysicalTestGate.CheckSubmission(const QueueName,
  HostName: string; ProfileID: Int64; ProfileRevision: Integer;
  const BindingHash: string; LabelCount: Integer;
  const RequestUUID: string);
begin
end;

procedure TPassThroughPhysicalTestGate.ReserveSubmission(
  const Reservation: TPhysicalTestReservation);
begin
end;

procedure TPassThroughPhysicalTestGate.BindSubmission(const RequestUUID,
  Fingerprint: string; JobID: Int64);
begin
end;

procedure TPassThroughPhysicalTestGate.CheckCandidateAttempt(
  const Target: TPhysicalTestAttemptTarget);
begin
end;

procedure TPassThroughPhysicalTestGate.CheckClaimedAttempt(
  const Target: TPhysicalTestAttemptTarget);
begin
end;

procedure TPassThroughPhysicalTestGate.BeginSend(
  const Target: TPhysicalTestAttemptTarget);
begin
end;

procedure TPassThroughPhysicalTestGate.ConfirmAccepted(AttemptID: Int64);
begin
end;

procedure TPassThroughPhysicalTestGate.ConfirmUnknown(AttemptID: Int64;
  const Detail: string);
begin
end;

function TPassThroughPhysicalTestGate.Status: TPhysicalTestStatus;
begin
  Result := Default(TPhysicalTestStatus);
  Result.LedgerReady := True;
end;

function TRefusingTestProvider.ResolveBackend(const Claim: TQueueClaim;
  const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
  out Detail: string): Boolean;
begin
  Backend := nil;
  Detail := 'The approved test printer is not connected for this attempt.';
  Result := False;
end;

constructor TProvidingTestProvider.Create(const Backend: IPrinterBackend);
begin
  inherited Create;
  FBackend := Backend;
end;

function TProvidingTestProvider.ResolveBackend(const Claim: TQueueClaim;
  const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
  out Detail: string): Boolean;
begin
  Backend := FBackend;
  Detail := '';
  Result := True;
end;

procedure TPrintRecoveryTests.Setup;
begin
  FClockImpl := TMockPrinterClock.Create(EncodeDate(2026, 12, 21) + 0.5);
  FInjector := TMockFailureInjector.Create;
  FBarrier := TMockSynchronizationBarrier.Create(True);
  FGeometry := MakeGeometry;
  FProof := MakeProof(FGeometry);
  FMaterial := MakeMaterial(FGeometry, FProof);
  FQueueImpl := TMockPrintQueue.Create('10000000-0000-4000-8000-000000000001', 7);
  FQueueImpl.Injector := FInjector;
  FQueueImpl.Barrier := FBarrier;
  FBackendImpl := TMockPrinterBackend.Create(FClockImpl, FInjector, FBarrier);
  FAgent := FQueueImpl;
  FSupervisor := FQueueImpl;
  FBackend := FBackendImpl;
  FClock := FClockImpl;
  FProcessor := TPrintAttemptProcessor.Create(FAgent, FBackend, FClock, FInjector, FBarrier);
  FCoordinator := TPrintRecoveryCoordinator.Create(FAgent, FSupervisor, FBackend, FClock);
end;

procedure TPrintRecoveryTests.TearDown;
begin
  FProcessor.Free;
  FCoordinator.Free;
  FAgent := nil;
  FSupervisor := nil;
  FBackend := nil;
  FClock := nil;
end;

procedure TPrintRecoveryTests.FailAt(Point: TPrintFailurePoint; Occurrence: Integer);
begin
  FInjector.FailOnce(Point, Occurrence, 'fixture failure');
end;

procedure TPrintRecoveryTests.ExpectQueueErrorKind(const Action: TProc;
  Kind: TQueueErrorKind);
var
  Raised: Boolean;
begin
  Raised := False;
  try
    Action();
  except
    on E: EPrintQueueError do
    begin
      Raised := True;
      Assert.AreEqual(Ord(Kind), Ord(E.Kind));
    end;
  end;
  Assert.IsTrue(Raised, 'Expected typed queue rejection.');
end;

function TPrintRecoveryTests.OneLabelFixture(LabelID: Int64;
  Copies: Integer): TBatchFixture;
begin
  Result := Default(TBatchFixture);
  Result.DispatchID := 900;
  SetLength(Result.Labels, 1);
  SetLength(Result.Copies, 1);
  SetLength(Result.ProductIDs, 1);
  SetLength(Result.BoxNumbers, 1);
  SetLength(Result.Quantities, 1);
  SetLength(Result.PackingTexts, 1);
  Result.Labels[0] := LabelID;
  Result.Copies[0] := Copies;
  Result.ProductIDs[0] := 501;
  Result.BoxNumbers[0] := 1;
  Result.Quantities[0] := 6000;
  Result.PackingTexts[0] := '4 ROLL X 1500';
end;

function TPrintRecoveryTests.TwoLabelFixture: TBatchFixture;
begin
  Result := Default(TBatchFixture);
  Result.DispatchID := 900;
  SetLength(Result.Labels, 2);
  SetLength(Result.Copies, 2);
  SetLength(Result.ProductIDs, 2);
  SetLength(Result.BoxNumbers, 2);
  SetLength(Result.Quantities, 2);
  SetLength(Result.PackingTexts, 2);
  Result.Labels[0] := 9001; Result.Labels[1] := 9002;
  Result.Copies[0] := 1; Result.Copies[1] := 1;
  Result.ProductIDs[0] := 501; Result.ProductIDs[1] := 501;
  Result.BoxNumbers[0] := 1; Result.BoxNumbers[1] := 2;
  Result.Quantities[0] := 6000; Result.Quantities[1] := 4500;
  Result.PackingTexts[0] := '4 ROLL X 1500'; Result.PackingTexts[1] := '3 ROLL X 1500';
end;

function TPrintRecoveryTests.SeedRequest(const UUID, Fingerprint: string;
  const Fixture: TBatchFixture; const Material: TQueuedPrintMaterial;
  const Purpose: string; PriorAttemptID: Int64; Supervisor: Boolean;
  const Reason: string): TQueueEnqueueReceipt;
var
  Request: TQueueEnqueueRequest;
begin
  Request := MakeEnqueueRequest(UUID, Fingerprint, Fixture, Material,
    Purpose, PriorAttemptID, Supervisor, Reason);
  Result := FQueueImpl.Enqueue(Request);
end;

function TPrintRecoveryTests.SeedOne(const UUID: string; LabelID: Int64;
  Copies: Integer): TQueueEnqueueReceipt;
begin
  Result := SeedRequest(UUID, 'fingerprint-' + UUID,
    OneLabelFixture(LabelID, Copies), FMaterial);
end;

function TPrintRecoveryTests.RequestForAttempt(AttemptID: Int64;
  const Tag: string): TPrintSubmissionRequest;
var
  Material: TQueuedPrintMaterial;
begin
  Material := FQueueImpl.AttemptMaterial(AttemptID);
  Result := Default(TPrintSubmissionRequest);
  Result.LogicalJobID := Material.JobID;
  Result.AttemptID := Material.AttemptID;
  Result.DispatchID := Material.DispatchID;
  Result.LabelID := Material.LabelID;
  Result.CopyNumber := Material.CopyNumber;
  Result.CorrelationTag := Tag;
  Result.ProofSHA256 := Material.ProofSHA256;
  Result.ProofBytes := Copy(Material.ProofBytes);
  Result.Geometry := Material.Geometry;
  Result.ProfileID := Material.ProfileID;
  Result.ProfileRevision := Material.ProfileRevision;
  Result.Backend := Material.Backend;
  Result.QueueName := Material.QueueName;
  Result.Media := Material.Media;
  Result.ThermalMode := Material.ThermalMode;
end;

procedure TPrintRecoveryTests.FailurePointCodesCoverAllNamedPoints;
var
  Point: TPrintFailurePoint;
  Seen: string;
  Code: string;
begin
  Seen := ';';
  for Point := Low(TPrintFailurePoint) to High(TPrintFailurePoint) do
  begin
    Code := PrintFailurePointCode(Point);
    Assert.IsTrue(Code <> '');
    Assert.IsTrue(Pos(';' + Code + ';', Seen) = 0);
    Seen := Seen + Code + ';';
  end;
  Assert.AreEqual(13, Integer(Length(Seen) - Length(StringReplace(Seen, ';', '', [rfReplaceAll])) - 1));
end;

procedure TPrintRecoveryTests.NoCandidateReturnsUnprocessed;
var
  ResultValue: TPrintAttemptResult;
begin
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.IsFalse(ResultValue.Processed);
  Assert.AreEqual(Ord(paoNoCandidate), Ord(ResultValue.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.SuccessfulSubmissionTransitionsToSubmitted;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.IsTrue(ResultValue.Processed);
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitted), Ord(ResultValue.PersistedState));
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual('COMPLETE', FQueueImpl.JobState(Seed.JobID));
  Assert.IsTrue(ResultValue.DocumentTag <> '');
end;

procedure TPrintRecoveryTests.PreflightUnavailableFinishesFailedSafe;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FBackendImpl.Availability := paOffline;
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoFailedSafe), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasFailedSafe), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual('ATTENTION', FQueueImpl.JobState(Seed.JobID));
end;

procedure TPrintRecoveryTests.InvalidProofPreflightFinishesFailedSafe;
var
  Seed: TQueueEnqueueReceipt;
  Bad: TQueuedPrintMaterial;
  ResultValue: TPrintAttemptResult;
begin
  Bad := FMaterial;
  Bad.ProofBytes := Copy(FMaterial.ProofBytes);
  Bad.ProofBytes[0] := 0;
  Bad.ProofSHA256 := StringOfChar('0', 64);
  Seed := SeedRequest('10000000-0000-4000-8000-000000000201', 'bad-proof',
    OneLabelFixture(9002), Bad);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoFailedSafe), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasFailedSafe), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.RejectedBehaviorAfterAuthorizationIsUnknown;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FBackendImpl.Behavior := msbRejectBeforeAcceptance;
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.FailureBeforeQueueClaimLeavesPrepared;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpBeforeQueueClaim);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoInterruptedBeforeClaim), Ord(ResultValue.Outcome));
  Assert.IsTrue(ResultValue.HasFailure);
  Assert.AreEqual(Ord(fpBeforeQueueClaim), Ord(ResultValue.FailurePoint));
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.FailureAfterClaimBeforeCommitRollsBack;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpAfterClaimBeforeCommit);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoInterruptedBeforeClaim), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.FailureAfterClaimCommitLeavesSubmitting;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpAfterClaimCommit);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoInterruptedAfterClaim), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual('', FQueueImpl.AttemptDocumentTag(Seed.AttemptIDs[0]));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.FailureBeforeSubmissionAuthorizationFinishesFailedSafe;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpBeforeSubmissionAuthorization);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoFailedSafe), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(fpBeforeSubmissionAuthorization), Ord(ResultValue.FailurePoint));
  Assert.AreEqual(Ord(qasFailedSafe), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.FailureAfterAuthorizationCommitLeavesArmedSubmitting;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  ResultValue, Second: TPrintAttemptResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  FailAt(fpAfterAuthorizationCommit);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoInterruptedAfterAuthorization), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.IsTrue(FQueueImpl.AttemptDocumentTag(AttemptID) <> '');
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Second := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoNoCandidate), Ord(Second.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.FailureBeforeBackendInvocationFinishesUnknown;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpBeforeBackendInvocation);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(fpBeforeBackendInvocation), Ord(ResultValue.FailurePoint));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.FailureDuringTransmissionFinishesUnknown;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpDuringSimulatedTransmission);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.FailureAfterExternalAcceptancePreservesAcceptance;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpAfterSimulatedExternalAcceptance);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(Ord(pssAccepted), Ord(FBackendImpl.SubmissionAt(0).ResultReturned));
end;

procedure TPrintRecoveryTests.FailureBeforeReceiptDeliveryFinishesUnknown;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpBeforeReceiptDelivery);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.FailureAfterReceiptDeliveryLeavesSubmittingForRecovery;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  ResultValue, Second: TPrintAttemptResult;
  Observed: TRecoveryResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  FailAt(fpAfterReceiptDelivery);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoInterruptedAfterReceipt), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Second := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoNoCandidate), Ord(Second.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Observed := FCoordinator.ObserveAttempt(AttemptID, ResultValue.DocumentTag);
  Assert.IsTrue(Observed.Succeeded);
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
end;

procedure TPrintRecoveryTests.FailureBeforeDatabaseResultPersistenceLeavesSubmitting;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpBeforeDatabaseResultPersistence);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoInterruptedAfterReceipt), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.FailureDuringDatabaseResultCommitRollsBack;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  FailAt(fpDuringDatabaseResultCommit);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoInterruptedPersistence), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.FailureAfterDatabaseResultCommitKeepsTerminalState;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FailAt(fpAfterDatabaseResultCommit);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoCompletedAfterCommit), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.TimeoutFinishesUnknownAndHolds;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FBackendImpl.Behavior := msbTimeout;
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(0, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.LostAcknowledgementNoDuplicateOnRetry;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue, Retry: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FBackendImpl.Behavior := msbAcceptThenLoseAcknowledgement;
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Retry := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoClaimRejected), Ord(Retry.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.UnknownReconcileBeforeRelease;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  ResultValue: TPrintAttemptResult;
  ReleaseResult, ReconcileResult, ReleaseAgain: TRecoveryResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  FBackendImpl.Behavior := msbAcceptThenLoseAcknowledgement;
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  ReleaseResult := FCoordinator.ReleaseQueue('10000000-0000-4000-8000-000000000001', 7, 'try');
  Assert.IsFalse(ReleaseResult.Succeeded);
  ReconcileResult := FCoordinator.ReconcileUnknown(AttemptID, 'NO_REPRINT', 'looked at labels');
  Assert.IsTrue(ReconcileResult.Succeeded);
  Assert.AreEqual('NO_REPRINT', ReconcileResult.Decision);
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(AttemptID)));
  ReleaseAgain := FCoordinator.ReleaseQueue('10000000-0000-4000-8000-000000000001', 7, 'reviewed');
  Assert.IsTrue(ReleaseAgain.Succeeded);
  Assert.IsFalse(FQueueImpl.IsHeld);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.RecoverStaleAttemptIsolatesGeneration;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  Claim: TQueueClaim;
  Authorization: TQueueAuthorization;
  HoldResult, RecoverResult: TRecoveryResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  Claim := FQueueImpl.Claim(AttemptID, 7, '10000000-0000-4000-8000-000000000001');
  Authorization := FQueueImpl.Arm(Claim, 7, Claim.BindingHash);
  HoldResult := FCoordinator.HoldQueue('isolate stale worker');
  Assert.IsTrue(HoldResult.Succeeded);
  RecoverResult := FCoordinator.RecoverStale(AttemptID, 7,
    '10000000-0000-4000-8000-000000000001', Claim.FenceToken, 'isolated host');
  Assert.IsTrue(RecoverResult.Succeeded);
  Assert.AreEqual(Ord(qasUnknown), Ord(RecoverResult.AfterState));
  Assert.AreEqual(Int64(8), FQueueImpl.CurrentGeneration);
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Finish(Claim, 7, Authorization, qasUnknown, Claim.QueueName,
        Authorization.DocumentTag, 0, 0, 'late');
    end, qekStaleGeneration);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.StaleFenceAndGenerationRejected;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  Claim, WrongClaim: TQueueClaim;
  Authorization: TQueueAuthorization;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Claim(AttemptID, 6, '10000000-0000-4000-8000-000000000001');
    end, qekStaleGeneration);
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Claim(AttemptID, 7, '10000000-0000-4000-8000-000000000002');
    end, qekStaleEpoch);
  Claim := FQueueImpl.Claim(AttemptID, 7, '10000000-0000-4000-8000-000000000001');
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Arm(Claim, 6, Claim.BindingHash);
    end, qekStaleGeneration);
  Authorization := FQueueImpl.Arm(Claim, 7, Claim.BindingHash);
  WrongClaim := Claim;
  WrongClaim.FenceToken := StringOfChar('f', 36);
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Finish(WrongClaim, 7, Authorization, qasFailedSafe,
        Claim.QueueName, '', 0, 0, 'wrong fence');
    end, qekStaleFence);
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.QueueHoldPreventsAuthorization;
var
  Seed: TQueueEnqueueReceipt;
  HoldResult: TRecoveryResult;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  HoldResult := FCoordinator.HoldQueue('maintenance');
  Assert.IsTrue(HoldResult.Succeeded);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoClaimRejected), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.RestoreEpochRotationInvalidatesOldAgent;
var
  Seed: TQueueEnqueueReceipt;
  HoldResult, CancelResult, ReleaseResult: TRecoveryResult;
  ResultValue: TPrintAttemptResult;
  NewProcessor: TPrintAttemptProcessor;
  NewSeed: TQueueEnqueueReceipt;
begin
  Seed := SeedOne;
  HoldResult := FCoordinator.HoldQueue('restore rehearsal');
  Assert.IsTrue(HoldResult.Succeeded);
  FSupervisor.RotateEpoch('10000000-0000-4000-8000-000000000009', 7);
  Assert.AreEqual(Int64(8), FQueueImpl.CurrentGeneration);
  Assert.AreEqual('10000000-0000-4000-8000-000000000009', FQueueImpl.CurrentEpoch);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoClaimRejected), Ord(ResultValue.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  CancelResult := FCoordinator.CancelRemaining(Seed.JobID, 'obsolete restored work');
  Assert.IsTrue(CancelResult.Succeeded);
  ReleaseResult := FCoordinator.ReleaseQueue('10000000-0000-4000-8000-000000000009', 8, 'reviewed');
  Assert.IsTrue(ReleaseResult.Succeeded);
  NewSeed := SeedRequest('10000000-0000-4000-8000-000000000301', 'new-epoch',
    OneLabelFixture(9003), FMaterial);
  NewProcessor := TPrintAttemptProcessor.Create(FAgent, FBackend, FClock);
  try
    ResultValue := NewProcessor.ProcessNext(8, '10000000-0000-4000-8000-000000000009');
    Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
    Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(NewSeed.AttemptIDs[0])));
    Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  finally
    NewProcessor.Free;
  end;
end;

procedure TPrintRecoveryTests.CancelBeforeSubmissionPreventsBackendCall;
var
  Seed: TQueueEnqueueReceipt;
  CancelResult: TRecoveryResult;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  CancelResult := FCoordinator.CancelRemaining(Seed.JobID, 'operator cancelled');
  Assert.IsTrue(CancelResult.Succeeded);
  Assert.AreEqual(Ord(qasCancelled), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoNoCandidate), Ord(ResultValue.Outcome));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(0, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.CancelAfterAcceptanceDoesNotRewriteSubmitted;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  ResultValue: TPrintAttemptResult;
  CancelResult: TRecoveryResult;
  Request: TPrintCancellationRequest;
  SpoolCancel: TRecoveryResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  CancelResult := FCoordinator.CancelRemaining(Seed.JobID, 'stop late');
  Assert.IsFalse(CancelResult.Succeeded);
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(AttemptID)));
  Request := Default(TPrintCancellationRequest);
  Request.ExternalJobID := FQueueImpl.AttemptExternalJobID(AttemptID);
  Request.CorrelationTag := FQueueImpl.AttemptDocumentTag(AttemptID);
  Request.QueueName := FQueueImpl.AttemptQueueName(AttemptID);
  FBackendImpl.SpoolCancellationAccepted := True;
  SpoolCancel := FCoordinator.RequestSpoolCancellation(Request);
  Assert.IsTrue(SpoolCancel.Succeeded);
  Assert.AreEqual(1, FBackendImpl.CancellationRequestCount);
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.SupersededPendingCannotBeClaimed;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  FQueueImpl.MarkDispatchSuperseded(900);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoClaimRejected), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.SupersededUnarmedCannotArm;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  Claim: TQueueClaim;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  Claim := FQueueImpl.Claim(AttemptID, 7, '10000000-0000-4000-8000-000000000001');
  FQueueImpl.MarkDispatchSuperseded(900);
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Arm(Claim, 7, Claim.BindingHash);
    end, qekSuperseded);
  Assert.AreEqual(Ord(qasSubmitting), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual('', FQueueImpl.AttemptDocumentTag(AttemptID));
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
end;

procedure TPrintRecoveryTests.AlreadyAuthorizedWorkNotRecalled;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  Claim: TQueueClaim;
  Authorization: TQueueAuthorization;
  Request: TPrintSubmissionRequest;
  Receipt: TPrintSubmissionReceipt;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  Claim := FQueueImpl.Claim(AttemptID, 7, '10000000-0000-4000-8000-000000000001');
  Authorization := FQueueImpl.Arm(Claim, 7, Claim.BindingHash);
  FQueueImpl.MarkDispatchSuperseded(900);
  Request := RequestForAttempt(AttemptID, Authorization.DocumentTag);
  Receipt := FBackend.Submit(Request);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  FQueueImpl.Finish(Claim, 7, Authorization, qasSubmitted, Receipt.QueueName,
    Authorization.DocumentTag, Receipt.ExternalJobID, Receipt.BytesAccepted, '');
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.DuplicateUuidReplaysSameReceipt;
var
  Seed, Replay: TQueueEnqueueReceipt;
begin
  Seed := SeedRequest('10000000-0000-4000-8000-000000000401', 'same-fp',
    OneLabelFixture(9004), FMaterial);
  Replay := SeedRequest('10000000-0000-4000-8000-000000000401', 'same-fp',
    OneLabelFixture(9004), FMaterial);
  Assert.AreEqual(Seed.JobID, Replay.JobID);
  Assert.AreEqual(Integer(Length(Seed.AttemptIDs)), Integer(Length(Replay.AttemptIDs)));
  Assert.AreEqual(Seed.AttemptIDs[0], Replay.AttemptIDs[0]);
  Assert.AreEqual(1, FQueueImpl.JobAttemptCount(Seed.JobID));
end;

procedure TPrintRecoveryTests.ChangedFingerprintConflicts;
var
  Seed: TQueueEnqueueReceipt;
begin
  Seed := SeedRequest('10000000-0000-4000-8000-000000000402', 'fp-a',
    OneLabelFixture(9005), FMaterial);
  ExpectQueueErrorKind(
    procedure
    begin
      SeedRequest('10000000-0000-4000-8000-000000000402', 'fp-b',
        OneLabelFixture(9005), FMaterial);
    end, qekConflict);
  Assert.AreEqual(1, FQueueImpl.JobAttemptCount(Seed.JobID));
end;

procedure TPrintRecoveryTests.DifferentUuidSameOriginalRejected;
var
  Seed: TQueueEnqueueReceipt;
begin
  Seed := SeedRequest('10000000-0000-4000-8000-000000000403', 'fp-a',
    OneLabelFixture(9006), FMaterial);
  ExpectQueueErrorKind(
    procedure
    begin
      SeedRequest('10000000-0000-4000-8000-000000000404', 'fp-b',
        OneLabelFixture(9006), FMaterial);
    end, qekDuplicateOriginal);
  Assert.AreEqual(1, FQueueImpl.JobAttemptCount(Seed.JobID));
  Assert.AreEqual(1, Integer(Length(FQueueImpl.AttemptIDs)));
end;

procedure TPrintRecoveryTests.MultipleConfirmedCopiesExpand;
var
  Request: TQueueEnqueueRequest;
  Receipt: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Request := MakeEnqueueRequest('10000000-0000-4000-8000-000000000405', 'fp-copies',
    OneLabelFixture(9007, 2), FMaterial);
  Request.Confirmed := False;
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Enqueue(Request);
    end, qekInvalidInput);
  Request.Confirmed := True;
  Receipt := FQueueImpl.Enqueue(Request);
  Assert.AreEqual(2, Integer(Length(Receipt.AttemptIDs)));
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  Assert.AreEqual(2, FBackendImpl.SubmissionCount);
  Assert.AreEqual(1, FBackendImpl.SubmissionAt(0).CopyNumber);
  Assert.AreEqual(2, FBackendImpl.SubmissionAt(1).CopyNumber);
  Assert.AreEqual(FBackendImpl.SubmissionAt(0).LabelID, FBackendImpl.SubmissionAt(1).LabelID);
end;

procedure TPrintRecoveryTests.OverlappingClaimRejected;
var
  Seed: TQueueEnqueueReceipt;
  Claim: TQueueClaim;
begin
  Seed := SeedRequest('10000000-0000-4000-8000-000000000406', 'fp-two',
    TwoLabelFixture, FMaterial);
  Claim := FQueueImpl.Claim(Seed.AttemptIDs[0], 7, '10000000-0000-4000-8000-000000000001');
  Assert.IsTrue(Claim.AttemptID = Seed.AttemptIDs[0]);
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Claim(Seed.AttemptIDs[1], 7, '10000000-0000-4000-8000-000000000001');
    end, qekConflict);
  Assert.AreEqual(Ord(qasPrepared), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[1])));
end;

procedure TPrintRecoveryTests.RepeatedAgentPollingNoDuplicate;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoNoCandidate), Ord(ResultValue.Outcome));
  Assert.AreEqual(1, FBackendImpl.InvocationCount);
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
end;

procedure TPrintRecoveryTests.SupervisorReplacementRetainsPriorLink;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
  Request: TQueueEnqueueRequest;
  ReplaceSeed: TQueueEnqueueReceipt;
begin
  Seed := SeedOne('10000000-0000-4000-8000-000000000407', 9008);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  Request := MakeEnqueueRequest('10000000-0000-4000-8000-000000000408', 'fp-rep',
    OneLabelFixture(9008), FMaterial, 'REPRINT', Seed.AttemptIDs[0], False, 'Damaged');
  ExpectQueueErrorKind(
    procedure
    begin
      FQueueImpl.Enqueue(Request);
    end, qekPermissionDenied);
  Request.Supervisor := True;
  ReplaceSeed := FQueueImpl.Enqueue(Request);
  Assert.AreEqual(Seed.AttemptIDs[0], FQueueImpl.AttemptPriorID(ReplaceSeed.AttemptIDs[0]));
  ExpectQueueErrorKind(
    procedure
    begin
      SeedRequest('10000000-0000-4000-8000-000000000409', 'fp-rep2',
        OneLabelFixture(9008), FMaterial, 'REPRINT', Seed.AttemptIDs[0], True, 'Damaged');
    end, qekConflict);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(Seed.AttemptIDs[0])));
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(ReplaceSeed.AttemptIDs[0])));
  Assert.AreEqual(2, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.SpoolObservationAbsentDoesNotDowngradeSubmitted;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  ResultValue: TPrintAttemptResult;
  Observed: TRecoveryResult;
begin
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  Observed := FCoordinator.ObserveAttempt(AttemptID, ResultValue.DocumentTag);
  Assert.IsTrue(Observed.Succeeded);
  Assert.AreEqual(Ord(qasSubmitted), Ord(Observed.AfterState));
  Assert.AreEqual(Ord(pokPresent), Ord(Observed.Observation.Kind));
  FBackendImpl.SimulateSpoolerRestart;
  Observed := FCoordinator.ObserveAttempt(AttemptID, ResultValue.DocumentTag);
  Assert.IsTrue(Observed.Succeeded);
  Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(AttemptID)));
  Assert.AreEqual(Ord(pokUnknown), Ord(Observed.Observation.Kind));
  Assert.AreEqual(1, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintRecoveryTests.ProcessorBarrierRecordsNamedPoints;
var
  Seed: TQueueEnqueueReceipt;
  ResultValue: TPrintAttemptResult;
begin
  Seed := SeedOne;
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  Assert.AreEqual(1, FBarrier.ArrivalCount('before_queue_claim'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('after_claim_before_commit'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('after_claim_commit'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('before_submission_authorization'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('after_authorization_commit'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('before_backend_invocation'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('during_simulated_transmission'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('after_simulated_external_acceptance'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('before_receipt_delivery'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('after_receipt_delivery'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('before_database_result_persistence'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('during_database_result_commit'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('after_database_result_commit'));
end;

procedure TPrintRecoveryTests.TurnedLabelPassesProcessorAndWindowsBackend;
var
  Profile: TPrinterProfile;
  Api: TFakeWindowsPrintApi;
  Backend: IPrinterBackend;
  Processor: TPrintAttemptProcessor;
  Seed: TQueueEnqueueReceipt;
  Outcome: TPrintAttemptResult;
begin
  Profile := MakeNominalProfile(True, 90);
  FGeometry := MakeNominalGeometry(Profile);
  FProof := MakeProofWithInk(FGeometry, 100, 200, 300, 400);
  FMaterial := MakeMaterial(FGeometry, FProof, Profile.QueueName,
    Profile.ProfileID, Profile.Revision);
  Api := TFakeWindowsPrintApi.Create(Profile);
  Api.SetDriverDefaultPage(2430, 1800);
  // Page reported by the TSC driver for 100 x 150 mm at 300 dpi.
  Api.SetJobPage(1182, 1772);
  Backend := TWindowsPrintBackend.Create(Profile, Api, FClock,
    MakeBackendOptions(Profile));
  Seed := SeedOne;
  Processor := TPrintAttemptProcessor.Create(FAgent, Backend, FClock);
  try
    Outcome := Processor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
    Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(
      Seed.AttemptIDs[0])), Outcome.ErrorText);
    Assert.AreEqual(1, Api.DrawCalls);
    Assert.AreEqual(1181, Api.LastDrawSourceWidth);
    Assert.AreEqual(1772, Api.LastDrawSourceHeight);
  finally
    Processor.Free;
  end;
end;

procedure TPrintRecoveryTests.ProviderRefusalFinishesFailedSafeBeforeAuthorization;
var
  Seed: TQueueEnqueueReceipt;
  AttemptID: Int64;
  Gate: IPhysicalTestGate;
  Provider: IPhysicalTestBackendProvider;
  Processor: TPrintAttemptProcessor;
  ResultValue: TPrintAttemptResult;
begin
  // A provider refusal lands after the gate accepted the claimed attempt and
  // before authorization: the attempt finishes FAILED_SAFE, no backend call
  // is made, and no new attempt is created.
  Seed := SeedOne;
  AttemptID := Seed.AttemptIDs[0];
  Gate := TPassThroughPhysicalTestGate.Create;
  Provider := TRefusingTestProvider.Create;
  Processor := TPrintAttemptProcessor.Create(FAgent, nil, FClock, FInjector,
    FBarrier, Gate, Provider);
  try
    ResultValue := Processor.ProcessNext(7,
      '10000000-0000-4000-8000-000000000001');
    Assert.AreEqual(Ord(paoTestModeRefused), Ord(ResultValue.Outcome));
    Assert.AreEqual(Ord(qasFailedSafe), Ord(FQueueImpl.AttemptState(AttemptID)));
    Assert.AreEqual(0, FBackendImpl.InvocationCount);
    Assert.AreEqual('ATTENTION', FQueueImpl.JobState(Seed.JobID));
    Assert.AreEqual(1, FQueueImpl.JobAttemptCount(Seed.JobID));
  finally
    Processor.Free;
  end;
end;

procedure TPrintRecoveryTests.ProviderBackendUsedForPreflightAndSubmit;
var
  Seed: TQueueEnqueueReceipt;
  Gate: IPhysicalTestGate;
  OwnBackendImpl: TMockPrinterBackend;
  OwnBackend: IPrinterBackend;
  Provider: IPhysicalTestBackendProvider;
  Processor: TPrintAttemptProcessor;
  ResultValue: TPrintAttemptResult;
begin
  // The provider backend, not the configured one, runs preflight and submit
  // for the attempt; the configured backend is never consulted.
  Seed := SeedOne;
  Gate := TPassThroughPhysicalTestGate.Create;
  OwnBackendImpl := TMockPrinterBackend.Create(FClockImpl, FInjector, FBarrier);
  OwnBackend := OwnBackendImpl;
  Provider := TProvidingTestProvider.Create(OwnBackend);
  Processor := TPrintAttemptProcessor.Create(FAgent, FBackend, FClock,
    FInjector, FBarrier, Gate, Provider);
  try
    ResultValue := Processor.ProcessNext(7,
      '10000000-0000-4000-8000-000000000001');
    Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
    Assert.AreEqual(1, OwnBackendImpl.InvocationCount);
    Assert.AreEqual(1, OwnBackendImpl.ExternalAcceptanceCount);
    Assert.AreEqual(0, FBackendImpl.InvocationCount);
    Assert.AreEqual(Ord(qasSubmitted), Ord(FQueueImpl.AttemptState(
      Seed.AttemptIDs[0])));
  finally
    Processor.Free;
  end;
end;

procedure TPrintRecoveryTests.ProviderRequiresGateFailsClosed;
var
  Provider: IPhysicalTestBackendProvider;
begin
  Provider := TRefusingTestProvider.Create;
  Assert.WillRaise(procedure
    begin
      TPrintAttemptProcessor.Create(FAgent, FBackend, FClock, FInjector,
        FBarrier, nil, Provider).Free;
    end, EPrintQueueError);
end;

procedure TPrintRecoveryTests.BackendRequiredUnlessProviderSupplied;
var
  Gate: IPhysicalTestGate;
  Provider: IPhysicalTestBackendProvider;
  Processor: TPrintAttemptProcessor;
begin
  // No backend and no provider is rejected; a provider alone is allowed only
  // under the gate and then carries the backend per attempt.
  Assert.WillRaise(procedure
    begin
      TPrintAttemptProcessor.Create(FAgent, nil, FClock).Free;
    end, EPrintQueueError);
  Gate := TPassThroughPhysicalTestGate.Create;
  Provider := TRefusingTestProvider.Create;
  Processor := TPrintAttemptProcessor.Create(FAgent, nil, FClock, FInjector,
    FBarrier, Gate, Provider);
  try
    Assert.IsNotNull(TObject(Processor));
  finally
    Processor.Free;
  end;
end;

end.

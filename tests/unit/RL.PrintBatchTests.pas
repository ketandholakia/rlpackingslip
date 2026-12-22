unit RL.PrintBatchTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.PrintRecovery,
  RL.MockPrinterBackend,
  RL.MockPrintQueue,
  RL.PrintTestFixtures;

type
  [TestFixture]
  TPrintBatchTests = class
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
    procedure SeedBatch(const Fixture: TBatchFixture; const UUID: string;
      out JobID: Int64; out AttemptIDs: TArray<Int64>);
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure ScenarioA17BoxesProduces17Submissions;
    [Test] procedure ScenarioBOverlappingBoxNumbersKeepDistinctLabels;
    [Test] procedure ScenarioCMultipleCopiesExpandCopyIdentity;
    [Test] procedure ScenarioDPrinterFailureAfterBox8PreservesState;
    [Test] procedure ScenarioEMixedRollQuantitiesPreserveImmutableProof;
    [Test] procedure ScenarioFDispatchSupersededDuringPendingBatch;
    [Test] procedure BatchMaxAttemptsBound;
    [Test] procedure BatchZeroLimitNoSubmissions;
    [Test] procedure BatchRepeatedProcessingAfterCompleteNoNewSubmissions;
    [Test] procedure BatchDuplicateEnqueueDoesNotDuplicateSubmissions;
  end;

implementation

procedure TPrintBatchTests.Setup;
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

procedure TPrintBatchTests.TearDown;
begin
  FProcessor.Free;
  FCoordinator.Free;
  FAgent := nil;
  FSupervisor := nil;
  FBackend := nil;
  FClock := nil;
end;

procedure TPrintBatchTests.SeedBatch(const Fixture: TBatchFixture;
  const UUID: string; out JobID: Int64; out AttemptIDs: TArray<Int64>);
var
  Request: TQueueEnqueueRequest;
  Receipt: TQueueEnqueueReceipt;
begin
  Request := MakeEnqueueRequest(UUID, 'fingerprint-' + UUID, Fixture, FMaterial);
  Receipt := FQueueImpl.Enqueue(Request);
  JobID := Receipt.JobID;
  AttemptIDs := Receipt.AttemptIDs;
end;

procedure TPrintBatchTests.ScenarioA17BoxesProduces17Submissions;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Batch: TPrintBatchResult;
  I: Integer;
  TotalQuantity: Int64;
begin
  Fixture := BatchA;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000501', JobID, AttemptIDs);
  Assert.AreEqual(17, Integer(Length(AttemptIDs)));
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 100);
  Assert.AreEqual(17, Batch.AttemptsProcessed);
  Assert.AreEqual(17, Batch.Submitted);
  Assert.AreEqual(0, Batch.FailedSafe);
  Assert.AreEqual(0, Batch.Unknown);
  Assert.AreEqual(17, FBackendImpl.SubmissionCount);
  Assert.AreEqual(17, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual('COMPLETE', FQueueImpl.JobState(JobID));
  Assert.AreEqual(0, FQueueImpl.AttemptCountByState(qasPrepared));
  TotalQuantity := FixtureTotalQuantity(Fixture);
  Assert.AreEqual(Int64(100500), TotalQuantity);
  Assert.AreEqual(Int64(6000), Fixture.Quantities[0]);
  Assert.AreEqual(Int64(4500), Fixture.Quantities[16]);
  for I := 0 to 16 do
    Assert.AreEqual(Fixture.Labels[I], FBackendImpl.SubmissionAt(I).LabelID);
end;

procedure TPrintBatchTests.ScenarioBOverlappingBoxNumbersKeepDistinctLabels;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Batch: TPrintBatchResult;
  I: Integer;
  LabelsSeen: string;
begin
  Fixture := BatchB;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000502', JobID, AttemptIDs);
  Assert.AreEqual(6, Integer(Length(AttemptIDs)));
  Assert.AreEqual(Fixture.BoxNumbers[0], Fixture.BoxNumbers[3]);
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 100);
  Assert.AreEqual(6, Batch.Submitted);
  Assert.AreEqual(6, FBackendImpl.SubmissionCount);
  LabelsSeen := ';';
  for I := 0 to 5 do
  begin
    Assert.IsTrue(FBackendImpl.SubmissionAt(I).LabelID > 0);
    Assert.AreEqual(1, FBackendImpl.SubmissionAt(I).CopyNumber);
    Assert.IsTrue(Pos(';' + IntToStr(FBackendImpl.SubmissionAt(I).LabelID) + ';',
      LabelsSeen) = 0);
    LabelsSeen := LabelsSeen + IntToStr(FBackendImpl.SubmissionAt(I).LabelID) + ';';
  end;
  Assert.AreEqual(Int64(9101), FBackendImpl.SubmissionAt(0).LabelID);
  Assert.AreEqual(Int64(9104), FBackendImpl.SubmissionAt(3).LabelID);
end;

procedure TPrintBatchTests.ScenarioCMultipleCopiesExpandCopyIdentity;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Batch: TPrintBatchResult;
  I: Integer;
  Copied: Integer;
begin
  Fixture := BatchC;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000503', JobID, AttemptIDs);
  Assert.AreEqual(5, Integer(Length(AttemptIDs)));
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 100);
  Assert.AreEqual(5, Batch.Submitted);
  Assert.AreEqual(5, FBackendImpl.ExternalAcceptanceCount);
  Copied := 0;
  for I := 0 to 4 do
    if FBackendImpl.SubmissionAt(I).LabelID = 9201 then Inc(Copied);
  Assert.AreEqual(2, Copied);
  Assert.AreEqual(1, FBackendImpl.SubmissionAt(0).CopyNumber);
  Assert.AreEqual(2, FBackendImpl.SubmissionAt(1).CopyNumber);
  Assert.AreEqual(1, FBackendImpl.SubmissionAt(2).CopyNumber);
  Assert.AreEqual(2, FBackendImpl.SubmissionAt(3).CopyNumber);
  Assert.AreEqual(1, FBackendImpl.SubmissionAt(4).CopyNumber);
  Assert.AreEqual(FMaterial.ProofSHA256, FBackendImpl.SubmissionAt(0).ProofSHA256);
end;

procedure TPrintBatchTests.ScenarioEMixedRollQuantitiesPreserveImmutableProof;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Batch: TPrintBatchResult;
  MaterialBefore: TQueuedPrintMaterial;
  I: Integer;
begin
  Fixture := BatchE;
  MaterialBefore := FMaterial;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000504', JobID, AttemptIDs);
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 100);
  Assert.AreEqual(3, Batch.Submitted);
  Assert.AreEqual(Int64(100500), Fixture.Quantities[0]);
  Assert.IsTrue(Pos('9 ROLL X 1500 + 1 ROLL X 1000 (PARTIAL)',
    Fixture.PackingTexts[0]) > 0);
  Assert.AreEqual(MaterialBefore.ProofSHA256, FMaterial.ProofSHA256);
  Assert.AreEqual(Integer(Length(MaterialBefore.ProofBytes)), Integer(Length(FMaterial.ProofBytes)));
  for I := 0 to 2 do
  begin
    Assert.AreEqual(MaterialBefore.ProofSHA256,
      FBackendImpl.SubmissionAt(I).ProofSHA256);
    Assert.AreEqual(Ord(pssAccepted),
      Ord(FBackendImpl.SubmissionAt(I).ResultReturned));
  end;
  Assert.AreEqual(Integer(Length(MaterialBefore.ProofBytes)),
    Integer(Length(FQueueImpl.AttemptMaterial(AttemptIDs[0]).ProofBytes)));
end;

procedure TPrintBatchTests.ScenarioDPrinterFailureAfterBox8PreservesState;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Behavior: TArray<TMockSubmissionBehavior>;
  I: Integer;
  ResultValue: TPrintAttemptResult;
begin
  Fixture := BatchA;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000505', JobID, AttemptIDs);
  SetLength(Behavior, 17);
  for I := 0 to 16 do
  begin
    Behavior[I] := msbAccept;
    if I = 8 then Behavior[I] := msbAcceptThenLoseAcknowledgement;
  end;
  FBackendImpl.SetBehaviorSequence(Behavior);
  for I := 0 to 7 do
  begin
    ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
    Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  end;
  Assert.AreEqual(8, FQueueImpl.AttemptCountByState(qasSubmitted));
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoUnknown), Ord(ResultValue.Outcome));
  Assert.AreEqual(Ord(qasUnknown), Ord(FQueueImpl.AttemptState(AttemptIDs[8])));
  Assert.IsTrue(FQueueImpl.IsHeld);
  Assert.AreEqual(8, FQueueImpl.AttemptCountByState(qasSubmitted));
  Assert.AreEqual(1, FQueueImpl.AttemptCountByState(qasUnknown));
  Assert.AreEqual(8, FQueueImpl.AttemptCountByState(qasPrepared));
  Assert.AreEqual(9, FBackendImpl.ExternalAcceptanceCount);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoClaimRejected), Ord(ResultValue.Outcome));
  Assert.AreEqual(8, FQueueImpl.AttemptCountByState(qasPrepared));
end;

procedure TPrintBatchTests.ScenarioFDispatchSupersededDuringPendingBatch;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  I: Integer;
  ResultValue: TPrintAttemptResult;
begin
  Fixture := BatchA;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000506', JobID, AttemptIDs);
  for I := 0 to 1 do
  begin
    ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
    Assert.AreEqual(Ord(paoSubmitted), Ord(ResultValue.Outcome));
  end;
  Assert.AreEqual(2, FBackendImpl.ExternalAcceptanceCount);
  FQueueImpl.MarkDispatchSuperseded(900);
  ResultValue := FProcessor.ProcessNext(7, '10000000-0000-4000-8000-000000000001');
  Assert.AreEqual(Ord(paoClaimRejected), Ord(ResultValue.Outcome));
  Assert.AreEqual(2, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(2, FQueueImpl.AttemptCountByState(qasSubmitted));
  Assert.AreEqual(15, FQueueImpl.AttemptCountByState(qasPrepared));
end;

procedure TPrintBatchTests.BatchMaxAttemptsBound;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Batch: TPrintBatchResult;
begin
  Fixture := BatchA;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000507', JobID, AttemptIDs);
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 5);
  Assert.AreEqual(5, Batch.AttemptsProcessed);
  Assert.AreEqual(5, Batch.Submitted);
  Assert.AreEqual(5, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(12, FQueueImpl.AttemptCountByState(qasPrepared));
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 100);
  Assert.AreEqual(12, Batch.AttemptsProcessed);
  Assert.AreEqual(12, Batch.Submitted);
  Assert.AreEqual(17, FBackendImpl.ExternalAcceptanceCount);
end;

procedure TPrintBatchTests.BatchZeroLimitNoSubmissions;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Batch: TPrintBatchResult;
begin
  Fixture := BatchA;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000508', JobID, AttemptIDs);
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 0);
  Assert.AreEqual(0, Batch.AttemptsProcessed);
  Assert.AreEqual(0, FBackendImpl.InvocationCount);
  Assert.AreEqual(17, FQueueImpl.AttemptCountByState(qasPrepared));
end;

procedure TPrintBatchTests.BatchRepeatedProcessingAfterCompleteNoNewSubmissions;
var
  Fixture: TBatchFixture;
  JobID: Int64;
  AttemptIDs: TArray<Int64>;
  Batch: TPrintBatchResult;
begin
  Fixture := BatchB;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000509', JobID, AttemptIDs);
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 100);
  Assert.AreEqual(6, Batch.Submitted);
  Batch := FProcessor.ProcessBatch(7, '10000000-0000-4000-8000-000000000001', 100);
  Assert.AreEqual(0, Batch.AttemptsProcessed);
  Assert.AreEqual(6, FBackendImpl.ExternalAcceptanceCount);
  Assert.AreEqual(6, FBackendImpl.InvocationCount);
end;

procedure TPrintBatchTests.BatchDuplicateEnqueueDoesNotDuplicateSubmissions;
var
  Fixture: TBatchFixture;
  JobID, ReplayJobID: Int64;
  AttemptIDs, ReplayAttempts: TArray<Int64>;
begin
  Fixture := BatchB;
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000510', JobID, AttemptIDs);
  SeedBatch(Fixture, '10000000-0000-4000-8000-000000000510', ReplayJobID, ReplayAttempts);
  Assert.AreEqual(JobID, ReplayJobID);
  Assert.AreEqual(Integer(Length(AttemptIDs)), Integer(Length(ReplayAttempts)));
  Assert.AreEqual(6, FQueueImpl.JobAttemptCount(JobID));
  Assert.AreEqual(6, Integer(Length(FQueueImpl.AttemptIDs)));
end;

end.

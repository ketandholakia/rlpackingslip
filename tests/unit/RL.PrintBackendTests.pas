unit RL.PrintBackendTests;

interface

uses
  System.SysUtils,
  System.Classes,
  DUnitX.TestFramework,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.PrintRecovery,
  RL.SlipGeometry,
  RL.FixedSlipModel,
  RL.MockPrinterBackend,
  RL.PrintTestFixtures;

type
  [TestFixture]
  TPrintBackendTests = class
  private
    FClock: TMockPrinterClock;
    FInjector: TMockFailureInjector;
    FBarrier: TMockSynchronizationBarrier;
    FBackend: TMockPrinterBackend;
    FMaterial: TQueuedPrintMaterial;
    FGeometry: TSlipGeometry;
    FProof: TBytes;
    FRequest: TPrintSubmissionRequest;
    procedure BuildRequest(Index: Integer);
    procedure ExpectUnavailable(Availability: TPrinterAvailability);
    function SubmitOnce: TPrintSubmissionReceipt;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure AvailableCapabilitySnapshot;
    [Test] procedure OfflineRejectedBeforeAcceptance;
    [Test] procedure QueuePausedRejectedBeforeAcceptance;
    [Test] procedure PaperExhaustedRejectedBeforeAcceptance;
    [Test] procedure RibbonExhaustedRejectedBeforeAcceptance;
    [Test] procedure HeadOpenRejectedBeforeAcceptance;
    [Test] procedure PrinterBusyRejectedBeforeAcceptance;
    [Test] procedure InvalidMediaRejectedBeforeAcceptance;
    [Test] procedure InvalidProfileRejectedBeforeAcceptance;
    [Test] procedure UnsupportedResolutionRejectedBeforeAcceptance;
    [Test] procedure DisconnectedRejectedBeforeAcceptance;
    [Test] procedure SpoolerUnavailableRejectedBeforeAcceptance;
    [Test] procedure ProfileDriftRejectedBeforeAcceptance;
    [Test] procedure InvalidBitmapRejected;
    [Test] procedure ProofChecksumMismatchRejected;
    [Test] procedure SuccessfulSubmissionRecordsIdentity;
    [Test] procedure DeterministicSequenceAndClock;
    [Test] procedure RejectedBehaviorSafeFailure;
    [Test] procedure PartialTimeoutUnknownClassification;
    [Test] procedure LostAcknowledgementRecordsExternalAcceptance;
    [Test] procedure AcceptThenDisconnectIsUncertain;
    [Test] procedure SpoolerRestartObservationInconclusive;
    [Test] procedure DisconnectAndReconnect;
    [Test] procedure ObservationNeverReportsPhysical;
    [Test] procedure CancellationBestEffortDoesNotRewriteAcceptance;
    [Test] procedure BarrierAndInjectorCheckpointsRecorded;
    [Test] procedure BarrierBlocksUntilExplicitRelease;
  end;

implementation

procedure TPrintBackendTests.Setup;
begin
  FClock := TMockPrinterClock.Create(EncodeDate(2026, 12, 21) + 0.5);
  FInjector := TMockFailureInjector.Create;
  FBarrier := TMockSynchronizationBarrier.Create(True);
  FGeometry := MakeGeometry;
  FProof := MakeProof(FGeometry);
  FMaterial := MakeMaterial(FGeometry, FProof);
  FBackend := TMockPrinterBackend.Create(FClock, FInjector, FBarrier);
  BuildRequest(1);
end;

procedure TPrintBackendTests.TearDown;
begin
  // The backend holds the interface references; releasing it frees the
  // reference-counted clock, injector and barrier exactly once.
  FBackend.Free;
end;

procedure TPrintBackendTests.BuildRequest(Index: Integer);
begin
  FRequest := Default(TPrintSubmissionRequest);
  FRequest.LogicalJobID := 1000;
  FRequest.AttemptID := 5000 + Index;
  FRequest.DispatchID := 900;
  FRequest.LabelID := 9000 + Index;
  FRequest.CopyNumber := 1;
  FRequest.CorrelationTag := 'RL-TEST-' + IntToStr(Index);
  FRequest.ProofSHA256 := FMaterial.ProofSHA256;
  FRequest.ProofBytes := Copy(FProof);
  FRequest.Geometry := FGeometry;
  FRequest.ProfileID := FMaterial.ProfileID;
  FRequest.ProfileRevision := FMaterial.ProfileRevision;
  FRequest.Backend := FMaterial.Backend;
  FRequest.QueueName := FMaterial.QueueName;
  FRequest.Media := FMaterial.Media;
  FRequest.ThermalMode := FMaterial.ThermalMode;
end;

function TPrintBackendTests.SubmitOnce: TPrintSubmissionReceipt;
begin
  Result := FBackend.Submit(FRequest);
end;

procedure TPrintBackendTests.ExpectUnavailable(Availability: TPrinterAvailability);
var
  Receipt: TPrintSubmissionReceipt;
begin
  FBackend.Availability := Availability;
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(Receipt.CallOccurred);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsFalse(SubmissionMayHaveExternalOutput(Receipt));
  Assert.AreEqual(0, FBackend.ExternalAcceptanceCount);
  Assert.AreEqual(1, FBackend.RejectedBeforeAcceptanceCount);
end;

procedure TPrintBackendTests.AvailableCapabilitySnapshot;
var
  Snapshot: TPrinterCapabilitySnapshot;
begin
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsTrue(Snapshot.Available);
  Assert.AreEqual(Ord(paAvailable), Ord(Snapshot.Availability));
  Assert.AreEqual(Int64(1), Snapshot.ProfileID);
  Assert.AreEqual(1, Snapshot.ProfileRevision);
  Assert.AreEqual('WINDOWS', Snapshot.Backend);
  Assert.AreEqual('MOCK', Snapshot.QueueName);
  Assert.AreEqual('GAP', Snapshot.Media);
  Assert.IsTrue(Abs(Snapshot.DotsPerMmX - 12.0) < 0.0001);
  Assert.AreEqual(150000, Snapshot.WidthUm);
  Assert.AreEqual(FClock.NowUtc, Snapshot.CapturedUtc);
  Assert.IsTrue(CapabilityMatchesRequest(Snapshot, FRequest));
end;

procedure TPrintBackendTests.OfflineRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paOffline);
end;

procedure TPrintBackendTests.QueuePausedRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paQueuePaused);
end;

procedure TPrintBackendTests.PaperExhaustedRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paPaperExhausted);
end;

procedure TPrintBackendTests.RibbonExhaustedRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paRibbonExhausted);
end;

procedure TPrintBackendTests.HeadOpenRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paHeadOpen);
end;

procedure TPrintBackendTests.PrinterBusyRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paBusy);
end;

procedure TPrintBackendTests.InvalidMediaRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paInvalidMedia);
end;

procedure TPrintBackendTests.InvalidProfileRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paInvalidProfile);
end;

procedure TPrintBackendTests.UnsupportedResolutionRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paUnsupportedResolution);
end;

procedure TPrintBackendTests.DisconnectedRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paDisconnected);
end;

procedure TPrintBackendTests.SpoolerUnavailableRejectedBeforeAcceptance;
begin
  ExpectUnavailable(paSpoolerUnavailable);
end;

procedure TPrintBackendTests.ProfileDriftRejectedBeforeAcceptance;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FBackend.ProfileRevision := 2;
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(Pos('PROFILE_ID_OR_REVISION', Receipt.Detail) > 0);
  Assert.AreEqual(0, FBackend.ExternalAcceptanceCount);
end;

procedure TPrintBackendTests.InvalidBitmapRejected;
begin
  FRequest.ProofBytes[0] := $00;
  FRequest.ProofSHA256 := SHA256Bytes(FRequest.ProofBytes);
  Assert.WillRaise(procedure begin FBackend.Submit(FRequest); end, EPrintBackendError);
  Assert.AreEqual(0, FBackend.InvocationCount);
  Assert.AreEqual(0, FBackend.ExternalAcceptanceCount);
end;

procedure TPrintBackendTests.ProofChecksumMismatchRejected;
begin
  FRequest.ProofSHA256 := StringOfChar('0', 64);
  Assert.WillRaise(procedure begin FBackend.Submit(FRequest); end, EPrintBackendError);
  Assert.AreEqual(0, FBackend.InvocationCount);
  Assert.AreEqual(0, FBackend.ExternalAcceptanceCount);
end;

procedure TPrintBackendTests.SuccessfulSubmissionRecordsIdentity;
var
  Receipt: TPrintSubmissionReceipt;
  RecordValue: TMockSubmissionRecord;
begin
  Receipt := SubmitOnce;
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.IsTrue(Receipt.AcceptedExternally);
  Assert.IsTrue(Receipt.CallOccurred);
  Assert.IsTrue(Receipt.ExternalJobID > 0);
  Assert.AreEqual(Int64(Length(FProof)), Receipt.BytesAccepted);
  Assert.AreEqual('RL-TEST-1', Receipt.CorrelationTag);
  Assert.AreEqual(1, FBackend.SubmissionCount);
  RecordValue := FBackend.SubmissionAt(0);
  Assert.AreEqual(Int64(1000), RecordValue.LogicalJobID);
  Assert.AreEqual(Int64(5001), RecordValue.AttemptID);
  Assert.AreEqual(Int64(900), RecordValue.DispatchID);
  Assert.AreEqual(Int64(9001), RecordValue.LabelID);
  Assert.AreEqual(1, RecordValue.CopyNumber);
  Assert.AreEqual('RL-TEST-1', RecordValue.CorrelationTag);
  Assert.AreEqual(FMaterial.ProofSHA256, RecordValue.ProofSHA256);
  Assert.AreEqual(Int64(1), RecordValue.ProfileID);
  Assert.AreEqual(1, RecordValue.ProfileRevision);
  Assert.AreEqual(1, RecordValue.SubmissionSequence);
  Assert.IsTrue(RecordValue.AcceptedExternally);
  Assert.AreEqual(Ord(pssAccepted), Ord(RecordValue.ResultReturned));
  Assert.AreEqual(Receipt.ExternalJobID, RecordValue.ExternalJobID);
end;

procedure TPrintBackendTests.DeterministicSequenceAndClock;
var
  First, Second: TPrintSubmissionReceipt;
begin
  First := SubmitOnce;
  FClock.AdvanceSeconds(5);
  BuildRequest(2);
  Second := SubmitOnce;
  Assert.AreEqual(Int64(900001), First.ExternalJobID);
  Assert.AreEqual(Int64(900002), Second.ExternalJobID);
  Assert.AreEqual(1, FBackend.SubmissionAt(0).SubmissionSequence);
  Assert.AreEqual(2, FBackend.SubmissionAt(1).SubmissionSequence);
  Assert.IsTrue(Abs((Second.SubmittedUtc - First.SubmittedUtc) - (5.0 / 86400.0)) < 0.000001);
end;

procedure TPrintBackendTests.RejectedBehaviorSafeFailure;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FBackend.Behavior := msbRejectBeforeAcceptance;
  Receipt := SubmitOnce;
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsFalse(SubmissionMayHaveExternalOutput(Receipt));
  Assert.AreEqual(1, FBackend.RejectedBeforeAcceptanceCount);
  Assert.AreEqual(0, FBackend.ExternalAcceptanceCount);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance),
    Ord(FBackend.SubmissionAt(0).ResultReturned));
end;

procedure TPrintBackendTests.PartialTimeoutUnknownClassification;
var
  Receipt: TPrintSubmissionReceipt;
  I: Integer;
begin
  for I := 0 to 2 do
  begin
    case I of
      0: FBackend.Behavior := msbPartialSubmission;
      1: FBackend.Behavior := msbTimeout;
    else
      FBackend.Behavior := msbUnknown;
    end;
    BuildRequest(10 + I);
    Receipt := SubmitOnce;
    Assert.IsFalse(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
    Assert.IsFalse(Receipt.AcceptedExternally);
  end;
  Assert.AreEqual(0, FBackend.ExternalAcceptanceCount);
  Assert.AreEqual(3, FBackend.SubmissionCount);
end;

procedure TPrintBackendTests.LostAcknowledgementRecordsExternalAcceptance;
var
  Receipt: TPrintSubmissionReceipt;
  RecordValue: TMockSubmissionRecord;
begin
  FBackend.Behavior := msbAcceptThenLoseAcknowledgement;
  Receipt := SubmitOnce;
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.AreEqual(Int64(0), Receipt.ExternalJobID);
  Assert.IsTrue(Receipt.CallOccurred);
  Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
  Assert.IsFalse(SubmissionIsSafeFailure(Receipt));
  Assert.AreEqual(1, FBackend.ExternalAcceptanceCount);
  RecordValue := FBackend.SubmissionAt(0);
  Assert.IsTrue(RecordValue.AcceptedExternally);
  Assert.AreEqual(Ord(pssUnknown), Ord(RecordValue.ResultReturned));
  Assert.IsTrue(RecordValue.ExternalJobID > 0);
end;

procedure TPrintBackendTests.AcceptThenDisconnectIsUncertain;
var
  Receipt: TPrintSubmissionReceipt;
  Second: TPrintSubmissionReceipt;
begin
  FBackend.Behavior := msbAcceptThenDisconnect;
  Receipt := SubmitOnce;
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.AreEqual(Ord(paDisconnected), Ord(FBackend.Availability));
  Assert.AreEqual(1, FBackend.ExternalAcceptanceCount);
  Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
  FBackend.Behavior := msbAccept;
  BuildRequest(2);
  Second := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Second.State));
  Assert.AreEqual(1, FBackend.ExternalAcceptanceCount);
end;

procedure TPrintBackendTests.SpoolerRestartObservationInconclusive;
var
  Receipt: TPrintSubmissionReceipt;
  Before, After: TPrinterObservation;
begin
  Receipt := SubmitOnce;
  Before := FBackend.Observe(Receipt.CorrelationTag, Receipt.ExternalJobID);
  Assert.AreEqual(Ord(pokPresent), Ord(Before.Kind));
  FBackend.SimulateSpoolerRestart;
  After := FBackend.Observe(Receipt.CorrelationTag, Receipt.ExternalJobID);
  Assert.AreEqual(Ord(pokUnknown), Ord(After.Kind));
  Assert.AreEqual(1, FBackend.SpoolerRestartCount);
  Assert.AreEqual(1, FBackend.ExternalAcceptanceCount);
  Assert.AreNotEqual(Ord(pokAbsent), Ord(After.Kind));
end;

procedure TPrintBackendTests.DisconnectAndReconnect;
var
  Receipt: TPrintSubmissionReceipt;
  Rejected: TPrintSubmissionReceipt;
begin
  FBackend.SimulatePrinterDisconnect;
  Assert.AreEqual(Ord(paDisconnected), Ord(FBackend.Availability));
  Rejected := SubmitOnce;
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Rejected.State));
  Assert.AreEqual(0, FBackend.ExternalAcceptanceCount);
  FBackend.ReconnectPrinter;
  BuildRequest(2);
  Receipt := SubmitOnce;
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.AreEqual(1, FBackend.ExternalAcceptanceCount);
end;

procedure TPrintBackendTests.ObservationNeverReportsPhysical;
var
  Receipt: TPrintSubmissionReceipt;
  Observed, Missing: TPrinterObservation;
begin
  Receipt := SubmitOnce;
  Observed := FBackend.Observe(Receipt.CorrelationTag, Receipt.ExternalJobID);
  Assert.IsTrue(Observed.Kind in [pokPresent, pokCompletedSpool]);
  Assert.IsTrue(Pos('physical output is separate', Observed.Detail) > 0);
  Missing := FBackend.Observe('RL-NOT-FOUND', 0);
  Assert.AreEqual(Ord(pokAbsent), Ord(Missing.Kind));
  Assert.IsTrue(Pos('inconclusive', Missing.Detail) > 0);
  Assert.AreEqual(1, FBackend.ExternalAcceptanceCount);
end;

procedure TPrintBackendTests.CancellationBestEffortDoesNotRewriteAcceptance;
var
  Receipt: TPrintSubmissionReceipt;
  Request: TPrintCancellationRequest;
  CancelResult: TPrintCancellationResult;
  RecordValue: TMockSubmissionRecord;
begin
  Receipt := SubmitOnce;
  FBackend.SpoolCancellationAccepted := True;
  Request := Default(TPrintCancellationRequest);
  Request.ExternalJobID := Receipt.ExternalJobID;
  Request.CorrelationTag := Receipt.CorrelationTag;
  Request.QueueName := Receipt.QueueName;
  CancelResult := FBackend.Cancel(Request);
  Assert.IsTrue(CancelResult.Requested);
  Assert.IsTrue(CancelResult.Accepted);
  Assert.AreEqual(1, FBackend.CancellationRequestCount);
  Assert.AreEqual(1, FBackend.ExternalAcceptanceCount);
  RecordValue := FBackend.SubmissionAt(0);
  Assert.IsTrue(RecordValue.AcceptedExternally);
  Assert.AreEqual(Ord(pssAccepted), Ord(RecordValue.ResultReturned));
end;

procedure TPrintBackendTests.BarrierAndInjectorCheckpointsRecorded;
var
  Receipt: TPrintSubmissionReceipt;
begin
  Receipt := SubmitOnce;
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.AreEqual(1, FBarrier.ArrivalCount('during_simulated_transmission'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('after_simulated_external_acceptance'));
  Assert.AreEqual(1, FBarrier.ArrivalCount('before_receipt_delivery'));
  Assert.AreEqual(1, FInjector.Count(fpDuringSimulatedTransmission));
  Assert.AreEqual(1, FInjector.Count(fpAfterSimulatedExternalAcceptance));
  Assert.AreEqual(1, FInjector.Count(fpBeforeReceiptDelivery));
  Assert.IsTrue(Pos('during_simulated_transmission',
    FBarrier.LogText) > 0);
end;

procedure TPrintBackendTests.BarrierBlocksUntilExplicitRelease;
var
  Gate: TMockSynchronizationBarrier;
  Worker: TThread;
  Finished: Boolean;
begin
  Gate := TMockSynchronizationBarrier.Create(False);
  Worker := nil;
  Finished := False;
  try
    Worker := TThread.CreateAnonymousThread(
      procedure
      begin
        Gate.Wait('gate-point');
        Finished := True;
      end);
    Worker.FreeOnTerminate := False;
    Worker.Start;
    Assert.IsTrue(Gate.WaitUntilArrived('gate-point', 2000));
    Assert.IsFalse(Finished);
    Gate.Release('gate-point');
    Worker.WaitFor;
    Assert.IsTrue(Finished);
    Assert.AreEqual(1, Gate.ArrivalCount('gate-point'));
  finally
    if Worker <> nil then Worker.Free;
    Gate.Free;
  end;
end;

end.

unit RL.WindowsPrintBackendTests;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrinterProfile,
  RL.PrinterPlatform,
  RL.MockPrinterBackend,
  RL.FakeWindowsPrintApi,
  RL.WindowsPrintBackend,
  RL.PhysicalTestPrintBackend,
  RL.WindowsPrinterTestFixtures;

type
  [TestFixture]
  TWindowsPrintBackendTests = class
  private
    FProfile: TPrinterProfile;
    FGeometry: TSlipGeometry;
    FProof: TBytes;
    FRequest: TPrintSubmissionRequest;
    FFake: TFakeWindowsPrintApi;
    FClock: IPrinterClock;
    FClockImpl: TMockPrinterClock;
    FBackend: IPrinterBackend;
    procedure AllApiCountsZero;
    function NetworkBackendWithPort(const QueuePortName, IPAddress,
      HostName: string; PortNumber: Integer;
      Protocol: TPrinterPortProtocol): IPrinterBackend;
    function BoundedBackend(const Runner: IDiscoveryRunner; PreOpenMs,
      RecheckMs: Integer): IPrinterBackend;
    function NetworkBoundedBackend(const Runner: IDiscoveryRunner; PreOpenMs,
      RecheckMs: Integer): IPrinterBackend;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure UnqualifiedProductionGateMakesNoApiCalls;
    [Test] procedure NilApiReportsBackendUnavailable;
    [Test] procedure CapabilitiesAvailableMatchesProfile;
    [Test] procedure CapabilitiesSpoolerUnavailable;
    [Test] procedure CapabilitiesEnumerationFailure;
    [Test] procedure CapabilitiesQueueNotFound;
    [Test] procedure CapabilitiesQueuePausedMapped;
    [Test] procedure CapabilitiesResolutionMismatchUnsupported;
    [Test] procedure CapabilitiesDevModeFailure;
    [Test] procedure CapabilitiesDevModeScalingMismatch;
    [Test] procedure ChecksumMismatchRejectedBeforeApi;
    [Test] procedure InvalidBitmapRejectedBeforeApi;
    [Test] procedure PreflightProfileMismatchRejectedSafe;
    [Test] procedure InkOutsidePrintableRejectedBeforeOpenJob;
    [Test] procedure SuccessfulSubmitUsesOneIsolatedJob;
    [Test] procedure TurnedLabelSubmitsOnPortraitPage;
    [Test] procedure JobPageReplacesDriverDefaultPage;
    [Test] procedure SwappedJobPageSendsNothing;
    [Test] procedure PageOneDotLargerDrawsOnlyTheProof;
    [Test] procedure PageSizeBeyondRoundingSendsNothing;
    [Test] procedure SuccessfulSubmitWithMarginsDrawsClippedSource;
    [Test] procedure SequentialSubmissionsUseDistinctSessions;
    [Test] procedure StartDocFailureIsUnknown;
    [Test] procedure StartPageFailureRetainsJobID;
    [Test] procedure DrawFailureIsUnknownWithoutEndPage;
    [Test] procedure EndPageFailureIsUnknownWithoutEndDoc;
    [Test] procedure EndDocFailureIsUnknown;
    [Test] procedure SessionExceptionAfterBoundaryIsUnknownAndCleaned;
    [Test] procedure OpenJobExceptionIsSafeFailureAndReleased;
    [Test] procedure ZeroJobIDAfterBoundaryIsUnknown;
    [Test] procedure ObserveAfterSubmitIsReadOnlyPresent;
    [Test] procedure ObservePrintedSpoolFlagIsNotPhysical;
    [Test] procedure ObserveQueryFailureIsError;
    [Test] procedure ObserveQueryExceptionIsError;
    [Test] procedure ObserveInvalidIdentitySkipsApi;
    [Test] procedure CancelTargetMismatchDoesNotCallCancelJob;
    [Test] procedure CancelVerifiedJobRequestsBestEffortCancellation;
    [Test] procedure CancelPrintedJobRejectedWithoutApiCall;
    [Test] procedure CancelApiExceptionIsBestEffortNotAccepted;
    [Test] procedure CancelNativeFailureNotAccepted;
    [Test] procedure NetworkSubmitAcceptedWhenPortMatches;
    [Test] procedure NetworkSubmitAcceptedWhenHostNameHoldsApprovedAddress;
    [Test] procedure NetworkSubmitRefusedWhenHostNameHoldsDifferentAddress;
    [Test] procedure NetworkSubmitRefusedWhenPortAddressDiffers;
    [Test] procedure NetworkSubmitRefusedWhenMisleadingPortName;
    [Test] procedure NetworkSubmitRefusedWhenPortMissingOrUnreadable;
    [Test] procedure NetworkSubmitRefusedWhenPooledPort;
    [Test] procedure NetworkSubmitRefusedWhenProtocolOrPortDiffer;
    [Test] procedure NetworkSubmitRefusedForSharedOrForeignQueue;
    [Test] procedure NetworkSubmitRefusedWithoutApprovedAddress;
    [Test] procedure NetworkAddressChangeBetweenSubmissionsSendsNothing;
    [Test] procedure NetworkPortChangeInsideSubmitRefusedBeforeStartDocument;
    [Test] procedure NetworkPooledPortChangeInsideSubmitRefusedBeforeStartDocument;
    [Test] procedure NetworkProtocolChangeInsideSubmitRefusedBeforeStartDocument;
    [Test] procedure NetworkPortNumberChangeInsideSubmitRefusedBeforeStartDocument;
    [Test] procedure NetworkSecondPortReadUnreadableRefusedBeforeStartDocument;
    [Test] procedure NetworkSecondPortReadExceptionRefusedBeforeStartDocument;
    [Test] procedure BlockedCapabilityDiscoveryHoldsOpenJobUntilReleased;
    [Test] procedure BlockedFinalPortCheckHoldsOpenJobUntilReleased;
    [Test] procedure BlockedStartDocumentFailureIsUnknownAndAbortedOnce;
    [Test] procedure BudgetWithoutRunnerFailsClosed;
    [Test] procedure ZeroBudgetWithRunnerStaysInline;
    [Test] procedure BoundedDiscoveryRunsOnRunnerAndAccepts;
    [Test] procedure BoundedDiscoveryExpiryIsSafeFailure;
    [Test] procedure SharedAttemptDeadlineExpiresOnSecondPass;
    [Test] procedure RecheckExpiryIsSafeFailureBeforeStartDocument;
    [Test] procedure RecheckWithinBudgetAcceptsBeforeStartDocument;
    [Test] procedure RealRunnerCompletesInlineForZeroBudget;
    [Test] procedure RealRunnerAbandonedOperationStillSettles;
    [Test] procedure DeferredOperationKeepsBackendAliveAfterCallerRelease;
  end;

implementation

type
  // Discovery runner doubles for the bounded budget tests. The deferred
  // runner captures the operation and runs it only when the test releases it;
  // the once-only runner executes the first operation and abandons the rest.
  TDeferredDiscoveryRunner = class(TInterfacedObject, IDiscoveryRunner)
  private
    FDeferred: TProc;
  public
    RunCount: Integer;
    procedure Run(const Operation: TProc; BudgetMs: Integer;
      out Completed: Boolean);
    procedure RunDeferred;
  end;

  TOnceDiscoveryRunner = class(TInterfacedObject, IDiscoveryRunner)
  public
    RunCount: Integer;
    procedure Run(const Operation: TProc; BudgetMs: Integer;
      out Completed: Boolean);
  end;

  TSilentDiscoveryRunner = class(TInterfacedObject, IDiscoveryRunner)
  public
    RunCount: Integer;
    procedure Run(const Operation: TProc; BudgetMs: Integer;
      out Completed: Boolean);
  end;

procedure TDeferredDiscoveryRunner.Run(const Operation: TProc;
  BudgetMs: Integer; out Completed: Boolean);
begin
  Inc(RunCount);
  FDeferred := Operation;
  Completed := False;
end;

procedure TDeferredDiscoveryRunner.RunDeferred;
var
  Operation: TProc;
begin
  Operation := FDeferred;
  FDeferred := nil;
  if Assigned(Operation) then Operation;
end;

procedure TOnceDiscoveryRunner.Run(const Operation: TProc;
  BudgetMs: Integer; out Completed: Boolean);
begin
  Inc(RunCount);
  if RunCount = 1 then
  begin
    Operation;
    Completed := True;
  end
  else
    Completed := False;
end;

procedure TSilentDiscoveryRunner.Run(const Operation: TProc;
  BudgetMs: Integer; out Completed: Boolean);
begin
  Inc(RunCount);
  Completed := False;
end;

procedure TWindowsPrintBackendTests.Setup;
begin
  FProfile := MakeNominalProfile;
  FGeometry := MakeNominalGeometry(FProfile);
  FProof := MakeProofWithInk(FGeometry, 100, 200, 300, 400);
  FFake := TFakeWindowsPrintApi.Create(FProfile);
  FClockImpl := TMockPrinterClock.Create(EncodeDate(2026, 12, 22) + 0.5);
  FClock := FClockImpl;
  FBackend := TWindowsPrintBackend.Create(FProfile, FFake, FClock,
    MakeBackendOptions(FProfile));
  FRequest := MakeSubmissionRequest(FProfile, FGeometry, FProof);
end;

procedure TWindowsPrintBackendTests.TearDown;
begin
  FBackend := nil;
  FClock := nil;
  FClockImpl := nil;
end;

function TWindowsPrintBackendTests.BoundedBackend(const Runner: IDiscoveryRunner;
  PreOpenMs, RecheckMs: Integer): IPrinterBackend;
var
  Options: TWindowsPrintBackendOptions;
begin
  Options := MakeBackendOptions(FProfile);
  Options.PreOpenJobBudgetMs := PreOpenMs;
  Options.RecheckBudgetMs := RecheckMs;
  Options.Runner := Runner;
  Result := TWindowsPrintBackend.Create(FProfile, FFake, FClock, Options);
end;

function TWindowsPrintBackendTests.NetworkBoundedBackend(
  const Runner: IDiscoveryRunner; PreOpenMs, RecheckMs: Integer): IPrinterBackend;
var
  Queue: TPrinterQueueInfo;
  Options: TWindowsPrintBackendOptions;
begin
  Queue := MakeNetworkQueue(FProfile, 'IP_' + TestNetworkAddress);
  FFake.SetQueue(Queue);
  FFake.CapabilitiesValue := MakeNetworkCapsFor(FProfile, Queue);
  FFake.SetStandardTcpIpPort(TestNetworkAddress, '',
    ApprovedNetworkPortNumber, pppRaw);
  Options := MakeNetworkBackendOptions(FProfile, TestNetworkAddress);
  Options.PreOpenJobBudgetMs := PreOpenMs;
  Options.RecheckBudgetMs := RecheckMs;
  Options.Runner := Runner;
  Result := TWindowsPrintBackend.Create(FProfile, FFake, FClock, Options);
end;

procedure TWindowsPrintBackendTests.AllApiCountsZero;
begin
  Assert.AreEqual(0, FFake.BackendAvailableCalls);
  Assert.AreEqual(0, FFake.EnumerateQueuesCalls);
  Assert.AreEqual(0, FFake.QueueStatusCalls);
  Assert.AreEqual(0, FFake.CapabilitiesCalls);
  Assert.AreEqual(0, FFake.BuildDevModeCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.QueryJobsCalls);
  Assert.AreEqual(0, FFake.CancelJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
  Assert.AreEqual(0, FFake.StartPageCalls);
  Assert.AreEqual(0, FFake.DrawCalls);
  Assert.AreEqual(0, FFake.EndPageCalls);
  Assert.AreEqual(0, FFake.EndDocCalls);
  Assert.AreEqual(0, FFake.AbortCalls);
end;

procedure TWindowsPrintBackendTests.UnqualifiedProductionGateMakesNoApiCalls;
var
  Options: TWindowsPrintBackendOptions;
  Backend: IPrinterBackend;
  Snapshot: TPrinterCapabilitySnapshot;
  Receipt: TPrintSubmissionReceipt;
  Observed: TPrinterObservation;
  Cancelled: TPrintCancellationResult;
  CancelRequest: TPrintCancellationRequest;
begin
  Options := MakeBackendOptions(FProfile);
  Options.HardwareApisEnabled := False;
  Backend := TWindowsPrintBackend.Create(FProfile, FFake, FClock, Options);
  Snapshot := Backend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.AreEqual(Ord(paInvalidProfile), Ord(Snapshot.Availability));
  Assert.IsTrue(Pos('QUALIFICATION_REQUIRED', Snapshot.Detail) > 0);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('QUALIFICATION_REQUIRED', Receipt.Detail) > 0);
  Observed := Backend.Observe(FRequest.CorrelationTag, 1);
  Assert.AreEqual(Ord(pokUnknown), Ord(Observed.Kind));
  Assert.IsTrue(Pos('QUALIFICATION_REQUIRED', Observed.Detail) > 0);
  CancelRequest := Default(TPrintCancellationRequest);
  CancelRequest.ExternalJobID := 1;
  CancelRequest.CorrelationTag := FRequest.CorrelationTag;
  CancelRequest.QueueName := FProfile.QueueName;
  Cancelled := Backend.Cancel(CancelRequest);
  Assert.IsFalse(Cancelled.Requested);
  Assert.IsFalse(Cancelled.Accepted);
  Assert.IsTrue(Pos('QUALIFICATION_REQUIRED', Cancelled.Detail) > 0);
  AllApiCountsZero;
  Backend := nil;
end;

procedure TWindowsPrintBackendTests.NilApiReportsBackendUnavailable;
var
  Options: TWindowsPrintBackendOptions;
  Backend: IPrinterBackend;
  Snapshot: TPrinterCapabilitySnapshot;
  Receipt: TPrintSubmissionReceipt;
  Observed: TPrinterObservation;
  Cancelled: TPrintCancellationResult;
  CancelRequest: TPrintCancellationRequest;
begin
  Options := MakeBackendOptions(FProfile);
  Backend := TWindowsPrintBackend.Create(FProfile, nil, FClock, Options);
  Snapshot := Backend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.IsTrue(Pos('BACKEND_UNAVAILABLE', Snapshot.Detail) > 0);
  Receipt := Backend.Submit(FRequest);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('BACKEND_UNAVAILABLE', Receipt.Detail) > 0);
  Observed := Backend.Observe(FRequest.CorrelationTag, 1);
  Assert.AreEqual(Ord(pokUnknown), Ord(Observed.Kind));
  Assert.IsTrue(Pos('BACKEND_UNAVAILABLE', Observed.Detail) > 0);
  CancelRequest := Default(TPrintCancellationRequest);
  CancelRequest.ExternalJobID := 1;
  CancelRequest.CorrelationTag := FRequest.CorrelationTag;
  CancelRequest.QueueName := FProfile.QueueName;
  Cancelled := Backend.Cancel(CancelRequest);
  Assert.IsFalse(Cancelled.Requested);
  Assert.IsTrue(Pos('BACKEND_UNAVAILABLE', Cancelled.Detail) > 0);
  AllApiCountsZero;
  Backend := nil;
end;

procedure TWindowsPrintBackendTests.CapabilitiesAvailableMatchesProfile;
var
  Snapshot: TPrinterCapabilitySnapshot;
begin
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsTrue(Snapshot.Available);
  Assert.AreEqual(Ord(paAvailable), Ord(Snapshot.Availability));
  Assert.AreEqual(Int64(1), Snapshot.ProfileID);
  Assert.AreEqual(1, Snapshot.ProfileRevision);
  Assert.AreEqual('WINDOWS', Snapshot.Backend);
  Assert.AreEqual(FProfile.QueueName, Snapshot.QueueName);
  Assert.AreEqual(FProfile.WidthUm, Snapshot.WidthUm);
  Assert.AreEqual(FProfile.HeightUm, Snapshot.HeightUm);
  Assert.IsTrue(Abs(Snapshot.DotsPerMmX - FProfile.DotsPerMmX) < 0.000001);
  Assert.IsTrue(Abs(Snapshot.CapturedUtc - FClock.NowUtc) < 0.000001);
  Assert.IsTrue(Pos('DRIVER=', Snapshot.Detail) > 0);
  Assert.AreEqual(1, FFake.BackendAvailableCalls);
  Assert.AreEqual(1, FFake.EnumerateQueuesCalls);
  Assert.AreEqual(1, FFake.QueueStatusCalls);
  Assert.AreEqual(1, FFake.CapabilitiesCalls);
  Assert.AreEqual(1, FFake.BuildDevModeCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
end;

procedure TWindowsPrintBackendTests.CapabilitiesSpoolerUnavailable;
var
  Snapshot: TPrinterCapabilitySnapshot;
begin
  FFake.SpoolerAvailable := False;
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.AreEqual(Ord(paSpoolerUnavailable), Ord(Snapshot.Availability));
  Assert.IsTrue(Pos('SPOOLER_UNAVAILABLE', Snapshot.Detail) > 0);
  Assert.AreEqual(0, FFake.EnumerateQueuesCalls);
end;

procedure TWindowsPrintBackendTests.CapabilitiesEnumerationFailure;
var
  Snapshot: TPrinterCapabilitySnapshot;
begin
  FFake.QueueListSuccess := False;
  FFake.QueueListDetail := 'spooler enumeration error';
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.IsTrue(Pos('QUEUE_ENUMERATION_FAILED', Snapshot.Detail) > 0);
  Assert.AreEqual(0, FFake.QueueStatusCalls);
end;

procedure TWindowsPrintBackendTests.CapabilitiesQueueNotFound;
var
  Queue: TPrinterQueueInfo;
  Snapshot: TPrinterCapabilitySnapshot;
begin
  Queue := Default(TPrinterQueueInfo);
  Queue.QueueName := 'OTHER-QUEUE';
  Queue.PortName := 'USB002';
  Queue.DriverName := 'Other Driver';
  Queue.Provider := 'WIN32_SPOOLER';
  Queue.HostName := FProfile.Host;
  Queue.IsLocal := True;
  Queue.IsUsbPort := True;
  FFake.SetQueue(Queue);
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.AreEqual(Ord(paDisconnected), Ord(Snapshot.Availability));
  Assert.IsTrue(Pos('QUEUE_NOT_FOUND', Snapshot.Detail) > 0);
  Assert.AreEqual(0, FFake.QueueStatusCalls);
end;

procedure TWindowsPrintBackendTests.CapabilitiesQueuePausedMapped;
var
  Snapshot: TPrinterCapabilitySnapshot;
begin
  FFake.SetQueueStatusFlags([wpsPaused]);
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.AreEqual(Ord(paQueuePaused), Ord(Snapshot.Availability));
  Assert.IsTrue(Pos('QUEUE_PAUSED', Snapshot.Detail) > 0);
  Assert.AreEqual(0, FFake.CapabilitiesCalls);
end;

procedure TWindowsPrintBackendTests.CapabilitiesResolutionMismatchUnsupported;
var
  Caps: TPrinterDeviceCaps;
  Snapshot: TPrinterCapabilitySnapshot;
begin
  Caps := FFake.CapabilitiesValue;
  Caps.DpiX := 203;
  FFake.CapabilitiesValue := Caps;
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.AreEqual(Ord(paUnsupportedResolution), Ord(Snapshot.Availability));
  Assert.IsTrue(Pos('RESOLUTION_MISMATCH', Snapshot.Detail) > 0);
  Assert.AreEqual(0, FFake.BuildDevModeCalls);
end;

procedure TWindowsPrintBackendTests.CapabilitiesDevModeFailure;
var
  DevMode: TPrinterDevMode;
  Snapshot: TPrinterCapabilitySnapshot;
begin
  DevMode := FFake.DevModeValue;
  DevMode.Built := False;
  DevMode.Detail := 'driver rejected private DEVMODE';
  FFake.DevModeValue := DevMode;
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.AreEqual(Ord(paInvalidProfile), Ord(Snapshot.Availability));
  Assert.IsTrue(Pos('DEVMODE_BUILD_FAILED', Snapshot.Detail) > 0);
  Assert.IsTrue(Pos('driver rejected', Snapshot.Detail) > 0);
end;

procedure TWindowsPrintBackendTests.CapabilitiesDevModeScalingMismatch;
var
  DevMode: TPrinterDevMode;
  Snapshot: TPrinterCapabilitySnapshot;
begin
  DevMode := FFake.DevModeValue;
  DevMode.Scale := 95;
  FFake.DevModeValue := DevMode;
  Snapshot := FBackend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.IsTrue(Pos('DEVMODE_MISMATCH:DRIVER_SCALING_ACTIVE', Snapshot.Detail) > 0);
end;

procedure TWindowsPrintBackendTests.ChecksumMismatchRejectedBeforeApi;
begin
  FRequest.ProofSHA256 := StringOfChar('0', 64);
  Assert.WillRaise(procedure begin
    FBackend.Submit(FRequest);
  end, EPrintBackendError);
  AllApiCountsZero;
end;

procedure TWindowsPrintBackendTests.InvalidBitmapRejectedBeforeApi;
begin
  FRequest.ProofBytes[0] := $00;
  FRequest.ProofSHA256 := SHA256Bytes(FRequest.ProofBytes);
  Assert.WillRaise(procedure begin
    FBackend.Submit(FRequest);
  end, EPrintBackendError);
  AllApiCountsZero;
end;

procedure TWindowsPrintBackendTests.PreflightProfileMismatchRejectedSafe;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FRequest.QueueName := 'OTHER-QUEUE';
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PREFLIGHT_REJECTED', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
end;

procedure TWindowsPrintBackendTests.InkOutsidePrintableRejectedBeforeOpenJob;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.Configure(FProfile, 20, 10, FGeometry.PhysicalWidthDots - 50,
    FGeometry.PhysicalHeightDots - 40);
  FProof := MakeProofWithInk(FGeometry, 5, 40, 15, 50);
  FRequest := MakeSubmissionRequest(FProfile, FGeometry, FProof);
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('INK_OUTSIDE_PRINTABLE_AREA', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
end;

procedure TWindowsPrintBackendTests.TurnedLabelSubmitsOnPortraitPage;
var
  Capability: TPrinterCapabilitySnapshot;
  Receipt: TPrintSubmissionReceipt;
begin
  FProfile := MakeNominalProfile(True, 90);
  FGeometry := MakeNominalGeometry(FProfile);
  FProof := MakeProofWithInk(FGeometry, 100, 200, 300, 400);
  FFake := TFakeWindowsPrintApi.Create(FProfile);
  FBackend := TWindowsPrintBackend.Create(FProfile, FFake, FClock,
    MakeBackendOptions(FProfile));
  FRequest := MakeSubmissionRequest(FProfile, FGeometry, FProof);

  // 100 mm across and 150 mm feed carry a 150 x 100 mm turned slip.
  Assert.AreEqual(150000, FGeometry.WidthUm);
  Assert.AreEqual(100000, FGeometry.HeightUm);
  Capability := FBackend.Capabilities(FRequest);
  Assert.AreEqual('', CapabilityMismatchReason(Capability, FRequest));

  Receipt := FBackend.Submit(FRequest);
  Assert.IsTrue(SubmissionIsAccepted(Receipt), Receipt.Detail);
  Assert.AreEqual(0, FFake.LastOpenDevModeOrientation);
  Assert.AreEqual(0, FFake.LastDrawDestX);
  Assert.AreEqual(0, FFake.LastDrawDestY);
  Assert.AreEqual(1181, FFake.LastDrawSourceWidth);
  Assert.AreEqual(1772, FFake.LastDrawSourceHeight);
end;

procedure TWindowsPrintBackendTests.JobPageReplacesDriverDefaultPage;
var
  Receipt: TPrintSubmissionReceipt;
begin
  // A queue whose default paper is not the label stock.
  FFake.SetDriverDefaultPage(2430, 1800);
  Receipt := FBackend.Submit(FRequest);
  Assert.IsTrue(SubmissionIsAccepted(Receipt), Receipt.Detail);
  Assert.AreEqual(FGeometry.PhysicalWidthDots, FFake.LastDrawSourceWidth);
  Assert.AreEqual(FGeometry.PhysicalHeightDots, FFake.LastDrawSourceHeight);
end;

procedure TWindowsPrintBackendTests.SwappedJobPageSendsNothing;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.SetJobPage(FGeometry.PhysicalHeightDots, FGeometry.PhysicalWidthDots);
  Receipt := FBackend.Submit(FRequest);
  Assert.IsFalse(SubmissionIsAccepted(Receipt));
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
end;

procedure TWindowsPrintBackendTests.PageOneDotLargerDrawsOnlyTheProof;
var
  Receipt: TPrintSubmissionReceipt;
begin
  // Drivers round a metric page up: 100 mm at 300 dpi is 1181.1 dots.
  FFake.SetJobPage(FGeometry.PhysicalWidthDots + 1, FGeometry.PhysicalHeightDots + 1);
  Receipt := FBackend.Submit(FRequest);
  Assert.IsTrue(SubmissionIsAccepted(Receipt), Receipt.Detail);
  Assert.AreEqual(FGeometry.PhysicalWidthDots, FFake.LastDrawSourceWidth);
  Assert.AreEqual(FGeometry.PhysicalHeightDots, FFake.LastDrawSourceHeight);
end;

procedure TWindowsPrintBackendTests.PageSizeBeyondRoundingSendsNothing;
begin
  FFake.SetJobPage(FGeometry.PhysicalWidthDots + 2, FGeometry.PhysicalHeightDots);
  Assert.IsFalse(SubmissionIsAccepted(FBackend.Submit(FRequest)));
  FFake.SetJobPage(FGeometry.PhysicalWidthDots, FGeometry.PhysicalHeightDots - 1);
  Assert.IsFalse(SubmissionIsAccepted(FBackend.Submit(FRequest)));
  Assert.AreEqual(0, FFake.OpenJobCalls);
end;

procedure TWindowsPrintBackendTests.SuccessfulSubmitUsesOneIsolatedJob;
var
  Receipt: TPrintSubmissionReceipt;
begin
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.IsTrue(Receipt.AcceptedExternally);
  Assert.IsTrue(Receipt.CallOccurred);
  Assert.AreEqual(Int64(700001), Receipt.ExternalJobID);
  Assert.AreEqual(Int64(Length(FRequest.ProofBytes)), Receipt.BytesAccepted);
  Assert.AreEqual(FRequest.CorrelationTag, Receipt.CorrelationTag);
  Assert.AreEqual(FProfile.QueueName, Receipt.QueueName);
  Assert.IsTrue(Abs(Receipt.SubmittedUtc - FClock.NowUtc) < 0.000001);
  Assert.IsTrue(Pos('physical output remains separate', Receipt.Detail) > 0);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.AreEqual(1, FFake.StartPageCalls);
  Assert.AreEqual(1, FFake.DrawCalls);
  Assert.AreEqual(1, FFake.EndPageCalls);
  Assert.AreEqual(1, FFake.EndDocCalls);
  Assert.AreEqual(0, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.ActiveSessionCount);
  Assert.AreEqual(1, FFake.DestroyedSessionCount);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  Assert.AreEqual(0, FFake.LastDrawDestX);
  Assert.AreEqual(0, FFake.LastDrawDestY);
  Assert.AreEqual(0, FFake.LastDrawSourceLeft);
  Assert.AreEqual(0, FFake.LastDrawSourceTop);
  Assert.AreEqual(FGeometry.PhysicalWidthDots, FFake.LastDrawSourceWidth);
  Assert.AreEqual(FGeometry.PhysicalHeightDots, FFake.LastDrawSourceHeight);
  Assert.AreEqual(SHA256Bytes(FRequest.ProofBytes), SHA256Bytes(FFake.LastDrawnProof));
  Assert.AreEqual(FRequest.CorrelationTag, FFake.LastDocumentTag);
  Assert.AreEqual(Receipt.ExternalJobID, FFake.LastStartedJobID);
end;

procedure TWindowsPrintBackendTests.SuccessfulSubmitWithMarginsDrawsClippedSource;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.Configure(FProfile, 20, 10, FGeometry.PhysicalWidthDots - 50,
    FGeometry.PhysicalHeightDots - 40);
  FProof := MakeProofWithInk(FGeometry, 100, 200, 300, 400);
  FRequest := MakeSubmissionRequest(FProfile, FGeometry, FProof);
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.AreEqual(0, FFake.LastDrawDestX);
  Assert.AreEqual(0, FFake.LastDrawDestY);
  Assert.AreEqual(20, FFake.LastDrawSourceLeft);
  Assert.AreEqual(10, FFake.LastDrawSourceTop);
  Assert.AreEqual(FGeometry.PhysicalWidthDots - 50, FFake.LastDrawSourceWidth);
  Assert.AreEqual(FGeometry.PhysicalHeightDots - 40, FFake.LastDrawSourceHeight);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.SequentialSubmissionsUseDistinctSessions;
var
  First, Second: TPrintSubmissionReceipt;
  SecondProof: TBytes;
begin
  First := FBackend.Submit(FRequest);
  SecondProof := MakeProofWithInk(FGeometry, 500, 500, 600, 600);
  FRequest := MakeSubmissionRequest(FProfile, FGeometry, SecondProof, 2,
    'RL-WIN-2');
  Second := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(First.State));
  Assert.AreEqual(Ord(pssAccepted), Ord(Second.State));
  Assert.IsTrue(Second.ExternalJobID > First.ExternalJobID);
  Assert.AreEqual(2, FFake.OpenJobCalls);
  Assert.AreEqual(2, FFake.DestroyedSessionCount);
  Assert.AreEqual(0, FFake.ActiveSessionCount);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  Assert.AreEqual(SHA256Bytes(SecondProof), SHA256Bytes(FFake.LastDrawnProof));
  Assert.AreEqual('RL-WIN-2', FFake.LastDocumentTag);
end;

procedure TWindowsPrintBackendTests.StartDocFailureIsUnknown;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.StartDocResult := NativeResultFailure(5, 'simulated StartDoc failure');
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(Receipt.CallOccurred);
  Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
  Assert.IsFalse(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('NATIVE_5', Receipt.Detail) > 0);
  Assert.AreEqual(Int64(0), Receipt.ExternalJobID);
  Assert.AreEqual(0, FFake.StartPageCalls);
  Assert.AreEqual(1, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.ActiveSessionCount);
  Assert.AreEqual(1, FFake.DestroyedSessionCount);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.StartPageFailureRetainsJobID;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.StartPageResult := NativeResultFailure(6, 'simulated StartPage failure');
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.AreEqual(Int64(700001), Receipt.ExternalJobID);
  Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.AreEqual(1, FFake.StartPageCalls);
  Assert.AreEqual(0, FFake.DrawCalls);
  Assert.AreEqual(1, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.ActiveSessionCount);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.DrawFailureIsUnknownWithoutEndPage;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.DrawResult := NativeResultFailure(7, 'simulated bitmap transfer failure');
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.AreEqual(Int64(700001), Receipt.ExternalJobID);
  Assert.IsTrue(Pos('NATIVE_7', Receipt.Detail) > 0);
  Assert.AreEqual(1, FFake.DrawCalls);
  Assert.AreEqual(0, FFake.EndPageCalls);
  Assert.AreEqual(0, FFake.EndDocCalls);
  Assert.AreEqual(1, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.EndPageFailureIsUnknownWithoutEndDoc;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.EndPageResult := NativeResultFailure(8, 'simulated EndPage failure');
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.AreEqual(Int64(700001), Receipt.ExternalJobID);
  Assert.AreEqual(1, FFake.EndPageCalls);
  Assert.AreEqual(0, FFake.EndDocCalls);
  Assert.AreEqual(1, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.EndDocFailureIsUnknown;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.EndDocResult := NativeResultFailure(9, 'simulated EndDoc failure');
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.AreEqual(Int64(700001), Receipt.ExternalJobID);
  Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
  Assert.AreEqual(1, FFake.EndDocCalls);
  Assert.AreEqual(1, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.SessionExceptionAfterBoundaryIsUnknownAndCleaned;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.RaiseOnDraw := True;
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.AreEqual(Int64(700001), Receipt.ExternalJobID);
  Assert.IsTrue(Pos('Simulated DrawBitmap exception', Receipt.Detail) > 0);
  Assert.AreEqual(1, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.EndPageCalls);
  Assert.AreEqual(0, FFake.ActiveSessionCount);
  Assert.AreEqual(1, FFake.DestroyedSessionCount);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.OpenJobExceptionIsSafeFailureAndReleased;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.RaiseOnOpenJob := True;
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('Simulated OpenJob exception', Receipt.Detail) > 0);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
  Assert.AreEqual(0, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.ActiveSessionCount);
  Assert.AreEqual(0, FFake.DestroyedSessionCount);
end;

procedure TWindowsPrintBackendTests.ZeroJobIDAfterBoundaryIsUnknown;
var
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.ZeroJobIDOnStart := True;
  Receipt := FBackend.Submit(FRequest);
  Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
  Assert.AreEqual(Int64(0), Receipt.ExternalJobID);
  Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
  Assert.AreEqual(0, FFake.StartPageCalls);
  Assert.AreEqual(1, FFake.AbortCalls);
  Assert.AreEqual(0, FFake.ActiveSessionCount);
  Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
end;

procedure TWindowsPrintBackendTests.ObserveAfterSubmitIsReadOnlyPresent;
var
  Receipt: TPrintSubmissionReceipt;
  Observed: TPrinterObservation;
  StartDocs, OpenJobs, EndDocs: Integer;
begin
  Receipt := FBackend.Submit(FRequest);
  StartDocs := FFake.StartDocCalls;
  OpenJobs := FFake.OpenJobCalls;
  EndDocs := FFake.EndDocCalls;
  Observed := FBackend.Observe(Receipt.CorrelationTag, Receipt.ExternalJobID);
  Assert.AreEqual(Ord(pokPresent), Ord(Observed.Kind));
  Assert.AreEqual(Receipt.ExternalJobID, Observed.ExternalJobID);
  Assert.AreEqual(FProfile.QueueName, Observed.QueueName);
  Assert.IsTrue(Pos('physical output is separate', Observed.Detail) > 0);
  Assert.AreEqual(1, FFake.QueryJobsCalls);
  Assert.AreEqual(StartDocs, FFake.StartDocCalls);
  Assert.AreEqual(OpenJobs, FFake.OpenJobCalls);
  Assert.AreEqual(EndDocs, FFake.EndDocCalls);
end;

procedure TWindowsPrintBackendTests.ObservePrintedSpoolFlagIsNotPhysical;
var
  Receipt: TPrintSubmissionReceipt;
  Observed: TPrinterObservation;
begin
  Receipt := FBackend.Submit(FRequest);
  FFake.SetSpoolJobFlags(Receipt.ExternalJobID, [sjsPrinted]);
  Observed := FBackend.Observe(Receipt.CorrelationTag, Receipt.ExternalJobID);
  Assert.AreEqual(Ord(pokCompletedSpool), Ord(Observed.Kind));
  Assert.IsTrue(Pos('not confirmed', Observed.Detail) > 0);
end;

procedure TWindowsPrintBackendTests.ObserveQueryFailureIsError;
var
  Observed: TPrinterObservation;
begin
  FFake.QueryJobsFailure := True;
  FFake.QueryJobsErrorCode := 1722;
  FFake.QueryJobsDetail := 'spool service unavailable';
  Observed := FBackend.Observe('RL-WIN-OBS', 41);
  Assert.AreEqual(Ord(pokError), Ord(Observed.Kind));
  Assert.IsTrue(Pos('inconclusive', Observed.Detail) > 0);
  Assert.IsTrue(Pos('spool service unavailable', Observed.Detail) > 0);
  Assert.AreEqual(1, FFake.QueryJobsCalls);
end;

procedure TWindowsPrintBackendTests.ObserveQueryExceptionIsError;
var
  Observed: TPrinterObservation;
begin
  FFake.RaiseOnQueryJobs := True;
  Observed := FBackend.Observe('RL-WIN-OBS', 42);
  Assert.AreEqual(Ord(pokError), Ord(Observed.Kind));
  Assert.IsTrue(Pos('Simulated QueryJobs exception', Observed.Detail) > 0);
  Assert.AreEqual(1, FFake.QueryJobsCalls);
end;

procedure TWindowsPrintBackendTests.ObserveInvalidIdentitySkipsApi;
var
  Observed: TPrinterObservation;
begin
  Observed := FBackend.Observe('bad tag', 43);
  Assert.AreEqual(Ord(pokUnknown), Ord(Observed.Kind));
  Assert.IsTrue(Pos('OBSERVATION_IDENTITY_INVALID', Observed.Detail) > 0);
  Assert.AreEqual(0, FFake.QueryJobsCalls);
end;

procedure TWindowsPrintBackendTests.CancelTargetMismatchDoesNotCallCancelJob;
var
  CancelRequest: TPrintCancellationRequest;
  Cancelled: TPrintCancellationResult;
begin
  FFake.AddSpoolJob(800, FProfile.QueueName, 'RL-OTHER-TAG', [sjsSpooling]);
  CancelRequest := Default(TPrintCancellationRequest);
  CancelRequest.ExternalJobID := 800;
  CancelRequest.CorrelationTag := 'RL-WIN-CANCEL';
  CancelRequest.QueueName := FProfile.QueueName;
  Cancelled := FBackend.Cancel(CancelRequest);
  Assert.IsFalse(Cancelled.Requested);
  Assert.IsFalse(Cancelled.Accepted);
  Assert.IsTrue(Pos('CANCELLATION_TARGET_NOT_VERIFIED', Cancelled.Detail) > 0);
  Assert.AreEqual(1, FFake.QueryJobsCalls);
  Assert.AreEqual(0, FFake.CancelJobCalls);
end;

procedure TWindowsPrintBackendTests.CancelVerifiedJobRequestsBestEffortCancellation;
var
  CancelRequest: TPrintCancellationRequest;
  Cancelled: TPrintCancellationResult;
begin
  FFake.AddSpoolJob(810, FProfile.QueueName, 'RL-WIN-CANCEL', [sjsSpooling]);
  CancelRequest := Default(TPrintCancellationRequest);
  CancelRequest.ExternalJobID := 810;
  CancelRequest.CorrelationTag := 'RL-WIN-CANCEL';
  CancelRequest.QueueName := FProfile.QueueName;
  Cancelled := FBackend.Cancel(CancelRequest);
  Assert.IsTrue(Cancelled.Requested);
  Assert.IsTrue(Cancelled.Accepted);
  Assert.IsTrue(Pos('best effort', Cancelled.Detail) > 0);
  Assert.IsTrue(Pos('never rewrites acceptance or physical outcome',
    Cancelled.Detail) > 0);
  Assert.AreEqual(1, FFake.QueryJobsCalls);
  Assert.AreEqual(1, FFake.CancelJobCalls);
end;

procedure TWindowsPrintBackendTests.CancelPrintedJobRejectedWithoutApiCall;
var
  CancelRequest: TPrintCancellationRequest;
  Cancelled: TPrintCancellationResult;
begin
  FFake.AddSpoolJob(811, FProfile.QueueName, 'RL-WIN-CANCEL', [sjsPrinted]);
  CancelRequest := Default(TPrintCancellationRequest);
  CancelRequest.ExternalJobID := 811;
  CancelRequest.CorrelationTag := 'RL-WIN-CANCEL';
  CancelRequest.QueueName := FProfile.QueueName;
  Cancelled := FBackend.Cancel(CancelRequest);
  Assert.IsFalse(Cancelled.Requested);
  Assert.IsFalse(Cancelled.Accepted);
  Assert.IsTrue(Pos('JOB_ALREADY_PRINTED', Cancelled.Detail) > 0);
  Assert.AreEqual(1, FFake.QueryJobsCalls);
  Assert.AreEqual(0, FFake.CancelJobCalls);
end;

procedure TWindowsPrintBackendTests.CancelApiExceptionIsBestEffortNotAccepted;
var
  CancelRequest: TPrintCancellationRequest;
  Cancelled: TPrintCancellationResult;
begin
  FFake.AddSpoolJob(812, FProfile.QueueName, 'RL-WIN-CANCEL', [sjsSpooling]);
  FFake.RaiseOnCancel := True;
  CancelRequest := Default(TPrintCancellationRequest);
  CancelRequest.ExternalJobID := 812;
  CancelRequest.CorrelationTag := 'RL-WIN-CANCEL';
  CancelRequest.QueueName := FProfile.QueueName;
  Cancelled := FBackend.Cancel(CancelRequest);
  Assert.IsTrue(Cancelled.Requested);
  Assert.IsFalse(Cancelled.Accepted);
  Assert.IsTrue(Pos('CANCELLATION_EXCEPTION', Cancelled.Detail) > 0);
  Assert.IsTrue(Pos('acceptance and physical outcome remain separate',
    Cancelled.Detail) > 0);
  Assert.AreEqual(1, FFake.CancelJobCalls);
end;

procedure TWindowsPrintBackendTests.CancelNativeFailureNotAccepted;
var
  CancelRequest: TPrintCancellationRequest;
  Cancelled: TPrintCancellationResult;
  Native: TPrinterCancelNativeResult;
begin
  FFake.AddSpoolJob(813, FProfile.QueueName, 'RL-WIN-CANCEL', [sjsSpooling]);
  Native := Default(TPrinterCancelNativeResult);
  Native.Requested := True;
  Native.Accepted := False;
  Native.ErrorCode := 5;
  Native.Detail := 'SPOOL_CANCEL_REQUEST_FAILED';
  FFake.CancelResult := Native;
  CancelRequest := Default(TPrintCancellationRequest);
  CancelRequest.ExternalJobID := 813;
  CancelRequest.CorrelationTag := 'RL-WIN-CANCEL';
  CancelRequest.QueueName := FProfile.QueueName;
  Cancelled := FBackend.Cancel(CancelRequest);
  Assert.IsTrue(Cancelled.Requested);
  Assert.IsFalse(Cancelled.Accepted);
  Assert.IsTrue(Pos('SPOOL_CANCEL_REQUEST_FAILED', Cancelled.Detail) > 0);
  Assert.IsTrue(Pos('never rewrites acceptance or physical outcome',
    Cancelled.Detail) > 0);
  Assert.AreEqual(1, FFake.CancelJobCalls);
end;

function TWindowsPrintBackendTests.NetworkBackendWithPort(
  const QueuePortName, IPAddress, HostName: string; PortNumber: Integer;
  Protocol: TPrinterPortProtocol): IPrinterBackend;
var
  Queue: TPrinterQueueInfo;
begin
  Queue := MakeNetworkQueue(FProfile, QueuePortName);
  FFake.SetQueue(Queue);
  FFake.CapabilitiesValue := MakeNetworkCapsFor(FProfile, Queue);
  FFake.SetStandardTcpIpPort(IPAddress, HostName, PortNumber, Protocol);
  Result := TWindowsPrintBackend.Create(FProfile, FFake, FClock,
    MakeNetworkBackendOptions(FProfile, TestNetworkAddress));
end;

procedure TWindowsPrintBackendTests.NetworkSubmitAcceptedWhenPortMatches;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.IsTrue(Receipt.AcceptedExternally);
  Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.AreEqual(1, FFake.DrawCalls);
  Assert.AreEqual(1, FFake.EndDocCalls);
  Assert.AreEqual(0, FFake.AbortCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitAcceptedWhenHostNameHoldsApprovedAddress;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  // Windows Standard TCP/IP ports created from an address commonly store the
  // IPv4 address in HostName while IPAddress exists but is empty. The live
  // port configuration still matches the approved address exactly.
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress, '',
    TestNetworkAddress, ApprovedNetworkPortNumber, pppRaw);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.IsTrue(Receipt.AcceptedExternally);
  Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.AreEqual(1, FFake.DrawCalls);
  Assert.AreEqual(1, FFake.EndDocCalls);
  Assert.AreEqual(0, FFake.AbortCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedWhenHostNameHoldsDifferentAddress;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress, '',
    '203.0.113.20', ApprovedNetworkPortNumber, pppRaw);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_ADDRESS_MISMATCH', Receipt.Detail) > 0);
  Assert.AreEqual(1, FFake.QueryTcpIpPortCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
  Assert.AreEqual(0, FFake.DrawCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedWhenPortAddressDiffers;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    '203.0.113.20', '', ApprovedNetworkPortNumber, pppRaw);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_ADDRESS_MISMATCH', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
  Assert.AreEqual(0, FFake.DrawCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedWhenMisleadingPortName;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  // The port name repeats the approved address, but the stored port
  // configuration targets a different device: the name is never proof.
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    '203.0.113.20', '', ApprovedNetworkPortNumber, pppRaw);
  Assert.AreNotEqual('', NetworkPortConfigMismatch(
    FFake.QueryTcpIpPort('IP_' + TestNetworkAddress),
    MakeNetworkBackendOptions(FProfile, TestNetworkAddress).ConnectionApproval,
    'IP_' + TestNetworkAddress));
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_ADDRESS_MISMATCH', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedWhenPortMissingOrUnreadable;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  // A WSD or otherwise foreign port has no Standard TCP/IP registry entry.
  Backend := NetworkBackendWithPort('WSD-20301131', TestNetworkAddress, '',
    ApprovedNetworkPortNumber, pppRaw);
  FFake.SetPortMissing;
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_NOT_STANDARD_TCPIP', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);

  FFake.SetQueue(MakeNetworkQueue(FProfile, 'IP_' + TestNetworkAddress));
  FFake.CapabilitiesValue := MakeNetworkCapsFor(FProfile,
    MakeNetworkQueue(FProfile, 'IP_' + TestNetworkAddress));
  FFake.SetPortUnreadable('The port values could not be read.');
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_CONFIG_UNAVAILABLE', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedWhenPooledPort;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  Backend := NetworkBackendWithPort(
    'IP_' + TestNetworkAddress + ',IP_203.0.113.11', TestNetworkAddress, '',
    ApprovedNetworkPortNumber, pppRaw);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_POOLED', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.CapabilitiesCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedWhenProtocolOrPortDiffer;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppLpr);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_PROTOCOL_MISMATCH', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);

  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', 9101, pppRaw);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('PORT_NUMBER_MISMATCH', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedForSharedOrForeignQueue;
var
  Backend: IPrinterBackend;
  Queue: TPrinterQueueInfo;
  Receipt: TPrintSubmissionReceipt;
begin
  // A shared \\server\printer connection is never a local direct queue: the
  // enumerated connection reports as non-local and is refused by name.
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  Queue := MakeNetworkQueue(FProfile, 'IP_' + TestNetworkAddress);
  Queue.IsLocal := False;
  FFake.SetQueue(Queue);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(Pos('QUEUE_NOT_LOCAL', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);

  // A USB queue presented to a network-approval session is refused.
  FFake.SetQueue(MakeNetworkQueue(FProfile, 'USB001'));
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(Pos('CONNECTION_TYPE_MISMATCH', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.OpenJobCalls);
end;

procedure TWindowsPrintBackendTests.NetworkSubmitRefusedWithoutApprovedAddress;
var
  Options: TWindowsPrintBackendOptions;
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  FFake.SetQueue(MakeNetworkQueue(FProfile, 'IP_' + TestNetworkAddress));
  FFake.CapabilitiesValue := MakeNetworkCapsFor(FProfile,
    MakeNetworkQueue(FProfile, 'IP_' + TestNetworkAddress));
  FFake.SetStandardTcpIpPort(TestNetworkAddress, '', ApprovedNetworkPortNumber,
    pppRaw);
  // A session that names the connection type without an exact IPv4 address
  // approves nothing; every submission is refused before any API call.
  Options := MakeNetworkBackendOptions(FProfile, '');
  Backend := TWindowsPrintBackend.Create(FProfile, FFake, FClock, Options);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('TEST_CONNECTION_NOT_APPROVED', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.EnumerateQueuesCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
end;

procedure TWindowsPrintBackendTests.NetworkAddressChangeBetweenSubmissionsSendsNothing;
var
  Backend: IPrinterBackend;
  First, Second: TPrintSubmissionReceipt;
  SecondProof: TBytes;
  SecondRequest: TPrintSubmissionRequest;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  First := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(First.State));
  Assert.AreEqual(1, FFake.OpenJobCalls);

  // The port is retargeted after the first submission; the next submission
  // re-reads the live configuration and refuses before anything is sent.
  FFake.SetStandardTcpIpPort('203.0.113.20', '', ApprovedNetworkPortNumber,
    pppRaw);
  SecondProof := MakeProofWithInk(FGeometry, 500, 500, 600, 600);
  SecondRequest := MakeSubmissionRequest(FProfile, FGeometry, SecondProof, 2,
    'RL-WIN-2');
  Second := Backend.Submit(SecondRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Second.State));
  Assert.IsTrue(SubmissionIsSafeFailure(Second));
  Assert.IsTrue(Pos('PORT_ADDRESS_MISMATCH', Second.Detail) > 0);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.AreEqual(1, FFake.DrawCalls);
end;

procedure TWindowsPrintBackendTests.NetworkPortChangeInsideSubmitRefusedBeforeStartDocument;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpOpenJob);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in OpenJob.');
    Assert.AreEqual(1, FFake.EnumerateQueuesCalls);
    Assert.AreEqual(1, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    // Retarget the queue and its live port after the first check and before
    // StartDocument, while the single Submit is still in flight.
    FFake.SetQueue(MakeNetworkQueue(FProfile, 'IP_203.0.113.20'));
    FFake.SetStandardTcpIpPort('203.0.113.20', '', ApprovedNetworkPortNumber,
      pppRaw);
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
    Assert.IsFalse(Receipt.AcceptedExternally);
    Assert.IsTrue(Receipt.CallOccurred);
    Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(Pos('PORT_ADDRESS_MISMATCH', Receipt.Detail) > 0);
    Assert.AreEqual(Int64(0), Receipt.ExternalJobID);
    Assert.AreEqual(2, FFake.EnumerateQueuesCalls);
    Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual('IP_203.0.113.20', FFake.LastQueryTcpIpPortName);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.StartPageCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndPageCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(1, FFake.AbortCalls);
    Assert.AreEqual(0, FFake.ActiveSessionCount);
    Assert.AreEqual(1, FFake.DestroyedSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.NetworkPooledPortChangeInsideSubmitRefusedBeforeStartDocument;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpOpenJob);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in OpenJob.');
    FFake.SetQueue(MakeNetworkQueue(FProfile,
      'IP_' + TestNetworkAddress + ',IP_203.0.113.11'));
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
    Assert.IsFalse(Receipt.AcceptedExternally);
    Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(Pos('PORT_POOLED', Receipt.Detail) > 0);
    Assert.AreEqual(2, FFake.EnumerateQueuesCalls);
    Assert.AreEqual(1, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(1, FFake.AbortCalls);
    Assert.AreEqual(0, FFake.ActiveSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.NetworkProtocolChangeInsideSubmitRefusedBeforeStartDocument;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpOpenJob);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in OpenJob.');
    FFake.SetStandardTcpIpPort(TestNetworkAddress, '',
      ApprovedNetworkPortNumber, pppLpr);
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
    Assert.IsFalse(Receipt.AcceptedExternally);
    Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(Pos('PORT_PROTOCOL_MISMATCH', Receipt.Detail) > 0);
    Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(1, FFake.AbortCalls);
    Assert.AreEqual(0, FFake.ActiveSessionCount);
    Assert.AreEqual(1, FFake.DestroyedSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.NetworkPortNumberChangeInsideSubmitRefusedBeforeStartDocument;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpOpenJob);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in OpenJob.');
    FFake.SetStandardTcpIpPort(TestNetworkAddress, '',
      ApprovedNetworkPortNumber + 1, pppRaw);
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
    Assert.IsFalse(Receipt.AcceptedExternally);
    Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(Pos('PORT_NUMBER_MISMATCH', Receipt.Detail) > 0);
    Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(1, FFake.AbortCalls);
    Assert.AreEqual(0, FFake.ActiveSessionCount);
    Assert.AreEqual(1, FFake.DestroyedSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.NetworkSecondPortReadUnreadableRefusedBeforeStartDocument;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpOpenJob);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in OpenJob.');
    FFake.SetPortUnreadable('The port values could not be read after OpenJob.');
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
    Assert.IsFalse(Receipt.AcceptedExternally);
    Assert.IsTrue(Receipt.CallOccurred);
    Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(Pos('PORT_CONFIG_UNAVAILABLE', Receipt.Detail) > 0);
    Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(1, FFake.AbortCalls);
    Assert.AreEqual(0, FFake.ActiveSessionCount);
    Assert.AreEqual(1, FFake.DestroyedSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.NetworkSecondPortReadExceptionRefusedBeforeStartDocument;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpOpenJob);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in OpenJob.');
    FFake.RaiseOnQueryTcpIpPort := True;
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
    Assert.IsFalse(Receipt.AcceptedExternally);
    Assert.IsTrue(Receipt.CallOccurred);
    Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(Pos('DISCOVERY', Receipt.Detail) > 0);
    Assert.IsTrue(Pos('Simulated QueryTcpIpPort exception', Receipt.Detail) > 0);
    Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(1, FFake.AbortCalls);
    Assert.AreEqual(0, FFake.ActiveSessionCount);
    Assert.AreEqual(1, FFake.DestroyedSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.BlockedCapabilityDiscoveryHoldsOpenJobUntilReleased;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := TWindowsPrintBackend.Create(FProfile, FFake, FClock,
    MakeBackendOptions(FProfile));
  FFake.BlockAt(wfcpQueryCapabilities);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in QueryCapabilities.');
    Assert.AreEqual(1, FFake.CapabilitiesCalls);
    Assert.AreEqual(0, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(0, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
    Assert.IsTrue(Receipt.AcceptedExternally);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(1, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.AbortCalls);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.BlockedFinalPortCheckHoldsOpenJobUntilReleased;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpQueryTcpIpPort);
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block in the live port check.');
    Assert.AreEqual(1, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(0, FFake.OpenJobCalls);
    Assert.AreEqual(0, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.AbortCalls);
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
    Assert.IsTrue(Receipt.AcceptedExternally);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(1, FFake.StartDocCalls);
    Assert.AreEqual(1, FFake.DrawCalls);
    Assert.AreEqual(1, FFake.EndDocCalls);
    Assert.AreEqual(0, FFake.AbortCalls);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.BlockedStartDocumentFailureIsUnknownAndAbortedOnce;
var
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
  Worker: TThread;
begin
  Backend := NetworkBackendWithPort('IP_' + TestNetworkAddress,
    TestNetworkAddress, '', ApprovedNetworkPortNumber, pppRaw);
  FFake.BlockAt(wfcpStartDocument);
  FFake.RaiseOnStartDoc := True;
  Receipt := Default(TPrintSubmissionReceipt);
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      Receipt := Backend.Submit(FRequest);
    end);
  Worker.FreeOnTerminate := False;
  try
    Worker.Start;
    Assert.IsTrue(FFake.WaitUntilBlocked(2000),
      'Submit did not block inside StartDocument.');
    Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(1, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.StartPageCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(0, FFake.AbortCalls);
    Assert.AreEqual(1, FFake.ActiveSessionCount);
    Assert.AreEqual(0, FFake.DestroyedSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Assert.AreEqual(Ord(pssUnknown), Ord(Receipt.State));
    Assert.IsFalse(Receipt.AcceptedExternally);
    Assert.IsTrue(Receipt.CallOccurred);
    Assert.IsTrue(SubmissionMayHaveExternalOutput(Receipt));
    Assert.IsFalse(SubmissionIsSafeFailure(Receipt));
    Assert.IsTrue(Pos('SUBMISSION_AFTER_BOUNDARY', Receipt.Detail) > 0);
    Assert.AreEqual(Int64(0), Receipt.ExternalJobID);
    Assert.AreEqual(1, FFake.OpenJobCalls);
    Assert.AreEqual(1, FFake.StartDocCalls);
    Assert.AreEqual(0, FFake.StartPageCalls);
    Assert.AreEqual(0, FFake.DrawCalls);
    Assert.AreEqual(0, FFake.EndPageCalls);
    Assert.AreEqual(0, FFake.EndDocCalls);
    Assert.AreEqual(1, FFake.AbortCalls);
    Assert.AreEqual(0, FFake.ActiveSessionCount);
    Assert.AreEqual(1, FFake.DestroyedSessionCount);
    Assert.AreEqual(0, FFake.UnsafeSessionCloseCount);
  finally
    FFake.ReleaseBlock;
    Worker.WaitFor;
    Worker.Free;
  end;
end;

procedure TWindowsPrintBackendTests.BudgetWithoutRunnerFailsClosed;
var
  Options: TWindowsPrintBackendOptions;
begin
  // A bounded discovery without a runner cannot be enforced and must not run
  // unbounded: construction fails closed for each budget field.
  Options := MakeBackendOptions(FProfile);
  Options.PreOpenJobBudgetMs := 12000;
  Assert.WillRaise(procedure
    begin TWindowsPrintBackend.Create(FProfile, FFake, FClock, Options); end,
    EPrintBackendError);
  Options := MakeBackendOptions(FProfile);
  Options.RecheckBudgetMs := 3000;
  Assert.WillRaise(procedure
    begin TWindowsPrintBackend.Create(FProfile, FFake, FClock, Options); end,
    EPrintBackendError);
end;

procedure TWindowsPrintBackendTests.ZeroBudgetWithRunnerStaysInline;
var
  Runner: TPhysicalTestDiscoveryRunner;
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  // Zero budgets keep the production discovery path even when a runner is
  // configured: the runner executes the operation inline (BudgetMs = 0) and
  // the submission is accepted exactly as before.
  Runner := TPhysicalTestDiscoveryRunner.Create;
  Backend := BoundedBackend(Runner, 0, 0);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.IsTrue(Receipt.AcceptedExternally);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.IsTrue(Runner.WaitForIdle(5000));
end;

procedure TWindowsPrintBackendTests.BoundedDiscoveryRunsOnRunnerAndAccepts;
var
  Runner: TPhysicalTestDiscoveryRunner;
  Backend: IPrinterBackend;
  Snapshot: TPrinterCapabilitySnapshot;
  Receipt: TPrintSubmissionReceipt;
begin
  // Bounded discovery runs the full discovery chain on the detached runner;
  // once it completes inside the budget the attempt is accepted.
  Runner := TPhysicalTestDiscoveryRunner.Create;
  Backend := BoundedBackend(Runner, 12000, 3000);
  Snapshot := Backend.Capabilities(FRequest);
  Assert.IsTrue(Snapshot.Available);
  Assert.AreEqual(Ord(paAvailable), Ord(Snapshot.Availability));
  Assert.AreEqual(1, FFake.CapabilitiesCalls);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.IsTrue(Receipt.AcceptedExternally);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.IsTrue(Runner.WaitForIdle(5000));
end;

procedure TWindowsPrintBackendTests.BoundedDiscoveryExpiryIsSafeFailure;
var
  Runner: TSilentDiscoveryRunner;
  Backend: IPrinterBackend;
  Snapshot: TPrinterCapabilitySnapshot;
  Receipt: TPrintSubmissionReceipt;
begin
  // A discovery that never settles inside its budget is a safe pre-acceptance
  // failure; no printer API work happens at all and the runner was consulted
  // once per discovery pass.
  Runner := TSilentDiscoveryRunner.Create;
  Backend := BoundedBackend(Runner, 12000, 0);
  Snapshot := Backend.Capabilities(FRequest);
  Assert.IsFalse(Snapshot.Available);
  Assert.IsTrue(Pos('TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED', Snapshot.Detail) > 0);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED', Receipt.Detail) > 0);
  Assert.AreEqual(0, FFake.BackendAvailableCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
  Assert.AreEqual(2, Runner.RunCount);
end;

procedure TWindowsPrintBackendTests.SharedAttemptDeadlineExpiresOnSecondPass;
var
  Runner: TPhysicalTestDiscoveryRunner;
  Backend: IPrinterBackend;
  Snapshot: TPrinterCapabilitySnapshot;
  Receipt: TPrintSubmissionReceipt;
begin
  // The preflight capabilities pass and the in-submit pre-OpenJob pass share
  // one per-attempt deadline: after the mock clock moves past the budget the
  // second pass refuses before any discovery work runs again.
  Runner := TPhysicalTestDiscoveryRunner.Create;
  Backend := BoundedBackend(Runner, 1000, 0);
  Snapshot := Backend.Capabilities(FRequest);
  Assert.IsTrue(Snapshot.Available);
  Assert.AreEqual(1, FFake.CapabilitiesCalls);
  FClockImpl.AdvanceMilliseconds(1500);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsTrue(Pos('TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED', Receipt.Detail) > 0);
  Assert.AreEqual(1, FFake.CapabilitiesCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
  Assert.IsTrue(Runner.WaitForIdle(5000));
end;

procedure TWindowsPrintBackendTests.RecheckExpiryIsSafeFailureBeforeStartDocument;
var
  Runner: TOnceDiscoveryRunner;
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  // The post-OpenJob port re-read is bounded separately: when its budget
  // expires the attempt fails safe before StartDocument with OpenJob already
  // called and no document started.
  Runner := TOnceDiscoveryRunner.Create;
  Backend := NetworkBoundedBackend(Runner, 12000, 3000);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.IsFalse(Receipt.AcceptedExternally);
  Assert.IsTrue(SubmissionIsSafeFailure(Receipt));
  Assert.IsTrue(Pos('TEST_RECHECK_BUDGET_EXHAUSTED', Receipt.Detail) > 0);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(0, FFake.StartDocCalls);
  Assert.AreEqual(2, Runner.RunCount);
end;

procedure TWindowsPrintBackendTests.RecheckWithinBudgetAcceptsBeforeStartDocument;
var
  Runner: TPhysicalTestDiscoveryRunner;
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  // A direct-network session whose bounded recheck completes re-reads the
  // queue and port on the runner and proceeds to StartDocument; the attempt
  // is accepted exactly as in the unbounded production path.
  Runner := TPhysicalTestDiscoveryRunner.Create;
  Backend := NetworkBoundedBackend(Runner, 12000, 3000);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssAccepted), Ord(Receipt.State));
  Assert.IsTrue(Receipt.AcceptedExternally);
  Assert.AreEqual(1, FFake.OpenJobCalls);
  Assert.AreEqual(1, FFake.StartDocCalls);
  Assert.AreEqual(2, FFake.QueryTcpIpPortCalls);
  Assert.IsTrue(Runner.WaitForIdle(5000));
end;

procedure TWindowsPrintBackendTests.RealRunnerCompletesInlineForZeroBudget;
var
  Runner: TPhysicalTestDiscoveryRunner;
  Executed: Integer;
  Completed: Boolean;
begin
  // The real runner executes a zero-budget operation inline on the caller and
  // reports completion without any worker thread.
  Runner := TPhysicalTestDiscoveryRunner.Create;
  Executed := 0;
  Runner.Run(procedure begin Inc(Executed); end, 0, Completed);
  Assert.IsTrue(Completed);
  Assert.AreEqual(1, Executed);
  Assert.IsTrue(Runner.WaitForIdle(1000));
end;

procedure TWindowsPrintBackendTests.RealRunnerAbandonedOperationStillSettles;
var
  Runner: TPhysicalTestDiscoveryRunner;
  Release: TEvent;
  Executed: Integer;
  Completed: Boolean;
begin
  // A worker that misses its budget is abandoned without being joined and
  // still settles on its own once its work can proceed.
  Runner := TPhysicalTestDiscoveryRunner.Create;
  Release := TEvent.Create(nil, True, False, '');
  Executed := 0;
  Runner.Run(
    procedure
    begin
      Release.WaitFor(10000);
      Inc(Executed);
    end, 1, Completed);
  Assert.IsFalse(Completed);
  Release.SetEvent;
  Assert.IsTrue(Runner.WaitForIdle(5000));
  Assert.AreEqual(1, Executed);
  Release.Free;
end;

procedure TWindowsPrintBackendTests.DeferredOperationKeepsBackendAliveAfterCallerRelease;
var
  Runner: TDeferredDiscoveryRunner;
  Backend: IPrinterBackend;
  Receipt: TPrintSubmissionReceipt;
begin
  // The abandoned discovery closure holds counted references to the backend,
  // the API and the shared result: after the caller releases its own
  // references, running the deferred operation still executes the live
  // discovery chain instead of touching freed memory.
  Runner := TDeferredDiscoveryRunner.Create;
  Backend := BoundedBackend(Runner, 12000, 0);
  Receipt := Backend.Submit(FRequest);
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance), Ord(Receipt.State));
  Assert.AreEqual(0, FFake.EnumerateQueuesCalls);
  Assert.AreEqual(1, Runner.RunCount);
  Backend := nil;
  Runner.RunDeferred;
  Assert.AreEqual(1, Runner.RunCount);
  Assert.AreEqual(1, FFake.EnumerateQueuesCalls);
  Assert.AreEqual(1, FFake.CapabilitiesCalls);
  Assert.AreEqual(0, FFake.OpenJobCalls);
end;

end.

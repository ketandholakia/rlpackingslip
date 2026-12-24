unit RL.PrinterSpoolTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintBackend,
  RL.PrinterPlatform,
  RL.PrinterFailure,
  RL.PrinterSubmission,
  RL.PrinterSpool;

type
  [TestFixture]
  TPrinterSpoolTests = class
  private
    function MakeQuerySuccess: TPrinterSpoolQueryResult;
    function MakeJob(JobID: Int64; const QueueName, Tag: string;
      Flags: TPrinterSpoolJobStatusFlags = []): TSpoolJob;
  public
    [Test] procedure StateMachineAcceptedSequence;
    [Test] procedure StateMachineRejectsOutOfOrderTransition;
    [Test] procedure StateMachineTerminalIsFinal;
    [Test] procedure PreBoundaryFailureIsRejectedBeforeAcceptance;
    [Test] procedure SpoolBoundaryMakesFailureIndeterminate;
    [Test] procedure StageCodesAndSubmissionStateMapping;
    [Test] procedure CorrelationTagValidation;
    [Test] procedure ObservationPresentSpoolJob;
    [Test] procedure ObservationPrintedIsNotPhysical;
    [Test] procedure ObservationDeletingIsCancelledSpool;
    [Test] procedure ObservationJobErrorIsError;
    [Test] procedure ObservationMissingIsInconclusiveAbsent;
    [Test] procedure ObservationQueryFailureIsInconclusiveError;
    [Test] procedure ObservationMultipleMatchesIsUnknown;
    [Test] procedure ObservationMismatchedIdentityIsUnknown;
    [Test] procedure ObservationBoundedSearchIsUnknown;
    [Test] procedure CancellationValidationRejectsMismatch;
    [Test] procedure CancellationValidationRejectsPrintedOrDeleting;
    [Test] procedure VerifiedSpoolLookupRequiresExactUniqueMatch;
  end;

implementation

function TPrinterSpoolTests.MakeQuerySuccess: TPrinterSpoolQueryResult;
begin
  Result := Default(TPrinterSpoolQueryResult);
  Result.Success := True;
  Result.Detail := 'Synthetic spool query success.';
end;

function TPrinterSpoolTests.MakeJob(JobID: Int64; const QueueName, Tag: string;
  Flags: TPrinterSpoolJobStatusFlags): TSpoolJob;
begin
  Result := Default(TSpoolJob);
  Result.Found := True;
  Result.JobID := JobID;
  Result.QueueName := QueueName;
  Result.DocumentName := Tag;
  Result.StatusFlags := Flags;
  Result.Detail := 'Synthetic spool job.';
end;

procedure AdvanceToGeometry(State: TWindowsDocumentStateMachine);
begin
  State.Advance(wdsPreflightValidated);
  State.Advance(wdsDevModePrepared);
  State.Advance(wdsDeviceContextOpened);
  State.Advance(wdsGeometryValidated);
end;

procedure TPrinterSpoolTests.StateMachineAcceptedSequence;
var
  State: TWindowsDocumentStateMachine;
begin
  State := TWindowsDocumentStateMachine.Create;
  try
    Assert.AreEqual(Ord(wdsCreated), Ord(State.Stage));
    Assert.IsFalse(State.SpoolBoundaryCrossed);
    AdvanceToGeometry(State);
    Assert.IsFalse(State.SpoolBoundaryCrossed);
    State.Advance(wdsStartDocRequested);
    Assert.IsTrue(State.SpoolBoundaryCrossed);
    State.Advance(wdsDocumentStarted);
    State.Advance(wdsPageStarted);
    State.Advance(wdsBitmapDrawn);
    State.Advance(wdsPageEnded);
    State.Advance(wdsEndDocRequested);
    State.Advance(wdsDocumentEnded);
    State.Advance(wdsAccepted);
    Assert.IsTrue(State.Terminal);
    Assert.AreEqual(Ord(wdsAccepted), Ord(State.Stage));
  finally
    State.Free;
  end;
end;

procedure TPrinterSpoolTests.StateMachineRejectsOutOfOrderTransition;
var
  State: TWindowsDocumentStateMachine;
begin
  State := TWindowsDocumentStateMachine.Create;
  try
    Assert.IsFalse(State.CanAdvanceTo(wdsDeviceContextOpened));
    Assert.WillRaise(procedure begin
      State.Advance(wdsDeviceContextOpened);
    end, EPrinterSubmissionStateError);
    AdvanceToGeometry(State);
    Assert.IsTrue(State.CanAdvanceTo(wdsStartDocRequested));
    State.Advance(wdsStartDocRequested);
    Assert.IsFalse(State.CanAdvanceTo(wdsPageStarted));
    Assert.WillRaise(procedure begin
      State.Advance(wdsPageStarted);
    end, EPrinterSubmissionStateError);
  finally
    State.Free;
  end;
end;

procedure TPrinterSpoolTests.StateMachineTerminalIsFinal;
var
  State: TWindowsDocumentStateMachine;
  Failure: TPrinterFailureInfo;
begin
  State := TWindowsDocumentStateMachine.Create;
  try
    Failure := ClassifyNativeFailure(pfsBeforeStartDoc, 0, 'preflight');
    State.Fail(Failure);
    Assert.IsTrue(State.Terminal);
    Assert.IsFalse(State.CanAdvanceTo(wdsPreflightValidated));
    Assert.WillRaise(procedure begin
      State.Advance(wdsPreflightValidated);
    end, EPrinterSubmissionStateError);
    Failure.SpoolBoundaryCrossed := True;
    Failure.SafeBeforeAcceptance := False;
    State.Fail(Failure);
    Assert.AreEqual(Ord(wdsRejectedBeforeAcceptance), Ord(State.Stage));
  finally
    State.Free;
  end;
end;

procedure TPrinterSpoolTests.PreBoundaryFailureIsRejectedBeforeAcceptance;
var
  State: TWindowsDocumentStateMachine;
  Failure: TPrinterFailureInfo;
begin
  State := TWindowsDocumentStateMachine.Create;
  try
    Failure := ClassifyNativeFailure(pfsGeometry, 0, 'mapping mismatch');
    Assert.IsTrue(Failure.SafeBeforeAcceptance);
    Assert.IsFalse(Failure.SpoolBoundaryCrossed);
    AdvanceToGeometry(State);
    State.Fail(Failure);
    Assert.AreEqual(Ord(wdsRejectedBeforeAcceptance), Ord(State.Stage));
    Assert.IsFalse(State.SpoolBoundaryCrossed);
  finally
    State.Free;
  end;
end;

procedure TPrinterSpoolTests.SpoolBoundaryMakesFailureIndeterminate;
var
  State: TWindowsDocumentStateMachine;
  Failure: TPrinterFailureInfo;
begin
  State := TWindowsDocumentStateMachine.Create;
  try
    AdvanceToGeometry(State);
    State.Advance(wdsStartDocRequested);
    Failure := ClassifyNativeFailure(pfsStartDoc, 5, 'access denied');
    Assert.IsTrue(Failure.SpoolBoundaryCrossed);
    Assert.IsFalse(Failure.SafeBeforeAcceptance);
    State.Fail(Failure);
    Assert.AreEqual(Ord(wdsIndeterminate), Ord(State.Stage));
    Assert.IsTrue(State.SpoolBoundaryCrossed);
  finally
    State.Free;
  end;
end;

procedure TPrinterSpoolTests.StageCodesAndSubmissionStateMapping;
var
  Failure: TPrinterFailureInfo;
begin
  Assert.AreEqual('START_DOC_REQUESTED', DocumentStageCode(wdsStartDocRequested));
  Assert.AreEqual('ACCEPTED', DocumentStageCode(wdsAccepted));
  Assert.AreEqual(Ord(pssAccepted), Ord(SubmissionStateForStage(wdsAccepted)));
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance),
    Ord(SubmissionStateForStage(wdsRejectedBeforeAcceptance)));
  Assert.AreEqual(Ord(pssUnknown), Ord(SubmissionStateForStage(wdsIndeterminate)));
  Failure := ClassifyNativeFailure(pfsBeforeStartDoc, 0, 'safe');
  Assert.AreEqual(Ord(pssRejectedBeforeAcceptance),
    Ord(SubmissionStateForFailure(Failure)));
  Failure := ClassifyNativeFailure(pfsEndDocument, 0, 'uncertain');
  Assert.AreEqual(Ord(pssUnknown), Ord(SubmissionStateForFailure(Failure)));
end;

procedure TPrinterSpoolTests.CorrelationTagValidation;
begin
  Assert.IsTrue(SafeSpoolCorrelationTag('RL-WIN-0001'));
  Assert.IsTrue(SafeSpoolCorrelationTag('ABC:123_xyz'));
  Assert.IsFalse(SafeSpoolCorrelationTag(''));
  Assert.IsFalse(SafeSpoolCorrelationTag('bad tag'));
  Assert.IsFalse(SafeSpoolCorrelationTag('bad/tag'));
  Assert.IsFalse(SafeSpoolCorrelationTag(StringOfChar('A', 161)));
end;

procedure TPrinterSpoolTests.ObservationPresentSpoolJob;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, 1);
  Query.Jobs[0] := MakeJob(55, 'TSC-TTP-384MT', 'RL-WIN-55', [sjsSpooling]);
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-55', 55, 100.5);
  Assert.AreEqual(Ord(pokPresent), Ord(Observation.Kind));
  Assert.AreEqual(Int64(55), Observation.ExternalJobID);
  Assert.IsTrue(Abs(Observation.ObservedUtc - 100.5) < 0.000001);
  Assert.IsTrue(Pos('physical output is separate', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationPrintedIsNotPhysical;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, 1);
  Query.Jobs[0] := MakeJob(56, 'TSC-TTP-384MT', 'RL-WIN-56', [sjsPrinted]);
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-56', 56, 101.0);
  Assert.AreEqual(Ord(pokCompletedSpool), Ord(Observation.Kind));
  Assert.IsTrue(Pos('not confirmed', Observation.Detail) > 0);
  Assert.IsTrue(Pos('physical output', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationDeletingIsCancelledSpool;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, 1);
  Query.Jobs[0] := MakeJob(57, 'TSC-TTP-384MT', 'RL-WIN-57', [sjsDeleting]);
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-57', 57, 102.0);
  Assert.AreEqual(Ord(pokCancelledSpool), Ord(Observation.Kind));
  Assert.IsTrue(Pos('does not establish physical output', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationJobErrorIsError;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, 1);
  Query.Jobs[0] := MakeJob(58, 'TSC-TTP-384MT', 'RL-WIN-58', [sjsError]);
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-58', 58, 103.0);
  Assert.AreEqual(Ord(pokError), Ord(Observation.Kind));
  Assert.IsTrue(Pos('physical output', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationMissingIsInconclusiveAbsent;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := MakeQuerySuccess;
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-59', 59, 104.0);
  Assert.AreEqual(Ord(pokAbsent), Ord(Observation.Kind));
  Assert.IsTrue(Pos('inconclusive', Observation.Detail) > 0);
  Assert.IsTrue(Pos('does not establish physical output', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationQueryFailureIsInconclusiveError;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := Default(TPrinterSpoolQueryResult);
  Query.Success := False;
  Query.ErrorCode := 1722;
  Query.Detail := 'RPC server unavailable';
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-60', 60, 105.0);
  Assert.AreEqual(Ord(pokError), Ord(Observation.Kind));
  Assert.IsTrue(Pos('inconclusive', Observation.Detail) > 0);
  Assert.IsTrue(Pos('RPC server unavailable', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationMultipleMatchesIsUnknown;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, 2);
  Query.Jobs[0] := MakeJob(61, 'TSC-TTP-384MT', 'RL-WIN-61', []);
  Query.Jobs[1] := MakeJob(61, 'TSC-TTP-384MT', 'RL-WIN-61', [sjsPrinting]);
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-61', 0, 106.0);
  Assert.AreEqual(Ord(pokUnknown), Ord(Observation.Kind));
  Assert.IsTrue(Pos('Multiple spool jobs', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationMismatchedIdentityIsUnknown;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, 1);
  Query.Jobs[0] := MakeJob(62, 'TSC-TTP-384MT', 'RL-WIN-OTHER', []);
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-62', 62, 107.0);
  Assert.AreEqual(Ord(pokUnknown), Ord(Observation.Kind));
  Assert.IsTrue(Pos('mismatch', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.ObservationBoundedSearchIsUnknown;
var
  Query: TPrinterSpoolQueryResult;
  Observation: TPrinterObservation;
  I: Integer;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, MaxSpoolCorrelationMatches + 1);
  for I := 0 to High(Query.Jobs) do
    Query.Jobs[I] := MakeJob(100 + I, 'TSC-TTP-384MT', 'RL-WIN-100', []);
  Observation := ObserveSpoolState(Query, 'TSC-TTP-384MT', 'RL-WIN-100', 0, 108.0);
  Assert.AreEqual(Ord(pokUnknown), Ord(Observation.Kind));
  Assert.IsTrue(Pos('limit', Observation.Detail) > 0);
end;

procedure TPrinterSpoolTests.CancellationValidationRejectsMismatch;
var
  Job: TSpoolJob;
begin
  Job := MakeJob(70, 'TSC-TTP-384MT', 'RL-WIN-70', []);
  Assert.AreEqual('', ValidateCancellationJob(Job, 'TSC-TTP-384MT',
    'RL-WIN-70', 70));
  Assert.AreEqual('JOB_ID_MISMATCH', ValidateCancellationJob(Job,
    'TSC-TTP-384MT', 'RL-WIN-70', 71));
  Assert.AreEqual('QUEUE_MISMATCH', ValidateCancellationJob(Job, 'OTHER',
    'RL-WIN-70', 70));
  Assert.AreEqual('DOCUMENT_TAG_MISMATCH', ValidateCancellationJob(Job,
    'TSC-TTP-384MT', 'RL-WIN-71', 70));
  Assert.AreEqual('INVALID_CORRELATION_TAG', ValidateCancellationJob(Job,
    'TSC-TTP-384MT', 'bad tag', 70));
  Job.Found := False;
  Assert.AreEqual('JOB_NOT_FOUND', ValidateCancellationJob(Job,
    'TSC-TTP-384MT', 'RL-WIN-70', 70));
end;

procedure TPrinterSpoolTests.CancellationValidationRejectsPrintedOrDeleting;
var
  Job: TSpoolJob;
begin
  Job := MakeJob(71, 'TSC-TTP-384MT', 'RL-WIN-71', [sjsPrinted]);
  Assert.AreEqual('JOB_ALREADY_PRINTED', ValidateCancellationJob(Job,
    'TSC-TTP-384MT', 'RL-WIN-71', 71));
  Job.StatusFlags := [sjsDeleting];
  Assert.AreEqual('JOB_ALREADY_DELETING', ValidateCancellationJob(Job,
    'TSC-TTP-384MT', 'RL-WIN-71', 71));
end;

procedure TPrinterSpoolTests.VerifiedSpoolLookupRequiresExactUniqueMatch;
var
  Query: TPrinterSpoolQueryResult;
  Job: TSpoolJob;
begin
  Query := MakeQuerySuccess;
  SetLength(Query.Jobs, 1);
  Query.Jobs[0] := MakeJob(72, 'TSC-TTP-384MT', 'RL-WIN-72', []);
  Assert.IsTrue(FindVerifiedSpoolJob(Query, 'TSC-TTP-384MT', 'RL-WIN-72', 72,
    Job));
  Assert.AreEqual(Int64(72), Job.JobID);
  Assert.IsFalse(FindVerifiedSpoolJob(Query, 'TSC-TTP-384MT', 'RL-WIN-72', 73,
    Job));
  Assert.IsFalse(FindVerifiedSpoolJob(Query, 'TSC-TTP-384MT', 'RL-WIN-OTHER',
    72, Job));
  SetLength(Query.Jobs, 2);
  Query.Jobs[1] := MakeJob(72, 'TSC-TTP-384MT', 'RL-WIN-72', []);
  Assert.IsFalse(FindVerifiedSpoolJob(Query, 'TSC-TTP-384MT', 'RL-WIN-72', 72,
    Job));
  Query.Success := False;
  Assert.IsFalse(FindVerifiedSpoolJob(Query, 'TSC-TTP-384MT', 'RL-WIN-72', 72,
    Job));
end;

end.

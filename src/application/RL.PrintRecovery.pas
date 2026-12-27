unit RL.PrintRecovery;

interface

uses
  System.SysUtils,
  RL.PrintAgent,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.PhysicalTestMode;

type
  TQueueErrorKind = (
    qekConflict,
    qekPermissionDenied,
    qekHeld,
    qekInvalidInput,
    qekNotEligible,
    qekCommitUnknown,
    qekUnavailable,
    qekStaleFence,
    qekStaleGeneration,
    qekStaleEpoch,
    qekCancelled,
    qekSuperseded,
    qekDuplicateOriginal,
    qekNotFound,
    qekContractGap
  );

  EPrintQueueError = class(EPrintAgentError)
  private
    FKind: TQueueErrorKind;
  public
    constructor Create(Kind: TQueueErrorKind; const Detail: string = '');
    property Kind: TQueueErrorKind read FKind;
  end;

  TQueueAttemptState = (
    qasPrepared,
    qasSubmitting,
    qasSubmitted,
    qasFailedSafe,
    qasUnknown,
    qasCancelled
  );

  TQueueClaim = record
    JobID, JobItemID, AttemptID, DispatchID, LabelID: Int64;
    AgentID, AgentGeneration: Int64;
    CopyNumber: Integer;
    DispatchRevision: Integer;
    ProfileID: Int64;
    ProfileRevision: Integer;
    Epoch, BindingHash, FenceToken, QueueName, SubmissionState: string;
  end;

  TQueueAttemptIdentity = record
    AttemptID, JobID, JobItemID, LabelID, DispatchID: Int64;
    DispatchRevision, CopyNumber: Integer;
    ProfileID: Int64;
    ProfileRevision: Integer;
    State: TQueueAttemptState;
    QueueName: string;
  end;

  TQueuedPrintMaterial = record
    ProofBytes: TBytes;
    ProofSHA256, Backend, QueueName, Media, ThermalMode: string;
    Geometry: TSlipGeometry;
    ProfileID: Int64;
    ProfileRevision: Integer;
    DispatchID, LabelID, JobID, AttemptID: Int64;
    CopyNumber: Integer;
    // The frozen profile JSON as read and hash-verified from the protected
    // queue; carried for the supervised physical test path only.
    ProfileJSON: string;
  end;

  TQueueAuthorization = record
    DocumentTag, QueueName, BindingHash: string;
  end;

  TQueueStoredReceipt = record
    Found: Boolean;
    State: TQueueAttemptState;
    ExternalJobID, BytesAccepted: Int64;
    QueueName, DocumentTag, ErrorText, Decision: string;
  end;

  TQueueEnqueueRequest = record
    RequestUUID, Fingerprint: string;
    DispatchID: Int64;
    Labels: TArray<Int64>;
    Copies: TArray<Integer>;
    Confirmed: Boolean;
    Purpose: string;
    PriorAttemptID: Int64;
    Reason: string;
    Supervisor: Boolean;
    Material: TQueuedPrintMaterial;
  end;

  TQueueEnqueueReceipt = record
    JobID: Int64;
    AttemptIDs: TArray<Int64>;
  end;

  IPrintAgentQueuePort = interface
    ['{A62660A9-BA8E-4F36-9D40-3060F4E81B01}']
    function NextAttempt(Generation: Int64; out AttemptID: Int64): Boolean;
    function Claim(AttemptID: Int64; Generation: Int64; const Epoch: string): TQueueClaim;
    function ReadMaterial(const Claim: TQueueClaim; Generation: Int64): TQueuedPrintMaterial;
    function Arm(const Claim: TQueueClaim; Generation: Int64;
      const BindingHash: string): TQueueAuthorization;
    procedure Finish(const Claim: TQueueClaim; Generation: Int64;
      const Authorization: TQueueAuthorization; State: TQueueAttemptState;
      const QueueName, DocumentTag: string; ExternalJobID, BytesAccepted: Int64;
      const ErrorText: string);
    function TryStoredReceipt(const Claim: TQueueClaim; Generation: Int64): TQueueStoredReceipt;
    function AttemptState(AttemptID: Int64): TQueueAttemptState;
    function InspectAttempt(AttemptID: Int64): TQueueAttemptIdentity;
  end;

  IPrintQueueSupervisorPort = interface
    ['{B1D44BB4-C398-4D4C-991F-9762D4E8D802}']
    function IsHeld: Boolean;
    function CurrentEpoch: string;
    function CurrentGeneration: Int64;
    function AttemptState(AttemptID: Int64): TQueueAttemptState;
    function StoredReceipt(AttemptID: Int64): TQueueStoredReceipt;
    procedure Hold(const Reason: string);
    procedure Release(const Epoch: string; Generation: Int64; const Reason: string);
    procedure CancelRemaining(JobID: Int64; const Reason: string);
    procedure RecoverUnknown(AttemptID: Int64; Generation: Int64; const Epoch, Fence: string;
      const Reason: string);
    procedure ReconcileUnknown(AttemptID: Int64; const Decision, Reason: string);
    procedure RotateEpoch(const NewEpoch: string; ExpectedGeneration: Int64);
  end;

  TPrintAttemptOutcome = (
    paoNoCandidate,
    paoSubmitted,
    paoFailedSafe,
    paoUnknown,
    paoClaimRejected,
    paoAuthorizationRejected,
    paoInterruptedBeforeClaim,
    paoInterruptedAfterClaim,
    paoInterruptedAfterAuthorization,
    paoInterruptedAfterReceipt,
    paoInterruptedPersistence,
    paoCompletedAfterCommit,
    paoTestModeRefused
  );

  TPrintAttemptResult = record
    Processed: Boolean;
    Outcome: TPrintAttemptOutcome;
    AttemptID, JobID, LabelID, DispatchID: Int64;
    CopyNumber: Integer;
    Generation: Int64;
    Epoch, BindingHash, FenceToken, DocumentTag, QueueName: string;
    Receipt: TPrintSubmissionReceipt;
    PersistedState: TQueueAttemptState;
    BackendInvoked: Boolean;
    HasFailure: Boolean;
    FailurePoint: TPrintFailurePoint;
    QueueErrorKind: TQueueErrorKind;
    ErrorText: string;
  end;

  TPrintBatchResult = record
    AttemptsProcessed, Submitted, FailedSafe, Unknown, Interrupted: Integer;
    Last: TPrintAttemptResult;
  end;

  IPhysicalTestBackendProvider = interface
    ['{6A2E5A4F-8B1D-4F72-9D63-2C0F6A7E5B31}']
    // Supplies the physical test backend for one claimed attempt, after the
    // test gate accepted the attempt and before submission authorization, so
    // that a refusal is a safe pre-authorization failure. Returning False
    // refuses the attempt; Detail carries the operator-facing reason.
    function ResolveBackend(const Claim: TQueueClaim;
      const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
      out Detail: string): Boolean;
  end;

  TPrintAttemptProcessor = class
  private
    FQueue: IPrintAgentQueuePort;
    FBackend: IPrinterBackend;
    FClock: IPrinterClock;
    FInjector: IPrintFailureInjector;
    FBarrier: IPrintSynchronizationBarrier;
    FPhysicalTestGate: IPhysicalTestGate;
    FBackendProvider: IPhysicalTestBackendProvider;
    procedure Checkpoint(Point: TPrintFailurePoint; const Detail: string = '');
    function BuildRequest(const Claim: TQueueClaim; const Material: TQueuedPrintMaterial;
      const DocumentTag: string; out Request: TPrintSubmissionRequest): Boolean;
    function FinishFailedSafe(const Claim: TQueueClaim; Generation: Int64;
      const QueueName, ErrorText: string): Boolean;
    function FinishUnknown(const Claim: TQueueClaim; Generation: Int64;
      const Authorization: TQueueAuthorization; const ErrorText: string): Boolean;
    procedure CaptureFailure(var AttemptResult: TPrintAttemptResult;
      E: EInjectedPrintFailure; Outcome: TPrintAttemptOutcome);
  public
    constructor Create(const Queue: IPrintAgentQueuePort; const Backend: IPrinterBackend;
      const Clock: IPrinterClock; const Injector: IPrintFailureInjector = nil;
      const Barrier: IPrintSynchronizationBarrier = nil;
      const PhysicalTestGate: IPhysicalTestGate = nil;
      const BackendProvider: IPhysicalTestBackendProvider = nil);
    function ProcessNext(Generation: Int64; const Epoch: string): TPrintAttemptResult;
    function ProcessBatch(Generation: Int64; const Epoch: string;
      MaxAttempts: Integer): TPrintBatchResult;
  end;

  TRecoveryResult = record
    Succeeded: Boolean;
    AttemptID, JobID: Int64;
    BeforeState, AfterState: TQueueAttemptState;
    Stored: TQueueStoredReceipt;
    Observation: TPrinterObservation;
    Decision, Detail: string;
  end;

  TPrintRecoveryCoordinator = class
  private
    FAgent: IPrintAgentQueuePort;
    FSupervisor: IPrintQueueSupervisorPort;
    FBackend: IPrinterBackend;
    FClock: IPrinterClock;
  public
    constructor Create(const Agent: IPrintAgentQueuePort;
      const Supervisor: IPrintQueueSupervisorPort; const Backend: IPrinterBackend;
      const Clock: IPrinterClock);
    function ObserveAttempt(AttemptID: Int64; const CorrelationTag: string): TRecoveryResult;
    function HoldQueue(const Reason: string): TRecoveryResult;
    function RecoverStale(AttemptID: Int64; Generation: Int64;
      const Epoch, Fence, Reason: string): TRecoveryResult;
    function ReconcileUnknown(AttemptID: Int64; const Decision, Reason: string): TRecoveryResult;
    function ReleaseQueue(const Epoch: string; Generation: Int64;
      const Reason: string): TRecoveryResult;
    function CancelRemaining(JobID: Int64; const Reason: string): TRecoveryResult;
    function RequestSpoolCancellation(const Request: TPrintCancellationRequest): TRecoveryResult;
  end;

function QueueAttemptStateCode(State: TQueueAttemptState): string;
function QueueAttemptStateFromCode(const Value: string): TQueueAttemptState;
function QueueErrorKindCode(Kind: TQueueErrorKind): string;

implementation

constructor EPrintQueueError.Create(Kind: TQueueErrorKind; const Detail: string);
var
  Text: string;
begin
  Text := QueueErrorKindCode(Kind);
  if Detail <> '' then Text := Text + ': ' + Detail;
  inherited Create(Text);
  FKind := Kind;
end;

function QueueErrorKindCode(Kind: TQueueErrorKind): string;
const
  Codes: array[TQueueErrorKind] of string = (
    'CONFLICT', 'PERMISSION_DENIED', 'HELD', 'INVALID_INPUT', 'NOT_ELIGIBLE',
    'COMMIT_UNKNOWN', 'UNAVAILABLE', 'STALE_FENCE', 'STALE_GENERATION',
    'STALE_EPOCH', 'CANCELLED', 'SUPERSEDED', 'DUPLICATE_ORIGINAL', 'NOT_FOUND',
    'CONTRACT_GAP'
  );
begin
  Result := Codes[Kind];
end;

function QueueAttemptStateCode(State: TQueueAttemptState): string;
const
  Codes: array[TQueueAttemptState] of string = (
    'PREPARED', 'SUBMITTING', 'SUBMITTED', 'FAILED_SAFE', 'UNKNOWN', 'CANCELLED'
  );
begin
  Result := Codes[State];
end;

function QueueAttemptStateFromCode(const Value: string): TQueueAttemptState;
var
  State: TQueueAttemptState;
begin
  for State := Low(TQueueAttemptState) to High(TQueueAttemptState) do
    if QueueAttemptStateCode(State) = Value then Exit(State);
  raise EPrintQueueError.Create(qekInvalidInput, 'Unknown queue attempt state.');
end;

constructor TPrintAttemptProcessor.Create(const Queue: IPrintAgentQueuePort;
  const Backend: IPrinterBackend; const Clock: IPrinterClock;
  const Injector: IPrintFailureInjector; const Barrier: IPrintSynchronizationBarrier;
  const PhysicalTestGate: IPhysicalTestGate;
  const BackendProvider: IPhysicalTestBackendProvider);
begin
  inherited Create;
  if (Queue = nil) or (Clock = nil) then
    raise EPrintQueueError.Create(qekInvalidInput,
      'The print attempt processor requires queue, backend and clock ports.');
  if (Backend = nil) and (BackendProvider = nil) then
    raise EPrintQueueError.Create(qekInvalidInput,
      'The print attempt processor requires a backend or a backend provider.');
  // A per-attempt backend provider is part of the supervised physical test
  // path, so it is only meaningful under the physical test gate. Fail closed.
  if (BackendProvider <> nil) and (PhysicalTestGate = nil) then
    raise EPrintQueueError.Create(qekInvalidInput,
      'A physical test backend provider requires the physical test gate.');
  FQueue := Queue;
  FBackend := Backend;
  FClock := Clock;
  FInjector := Injector;
  FBarrier := Barrier;
  FPhysicalTestGate := PhysicalTestGate;
  FBackendProvider := BackendProvider;
end;

procedure TPrintAttemptProcessor.Checkpoint(Point: TPrintFailurePoint; const Detail: string);
begin
  if FBarrier <> nil then FBarrier.Wait(PrintFailurePointCode(Point));
  if FInjector <> nil then FInjector.Checkpoint(Point, Detail);
end;

procedure TPrintAttemptProcessor.CaptureFailure(var AttemptResult: TPrintAttemptResult;
  E: EInjectedPrintFailure; Outcome: TPrintAttemptOutcome);
begin
  AttemptResult.Outcome := Outcome;
  AttemptResult.HasFailure := True;
  AttemptResult.FailurePoint := E.Point;
  AttemptResult.ErrorText := E.Message;
end;

function TPrintAttemptProcessor.BuildRequest(const Claim: TQueueClaim;
  const Material: TQueuedPrintMaterial; const DocumentTag: string;
  out Request: TPrintSubmissionRequest): Boolean;
begin
  Result := False;
  Request := Default(TPrintSubmissionRequest);
  if (Material.JobID <> Claim.JobID) or (Material.AttemptID <> Claim.AttemptID) or
     (Material.DispatchID <> Claim.DispatchID) or (Material.LabelID <> Claim.LabelID) or
     (Material.CopyNumber <> Claim.CopyNumber) or
     (Material.ProfileID <> Claim.ProfileID) or
     (Material.ProfileRevision <> Claim.ProfileRevision) then Exit;
  Request.LogicalJobID := Claim.JobID;
  Request.AttemptID := Claim.AttemptID;
  Request.DispatchID := Claim.DispatchID;
  Request.LabelID := Claim.LabelID;
  Request.CopyNumber := Claim.CopyNumber;
  Request.CorrelationTag := DocumentTag;
  Request.ProofSHA256 := Material.ProofSHA256;
  Request.ProofBytes := Copy(Material.ProofBytes);
  Request.Geometry := Material.Geometry;
  Request.ProfileID := Material.ProfileID;
  Request.ProfileRevision := Material.ProfileRevision;
  Request.Backend := Material.Backend;
  Request.QueueName := Material.QueueName;
  Request.Media := Material.Media;
  Request.ThermalMode := Material.ThermalMode;
  try
    ValidatePrintSubmissionRequest(Request);
  except
    on E: EPrintBackendError do Exit;
  end;
  Result := True;
end;

function TPrintAttemptProcessor.FinishFailedSafe(const Claim: TQueueClaim;
  Generation: Int64; const QueueName, ErrorText: string): Boolean;
var
  Authorization: TQueueAuthorization;
  Text: string;
begin
  Authorization := Default(TQueueAuthorization);
  Text := Trim(ErrorText);
  if Text = '' then Text := 'Rejected before external acceptance.';
  try
    FQueue.Finish(Claim, Generation, Authorization, qasFailedSafe, QueueName, '', 0, 0, Text);
    Result := True;
  except
    on E: Exception do Result := False;
  end;
end;

function TPrintAttemptProcessor.FinishUnknown(const Claim: TQueueClaim;
  Generation: Int64; const Authorization: TQueueAuthorization;
  const ErrorText: string): Boolean;
var
  Text, QueueName: string;
begin
  Text := Trim(ErrorText);
  if Text = '' then Text := 'Submission outcome is unknown.';
  QueueName := Authorization.QueueName;
  if QueueName = '' then QueueName := Claim.QueueName;
  try
    FQueue.Finish(Claim, Generation, Authorization, qasUnknown, QueueName,
      Authorization.DocumentTag, 0, 0, Text);
    Result := True;
  except
    on E: Exception do Result := False;
  end;
end;

function TPrintAttemptProcessor.ProcessNext(Generation: Int64;
  const Epoch: string): TPrintAttemptResult;
var
  AttemptID: Int64;
  Claim: TQueueClaim;
  Material: TQueuedPrintMaterial;
  Authorization: TQueueAuthorization;
  Request, Preliminary: TPrintSubmissionRequest;
  Receipt: TPrintSubmissionReceipt;
  Snapshot: TPrinterCapabilitySnapshot;
  Target: TQueueAttemptState;
  TestTarget: TPhysicalTestAttemptTarget;
  AttemptIdentity: TQueueAttemptIdentity;
  AttemptBackend: IPrinterBackend;
  Detail: string;
  CanSubmit: Boolean;
begin
  Result := Default(TPrintAttemptResult);
  Result.Generation := Generation;
  Result.Epoch := Epoch;

  if FPhysicalTestGate <> nil then
  begin
    try
      FPhysicalTestGate.CheckBeforeClaim;
    except
      on E: EPhysicalTestRefused do
      begin
        Result.Outcome := paoTestModeRefused;
        Result.ErrorText := E.Message;
        Exit;
      end;
    end;
  end;

  try
    Checkpoint(fpBeforeQueueClaim);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoInterruptedBeforeClaim);
      Exit;
    end;
  end;

  try
    if not FQueue.NextAttempt(Generation, AttemptID) then
    begin
      Result.Outcome := paoNoCandidate;
      Exit;
    end;
  except
    on E: EPrintQueueError do
    begin
      Result.Outcome := paoClaimRejected;
      Result.QueueErrorKind := E.Kind;
      Result.ErrorText := E.Message;
      Exit;
    end;
  end;

  if FPhysicalTestGate <> nil then
  begin
    try
      AttemptIdentity := FQueue.InspectAttempt(AttemptID);
    except
      on E: EPrintQueueError do
      begin
        Result.Outcome := paoClaimRejected;
        Result.QueueErrorKind := E.Kind;
        Result.ErrorText := E.Message;
        Exit;
      end;
    end;
    TestTarget := Default(TPhysicalTestAttemptTarget);
    TestTarget.AttemptID := AttemptIdentity.AttemptID;
    TestTarget.JobID := AttemptIdentity.JobID;
    TestTarget.LabelID := AttemptIdentity.LabelID;
    TestTarget.DispatchID := AttemptIdentity.DispatchID;
    TestTarget.DispatchRevision := AttemptIdentity.DispatchRevision;
    TestTarget.CopyNumber := AttemptIdentity.CopyNumber;
    TestTarget.ProfileID := AttemptIdentity.ProfileID;
    TestTarget.ProfileRevision := AttemptIdentity.ProfileRevision;
    TestTarget.QueueName := AttemptIdentity.QueueName;
    try
      FPhysicalTestGate.CheckCandidateAttempt(TestTarget);
    except
      on E: EPhysicalTestRefused do
      begin
        Result.AttemptID := AttemptID;
        Result.Outcome := paoTestModeRefused;
        Result.ErrorText := E.Message;
        Exit;
      end;
    end;
  end;

  Result.AttemptID := AttemptID;
  Result.Processed := True;

  try
    Claim := FQueue.Claim(AttemptID, Generation, Epoch);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoInterruptedBeforeClaim);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
    on E: EPrintQueueError do
    begin
      Result.Outcome := paoClaimRejected;
      Result.QueueErrorKind := E.Kind;
      Result.ErrorText := E.Message;
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  Result.JobID := Claim.JobID;
  Result.LabelID := Claim.LabelID;
  Result.DispatchID := Claim.DispatchID;
  Result.CopyNumber := Claim.CopyNumber;
  Result.BindingHash := Claim.BindingHash;
  Result.FenceToken := Claim.FenceToken;
  Result.QueueName := Claim.QueueName;
  Result.PersistedState := FQueue.AttemptState(AttemptID);

  try
    Checkpoint(fpAfterClaimCommit);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoInterruptedAfterClaim);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  try
    Material := FQueue.ReadMaterial(Claim, Generation);
  except
    on E: EPrintQueueError do
    begin
      Result.Outcome := paoInterruptedAfterClaim;
      Result.ErrorText := E.Message;
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  if FPhysicalTestGate <> nil then
  begin
    try
      FPhysicalTestGate.CheckTarget(Material.QueueName, Material.ProfileID,
        Material.ProfileRevision, Claim.BindingHash);
      TestTarget := Default(TPhysicalTestAttemptTarget);
      TestTarget.AttemptID := Claim.AttemptID;
      TestTarget.JobID := Claim.JobID;
      TestTarget.LabelID := Claim.LabelID;
      TestTarget.DispatchID := Claim.DispatchID;
      TestTarget.DispatchRevision := Claim.DispatchRevision;
      TestTarget.CopyNumber := Claim.CopyNumber;
      TestTarget.ProfileID := Claim.ProfileID;
      TestTarget.ProfileRevision := Claim.ProfileRevision;
      TestTarget.QueueName := Claim.QueueName;
      TestTarget.BindingHash := Claim.BindingHash;
      FPhysicalTestGate.CheckClaimedAttempt(TestTarget);
    except
      on E: EPhysicalTestRefused do
      begin
        Result.Outcome := paoTestModeRefused;
        Result.ErrorText := E.Message;
        try
          FinishFailedSafe(Claim, Generation, Claim.QueueName,
            'TEST PRINTING refused before authorization: ' + E.Message);
        except
          // The conservative outcome remains a refusal; queue state is unchanged.
        end;
        Result.PersistedState := FQueue.AttemptState(AttemptID);
        Exit;
      end;
    end;
  end;

  // The supervised physical test path resolves its backend per attempt, after
  // the gate accepted the claimed attempt and before authorization, so a
  // provider refusal is a safe pre-authorization failure. Production attempts
  // keep the configured backend and never consult the provider.
  AttemptBackend := FBackend;
  Detail := '';
  if FBackendProvider <> nil then
  begin
    if not FBackendProvider.ResolveBackend(Claim, Material, AttemptBackend, Detail) then
    begin
      Result.Outcome := paoTestModeRefused;
      Result.ErrorText := Detail;
      try
        FinishFailedSafe(Claim, Generation, Claim.QueueName,
          'TEST PRINTING refused before authorization: ' + Detail);
      except
        // The conservative outcome remains a refusal; queue state is unchanged.
      end;
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  Preliminary := Default(TPrintSubmissionRequest);
  CanSubmit := BuildRequest(Claim, Material, 'PREFLIGHT', Preliminary);
  if CanSubmit then
  begin
    try
      Snapshot := AttemptBackend.Capabilities(Preliminary);
    except
      on E: Exception do
      begin
        CanSubmit := False;
        Detail := E.Message;
      end;
    end;
    if CanSubmit then
    begin
      Detail := CapabilityMismatchReason(Snapshot, Preliminary);
      if Detail <> '' then CanSubmit := False
      else if (Snapshot.WidthUm <> Preliminary.Geometry.WidthUm) or
              (Snapshot.HeightUm <> Preliminary.Geometry.HeightUm) or
              (Snapshot.DotsPerMmX <> Preliminary.Geometry.PhysicalDotsPerMmX) or
              (Snapshot.DotsPerMmY <> Preliminary.Geometry.PhysicalDotsPerMmY) or
              (Snapshot.Orientation <> Preliminary.Geometry.Orientation) then
      begin
        CanSubmit := False;
        Detail := 'STOCK_GEOMETRY';
      end;
    end;
  end
  else Detail := 'Invalid immutable proof or printer binding.';

  if not CanSubmit then
  begin
    Result.Outcome := paoFailedSafe;
    Result.ErrorText := Detail;
    if Detail = '' then Detail := 'Preflight rejected before authorization.';
    if FinishFailedSafe(Claim, Generation, Claim.QueueName, Detail) then
      Result.PersistedState := FQueue.AttemptState(AttemptID)
    else
    begin
      Result.Outcome := paoInterruptedAfterClaim;
      Result.PersistedState := FQueue.AttemptState(AttemptID);
    end;
    Exit;
  end;

  try
    Checkpoint(fpBeforeSubmissionAuthorization);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoFailedSafe);
      FinishFailedSafe(Claim, Generation, Claim.QueueName,
        'Interrupted before submission authorization: ' + E.Message);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  try
    Authorization := FQueue.Arm(Claim, Generation, Claim.BindingHash);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoInterruptedAfterAuthorization);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
    on E: EPrintQueueError do
    begin
      Result.Outcome := paoAuthorizationRejected;
      Result.ErrorText := E.Message;
      FinishFailedSafe(Claim, Generation, Claim.QueueName,
        'Submission authorization rejected before external call: ' + E.Message);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  Result.DocumentTag := Authorization.DocumentTag;
  Result.QueueName := Authorization.QueueName;
  Request := Default(TPrintSubmissionRequest);
  if not BuildRequest(Claim, Material, Authorization.DocumentTag, Request) then
  begin
    Result.Outcome := paoUnknown;
    Result.ErrorText := 'Authorized submission material became invalid.';
    FinishUnknown(Claim, Generation, Authorization, Result.ErrorText);
    Result.PersistedState := FQueue.AttemptState(AttemptID);
    Exit;
  end;

  try
    Checkpoint(fpBeforeBackendInvocation);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoUnknown);
      FinishUnknown(Claim, Generation, Authorization,
        'Interrupted after authorization before backend invocation: ' + E.Message);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  if FPhysicalTestGate <> nil then
  begin
    TestTarget := Default(TPhysicalTestAttemptTarget);
    TestTarget.AttemptID := Claim.AttemptID;
    TestTarget.JobID := Claim.JobID;
    TestTarget.LabelID := Claim.LabelID;
    TestTarget.DispatchID := Claim.DispatchID;
    TestTarget.DispatchRevision := Claim.DispatchRevision;
    TestTarget.CopyNumber := Claim.CopyNumber;
    TestTarget.ProfileID := Claim.ProfileID;
    TestTarget.ProfileRevision := Claim.ProfileRevision;
    TestTarget.QueueName := Claim.QueueName;
    TestTarget.BindingHash := Claim.BindingHash;
    try
      FPhysicalTestGate.BeginSend(TestTarget);
    except
      on E: Exception do
      begin
        Result.Outcome := paoUnknown;
        Result.ErrorText := E.Message;
        FinishUnknown(Claim, Generation, Authorization,
          'TEST PRINTING refused before sending: ' + E.Message);
        try
          Result.PersistedState := FQueue.AttemptState(AttemptID);
        except
          on EAttemptState: Exception do ;
        end;
        Exit;
      end;
    end;
  end;

  Result.BackendInvoked := True;
  try
    Receipt := AttemptBackend.Submit(Request);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoUnknown);
      FinishUnknown(Claim, Generation, Authorization,
        'External submission interrupted: ' + E.Message);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
    on E: Exception do
    begin
      Result.Outcome := paoUnknown;
      Result.ErrorText := E.Message;
      FinishUnknown(Claim, Generation, Authorization,
        'External submission exception: ' + E.Message);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;
  Result.Receipt := Receipt;

  try
    Checkpoint(fpAfterReceiptDelivery);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoInterruptedAfterReceipt);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  try
    Checkpoint(fpBeforeDatabaseResultPersistence);
  except
    on E: EInjectedPrintFailure do
    begin
      CaptureFailure(Result, E, paoInterruptedAfterReceipt);
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  if SubmissionIsAccepted(Receipt) then
    Target := qasSubmitted
  else if SubmissionIsSafeFailure(Receipt) then
  begin
    // Submission authorization is already committed, so the 009 contract
    // cannot record FAILED_SAFE with a document tag; preserve conservatively.
    Target := qasUnknown;
    Receipt.Detail := 'Post-authorization rejection recorded conservatively: ' +
      Receipt.Detail;
  end
  else
    Target := qasUnknown;

  try
    case Target of
      qasSubmitted:
        FQueue.Finish(Claim, Generation, Authorization, qasSubmitted,
          Receipt.QueueName, Authorization.DocumentTag, Receipt.ExternalJobID,
          Receipt.BytesAccepted, '');
      qasFailedSafe:
        FQueue.Finish(Claim, Generation, Authorization, qasFailedSafe,
          Claim.QueueName, '', 0, 0, Receipt.Detail);
    else
      FQueue.Finish(Claim, Generation, Authorization, qasUnknown,
        Authorization.QueueName, Authorization.DocumentTag, 0, 0,
        Receipt.Detail);
    end;
  except
    on E: EInjectedPrintFailure do
    begin
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      if Result.PersistedState = qasSubmitting then
      begin
        CaptureFailure(Result, E, paoInterruptedPersistence);
      end
      else
      begin
        CaptureFailure(Result, E, paoCompletedAfterCommit);
      end;
      Exit;
    end;
    on E: EPrintQueueError do
    begin
      Result.Outcome := paoInterruptedPersistence;
      Result.ErrorText := E.Message;
      Result.PersistedState := FQueue.AttemptState(AttemptID);
      Exit;
    end;
  end;

  Result.PersistedState := FQueue.AttemptState(AttemptID);
  case Target of
    qasSubmitted:
      begin
        Result.Outcome := paoSubmitted;
        if FPhysicalTestGate <> nil then
          try
            FPhysicalTestGate.ConfirmAccepted(Claim.AttemptID);
          except
            on E: Exception do
            begin
              // The label was sent and the queue result is already committed.
              // A local ledger failure must not alter that committed queue state.
              Result.ErrorText := E.Message;
            end;
          end;
      end;
    qasFailedSafe: Result.Outcome := paoFailedSafe;
  else
    begin
      Result.Outcome := paoUnknown;
      if Result.ErrorText = '' then Result.ErrorText := Receipt.Detail;
      if FPhysicalTestGate <> nil then
        try
          FPhysicalTestGate.ConfirmUnknown(Claim.AttemptID, Receipt.Detail);
        except
          on E: Exception do
            if Result.ErrorText = '' then Result.ErrorText := E.Message;
        end;
    end;
  end;
end;

function TPrintAttemptProcessor.ProcessBatch(Generation: Int64; const Epoch: string;
  MaxAttempts: Integer): TPrintBatchResult;
var
  Processed: Integer;
  One: TPrintAttemptResult;
begin
  Result := Default(TPrintBatchResult);
  if MaxAttempts = 0 then Exit;
  Processed := 0;
  while (MaxAttempts < 0) or (Processed < MaxAttempts) do
  begin
    One := ProcessNext(Generation, Epoch);
    Result.Last := One;
    if not One.Processed then
    begin
      if One.HasFailure then Inc(Result.Interrupted);
      Break;
    end;
    Inc(Result.AttemptsProcessed);
    Inc(Processed);
    case One.Outcome of
      paoSubmitted: Inc(Result.Submitted);
      paoFailedSafe: Inc(Result.FailedSafe);
      paoUnknown: Inc(Result.Unknown);
      paoCompletedAfterCommit:
        case One.PersistedState of
          qasSubmitted: Inc(Result.Submitted);
          qasFailedSafe: Inc(Result.FailedSafe);
        else
          Inc(Result.Unknown);
        end;
    else
      begin
        Inc(Result.Interrupted);
        Break;
      end;
    end;
    if One.Outcome in [paoFailedSafe, paoUnknown, paoInterruptedAfterReceipt,
      paoInterruptedPersistence, paoInterruptedAfterAuthorization] then Break;
  end;
end;

constructor TPrintRecoveryCoordinator.Create(const Agent: IPrintAgentQueuePort;
  const Supervisor: IPrintQueueSupervisorPort; const Backend: IPrinterBackend;
  const Clock: IPrinterClock);
begin
  inherited Create;
  if (Agent = nil) or (Supervisor = nil) or (Backend = nil) or (Clock = nil) then
    raise EPrintQueueError.Create(qekInvalidInput,
      'Recovery orchestration requires agent, supervisor, backend and clock ports.');
  FAgent := Agent;
  FSupervisor := Supervisor;
  FBackend := Backend;
  FClock := Clock;
end;

function TPrintRecoveryCoordinator.ObserveAttempt(AttemptID: Int64;
  const CorrelationTag: string): TRecoveryResult;
begin
  Result := Default(TRecoveryResult);
  Result.AttemptID := AttemptID;
  try
    Result.BeforeState := FSupervisor.AttemptState(AttemptID);
    Result.AfterState := Result.BeforeState;
    Result.Stored := FSupervisor.StoredReceipt(AttemptID);
    if Result.Stored.ExternalJobID > 0 then
      Result.Observation := FBackend.Observe(CorrelationTag, Result.Stored.ExternalJobID)
    else
      Result.Observation := FBackend.Observe(CorrelationTag, 0);
    Result.Succeeded := Result.Stored.Found;
    Result.Detail := 'Read-only observation; missing spool evidence is inconclusive.';
  except
    on E: Exception do
    begin
      Result.Succeeded := False;
      Result.Detail := E.Message;
    end;
  end;
end;

function TPrintRecoveryCoordinator.HoldQueue(const Reason: string): TRecoveryResult;
begin
  Result := Default(TRecoveryResult);
  try
    FSupervisor.Hold(Reason);
    Result.Succeeded := True;
    Result.Decision := 'HOLD';
  except
    on E: Exception do
    begin
      Result.Succeeded := False;
      Result.Detail := E.Message;
    end;
  end;
end;

function TPrintRecoveryCoordinator.RecoverStale(AttemptID: Int64; Generation: Int64;
  const Epoch, Fence, Reason: string): TRecoveryResult;
begin
  Result := Default(TRecoveryResult);
  Result.AttemptID := AttemptID;
  try
    Result.BeforeState := FSupervisor.AttemptState(AttemptID);
    FSupervisor.RecoverUnknown(AttemptID, Generation, Epoch, Fence, Reason);
    Result.AfterState := FSupervisor.AttemptState(AttemptID);
    Result.Stored := FSupervisor.StoredReceipt(AttemptID);
    Result.Succeeded := True;
    Result.Decision := 'ISOLATED_UNKNOWN';
  except
    on E: Exception do
    begin
      Result.Succeeded := False;
      Result.Detail := E.Message;
      try Result.AfterState := FSupervisor.AttemptState(AttemptID); except end;
    end;
  end;
end;

function TPrintRecoveryCoordinator.ReconcileUnknown(AttemptID: Int64;
  const Decision, Reason: string): TRecoveryResult;
begin
  Result := Default(TRecoveryResult);
  Result.AttemptID := AttemptID;
  try
    Result.BeforeState := FSupervisor.AttemptState(AttemptID);
    FSupervisor.ReconcileUnknown(AttemptID, Decision, Reason);
    Result.AfterState := FSupervisor.AttemptState(AttemptID);
    Result.Stored := FSupervisor.StoredReceipt(AttemptID);
    Result.Succeeded := True;
    Result.Decision := Decision;
  except
    on E: Exception do
    begin
      Result.Succeeded := False;
      Result.Detail := E.Message;
      try Result.AfterState := FSupervisor.AttemptState(AttemptID); except end;
    end;
  end;
end;

function TPrintRecoveryCoordinator.ReleaseQueue(const Epoch: string;
  Generation: Int64; const Reason: string): TRecoveryResult;
begin
  Result := Default(TRecoveryResult);
  try
    FSupervisor.Release(Epoch, Generation, Reason);
    Result.Succeeded := True;
    Result.Decision := 'RELEASE';
  except
    on E: Exception do
    begin
      Result.Succeeded := False;
      Result.Detail := E.Message;
    end;
  end;
end;

function TPrintRecoveryCoordinator.CancelRemaining(JobID: Int64;
  const Reason: string): TRecoveryResult;
begin
  Result := Default(TRecoveryResult);
  Result.JobID := JobID;
  try
    FSupervisor.CancelRemaining(JobID, Reason);
    Result.Succeeded := True;
    Result.Decision := 'CANCEL_REMAINING';
  except
    on E: Exception do
    begin
      Result.Succeeded := False;
      Result.Detail := E.Message;
    end;
  end;
end;

function TPrintRecoveryCoordinator.RequestSpoolCancellation(
  const Request: TPrintCancellationRequest): TRecoveryResult;
var
  Cancelled: TPrintCancellationResult;
begin
  Result := Default(TRecoveryResult);
  Cancelled := FBackend.Cancel(Request);
  Result.Succeeded := Cancelled.Requested;
  Result.Decision := 'SPOOL_CANCELLATION_REQUESTED';
  Result.Detail := Cancelled.Detail;
end;

end.

unit RL.WindowsPrintBackend;

interface

uses
  System.SysUtils,
  RL.PrintBackend,
  RL.PrinterProfile,
  RL.PrinterPlatform,
  RL.PrinterFailure,
  RL.PrinterGeometry,
  RL.PrinterSubmission,
  RL.PrinterSpool;

type
  // Runs a bounded discovery operation on a detached runner thread. The
  // backend itself never creates threads: the runner keeps this unit free of
  // any thread type. When BudgetMs is 0 the operation runs in the caller and
  // never times out. Completed reports whether the operation finished inside
  // the budget; a missed operation is abandoned, never joined, and finishes
  // or dies with the process.
  IDiscoveryRunner = interface
    ['{8F4B7C2A-5D3E-4E91-B6A8-1C2D3E4F5A6B}']
    procedure Run(const Operation: TProc; BudgetMs: Integer;
      out Completed: Boolean);
  end;

  TDiscoverySharedPayload = record
    Success: Boolean;
    Snapshot: TPrinterCapabilitySnapshot;
    Caps: TPrinterDeviceCaps;
    DevMode: TPrinterDevMode;
    Failure: TPrinterFailureInfo;
  end;
  PDiscoverySharedPayload = ^TDiscoverySharedPayload;

  // Result storage owned by a reference-counted object so an abandoned
  // operation can still write its result after the caller moved on, without
  // dangling into a released frame or object.
  IDiscoverySharedResult = interface
    ['{9A5C8D3B-6E4F-4F02-C7B9-2D3E4F5A6B7C}']
    function Payload: PDiscoverySharedPayload;
  end;

  TDiscoverySharedResult = class(TInterfacedObject, IDiscoverySharedResult)
  private
    FPayload: TDiscoverySharedPayload;
  public
    function Payload: PDiscoverySharedPayload;
  end;

  TWindowsPrintBackendOptions = record
    HardwareApisEnabled: Boolean;
    ApprovedProfileID: Int64;
    ApprovedRevision: Integer;
    HostIdentity: string;
    ConnectionApproval: TPrinterConnectionApproval;
    // Supervised physical test budgets only. Zero disables a budget and keeps
    // production behaviour unchanged. PreOpenJobBudgetMs bounds the discovery
    // work that is shared by the preflight capabilities pass and the in-submit
    // pre-OpenJob pass through one per-attempt deadline; RecheckBudgetMs
    // bounds the post-OpenJob port re-read. A budget requires Runner and
    // construction fails closed without one.
    PreOpenJobBudgetMs: Integer;
    RecheckBudgetMs: Integer;
    Runner: IDiscoveryRunner;
  end;

  TWindowsPrintBackend = class(TInterfacedObject, IPrinterBackend)
  private
    FProfile: TPrinterProfile;
    FApi: IWindowsPrintApi;
    FClock: IPrinterClock;
    FOptions: TWindowsPrintBackendOptions;
    FPreOpenDeadlineUtc: TDateTime;
    function Qualification: TPrinterQualificationDecision;
    function BaseSnapshot: TPrinterCapabilitySnapshot;
    function RemainingPreOpenMs: Integer;
    function DiscoverLive(out Snapshot: TPrinterCapabilitySnapshot;
      out Caps: TPrinterDeviceCaps; out DevMode: TPrinterDevMode;
      out Failure: TPrinterFailureInfo): Boolean;
    function DiscoverLiveNow(out Snapshot: TPrinterCapabilitySnapshot;
      out Caps: TPrinterDeviceCaps; out DevMode: TPrinterDevMode;
      out Failure: TPrinterFailureInfo): Boolean;
    function QueryNetworkPort(const QueuePortName: string;
      out Failure: TPrinterFailureInfo): Boolean;
    function RecheckDirectNetworkAfterOpen(
      out Failure: TPrinterFailureInfo): Boolean;
    function RecheckDirectNetworkNow(out Failure: TPrinterFailureInfo): Boolean;
    function BudgetExhaustedFailure(const Code, Detail: string): TPrinterFailureInfo;
    function FailureReceipt(const Request: TPrintSubmissionRequest;
      const Failure: TPrinterFailureInfo; ExternalJobID: Int64): TPrintSubmissionReceipt;
    function AcceptedReceipt(const Request: TPrintSubmissionRequest;
      ExternalJobID, BytesAccepted: Int64; const Detail: string):
      TPrintSubmissionReceipt;
    function NotReadyObservation(const CorrelationTag: string;
      ExternalJobID: Int64; const Code, Detail: string): TPrinterObservation;
  public
    constructor Create(const Profile: TPrinterProfile; const Api: IWindowsPrintApi;
      const Clock: IPrinterClock; const Options: TWindowsPrintBackendOptions);
    function Capabilities(const Request: TPrintSubmissionRequest):
      TPrinterCapabilitySnapshot;
    function Submit(const Request: TPrintSubmissionRequest):
      TPrintSubmissionReceipt;
    function Observe(const CorrelationTag: string; ExternalJobID: Int64):
      TPrinterObservation;
    function Cancel(const Request: TPrintCancellationRequest):
      TPrintCancellationResult;
  end;

implementation

function TDiscoverySharedResult.Payload: PDiscoverySharedPayload;
begin
  Result := @FPayload;
end;

constructor TWindowsPrintBackend.Create(const Profile: TPrinterProfile;
  const Api: IWindowsPrintApi; const Clock: IPrinterClock;
  const Options: TWindowsPrintBackendOptions);
begin
  inherited Create;
  if Clock = nil then
    raise EPrintBackendError.Create('The Windows print backend requires an injectable clock.');
  // A budget without a runner cannot be enforced and must not silently run
  // unbounded; construction fails closed.
  if ((Options.PreOpenJobBudgetMs > 0) or (Options.RecheckBudgetMs > 0)) and
     (Options.Runner = nil) then
    raise EPrintBackendError.Create('A bounded physical test discovery requires a runner.');
  FProfile := Profile;
  FApi := Api;
  FClock := Clock;
  FOptions := Options;
  FPreOpenDeadlineUtc := 0;
end;

// The attempt-level pre-OpenJob budget starts when the first budgeted
// discovery runs, so the preflight pass and the in-submit pre-OpenJob pass
// share one deadline. Zero selects the unbounded production behaviour.
function TWindowsPrintBackend.RemainingPreOpenMs: Integer;
begin
  if FOptions.PreOpenJobBudgetMs <= 0 then Exit(0);
  if FPreOpenDeadlineUtc = 0 then
    FPreOpenDeadlineUtc := FClock.NowUtc +
      FOptions.PreOpenJobBudgetMs / MSecsPerDay;
  Result := Round((FPreOpenDeadlineUtc - FClock.NowUtc) * MSecsPerDay);
end;

function TWindowsPrintBackend.BudgetExhaustedFailure(
  const Code, Detail: string): TPrinterFailureInfo;
begin
  // The budget expires before StartDocument, so the failure is classified as
  // a safe pre-acceptance discovery refusal; no spool job exists yet.
  Result := ClassifyDiscoveryFailure(Code, Detail);
  Result.SafeBeforeAcceptance := True;
  Result.SpoolBoundaryCrossed := False;
  Result.Availability := paBusy;
end;

function TWindowsPrintBackend.Qualification: TPrinterQualificationDecision;
begin
  Result := DecidePrinterQualification(FProfile, FOptions.HostIdentity,
    FOptions.ApprovedProfileID, FOptions.ApprovedRevision, FApi <> nil,
    FOptions.HardwareApisEnabled);
end;

function TWindowsPrintBackend.BaseSnapshot: TPrinterCapabilitySnapshot;
begin
  Result := Default(TPrinterCapabilitySnapshot);
  Result.ProfileID := FProfile.ProfileID;
  Result.ProfileRevision := FProfile.Revision;
  Result.Backend := FProfile.Backend;
  Result.QueueName := FProfile.QueueName;
  Result.Model := FProfile.Model;
  Result.Media := FProfile.Media;
  Result.ThermalMode := FProfile.ThermalMode;
  Result.WidthUm := FProfile.WidthUm;
  Result.HeightUm := FProfile.HeightUm;
  Result.GapUm := FProfile.GapUm;
  Result.DotsPerMmX := FProfile.DotsPerMmX;
  Result.DotsPerMmY := FProfile.DotsPerMmY;
  Result.Orientation := FProfile.Orientation;
  Result.Availability := paInvalidProfile;
  Result.Available := False;
  if FClock <> nil then Result.CapturedUtc := FClock.NowUtc
  else Result.CapturedUtc := 0;
  Result.Detail := '';
end;

// Bounded discovery: when the attempt budget is configured the full discovery
// chain runs on the detached runner inside the remaining attempt budget, and
// an expiry is a safe pre-acceptance failure. Without a budget the chain runs
// in the caller exactly as before.
function TWindowsPrintBackend.DiscoverLive(out Snapshot: TPrinterCapabilitySnapshot;
  out Caps: TPrinterDeviceCaps; out DevMode: TPrinterDevMode;
  out Failure: TPrinterFailureInfo): Boolean;
var
  Shared: IDiscoverySharedResult;
  Payload: PDiscoverySharedPayload;
  KeepBackend: IInterface;
  Completed: Boolean;
  Budget: Integer;
begin
  Budget := RemainingPreOpenMs;
  if Budget <= 0 then
  begin
    if FOptions.PreOpenJobBudgetMs > 0 then
    begin
      Failure := BudgetExhaustedFailure('TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED',
        'The approved test attempt budget expired before the printer could be discovered.');
      Result := False;
      Exit;
    end;
  end;
  if FOptions.Runner = nil then
    Exit(DiscoverLiveNow(Snapshot, Caps, DevMode, Failure));
  Shared := TDiscoverySharedResult.Create;
  Payload := Shared.Payload;
  // The abandoned operation may call into this backend after the caller has
  // moved on, so the closure holds counted references that keep the backend,
  // the API and the shared result alive until it settles.
  KeepBackend := Self;
  FOptions.Runner.Run(
    procedure
    var
      Success: Boolean;
      RunSnapshot: TPrinterCapabilitySnapshot;
      RunCaps: TPrinterDeviceCaps;
      RunDevMode: TPrinterDevMode;
      RunFailure: TPrinterFailureInfo;
    begin
      if (KeepBackend = nil) or (Shared = nil) then Exit;
      Success := DiscoverLiveNow(RunSnapshot, RunCaps, RunDevMode, RunFailure);
      Payload^.Success := Success;
      Payload^.Snapshot := RunSnapshot;
      Payload^.Caps := RunCaps;
      Payload^.DevMode := RunDevMode;
      Payload^.Failure := RunFailure;
    end, Budget, Completed);
  if not Completed then
  begin
    Failure := BudgetExhaustedFailure('TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED',
      'The approved test attempt budget expired during printer discovery.');
    Result := False;
    Exit;
  end;
  Result := Payload^.Success;
  if Result then
  begin
    Snapshot := Payload^.Snapshot;
    Caps := Payload^.Caps;
    DevMode := Payload^.DevMode;
  end;
  Failure := Payload^.Failure;
end;

function TWindowsPrintBackend.DiscoverLiveNow(out Snapshot: TPrinterCapabilitySnapshot;
  out Caps: TPrinterDeviceCaps; out DevMode: TPrinterDevMode;
  out Failure: TPrinterFailureInfo): Boolean;
var
  Decision: TPrinterQualificationDecision;
  List: TPrinterQueueListResult;
  Queue: TPrinterQueueInfo;
  Found: Boolean;
  I: Integer;
  Reason: string;
  Status: TPrinterQueueStatus;
  Discovery: TPrinterDeviceDiscovery;
  Avail: TPrinterAvailability;
begin
  Result := False;
  Snapshot := BaseSnapshot;
  Caps := Default(TPrinterDeviceCaps);
  DevMode := Default(TPrinterDevMode);
  Failure := Default(TPrinterFailureInfo);

  Decision := Qualification;
  if Decision.State <> pqsReady then
  begin
    Failure.FailureClass := pfcQualification;
    Failure.Code := Decision.Code;
    Failure.Detail := SanitizeFailureDetail(Decision.Detail);
    Failure.SafeBeforeAcceptance := True;
    Failure.SpoolBoundaryCrossed := False;
    Failure.Availability := paInvalidProfile;
    Exit;
  end;

  // A direct-network connection is only allowed when the approved test
  // session explicitly carries the connection type and exact address.
  if (FOptions.ConnectionApproval.ConnectionType = pctDirectNetwork) and
     (not NetworkApprovalReady(FOptions.ConnectionApproval)) then
  begin
    Failure := ClassifyDiscoveryFailure('TEST_CONNECTION_NOT_APPROVED',
      'The test session does not approve a direct network printer connection.');
    Failure.Availability := paInvalidProfile;
    Exit;
  end;

  if FApi = nil then
  begin
    Failure.FailureClass := pfcQueueUnavailable;
    Failure.Code := 'BACKEND_UNAVAILABLE';
    Failure.Detail := 'No Windows printer API boundary is available.';
    Failure.SafeBeforeAcceptance := True;
    Failure.Availability := paInvalidProfile;
    Exit;
  end;

  try
    if not FApi.BackendAvailable then
    begin
      Failure := ClassifyAvailabilityFailure(paSpoolerUnavailable,
        'The Windows print spooler is unavailable.');
      Failure.Code := 'SPOOLER_UNAVAILABLE';
      Exit;
    end;

    List := FApi.EnumerateQueues;
    if not List.Success then
    begin
      Failure := ClassifyDiscoveryFailure('QUEUE_ENUMERATION_FAILED',
        Trim(List.Detail));
      Exit;
    end;

    Found := False;
    Queue := Default(TPrinterQueueInfo);
    for I := 0 to High(List.Queues) do
      if SameText(List.Queues[I].QueueName, FProfile.QueueName) then
      begin
        Queue := List.Queues[I];
        Found := True;
        Break;
      end;
    if not Found then
    begin
      Failure := ClassifyDiscoveryFailure('QUEUE_NOT_FOUND',
        'The approved local queue was not enumerated on the designated host.');
      Failure.Availability := paDisconnected;
      Exit;
    end;

    if FOptions.ConnectionApproval.ConnectionType = pctDirectNetwork then
      Reason := ValidateNetworkQueueSelection(Queue, FProfile,
        FOptions.ConnectionApproval)
    else
      Reason := ValidateQueueSelection(Queue, FProfile);
    if Reason <> '' then
    begin
      Avail := QueueAvailabilityFromFlags(Queue.StateFlags);
      if Avail <> paAvailable then
        Failure := ClassifyAvailabilityFailure(Avail, Reason)
      else
      begin
        Failure := ClassifyDiscoveryFailure(Reason,
          'Queue selection rejected: ' + Reason);
        if Reason = 'QUEUE_NOT_LOCAL' then Failure.Availability := paDisconnected;
      end;
      Exit;
    end;

    Status := FApi.QueryQueueStatus(FProfile.QueueName);
    if not Status.QuerySucceeded then
    begin
      Failure := ClassifyNativeFailure(pfsQueueStatus, Status.ErrorCode,
        Status.Detail);
      Failure.FailureClass := pfcQueueUnavailable;
      Failure.Code := 'QUEUE_STATUS_UNAVAILABLE';
      Failure.Availability := paSpoolerUnavailable;
      Exit;
    end;
    if not Status.Found then
    begin
      Failure := ClassifyDiscoveryFailure('QUEUE_NOT_FOUND',
        'The approved queue could not be opened for status inspection.');
      Failure.Availability := paDisconnected;
      Exit;
    end;
    if Status.StateFlags <> [] then
    begin
      Failure := ClassifyAvailabilityFailure(
        QueueAvailabilityFromFlags(Status.StateFlags), Status.Detail);
      Exit;
    end;

    Discovery := FApi.QueryCapabilities(FProfile.QueueName);
    Caps := Discovery.Caps;
    if not Discovery.Success then
    begin
      Failure := ClassifyDiscoveryFailure('CAPABILITY_DISCOVERY_FAILED',
        Trim(Discovery.Detail));
      Failure.Availability := paInvalidProfile;
      Exit;
    end;

    if FOptions.ConnectionApproval.ConnectionType = pctDirectNetwork then
    begin
      Reason := NetworkCapabilitiesMismatchReason(Caps, FProfile);
      if Reason <> '' then
      begin
        if Reason = 'RESOLUTION_MISMATCH' then
        begin
          Failure := ClassifyDiscoveryFailure(Reason,
            'Effective device resolution does not match the approved profile.');
          Failure.FailureClass := pfcUnsupportedResolution;
          Failure.Availability := paUnsupportedResolution;
        end
        else if Reason = 'NOT_MONOCHROME' then
        begin
          Failure := ClassifyDiscoveryFailure(Reason,
            'The selected queue is not a monochrome one-bit target.');
          Failure.FailureClass := pfcInvalidMedia;
          Failure.Availability := paInvalidMedia;
        end
        else if (Reason = 'PHYSICAL_EXTENTS_INVALID') or
                (Reason = 'PRINTABLE_AREA_INVALID') then
        begin
          Failure := ClassifyGeometryFailure(Reason,
            'Effective device physical or printable extents are invalid.');
          Failure.FailureClass := pfcDiscovery;
        end
        else
          Failure := ClassifyDiscoveryFailure(Reason, Trim(Reason));
        Exit;
      end;
      // Re-read the live port configuration immediately before sending; every
      // Submit runs this discovery and then rechecks it again after OpenJob.
      if not QueryNetworkPort(Caps.PortName, Failure) then Exit;
    end
    else
    begin
      Reason := CapabilitiesMismatchReason(Caps, FProfile);
      if Reason <> '' then
      begin
        if Reason = 'RESOLUTION_MISMATCH' then
        begin
          Failure := ClassifyDiscoveryFailure(Reason,
            'Effective device resolution does not match the approved profile.');
          Failure.FailureClass := pfcUnsupportedResolution;
          Failure.Availability := paUnsupportedResolution;
        end
        else if Reason = 'NOT_MONOCHROME' then
        begin
          Failure := ClassifyDiscoveryFailure(Reason,
            'The selected queue is not a monochrome one-bit target.');
          Failure.FailureClass := pfcInvalidMedia;
          Failure.Availability := paInvalidMedia;
        end
        else if (Reason = 'PHYSICAL_EXTENTS_INVALID') or
                (Reason = 'PRINTABLE_AREA_INVALID') then
        begin
          Failure := ClassifyGeometryFailure(Reason,
            'Effective device physical or printable extents are invalid.');
          Failure.FailureClass := pfcDiscovery;
        end
        else
          Failure := ClassifyDiscoveryFailure(Reason, Trim(Reason));
        Exit;
      end;
    end;

    DevMode := FApi.BuildDevMode(FProfile);
    if not DevMode.Built then
    begin
      Failure := ClassifyNativeFailure(pfsDevMode, DevMode.ErrorCode,
        DevMode.Detail);
      Failure.Code := 'DEVMODE_BUILD_FAILED';
      Failure.Availability := paInvalidProfile;
      Exit;
    end;
    Reason := DevModeMismatchReason(DevMode, FProfile, Caps);
    if Reason <> '' then
    begin
      Failure := ClassifyNativeFailure(pfsDevMode, 0, Reason);
      Failure.FailureClass := pfcDevMode;
      Failure.Code := 'DEVMODE_MISMATCH:' + Reason;
      Failure.Availability := paInvalidProfile;
      Exit;
    end;

    // Plan against the page this job will print on, not the queue's default.
    Caps := CapsForJobPage(Caps, DevMode);
    if FOptions.ConnectionApproval.ConnectionType = pctDirectNetwork then
      Reason := NetworkCapabilitiesMismatchReason(Caps, FProfile)
    else
      Reason := CapabilitiesMismatchReason(Caps, FProfile);
    if Reason <> '' then
    begin
      Failure := ClassifyGeometryFailure(Reason,
        'The per-job page extents are invalid.');
      Failure.Availability := paInvalidProfile;
      Exit;
    end;

    Snapshot.Available := True;
    Snapshot.Availability := paAvailable;
    Snapshot.CapturedUtc := FClock.NowUtc;
    Snapshot.Detail := 'DRIVER=' + Caps.DriverName + ';PORT=' + Caps.PortName +
      ';VERSION=' + Caps.DriverVersion;
    Result := True;
  except
    on E: Exception do
    begin
      Failure := ClassifyNativeFailure(pfsDiscovery, 0, E.Message);
      Failure.FailureClass := pfcDiscovery;
      Failure.Availability := paInvalidProfile;
      Result := False;
    end;
  end;
end;

function TWindowsPrintBackend.QueryNetworkPort(const QueuePortName: string;
  out Failure: TPrinterFailureInfo): Boolean;
var
  PortConfig: TPrinterTcpIpPortConfig;
  Reason: string;
begin
  Result := False;
  Failure := Default(TPrinterFailureInfo);
  try
    PortConfig := FApi.QueryTcpIpPort(QueuePortName);
  except
    on E: Exception do
    begin
      Failure := ClassifyNativeFailure(pfsDiscovery, 0, E.Message);
      Failure.FailureClass := pfcDiscovery;
      Failure.Availability := paInvalidProfile;
      Exit;
    end;
  end;
  Reason := NetworkPortConfigMismatch(PortConfig,
    FOptions.ConnectionApproval, QueuePortName);
  if Reason <> '' then
  begin
    Failure := ClassifyDiscoveryFailure(Reason,
      'The live port configuration does not match the approved direct network connection.');
    Exit;
  end;
  Result := True;
end;

// Bounded post-OpenJob recheck: the queue and live port are re-read on the
// detached runner inside the separate recheck budget. An expiry is a safe
// failure before StartDocument; the StartDocument call itself stays in the
// Submit flow and is never threaded.
function TWindowsPrintBackend.RecheckDirectNetworkAfterOpen(
  out Failure: TPrinterFailureInfo): Boolean;
var
  Shared: IDiscoverySharedResult;
  Payload: PDiscoverySharedPayload;
  KeepBackend: IInterface;
  Completed: Boolean;
begin
  if FOptions.RecheckBudgetMs <= 0 then
    Exit(RecheckDirectNetworkNow(Failure));
  Shared := TDiscoverySharedResult.Create;
  Payload := Shared.Payload;
  // The worker may settle after the caller released its references, so the
  // closure holds counted references that keep the backend and the shared
  // result alive until it settles.
  KeepBackend := Self;
  FOptions.Runner.Run(
    procedure
    var
      Success: Boolean;
      RunFailure: TPrinterFailureInfo;
    begin
      if (KeepBackend = nil) or (Shared = nil) then Exit;
      Success := RecheckDirectNetworkNow(RunFailure);
      Payload^.Success := Success;
      Payload^.Failure := RunFailure;
    end, FOptions.RecheckBudgetMs, Completed);
  if not Completed then
  begin
    Failure := BudgetExhaustedFailure('TEST_RECHECK_BUDGET_EXHAUSTED',
      'The approved recheck budget expired while re-reading the queue and port before StartDocument.');
    Result := False;
    Exit;
  end;
  Result := Payload^.Success;
  Failure := Payload^.Failure;
end;

function TWindowsPrintBackend.RecheckDirectNetworkNow(
  out Failure: TPrinterFailureInfo): Boolean;
var
  List: TPrinterQueueListResult;
  Queue: TPrinterQueueInfo;
  Found: Boolean;
  I: Integer;
  Reason: string;
  Avail: TPrinterAvailability;
begin
  Result := False;
  Failure := Default(TPrinterFailureInfo);
  try
    List := FApi.EnumerateQueues;
    if not List.Success then
    begin
      Failure := ClassifyDiscoveryFailure('QUEUE_ENUMERATION_FAILED',
        Trim(List.Detail));
      Exit;
    end;

    Found := False;
    Queue := Default(TPrinterQueueInfo);
    for I := 0 to High(List.Queues) do
      if SameText(List.Queues[I].QueueName, FProfile.QueueName) then
      begin
        Queue := List.Queues[I];
        Found := True;
        Break;
      end;
    if not Found then
    begin
      Failure := ClassifyDiscoveryFailure('QUEUE_NOT_FOUND',
        'The approved local queue was not enumerated before StartDocument.');
      Failure.Availability := paDisconnected;
      Exit;
    end;

    Reason := ValidateNetworkQueueSelection(Queue, FProfile,
      FOptions.ConnectionApproval);
    if Reason <> '' then
    begin
      Avail := QueueAvailabilityFromFlags(Queue.StateFlags);
      if Avail <> paAvailable then
        Failure := ClassifyAvailabilityFailure(Avail, Reason)
      else
      begin
        Failure := ClassifyDiscoveryFailure(Reason,
          'Queue selection rejected before StartDocument: ' + Reason);
        if Reason = 'QUEUE_NOT_LOCAL' then Failure.Availability := paDisconnected;
      end;
      Exit;
    end;

    if not QueryNetworkPort(Queue.PortName, Failure) then Exit;
    Result := True;
  except
    on E: Exception do
    begin
      Failure := ClassifyNativeFailure(pfsDiscovery, 0, E.Message);
      Failure.FailureClass := pfcDiscovery;
      Failure.Availability := paInvalidProfile;
      Result := False;
    end;
  end;
end;

function TWindowsPrintBackend.Capabilities(
  const Request: TPrintSubmissionRequest): TPrinterCapabilitySnapshot;
var
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
  Failure: TPrinterFailureInfo;
  Snapshot: TPrinterCapabilitySnapshot;
begin
  if DiscoverLive(Snapshot, Caps, DevMode, Failure) then
  begin
    Result := Snapshot;
    Exit;
  end;
  Result := BaseSnapshot;
  Result.Available := False;
  if Failure.Availability = paAvailable then
    Result.Availability := paInvalidProfile
  else
    Result.Availability := Failure.Availability;
  Result.Detail := Failure.Code;
  if Trim(Failure.Detail) <> '' then
    Result.Detail := Failure.Code + ': ' + SanitizeFailureDetail(Failure.Detail);
end;

function TWindowsPrintBackend.FailureReceipt(
  const Request: TPrintSubmissionRequest; const Failure: TPrinterFailureInfo;
  ExternalJobID: Int64): TPrintSubmissionReceipt;
begin
  Result := Default(TPrintSubmissionReceipt);
  Result.State := SubmissionStateForFailure(Failure);
  Result.AcceptedExternally := False;
  Result.CallOccurred := True;
  Result.ExternalJobID := ExternalJobID;
  Result.BytesAccepted := 0;
  Result.SubmittedUtc := FClock.NowUtc;
  Result.CorrelationTag := Request.CorrelationTag;
  Result.QueueName := Request.QueueName;
  Result.Detail := Failure.Code;
  if Trim(Failure.Detail) <> '' then
    Result.Detail := Failure.Code + ': ' + SanitizeFailureDetail(Failure.Detail);
end;

function TWindowsPrintBackend.AcceptedReceipt(
  const Request: TPrintSubmissionRequest; ExternalJobID, BytesAccepted: Int64;
  const Detail: string): TPrintSubmissionReceipt;
begin
  Result := Default(TPrintSubmissionReceipt);
  Result.State := pssAccepted;
  Result.AcceptedExternally := True;
  Result.CallOccurred := True;
  Result.ExternalJobID := ExternalJobID;
  Result.BytesAccepted := BytesAccepted;
  Result.SubmittedUtc := FClock.NowUtc;
  Result.CorrelationTag := Request.CorrelationTag;
  Result.QueueName := Request.QueueName;
  Result.Detail := SanitizeFailureDetail(Detail);
end;

function TWindowsPrintBackend.NotReadyObservation(const CorrelationTag: string;
  ExternalJobID: Int64; const Code, Detail: string): TPrinterObservation;
begin
  Result := Default(TPrinterObservation);
  Result.Kind := pokUnknown;
  Result.ExternalJobID := ExternalJobID;
  Result.CorrelationTag := CorrelationTag;
  Result.QueueName := FProfile.QueueName;
  Result.ObservedUtc := FClock.NowUtc;
  Result.Detail := Code;
  if Trim(Detail) <> '' then
    Result.Detail := Code + ': ' + SanitizeFailureDetail(Detail);
end;

function TWindowsPrintBackend.Submit(
  const Request: TPrintSubmissionRequest): TPrintSubmissionReceipt;
var
  Snapshot: TPrinterCapabilitySnapshot;
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
  Failure: TPrinterFailureInfo;
  Reason: string;
  Plan: TPrinterGeometryPlan;
  State: TWindowsDocumentStateMachine;
  OpenResult: TPrinterJobOpenResult;
  JobSession: IWindowsPrintJobSession;
  Native: TPrinterNativeResult;
  ExternalJobID: Int64;
begin
  ValidatePrintSubmissionRequest(Request);
  if not DiscoverLive(Snapshot, Caps, DevMode, Failure) then
  begin
    Result := FailureReceipt(Request, Failure, 0);
    Exit;
  end;

  Reason := CapabilityMismatchReason(Snapshot, Request);
  if Reason = '' then Reason := ProfileRequestMismatch(FProfile, Request);
  if Reason <> '' then
  begin
    Failure := ClassifyDiscoveryFailure('PREFLIGHT_REJECTED', Reason);
    Failure.SafeBeforeAcceptance := True;
    Result := FailureReceipt(Request, Failure, 0);
    Exit;
  end;

  Plan := PlanPhysicalGeometry(FProfile, Request.Geometry, Caps, DevMode,
    Request.ProofBytes, FOptions.ConnectionApproval.ConnectionType);
  if not Plan.Valid then
  begin
    Failure := ClassifyGeometryFailure(Plan.ReasonCode, Plan.Detail);
    Result := FailureReceipt(Request, Failure, 0);
    Exit;
  end;

  State := TWindowsDocumentStateMachine.Create;
  JobSession := nil;
  try
    State.Advance(wdsPreflightValidated);
    State.Advance(wdsDevModePrepared);
    try
      OpenResult := FApi.OpenJob(FProfile, DevMode);
    except
      on E: Exception do
      begin
        OpenResult := Default(TPrinterJobOpenResult);
        OpenResult.Detail := E.Message;
      end;
    end;
    if (not OpenResult.Success) or (OpenResult.Session = nil) then
    begin
      Failure := ClassifyNativeFailure(pfsDeviceContext, OpenResult.ErrorCode,
        OpenResult.Detail);
      State.Fail(Failure);
      Result := FailureReceipt(Request, Failure, 0);
      Exit;
    end;
    JobSession := OpenResult.Session;
    State.Advance(wdsDeviceContextOpened);
    // Direct-network sessions only: re-read the queue's current port and that
    // port's live configuration after OpenJob and before StartDocument. A USB
    // session keeps its existing path and makes no extra Windows API calls.
    if FOptions.ConnectionApproval.ConnectionType = pctDirectNetwork then
    begin
      if not RecheckDirectNetworkAfterOpen(Failure) then
      begin
        State.Fail(Failure);
        Result := FailureReceipt(Request, Failure, 0);
        Exit;
      end;
    end;
    State.Advance(wdsGeometryValidated);

    State.Advance(wdsStartDocRequested);
    try
      Native := JobSession.StartDocument(Request.CorrelationTag);
    except
      on E: Exception do
      begin
        Native := Default(TPrinterNativeResult);
        Native.Detail := E.Message;
      end;
    end;
    if not Native.Success then
    begin
      Failure := ClassifyNativeFailure(pfsStartDoc, Native.ErrorCode,
        Native.Detail);
      State.Fail(Failure);
      Result := FailureReceipt(Request, Failure, 0);
      Exit;
    end;
    ExternalJobID := JobSession.JobID;
    if ExternalJobID <= 0 then
    begin
      Failure := ClassifyNativeFailure(pfsStartDoc, 0,
        'StartDocument succeeded without a retained spool job identity.');
      State.Fail(Failure);
      Result := FailureReceipt(Request, Failure, 0);
      Exit;
    end;
    State.Advance(wdsDocumentStarted);

    try
      Native := JobSession.StartPage;
    except
      on E: Exception do
      begin
        Native := Default(TPrinterNativeResult);
        Native.Detail := E.Message;
      end;
    end;
    if not Native.Success then
    begin
      Failure := ClassifyNativeFailure(pfsStartPage, Native.ErrorCode,
        Native.Detail);
      State.Fail(Failure);
      Result := FailureReceipt(Request, Failure, ExternalJobID);
      Exit;
    end;
    State.Advance(wdsPageStarted);

    try
      Native := JobSession.DrawBitmap(Plan.DrawX, Plan.DrawY,
        Plan.SourceLeft, Plan.SourceTop, Plan.SourceWidth, Plan.SourceHeight,
        Request.ProofBytes);
    except
      on E: Exception do
      begin
        Native := Default(TPrinterNativeResult);
        Native.Detail := E.Message;
      end;
    end;
    if not Native.Success then
    begin
      Failure := ClassifyNativeFailure(pfsDrawBitmap, Native.ErrorCode,
        Native.Detail);
      State.Fail(Failure);
      Result := FailureReceipt(Request, Failure, ExternalJobID);
      Exit;
    end;
    State.Advance(wdsBitmapDrawn);

    try
      Native := JobSession.EndPage;
    except
      on E: Exception do
      begin
        Native := Default(TPrinterNativeResult);
        Native.Detail := E.Message;
      end;
    end;
    if not Native.Success then
    begin
      Failure := ClassifyNativeFailure(pfsEndPage, Native.ErrorCode,
        Native.Detail);
      State.Fail(Failure);
      Result := FailureReceipt(Request, Failure, ExternalJobID);
      Exit;
    end;
    State.Advance(wdsPageEnded);
    State.Advance(wdsEndDocRequested);

    try
      Native := JobSession.EndDocument;
    except
      on E: Exception do
      begin
        Native := Default(TPrinterNativeResult);
        Native.Detail := E.Message;
      end;
    end;
    if not Native.Success then
    begin
      Failure := ClassifyNativeFailure(pfsEndDocument, Native.ErrorCode,
        Native.Detail);
      State.Fail(Failure);
      Result := FailureReceipt(Request, Failure, ExternalJobID);
      Exit;
    end;
    State.Advance(wdsDocumentEnded);
    State.Advance(wdsAccepted);
    Result := AcceptedReceipt(Request, ExternalJobID,
      Int64(Length(Request.ProofBytes)),
      'Windows GDI document submitted to the spooler; physical output remains separate.');
  finally
    if JobSession <> nil then
    begin
      try
        if State.Stage <> wdsAccepted then JobSession.AbortDocument;
      except
        // Best-effort cleanup; the classified submission outcome is unchanged.
      end;
      JobSession := nil;
    end;
    State.Free;
  end;
end;

function TWindowsPrintBackend.Observe(const CorrelationTag: string;
  ExternalJobID: Int64): TPrinterObservation;
var
  Decision: TPrinterQualificationDecision;
  Query: TPrinterSpoolQueryResult;
begin
  Decision := Qualification;
  if Decision.State <> pqsReady then
  begin
    Result := NotReadyObservation(CorrelationTag, ExternalJobID, Decision.Code,
      Decision.Detail);
    Exit;
  end;
  if FApi = nil then
  begin
    Result := NotReadyObservation(CorrelationTag, ExternalJobID,
      'BACKEND_UNAVAILABLE', 'No Windows printer API boundary is available.');
    Exit;
  end;
  if (not SafeSpoolCorrelationTag(CorrelationTag)) or (ExternalJobID < 0) then
  begin
    Result := NotReadyObservation(CorrelationTag, ExternalJobID,
      'OBSERVATION_IDENTITY_INVALID',
      'Spool observation requires a safe correlation tag and nonnegative job identity.');
    Exit;
  end;
  try
    Query := FApi.QueryJobs(FProfile.QueueName, CorrelationTag, ExternalJobID);
  except
    on E: Exception do
    begin
      Query := Default(TPrinterSpoolQueryResult);
      Query.Success := False;
      Query.Detail := E.Message;
    end;
  end;
  Result := ObserveSpoolState(Query, FProfile.QueueName, CorrelationTag,
    ExternalJobID, FClock.NowUtc);
  Result.Detail := SanitizeFailureDetail(Result.Detail);
end;

function TWindowsPrintBackend.Cancel(
  const Request: TPrintCancellationRequest): TPrintCancellationResult;
var
  Decision: TPrinterQualificationDecision;
  Reason: string;
  Query: TPrinterSpoolQueryResult;
  Job: TSpoolJob;
  Native: TPrinterCancelNativeResult;
begin
  Result := Default(TPrintCancellationResult);
  Decision := Qualification;
  if Decision.State <> pqsReady then
  begin
    Result.Requested := False;
    Result.Accepted := False;
    Result.Detail := Decision.Code;
    if Trim(Decision.Detail) <> '' then
      Result.Detail := Decision.Code + ': ' + SanitizeFailureDetail(Decision.Detail);
    Exit;
  end;
  if FApi = nil then
  begin
    Result.Detail := 'BACKEND_UNAVAILABLE: no Windows printer API boundary is available.';
    Exit;
  end;
  Result.Detail := 'CANCELLATION_TARGET_NOT_VERIFIED';
  if not SafeSpoolCorrelationTag(Request.CorrelationTag) then
  begin
    Result.Detail := 'CANCELLATION_TARGET_NOT_VERIFIED: INVALID_CORRELATION_TAG';
    Exit;
  end;
  if (Request.ExternalJobID <= 0) or (Request.QueueName = '') then
  begin
    Result.Detail := 'CANCELLATION_TARGET_NOT_VERIFIED: INVALID_CANCELLATION_IDENTITY';
    Exit;
  end;
  if not SameText(Request.QueueName, FProfile.QueueName) then
  begin
    Result.Detail := 'CANCELLATION_TARGET_NOT_VERIFIED: QUEUE_MISMATCH';
    Exit;
  end;
  try
    Query := FApi.QueryJobs(Request.QueueName, Request.CorrelationTag,
      Request.ExternalJobID);
  except
    on E: Exception do
    begin
      Result.Detail := 'CANCELLATION_TARGET_NOT_VERIFIED: ' +
        SanitizeFailureDetail(E.Message);
      Exit;
    end;
  end;
  if not FindVerifiedSpoolJob(Query, Request.QueueName, Request.CorrelationTag,
    Request.ExternalJobID, Job) then
  begin
    Result.Detail := 'CANCELLATION_TARGET_NOT_VERIFIED: ' +
      'exact queue, job identity and document tag were not confirmed.';
    Exit;
  end;
  Reason := ValidateCancellationJob(Job, Request.QueueName,
    Request.CorrelationTag, Request.ExternalJobID);
  if Reason <> '' then
  begin
    Result.Detail := 'CANCELLATION_TARGET_NOT_VERIFIED: ' + Reason;
    Exit;
  end;
  try
    Native := FApi.CancelJob(Request.QueueName, Request.ExternalJobID,
      Request.CorrelationTag);
  except
    on E: Exception do
    begin
      Result.Requested := True;
      Result.Accepted := False;
      Result.Detail := 'CANCELLATION_EXCEPTION: ' + SanitizeFailureDetail(E.Message) +
        '; best-effort spool request; acceptance and physical outcome remain separate.';
      Exit;
    end;
  end;
  Result.Requested := Native.Requested;
  Result.Accepted := Native.Accepted;
  Result.Detail := Native.Detail;
  if Result.Detail = '' then
    Result.Detail := 'Best-effort spool cancellation request.';
  Result.Detail := SanitizeFailureDetail(Result.Detail) +
    ' Spool cancellation is best effort and never rewrites acceptance or physical outcome.';
end;

end.

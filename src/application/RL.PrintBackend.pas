unit RL.PrintBackend;

interface

uses
  System.SysUtils,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.SlipBitmap;

type
  EPrintBackendError = class(Exception);

  TPrinterAvailability = (
    paAvailable,
    paOffline,
    paQueuePaused,
    paPaperExhausted,
    paRibbonExhausted,
    paHeadOpen,
    paBusy,
    paInvalidMedia,
    paInvalidProfile,
    paUnsupportedResolution,
    paDisconnected,
    paSpoolerUnavailable
  );

  TPrinterCapabilitySnapshot = record
    ProfileID: Int64;
    ProfileRevision: Integer;
    Backend, QueueName, Model, Media, ThermalMode: string;
    WidthUm, HeightUm, GapUm: Integer;
    DotsPerMmX, DotsPerMmY: Double;
    Orientation: Integer;
    Availability: TPrinterAvailability;
    Available: Boolean;
    CapturedUtc: TDateTime;
    Detail: string;
  end;

  TPrintSubmissionState = (
    pssRejectedBeforeAcceptance,
    pssAccepted,
    pssPartialSubmission,
    pssTimeout,
    pssUnknown,
    pssCancelledBeforeAcceptance,
    pssCancelledAfterAcceptance
  );

  TPrintSubmissionRequest = record
    LogicalJobID, AttemptID, DispatchID, LabelID: Int64;
    CopyNumber: Integer;
    CorrelationTag: string;
    ProofSHA256: string;
    ProofBytes: TBytes;
    Geometry: TSlipGeometry;
    ProfileID: Int64;
    ProfileRevision: Integer;
    Backend, QueueName, Media, ThermalMode: string;
  end;

  TPrintSubmissionReceipt = record
    State: TPrintSubmissionState;
    AcceptedExternally: Boolean;
    CallOccurred: Boolean;
    ExternalJobID: Int64;
    BytesAccepted: Int64;
    SubmittedUtc: TDateTime;
    CorrelationTag, QueueName, Detail: string;
  end;

  TPrinterObservationKind = (
    pokAbsent,
    pokPresent,
    pokCompletedSpool,
    pokCancelledSpool,
    pokUnknown,
    pokError
  );

  TPrinterObservation = record
    Kind: TPrinterObservationKind;
    ExternalJobID: Int64;
    CorrelationTag, QueueName, Detail: string;
    ObservedUtc: TDateTime;
  end;

  TPrintCancellationRequest = record
    ExternalJobID: Int64;
    CorrelationTag, QueueName: string;
  end;

  TPrintCancellationResult = record
    Requested, Accepted: Boolean;
    Detail: string;
  end;

  IPrinterClock = interface
    ['{4E235E11-5D8A-4AB4-BDD6-561D8D5B9D31}']
    function NowUtc: TDateTime;
  end;

  IPrinterBackend = interface
    ['{66D9EAF9-7B12-4D4D-9F16-0B8E4C1565C2}']
    function Capabilities(const Request: TPrintSubmissionRequest): TPrinterCapabilitySnapshot;
    function Submit(const Request: TPrintSubmissionRequest): TPrintSubmissionReceipt;
    function Observe(const CorrelationTag: string; ExternalJobID: Int64): TPrinterObservation;
    function Cancel(const Request: TPrintCancellationRequest): TPrintCancellationResult;
  end;

function PrinterAvailabilityCode(Availability: TPrinterAvailability): string;
function PrintSubmissionStateCode(State: TPrintSubmissionState): string;
procedure ValidatePrintSubmissionRequest(const Request: TPrintSubmissionRequest);
function CapabilityMatchesRequest(const Snapshot: TPrinterCapabilitySnapshot;
  const Request: TPrintSubmissionRequest): Boolean;
function CapabilityMismatchReason(const Snapshot: TPrinterCapabilitySnapshot;
  const Request: TPrintSubmissionRequest): string;
function SubmissionIsSafeFailure(const Receipt: TPrintSubmissionReceipt): Boolean;
function SubmissionMayHaveExternalOutput(const Receipt: TPrintSubmissionReceipt): Boolean;
function SubmissionIsAccepted(const Receipt: TPrintSubmissionReceipt): Boolean;

implementation

function PrinterAvailabilityCode(Availability: TPrinterAvailability): string;
const
  Codes: array[TPrinterAvailability] of string = (
    'AVAILABLE', 'OFFLINE', 'QUEUE_PAUSED', 'PAPER_EXHAUSTED',
    'RIBBON_EXHAUSTED', 'HEAD_OPEN', 'BUSY', 'INVALID_MEDIA',
    'INVALID_PROFILE', 'UNSUPPORTED_RESOLUTION', 'DISCONNECTED',
    'SPOOLER_UNAVAILABLE'
  );
begin
  Result := Codes[Availability];
end;

function PrintSubmissionStateCode(State: TPrintSubmissionState): string;
const
  Codes: array[TPrintSubmissionState] of string = (
    'REJECTED_BEFORE_ACCEPTANCE', 'ACCEPTED', 'PARTIAL_SUBMISSION',
    'TIMEOUT', 'UNKNOWN', 'CANCELLED_BEFORE_ACCEPTANCE',
    'CANCELLED_AFTER_ACCEPTANCE'
  );
begin
  Result := Codes[State];
end;

function ValidIdentity(Value: Int64): Boolean;
begin
  Result := Value > 0;
end;

function ValidTag(const Value: string): Boolean;
var
  C: Char;
begin
  if (Value = '') or (Length(Value) > 160) then Exit(False);
  for C in Value do
    if not CharInSet(C, ['0'..'9', 'A'..'Z', 'a'..'z', '-', '_', ':']) then Exit(False);
  Result := True;
end;

procedure ValidatePrintSubmissionRequest(const Request: TPrintSubmissionRequest);
begin
  if not ValidIdentity(Request.LogicalJobID) or not ValidIdentity(Request.AttemptID) or
     not ValidIdentity(Request.DispatchID) or not ValidIdentity(Request.LabelID) or
     (Request.CopyNumber < 1) then
    raise EPrintBackendError.Create('Print submission identity is invalid.');
  if not ValidTag(Request.CorrelationTag) then
    raise EPrintBackendError.Create('Print document correlation tag is invalid.');
  if not IsSHA256(Request.ProofSHA256) then
    raise EPrintBackendError.Create('Print proof checksum is invalid.');
  if (Length(Request.ProofBytes) = 0) or
     (SHA256Bytes(Request.ProofBytes) <> Request.ProofSHA256) then
    raise EPrintBackendError.Create('Print proof bytes do not match the immutable proof checksum.');
  try
    ValidateMonochromeProof(Request.Geometry, Request.ProofBytes);
  except
    on E: Exception do
      raise EPrintBackendError.Create('Immutable bitmap validation failed.');
  end;
  if not ValidIdentity(Request.ProfileID) or (Request.ProfileRevision < 1) then
    raise EPrintBackendError.Create('Printer profile identity is invalid.');
  if (Request.Backend = '') or (Request.QueueName = '') or
     (Request.Media = '') or (Request.ThermalMode = '') then
    raise EPrintBackendError.Create('Printer binding is incomplete.');
end;

function CapabilityMismatchReason(const Snapshot: TPrinterCapabilitySnapshot;
  const Request: TPrintSubmissionRequest): string;
var
  StockWidthUm, StockHeightUm: Integer;
begin
  Result := '';
  StockSizeUm(Request.Geometry, StockWidthUm, StockHeightUm);
  if not Snapshot.Available or (Snapshot.Availability <> paAvailable) then
    Result := PrinterAvailabilityCode(Snapshot.Availability)
  else if (Snapshot.ProfileID <> Request.ProfileID) or
          (Snapshot.ProfileRevision <> Request.ProfileRevision) then
    Result := 'PROFILE_ID_OR_REVISION'
  else if Snapshot.Backend <> Request.Backend then
    Result := 'BACKEND'
  else if Snapshot.QueueName <> Request.QueueName then
    Result := 'QUEUE'
  else if Snapshot.Media <> Request.Media then
    Result := 'MEDIA'
  else if Snapshot.ThermalMode <> Request.ThermalMode then
    Result := 'THERMAL_MODE'
  else if (Snapshot.WidthUm <> StockWidthUm) or
          (Snapshot.HeightUm <> StockHeightUm) then
    Result := 'STOCK_GEOMETRY'
  else if (Snapshot.DotsPerMmX <> Request.Geometry.PhysicalDotsPerMmX) or
          (Snapshot.DotsPerMmY <> Request.Geometry.PhysicalDotsPerMmY) then
    Result := 'RESOLUTION'
  else if Snapshot.Orientation <> Request.Geometry.Orientation then
    Result := 'ORIENTATION';
end;

function CapabilityMatchesRequest(const Snapshot: TPrinterCapabilitySnapshot;
  const Request: TPrintSubmissionRequest): Boolean;
begin
  Result := CapabilityMismatchReason(Snapshot, Request) = '';
end;

function SubmissionIsAccepted(const Receipt: TPrintSubmissionReceipt): Boolean;
begin
  Result := Receipt.AcceptedExternally and (Receipt.State = pssAccepted);
end;

function SubmissionMayHaveExternalOutput(const Receipt: TPrintSubmissionReceipt): Boolean;
begin
  Result := Receipt.AcceptedExternally or
    (Receipt.State in [pssAccepted, pssPartialSubmission, pssTimeout, pssUnknown,
      pssCancelledAfterAcceptance]);
end;

function SubmissionIsSafeFailure(const Receipt: TPrintSubmissionReceipt): Boolean;
begin
  Result := (not Receipt.AcceptedExternally) and
    (not SubmissionMayHaveExternalOutput(Receipt)) and
    (Receipt.State in [pssRejectedBeforeAcceptance, pssCancelledBeforeAcceptance]);
end;

end.

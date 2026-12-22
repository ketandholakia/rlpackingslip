unit RL.PrinterFailure;

interface

uses
  System.SysUtils,
  RL.PrintBackend,
  RL.PrinterPlatform,
  RL.PrinterProfile;

type
  TPrinterFailureStage = (
    pfsConfiguration,
    pfsDiscovery,
    pfsQueueStatus,
    pfsDevMode,
    pfsDeviceContext,
    pfsGeometry,
    pfsBeforeStartDoc,
    pfsStartDoc,
    pfsStartPage,
    pfsDrawBitmap,
    pfsEndPage,
    pfsEndDocument,
    pfsObservation,
    pfsCancellation,
    pfsResource
  );

  TPrinterFailureClass = (
    pfcNone,
    pfcConfiguration,
    pfcQualification,
    pfcQueueUnavailable,
    pfcQueuePaused,
    pfcPrinterOffline,
    pfcPaperOut,
    pfcRibbonOut,
    pfcHeadOpen,
    pfcPrinterBusy,
    pfcInvalidMedia,
    pfcUnsupportedResolution,
    pfcDiscovery,
    pfcDevMode,
    pfcDeviceContext,
    pfcGeometry,
    pfcBitmap,
    pfcSubmissionBeforeBoundary,
    pfcSubmissionAfterBoundary,
    pfcObservation,
    pfcCancellation,
    pfcResource,
    pfcNativeError
  );

  TPrinterFailureInfo = record
    FailureClass: TPrinterFailureClass;
    Code, Detail: string;
    SafeBeforeAcceptance, SpoolBoundaryCrossed: Boolean;
    Availability: TPrinterAvailability;
  end;

function PrinterFailureClassCode(Value: TPrinterFailureClass): string;
function PrinterFailureStageCode(Stage: TPrinterFailureStage): string;
function SanitizeFailureDetail(const Detail: string): string;
function FailureStageCrossesSpoolBoundary(Stage: TPrinterFailureStage): Boolean;
function ClassifyNativeFailure(Stage: TPrinterFailureStage; ErrorCode: Cardinal;
  const Detail: string): TPrinterFailureInfo;
function ClassifyAvailabilityFailure(Availability: TPrinterAvailability;
  const Detail: string): TPrinterFailureInfo;
function ClassifyGeometryFailure(const ReasonCode, Detail: string):
  TPrinterFailureInfo;
function ClassifyDiscoveryFailure(const ReasonCode, Detail: string):
  TPrinterFailureInfo;
function ClassifyObservationFailure(Success: Boolean; ErrorCode: Cardinal;
  const Detail: string): TPrinterFailureInfo;

implementation

function PrinterFailureClassCode(Value: TPrinterFailureClass): string;
const
  Codes: array[TPrinterFailureClass] of string = (
    'NONE', 'CONFIGURATION', 'QUALIFICATION', 'QUEUE_UNAVAILABLE',
    'QUEUE_PAUSED', 'PRINTER_OFFLINE', 'PAPER_OUT', 'RIBBON_OUT', 'HEAD_OPEN',
    'PRINTER_BUSY', 'INVALID_MEDIA', 'UNSUPPORTED_RESOLUTION', 'DISCOVERY',
    'DEVMODE', 'DEVICE_CONTEXT', 'GEOMETRY', 'BITMAP',
    'SUBMISSION_BEFORE_BOUNDARY', 'SUBMISSION_AFTER_BOUNDARY', 'OBSERVATION',
    'CANCELLATION', 'RESOURCE', 'NATIVE_ERROR'
  );
begin
  Result := Codes[Value];
end;

function PrinterFailureStageCode(Stage: TPrinterFailureStage): string;
const
  Codes: array[TPrinterFailureStage] of string = (
    'CONFIGURATION', 'DISCOVERY', 'QUEUE_STATUS', 'DEVMODE', 'DEVICE_CONTEXT',
    'GEOMETRY', 'BEFORE_START_DOC', 'START_DOC', 'START_PAGE', 'DRAW_BITMAP',
    'END_PAGE', 'END_DOC', 'OBSERVATION', 'CANCELLATION', 'RESOURCE'
  );
begin
  Result := Codes[Stage];
end;

function SanitizeFailureDetail(const Detail: string): string;
const
  MaxDetail = 300;
var
  C: Char;
begin
  Result := '';
  for C in Trim(Detail) do
  begin
    if Ord(C) < 32 then
    begin
      if Length(Result) < MaxDetail then Result := Result + ' ';
    end
    else if Length(Result) < MaxDetail then
      Result := Result + C;
  end;
  Result := Trim(Result);
end;

function FailureStageCrossesSpoolBoundary(Stage: TPrinterFailureStage): Boolean;
begin
  Result := Stage in [pfsStartDoc, pfsStartPage, pfsDrawBitmap, pfsEndPage,
    pfsEndDocument];
end;

function ClassForStage(Stage: TPrinterFailureStage): TPrinterFailureClass;
begin
  case Stage of
    pfsConfiguration: Result := pfcConfiguration;
    pfsDiscovery: Result := pfcDiscovery;
    pfsQueueStatus: Result := pfcQueueUnavailable;
    pfsDevMode: Result := pfcDevMode;
    pfsDeviceContext: Result := pfcDeviceContext;
    pfsGeometry: Result := pfcGeometry;
    pfsBeforeStartDoc: Result := pfcSubmissionBeforeBoundary;
    pfsStartDoc, pfsStartPage, pfsDrawBitmap, pfsEndPage, pfsEndDocument:
      Result := pfcSubmissionAfterBoundary;
    pfsObservation: Result := pfcObservation;
    pfsCancellation: Result := pfcCancellation;
    pfsResource: Result := pfcResource;
  else
    Result := pfcNativeError;
  end;
end;

function ClassifyNativeFailure(Stage: TPrinterFailureStage; ErrorCode: Cardinal;
  const Detail: string): TPrinterFailureInfo;
begin
  Result := Default(TPrinterFailureInfo);
  Result.FailureClass := ClassForStage(Stage);
  if ErrorCode <> 0 then
    Result.Code := 'NATIVE_' + IntToStr(ErrorCode)
  else
    Result.Code := PrinterFailureClassCode(Result.FailureClass);
  Result.Detail := SanitizeFailureDetail(Detail);
  if Result.Detail = '' then
    Result.Detail := PrinterFailureStageCode(Stage);
  Result.SpoolBoundaryCrossed := FailureStageCrossesSpoolBoundary(Stage);
  Result.SafeBeforeAcceptance := not Result.SpoolBoundaryCrossed;
  Result.Availability := paAvailable;
end;

function ClassifyAvailabilityFailure(Availability: TPrinterAvailability;
  const Detail: string): TPrinterFailureInfo;
begin
  Result := Default(TPrinterFailureInfo);
  Result.Availability := Availability;
  Result.Code := PrinterAvailabilityCode(Availability);
  Result.Detail := SanitizeFailureDetail(Detail);
  if Result.Detail = '' then Result.Detail := Result.Code;
  Result.SafeBeforeAcceptance := True;
  Result.SpoolBoundaryCrossed := False;
  case Availability of
    paQueuePaused: Result.FailureClass := pfcQueuePaused;
    paPaperExhausted: Result.FailureClass := pfcPaperOut;
    paRibbonExhausted: Result.FailureClass := pfcRibbonOut;
    paHeadOpen: Result.FailureClass := pfcHeadOpen;
    paBusy: Result.FailureClass := pfcPrinterBusy;
    paInvalidMedia: Result.FailureClass := pfcInvalidMedia;
    paUnsupportedResolution: Result.FailureClass := pfcUnsupportedResolution;
    paOffline: Result.FailureClass := pfcPrinterOffline;
    paInvalidProfile: Result.FailureClass := pfcQualification;
    paDisconnected, paSpoolerUnavailable: Result.FailureClass := pfcQueueUnavailable;
  else
    Result.FailureClass := pfcNone;
  end;
end;

function ClassifyGeometryFailure(const ReasonCode, Detail: string):
  TPrinterFailureInfo;
begin
  Result := Default(TPrinterFailureInfo);
  Result.FailureClass := pfcGeometry;
  Result.Code := ReasonCode;
  if Result.Code = '' then Result.Code := 'GEOMETRY_INVALID';
  if Pos('BITMAP', Result.Code) > 0 then Result.FailureClass := pfcBitmap;
  if Pos('DEVMODE', Result.Code) > 0 then Result.FailureClass := pfcDevMode;
  Result.Detail := SanitizeFailureDetail(Detail);
  if Result.Detail = '' then Result.Detail := Result.Code;
  Result.SafeBeforeAcceptance := True;
  Result.SpoolBoundaryCrossed := False;
  Result.Availability := paAvailable;
end;

function ClassifyDiscoveryFailure(const ReasonCode, Detail: string):
  TPrinterFailureInfo;
begin
  Result := Default(TPrinterFailureInfo);
  Result.FailureClass := pfcDiscovery;
  Result.Code := ReasonCode;
  if Result.Code = '' then Result.Code := 'DISCOVERY_FAILED';
  if Pos('RESOLUTION', Result.Code) > 0 then
    Result.FailureClass := pfcUnsupportedResolution
  else if Pos('MEDIA', Result.Code) > 0 then
    Result.FailureClass := pfcInvalidMedia;
  Result.Detail := SanitizeFailureDetail(Detail);
  if Result.Detail = '' then Result.Detail := Result.Code;
  Result.SafeBeforeAcceptance := True;
  Result.SpoolBoundaryCrossed := False;
  Result.Availability := paAvailable;
end;

function ClassifyObservationFailure(Success: Boolean; ErrorCode: Cardinal;
  const Detail: string): TPrinterFailureInfo;
begin
  Result := Default(TPrinterFailureInfo);
  Result.FailureClass := pfcObservation;
  if Success then
  begin
    Result.Code := 'OBSERVATION_OK';
    Result.SafeBeforeAcceptance := True;
  end
  else
  begin
    if ErrorCode <> 0 then Result.Code := 'NATIVE_' + IntToStr(ErrorCode)
    else Result.Code := 'OBSERVATION_UNAVAILABLE';
    Result.SafeBeforeAcceptance := False;
  end;
  Result.Detail := SanitizeFailureDetail(Detail);
  if Result.Detail = '' then Result.Detail := Result.Code;
  Result.SpoolBoundaryCrossed := False;
  Result.Availability := paAvailable;
end;

end.


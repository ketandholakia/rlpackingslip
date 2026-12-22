unit RL.PrinterSubmission;

interface

uses
  System.SysUtils,
  RL.PrintBackend,
  RL.PrinterFailure;

type
  EPrinterSubmissionStateError = class(Exception);

  TWindowsDocumentStage = (
    wdsCreated,
    wdsPreflightValidated,
    wdsDevModePrepared,
    wdsDeviceContextOpened,
    wdsGeometryValidated,
    wdsStartDocRequested,
    wdsDocumentStarted,
    wdsPageStarted,
    wdsBitmapDrawn,
    wdsPageEnded,
    wdsEndDocRequested,
    wdsDocumentEnded,
    wdsAccepted,
    wdsRejectedBeforeAcceptance,
    wdsIndeterminate
  );

  TWindowsDocumentStateMachine = class
  private
    FStage: TWindowsDocumentStage;
    FSpoolBoundaryCrossed: Boolean;
    FTerminal: Boolean;
    function NextStageAllowed(FromStage, ToStage: TWindowsDocumentStage): Boolean;
  public
    constructor Create;
    function CanAdvanceTo(ToStage: TWindowsDocumentStage): Boolean;
    procedure Advance(ToStage: TWindowsDocumentStage);
    procedure Fail(const Failure: TPrinterFailureInfo);
    procedure MarkSpoolBoundaryCrossed;
    property Stage: TWindowsDocumentStage read FStage;
    property SpoolBoundaryCrossed: Boolean read FSpoolBoundaryCrossed;
    property Terminal: Boolean read FTerminal;
  end;

function DocumentStageCode(Stage: TWindowsDocumentStage): string;
function SubmissionStateForStage(Stage: TWindowsDocumentStage):
  TPrintSubmissionState;
function SubmissionStateForFailure(const Failure: TPrinterFailureInfo):
  TPrintSubmissionState;

implementation

function DocumentStageCode(Stage: TWindowsDocumentStage): string;
const
  Codes: array[TWindowsDocumentStage] of string = (
    'CREATED', 'PREFLIGHT_VALIDATED', 'DEVMODE_PREPARED',
    'DEVICE_CONTEXT_OPENED', 'GEOMETRY_VALIDATED', 'START_DOC_REQUESTED',
    'DOCUMENT_STARTED', 'PAGE_STARTED', 'BITMAP_DRAWN', 'PAGE_ENDED',
    'END_DOC_REQUESTED', 'DOCUMENT_ENDED', 'ACCEPTED',
    'REJECTED_BEFORE_ACCEPTANCE', 'INDETERMINATE'
  );
begin
  Result := Codes[Stage];
end;

function SubmissionStateForStage(Stage: TWindowsDocumentStage):
  TPrintSubmissionState;
begin
  case Stage of
    wdsAccepted: Result := pssAccepted;
    wdsRejectedBeforeAcceptance: Result := pssRejectedBeforeAcceptance;
    wdsIndeterminate: Result := pssUnknown;
  else
    Result := pssRejectedBeforeAcceptance;
  end;
end;

function SubmissionStateForFailure(const Failure: TPrinterFailureInfo):
  TPrintSubmissionState;
begin
  if Failure.SafeBeforeAcceptance and not Failure.SpoolBoundaryCrossed then
    Result := pssRejectedBeforeAcceptance
  else
    Result := pssUnknown;
end;

constructor TWindowsDocumentStateMachine.Create;
begin
  inherited Create;
  FStage := wdsCreated;
  FSpoolBoundaryCrossed := False;
  FTerminal := False;
end;

function TWindowsDocumentStateMachine.NextStageAllowed(FromStage,
  ToStage: TWindowsDocumentStage): Boolean;
begin
  case FromStage of
    wdsCreated: Result := ToStage = wdsPreflightValidated;
    wdsPreflightValidated: Result := ToStage = wdsDevModePrepared;
    wdsDevModePrepared: Result := ToStage = wdsDeviceContextOpened;
    wdsDeviceContextOpened: Result := ToStage = wdsGeometryValidated;
    wdsGeometryValidated: Result := ToStage = wdsStartDocRequested;
    wdsStartDocRequested: Result := ToStage = wdsDocumentStarted;
    wdsDocumentStarted: Result := ToStage = wdsPageStarted;
    wdsPageStarted: Result := ToStage = wdsBitmapDrawn;
    wdsBitmapDrawn: Result := ToStage = wdsPageEnded;
    wdsPageEnded: Result := ToStage = wdsEndDocRequested;
    wdsEndDocRequested: Result := ToStage = wdsDocumentEnded;
    wdsDocumentEnded: Result := ToStage = wdsAccepted;
  else
    Result := False;
  end;
end;

function TWindowsDocumentStateMachine.CanAdvanceTo(
  ToStage: TWindowsDocumentStage): Boolean;
begin
  Result := (not FTerminal) and NextStageAllowed(FStage, ToStage);
end;

procedure TWindowsDocumentStateMachine.Advance(ToStage: TWindowsDocumentStage);
begin
  if FTerminal then
    raise EPrinterSubmissionStateError.Create('Document state machine is terminal.');
  if not NextStageAllowed(FStage, ToStage) then
    raise EPrinterSubmissionStateError.CreateFmt(
      'Invalid document transition from %s to %s.',
      [DocumentStageCode(FStage), DocumentStageCode(ToStage)]);
  FStage := ToStage;
  if FStage = wdsStartDocRequested then
    FSpoolBoundaryCrossed := True;
  if FStage = wdsAccepted then
    FTerminal := True;
end;

procedure TWindowsDocumentStateMachine.MarkSpoolBoundaryCrossed;
begin
  FSpoolBoundaryCrossed := True;
end;

procedure TWindowsDocumentStateMachine.Fail(
  const Failure: TPrinterFailureInfo);
begin
  if FTerminal then Exit;
  if FSpoolBoundaryCrossed or Failure.SpoolBoundaryCrossed or
     (not Failure.SafeBeforeAcceptance) then
    FStage := wdsIndeterminate
  else
    FStage := wdsRejectedBeforeAcceptance;
  if (FStage = wdsIndeterminate) then FSpoolBoundaryCrossed := True;
  FTerminal := True;
end;

end.

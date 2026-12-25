unit RL.PrintCenterController;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  RL.DispatchWorkflow,
  RL.IssuedLabelCatalog,
  RL.PrintQueue,
  RL.PrintRequestTypes,
  RL.PrintRequests,
  RL.PrintCenterModels,
  RL.PhysicalTestMode;

type
  TPrintCenterDispatchSnapshot = record
    Outcome: TPrintCenterOutcome;
    Detail: string;
    DispatchUUID: TGUID;
    Header: TPrintCenterDispatchHeader;
    Rows: TArray<TIssuedLabelRow>;
    Proofs: TArray<TPrintCenterProofPreview>;
    BindingHash: string;
    BindingInfo: TPrintBinding;
  end;

  TPrintCenterController = class
  private
    FWorkflow: TDispatchWorkflowService;
    FCatalog: IIssuedLabelCatalog;
    FRequests: TPrintRequestService;
    FBindingReader: IPrintCenterBindingReader;
    FBinding: TPrintCenterApprovedBinding;
    FBindings: TArray<TPrintCenterBindingRecord>;
    FPolicy: TPrintCenterProductionPolicy;
    FAuth: TPrintCenterAuthorization;
    FGeneration: Int64;
    FCurrentUUID: TGUID;
    FHeader: TPrintCenterDispatchHeader;
    FCatalogRows: TArray<TIssuedLabelRow>;
    FBoxRows: TArray<TPrintCenterBoxRow>;
    FProductRows: TArray<TPrintCenterProductRow>;
    FMetadata: TDictionary<Int64, TPrintCenterProofPreview>;
    FPreviewCache: TDictionary<Int64, TPrintCenterProofPreview>;
    FPreviewOrder: TList<Int64>;
    FSelectedLabels: TArray<Int64>;
    FNavigationLabels: TArray<Int64>;
    FCurrentPreview: TPrintCenterProofPreview;
    FCurrentPreviewLabelID: Int64;
    FCopies: Integer;
    FCopiesConfirmed: Boolean;
    FBindingHash: string;
    FBindingInfo: TPrintBinding;
    FWarnings: TArray<string>;
    FLastOutcome: TPrintCenterOutcome;
    FLastDetail: string;
    FSubmitting, FRecoveryRequired: Boolean;
    FPreparedUUID: TGUID;
    FPrepared: Boolean;
    FPreparedLabelCount: Integer;
    FPhysicalTestGate: IPhysicalTestGate;
    FLastResult: TPrintResult;
    function GetTestModeActive: Boolean;
    function GetTestModeNotice: string;
    function CheckPhysicalTestSubmission(LabelCount: Integer;
      const RequestUUID: string = ''): Boolean;
    procedure AddWarning(const Text: string);
    function MapOutcome(Outcome: TPrintOutcome): TPrintCenterOutcome;
    function FindRowIndexByLabel(LabelID: Int64): Integer;
    function FindRowIndexByItemBox(ItemID: Int64; BoxID: Int64): Integer;
    function FindRowIndexByItemNumber(ItemID: Int64; BoxNumber: Integer): Integer;
    function IsSelectedLabel(LabelID: Int64): Boolean;
    function SelectedRows: TArray<TIssuedLabelRow>;
    procedure RebuildProducts;
    procedure RebuildBoxes;
    procedure RebuildNavigation;
    procedure ClearPreviewCache;
    procedure ClearDispatchState;
    function BuildPreview(const Row: TIssuedLabelRow;
      const Snapshot: TIssuedSlipSnapshot; const Binding: TPrintBinding;
      IncludeBitmap: Boolean): TPrintCenterProofPreview;
    function ResolveSelectedSpec(const Spec: TPrintSelectionSpec;
      out Selections: TArray<TPrintSelection>): TPrintCenterOutcome;
    function BuildSelectedSpec(const Confirmed: Boolean;
      out Spec: TPrintSelectionSpec): Boolean;
    procedure SetSelectedLabels(const Labels: TArray<Int64>);
    function ReplaceSelection(const Candidate: TArray<Int64>): TPrintCenterOutcome;
    function TrimReason(const Text: string): string;
    function BindingMatchesDispatch: Boolean;
    procedure InvalidatePreparedForRecovery;
  public
    constructor Create(const Workflow: TDispatchWorkflowService;
      const Catalog: IIssuedLabelCatalog; const Requests: TPrintRequestService;
      const Authorization: TPrintCenterAuthorization;
      const Policy: TPrintCenterProductionPolicy;
      const BindingReader: IPrintCenterBindingReader = nil;
      const PhysicalTestGate: IPhysicalTestGate = nil);
    destructor Destroy; override;
    procedure ApplyAuthorization(const Auth: TPrintCenterAuthorization);
    function BeginRequest: Int64;
    procedure CancelRequests;
    function IsCurrentRequest(Token: Int64): Boolean;
    function SearchDispatches(const Criteria: TDispatchSearchCriteria;
      IncludeHistory: Boolean; out Rows: TArray<TDispatchListRow>): TPrintCenterOutcome;
    function ReadDispatchSnapshot(const DispatchUUID: TGUID):
      TPrintCenterDispatchSnapshot;
    function ApplyDispatchSnapshot(Token: Int64;
      const Snapshot: TPrintCenterDispatchSnapshot): TPrintCenterOutcome;
    function LoadDispatch(const DispatchUUID: TGUID): TPrintCenterOutcome;
    function LoadCurrentDispatch: TPrintCenterOutcome;
    function SetApprovedBinding(const Binding: TPrintCenterApprovedBinding):
      TPrintCenterOutcome;
    function RefreshBindings(IncludeInactive: Boolean; const AfterHash: string;
      MaxRows: Integer): TPrintCenterBindingOutcome;
    function SelectBinding(const BindingHash: string): TPrintCenterOutcome;
    function RevalidateSelectedBinding: TPrintCenterOutcome;
    function SelectAll: TPrintCenterOutcome;
    procedure ClearSelection;
    function SetItemSelected(ItemID: Int64; Selected: Boolean): TPrintCenterOutcome;
    function SetProductSelected(ProductID: Int64; Selected: Boolean): TPrintCenterOutcome;
    function SetBoxSelected(ItemID, BoxID: Int64; Selected: Boolean):
      TPrintCenterOutcome;
    function SelectBoxRange(ItemID: Int64; FirstBox, LastBox: Integer):
      TPrintCenterOutcome;
    function SetCopies(Copies: Int64): TPrintCenterOutcome;
    function ConfirmAdditionalCopies(Confirmed: Boolean): TPrintCenterOutcome;
    function ReadProofPreview(const Row: TIssuedLabelRow): TPrintCenterProofPreview;
    function ReadProofPreviewByLabel(LabelID: Int64): TPrintCenterProofPreview;
    function ReadProofPreviewByItemBox(ItemID: Int64; BoxNumber: Integer):
      TPrintCenterProofPreview;
    function NavigationLabelAt(Index: Integer): Int64;
    function ApplyProofPreview(Token: Int64;
      const Preview: TPrintCenterProofPreview): TPrintCenterOutcome;
    function LoadPreviewLabel(LabelID: Int64): TPrintCenterOutcome;
    function PreviewByItemBox(ItemID: Int64; BoxNumber: Integer): TPrintCenterOutcome;
    function PreviewFirst: TPrintCenterOutcome;
    function PreviewLast: TPrintCenterOutcome;
    function PreviewPrevious: TPrintCenterOutcome;
    function PreviewNext: TPrintCenterOutcome;
    function BuildSummary(out Summary: TPrintCenterPrintSummary): TPrintCenterOutcome;
    function BuildConfirmation(out Confirmation: TPrintCenterConfirmation):
      TPrintCenterOutcome;
    function BuildAgentStatus: TPrintCenterAgentStatus;
    function SubmitSelected(ExplicitConfirmation: Boolean): TPrintResult;
    function SubmitPrepared: TPrintResult;
    function PrepareReplacement(const Category, Reason, Evidence: string;
      const PriorAttempts: TArray<TPrintSelection>; ExplicitlyConfirmed: Boolean):
      TPrintResult;
    function RecoverPending: TPrintResult;
    function ReleasePreviewResources: TPrintCenterOutcome;
    property CurrentDispatch: TGUID read FCurrentUUID;
    property Header: TPrintCenterDispatchHeader read FHeader;
    property Products: TArray<TPrintCenterProductRow> read FProductRows;
    property Boxes: TArray<TPrintCenterBoxRow> read FBoxRows;
    function GetSelectedCount: Integer;
    property SelectedLabelCount: Integer read GetSelectedCount;
    property SelectedLabels: TArray<Int64> read FSelectedLabels;
    property Copies: Integer read FCopies;
    property CopiesConfirmed: Boolean read FCopiesConfirmed;
    property Warnings: TArray<string> read FWarnings;
    property LastOutcome: TPrintCenterOutcome read FLastOutcome;
    property LastDetail: string read FLastDetail;
    property Binding: TPrintCenterApprovedBinding read FBinding;
    property Bindings: TArray<TPrintCenterBindingRecord> read FBindings;
    function GetBindingReaderAvailable: Boolean;
    property BindingReaderAvailable: Boolean read GetBindingReaderAvailable;
    property Policy: TPrintCenterProductionPolicy read FPolicy;
    property TestModeActive: Boolean read GetTestModeActive;
    property TestModeNotice: string read GetTestModeNotice;
    property Authorization: TPrintCenterAuthorization read FAuth;
    property RecoveryRequired: Boolean read FRecoveryRequired;
    property Submitting: Boolean read FSubmitting;
    property PreparedUUID: TGUID read FPreparedUUID;
    property CurrentPreview: TPrintCenterProofPreview read FCurrentPreview;
    property CurrentPreviewLabelID: Int64 read FCurrentPreviewLabelID;
    function GetNavigationCount: Integer;
    property NavigationCount: Integer read GetNavigationCount;
    function GetCachedPreviewCount: Integer;
    property CachedPreviewCount: Integer read GetCachedPreviewCount;
  end;

implementation

uses
  RL.PrintSelection,
  RL.PrintProofValidation,
  RL.DispatchDrafts,
  RL.FixedSlipModel,
  RL.SlipRender;

function ContainsLabelInArray(const Values: TArray<Int64>; Value: Int64): Boolean; forward;
function FindArrayValue(const Values: TArray<Int64>; Value: Int64): Integer; forward;

function SameCenterAuthorization(const Left, Right: TPrintCenterAuthorization): Boolean;
begin
  Result :=
    (Left.RoleName = Right.RoleName) and
    (Left.IsSupervisor = Right.IsSupervisor) and
    (Left.CanSearch = Right.CanSearch) and
    (Left.CanSelect = Right.CanSelect) and
    (Left.CanPreview = Right.CanPreview) and
    (Left.CanPrepare = Right.CanPrepare) and
    (Left.CanSubmit = Right.CanSubmit) and
    (Left.CanCancel = Right.CanCancel) and
    (Left.CanReconcile = Right.CanReconcile) and
    (Left.CanReissue = Right.CanReissue) and
    (Left.CanResolveJournal = Right.CanResolveJournal) and
    (Left.CanObservePhysical = Right.CanObservePhysical);
end;

function ValidCenterText(const Value: string; Limit: Integer): Boolean;
begin
  Result := (Trim(Value) <> '') and (Length(Value) <= Limit) and
    (Pos(#9, Value) = 0) and (Pos(#10, Value) = 0) and (Pos(#13, Value) = 0);
end;

constructor TPrintCenterController.Create(const Workflow: TDispatchWorkflowService;
  const Catalog: IIssuedLabelCatalog; const Requests: TPrintRequestService;
  const Authorization: TPrintCenterAuthorization;
  const Policy: TPrintCenterProductionPolicy;
  const BindingReader: IPrintCenterBindingReader;
  const PhysicalTestGate: IPhysicalTestGate);
begin
  inherited Create;
  if (Workflow = nil) or (Catalog = nil) or (Requests = nil) then
    raise EPrintRequest.Create(poValidationFailed);
  FWorkflow := Workflow;
  FCatalog := Catalog;
  FRequests := Requests;
  FBindingReader := BindingReader;
  FPhysicalTestGate := PhysicalTestGate;
  FAuth := Authorization;
  FPolicy := Policy;
  FMetadata := TDictionary<Int64, TPrintCenterProofPreview>.Create;
  FPreviewCache := TDictionary<Int64, TPrintCenterProofPreview>.Create;
  FPreviewOrder := TList<Int64>.Create;
  FCurrentUUID := TGUID.Empty;
  FCurrentPreviewLabelID := 0;
  FCopies := 1;
  FCopiesConfirmed := True;
  FBindingInfo.OnHold := True;
  FBindingInfo.Approved := False;
  FPreparedUUID := TGUID.Empty;
  FPreparedLabelCount := 0;
end;

function TPrintCenterController.GetTestModeActive: Boolean;
begin
  Result := FPhysicalTestGate <> nil;
end;

function TPrintCenterController.GetTestModeNotice: string;
begin
  if TestModeActive then Result := PhysicalTestNoticeText else Result := '';
end;

function TPrintCenterController.CheckPhysicalTestSubmission(
  LabelCount: Integer; const RequestUUID: string): Boolean;
begin
  Result := True;
  if FPhysicalTestGate = nil then Exit;
  try
    FPhysicalTestGate.CheckSubmission(FBinding.QueueName, FBinding.HostName,
      FBinding.ProfileID, FBinding.ProfileRevision, FBinding.BindingHash,
      LabelCount, RequestUUID);
  except
    on E: EPhysicalTestRefused do
    begin
      Result := False;
      FLastOutcome := pcoProductionDisabled;
      FLastDetail := 'TEST PRINTING refused: ' + E.Message;
    end;
  end;
end;

destructor TPrintCenterController.Destroy;
begin
  ClearPreviewCache;
  ClearDispatchState;
  FPreviewOrder.Free;
  FPreviewCache.Free;
  FMetadata.Free;
  inherited;
end;

procedure TPrintCenterController.AddWarning(const Text: string);
var
  W: string;
  Exists: Boolean;
begin
  if Trim(Text) = '' then Exit;
  Exists := False;
  for W in FWarnings do
    if W = Text then
    begin
      Exists := True;
      Break;
    end;
  if not Exists then
  begin
    SetLength(FWarnings, Length(FWarnings) + 1);
    FWarnings[High(FWarnings)] := Text;
  end;
end;

function TPrintCenterController.MapOutcome(Outcome: TPrintOutcome):
  TPrintCenterOutcome;
begin
  Result := PrintOutcomeToCenterOutcome(Outcome);
end;

procedure TPrintCenterController.ApplyAuthorization(
  const Auth: TPrintCenterAuthorization);
var
  Changed: Boolean;
begin
  Changed := not SameCenterAuthorization(FAuth, Auth);
  FAuth := Auth;
  if not Changed then Exit;
  // Invalidate in-flight callbacks and any locally prepared request: a role
  // or capability change must require a fresh protected operation.
  CancelRequests;
  if FPrepared then
  begin
    InvalidatePreparedForRecovery;
    FLastOutcome := pcoRecoveryRequired;
    FLastDetail := 'Authorization changed after a request was prepared; resolve or re-prepare before submission.';
  end;
end;

function TPrintCenterController.BeginRequest: Int64;
begin
  Inc(FGeneration);
  Result := FGeneration;
end;

procedure TPrintCenterController.CancelRequests;
begin
  Inc(FGeneration);
end;

function TPrintCenterController.IsCurrentRequest(Token: Int64): Boolean;
begin
  Result := (Token > 0) and (Token = FGeneration);
end;

function TPrintCenterController.FindRowIndexByLabel(LabelID: Int64): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FCatalogRows) do
    if FCatalogRows[I].LabelID = LabelID then Exit(I);
  Result := -1;
end;

function TPrintCenterController.FindRowIndexByItemBox(ItemID, BoxID: Int64): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FCatalogRows) do
    if (FCatalogRows[I].ItemID = ItemID) and (FCatalogRows[I].BoxID = BoxID) then
      Exit(I);
  Result := -1;
end;

function TPrintCenterController.FindRowIndexByItemNumber(ItemID: Int64;
  BoxNumber: Integer): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FCatalogRows) do
    if (FCatalogRows[I].ItemID = ItemID) and
       (FCatalogRows[I].BoxNumber = BoxNumber) then Exit(I);
  Result := -1;
end;

function TPrintCenterController.IsSelectedLabel(LabelID: Int64): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(FSelectedLabels) do
    if FSelectedLabels[I] = LabelID then Exit(True);
  Result := False;
end;

function TPrintCenterController.GetSelectedCount: Integer;
begin
  Result := Length(FSelectedLabels);
end;

function TPrintCenterController.GetNavigationCount: Integer;
begin
  Result := Length(FNavigationLabels);
end;

function TPrintCenterController.GetCachedPreviewCount: Integer;
begin
  Result := FPreviewCache.Count;
end;

function TPrintCenterController.GetBindingReaderAvailable: Boolean;
begin
  Result := FBindingReader <> nil;
end;

function TPrintCenterController.SelectedRows: TArray<TIssuedLabelRow>;
var
  I: Integer;
begin
  SetLength(Result, 0);
  for I := 0 to High(FCatalogRows) do
    if IsSelectedLabel(FCatalogRows[I].LabelID) then
    begin
      SetLength(Result, Length(Result) + 1);
      Result[High(Result)] := FCatalogRows[I];
    end;
end;

procedure TPrintCenterController.ClearPreviewCache;
begin
  if FPreviewCache <> nil then FPreviewCache.Clear;
  if FPreviewOrder <> nil then FPreviewOrder.Clear;
  FCurrentPreview := Default(TPrintCenterProofPreview);
  FCurrentPreviewLabelID := 0;
end;

procedure TPrintCenterController.ClearDispatchState;
begin
  ClearPreviewCache;
  if FMetadata <> nil then FMetadata.Clear;
  FCurrentUUID := TGUID.Empty;
  FHeader := Default(TPrintCenterDispatchHeader);
  SetLength(FCatalogRows, 0);
  SetLength(FBoxRows, 0);
  SetLength(FProductRows, 0);
  SetLength(FSelectedLabels, 0);
  SetLength(FNavigationLabels, 0);
  SetLength(FWarnings, 0);
  FCopies := 1;
  FCopiesConfirmed := True;
  FBindingInfo.OnHold := True;
  FBindingInfo.Approved := False;
  FPreparedUUID := TGUID.Empty;
  FPrepared := False;
  FPreparedLabelCount := 0;
  FRecoveryRequired := False;
end;

function TPrintCenterController.TrimReason(const Text: string): string;
begin
  Result := SQLSpaceTrim(Text);
end;

function TPrintCenterController.BindingMatchesDispatch: Boolean;
begin
  Result := IsValidPrintCenterBinding(FBinding) and
    (FBinding.ProfileID = FHeader.ProfileID) and
    (FBinding.ProfileRevision = FHeader.ProfileRevision);
end;

procedure TPrintCenterController.InvalidatePreparedForRecovery;
begin
  FPrepared := False;
  FPreparedUUID := TGUID.Empty;
  FPreparedLabelCount := 0;
  FRecoveryRequired := True;
end;

function TPrintCenterController.BuildPreview(const Row: TIssuedLabelRow;
  const Snapshot: TIssuedSlipSnapshot; const Binding: TPrintBinding;
  IncludeBitmap: Boolean): TPrintCenterProofPreview;
var
  Fields: TSlipFields;
  Stock: TSlipStock;
  Historical: TSlipProof;
begin
  Result := Default(TPrintCenterProofPreview);
  Result.LabelID := Row.LabelID;
  Result.ItemID := Row.ItemID;
  Result.BoxID := Row.BoxID;
  Result.DispatchUUID := Row.DispatchUUID;
  Result.BoxNumber := Row.BoxNumber;
  Result.BoxTotal := Row.BoxTotal;
  Result.ProfileID := Row.ProfileID;
  Result.ProfileRevision := Row.ProfileRevision;
  Result.Kind := pcpkNone;
  if Row.State = 'ISSUED' then
  begin
    if Row.PrintEligible then Result.Kind := pcpkPrintableIssued
    else Result.Kind := pcpkHistorical;
  end
  else if (Row.State = 'CLOSED') or (Row.State = 'CANCELLED') then
    Result.Kind := pcpkHistorical
  else if Row.State = 'DRAFT' then
    Result.Kind := pcpkDraft;
  Result.Printable := False;
  Result.Valid := False;
  Result.ErrorCode := '';
  Result.Detail := '';
  if (Length(Snapshot.ProofBytes) = 0) or
     (Trim(Snapshot.FieldsJSON) = '') then
  begin
    Result.ErrorCode := 'PREVIEW_MISSING_BITMAP';
    Result.Detail := 'The immutable issued packing-slip bitmap is missing.';
    Exit;
  end;
  if (Snapshot.LabelID <> Row.LabelID) or
     (Snapshot.TemplateVersionID <> Row.TemplateVersionID) or
     (Snapshot.ProfileID <> Row.ProfileID) or
     (Snapshot.ProfileRevision <> Row.ProfileRevision) then
  begin
    Result.ErrorCode := 'PREVIEW_UNSUPPORTED_PROFILE';
    Result.Detail := 'The stored snapshot identity or profile revision does not match the selected issued label.';
    Exit;
  end;
  if (not IsSHA256(Snapshot.ProofSHA256)) or
     (SHA256Bytes(Snapshot.ProofBytes) <> Snapshot.ProofSHA256) or
     (not IsSHA256(Snapshot.FieldsSHA256)) or
     (SHA256UTF8(Snapshot.FieldsJSON) <> Snapshot.FieldsSHA256) then
  begin
    Result.ErrorCode := 'PREVIEW_INVALID_CHECKSUM';
    Result.Detail := 'The stored fields or bitmap checksum is invalid.';
    Exit;
  end;
  Fields := Default(TSlipFields);
  try
    Fields := ReadSlipFields(Snapshot.FieldsJSON, True);
  except
    on E: Exception do
    begin
      Result.ErrorCode := 'PREVIEW_CORRUPTED_PROOF';
      Result.Detail := 'The immutable fields JSON is corrupted.';
      Exit;
    end;
  end;
  if (Fields.LabelID <> Row.LabelID) or
     (Fields.TemplateVersionID <> Row.TemplateVersionID) or
     (Fields.BoxNumber <> Row.BoxNumber) or
     (Fields.BoxTotal <> Row.BoxTotal) or
     (Fields.Quantity <= 0) then
  begin
    Result.ErrorCode := 'PREVIEW_CORRUPTED_PROOF';
    Result.Detail := 'The stored fields do not match the issued box identity.';
    Exit;
  end;
  Stock := Default(TSlipStock);
  try
    Stock := ReadSlipStock(Snapshot.StockJSON);
  except
    on E: Exception do
    begin
      if (Pos('DIMENSION', UpperCase(E.Message)) > 0) or
         (Pos('WIDTHUM', UpperCase(E.Message)) > 0) or
         (Pos('HEIGHTUM', UpperCase(E.Message)) > 0) then
        Result.ErrorCode := 'PREVIEW_MISSING_STOCK_DIMENSIONS'
      else
        Result.ErrorCode := 'PREVIEW_UNSUPPORTED_PROFILE';
      Result.Detail := E.Message;
      Exit;
    end;
  end;
  if (Stock.WidthUm <= 0) or (Stock.HeightUm <= 0) then
  begin
    Result.ErrorCode := 'PREVIEW_MISSING_STOCK_DIMENSIONS';
    Result.Detail := 'The stored stock dimensions are missing or invalid.';
    Exit;
  end;
  if (Stock.ProfileID <> Row.ProfileID) or
     (Stock.Revision <> Row.ProfileRevision) then
  begin
    Result.ErrorCode := 'PREVIEW_UNSUPPORTED_PROFILE';
    Result.Detail := 'The stored stock profile does not match the issued context.';
    Exit;
  end;
  try
    Historical := ReadHistoricalSlipProof(Snapshot.TemplateJSON,
      Snapshot.StockJSON, Fields, Snapshot.ProofBytes, Snapshot.ProofSHA256);
  except
    on E: Exception do
    begin
      Result.ErrorCode := 'PREVIEW_CORRUPTED_PROOF';
      Result.Detail := E.Message;
      Exit;
    end;
  end;
  Result.Valid := True;
  if (Row.State = 'ISSUED') and not Row.PrintEligible then
  begin
    Result.ErrorCode := 'PREVIEW_SUPERSEDED_DISPATCH';
    Result.Detail := 'This dispatch was corrected later. This old slip is for viewing only.';
  end
  else if (Row.State <> 'ISSUED') and (Row.State <> 'CLOSED') and
          (Row.State <> 'CANCELLED') then
  begin
    Result.ErrorCode := 'PREVIEW_DISPATCH_NOT_ISSUED';
    Result.Detail := 'Draft or non-issued dispatches cannot use immutable issued proofs in Print Center.';
  end
  else if not Stock.Qualified then
  begin
    Result.ErrorCode := 'PREVIEW_UNQUALIFIED_PRINTER';
    Result.Detail := 'The label setup or label size of this slip is not approved.';
  end
  else if (not Binding.Approved) or Binding.OnHold then
  begin
    Result.ErrorCode := 'PREVIEW_UNQUALIFIED_PRINTER';
    if Binding.OnHold and Binding.Approved then Result.Detail := 'The print queue is held.'
    else if Binding.OnHold then Result.Detail := 'No approved printer is chosen.'
    else Result.Detail := 'The label setup or printer is not approved for printing.';
  end;
  Result.Printable := (Result.Kind = pcpkPrintableIssued) and
    (Result.ErrorCode = '') and Stock.Qualified and Binding.Approved and
    (not Binding.OnHold);
  Result.LabelName := Fields.LabelName;
  Result.CustomerName := Fields.CustomerName;
  Result.DeliveryAddress := Fields.DeliveryAddress;
  Result.PONumber := Fields.PONumber;
  Result.PackingText := Fields.PackingText;
  Result.Quantity := Fields.Quantity;
  Result.HasDispatchDate := True;
  Result.HasPODate := Fields.HasPODate;
  Result.DispatchDate := Fields.DispatchDate;
  Result.PODate := Fields.PODate;
  Result.Stock := Historical.Stock;
  Result.Geometry := Historical.Scene.Geometry;
  Result.SHA256 := Historical.SHA256;
  Result.Historical := Historical.Historical;
  if IncludeBitmap then Result.BitmapBytes := Copy(Historical.BitmapBytes)
  else Result.BitmapBytes := nil;
end;

function TPrintCenterController.SearchDispatches(
  const Criteria: TDispatchSearchCriteria; IncludeHistory: Boolean;
  out Rows: TArray<TDispatchListRow>): TPrintCenterOutcome;
var
  Query: TDispatchSearchCriteria;
begin
  Rows := nil;
  if not FAuth.CanSearch then
  begin
    Result := pcoPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Authorized operator or supervisor access is required to search dispatches.';
    Exit;
  end;
  if FWorkflow = nil then
  begin
    Result := pcoUnavailable;
    Exit;
  end;
  Query := Criteria;
  if not IncludeHistory and (Query.State = dsAny) then
    Query.State := dsIssued;
  try
    Rows := FWorkflow.Search(Query);
    Result := pcoSuccess;
    FLastOutcome := Result;
    FLastDetail := Format('Loaded %d dispatch search row(s).', [Length(Rows)]);
  except
    on E: EDispatchDraftError do
    begin
      Result := pcoValidationFailed;
      FLastOutcome := Result;
      FLastDetail := E.Message;
    end;
    on E: Exception do
    begin
      Result := pcoUnavailable;
      FLastOutcome := Result;
      FLastDetail := 'Dispatch search could not be completed.';
    end;
  end;
end;

function TPrintCenterController.ReadDispatchSnapshot(
  const DispatchUUID: TGUID): TPrintCenterDispatchSnapshot;
var
  Rows: TArray<TIssuedLabelRow>;
  Proof: TIssuedSlipSnapshot;
  BindingInfo: TPrintBinding;
  I: Integer;
  Preview: TPrintCenterProofPreview;
  FirstValid: Boolean;
begin
  Result := Default(TPrintCenterDispatchSnapshot);
  Result.DispatchUUID := DispatchUUID;
  Result.Outcome := pcoSuccess;
  Result.Header.DispatchUUID := DispatchUUID;
  Result.BindingHash := FBindingHash;
  BindingInfo := Default(TPrintBinding);
  BindingInfo.OnHold := True;
  BindingInfo.Approved := False;
  if IsEqualGUID(DispatchUUID, TGUID.Empty) then
  begin
    Result.Outcome := pcoValidationFailed;
    Result.Detail := 'Select a dispatch before loading packing slips.';
    Exit;
  end;
  if not FAuth.CanPreview then
  begin
    Result.Outcome := pcoPermissionDenied;
    Result.Detail := 'Authorized access is required to read issued packing slips.';
    Exit;
  end;
  try
    Rows := FCatalog.ReadCatalog(DispatchUUID);
    ValidateIssuedCatalog(DispatchUUID, Rows);
    Result.Rows := Copy(Rows);
    if Trim(FBindingHash) <> '' then
      BindingInfo := FCatalog.ReadBinding(DispatchUUID, FBindingHash);
  except
    on E: EIssuedSlipMissingProof do
    begin
      Result.Outcome := pcoUnavailable;
      Result.Detail := 'The immutable issued packing-slip proof is missing.';
      Exit;
    end;
    on E: Exception do
    begin
      Result.Outcome := pcoUnavailable;
      Result.Detail := E.Message;
      Exit;
    end;
  end;
  Result.BindingInfo := BindingInfo;
  SetLength(Result.Proofs, Length(Rows));
  FirstValid := False;
  Result.Header.DispatchUUID := DispatchUUID;
  Result.Header.Binding := FBindingHash;
  Result.Header.QueueName := FBinding.QueueName;
  for I := 0 to High(Rows) do
  begin
    Preview := Default(TPrintCenterProofPreview);
    try
      Proof := FCatalog.ReadProof(DispatchUUID, Rows[I]);
      Preview := BuildPreview(Rows[I], Proof, BindingInfo, False);
    except
      on E: EIssuedSlipMissingProof do
      begin
        Preview := Default(TPrintCenterProofPreview);
        Preview.LabelID := Rows[I].LabelID;
        Preview.ItemID := Rows[I].ItemID;
        Preview.BoxID := Rows[I].BoxID;
        Preview.DispatchUUID := DispatchUUID;
        Preview.BoxNumber := Rows[I].BoxNumber;
        Preview.BoxTotal := Rows[I].BoxTotal;
        Preview.ProfileID := Rows[I].ProfileID;
        Preview.ProfileRevision := Rows[I].ProfileRevision;
        Preview.ErrorCode := 'PREVIEW_MISSING_BITMAP';
        Preview.Detail := 'The immutable issued packing-slip bitmap is missing.';
      end;
      on E: Exception do
      begin
        Preview := Default(TPrintCenterProofPreview);
        Preview.LabelID := Rows[I].LabelID;
        Preview.ItemID := Rows[I].ItemID;
        Preview.BoxID := Rows[I].BoxID;
        Preview.DispatchUUID := DispatchUUID;
        Preview.BoxNumber := Rows[I].BoxNumber;
        Preview.BoxTotal := Rows[I].BoxTotal;
        Preview.ProfileID := Rows[I].ProfileID;
        Preview.ProfileRevision := Rows[I].ProfileRevision;
        Preview.ErrorCode := 'PREVIEW_READ_FAILED';
        Preview.Detail := E.Message;
      end;
    end;
    Result.Proofs[I] := Preview;
    if Rows[I].DispatchID > 0 then
    begin
      Result.Header.DispatchID := Rows[I].DispatchID;
      Result.Header.DispatchNumber := Rows[I].DispatchNumber;
      Result.Header.Revision := Rows[I].Revision;
      Result.Header.ProfileID := Rows[I].ProfileID;
      Result.Header.ProfileRevision := Rows[I].ProfileRevision;
      Result.Header.State := Rows[I].State;
      Result.Header.Eligibility := PrintCenterEligibilityForRow(Rows[I]);
      Result.Header.IsHistorical := (Rows[I].State <> 'ISSUED') or not Rows[I].PrintEligible;
    end;
    if (not FirstValid) and Preview.Valid then
    begin
      FirstValid := True;
      Result.Header.CustomerName := Preview.CustomerName;
      Result.Header.DeliveryAddress := Preview.DeliveryAddress;
      Result.Header.PONumber := Preview.PONumber;
      Result.Header.LabelName := Preview.LabelName;
      Result.Header.HasDispatchDate := Preview.HasDispatchDate;
      Result.Header.DispatchDate := Preview.DispatchDate;
      Result.Header.HasPODate := Preview.HasPODate;
      Result.Header.PODate := Preview.PODate;
      Result.Header.WidthUm := Preview.Stock.WidthUm;
      Result.Header.HeightUm := Preview.Stock.HeightUm;
      if (Result.Header.QueueName = '') and (Preview.Stock.QueueName <> '') then
        Result.Header.QueueName := Preview.Stock.QueueName;
    end;
  end;
  if Length(Result.Rows) = 0 then
    Result.Detail := 'This dispatch has no packing slips yet. They are made when a supervisor issues the dispatch.'
  else
    Result.Detail := Format('Loaded %d packing slip(s). Tick the boxes to print.', [Length(Result.Rows)]);
end;

function TPrintCenterController.ApplyDispatchSnapshot(Token: Int64;
  const Snapshot: TPrintCenterDispatchSnapshot): TPrintCenterOutcome;
var
  SameDispatch: Boolean;
  I, RowIndex: Integer;
  OldSelected: TArray<Int64>;
  Kept: TArray<Int64>;
  Row: TIssuedLabelRow;
  Preview: TPrintCenterProofPreview;
begin
  if not IsCurrentRequest(Token) then
  begin
    Result := pcoStaleResult;
    FLastOutcome := Result;
    FLastDetail := 'A newer dispatch or preview request superseded this result.';
    Exit;
  end;
  if Snapshot.Outcome <> pcoSuccess then
  begin
    Result := Snapshot.Outcome;
    FLastOutcome := Result;
    FLastDetail := Snapshot.Detail;
    Exit;
  end;
  SameDispatch := IsEqualGUID(FCurrentUUID, Snapshot.DispatchUUID) and
    (not IsEqualGUID(Snapshot.DispatchUUID, TGUID.Empty));
  if not SameDispatch then
  begin
    ClearDispatchState;
    FCurrentUUID := Snapshot.DispatchUUID;
    SetLength(FWarnings, 0);
  end
  else
    SetLength(FWarnings, 0);
  FCatalogRows := Copy(Snapshot.Rows);
  FHeader := Snapshot.Header;
  FBindingHash := Snapshot.BindingHash;
  FBindingInfo := Snapshot.BindingInfo;
  FMetadata.Clear;
  for I := 0 to High(Snapshot.Proofs) do
    if Snapshot.Proofs[I].LabelID > 0 then
      FMetadata.AddOrSetValue(Snapshot.Proofs[I].LabelID, Snapshot.Proofs[I]);
  OldSelected := Copy(FSelectedLabels);
  SetLength(Kept, 0);
  if SameDispatch then
  begin
    for I := 0 to High(OldSelected) do
    begin
      RowIndex := FindRowIndexByLabel(OldSelected[I]);
      if RowIndex < 0 then
        AddWarning('A previously selected label no longer exists and was removed from the selection.')
      else
      begin
        Row := FCatalogRows[RowIndex];
        if (not Row.PrintEligible) and (Row.State = 'ISSUED') then
          AddWarning('A previously selected label is now superseded and was removed from the selection.')
        else if not Row.PrintEligible then
          AddWarning('A previously selected label is no longer eligible and was removed from the selection.')
        else
        begin
          SetLength(Kept, Length(Kept) + 1);
          Kept[High(Kept)] := OldSelected[I];
        end;
      end;
    end;
  end;
  SetSelectedLabels(Kept);
  if not SameDispatch then
  begin
    FCopies := 1;
    FCopiesConfirmed := True;
  end;
  // Remove cached bitmaps for labels no longer present/valid after refresh.
  if FPreviewOrder <> nil then
  begin
    I := 0;
    while I < FPreviewOrder.Count do
    begin
      if FindRowIndexByLabel(FPreviewOrder[I]) < 0 then
      begin
        Preview := Default(TPrintCenterProofPreview);
        FPreviewCache.AddOrSetValue(FPreviewOrder[I], Preview);
        FPreviewCache.Remove(FPreviewOrder[I]);
        FPreviewOrder.Delete(I);
      end
      else Inc(I);
    end;
  end;
  // Rebuild rows/products and keep an already-valid current preview if still present.
  RebuildBoxes;
  RebuildProducts;
  RebuildNavigation;
  if FindRowIndexByLabel(FCurrentPreviewLabelID) < 0 then
  begin
    FCurrentPreview := Default(TPrintCenterProofPreview);
    FCurrentPreviewLabelID := 0;
  end;
  if Snapshot.Detail <> '' then
  begin
    if Length(FCatalogRows) = 0 then AddWarning(Snapshot.Detail);
  end;
  if (FSelectedLabels <> nil) and (Length(FSelectedLabels) > 0) then
  begin
    if Length(FSelectedLabels) > PrintCenterMaxExpandedLabels then
    begin
      SetLength(FSelectedLabels, 0);
      AddWarning('Selection exceeded the expanded-label limit and was cleared.');
    end;
  end;
  Result := pcoSuccess;
  FLastOutcome := Result;
  FLastDetail := Snapshot.Detail;
end;

function TPrintCenterController.LoadDispatch(const DispatchUUID: TGUID):
  TPrintCenterOutcome;
var
  Token: Int64;
  Snapshot: TPrintCenterDispatchSnapshot;
begin
  Token := BeginRequest;
  Snapshot := ReadDispatchSnapshot(DispatchUUID);
  Result := ApplyDispatchSnapshot(Token, Snapshot);
end;

function TPrintCenterController.LoadCurrentDispatch: TPrintCenterOutcome;
begin
  if IsEqualGUID(FCurrentUUID, TGUID.Empty) then
  begin
    Result := pcoValidationFailed;
    FLastOutcome := Result;
    FLastDetail := 'No dispatch is selected.';
    Exit;
  end;
  Result := LoadDispatch(FCurrentUUID);
end;

function TPrintCenterController.SetApprovedBinding(
  const Binding: TPrintCenterApprovedBinding): TPrintCenterOutcome;
begin
  if FBindingReader <> nil then
  begin
    if Trim(Binding.BindingHash) = '' then
    begin
      FBinding := Default(TPrintCenterApprovedBinding);
      FBindingHash := '';
      Result := pcoBindingUnavailable;
      FLastOutcome := Result;
      FLastDetail := 'No approved printer binding has been selected from protected discovery.';
      Exit;
    end;
    Result := SelectBinding(Binding.BindingHash);
    Exit;
  end;
  FBinding := Binding;
  FBindingHash := Binding.BindingHash;
  if not IsValidPrintCenterBinding(Binding) then
  begin
    Result := pcoBindingUnavailable;
    FLastOutcome := Result;
    FLastDetail := 'No qualified approved printer binding is available.';
    Exit;
  end;
  Result := pcoSuccess;
  FLastOutcome := Result;
  FLastDetail := 'Approved printer binding metadata supplied by composition; database authority remains authoritative.';
end;

function TPrintCenterController.RefreshBindings(IncludeInactive: Boolean;
  const AfterHash: string; MaxRows: Integer): TPrintCenterBindingOutcome;
var
  Page: TPrintCenterBindingPage;
  I: Integer;
begin
  SetLength(FBindings, 0);
  if not (FAuth.CanSearch or FAuth.CanPreview) then
  begin
    Result := pboPermissionDenied;
    FLastDetail := 'Authorized operator or supervisor access is required for binding discovery.';
    Exit;
  end;
  if FBindingReader = nil then
  begin
    Result := pboUnavailable;
    FLastDetail := 'Protected approved-binding reader is not configured.';
    Exit;
  end;
  if (MaxRows < 1) or (MaxRows > PrintCenterMaxQueueRows) then
  begin
    Result := pboValidationFailed;
    FLastDetail := 'Binding discovery page size must be between 1 and 100.';
    Exit;
  end;
  Page := FBindingReader.ListBindings(IncludeInactive, AfterHash, MaxRows);
  Result := Page.Outcome;
  if Result <> pboSuccess then
  begin
    FLastDetail := Page.Detail;
    if FLastDetail = '' then
      FLastDetail := 'Binding discovery returned ' + PrintCenterBindingOutcomeCode(Result) + '.';
    Exit;
  end;
  if Length(Page.Items) > MaxRows then
  begin
    Result := pboContractGap;
    FLastDetail := 'Protected binding reader returned an oversized page.';
    Exit;
  end;
  FBindings := Copy(Page.Items);
  for I := 0 to High(FBindings) do
    if (Length(FBindings[I].BindingHash) <> 64) or
       ((I > 0) and (FBindings[I].BindingHash <= FBindings[I - 1].BindingHash)) then
    begin
      SetLength(FBindings, 0);
      Result := pboContractGap;
      FLastDetail := 'Protected binding reader returned inconsistent identities or ordering.';
      Exit;
    end;
  FLastDetail := Format('Loaded %d approved-binding metadata row(s); selection is explicit.',
    [Length(FBindings)]);
end;

function TPrintCenterController.SelectBinding(
  const BindingHash: string): TPrintCenterOutcome;
var
  Read: TPrintCenterBindingRead;
  Candidate: TPrintCenterApprovedBinding;
  Hash: string;
begin
  FLastOutcome := pcoBindingUnavailable;
  Hash := LowerCase(Trim(BindingHash));
  if not (FAuth.CanSearch or FAuth.CanPreview) then
  begin
    Result := pcoPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Authorized operator or supervisor access is required for binding selection.';
    Exit;
  end;
  if FBindingReader = nil then
  begin
    Result := pcoBindingUnavailable;
    FLastDetail := 'Protected approved-binding discovery is unavailable; no binding was selected.';
    Exit;
  end;
  if (Length(Hash) <> 64) then
  begin
    Result := pcoBindingUnavailable;
    FLastDetail := 'An exact approved binding hash is required; no arbitrary binding was selected.';
    Exit;
  end;
  if FPhysicalTestGate <> nil then
  begin
    try
      if Hash <> FPhysicalTestGate.SessionSnapshot.BindingHash then
      begin
        Result := pcoBindingUnavailable;
        FLastOutcome := Result;
        FLastDetail := 'TEST PRINTING requires the exact binding named by the active test session.';
        Exit;
      end;
    except
      on E: EPhysicalTestRefused do
      begin
        Result := pcoBindingUnavailable;
        FLastOutcome := Result;
        FLastDetail := 'TEST PRINTING refused: ' + E.Message;
        Exit;
      end;
    end;
  end;
  if FPrepared and (Trim(FBindingHash) <> '') and (FBindingHash <> Hash) then
  begin
    Result := pcoBusy;
    FLastOutcome := Result;
    FLastDetail := 'Submit or resolve the prepared request before changing the approved binding.';
    Exit;
  end;
  Read := FBindingReader.ReadBinding(Hash);
  if Read.Outcome <> pboSuccess then
  begin
    Result := pcoUnavailable;
    FLastOutcome := Result;
    FLastDetail := 'Binding revalidation could not be completed: ' +
      PrintCenterBindingOutcomeCode(Read.Outcome) + '. ' + Read.Detail;
    Exit;
  end;
  if (not Read.Found) or (Read.Binding.BindingHash <> Hash) then
  begin
    Result := pcoBindingUnavailable;
    FLastDetail := 'The selected approved binding was not found; no substitute binding was chosen.';
    Exit;
  end;
  if (not Read.Binding.Active) or Read.Binding.Revoked or
     (Read.Binding.ApprovalStatus <> 'APPROVED') or
     (Read.Binding.QualificationState <> 'APPROVED_ACTIVE') then
  begin
    Candidate := PrintCenterApprovedBindingFromRecord(Read.Binding);
    Candidate.BindingHash := '';
    FBinding := Candidate;
    FBindingHash := '';
    Result := pcoBindingUnavailable;
    FLastDetail := 'The selected binding is revoked, stale or mismatched (' +
      Read.Binding.QualificationState + '); submission is blocked.';
    Exit;
  end;
  FBinding := PrintCenterApprovedBindingFromRecord(Read.Binding);
  FBindingHash := FBinding.BindingHash;
  if not IsValidPrintCenterBinding(FBinding) then
  begin
    Result := pcoBindingUnavailable;
    FLastDetail := 'The selected binding metadata is incomplete; no substitute binding was chosen.';
    Exit;
  end;
  Result := pcoSuccess;
  FLastOutcome := Result;
  FLastDetail := 'Approved binding selected from protected discovery; database authority remains authoritative.';
end;

function TPrintCenterController.RevalidateSelectedBinding: TPrintCenterOutcome;
begin
  if FBindingReader = nil then
  begin
    Result := pcoSuccess;
    Exit;
  end;
  if Trim(FBindingHash) = '' then
  begin
    Result := pcoBindingUnavailable;
    FLastOutcome := Result;
    FLastDetail := 'No approved binding is selected.';
    Exit;
  end;
  Result := SelectBinding(FBindingHash);
  if Result <> pcoSuccess then
  begin
    FLastOutcome := Result;
    if Result = pcoUnavailable then
      FLastDetail := 'Approved binding could not be revalidated; submission is blocked. ' + FLastDetail;
  end;
end;

procedure TPrintCenterController.SetSelectedLabels(const Labels: TArray<Int64>);
var
  NewLabels: TArray<Int64>;
  I: Integer;
begin
  SetLength(NewLabels, 0);
  for I := 0 to High(FCatalogRows) do
    if ContainsLabelInArray(Labels, FCatalogRows[I].LabelID) then
    begin
      SetLength(NewLabels, Length(NewLabels) + 1);
      NewLabels[High(NewLabels)] := FCatalogRows[I].LabelID;
    end;
  FSelectedLabels := NewLabels;
  RebuildBoxes;
  RebuildProducts;
  RebuildNavigation;
end;

function TPrintCenterController.ReplaceSelection(
  const Candidate: TArray<Int64>): TPrintCenterOutcome;
var
  Spec: TPrintSelectionSpec;
  Selections: TArray<TPrintSelection>;
  Labels: TArray<Int64>;
  I: Integer;
begin
  if Length(Candidate) = 0 then
  begin
    SetSelectedLabels(nil);
    Result := pcoSuccess;
    FLastOutcome := Result;
    Exit;
  end;
  Spec := Default(TPrintSelectionSpec);
  Spec.Mode := psBoxes;
  Spec.Copies := 1;
  Spec.Confirmed := False;
  SetLength(Spec.Boxes, 0);
  // Build stable identities from catalog rows; never from grid positions or box numbers alone.
  for I := 0 to High(FCatalogRows) do
    if ContainsLabelInArray(Candidate, FCatalogRows[I].LabelID) then
    begin
      SetLength(Spec.Boxes, Length(Spec.Boxes) + 1);
      Spec.Boxes[High(Spec.Boxes)].ItemID := FCatalogRows[I].ItemID;
      Spec.Boxes[High(Spec.Boxes)].BoxID := FCatalogRows[I].BoxID;
    end;
  Result := ResolveSelectedSpec(Spec, Selections);
  if Result = pcoSuccess then
  begin
    SetLength(Labels, Length(Selections));
    for I := 0 to High(Selections) do
      Labels[I] := Selections[I].LabelID;
    SetSelectedLabels(Labels);
  end;
end;

function TPrintCenterController.SelectAll: TPrintCenterOutcome;
var
  Spec: TPrintSelectionSpec;
  Selections: TArray<TPrintSelection>;
  Labels: TArray<Int64>;
  I: Integer;
begin
  if not FAuth.CanSelect then
  begin
    Result := pcoPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Authorized operator or supervisor access is required.';
    Exit;
  end;
  if Length(FCatalogRows) = 0 then
  begin
    SetSelectedLabels(nil);
    Result := pcoEmptySelection;
    FLastOutcome := Result;
    FLastDetail := 'No issued labels are available to select.';
    Exit;
  end;
  Spec := Default(TPrintSelectionSpec);
  Spec.Mode := psDispatch;
  Spec.Copies := 1;
  Spec.Confirmed := False;
  Result := ResolveSelectedSpec(Spec, Selections);
  if Result = pcoSuccess then
  begin
    SetLength(Labels, Length(Selections));
    for I := 0 to High(Selections) do Labels[I] := Selections[I].LabelID;
    SetSelectedLabels(Labels);
  end;
end;

procedure TPrintCenterController.ClearSelection;
begin
  SetSelectedLabels(nil);
  FLastOutcome := pcoSuccess;
  FLastDetail := 'Selection cleared.';
end;

function TPrintCenterController.SetItemSelected(ItemID: Int64;
  Selected: Boolean): TPrintCenterOutcome;
var
  Candidate: TArray<Int64>;
  I: Integer;
  Matches: Integer;
begin
  if not FAuth.CanSelect then
  begin
    Result := pcoPermissionDenied;
    Exit;
  end;
  Matches := 0;
  SetLength(Candidate, 0);
  for I := 0 to High(FCatalogRows) do
  begin
    if FCatalogRows[I].ItemID = ItemID then Inc(Matches);
    if (FCatalogRows[I].ItemID <> ItemID) and
       IsSelectedLabel(FCatalogRows[I].LabelID) then
    begin
      SetLength(Candidate, Length(Candidate) + 1);
      Candidate[High(Candidate)] := FCatalogRows[I].LabelID;
    end;
  end;
  if Matches = 0 then
  begin
    Result := pcoValidationFailed;
    FLastOutcome := Result;
    FLastDetail := 'The selected dispatch item is no longer available.';
    Exit;
  end;
  if Selected then
    for I := 0 to High(FCatalogRows) do
      if FCatalogRows[I].ItemID = ItemID then
      begin
        SetLength(Candidate, Length(Candidate) + 1);
        Candidate[High(Candidate)] := FCatalogRows[I].LabelID;
      end;
  Result := ReplaceSelection(Candidate);
end;

function TPrintCenterController.SetProductSelected(ProductID: Int64;
  Selected: Boolean): TPrintCenterOutcome;
var
  Candidate: TArray<Int64>;
  I: Integer;
  Matches: Integer;
begin
  if not FAuth.CanSelect then
  begin
    Result := pcoPermissionDenied;
    Exit;
  end;
  Matches := 0;
  for I := 0 to High(FCatalogRows) do
  begin
    if FCatalogRows[I].ProductID = ProductID then Inc(Matches);
    if (FCatalogRows[I].ProductID <> ProductID) and
       IsSelectedLabel(FCatalogRows[I].LabelID) then
    begin
      SetLength(Candidate, Length(Candidate) + 1);
      Candidate[High(Candidate)] := FCatalogRows[I].LabelID;
    end;
  end;
  if Matches = 0 then
  begin
    Result := pcoValidationFailed;
    FLastOutcome := Result;
    FLastDetail := 'The selected product has no issued items in this dispatch.';
    Exit;
  end;
  if Selected then
    for I := 0 to High(FCatalogRows) do
      if FCatalogRows[I].ProductID = ProductID then
      begin
        SetLength(Candidate, Length(Candidate) + 1);
        Candidate[High(Candidate)] := FCatalogRows[I].LabelID;
      end;
  Result := ReplaceSelection(Candidate);
end;

function TPrintCenterController.SetBoxSelected(ItemID, BoxID: Int64;
  Selected: Boolean): TPrintCenterOutcome;
var
  Index: Integer;
  Candidate: TArray<Int64>;
  I: Integer;
begin
  if not FAuth.CanSelect then
  begin
    Result := pcoPermissionDenied;
    Exit;
  end;
  Index := FindRowIndexByItemBox(ItemID, BoxID);
  if Index < 0 then
  begin
    Result := pcoValidationFailed;
    FLastOutcome := Result;
    FLastDetail := 'The selected box identity is not part of this issued dispatch.';
    Exit;
  end;
  SetLength(Candidate, 0);
  for I := 0 to High(FSelectedLabels) do
    if FSelectedLabels[I] <> FCatalogRows[Index].LabelID then
    begin
      SetLength(Candidate, Length(Candidate) + 1);
      Candidate[High(Candidate)] := FSelectedLabels[I];
    end;
  if Selected then
  begin
    SetLength(Candidate, Length(Candidate) + 1);
    Candidate[High(Candidate)] := FCatalogRows[Index].LabelID;
  end;
  Result := ReplaceSelection(Candidate);
end;

function TPrintCenterController.SelectBoxRange(ItemID: Int64; FirstBox,
  LastBox: Integer): TPrintCenterOutcome;
var
  Spec: TPrintSelectionSpec;
  Selections: TArray<TPrintSelection>;
  Candidate: TArray<Int64>;
  I, J, K: Integer;
  Match: Boolean;
begin
  if not FAuth.CanSelect then
  begin
    Result := pcoPermissionDenied;
    Exit;
  end;
  if (ItemID <= 0) or (FirstBox <= 0) or (LastBox < FirstBox) or
     (Int64(LastBox) - FirstBox >= 10000) then
  begin
    Result := pcoInvalidRange;
    FLastOutcome := Result;
    FLastDetail := 'Enter a valid inclusive box range for one item.';
    Exit;
  end;
  Spec := Default(TPrintSelectionSpec);
  Spec.Mode := psRange;
  Spec.RangeItem := ItemID;
  Spec.FirstBox := FirstBox;
  Spec.LastBox := LastBox;
  Spec.Copies := 1;
  Spec.Confirmed := False;
  Result := ResolveSelectedSpec(Spec, Selections);
  if Result <> pcoSuccess then Exit;
  SetLength(Candidate, Length(FSelectedLabels) + Length(Selections));
  I := 0;
  for K := 0 to High(FSelectedLabels) do
  begin
    Candidate[I] := FSelectedLabels[K];
    Inc(I);
  end;
  for K := 0 to High(Selections) do
  begin
    Match := False;
    for J := 0 to High(Candidate) do
      if Candidate[J] = Selections[K].LabelID then
      begin
        Match := True;
        Break;
      end;
    if Match then
    begin
      Result := pcoValidationFailed;
      FLastOutcome := Result;
      FLastDetail := 'The box range overlaps the existing selection; duplicate selections are not merged.';
      Exit;
    end;
    Candidate[I] := Selections[K].LabelID;
    Inc(I);
  end;
  SetLength(Candidate, I);
  Result := ReplaceSelection(Candidate);
end;

function TPrintCenterController.SetCopies(Copies: Int64):
  TPrintCenterOutcome;
var
  Spec: TPrintSelectionSpec;
  Selections: TArray<TPrintSelection>;
begin
  if not FAuth.CanPrepare then
  begin
    Result := pcoPermissionDenied;
    Exit;
  end;
  if (Copies < 1) or (Copies > PrintCenterMaxCopiesPerLabel) then
  begin
    Result := pcoInvalidCopyCount;
    FLastOutcome := Result;
    FLastDetail := 'Copies per label must be between 1 and 100.';
    Exit;
  end;
  if Length(FSelectedLabels) > 0 then
  begin
    // Validate through the existing selection/copy policy before accepting the value.
    if not BuildSelectedSpec(True, Spec) then
    begin
      Result := pcoEmptySelection;
      Exit;
    end;
    Spec.Copies := Copies;
    Spec.Confirmed := True;
    Result := ResolveSelectedSpec(Spec, Selections);
    if Result <> pcoSuccess then
    begin
      FLastOutcome := Result;
      FLastDetail := 'The requested copies exceed the existing selection/copy limit.';
      Exit;
    end;
  end;
  FCopies := Integer(Copies);
  FCopiesConfirmed := Copies = 1;
  if Copies > 1 then
  begin
    Result := pcoConfirmationRequired;
    FLastOutcome := Result;
    FLastDetail := 'Additional copies require explicit operator confirmation.';
  end
  else
  begin
    Result := pcoSuccess;
    FLastOutcome := Result;
    FLastDetail := 'Copies per label set to 1.';
  end;
  RebuildProducts;
  if FCopies > 1 then AddWarning('The extra copies still have to be confirmed.');
end;

function TPrintCenterController.ConfirmAdditionalCopies(Confirmed: Boolean):
  TPrintCenterOutcome;
begin
  if FCopies <= 1 then
  begin
    FCopiesConfirmed := True;
    Result := pcoSuccess;
    Exit;
  end;
  FCopiesConfirmed := Confirmed;
  if Confirmed then
  begin
    Result := pcoSuccess;
    FLastOutcome := Result;
    FLastDetail := 'Additional copy count confirmed.';
  end
  else
  begin
    Result := pcoConfirmationRequired;
    FLastOutcome := Result;
    FLastDetail := 'Additional copies require explicit operator confirmation.';
  end;
end;

function TPrintCenterController.ResolveSelectedSpec(
  const Spec: TPrintSelectionSpec;
  out Selections: TArray<TPrintSelection>): TPrintCenterOutcome;
var
  Detail: string;
begin
  Selections := nil;
  Detail := '';
  if Length(FCatalogRows) = 0 then
  begin
    Result := pcoEmptySelection;
    Exit;
  end;
  try
    Selections := ResolvePrintSelection(FCatalogRows, Spec);
    Result := pcoSuccess;
  except
    on E: EPrintRequest do
    begin
      Result := MapOutcome(E.Outcome);
      Detail := E.Message;
    end;
    on E: EPrintSelection do
    begin
      Result := pcoValidationFailed;
      Detail := E.Message;
    end;
    on E: Exception do
    begin
      Result := pcoValidationFailed;
      Detail := E.Message;
    end;
  end;
  if Result <> pcoSuccess then
  begin
    FLastOutcome := Result;
    FLastDetail := 'Selection validation failed: ' + PrintCenterOutcomeCode(Result) + '.';
    if Detail <> '' then FLastDetail := FLastDetail + ' ' + Detail;
  end;
end;

function TPrintCenterController.BuildSelectedSpec(const Confirmed: Boolean;
  out Spec: TPrintSelectionSpec): Boolean;
var
  I: Integer;
  Rows: TArray<TIssuedLabelRow>;
begin
  Spec := Default(TPrintSelectionSpec);
  Spec.Mode := psBoxes;
  Spec.Copies := FCopies;
  Spec.Confirmed := Confirmed;
  Rows := SelectedRows;
  if Length(Rows) = 0 then Exit(False);
  SetLength(Spec.Boxes, Length(Rows));
  for I := 0 to High(Rows) do
  begin
    Spec.Boxes[I].ItemID := Rows[I].ItemID;
    Spec.Boxes[I].BoxID := Rows[I].BoxID;
  end;
  Result := True;
end;

procedure TPrintCenterController.RebuildProducts;
var
  I, J: Integer;
  Found: Boolean;
  Row: TPrintCenterBoxRow;
  Product: TPrintCenterProductRow;
begin
  SetLength(FProductRows, 0);
  for I := 0 to High(FBoxRows) do
  begin
    Row := FBoxRows[I];
    Found := False;
    for J := 0 to High(FProductRows) do
      if FProductRows[J].ItemID = Row.ItemID then
      begin
        Found := True;
        if Row.Quantity > 0 then FProductRows[J].TotalQuantity := FProductRows[J].TotalQuantity + Row.Quantity;
        if Row.Selected then Inc(FProductRows[J].SelectedBoxCount);
        if Row.LabelName <> '' then FProductRows[J].LabelName := Row.LabelName;
        if (Row.ProductName <> '') and (Pos('Unavailable', Row.ProductName) = 0) then
          FProductRows[J].ProductName := Row.ProductName;
        if Trim(Row.ProductCode) <> '' then FProductRows[J].ProductCode := Row.ProductCode;
        Break;
      end;
    if not Found then
    begin
      Product := Default(TPrintCenterProductRow);
      Product.ItemID := Row.ItemID;
      Product.ProductID := Row.ProductID;
      Product.ProductCode := Row.ProductCode;
      Product.ProductName := Row.ProductName;
      Product.LabelName := Row.LabelName;
      Product.TotalQuantity := Row.Quantity;
      Product.BoxCount := 1;
      if Row.Selected then Product.SelectedBoxCount := 1;
      Product.PrintEligible := Row.PrintEligible;
      SetLength(FProductRows, Length(FProductRows) + 1);
      FProductRows[High(FProductRows)] := Product;
    end
    else
    begin
      Inc(FProductRows[J].BoxCount);
      FProductRows[J].PrintEligible := FProductRows[J].PrintEligible and Row.PrintEligible;
    end;
  end;
  for J := 0 to High(FProductRows) do
  begin
    if FProductRows[J].SelectedBoxCount = 0 then
      FProductRows[J].SelectionState := pcssNone
    else if FProductRows[J].SelectedBoxCount = FProductRows[J].BoxCount then
      FProductRows[J].SelectionState := pcssAll
    else
      FProductRows[J].SelectionState := pcssPartial;
  end;
end;

procedure TPrintCenterController.RebuildBoxes;
var
  I: Integer;
  Row: TIssuedLabelRow;
  Box: TPrintCenterBoxRow;
  Meta: TPrintCenterProofPreview;
begin
  SetLength(FBoxRows, 0);
  SetLength(FBoxRows, Length(FCatalogRows));
  for I := 0 to High(FCatalogRows) do
  begin
    Row := FCatalogRows[I];
    Box := Default(TPrintCenterBoxRow);
    Box.ItemID := Row.ItemID;
    Box.ProductID := Row.ProductID;
    Box.BoxID := Row.BoxID;
    Box.LabelID := Row.LabelID;
    Box.LineNumber := Row.LineNumber;
    Box.BoxNumber := Row.BoxNumber;
    Box.BoxTotal := Row.BoxTotal;
    Box.State := Row.State;
    Box.PrintEligible := Row.PrintEligible;
    Box.HasPrintHistory := Row.HasPrintHistory;
    Box.Selected := IsSelectedLabel(Row.LabelID);
    if Trim(Row.ProductCodeSnapshot) <> '' then
      Box.ProductCode := Row.ProductCodeSnapshot
    else
      Box.ProductCode := 'Unavailable (historical code; Product ID ' + IntToStr(Row.ProductID) + ')';
    if Trim(Row.LabelNameSnapshot) <> '' then
      Box.ProductName := Row.LabelNameSnapshot
    else
      Box.ProductName := 'Unavailable (historical product name not captured)';
    Box.LabelName := Row.LabelNameSnapshot;
    if (FMetadata <> nil) and FMetadata.TryGetValue(Row.LabelID, Meta) then
    begin
      Box.Quantity := Meta.Quantity;
      Box.PackingText := Meta.PackingText;
      Box.LabelName := Meta.LabelName;
      Box.PreviewValid := Meta.Valid;
      Box.PreviewError := Meta.ErrorCode;
      Box.PreviewLoaded := Meta.Valid or (Meta.ErrorCode <> '');
    end
    else
    begin
      Box.PreviewLoaded := False;
      Box.PreviewValid := False;
      Box.PreviewError := 'Preview not loaded.';
    end;
    FBoxRows[I] := Box;
  end;
end;

procedure TPrintCenterController.RebuildNavigation;
var
  I, J: Integer;
  Rows: TArray<TIssuedLabelRow>;
  SelectedMode: Boolean;
begin
  SelectedMode := Length(FSelectedLabels) > 0;
  SetLength(FNavigationLabels, 0);
  if SelectedMode then
  begin
    Rows := SelectedRows;
    for I := 0 to High(Rows) do
    begin
      SetLength(FNavigationLabels, Length(FNavigationLabels) + 1);
      FNavigationLabels[High(FNavigationLabels)] := Rows[I].LabelID;
    end;
  end
  else
  begin
    for I := 0 to High(FCatalogRows) do
    begin
      SetLength(FNavigationLabels, Length(FNavigationLabels) + 1);
      FNavigationLabels[High(FNavigationLabels)] := FCatalogRows[I].LabelID;
    end;
  end;
  if Length(FNavigationLabels) = 0 then
    FCurrentPreviewLabelID := 0
  else
  begin
    J := -1;
    for I := 0 to High(FNavigationLabels) do
      if FNavigationLabels[I] = FCurrentPreviewLabelID then
      begin
        J := I;
        Break;
      end;
    if J < 0 then FCurrentPreviewLabelID := FNavigationLabels[0];
  end;
end;

function TPrintCenterController.ReadProofPreview(
  const Row: TIssuedLabelRow): TPrintCenterProofPreview;
var
  Snapshot: TIssuedSlipSnapshot;
  Binding: TPrintBinding;
begin
  Result := Default(TPrintCenterProofPreview);
  if (FCatalog = nil) or (Row.LabelID <= 0) or
     not IsEqualGUID(Row.DispatchUUID, FCurrentUUID) then
  begin
    Result.LabelID := Row.LabelID;
    Result.ErrorCode := 'PREVIEW_DISPATCH_NOT_ISSUED';
    Result.Detail := 'The selected proof does not belong to the current dispatch.';
    Exit;
  end;
  try
    Snapshot := FCatalog.ReadProof(FCurrentUUID, Row);
  except
    on E: EIssuedSlipMissingProof do
    begin
      Result.LabelID := Row.LabelID;
      Result.ItemID := Row.ItemID;
      Result.BoxID := Row.BoxID;
      Result.DispatchUUID := FCurrentUUID;
      Result.BoxNumber := Row.BoxNumber;
      Result.BoxTotal := Row.BoxTotal;
      Result.ErrorCode := 'PREVIEW_MISSING_BITMAP';
      Result.Detail := 'The immutable issued packing-slip bitmap is missing.';
      Exit;
    end;
    on E: Exception do
    begin
      Result.LabelID := Row.LabelID;
      Result.ItemID := Row.ItemID;
      Result.BoxID := Row.BoxID;
      Result.DispatchUUID := FCurrentUUID;
      Result.BoxNumber := Row.BoxNumber;
      Result.BoxTotal := Row.BoxTotal;
      Result.ErrorCode := 'PREVIEW_READ_FAILED';
      Result.Detail := E.Message;
      Exit;
    end;
  end;
  Binding := FBindingInfo;
  Result := BuildPreview(Row, Snapshot, Binding, True);
end;

function TPrintCenterController.ReadProofPreviewByLabel(
  LabelID: Int64): TPrintCenterProofPreview;
var
  Index: Integer;
begin
  Result := Default(TPrintCenterProofPreview);
  Index := FindRowIndexByLabel(LabelID);
  if Index < 0 then
  begin
    Result.LabelID := LabelID;
    Result.ErrorCode := 'PREVIEW_DISPATCH_NOT_ISSUED';
    Result.Detail := 'The requested issued label is not in the current dispatch.';
    Exit;
  end;
  Result := ReadProofPreview(FCatalogRows[Index]);
end;

function TPrintCenterController.ReadProofPreviewByItemBox(ItemID: Int64;
  BoxNumber: Integer): TPrintCenterProofPreview;
var
  Index: Integer;
begin
  Result := Default(TPrintCenterProofPreview);
  Index := FindRowIndexByItemNumber(ItemID, BoxNumber);
  if Index < 0 then
  begin
    Result.ErrorCode := 'PREVIEW_DISPATCH_NOT_ISSUED';
    Result.Detail := 'No box with that number exists for the selected item.';
    Exit;
  end;
  Result := ReadProofPreview(FCatalogRows[Index]);
end;

function TPrintCenterController.NavigationLabelAt(Index: Integer): Int64;
begin
  if (Index < 0) or (Index >= Length(FNavigationLabels)) then Result := 0
  else Result := FNavigationLabels[Index];
end;

function TPrintCenterController.ApplyProofPreview(Token: Int64;
  const Preview: TPrintCenterProofPreview): TPrintCenterOutcome;
var
  Index, EvictLabel: Int64;
  OrderIndex: Integer;
  Evicted: TPrintCenterProofPreview;
  I: Integer;
begin
  if not IsCurrentRequest(Token) then
  begin
    Result := pcoStaleResult;
    FLastOutcome := Result;
    FLastDetail := 'A newer dispatch or preview request superseded this preview.';
    Exit;
  end;
  if (not IsEqualGUID(Preview.DispatchUUID, FCurrentUUID)) or
     (FindRowIndexByLabel(Preview.LabelID) < 0) then
  begin
    Result := pcoStaleResult;
    FLastOutcome := Result;
    FLastDetail := 'The preview belongs to a different dispatch or stale label.';
    Exit;
  end;
  if FPreviewOrder.IndexOf(Preview.LabelID) < 0 then
    FPreviewOrder.Add(Preview.LabelID);
  FPreviewCache.AddOrSetValue(Preview.LabelID, Preview);
  while FPreviewCache.Count > PrintCenterMaxPreviewCacheEntries do
  begin
    EvictLabel := 0;
    OrderIndex := 0;
    for I := 0 to FPreviewOrder.Count - 1 do
    begin
      Index := FPreviewOrder[I];
      if (Index <> Preview.LabelID) and FPreviewCache.ContainsKey(Index) then
      begin
        EvictLabel := Index;
        OrderIndex := I;
        Break;
      end;
    end;
    if EvictLabel = 0 then Break;
    Evicted := Default(TPrintCenterProofPreview);
    FPreviewCache.AddOrSetValue(EvictLabel, Evicted);
    FPreviewCache.Remove(EvictLabel);
    FPreviewOrder.Delete(OrderIndex);
  end;
  FCurrentPreview := Preview;
  FCurrentPreviewLabelID := Preview.LabelID;
  // Update the visible row's preview status without storing an unbounded bitmap set.
  for I := 0 to High(FBoxRows) do
    if FBoxRows[I].LabelID = Preview.LabelID then
    begin
      FBoxRows[I].PreviewLoaded := True;
      FBoxRows[I].PreviewValid := Preview.Valid;
      FBoxRows[I].PreviewError := Preview.ErrorCode;
      Break;
    end;
  Result := pcoSuccess;
  FLastOutcome := Result;
  FLastDetail := Preview.Detail;
end;

function TPrintCenterController.LoadPreviewLabel(LabelID: Int64):
  TPrintCenterOutcome;
var
  Index: Integer;
  Token: Int64;
  Preview: TPrintCenterProofPreview;
begin
  if not FAuth.CanPreview then
  begin
    Result := pcoPermissionDenied;
    Exit;
  end;
  Index := FindRowIndexByLabel(LabelID);
  if Index < 0 then
  begin
    Result := pcoValidationFailed;
    FLastOutcome := Result;
    FLastDetail := 'The requested issued label is not in the current dispatch.';
    Exit;
  end;
  // A failed read says nothing about the stored proof, so read it again.
  if FPreviewCache.TryGetValue(LabelID, Preview) and
     (Preview.ErrorCode <> 'PREVIEW_READ_FAILED') then
  begin
    Token := BeginRequest;
    Result := ApplyProofPreview(Token, Preview);
    Exit;
  end;
  Token := BeginRequest;
  Preview := ReadProofPreview(FCatalogRows[Index]);
  Result := ApplyProofPreview(Token, Preview);
end;

function TPrintCenterController.PreviewByItemBox(ItemID: Int64;
  BoxNumber: Integer): TPrintCenterOutcome;
var
  Index: Integer;
begin
  Index := FindRowIndexByItemNumber(ItemID, BoxNumber);
  if Index < 0 then
  begin
    Result := pcoValidationFailed;
    FLastOutcome := Result;
    FLastDetail := 'No box with that number exists for the selected item; box numbers are item-scoped.';
    Exit;
  end;
  Result := LoadPreviewLabel(FCatalogRows[Index].LabelID);
end;

function TPrintCenterController.PreviewFirst: TPrintCenterOutcome;
begin
  if Length(FNavigationLabels) = 0 then Result := pcoEmptySelection
  else Result := LoadPreviewLabel(FNavigationLabels[0]);
end;

function TPrintCenterController.PreviewLast: TPrintCenterOutcome;
begin
  if Length(FNavigationLabels) = 0 then Result := pcoEmptySelection
  else Result := LoadPreviewLabel(FNavigationLabels[High(FNavigationLabels)]);
end;

function TPrintCenterController.PreviewPrevious: TPrintCenterOutcome;
var
  I, Current: Integer;
begin
  if Length(FNavigationLabels) = 0 then
  begin
    Result := pcoEmptySelection;
    Exit;
  end;
  Current := 0;
  for I := 0 to High(FNavigationLabels) do
    if FNavigationLabels[I] = FCurrentPreviewLabelID then
    begin
      Current := I;
      Break;
    end;
  if Current > 0 then Dec(Current);
  Result := LoadPreviewLabel(FNavigationLabels[Current]);
end;

function TPrintCenterController.PreviewNext: TPrintCenterOutcome;
var
  I, Current: Integer;
begin
  if Length(FNavigationLabels) = 0 then
  begin
    Result := pcoEmptySelection;
    Exit;
  end;
  Current := High(FNavigationLabels);
  for I := 0 to High(FNavigationLabels) do
    if FNavigationLabels[I] = FCurrentPreviewLabelID then
    begin
      Current := I;
      Break;
    end;
  if Current < High(FNavigationLabels) then Inc(Current);
  Result := LoadPreviewLabel(FNavigationLabels[Current]);
end;

function TPrintCenterController.BuildSummary(
  out Summary: TPrintCenterPrintSummary): TPrintCenterOutcome;
var
  Spec: TPrintSelectionSpec;
  Selections: TArray<TPrintSelection>;
  Row: TIssuedLabelRow;
  Meta: TPrintCenterProofPreview;
  I: Integer;
  StockQualified: Boolean;
  Gate: TPrintCenterGateDecision;
  J, BadProofs: Integer;
  FirstBadProof: string;
begin
  BadProofs := 0;
  Summary := Default(TPrintCenterPrintSummary);
  SetLength(FWarnings, 0);
  if not FAuth.CanPrepare then
  begin
    Result := pcoPermissionDenied;
    FLastOutcome := Result;
    FLastDetail := 'Authorized operator or supervisor access is required.';
    Exit;
  end;
  if Length(FSelectedLabels) = 0 then
  begin
    Result := pcoEmptySelection;
    FLastOutcome := Result;
    FLastDetail := 'Select at least one issued box.';
    Exit;
  end;
  if not BuildSelectedSpec(True, Spec) then
  begin
    Result := pcoEmptySelection;
    Exit;
  end;
  // For summary display, bypass only the additional-copy confirmation flag while
  // still validating copies, eligibility, identities and 10,000-label limit.
  Spec.Confirmed := True;
  Result := ResolveSelectedSpec(Spec, Selections);
  if Result <> pcoSuccess then Exit;
  Summary.SelectedBoxes := Length(Selections);
  Summary.CopiesPerLabel := FCopies;
  Summary.TotalPhysicalLabels := Int64(Summary.SelectedBoxes) * FCopies;
  Summary.AdditionalCopyConfirmationRequired := FCopies > 1;
  Summary.CopiesConfirmed := FCopiesConfirmed;
  Summary.SelectedLabelIDs := Copy(FSelectedLabels);
  SetLength(Summary.SelectedItemIDs, 0);
  Summary.ProfileID := FHeader.ProfileID;
  Summary.ProfileRevision := FHeader.ProfileRevision;
  Summary.QueueName := FBinding.QueueName;
  if Summary.QueueName = '' then Summary.QueueName := FHeader.QueueName;
  Summary.HostName := FBinding.HostName;
  Summary.Backend := FBinding.Backend;
  Summary.Model := FBinding.Model;
  Summary.Media := FBinding.Media;
  Summary.ThermalMode := FBinding.ThermalMode;
  Summary.WidthUm := FBinding.WidthUm;
  Summary.HeightUm := FBinding.HeightUm;
  if Summary.WidthUm = 0 then Summary.WidthUm := FHeader.WidthUm;
  if Summary.HeightUm = 0 then Summary.HeightUm := FHeader.HeightUm;
  StockQualified := FBinding.StockQualified and IsValidPrintCenterBinding(FBinding);
  for I := 0 to High(Selections) do
  begin
    J := FindRowIndexByLabel(Selections[I].LabelID);
    if J < 0 then Continue;
    Row := FCatalogRows[J];
    if FindArrayValue(Summary.SelectedItemIDs, Row.ItemID) < 0 then
    begin
      SetLength(Summary.SelectedItemIDs, Length(Summary.SelectedItemIDs) + 1);
      Summary.SelectedItemIDs[High(Summary.SelectedItemIDs)] := Row.ItemID;
    end;
    if FMetadata.TryGetValue(Row.LabelID, Meta) then
    begin
      if (Summary.WidthUm = 0) or (Summary.HeightUm = 0) then
      begin
        Summary.WidthUm := Meta.Stock.WidthUm;
        Summary.HeightUm := Meta.Stock.HeightUm;
      end;
      if not Meta.Valid then
      begin
        Inc(BadProofs);
        if BadProofs = 1 then
          FirstBadProof := 'box ' + IntToStr(Row.BoxNumber) + ': ' + Meta.Detail;
      end;
    end;
  end;
  Summary.SelectedProducts := Length(Summary.SelectedItemIDs);
  if BadProofs = 1 then
    AddWarning('A stored slip has a problem, ' + FirstBadProof)
  else if BadProofs > 1 then
    AddWarning(IntToStr(BadProofs) + ' stored slips have a problem. The first is ' + FirstBadProof);
  // Without an approved binding the hold flag is only the safe default.
  if FBindingInfo.OnHold and FBindingInfo.Approved then
    AddWarning('Print queue is held. Nothing can be printed until it is released.');
  // With no printer chosen, the checks of its approval would only repeat this.
  if FBinding.BindingHash = '' then
    AddWarning('No approved printer is chosen.')
  else
  begin
    if not IsValidPrintCenterBinding(FBinding) then
      AddWarning('The chosen printer is not approved for printing.');
    if (FHeader.ProfileID <> FBinding.ProfileID) or
       (FHeader.ProfileRevision <> FBinding.ProfileRevision) then
      AddWarning('The chosen printer does not match the label setup of this dispatch.');
    if not StockQualified then AddWarning('The label size of the chosen printer is not approved.');
  end;
  if FCopies > 1 then
  begin
    if not FCopiesConfirmed then
      AddWarning('The extra copies still have to be confirmed.')
    else
      AddWarning('Extra copies confirmed: ' + IntToStr(FCopies) + ' of each label.');
  end;
  Gate := EvaluatePrintCenterProductionGate(FPolicy, FBinding, StockQualified);
  Summary.ProductionGateCode := Gate.Code;
  Summary.StockQualified := StockQualified;
  Summary.ProductionSubmissionEnabled := Gate.Ready and BindingMatchesDispatch and
    (not FBindingInfo.OnHold);
  if Gate.Ready then
    Summary.QualificationStatus := 'Controller gate qualified; database/runtime authority remains authoritative.'
  else
    Summary.QualificationStatus := Gate.Code + ': ' + Gate.Detail;
  Summary.Warnings := Copy(FWarnings);
  Result := pcoSuccess;
  FLastOutcome := Result;
  FLastDetail := Summary.QualificationStatus;
end;

function TPrintCenterController.BuildConfirmation(
  out Confirmation: TPrintCenterConfirmation): TPrintCenterOutcome;
var
  Summary: TPrintCenterPrintSummary;
  I, J: Integer;
  Row: TIssuedLabelRow;
  Meta: TPrintCenterProofPreview;
  Products: string;
  HistoryCount: Integer;
  HasReprint: Boolean;
  Gate: TPrintCenterGateDecision;
  StockQualified: Boolean;
begin
  Confirmation := Default(TPrintCenterConfirmation);
  Result := BuildSummary(Summary);
  if Result <> pcoSuccess then
  begin
    Confirmation.DisabledReason := LastDetail;
    Exit;
  end;
  Confirmation.Summary := Summary;
  Confirmation.Header := FHeader;
  Products := '';
  for I := 0 to High(FProductRows) do
    if FProductRows[I].SelectedBoxCount > 0 then
    begin
      if Products <> '' then Products := Products + '; ';
      Products := Products + FProductRows[I].ProductName +
        ' (' + FProductRows[I].ProductCode + ', ' +
        IntToStr(FProductRows[I].SelectedBoxCount) + ' box(es))';
    end;
  Confirmation.ProductsText := Products;
  Confirmation.BoxScopeText := Format('%d selected box(es) across %d product item(s)',
    [Summary.SelectedBoxes, Summary.SelectedProducts]);
  if FBinding.BindingHash = '' then
    Confirmation.PrinterText := 'none selected'
  else
  begin
    Confirmation.PrinterText := FBinding.QueueName;
    if FBinding.HostName <> '' then
      Confirmation.PrinterText := Confirmation.PrinterText + ' on ' + FBinding.HostName;
    if FBinding.Model <> '' then
      Confirmation.PrinterText := Confirmation.PrinterText + ', ' + FBinding.Model;
    Confirmation.PrinterText := Confirmation.PrinterText + ', label setup ' +
      IntToStr(FBinding.ProfileID) + ' revision ' + IntToStr(FBinding.ProfileRevision);
  end;
  Confirmation.ApprovedStockText := Format('%d x %d um | qualified=%s',
    [Summary.WidthUm, Summary.HeightUm, BoolToStr(Summary.StockQualified, True)]);
  HistoryCount := 0;
  HasReprint := False;
  for I := 0 to High(FSelectedLabels) do
  begin
    J := FindRowIndexByLabel(FSelectedLabels[I]);
    if J >= 0 then
    begin
      Row := FCatalogRows[J];
      if Row.HasPrintHistory then
      begin
        Inc(HistoryCount);
        HasReprint := True;
      end;
      if FMetadata.TryGetValue(Row.LabelID, Meta) and Meta.Valid then
      begin
        if Confirmation.Header.CustomerName = '' then
          Confirmation.Header.CustomerName := Meta.CustomerName;
        if Confirmation.Header.PONumber = '' then
          Confirmation.Header.PONumber := Meta.PONumber;
      end;
    end;
  end;
  Confirmation.OriginalHistoryText := Format('%d of the selected labels already have print history.',
    [HistoryCount]);
  if HasReprint then
    Confirmation.ReprintWarning := 'Some of these labels already have print history. Printing one again needs a supervisor (Queue & Recovery, Prepare replacement).'
  else
    Confirmation.ReprintWarning := '';
  StockQualified := FBinding.StockQualified and IsValidPrintCenterBinding(FBinding);
  Gate := EvaluatePrintCenterProductionGate(FPolicy, FBinding, StockQualified);
  Confirmation.CanConfirm := Gate.Ready and
    (Summary.SelectedBoxes > 0) and
    ((Summary.CopiesPerLabel = 1) or Summary.CopiesConfirmed) and
    BindingMatchesDispatch and
    (not FBindingInfo.OnHold) and (not FRecoveryRequired) and
    (not FSubmitting);
  if Confirmation.CanConfirm then
    Confirmation.DisabledReason := ''
  else if not Gate.Ready then
    Confirmation.DisabledReason := Gate.Code + ': ' + Gate.Detail
  else if not BindingMatchesDispatch then
    Confirmation.DisabledReason := 'BINDING_UNAVAILABLE: The chosen printer does not match the label setup of this dispatch.'
  else if FRecoveryRequired then
    Confirmation.DisabledReason := 'An earlier print request is not settled. A supervisor must settle it first (Queue & Recovery).'
  else if FSubmitting then
    Confirmation.DisabledReason := 'A submission is already in progress.'
  else if (Summary.CopiesPerLabel > 1) and not Summary.CopiesConfirmed then
    Confirmation.DisabledReason := 'Additional copies require explicit confirmation.'
  else if FBindingInfo.OnHold then
    Confirmation.DisabledReason := 'Print queue is held.'
  else
    Confirmation.DisabledReason := 'Confirmation requirements are not met.';
  Result := pcoSuccess;
end;

function TPrintCenterController.BuildAgentStatus: TPrintCenterAgentStatus;
var
  QueueHoldKnown: Boolean;
begin
  QueueHoldKnown := IsValidPrintCenterBinding(FBinding) or (FCurrentUUID <> TGUID.Empty);
  Result := BuildPrintCenterAgentStatus(FBinding, FPolicy, QueueHoldKnown,
    FBindingInfo.OnHold, FCurrentUUID <> TGUID.Empty, FRecoveryRequired,
    'Protected reader contract gap: operator/supervisor readers do not expose live agent heartbeat, designated host, queue gate summary or printer qualification status.');
  if not IsValidPrintCenterBinding(FBinding) then
  begin
    Result.ConfiguredQueueKnown := False;
    Result.ProfileRevisionKnown := (FHeader.ProfileID > 0) and (FHeader.ProfileRevision > 0);
    if Result.ProfileRevisionKnown then
    begin
      Result.ProfileID := FHeader.ProfileID;
      Result.ProfileRevision := FHeader.ProfileRevision;
    end;
    Result.StockQualificationKnown := False;
  end;
end;

function TPrintCenterController.SubmitSelected(
  ExplicitConfirmation: Boolean): TPrintResult;
var
  Spec: TPrintSelectionSpec;
  Selections: TArray<TPrintSelection>;
  Gate: TPrintCenterGateDecision;
  StockQualified: Boolean;
  SelectionOutcome: TPrintCenterOutcome;
  Revalidation: TPrintCenterOutcome;
begin
  Result := Default(TPrintResult);
  FLastResult := Result;
  if FSubmitting then
  begin
    Result.Outcome := poOperationInProgress;
    FLastOutcome := pcoBusy;
    FLastDetail := 'A print submission is already in progress; repeated clicks are ignored.';
    Exit;
  end;
  if not FAuth.CanSubmit then
  begin
    Result.Outcome := poPermissionDenied;
    FLastOutcome := pcoPermissionDenied;
    FLastDetail := 'Authorized operator or supervisor access is required.';
    Exit;
  end;
  if not ExplicitConfirmation then
  begin
    Result.Outcome := poInvalidCopyCount;
    FLastOutcome := pcoConfirmationRequired;
    FLastDetail := 'Explicit confirmation is required before submission.';
    Exit;
  end;
  if FRecoveryRequired then
  begin
    Result.Outcome := poRecoveryRequired;
    Result.Recovery := proExistenceUnknown;
    Result.RecoveryRequiresSupervisor := True;
    FLastOutcome := pcoRecoveryRequired;
    FLastDetail := 'A previous request is unresolved; recover or resolve the recovery journal before another submission.';
    Exit;
  end;
  if (FCopies > 1) and not FCopiesConfirmed then
  begin
    Result.Outcome := poInvalidCopyCount;
    FLastOutcome := pcoConfirmationRequired;
    FLastDetail := 'Additional copies require explicit confirmation.';
    Exit;
  end;
  if (FBindingReader <> nil) and (Trim(FBindingHash) <> '') then
  begin
    Revalidation := RevalidateSelectedBinding;
    if Revalidation <> pcoSuccess then
    begin
      if Revalidation = pcoUnavailable then Result.Outcome := poDatabaseUnavailable
      else if Revalidation = pcoPermissionDenied then Result.Outcome := poPermissionDenied
      else Result.Outcome := poBindingUnavailable;
      Exit;
    end;
  end;
  StockQualified := FBinding.StockQualified and IsValidPrintCenterBinding(FBinding);
  Gate := EvaluatePrintCenterProductionGate(FPolicy, FBinding, StockQualified);
  if not Gate.Ready then
  begin
    Result.Outcome := Gate.ServiceOutcome;
    FLastOutcome := Gate.Outcome;
    FLastDetail := Gate.Code + ': ' + Gate.Detail;
    Exit;
  end;
  if not BindingMatchesDispatch then
  begin
    Result.Outcome := poBindingUnavailable;
    FLastOutcome := pcoBindingUnavailable;
    FLastDetail := 'Approved binding profile/revision does not match the issued dispatch.';
    Exit;
  end;
  if FBindingInfo.OnHold then
  begin
    Result.Outcome := poQueueHeld;
    FLastOutcome := pcoQualificationRequired;
    FLastDetail := 'Print queue is held; submission is blocked.';
    Exit;
  end;
  if not BuildSelectedSpec(True, Spec) then
  begin
    Result.Outcome := poEmptySelection;
    FLastOutcome := pcoEmptySelection;
    FLastDetail := 'Select at least one issued box.';
    Exit;
  end;
  // Revalidate the current immutable selection against the latest catalog before Prepare.
  SelectionOutcome := ResolveSelectedSpec(Spec, Selections);
  if SelectionOutcome <> pcoSuccess then
  begin
    Result.Outcome := poValidationFailed;
    FLastOutcome := pcoValidationFailed;
    FLastDetail := 'Selection revalidation failed before submission.';
    Exit;
  end;
  if not CheckPhysicalTestSubmission(Integer(Spec.Copies * Length(Selections))) then
  begin
    Result.Outcome := poProductionPrintingDisabled;
    FLastResult := Result;
    Exit;
  end;
  FSubmitting := True;
  try
    try
      Result := FRequests.Prepare(FCurrentUUID, Spec, FBinding.BindingHash, nil, '');
      if Result.Outcome <> poSuccess then
      begin
        FLastResult := Result;
        FLastOutcome := MapOutcome(Result.Outcome);
        FLastDetail := PrintCenterOutcomeCode(FLastOutcome) + ': prepare did not succeed.';
        if Result.RecoveryRequiresSupervisor or (Result.Outcome = poRecoveryRequired) then
          FRecoveryRequired := True;
        Exit;
      end;
      FPreparedUUID := Result.UUID;
      FPrepared := True;
      FPreparedLabelCount := Result.Summary.TotalLabels;
      Result := FRequests.SubmitPending;
      FLastResult := Result;
      FLastOutcome := MapOutcome(Result.Outcome);
      if Result.Outcome in [poSuccess, poIdempotentReplay] then
      begin
        FPrepared := False;
        FPreparedUUID := TGUID.Empty;
        FPreparedLabelCount := 0;
        FRecoveryRequired := False;
        FLastDetail := 'Request accepted into the protected queue; physical output remains separate.';
      end
      else
      begin
        FLastDetail := 'Submission outcome: ' + PrintCenterOutcomeCode(FLastOutcome) + '.';
        if Result.RecoveryRequiresSupervisor or
           (Result.Outcome in [poRecoveryRequired, poCommitOutcomeUnknown, poTransactionConflict]) then
          FRecoveryRequired := True;
      end;
    except
      on E: Exception do
      begin
        Result := Default(TPrintResult);
        Result.UUID := FPreparedUUID;
        Result.Outcome := poRecoveryRequired;
        Result.Recovery := proExistenceUnknown;
        Result.RecoveryRequiresSupervisor := True;
        FLastResult := Result;
        FLastOutcome := pcoRecoveryRequired;
        FLastDetail := 'Submission outcome is unknown; do not retry automatically.';
        FRecoveryRequired := True;
      end;
    end;
  finally
    FSubmitting := False;
  end;
end;

function TPrintCenterController.SubmitPrepared: TPrintResult;
var
  Gate: TPrintCenterGateDecision;
  StockQualified: Boolean;
  Revalidation: TPrintCenterOutcome;
begin
  Result := Default(TPrintResult);
  FLastResult := Result;
  if not FAuth.CanSubmit then
  begin
    Result.Outcome := poPermissionDenied;
    FLastOutcome := pcoPermissionDenied;
    FLastDetail := 'Authorized operator or supervisor access is required.';
    Exit;
  end;
  if FSubmitting then
  begin
    Result.Outcome := poOperationInProgress;
    FLastOutcome := pcoBusy;
    FLastDetail := 'A print operation is already in progress.';
    Exit;
  end;
  if FRecoveryRequired then
  begin
    Result.Outcome := poRecoveryRequired;
    Result.Recovery := proExistenceUnknown;
    Result.RecoveryRequiresSupervisor := True;
    FLastOutcome := pcoRecoveryRequired;
    FLastDetail := 'A previous request is unresolved; recover or resolve the recovery journal before submission.';
    Exit;
  end;
  if not FPrepared then
  begin
    Result.Outcome := poRecoveryRequired;
    Result.Recovery := proExistenceUnknown;
    Result.RecoveryRequiresSupervisor := True;
    FLastOutcome := pcoRecoveryRequired;
    FLastDetail := 'No prepared request is available for final submission.';
    Exit;
  end;
  if (FBindingReader <> nil) and (Trim(FBindingHash) <> '') then
  begin
    Revalidation := RevalidateSelectedBinding;
    if Revalidation <> pcoSuccess then
    begin
      if Revalidation = pcoUnavailable then Result.Outcome := poDatabaseUnavailable
      else if Revalidation = pcoPermissionDenied then Result.Outcome := poPermissionDenied
      else Result.Outcome := poBindingUnavailable;
      // The prepared request still exists in durable pending state. Invalidate
      // the local handle and require explicit readback recovery rather than
      // allowing repeated submission attempts under changed binding authority.
      InvalidatePreparedForRecovery;
      FLastResult := Result;
      FLastOutcome := Revalidation;
      FLastDetail := 'Prepared request binding revalidation failed: ' + FLastDetail;
      Exit;
    end;
  end;
  StockQualified := FBinding.StockQualified and IsValidPrintCenterBinding(FBinding);
  Gate := EvaluatePrintCenterProductionGate(FPolicy, FBinding, StockQualified);
  if not Gate.Ready then
  begin
    Result.Outcome := Gate.ServiceOutcome;
    FLastResult := Result;
    FLastOutcome := Gate.Outcome;
    FLastDetail := Gate.Code + ': ' + Gate.Detail;
    InvalidatePreparedForRecovery;
    Exit;
  end;
  if not BindingMatchesDispatch then
  begin
    Result.Outcome := poBindingUnavailable;
    FLastResult := Result;
    FLastOutcome := pcoBindingUnavailable;
    FLastDetail := 'Approved binding profile/revision does not match the issued dispatch.';
    InvalidatePreparedForRecovery;
    Exit;
  end;
  if FBindingInfo.OnHold then
  begin
    Result.Outcome := poQueueHeld;
    FLastResult := Result;
    FLastOutcome := pcoQualificationRequired;
    FLastDetail := 'Print queue is held; submission is blocked.';
    Exit;
  end;
  if not CheckPhysicalTestSubmission(FPreparedLabelCount,
    UpperCase(Copy(GUIDToString(FPreparedUUID), 2, 36))) then
  begin
    Result.Outcome := poProductionPrintingDisabled;
    FLastResult := Result;
    InvalidatePreparedForRecovery;
    Exit;
  end;
  FSubmitting := True;
  try
    try
      Result := FRequests.SubmitPending;
      FLastResult := Result;
      FLastOutcome := MapOutcome(Result.Outcome);
      if Result.Outcome in [poSuccess, poIdempotentReplay] then
      begin
        FPrepared := False;
        FPreparedUUID := TGUID.Empty;
        FPreparedLabelCount := 0;
        FRecoveryRequired := False;
        FLastDetail := 'Prepared request accepted into the protected queue; physical output remains separate.';
      end
      else
      begin
        FLastDetail := 'Submission outcome: ' + PrintCenterOutcomeCode(FLastOutcome) + '.';
        if Result.RecoveryRequiresSupervisor or
           (Result.Outcome in [poRecoveryRequired, poCommitOutcomeUnknown, poTransactionConflict]) then
          FRecoveryRequired := True;
        // A deterministic rejection invalidates the local prepared handle. Durable
        // pending remains for explicit recovery readback; only a pre-submit
        // database outage or queue hold may be retried with the same prepared token.
        if not (Result.Outcome in [poDatabaseUnavailable, poQueueHeld]) then
          InvalidatePreparedForRecovery;
      end;
    except
      on E: Exception do
      begin
        Result := Default(TPrintResult);
        Result.UUID := FPreparedUUID;
        Result.Outcome := poRecoveryRequired;
        Result.Recovery := proExistenceUnknown;
        Result.RecoveryRequiresSupervisor := True;
        FLastResult := Result;
        FLastOutcome := pcoRecoveryRequired;
        FLastDetail := 'Submission outcome is unknown; do not retry automatically.';
        FRecoveryRequired := True;
      end;
    end;
  finally
    FSubmitting := False;
  end;
end;

function TPrintCenterController.PrepareReplacement(const Category, Reason,
  Evidence: string; const PriorAttempts: TArray<TPrintSelection>;
  ExplicitlyConfirmed: Boolean): TPrintResult;
var
  Spec: TPrintSelectionSpec;
  Selections: TArray<TPrintSelection>;
  Gate: TPrintCenterGateDecision;
  StockQualified: Boolean;
  CombinedReason: string;
  I: Integer;
  Revalidation: TPrintCenterOutcome;
begin
  Result := Default(TPrintResult);
  if not FAuth.CanReissue then
  begin
    Result.Outcome := poSupervisorApprovalRequired;
    Result.RecoveryRequiresSupervisor := True;
    FLastOutcome := pcoPermissionDenied;
    FLastDetail := 'Supervisor authorization is required for a linked replacement.';
    Exit;
  end;
  if FSubmitting then
  begin
    Result.Outcome := poOperationInProgress;
    FLastOutcome := pcoBusy;
    FLastDetail := 'A print submission is already in progress.';
    Exit;
  end;
  if not ExplicitlyConfirmed then
  begin
    Result.Outcome := poInvalidCopyCount;
    FLastOutcome := pcoConfirmationRequired;
    FLastDetail := 'Replacement requires explicit supervisor confirmation.';
    Exit;
  end;
  if (Category <> 'DAMAGED_LABEL') and (Category <> 'MISSING_LABEL') then
  begin
    Result.Outcome := poValidationFailed;
    FLastOutcome := pcoValidationFailed;
    FLastDetail := 'Replacement category must be DAMAGED_LABEL or MISSING_LABEL.';
    Exit;
  end;
  if not ValidCenterText(Reason, 200) or not ValidCenterText(Evidence, 180) then
  begin
    Result.Outcome := poValidationFailed;
    FLastOutcome := pcoValidationFailed;
    FLastDetail := 'Bounded non-empty replacement reason and evidence are required.';
    Exit;
  end;
  if Length(PriorAttempts) = 0 then
  begin
    Result.Outcome := poValidationFailed;
    FLastOutcome := pcoValidationFailed;
    FLastDetail := 'Replacement requires at least one prior attempt identity per selected label.';
    Exit;
  end;
  if not BuildSelectedSpec(True, Spec) then
  begin
    Result.Outcome := poEmptySelection;
    FLastOutcome := pcoEmptySelection;
    FLastDetail := 'Select the issued label(s) to replace.';
    Exit;
  end;
  Spec.Copies := 1;
  Spec.Confirmed := True;
  if ResolveSelectedSpec(Spec, Selections) <> pcoSuccess then
  begin
    Result.Outcome := poValidationFailed;
    FLastOutcome := pcoValidationFailed;
    FLastDetail := 'Replacement selection failed validation.';
    Exit;
  end;
  if Length(PriorAttempts) <> Length(Selections) then
  begin
    Result.Outcome := poValidationFailed;
    FLastOutcome := pcoValidationFailed;
    FLastDetail := 'Provide exactly one prior attempt per selected label.';
    Exit;
  end;
  for I := 0 to High(PriorAttempts) do
    if PriorAttempts[I].PriorID <= 0 then
    begin
      Result.Outcome := poValidationFailed;
      FLastOutcome := pcoValidationFailed;
      FLastDetail := 'Each replacement row requires a positive prior attempt identity.';
      Exit;
    end;
  CombinedReason := TrimReason(Category + ': ' + Reason + ' | Evidence: ' + Evidence);
  if (CombinedReason = '') or (Length(CombinedReason) > 500) then
  begin
    Result.Outcome := poValidationFailed;
    FLastOutcome := pcoValidationFailed;
    FLastDetail := 'Replacement reason and evidence must fit within 500 characters.';
    Exit;
  end;
  if (FBindingReader <> nil) and (Trim(FBindingHash) <> '') then
  begin
    Revalidation := RevalidateSelectedBinding;
    if Revalidation <> pcoSuccess then
    begin
      if Revalidation = pcoUnavailable then Result.Outcome := poDatabaseUnavailable
      else if Revalidation = pcoPermissionDenied then Result.Outcome := poPermissionDenied
      else Result.Outcome := poBindingUnavailable;
      Exit;
    end;
  end;
  StockQualified := FBinding.StockQualified and IsValidPrintCenterBinding(FBinding);
  Gate := EvaluatePrintCenterProductionGate(FPolicy, FBinding, StockQualified);
  if not Gate.Ready then
  begin
    Result.Outcome := Gate.ServiceOutcome;
    FLastOutcome := Gate.Outcome;
    FLastDetail := Gate.Code + ': ' + Gate.Detail;
    Exit;
  end;
  if not BindingMatchesDispatch then
  begin
    Result.Outcome := poBindingUnavailable;
    FLastOutcome := pcoBindingUnavailable;
    FLastDetail := 'Approved binding profile/revision does not match the issued dispatch.';
    Exit;
  end;
  if FBindingInfo.OnHold then
  begin
    Result.Outcome := poQueueHeld;
    FLastOutcome := pcoQualificationRequired;
    FLastDetail := 'Print queue is held; replacement is blocked.';
    Exit;
  end;
  FSubmitting := True;
  try
    try
      Result := FRequests.Prepare(FCurrentUUID, Spec, FBinding.BindingHash,
        PriorAttempts, CombinedReason);
      FLastResult := Result;
      FLastOutcome := MapOutcome(Result.Outcome);
      if Result.Outcome = poSuccess then
      begin
        FPreparedUUID := Result.UUID;
        FPrepared := True;
        FPreparedLabelCount := Length(Selections);
        FLastDetail := 'Linked replacement prepared; explicit final submission is still required.';
      end
      else
      begin
        if Result.RecoveryRequiresSupervisor or (Result.Outcome = poRecoveryRequired) then
          FRecoveryRequired := True;
        FLastDetail := 'Replacement preparation outcome: ' + PrintCenterOutcomeCode(FLastOutcome) + '.';
      end;
    except
      on E: Exception do
      begin
        Result := Default(TPrintResult);
        Result.Outcome := poRecoveryRequired;
        Result.Recovery := proExistenceUnknown;
        Result.RecoveryRequiresSupervisor := True;
        FLastOutcome := pcoRecoveryRequired;
        FLastDetail := 'Replacement preparation outcome is unknown; do not retry automatically.';
        FRecoveryRequired := True;
      end;
    end;
  finally
    FSubmitting := False;
  end;
end;

function TPrintCenterController.RecoverPending: TPrintResult;
begin
  Result := Default(TPrintResult);
  if not FAuth.CanPreview then
  begin
    Result.Outcome := poPermissionDenied;
    Exit;
  end;
  Result := FRequests.RecoverPending;
  FLastResult := Result;
  FLastOutcome := MapOutcome(Result.Outcome);
  FLastDetail := 'Recovery readback outcome: ' + PrintCenterOutcomeCode(FLastOutcome) + '.';
  if Result.RecoveryRequiresSupervisor or (Result.Outcome = poRecoveryRequired) then
    FRecoveryRequired := True
  else if (Result.Outcome in [poSuccess, poIdempotentReplay]) or
          (Result.Recovery in [proCompletedWithEvidence, proNone]) then
  begin
    FRecoveryRequired := False;
    FPrepared := False;
    FPreparedUUID := TGUID.Empty;
    FPreparedLabelCount := 0;
  end;
end;

function TPrintCenterController.ReleasePreviewResources: TPrintCenterOutcome;
begin
  ClearPreviewCache;
  Result := pcoSuccess;
  FLastOutcome := Result;
  FLastDetail := 'Preview bitmap resources released.';
end;

function ContainsLabelInArray(const Values: TArray<Int64>; Value: Int64): Boolean;
var
  I: Integer;
begin
  for I := 0 to High(Values) do
    if Values[I] = Value then Exit(True);
  Result := False;
end;

function FindArrayValue(const Values: TArray<Int64>; Value: Int64): Integer;
var
  I: Integer;
begin
  for I := 0 to High(Values) do
    if Values[I] = Value then Exit(I);
  Result := -1;
end;

end.

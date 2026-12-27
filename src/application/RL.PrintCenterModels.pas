unit RL.PrintCenterModels;

interface

uses
  System.SysUtils,
  RL.IssuedLabelCatalog,
  RL.PrintRequestTypes,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrinterProfile;

const
  PrintCenterMaxCopiesPerLabel = 100;
  PrintCenterMaxExpandedLabels = 10000;
  PrintCenterMaxPreviewCacheEntries = 32;
  PrintCenterMaxQueueRows = 100;
  PrintCenterMaxSearchRows = 100;

type
  TPrintCenterOutcome = (
    pcoSuccess,
    pcoValidationFailed,
    pcoEmptySelection,
    pcoInvalidRange,
    pcoInvalidCopyCount,
    pcoConfirmationRequired,
    pcoStaleResult,
    pcoBusy,
    pcoUnavailable,
    pcoContractGap,
    pcoPermissionDenied,
    pcoRecoveryRequired,
    pcoProductionDisabled,
    pcoBackendUnavailable,
    pcoQualificationRequired,
    pcoBindingUnavailable
  );

  TPrintCenterEligibility = (
    pceEligible,
    pceHistoricalClosed,
    pceHistoricalCancelled,
    pceSuperseded,
    pceDraft,
    pceUnavailable
  );

  TPrintCenterPreviewKind = (pcpkNone, pcpkDraft, pcpkHistorical, pcpkPrintableIssued);

  TPrintCenterSelectionState = (pcssNone, pcssPartial, pcssAll);

  TPrintCenterQueueStatus = (
    pcsPrepared,
    pcsProcessing,
    pcsSubmitted,
    pcsFailedSafe,
    pcsUnknown,
    pcsCancelled,
    pcsPhysicallyConfirmed,
    pcsRecoveryRequired,
    pcsUnavailable
  );

  TPrintCenterQueueOutcome = (
    pqoSuccess,
    pqoValidationFailed,
    pqoBusy,
    pqoStaleResult,
    pqoContractGap,
    pqoDatabaseUnavailable,
    pqoPermissionDenied,
    pqoRecoveryRequired
  );

  TPrintCenterAuthorization = record
    RoleName: string;
    IsSupervisor: Boolean;
    CanSearch: Boolean;
    CanSelect: Boolean;
    CanPreview: Boolean;
    CanPrepare: Boolean;
    CanSubmit: Boolean;
    CanCancel: Boolean;
    CanReconcile: Boolean;
    CanReissue: Boolean;
    CanResolveJournal: Boolean;
    CanObservePhysical: Boolean;
  end;

  TPrintCenterProductionPolicy = record
    SubmissionQualified: Boolean;
    PhysicalBackendAvailable: Boolean;
    RendererQualified: Boolean;
    ApprovedStockQualified: Boolean;
    ProfileApproved: Boolean;
  end;

  TPrintCenterGateDecision = record
    Ready: Boolean;
    Code: string;
    Detail: string;
    ServiceOutcome: TPrintOutcome;
    Outcome: TPrintCenterOutcome;
  end;

  TPrintCenterApprovedBinding = record
    BindingHash: string;
    ProfileHash: string;
    ProfileName: string;
    QueueName: string;
    HostName: string;
    Model: string;
    Backend: string;
    Media: string;
    ThermalMode: string;
    QualificationStatus: string;
    QualificationState: string;
    ApprovalStatus: string;
    ContextID: Int64;
    StockIdentity: Int64;
    StockRevision: Integer;
    ApprovedUTC: TDateTime;
    ProfileID: Int64;
    ProfileRevision: Integer;
    WidthUm: Integer;
    HeightUm: Integer;
    Active: Boolean;
    Revoked: Boolean;
    StockQualified: Boolean;
    ProfileApproved: Boolean;
    Available: Boolean;
  end;

  TPrintCenterBindingOutcome = (
    pboSuccess,
    pboValidationFailed,
    pboDatabaseUnavailable,
    pboPermissionDenied,
    pboContractGap,
    pboUnavailable
  );

  TPrintCenterBindingRecord = record
    BindingHash: string;
    ContextID: Int64;
    ProfileID: Int64;
    ProfileRevision: Integer;
    ProfileHash: string;
    ProfileName: string;
    QueueName: string;
    StockIdentity: Int64;
    StockRevision: Integer;
    Active: Boolean;
    Revoked: Boolean;
    QualificationState: string;
    ApprovalStatus: string;
    ApprovedUTC: TDateTime;
  end;

  TPrintCenterBindingPage = record
    Outcome: TPrintCenterBindingOutcome;
    Items: TArray<TPrintCenterBindingRecord>;
    Detail: string;
    HasMore: Boolean;
    NextHash: string;
  end;

  TPrintCenterBindingRead = record
    Outcome: TPrintCenterBindingOutcome;
    Found: Boolean;
    Binding: TPrintCenterBindingRecord;
    Detail: string;
  end;

  IPrintCenterBindingReader = interface
    ['{6D8C8FC7-C2D6-4D5B-8C5D-3C6B4F7E9A14}']
    function ListBindings(IncludeInactive: Boolean; const AfterHash: string;
      MaxRows: Integer): TPrintCenterBindingPage;
    function ReadBinding(const BindingHash: string): TPrintCenterBindingRead;
  end;

  TPrintCenterDispatchHeader = record
    DispatchUUID: TGUID;
    DispatchID: Int64;
    ProfileID: Int64;
    Revision: Integer;
    ProfileRevision: Integer;
    WidthUm, HeightUm: Integer;
    DispatchNumber, State, CustomerName, DeliveryAddress, PONumber,
    LabelName, QueueName, Binding: string;
    HasDispatchDate, HasPODate: Boolean;
    DispatchDate, PODate: TDateTime;
    Eligibility: TPrintCenterEligibility;
    IsHistorical: Boolean;
  end;

  TPrintCenterProductRow = record
    ItemID: Int64;
    ProductID: Int64;
    ProductCode: string;
    ProductName: string;
    LabelName: string;
    TotalQuantity: Int64;
    BoxCount: Integer;
    SelectedBoxCount: Integer;
    SelectionState: TPrintCenterSelectionState;
    PrintEligible: Boolean;
  end;

  TPrintCenterBoxRow = record
    ItemID: Int64;
    ProductID: Int64;
    BoxID: Int64;
    LabelID: Int64;
    LineNumber: Integer;
    BoxNumber: Integer;
    BoxTotal: Integer;
    Quantity: Int64;
    PackingText: string;
    ProductCode: string;
    ProductName: string;
    LabelName: string;
    State: string;
    PrintEligible: Boolean;
    HasPrintHistory: Boolean;
    Selected: Boolean;
    PreviewLoaded: Boolean;
    PreviewValid: Boolean;
    PreviewError: string;
  end;

  TPrintCenterProofPreview = record
    LabelID: Int64;
    ItemID: Int64;
    BoxID: Int64;
    DispatchUUID: TGUID;
    Valid: Boolean;
    Printable: Boolean;
    Kind: TPrintCenterPreviewKind;
    ErrorCode: string;
    Detail: string;
    LabelName: string;
    CustomerName: string;
    DeliveryAddress: string;
    PONumber: string;
    PackingText: string;
    Quantity: Int64;
    HasDispatchDate, HasPODate: Boolean;
    DispatchDate, PODate: TDateTime;
    BoxNumber: Integer;
    BoxTotal: Integer;
    ProfileID: Int64;
    ProfileRevision: Integer;
    Stock: TSlipStock;
    Geometry: TSlipGeometry;
    BitmapBytes: TBytes;
    SHA256: string;
    Historical: Boolean;
  end;

  TPrintCenterPrintSummary = record
    SelectedProducts: Integer;
    SelectedBoxes: Integer;
    CopiesPerLabel: Integer;
    TotalPhysicalLabels: Int64;
    ProfileID: Int64;
    ProfileRevision: Integer;
    WidthUm: Integer;
    HeightUm: Integer;
    QueueName: string;
    HostName: string;
    Backend: string;
    Model: string;
    Media: string;
    ThermalMode: string;
    QualificationStatus: string;
    ProductionGateCode: string;
    StockQualified: Boolean;
    AdditionalCopyConfirmationRequired: Boolean;
    CopiesConfirmed: Boolean;
    ProductionSubmissionEnabled: Boolean;
    Warnings: TArray<string>;
    SelectedLabelIDs: TArray<Int64>;
    SelectedItemIDs: TArray<Int64>;
  end;

  TPrintCenterConfirmation = record
    Header: TPrintCenterDispatchHeader;
    Summary: TPrintCenterPrintSummary;
    ProductsText: string;
    BoxScopeText: string;
    PrinterText: string;
    ApprovedStockText: string;
    OriginalHistoryText: string;
    ReprintWarning: string;
    CanConfirm: Boolean;
    DisabledReason: string;
  end;

  TPrintCenterAgentStatus = record
    ConfiguredQueueKnown: Boolean;
    ConfiguredQueue: string;
    DesignatedHostKnown: Boolean;
    DesignatedHost: string;
    AgentAvailabilityKnown: Boolean;
    AgentAvailability: string;
    LastHeartbeatKnown: Boolean;
    LastHeartbeatText: string;
    QueueHoldKnown: Boolean;
    QueueHeld: Boolean;
    ProfileRevisionKnown: Boolean;
    ProfileID: Int64;
    ProfileRevision: Integer;
    StockQualificationKnown: Boolean;
    StockQualified: Boolean;
    BackendAvailabilityKnown: Boolean;
    BackendAvailable: Boolean;
    BackendState: string;
    RecoveryRequiredKnown: Boolean;
    RecoveryRequired: Boolean;
    ContractGapDetail: string;
  end;

  TPrintCenterQueueAttempt = record
    AttemptID: Int64;
    JobID: Int64;
    JobItemID: Int64;
    LabelID: Int64;
    PriorID: Int64;
    CopyNumber: Integer;
    AttemptNumber: Integer;
    Outcome: string;
    Disposition: string;
    DecisionReason: string;
    DocumentTag: string;
    QueueName: string;
    SpoolID: Int64;
    ByteCount: Int64;
    OnHold: Boolean;
    UpdatedUTC: TDateTime;
    Status: TPrintCenterQueueStatus;
    ErrorReason: string;
    ErrorReasonKnown: Boolean;
    IsReplacement: Boolean;
    ConfirmedPhysical: Boolean;
    VoidWaste: Boolean;
    ObservationCount: Integer;
    LastObservationEvent: string;
    LastObservationReason: string;
    HasLastObservationUTC: Boolean;
    LastObservationUTC: TDateTime;
    RecoveryRequired: Boolean;
  end;

  TPrintCenterQueueJob = record
    Known: Boolean;
    JobID: Int64;
    RequestUUID: string;
    DispatchID: Int64;
    DispatchNumber: string;
    DispatchRevision: Integer;
    CustomerID: Int64;
    CustomerCode: string;
    CustomerName: string;
    RequestedBy: string;
    RequesterID: Int64;
    RequestType: string;
    IsReplacement: Boolean;
    ReplacementCount: Integer;
    FirstPriorAttemptID: Int64;
    QueueName: string;
    CurrentStatus: string;
    QueueState: string;
    RequestedUTC: TDateTime;
    LastActivityUTC: TDateTime;
    LabelCount: Integer;
    CopyCount: Integer;
    PreparedCount: Integer;
    ProcessingCount: Integer;
    SubmittedCount: Integer;
    PendingCount: Integer;
    UnknownCount: Integer;
    FailedSafeCount: Integer;
    CancelledCount: Integer;
    ConfirmedPhysicalCount: Integer;
    RecoveryRequired: Boolean;
    OnHold: Boolean;
    FailureCode: string;
    FailureReason: string;
    FailureReasonKnown: Boolean;
    MetadataUnavailable: Boolean;
    ContractGapDetail: string;
  end;

  TPrintCenterQueueFilter = record
    JobID: Int64;
    DispatchNumber: string;
    RequestUUID: string;
    CustomerName: string;
    Requester: string;
    Status: string;
    RecoveryRequiredOnly: Boolean;
    HasFromDate: Boolean;
    HasToDate: Boolean;
    FromDate: TDateTime;
    ToDate: TDateTime;
    IncludeHistorical: Boolean;
    AfterID: Int64;
    MaxRows: Integer;
  end;

  TPrintCenterQueuePage = record
    Outcome: TPrintCenterQueueOutcome;
    Jobs: TArray<TPrintCenterQueueJob>;
    Detail: string;
    ContractGapDetail: string;
    HasMore: Boolean;
    NextCursor: Int64;
  end;

  TPrintCenterQueueDetail = record
    Outcome: TPrintCenterQueueOutcome;
    Job: TPrintCenterQueueJob;
    Attempts: TArray<TPrintCenterQueueAttempt>;
    Detail: string;
    ContractGapDetail: string;
  end;

function PrintCenterOutcomeCode(Outcome: TPrintCenterOutcome): string;
function PrintCenterQueueOutcomeCode(Outcome: TPrintCenterQueueOutcome): string;
function PrintCenterBindingOutcomeCode(Outcome: TPrintCenterBindingOutcome): string;
function QueueStatusSqlState(Status: TPrintCenterQueueStatus): string;
function PrintCenterApprovedBindingFromRecord(
  const Rec: TPrintCenterBindingRecord): TPrintCenterApprovedBinding;
function EmptyPrintCenterBindingRecord: TPrintCenterBindingRecord;
function PrintCenterAuthorizationForRole(const RoleName: string):
  TPrintCenterAuthorization;
function DefaultPrintCenterProductionPolicy: TPrintCenterProductionPolicy;
function PhysicalTestPrintCenterPolicy(const TestModeActive: Boolean):
  TPrintCenterProductionPolicy;
function EvaluatePrintCenterProductionGate(
  const Policy: TPrintCenterProductionPolicy; const Binding: TPrintCenterApprovedBinding;
  const StockQualified: Boolean): TPrintCenterGateDecision;
function PrintCenterBindingFromProfile(const Profile: TPrinterProfile;
  const BindingHash, QualificationStatus: string): TPrintCenterApprovedBinding;
function IsValidPrintCenterBinding(const Binding: TPrintCenterApprovedBinding): Boolean;
function EmptyPrintCenterAgentStatus: TPrintCenterAgentStatus;
function BuildPrintCenterAgentStatus(const Binding: TPrintCenterApprovedBinding;
  const Policy: TPrintCenterProductionPolicy; const QueueHoldKnown, QueueHeld,
  RecoveryRequiredKnown, RecoveryRequired: Boolean;
  const ContractGapDetail: string = ''): TPrintCenterAgentStatus;
function QueueStatusFromCopyStatus(const Row: TPrintCopyStatus): TPrintCenterQueueStatus;
function QueueStatusLabel(Status: TPrintCenterQueueStatus): string;
function QueueStatusRequiresRecovery(Status: TPrintCenterQueueStatus): Boolean;
function QueueStatusIsPhysical(Status: TPrintCenterQueueStatus): Boolean;
function PrintOutcomeToCenterOutcome(Outcome: TPrintOutcome): TPrintCenterOutcome;
function PrintCenterEligibilityForRow(const Row: TIssuedLabelRow): TPrintCenterEligibility;

implementation

function PrintCenterOutcomeCode(Outcome: TPrintCenterOutcome): string;
const
  Codes: array[TPrintCenterOutcome] of string = (
    'SUCCESS', 'VALIDATION_FAILED', 'EMPTY_SELECTION', 'INVALID_RANGE',
    'INVALID_COPY_COUNT', 'CONFIRMATION_REQUIRED', 'STALE_RESULT', 'BUSY',
    'UNAVAILABLE', 'CONTRACT_GAP', 'PERMISSION_DENIED', 'RECOVERY_REQUIRED',
    'PRODUCTION_PRINTING_DISABLED', 'BACKEND_UNAVAILABLE',
    'QUALIFICATION_REQUIRED', 'BINDING_UNAVAILABLE'
  );
begin
  Result := Codes[Outcome];
end;

function PrintCenterQueueOutcomeCode(Outcome: TPrintCenterQueueOutcome): string;
const
  Codes: array[TPrintCenterQueueOutcome] of string = (
    'SUCCESS', 'VALIDATION_FAILED', 'BUSY', 'STALE_RESULT', 'CONTRACT_GAP',
    'DATABASE_UNAVAILABLE', 'PERMISSION_DENIED', 'RECOVERY_REQUIRED'
  );
begin
  Result := Codes[Outcome];
end;

function PrintCenterBindingOutcomeCode(Outcome: TPrintCenterBindingOutcome): string;
const
  Codes: array[TPrintCenterBindingOutcome] of string = (
    'SUCCESS', 'VALIDATION_FAILED', 'DATABASE_UNAVAILABLE',
    'PERMISSION_DENIED', 'CONTRACT_GAP', 'UNAVAILABLE'
  );
begin
  Result := Codes[Outcome];
end;

function QueueStatusSqlState(Status: TPrintCenterQueueStatus): string;
begin
  case Status of
    pcsPrepared: Result := 'PREPARED';
    pcsProcessing: Result := 'PROCESSING';
    pcsSubmitted: Result := 'SUBMITTED';
    pcsFailedSafe: Result := 'FAILED_SAFE';
    pcsUnknown: Result := 'UNKNOWN';
    pcsCancelled: Result := 'CANCELLED';
    pcsPhysicallyConfirmed: Result := 'PHYSICALLY_CONFIRMED';
    pcsRecoveryRequired: Result := 'RECOVERY_REQUIRED';
  else
    Result := '';
  end;
end;

function EmptyPrintCenterBindingRecord: TPrintCenterBindingRecord;
begin
  Result := Default(TPrintCenterBindingRecord);
end;

function PrintCenterApprovedBindingFromRecord(
  const Rec: TPrintCenterBindingRecord): TPrintCenterApprovedBinding;
begin
  Result := Default(TPrintCenterApprovedBinding);
  Result.BindingHash := Rec.BindingHash;
  Result.ProfileHash := Rec.ProfileHash;
  Result.ProfileName := Rec.ProfileName;
  Result.QueueName := Rec.QueueName;
  Result.QualificationState := Rec.QualificationState;
  Result.ApprovalStatus := Rec.ApprovalStatus;
  Result.QualificationStatus := Rec.QualificationState + ' / ' + Rec.ApprovalStatus;
  Result.ContextID := Rec.ContextID;
  Result.StockIdentity := Rec.StockIdentity;
  Result.StockRevision := Rec.StockRevision;
  Result.ProfileID := Rec.ProfileID;
  Result.ProfileRevision := Rec.ProfileRevision;
  Result.ApprovedUTC := Rec.ApprovedUTC;
  Result.Active := Rec.Active;
  Result.Revoked := Rec.Revoked;
  Result.ProfileApproved := Rec.Active and (not Rec.Revoked) and
    (Rec.ApprovalStatus = 'APPROVED') and (Rec.QualificationState = 'APPROVED_ACTIVE');
  Result.StockQualified := Result.ProfileApproved and (Rec.StockIdentity > 0) and
    (Rec.StockRevision > 0);
  Result.Available := Result.ProfileApproved and (Length(Rec.BindingHash) = 64) and
    (Trim(Rec.QueueName) <> '');
  Result.HostName := '';
  Result.Model := '';
  Result.Backend := '';
  Result.Media := '';
  Result.ThermalMode := '';
  Result.WidthUm := 0;
  Result.HeightUm := 0;
end;

function PrintCenterAuthorizationForRole(const RoleName: string):
  TPrintCenterAuthorization;
begin
  Result := Default(TPrintCenterAuthorization);
  Result.RoleName := RoleName;
  Result.IsSupervisor := RoleName = 'RL_SUPERVISOR';
  if (RoleName <> 'RL_OPERATOR') and (RoleName <> 'RL_SUPERVISOR') then
    Exit;
  Result.CanSearch := True;
  Result.CanSelect := True;
  Result.CanPreview := True;
  Result.CanPrepare := True;
  Result.CanSubmit := True;
  Result.CanObservePhysical := True;
  Result.CanCancel := Result.IsSupervisor;
  Result.CanReconcile := Result.IsSupervisor;
  Result.CanReissue := Result.IsSupervisor;
  Result.CanResolveJournal := Result.IsSupervisor;
end;

function DefaultPrintCenterProductionPolicy: TPrintCenterProductionPolicy;
begin
  Result := Default(TPrintCenterProductionPolicy);
end;

function PhysicalTestPrintCenterPolicy(const TestModeActive: Boolean):
  TPrintCenterProductionPolicy;
begin
  // Only an explicitly composed, session-guarded test-printing path may enable
  // controller confirmation/submission. The default policy above stays off.
  Result := DefaultPrintCenterProductionPolicy;
  Result.SubmissionQualified := TestModeActive;
  Result.PhysicalBackendAvailable := TestModeActive;
  Result.RendererQualified := TestModeActive;
  Result.ApprovedStockQualified := TestModeActive;
  Result.ProfileApproved := TestModeActive;
end;

function IsValidPrintCenterBinding(const Binding: TPrintCenterApprovedBinding): Boolean;
begin
  Result := Binding.Available and
    (not Binding.Revoked) and
    (Binding.ApprovalStatus <> 'REVOKED') and
    (Binding.ApprovalStatus <> 'STALE') and
    (Binding.QualificationState <> 'REVOKED') and
    (Binding.QualificationState <> 'CONTEXT_INACTIVE') and
    (Binding.QualificationState <> 'CONTEXT_MISSING') and
    (Binding.QualificationState <> 'PROFILE_MISSING') and
    (Binding.QualificationState <> 'PROFILE_REVISION_MISMATCH') and
    (Binding.QualificationState <> 'PROFILE_HASH_MISMATCH') and
    (Length(Binding.BindingHash) = 64) and
    (Trim(Binding.QueueName) <> '') and
    (Binding.ProfileID > 0) and (Binding.ProfileRevision > 0);
end;

function EvaluatePrintCenterProductionGate(
  const Policy: TPrintCenterProductionPolicy; const Binding: TPrintCenterApprovedBinding;
  const StockQualified: Boolean): TPrintCenterGateDecision;
begin
  Result := Default(TPrintCenterGateDecision);
  Result.Ready := False;
  if not Policy.SubmissionQualified then
  begin
    Result.Code := 'PRODUCTION_PRINTING_DISABLED';
    Result.Detail := 'Printing is switched off until the printer and labels have been tested and approved.';
    Result.ServiceOutcome := poProductionPrintingDisabled;
    Result.Outcome := pcoProductionDisabled;
    Exit;
  end;
  if not IsValidPrintCenterBinding(Binding) then
  begin
    Result.Code := 'BINDING_UNAVAILABLE';
    Result.Detail := 'No approved printer is chosen.';
    Result.ServiceOutcome := poBindingUnavailable;
    Result.Outcome := pcoBindingUnavailable;
    Exit;
  end;
  if not Policy.PhysicalBackendAvailable then
  begin
    Result.Code := 'BACKEND_UNAVAILABLE';
    Result.Detail := 'The connection to the printer is not approved.';
    Result.ServiceOutcome := poBackendUnavailable;
    Result.Outcome := pcoBackendUnavailable;
    Exit;
  end;
  if not Policy.RendererQualified then
  begin
    Result.Code := 'RENDERER_QUALIFICATION_REQUIRED';
    Result.Detail := 'The label drawing has not been approved for real labels.';
    Result.ServiceOutcome := poQualificationRequired;
    Result.Outcome := pcoQualificationRequired;
    Exit;
  end;
  if (not Policy.ProfileApproved) or (not Binding.ProfileApproved) then
  begin
    Result.Code := 'PROFILE_NOT_APPROVED';
    Result.Detail := 'The label setup of this printer is not approved.';
    Result.ServiceOutcome := poQualificationRequired;
    Result.Outcome := pcoQualificationRequired;
    Exit;
  end;
  if (not Policy.ApprovedStockQualified) or (not StockQualified) or
     (not Binding.StockQualified) then
  begin
    Result.Code := 'STOCK_UNQUALIFIED';
    Result.Detail := 'The label size of this printer is not approved.';
    Result.ServiceOutcome := poQualificationRequired;
    Result.Outcome := pcoQualificationRequired;
    Exit;
  end;
  Result.Ready := True;
  Result.Code := 'READY_FOR_CONTROLLED_SUBMISSION';
  Result.Detail := 'Controller qualification gate is satisfied; database and runtime authority remain authoritative.';
  Result.ServiceOutcome := poSuccess;
  Result.Outcome := pcoSuccess;
end;

function PrintCenterBindingFromProfile(const Profile: TPrinterProfile;
  const BindingHash, QualificationStatus: string): TPrintCenterApprovedBinding;
begin
  Result := Default(TPrintCenterApprovedBinding);
  Result.BindingHash := BindingHash;
  Result.QueueName := Profile.QueueName;
  Result.HostName := Profile.Host;
  Result.Model := Profile.Model;
  Result.Backend := Profile.Backend;
  Result.Media := Profile.Media;
  Result.ThermalMode := Profile.ThermalMode;
  Result.QualificationStatus := QualificationStatus;
  Result.ProfileID := Profile.ProfileID;
  Result.ProfileRevision := Profile.Revision;
  Result.WidthUm := Profile.WidthUm;
  Result.HeightUm := Profile.HeightUm;
  Result.StockQualified := Profile.Qualified;
  Result.ProfileApproved := Profile.Qualified;
  Result.Active := Profile.Qualified and (Length(BindingHash) = 64);
  Result.Revoked := False;
  if Result.Active then
  begin
    Result.QualificationState := 'APPROVED_ACTIVE';
    Result.ApprovalStatus := 'APPROVED';
  end
  else
  begin
    Result.QualificationState := 'UNQUALIFIED';
    Result.ApprovalStatus := 'STALE';
  end;
  Result.Available := Result.Active and (Length(BindingHash) = 64);
end;

function EmptyPrintCenterAgentStatus: TPrintCenterAgentStatus;
begin
  Result := Default(TPrintCenterAgentStatus);
  Result.ConfiguredQueueKnown := False;
  Result.DesignatedHostKnown := False;
  Result.AgentAvailabilityKnown := False;
  Result.AgentAvailability := 'Agent availability unavailable (protected status reader contract gap).';
  Result.LastHeartbeatKnown := False;
  Result.LastHeartbeatText := 'Last heartbeat unavailable (no fabricated online status).';
  Result.QueueHoldKnown := False;
  Result.ProfileRevisionKnown := False;
  Result.StockQualificationKnown := False;
  Result.BackendAvailabilityKnown := True;
  Result.BackendAvailable := False;
  Result.BackendState := 'Disabled: BackendUnavailable / QualificationRequired (production printing disabled).';
  Result.RecoveryRequiredKnown := False;
  Result.ContractGapDetail := 'Protected operator/supervisor readers do not expose live agent heartbeat, designated host, queue gate summary or printer qualification status.';
end;

function BuildPrintCenterAgentStatus(const Binding: TPrintCenterApprovedBinding;
  const Policy: TPrintCenterProductionPolicy; const QueueHoldKnown, QueueHeld,
  RecoveryRequiredKnown, RecoveryRequired: Boolean;
  const ContractGapDetail: string): TPrintCenterAgentStatus;
begin
  Result := EmptyPrintCenterAgentStatus;
  if IsValidPrintCenterBinding(Binding) then
  begin
    Result.ConfiguredQueueKnown := True;
    Result.ConfiguredQueue := Binding.QueueName;
    Result.DesignatedHostKnown := Binding.HostName <> '';
    Result.DesignatedHost := Binding.HostName;
    Result.ProfileRevisionKnown := True;
    Result.ProfileID := Binding.ProfileID;
    Result.ProfileRevision := Binding.ProfileRevision;
    Result.StockQualificationKnown := True;
    Result.StockQualified := Binding.StockQualified;
  end;
  Result.BackendAvailabilityKnown := True;
  Result.BackendAvailable := Policy.SubmissionQualified and
    Policy.PhysicalBackendAvailable and Policy.RendererQualified;
  if not Result.BackendAvailable then
  begin
    Result.BackendState := 'Disabled: BackendUnavailable / QualificationRequired (production printing disabled).';
    if Policy.SubmissionQualified and not Policy.PhysicalBackendAvailable then
      Result.BackendState := 'Unavailable: physical printer backend not qualified/configured.';
  end
  else
    Result.BackendState := 'Controller gate qualified; runtime/hardware acceptance remains separate.';
  Result.QueueHoldKnown := QueueHoldKnown;
  Result.QueueHeld := QueueHeld;
  Result.RecoveryRequiredKnown := RecoveryRequiredKnown;
  Result.RecoveryRequired := RecoveryRequired;
  if Trim(ContractGapDetail) <> '' then
    Result.ContractGapDetail := Trim(ContractGapDetail);
end;

function QueueStatusFromCopyStatus(const Row: TPrintCopyStatus): TPrintCenterQueueStatus;
var
  Outcome: string;
begin
  Outcome := UpperCase(Trim(Row.Outcome));
  if Outcome = 'CONFIRMED_PHYSICAL' then Result := pcsPhysicallyConfirmed
  else if Outcome = 'CANCELLED' then Result := pcsCancelled
  else if Outcome = 'FAILED_SAFE' then Result := pcsFailedSafe
  else if Outcome = 'PREPARED' then
  begin
    if Row.OnHold then Result := pcsRecoveryRequired else Result := pcsPrepared;
  end
  else if Outcome = 'SUBMITTING' then
  begin
    if Row.OnHold then Result := pcsRecoveryRequired else Result := pcsProcessing;
  end
  else if Outcome = 'SUBMITTED' then Result := pcsSubmitted
  else if Outcome = 'UNKNOWN' then
  begin
    if Trim(Row.Disposition) = '' then Result := pcsRecoveryRequired
    else Result := pcsUnknown;
  end
  else if Outcome = 'VOID_WASTE' then Result := pcsFailedSafe
  else Result := pcsUnavailable;
end;

function QueueStatusLabel(Status: TPrintCenterQueueStatus): string;
const
  Labels: array[TPrintCenterQueueStatus] of string = (
    'Prepared', 'Processing', 'Submitted', 'Failed safely', 'Unknown',
    'Cancelled', 'Physically confirmed', 'Recovery required', 'Unavailable'
  );
begin
  Result := Labels[Status];
end;

function QueueStatusRequiresRecovery(Status: TPrintCenterQueueStatus): Boolean;
begin
  Result := Status = pcsRecoveryRequired;
end;

function QueueStatusIsPhysical(Status: TPrintCenterQueueStatus): Boolean;
begin
  Result := Status = pcsPhysicallyConfirmed;
end;

function PrintOutcomeToCenterOutcome(Outcome: TPrintOutcome): TPrintCenterOutcome;
begin
  case Outcome of
    poSuccess, poIdempotentReplay: Result := pcoSuccess;
    poEmptySelection: Result := pcoEmptySelection;
    poInvalidRange: Result := pcoInvalidRange;
    poInvalidCopyCount: Result := pcoInvalidCopyCount;
    poPermissionDenied: Result := pcoPermissionDenied;
    poRecoveryRequired, poCommitOutcomeUnknown, poTransactionConflict:
      Result := pcoRecoveryRequired;
    poProductionPrintingDisabled: Result := pcoProductionDisabled;
    poBackendUnavailable: Result := pcoBackendUnavailable;
    poQualificationRequired, poUnqualifiedPrinterProfile, poIncompatibleStock:
      Result := pcoQualificationRequired;
    poBindingUnavailable: Result := pcoBindingUnavailable;
    poOperationInProgress: Result := pcoBusy;
    poDatabaseUnavailable: Result := pcoUnavailable;
  else
    Result := pcoValidationFailed;
  end;
end;

function PrintCenterEligibilityForRow(const Row: TIssuedLabelRow):
  TPrintCenterEligibility;
begin
  if Row.State = 'ISSUED' then
  begin
    if not Row.PrintEligible then Result := pceSuperseded
    else Result := pceEligible;
  end
  else if Row.State = 'CLOSED' then Result := pceHistoricalClosed
  else if Row.State = 'CANCELLED' then Result := pceHistoricalCancelled
  else if Row.State = 'DRAFT' then Result := pceDraft
  else Result := pceUnavailable;
end;

end.

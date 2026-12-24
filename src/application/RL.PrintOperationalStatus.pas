unit RL.PrintOperationalStatus;

interface

uses
  System.SysUtils;

const
  OperationalStatusHeartbeatTimeoutSeconds = 20;
  OperationalStatusSecondsPerDay = 86400;
  OperationalStatusMaxDetailLength = 256;

type
  TPrintOperationalReadOutcome = (
    posoSuccess,
    posoPermissionDenied,
    posoDatabaseUnavailable,
    posoValidationFailed,
    posoStaleResult,
    posoBusy,
    posoUnavailable,
    posoContractGap
  );

  TPrintDatabaseOperationalState = (
    pdosConnected,
    pdosUnavailable,
    pdosUnknown
  );

  TPrintAgentOperationalState = (
    paosHeartbeatCurrent,
    paosHeartbeatStale,
    paosNeverObserved,
    paosUnauthorized,
    paosUnavailable,
    paosClockAnomaly,
    paosUnknown
  );

  TPrintQueueOperationalState = (
    pqosOpen,
    pqosHeld,
    pqosRecoveryRequired,
    pqosRestoreHold,
    pqosUnavailable,
    pqosUnknown
  );

  TPrintBindingOperationalState = (
    pbosApproved,
    pbosMissing,
    pbosRevoked,
    pbosStale,
    pbosMismatched,
    pbosUnknown
  );

  TPrintProfileApprovalState = (
    ppasApproved,
    ppasRevoked,
    ppasStale,
    ppasMismatched,
    ppasMissing,
    ppasUnknown
  );

  TPrintStockOperationalState = (
    psosQualified,
    psosUnqualified,
    psosUnavailable,
    psosUnknown
  );

  TPrintBackendOperationalState = (
    pbkosQualified,
    pbkosUnqualified,
    pbkosUnavailable,
    pbkosUnknown
  );

  TPrintPrinterOperationalState = (
    pposVerifiedAvailable,
    pposVerifiedUnavailable,
    pposUnknown
  );

  TPrintProductionPolicyState = (
    pppsDisabled,
    pppsQualificationRequired,
    pppsEligibleSubjectToChecks
  );

  TPrintOperationalSnapshot = record
    Outcome: TPrintOperationalReadOutcome;
    DatabaseServerObserved: Boolean;
    ObservedUTC: TDateTime;
    QueueGateAvailable: Boolean;
    QueueState: TPrintQueueOperationalState;
    QueueOnHold: Boolean;
    QueueHoldCategory: string;
    RecoveryRequired: Boolean;
    RestoreEpochPresent: Boolean;
    RestoreEpochValid: Boolean;
    RestoreEpochMatchKnown: Boolean;
    RestoreEpochMatch: Boolean;
    AgentConfigured: Boolean;
    AgentActive: Boolean;
    AgentPrincipalActive: Boolean;
    AgentRoleValid: Boolean;
    AgentGenerationValid: Boolean;
    AgentAuthorizationValid: Boolean;
    AgentHostDisplay: string;
    HasHeartbeat: Boolean;
    AgentHeartbeatUTC: TDateTime;
    HasHeartbeatAge: Boolean;
    HeartbeatAgeSeconds: Integer;
    HeartbeatTimeoutSeconds: Integer;
    AgentState: TPrintAgentOperationalState;
    ApprovedBindingCount: Integer;
    BindingSelected: Boolean;
    BindingHash: string;
    BindingState: TPrintBindingOperationalState;
    BindingQueueName: string;
    BindingProfileID: Int64;
    BindingProfileRevision: Integer;
    ProfileApproved: Boolean;
    ProfileApprovalState: TPrintProfileApprovalState;
    StockQualificationAvailable: Boolean;
    HasStockQualified: Boolean;
    StockQualified: Boolean;
    StockQualificationState: TPrintStockOperationalState;
    BackendQualificationAvailable: Boolean;
    HasBackendQualified: Boolean;
    BackendQualified: Boolean;
    BackendState: TPrintBackendOperationalState;
    PrinterAvailabilityKnown: Boolean;
    HasPrinterVerifiedAvailable: Boolean;
    PrinterVerifiedAvailable: Boolean;
    PrinterState: TPrintPrinterOperationalState;
    SafeReasonCode: string;
    SafeDetail: string;
  end;

  IPrintOperationalStatusReader = interface
    ['{B7E6C64B-6D9D-4F3B-9A62-8E7A1D4C5B21}']
    function ReadStatus(const BindingHash, ExpectedEpoch: string):
      TPrintOperationalSnapshot;
  end;

function EmptyOperationalSnapshot: TPrintOperationalSnapshot;
function EmptyOperationalSnapshotFor(Outcome: TPrintOperationalReadOutcome):
  TPrintOperationalSnapshot;
function PrintOperationalReadOutcomeCode(Outcome: TPrintOperationalReadOutcome): string;
function DatabaseOperationalStateCode(State: TPrintDatabaseOperationalState): string;
function AgentOperationalStateCode(State: TPrintAgentOperationalState): string;
function QueueOperationalStateCode(State: TPrintQueueOperationalState): string;
function BindingOperationalStateCode(State: TPrintBindingOperationalState): string;
function ProfileApprovalStateCode(State: TPrintProfileApprovalState): string;
function StockOperationalStateCode(State: TPrintStockOperationalState): string;
function BackendOperationalStateCode(State: TPrintBackendOperationalState): string;
function PrinterOperationalStateCode(State: TPrintPrinterOperationalState): string;
function ProductionPolicyStateCode(State: TPrintProductionPolicyState): string;
function SafeOperationalText(const Value: string; MaxLength: Integer = 256): string;
function IsSafeOperationalCode(const Value: string): Boolean;
function NormalizeBindingHash(const Value: string): string;

implementation

function EmptyOperationalSnapshot: TPrintOperationalSnapshot;
begin
  Result := Default(TPrintOperationalSnapshot);
  Result.Outcome := posoUnavailable;
  Result.DatabaseServerObserved := False;
  Result.ObservedUTC := 0;
  Result.QueueState := pqosUnknown;
  Result.AgentState := paosUnknown;
  Result.HeartbeatTimeoutSeconds := OperationalStatusHeartbeatTimeoutSeconds;
  Result.BindingState := pbosUnknown;
  Result.ProfileApprovalState := ppasUnknown;
  Result.StockQualificationState := psosUnknown;
  Result.BackendState := pbkosUnknown;
  Result.PrinterState := pposUnknown;
  Result.SafeReasonCode := 'OPERATIONAL_STATUS_UNAVAILABLE';
  Result.SafeDetail := 'Operational status is unavailable.';
end;

function EmptyOperationalSnapshotFor(Outcome: TPrintOperationalReadOutcome):
  TPrintOperationalSnapshot;
begin
  Result := EmptyOperationalSnapshot;
  Result.Outcome := Outcome;
  case Outcome of
    posoSuccess:
      begin
        Result.SafeReasonCode := 'STATUS_OBSERVED';
        Result.SafeDetail := 'Database operational status observed.';
      end;
    posoPermissionDenied:
      begin
        Result.SafeReasonCode := 'OPERATIONAL_STATUS_PERMISSION_DENIED';
        Result.SafeDetail := 'Operational status access is denied for this account or role.';
      end;
    posoDatabaseUnavailable:
      begin
        Result.SafeReasonCode := 'DATABASE_UNAVAILABLE';
        Result.SafeDetail := 'Database operational status is unavailable.';
      end;
    posoValidationFailed:
      begin
        Result.SafeReasonCode := 'OPERATIONAL_STATUS_VALIDATION_FAILED';
        Result.SafeDetail := 'Operational status request parameters are invalid.';
      end;
    posoStaleResult:
      begin
        Result.SafeReasonCode := 'OPERATIONAL_STATUS_STALE';
        Result.SafeDetail := 'Operational status snapshot is stale.';
      end;
    posoBusy:
      begin
        Result.SafeReasonCode := 'OPERATIONAL_STATUS_BUSY';
        Result.SafeDetail := 'An operational status refresh is already in progress.';
      end;
    posoContractGap:
      begin
        Result.SafeReasonCode := 'OPERATIONAL_STATUS_CONTRACT_GAP';
        Result.SafeDetail := 'Protected operational status contract is unavailable or inconsistent.';
      end;
  else
    begin
      Result.SafeReasonCode := 'OPERATIONAL_STATUS_UNAVAILABLE';
      Result.SafeDetail := 'Operational status is unavailable.';
    end;
  end;
end;

function PrintOperationalReadOutcomeCode(Outcome: TPrintOperationalReadOutcome): string;
const
  Codes: array[TPrintOperationalReadOutcome] of string = (
    'SUCCESS', 'PERMISSION_DENIED', 'DATABASE_UNAVAILABLE', 'VALIDATION_FAILED',
    'STALE_RESULT', 'BUSY', 'UNAVAILABLE', 'CONTRACT_GAP'
  );
begin
  Result := Codes[Outcome];
end;

function DatabaseOperationalStateCode(State: TPrintDatabaseOperationalState): string;
const
  Codes: array[TPrintDatabaseOperationalState] of string = (
    'CONNECTED', 'UNAVAILABLE', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function AgentOperationalStateCode(State: TPrintAgentOperationalState): string;
const
  Codes: array[TPrintAgentOperationalState] of string = (
    'HEARTBEAT_CURRENT', 'HEARTBEAT_STALE', 'NEVER_OBSERVED', 'UNAUTHORIZED',
    'UNAVAILABLE', 'CLOCK_ANOMALY', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function QueueOperationalStateCode(State: TPrintQueueOperationalState): string;
const
  Codes: array[TPrintQueueOperationalState] of string = (
    'OPEN', 'HELD', 'RECOVERY_REQUIRED', 'RESTORE_HOLD', 'UNAVAILABLE', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function BindingOperationalStateCode(State: TPrintBindingOperationalState): string;
const
  Codes: array[TPrintBindingOperationalState] of string = (
    'APPROVED', 'MISSING', 'REVOKED', 'STALE', 'MISMATCHED', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function ProfileApprovalStateCode(State: TPrintProfileApprovalState): string;
const
  Codes: array[TPrintProfileApprovalState] of string = (
    'APPROVED', 'REVOKED', 'STALE', 'MISMATCHED', 'MISSING', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function StockOperationalStateCode(State: TPrintStockOperationalState): string;
const
  Codes: array[TPrintStockOperationalState] of string = (
    'QUALIFIED', 'UNQUALIFIED', 'UNAVAILABLE', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function BackendOperationalStateCode(State: TPrintBackendOperationalState): string;
const
  Codes: array[TPrintBackendOperationalState] of string = (
    'QUALIFIED', 'UNQUALIFIED', 'UNAVAILABLE', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function PrinterOperationalStateCode(State: TPrintPrinterOperationalState): string;
const
  Codes: array[TPrintPrinterOperationalState] of string = (
    'VERIFIED_AVAILABLE', 'VERIFIED_UNAVAILABLE', 'UNKNOWN'
  );
begin
  Result := Codes[State];
end;

function ProductionPolicyStateCode(State: TPrintProductionPolicyState): string;
const
  Codes: array[TPrintProductionPolicyState] of string = (
    'DISABLED', 'QUALIFICATION_REQUIRED', 'ELIGIBLE_SUBJECT_TO_CHECKS'
  );
begin
  Result := Codes[State];
end;

function SafeOperationalText(const Value: string; MaxLength: Integer): string;
var
  I: Integer;
  C: Char;
  LastWasSpace: Boolean;
begin
  Result := '';
  if MaxLength < 1 then MaxLength := OperationalStatusMaxDetailLength;
  LastWasSpace := True;
  for I := 1 to Length(Value) do
  begin
    if Length(Result) >= MaxLength then Break;
    C := Value[I];
    if (Ord(C) < 32) or (Ord(C) = 127) then C := ' ';
    if C = ' ' then
    begin
      if LastWasSpace then Continue;
      LastWasSpace := True;
    end
    else
      LastWasSpace := False;
    Result := Result + C;
  end;
  Result := Trim(Result);
end;

function IsSafeOperationalCode(const Value: string): Boolean;
var
  C: Char;
begin
  Result := (Length(Value) > 0) and (Length(Value) <= 64);
  if not Result then Exit;
  for C in Value do
    if not CharInSet(C, ['A'..'Z', '0'..'9', '_']) then Exit(False);
end;

function NormalizeBindingHash(const Value: string): string;
begin
  Result := LowerCase(Trim(Value));
end;

end.

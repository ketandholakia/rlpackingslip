unit RL.PrintReadiness;

interface

uses
  System.SysUtils,
  RL.PrintCenterModels,
  RL.PrintOperationalStatus;

type
  TPrintReadiness = record
    DatabaseState: TPrintDatabaseOperationalState;
    AgentState: TPrintAgentOperationalState;
    QueueState: TPrintQueueOperationalState;
    BindingState: TPrintBindingOperationalState;
    ProfileApprovalState: TPrintProfileApprovalState;
    StockState: TPrintStockOperationalState;
    BackendState: TPrintBackendOperationalState;
    PrinterState: TPrintPrinterOperationalState;
    ProductionPolicyState: TPrintProductionPolicyState;
    SnapshotStale: Boolean;
    HeartbeatAgeKnown: Boolean;
    HeartbeatAgeSeconds: Int64;
    SubmissionPreflightAvailable: Boolean;
    PrimaryBlockingCode: string;
    PrimaryBlockingMessage: string;
    BlockingCodes: TArray<string>;
    BlockingMessages: TArray<string>;
  end;

function EmptyPrintReadiness: TPrintReadiness;
function EvaluatePrintReadiness(const Snapshot: TPrintOperationalSnapshot;
  const Policy: TPrintCenterProductionPolicy;
  const SelectedBinding: TPrintCenterApprovedBinding;
  const RequestedBindingHash: string; SnapshotStale: Boolean): TPrintReadiness;
function CalculateHeartbeatAgeSeconds(const ObservedUTC, HeartbeatUTC: TDateTime;
  out AgeSeconds: Int64): Boolean;
function ReadinessMessageForCode(const Code: string): string;
function ProductionPolicyReadinessState(const Policy: TPrintCenterProductionPolicy):
  TPrintProductionPolicyState;

implementation

uses
  System.DateUtils, System.Math;

function EmptyPrintReadiness: TPrintReadiness;
begin
  Result := Default(TPrintReadiness);
  Result.DatabaseState := pdosUnknown;
  Result.AgentState := paosUnknown;
  Result.QueueState := pqosUnknown;
  Result.BindingState := pbosUnknown;
  Result.ProfileApprovalState := ppasUnknown;
  Result.StockState := psosUnknown;
  Result.BackendState := pbkosUnknown;
  Result.PrinterState := pposUnknown;
  Result.ProductionPolicyState := pppsDisabled;
  Result.PrimaryBlockingCode := 'OPERATIONAL_STATUS_UNAVAILABLE';
  Result.PrimaryBlockingMessage := 'Operational status is unavailable.';
end;

function ProductionPolicyReadinessState(const Policy: TPrintCenterProductionPolicy):
  TPrintProductionPolicyState;
begin
  if not Policy.SubmissionQualified then Result := pppsDisabled
  else if not (Policy.PhysicalBackendAvailable and Policy.RendererQualified and
    Policy.ApprovedStockQualified and Policy.ProfileApproved) then
    Result := pppsQualificationRequired
  else
    Result := pppsEligibleSubjectToChecks;
end;

function CalculateHeartbeatAgeSeconds(const ObservedUTC, HeartbeatUTC: TDateTime;
  out AgeSeconds: Int64): Boolean;
var
  Difference: Double;
begin
  AgeSeconds := 0;
  Result := False;
  if (ObservedUTC <= 0) or (HeartbeatUTC <= 0) then Exit;
  if HeartbeatUTC > ObservedUTC then Exit; // future or clock anomaly
  Difference := (ObservedUTC - HeartbeatUTC) * OperationalStatusSecondsPerDay;
  if IsNan(Difference) or IsInfinite(Difference) or (Difference < 0) then Exit;
  AgeSeconds := Round(Difference);
  if AgeSeconds < 0 then Exit;
  Result := True;
end;

function ReadinessMessageForCode(const Code: string): string;
begin
  if Code = 'PRODUCTION_PRINTING_DISABLED' then
    Result := 'Printing is switched off until the printer and labels have been tested and approved.'
  else if Code = 'AGENT_HEARTBEAT_STALE' then
    Result := 'The print service has stopped answering.'
  else if Code = 'AGENT_HEARTBEAT_MISSING' then
    Result := 'The print service has not been started yet.'
  else if Code = 'AGENT_HEARTBEAT_CLOCK_ANOMALY' then
    Result := 'The print service reports a wrong time. Check the clock of its computer.'
  else if Code = 'AGENT_HEARTBEAT_TIMEOUT_INVALID' then
    Result := 'The print service is not set up correctly (waiting time).'
  else if Code = 'AGENT_UNAVAILABLE' then
    Result := 'The print service has not been set up.'
  else if Code = 'AGENT_UNAUTHORIZED' then
    Result := 'The print service is not allowed to print.'
  else if Code = 'AGENT_STATUS_INCONSISTENT' then
    Result := 'The print service reports conflicting information.'
  else if Code = 'QUEUE_GATE_UNAVAILABLE' then
    Result := 'The print queue cannot be read.'
  else if Code = 'QUEUE_RECOVERY_REQUIRED' then
    Result := 'The print queue is stopped: an earlier print job must be checked first.'
  else if Code = 'QUEUE_RESTORE_HOLD' then
    Result := 'The print queue is stopped because the database was restored.'
  else if Code = 'QUEUE_HELD' then
    Result := 'The print queue is on hold.'
  else if Code = 'QUEUE_STATUS_UNKNOWN' then
    Result := 'The state of the print queue is not known.'
  else if Code = 'RESTORE_EPOCH_INVALID' then
    Result := 'The print queue does not match this copy of the database.'
  else if Code = 'BINDING_REQUIRED' then
    Result := 'No approved printer is chosen.'
  else if Code = 'BINDING_REVOKED' then
    Result := 'The approval of this printer has been withdrawn.'
  else if Code = 'BINDING_STALE' then
    Result := 'The approval of this printer is out of date.'
  else if Code = 'BINDING_MISMATCHED' then
    Result := 'This printer does not match the label setup.'
  else if Code = 'BINDING_UNKNOWN' then
    Result := 'The approval of this printer is not known.'
  else if Code = 'BINDING_CHANGED_DURING_REFRESH' then
    Result := 'The printer changed during the check. Check again.'
  else if Code = 'PROFILE_NOT_APPROVED' then
    Result := 'The label setup of this printer is not approved.'
  else if Code = 'STOCK_UNQUALIFIED' then
    Result := 'The label size of this printer is not approved.'
  else if Code = 'STOCK_QUALIFICATION_UNAVAILABLE' then
    Result := 'The approval of the label size cannot be read.'
  else if Code = 'STOCK_QUALIFICATION_UNKNOWN' then
    Result := 'The approval of the label size is not known.'
  else if Code = 'BACKEND_UNQUALIFIED' then
    Result := 'The connection to the printer is not approved.'
  else if Code = 'BACKEND_QUALIFICATION_UNAVAILABLE' then
    Result := 'The approval of the printer connection cannot be read.'
  else if Code = 'PRINTER_VERIFIED_UNAVAILABLE' then
    Result := 'The printer is not available.'
  else if Code = 'PRINTER_VERIFICATION_REQUIRED' then
    Result := 'The printer has not been checked yet.'
  else if Code = 'PRODUCTION_BACKEND_NOT_QUALIFIED' then
    Result := 'The connection to the printer has not been approved for real labels.'
  else if Code = 'RENDERER_QUALIFICATION_REQUIRED' then
    Result := 'The label drawing has not been approved for real labels.'
  else if Code = 'POLICY_STOCK_UNQUALIFIED' then
    Result := 'The label size has not been approved for real labels.'
  else if Code = 'POLICY_PROFILE_NOT_APPROVED' then
    Result := 'The label setup has not been approved for real labels.'
  else if Code = 'POLICY_QUALIFICATION_REQUIRED' then
    Result := 'Printing real labels has not been approved.'
  else if Code = 'OPERATIONAL_STATUS_STALE' then
    Result := 'The printing status is out of date.'
  else if Code = 'DATABASE_UNAVAILABLE' then
    Result := 'The database cannot be reached.'
  else if Code = 'DATABASE_STATUS_UNKNOWN' then
    Result := 'The database did not confirm its status.'
  else if Code = 'OPERATIONAL_STATUS_PERMISSION_DENIED' then
    Result := 'Your account is not allowed to read the printing status.'
  else if Code = 'OPERATIONAL_STATUS_CONTRACT_GAP' then
    Result := 'The printing status could not be understood.'
  else if Code = 'OPERATIONAL_STATUS_BUSY' then
    Result := 'The printing status is already being checked.'
  else if Code = 'OPERATIONAL_STATUS_VALIDATION_FAILED' then
    Result := 'The printing status could not be requested.'
  else if Code = 'OPERATIONAL_STATUS_UNAVAILABLE' then
    Result := 'The printing status is not available.'
  else if Code = 'PREFLIGHT_CHECKS_SATISFIED' then
    Result := 'All printing checks are satisfied.'
  else
    Result := 'The printing status is not available.';
end;

function EvaluatePrintReadiness(const Snapshot: TPrintOperationalSnapshot;
  const Policy: TPrintCenterProductionPolicy;
  const SelectedBinding: TPrintCenterApprovedBinding;
  const RequestedBindingHash: string; SnapshotStale: Boolean): TPrintReadiness;
var
  AgeSeconds: Int64;
  AgentStateComputed: TPrintAgentOperationalState;
  AgentConflict: Boolean;
  HasAge: Boolean;
  TimeoutSeconds: Integer;
  BindingLocalHash: string;
  ExpectedHash: string;

  procedure AddBlocker(const Code: string);
  var
    I: Integer;
  begin
    for I := 0 to High(Result.BlockingCodes) do
      if Result.BlockingCodes[I] = Code then Exit;
    SetLength(Result.BlockingCodes, Length(Result.BlockingCodes) + 1);
    Result.BlockingCodes[High(Result.BlockingCodes)] := Code;
    SetLength(Result.BlockingMessages, Length(Result.BlockingMessages) + 1);
    Result.BlockingMessages[High(Result.BlockingMessages)] := ReadinessMessageForCode(Code);
    if Result.PrimaryBlockingCode = '' then
    begin
      Result.PrimaryBlockingCode := Code;
      Result.PrimaryBlockingMessage := ReadinessMessageForCode(Code);
    end;
  end;

begin
  Result := EmptyPrintReadiness;
  Result.PrimaryBlockingCode := '';
  Result.PrimaryBlockingMessage := '';
  Result.SnapshotStale := SnapshotStale;
  Result.ProductionPolicyState := ProductionPolicyReadinessState(Policy);
  ExpectedHash := NormalizeBindingHash(RequestedBindingHash);
  BindingLocalHash := NormalizeBindingHash(SelectedBinding.BindingHash);

  if SnapshotStale then
    AddBlocker('OPERATIONAL_STATUS_STALE');

  if Snapshot.Outcome <> posoSuccess then
  begin
    if Snapshot.Outcome = posoPermissionDenied then
    begin
      Result.DatabaseState := pdosUnavailable;
      AddBlocker('OPERATIONAL_STATUS_PERMISSION_DENIED');
    end
    else if Snapshot.Outcome = posoDatabaseUnavailable then
    begin
      Result.DatabaseState := pdosUnavailable;
      AddBlocker('DATABASE_UNAVAILABLE');
    end
    else if Snapshot.Outcome = posoContractGap then
    begin
      Result.DatabaseState := pdosUnknown;
      AddBlocker('OPERATIONAL_STATUS_CONTRACT_GAP');
    end
    else if Snapshot.Outcome = posoValidationFailed then
    begin
      Result.DatabaseState := pdosUnknown;
      AddBlocker('OPERATIONAL_STATUS_VALIDATION_FAILED');
    end
    else if Snapshot.Outcome = posoBusy then
    begin
      Result.DatabaseState := pdosUnknown;
      AddBlocker('OPERATIONAL_STATUS_BUSY');
    end
    else if Snapshot.Outcome = posoStaleResult then
    begin
      Result.DatabaseState := pdosUnknown;
      AddBlocker('OPERATIONAL_STATUS_STALE');
    end
    else
    begin
      Result.DatabaseState := pdosUnknown;
      AddBlocker('OPERATIONAL_STATUS_UNAVAILABLE');
    end;
    Result.SubmissionPreflightAvailable := False;
    Exit;
  end;

  if Snapshot.DatabaseServerObserved and (Snapshot.ObservedUTC > 0) then
    Result.DatabaseState := pdosConnected
  else
  begin
    Result.DatabaseState := pdosUnknown;
    AddBlocker('DATABASE_STATUS_UNKNOWN');
  end;

  // Production policy is independent from observed runtime status.
  if Result.ProductionPolicyState = pppsDisabled then
    AddBlocker('PRODUCTION_PRINTING_DISABLED');
  if not Policy.PhysicalBackendAvailable then
    AddBlocker('PRODUCTION_BACKEND_NOT_QUALIFIED');
  if not Policy.RendererQualified then
    AddBlocker('RENDERER_QUALIFICATION_REQUIRED');
  if not Policy.ApprovedStockQualified then
    AddBlocker('POLICY_STOCK_UNQUALIFIED');
  if not Policy.ProfileApproved then
    AddBlocker('POLICY_PROFILE_NOT_APPROVED');
  if (Result.ProductionPolicyState = pppsQualificationRequired) and
     (Result.PrimaryBlockingCode = '') then
    AddBlocker('POLICY_QUALIFICATION_REQUIRED');

  // Queue gate, recovery and restore epoch.
  if not Snapshot.QueueGateAvailable then
  begin
    Result.QueueState := pqosUnavailable;
    AddBlocker('QUEUE_GATE_UNAVAILABLE');
  end
  else
  begin
    case Snapshot.QueueState of
      pqosOpen: Result.QueueState := pqosOpen;
      pqosHeld: Result.QueueState := pqosHeld;
      pqosRecoveryRequired: Result.QueueState := pqosRecoveryRequired;
      pqosRestoreHold: Result.QueueState := pqosRestoreHold;
      pqosUnavailable: Result.QueueState := pqosUnavailable;
    else
      Result.QueueState := pqosUnknown;
    end;
    if Snapshot.RecoveryRequired then
    begin
      Result.QueueState := pqosRecoveryRequired;
      AddBlocker('QUEUE_RECOVERY_REQUIRED');
    end
    else if Result.QueueState = pqosRestoreHold then
      AddBlocker('QUEUE_RESTORE_HOLD')
    else if Result.QueueState = pqosHeld then
      AddBlocker('QUEUE_HELD')
    else if Result.QueueState = pqosUnavailable then
      AddBlocker('QUEUE_GATE_UNAVAILABLE')
    else if Result.QueueState = pqosUnknown then
      AddBlocker('QUEUE_STATUS_UNKNOWN');
  end;
  if (not Snapshot.RestoreEpochValid) or (not Snapshot.RestoreEpochPresent) then
    AddBlocker('RESTORE_EPOCH_INVALID')
  else if Snapshot.RestoreEpochMatchKnown and (not Snapshot.RestoreEpochMatch) then
    AddBlocker('RESTORE_EPOCH_INVALID');

  // Agent heartbeat and authorization validity, using DB server observation time.
  AgentConflict := False;
  Result.HeartbeatAgeKnown := False;
  TimeoutSeconds := Snapshot.HeartbeatTimeoutSeconds;
  if not Snapshot.AgentConfigured then
  begin
    AgentStateComputed := paosUnavailable;
    AddBlocker('AGENT_UNAVAILABLE');
  end
  else if not Snapshot.AgentAuthorizationValid then
  begin
    AgentStateComputed := paosUnauthorized;
    AddBlocker('AGENT_UNAUTHORIZED');
  end
  else if TimeoutSeconds < 1 then
  begin
    AgentStateComputed := paosUnknown;
    AddBlocker('AGENT_HEARTBEAT_TIMEOUT_INVALID');
  end
  else if not Snapshot.HasHeartbeat then
  begin
    AgentStateComputed := paosNeverObserved;
    AddBlocker('AGENT_HEARTBEAT_MISSING');
  end
  else if Snapshot.AgentHeartbeatUTC > Snapshot.ObservedUTC then
  begin
    AgentStateComputed := paosClockAnomaly;
    AddBlocker('AGENT_HEARTBEAT_CLOCK_ANOMALY');
  end
  else
  begin
    HasAge := CalculateHeartbeatAgeSeconds(Snapshot.ObservedUTC,
      Snapshot.AgentHeartbeatUTC, AgeSeconds);
    if not HasAge then
    begin
      AgentStateComputed := paosClockAnomaly;
      AddBlocker('AGENT_HEARTBEAT_CLOCK_ANOMALY');
    end
    else
    begin
      Result.HeartbeatAgeKnown := True;
      Result.HeartbeatAgeSeconds := AgeSeconds;
      if (Snapshot.HasHeartbeatAge) and
         (Abs(Int64(Snapshot.HeartbeatAgeSeconds) - AgeSeconds) > 1) then
      begin
        AgentStateComputed := paosUnknown;
        AgentConflict := True;
        AddBlocker('AGENT_STATUS_INCONSISTENT');
      end
      else if AgeSeconds > TimeoutSeconds then
      begin
        AgentStateComputed := paosHeartbeatStale;
        AddBlocker('AGENT_HEARTBEAT_STALE');
      end
      else
        AgentStateComputed := paosHeartbeatCurrent;
    end;
  end;

  if Snapshot.AgentState = paosUnknown then
  begin
    AgentConflict := True;
    AgentStateComputed := paosUnknown;
    AddBlocker('AGENT_STATUS_INCONSISTENT');
  end
  else if Snapshot.AgentState <> AgentStateComputed then
  begin
    AgentConflict := True;
    AgentStateComputed := paosUnknown;
    AddBlocker('AGENT_STATUS_INCONSISTENT');
  end;
  Result.AgentState := AgentStateComputed;
  if AgentConflict then Result.AgentState := paosUnknown;

  // Selected binding / profile approval. No substitute binding is inferred.
  Result.BindingState := Snapshot.BindingState;
  if ExpectedHash <> '' then
  begin
    if Snapshot.BindingHash <> ExpectedHash then
    begin
      Result.BindingState := pbosUnknown;
      AddBlocker('BINDING_CHANGED_DURING_REFRESH');
    end;
    if (BindingLocalHash <> '') and (BindingLocalHash <> ExpectedHash) then
    begin
      Result.BindingState := pbosMismatched;
      AddBlocker('BINDING_CHANGED_DURING_REFRESH');
    end;
  end
  else if Snapshot.BindingSelected or (Snapshot.BindingState = pbosApproved) or
          (BindingLocalHash <> '') then
  begin
    Result.BindingState := pbosMismatched;
    AddBlocker('BINDING_CHANGED_DURING_REFRESH');
  end;

  case Result.BindingState of
    pbosApproved:
      begin
        if (ExpectedHash = '') or (BindingLocalHash = '') or
           (BindingLocalHash <> ExpectedHash) then
        begin
          Result.BindingState := pbosMissing;
          AddBlocker('BINDING_REQUIRED');
        end
        else if (Snapshot.BindingHash <> ExpectedHash) then
        begin
          Result.BindingState := pbosUnknown;
          AddBlocker('BINDING_CHANGED_DURING_REFRESH');
        end
        else if (SelectedBinding.ProfileID > 0) and (Snapshot.BindingProfileID > 0) and
           ((SelectedBinding.ProfileID <> Snapshot.BindingProfileID) or
            (SelectedBinding.ProfileRevision <> Snapshot.BindingProfileRevision)) then
        begin
          Result.BindingState := pbosMismatched;
          AddBlocker('BINDING_MISMATCHED');
        end;
      end;
    pbosMissing: AddBlocker('BINDING_REQUIRED');
    pbosRevoked: AddBlocker('BINDING_REVOKED');
    pbosStale: AddBlocker('BINDING_STALE');
    pbosMismatched: AddBlocker('BINDING_MISMATCHED');
  else
    Result.BindingState := pbosUnknown;
    AddBlocker('BINDING_UNKNOWN');
  end;

  Result.ProfileApprovalState := Snapshot.ProfileApprovalState;
  if (not Snapshot.ProfileApproved) or
     (Result.ProfileApprovalState <> ppasApproved) then
    AddBlocker('PROFILE_NOT_APPROVED');

  // Stock qualification is unavailable from current persisted schema.
  if (not Snapshot.StockQualificationAvailable) or
     (Snapshot.StockQualificationState = psosUnavailable) then
  begin
    Result.StockState := psosUnavailable;
    AddBlocker('STOCK_QUALIFICATION_UNAVAILABLE');
  end
  else if Snapshot.StockQualificationState = psosUnknown then
  begin
    Result.StockState := psosUnknown;
    AddBlocker('STOCK_QUALIFICATION_UNKNOWN');
  end
  else if Snapshot.StockQualificationState = psosQualified then
  begin
    if Snapshot.HasStockQualified and Snapshot.StockQualified then
      Result.StockState := psosQualified
    else
    begin
      Result.StockState := psosUnknown;
      AddBlocker('STOCK_QUALIFICATION_UNKNOWN');
    end;
  end
  else
  begin
    Result.StockState := psosUnqualified;
    AddBlocker('STOCK_UNQUALIFIED');
  end;

  // Backend qualification is process-only and not persisted by current schema.
  if (not Snapshot.BackendQualificationAvailable) or
     (Snapshot.BackendState = pbkosUnavailable) then
  begin
    Result.BackendState := pbkosUnavailable;
    AddBlocker('BACKEND_QUALIFICATION_UNAVAILABLE');
  end
  else if Snapshot.BackendState = pbkosUnknown then
  begin
    Result.BackendState := pbkosUnknown;
    AddBlocker('BACKEND_QUALIFICATION_UNAVAILABLE');
  end
  else if Snapshot.BackendState = pbkosQualified then
  begin
    if Snapshot.HasBackendQualified and Snapshot.BackendQualified then
      Result.BackendState := pbkosQualified
    else
    begin
      Result.BackendState := pbkosUnknown;
      AddBlocker('BACKEND_QUALIFICATION_UNAVAILABLE');
    end;
  end
  else
  begin
    Result.BackendState := pbkosUnqualified;
    AddBlocker('BACKEND_UNQUALIFIED');
  end;

  // Physical printer availability cannot be inferred from heartbeat.
  if (not Snapshot.PrinterAvailabilityKnown) or
     (Snapshot.PrinterState = pposUnknown) then
  begin
    Result.PrinterState := pposUnknown;
    AddBlocker('PRINTER_VERIFICATION_REQUIRED');
  end
  else if Snapshot.PrinterState = pposVerifiedAvailable then
  begin
    if Snapshot.HasPrinterVerifiedAvailable and Snapshot.PrinterVerifiedAvailable then
      Result.PrinterState := pposVerifiedAvailable
    else
    begin
      Result.PrinterState := pposUnknown;
      AddBlocker('PRINTER_VERIFICATION_REQUIRED');
    end;
  end
  else
  begin
    Result.PrinterState := pposVerifiedUnavailable;
    AddBlocker('PRINTER_VERIFIED_UNAVAILABLE');
  end;

  Result.SubmissionPreflightAvailable :=
    (not SnapshotStale) and
    (Snapshot.Outcome = posoSuccess) and
    (Result.DatabaseState = pdosConnected) and
    (Result.AgentState = paosHeartbeatCurrent) and
    (Result.QueueState = pqosOpen) and
    (Result.BindingState = pbosApproved) and
    (Result.ProfileApprovalState = ppasApproved) and
    (Result.StockState = psosQualified) and
    (Result.BackendState = pbkosQualified) and
    (Result.PrinterState = pposVerifiedAvailable) and
    (Result.ProductionPolicyState = pppsEligibleSubjectToChecks) and
    (Length(Result.BlockingCodes) = 0);
  if Result.PrimaryBlockingCode = '' then
  begin
    Result.PrimaryBlockingCode := 'PREFLIGHT_CHECKS_SATISFIED';
    Result.PrimaryBlockingMessage :=
      'Operational preflight checks are satisfied; submission remains subject to authoritative database checks.';
  end;
end;

end.

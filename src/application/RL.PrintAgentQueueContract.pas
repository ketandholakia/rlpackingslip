unit RL.PrintAgentQueueContract;

interface

uses
  System.SysUtils,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.SlipBitmap,
  RL.PrintAgentPorts,
  RL.PrintRecovery;

type
  TAgentQueueProcedureKind = (
    aqpHeartbeat,
    aqpNextAttempt,
    aqpClaim,
    aqpRead,
    aqpArm,
    aqpFinish,
    aqpReceipt,
    aqpAttemptState,
    aqpRecoveryList
  );

  TAgentProcedureTransaction = (aptWriteCommit, aptReadRollback);

  TAgentProcedureDescriptor = record
    Kind: TAgentQueueProcedureKind;
    Name, Inputs, Outputs, Role: string;
    Transaction: TAgentProcedureTransaction;
  end;

  TAgentReadParseResult = record
    Material: TQueuedPrintMaterial;
    ContentHashValid, ProofHashValid, ProofValid: Boolean;
    MissingIdentityFields, ErrorText: string;
  end;

const
  AgentQueueContractVersion = 13;
  AgentQueueContractGaps = '';
  LegacyAgentQueueContractGaps =
    'MISSING_JOB_DISPATCH_COPY_IDENTITY; MISSING_ATTEMPT_STATE_QUERY; ' +
    'MISSING_STALE_INFLIGHT_INSPECTION';
  AgentQueueRequiredProcedures =
    'RL_PRINT_CLAIM_V2, RL_PRINT_READ_V2, RL_PRINT_ATTEMPT_STATE, RL_PRINT_RECOVERY_LIST';
  AgentQueueWithheldSupervisorProcedures =
    'RL_PRINT_CANCEL, RL_PRINT_RECOVER, RL_PRINT_RECONCILE, RL_PRINT_RELEASE, ' +
    'RL_PRINT_ROTATE';

function AgentProcedureDescriptor(Kind: TAgentQueueProcedureKind): TAgentProcedureDescriptor;
function SupportedProtectedAgentCapabilities: TAgentQueueCapabilities;
function RequiredAgentCapabilities: TAgentQueueCapabilities;
function MapAgentDatabaseErrorCode(ErrorCode: Integer): TQueueErrorKind;
function GeometryFromStock(const Stock: TSlipStock): TSlipGeometry;
function MissingClaimIdentityFields(const Claim: TQueueClaim): string;
function ClaimIdentityComplete(const Claim: TQueueClaim): Boolean;
function ReadIdentityMatches(const Claim: TQueueClaim; JobID, JobItemID, LabelID,
  DispatchID: Int64; DispatchRevision, CopyNumber: Integer; AgentID,
  AgentGeneration, ProfileID: Int64; ProfileRevision: Integer;
  const Epoch, BindingHash, QueueName: string): Boolean;
function ParseProtectedQueueRead(const Claim: TQueueClaim;
  const SnapshotJSON: string; const ProofBytes: TBytes;
  const ProfileJSON, ContentHash, ProofHash: string): TAgentReadParseResult;

implementation

function AgentProcedureDescriptor(Kind: TAgentQueueProcedureKind): TAgentProcedureDescriptor;
begin
  Result := Default(TAgentProcedureDescriptor);
  Result.Kind := Kind;
  Result.Role := 'RL_AGENT';
  case Kind of
    aqpHeartbeat:
      begin
        Result.Name := 'RL_PRINT_HEARTBEAT';
        Result.Inputs := 'P_GENERATION BIGINT, P_EPOCH CHAR(36)';
        Result.Transaction := aptWriteCommit;
      end;
    aqpNextAttempt:
      begin
        Result.Name := 'RL_NEXT_ATTEMPT';
        Result.Inputs := 'P_GENERATION BIGINT';
        Result.Outputs := 'ATTEMPT_ID BIGINT';
        Result.Transaction := aptReadRollback;
      end;
    aqpClaim:
      begin
        Result.Name := 'RL_PRINT_CLAIM_V2';
        Result.Inputs := 'P_ATTEMPT_ID BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36)';
        Result.Outputs := 'JOB_ID BIGINT, JOB_ITEM_ID BIGINT, ATTEMPT_ID BIGINT, ' +
          'ISSUED_LABEL_ID BIGINT, DISPATCH_ID BIGINT, DISPATCH_REVISION INTEGER, ' +
          'COPY_NUMBER INTEGER, AGENT_ID BIGINT, AGENT_GENERATION BIGINT, ' +
          'FENCE_TOKEN CHAR(36), RESTORE_EPOCH CHAR(36), PROFILE_ID BIGINT, ' +
          'PROFILE_REVISION INTEGER, BINDING_HASH CHAR(64), QUEUE_NAME VARCHAR(255), ' +
          'SUBMISSION_STATE VARCHAR(20)';
        Result.Transaction := aptWriteCommit;
      end;
    aqpRead:
      begin
        Result.Name := 'RL_PRINT_READ_V2';
        Result.Inputs := 'P_ATTEMPT BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36), P_FENCE CHAR(36)';
        Result.Outputs := 'JOB_ID BIGINT, JOB_ITEM_ID BIGINT, ISSUED_LABEL_ID BIGINT, ' +
          'DISPATCH_ID BIGINT, DISPATCH_REVISION INTEGER, COPY_NUMBER INTEGER, ' +
          'AGENT_ID BIGINT, AGENT_GENERATION BIGINT, RESTORE_EPOCH CHAR(36), ' +
          'PROFILE_ID BIGINT, PROFILE_REVISION INTEGER, BINDING_HASH CHAR(64), ' +
          'QUEUE_NAME VARCHAR(255), SNAPSHOT_JSON BLOB SUB_TYPE TEXT, ' +
          'PROOF_BYTES BLOB SUB_TYPE BINARY, PROFILE_JSON BLOB SUB_TYPE TEXT, ' +
          'CONTENT_HASH CHAR(64), PROOF_HASH CHAR(64)';
        Result.Transaction := aptReadRollback;
      end;
    aqpAttemptState:
      begin
        Result.Name := 'RL_PRINT_ATTEMPT_STATE';
        Result.Inputs := 'P_ATTEMPT_ID BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36)';
        Result.Outputs := 'ATTEMPT_ID BIGINT, JOB_ID BIGINT, JOB_ITEM_ID BIGINT, ' +
          'ISSUED_LABEL_ID BIGINT, DISPATCH_ID BIGINT, DISPATCH_REVISION INTEGER, ' +
          'COPY_NUMBER INTEGER, STATE_CODE VARCHAR(20), AGENT_ID BIGINT, ' +
          'AGENT_GENERATION BIGINT, RESTORE_EPOCH CHAR(36), PROFILE_ID BIGINT, ' +
          'PROFILE_REVISION INTEGER, QUEUE_NAME VARCHAR(255), SUBMISSION_STATE VARCHAR(20), ' +
          'DOCUMENT_TAG VARCHAR(160), SPOOL_ID BIGINT, BYTE_COUNT BIGINT, ' +
          'ERROR_TEXT VARCHAR(1000), UPDATED_UTC TIMESTAMP, ARMED_UTC TIMESTAMP, ' +
          'QUEUE_HELD SMALLINT';
        Result.Transaction := aptReadRollback;
      end;
    aqpRecoveryList:
      begin
        Result.Name := 'RL_PRINT_RECOVERY_LIST';
        Result.Inputs := 'P_GENERATION BIGINT, P_EPOCH CHAR(36), P_AFTER_ATTEMPT BIGINT, P_MAX_ROWS INTEGER';
        Result.Outputs := 'RECORD_KIND VARCHAR(16), RECOVERY_CLASS VARCHAR(24), ' +
          'OWNERSHIP_CLASS VARCHAR(16), ATTEMPT_ID BIGINT, JOB_ID BIGINT, ' +
          'JOB_ITEM_ID BIGINT, ISSUED_LABEL_ID BIGINT, DISPATCH_ID BIGINT, ' +
          'DISPATCH_REVISION INTEGER, COPY_NUMBER INTEGER, STATE_CODE VARCHAR(20), ' +
          'AGENT_ID BIGINT, AGENT_GENERATION BIGINT, RESTORE_EPOCH CHAR(36), ' +
          'PROFILE_ID BIGINT, PROFILE_REVISION INTEGER, QUEUE_NAME VARCHAR(255), ' +
          'SUBMISSION_STATE VARCHAR(20), DOCUMENT_TAG VARCHAR(160), SPOOL_ID BIGINT, ' +
          'BYTE_COUNT BIGINT, ERROR_TEXT VARCHAR(1000), UPDATED_UTC TIMESTAMP, ' +
          'ARMED_UTC TIMESTAMP, QUEUE_HELD SMALLINT';
        Result.Transaction := aptReadRollback;
      end;
    aqpArm:
      begin
        Result.Name := 'RL_PRINT_ARM';
        Result.Inputs := 'P_ATTEMPT BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36), ' +
          'P_FENCE CHAR(36), P_BINDING CHAR(64)';
        Result.Outputs := 'DOCUMENT_TAG VARCHAR(160)';
        Result.Transaction := aptWriteCommit;
      end;
    aqpFinish:
      begin
        Result.Name := 'RL_PRINT_FINISH';
        Result.Inputs := 'P_ATTEMPT BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36), ' +
          'P_FENCE CHAR(36), P_STATE VARCHAR(16), P_QUEUE VARCHAR(255), P_TAG VARCHAR(160), ' +
          'P_SPOOL BIGINT, P_BYTES BIGINT, P_ERROR VARCHAR(1000)';
        Result.Transaction := aptWriteCommit;
      end;
    aqpReceipt:
      begin
        Result.Name := 'RL_PRINT_RECEIPT';
        Result.Inputs := 'P_ATTEMPT BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36), P_FENCE CHAR(36)';
        Result.Outputs := 'OUTCOME VARCHAR(20), QUEUE_NAME VARCHAR(255), DOCUMENT_TAG VARCHAR(160), ' +
          'SPOOL_ID BIGINT, BYTE_COUNT BIGINT, ERROR_TEXT VARCHAR(1000), ' +
          'UPDATED_UTC TIMESTAMP, ARMED_UTC TIMESTAMP';
        Result.Transaction := aptReadRollback;
      end;
  end;
end;

function SupportedProtectedAgentCapabilities: TAgentQueueCapabilities;
begin
  Result := [aqcHeartbeat, aqcGateInspection, aqcAgentRegistration, aqcAttemptStatus,
    aqcOwnershipRelease, aqcSubmissionIdentity];
end;

function RequiredAgentCapabilities: TAgentQueueCapabilities;
begin
  Result := [aqcHeartbeat, aqcGateInspection, aqcAgentRegistration, aqcAttemptStatus,
    aqcOwnershipRelease, aqcSubmissionIdentity];
end;

function MapAgentDatabaseErrorCode(ErrorCode: Integer): TQueueErrorKind;
begin
  case ErrorCode of
    335544352: Result := qekPermissionDenied;
    335544336, 335544345, 335544451, 335544517: Result := qekConflict;
  else
    Result := qekUnavailable;
  end;
end;

function GeometryFromStock(const Stock: TSlipStock): TSlipGeometry;
var
  Rotated: Boolean;
begin
  ValidateSlipStock(Stock);
  Result := Default(TSlipGeometry);
  Rotated := (Stock.Orientation = 90) or (Stock.Orientation = 270);
  if Rotated then
  begin
    Result.WidthUm := Stock.HeightUm;
    Result.HeightUm := Stock.WidthUm;
  end
  else
  begin
    Result.WidthUm := Stock.WidthUm;
    Result.HeightUm := Stock.HeightUm;
  end;
  Result.Orientation := Stock.Orientation;
  Result.PhysicalDotsPerMmX := Stock.DotsPerMmX;
  Result.PhysicalDotsPerMmY := Stock.DotsPerMmY;
  Result.PhysicalWidthDots := RoundDots(Stock.WidthUm, Stock.DotsPerMmX);
  Result.PhysicalHeightDots := RoundDots(Stock.HeightUm, Stock.DotsPerMmY);
  if (Result.PhysicalWidthDots < 1) or (Result.PhysicalHeightDots < 1) or
     (Result.PhysicalWidthDots > MaxSlipAxisDots) or
     (Result.PhysicalHeightDots > MaxSlipAxisDots) or
     (Int64(Result.PhysicalWidthDots) * Result.PhysicalHeightDots > MaxSlipPixels) then
    raise EFixedSlipError.Create('Stock proof raster exceeds its supported bounds.');
  if Rotated then
  begin
    Result.LogicalWidthDots := Result.PhysicalHeightDots;
    Result.LogicalHeightDots := Result.PhysicalWidthDots;
    Result.LogicalDotsPerMmX := Stock.DotsPerMmY;
    Result.LogicalDotsPerMmY := Stock.DotsPerMmX;
  end
  else
  begin
    Result.LogicalWidthDots := Result.PhysicalWidthDots;
    Result.LogicalHeightDots := Result.PhysicalHeightDots;
    Result.LogicalDotsPerMmX := Stock.DotsPerMmX;
    Result.LogicalDotsPerMmY := Stock.DotsPerMmY;
  end;
  Result.OffsetXDots := RoundDots(Stock.OffsetXUm, Stock.DotsPerMmX);
  Result.OffsetYDots := RoundDots(Stock.OffsetYUm, Stock.DotsPerMmY);
  if (Abs(Int64(Result.OffsetXDots)) >= Result.PhysicalWidthDots) or
     (Abs(Int64(Result.OffsetYDots)) >= Result.PhysicalHeightDots) then
    raise EFixedSlipError.Create('Calibration offset moves the slip outside the stock.');
end;

function MissingClaimIdentityFields(const Claim: TQueueClaim): string;
begin
  Result := '';
  if Claim.JobID <= 0 then Result := Result + 'JOB_ID;';
  if Claim.JobItemID <= 0 then Result := Result + 'JOB_ITEM_ID;';
  if Claim.AttemptID <= 0 then Result := Result + 'ATTEMPT_ID;';
  if Claim.LabelID <= 0 then Result := Result + 'ISSUED_LABEL_ID;';
  if Claim.DispatchID <= 0 then Result := Result + 'DISPATCH_ID;';
  if Claim.DispatchRevision <= 0 then Result := Result + 'DISPATCH_REVISION;';
  if Claim.CopyNumber <= 0 then Result := Result + 'COPY_NUMBER;';
  if Claim.AgentID <= 0 then Result := Result + 'AGENT_ID;';
  if Claim.AgentGeneration <= 0 then Result := Result + 'AGENT_GENERATION;';
  if Claim.FenceToken = '' then Result := Result + 'FENCE_TOKEN;';
  if Claim.Epoch = '' then Result := Result + 'RESTORE_EPOCH;';
  if Claim.ProfileID <= 0 then Result := Result + 'PROFILE_ID;';
  if Claim.ProfileRevision <= 0 then Result := Result + 'PROFILE_REVISION;';
  if Claim.BindingHash = '' then Result := Result + 'BINDING_HASH;';
  if Claim.QueueName = '' then Result := Result + 'QUEUE_NAME;';
  if Claim.SubmissionState = '' then Result := Result + 'SUBMISSION_STATE;';
end;

function ClaimIdentityComplete(const Claim: TQueueClaim): Boolean;
begin
  Result := MissingClaimIdentityFields(Claim) = '';
end;

function ReadIdentityMatches(const Claim: TQueueClaim; JobID, JobItemID,
  LabelID, DispatchID: Int64; DispatchRevision, CopyNumber: Integer; AgentID,
  AgentGeneration, ProfileID: Int64; ProfileRevision: Integer;
  const Epoch, BindingHash, QueueName: string): Boolean;
begin
  Result := ClaimIdentityComplete(Claim) and
    (Claim.JobID = JobID) and (Claim.JobItemID = JobItemID) and
    (Claim.LabelID = LabelID) and (Claim.DispatchID = DispatchID) and
    (Claim.DispatchRevision = DispatchRevision) and (Claim.CopyNumber = CopyNumber) and
    (Claim.AgentID = AgentID) and (Claim.AgentGeneration = AgentGeneration) and
    (Claim.ProfileID = ProfileID) and (Claim.ProfileRevision = ProfileRevision) and
    (Claim.Epoch = Epoch) and (Claim.BindingHash = BindingHash) and
    (Claim.QueueName = QueueName);
end;

function ParseProtectedQueueRead(const Claim: TQueueClaim;
  const SnapshotJSON: string; const ProofBytes: TBytes;
  const ProfileJSON, ContentHash, ProofHash: string): TAgentReadParseResult;
var
  Fields: TSlipFields;
  Stock: TSlipStock;
  Geometry: TSlipGeometry;
  Missing: string;
begin
  Result := Default(TAgentReadParseResult);
  try
    if not IsSHA256(ContentHash) or (SHA256UTF8(SnapshotJSON) <> ContentHash) then
      raise EFixedSlipError.Create('Immutable snapshot content hash does not match.');
    Result.ContentHashValid := True;
    if not IsSHA256(ProofHash) or (SHA256Bytes(ProofBytes) <> ProofHash) then
      raise EFixedSlipError.Create('Immutable proof hash does not match.');
    Result.ProofHashValid := True;
    Fields := ReadSlipFields(SnapshotJSON, True);
    Stock := ReadSlipStock(ProfileJSON);
    if (Claim.LabelID > 0) and (Claim.LabelID <> Fields.LabelID) then
      raise EFixedSlipError.Create('Claimed label does not match immutable snapshot.');
    if (Claim.ProfileID > 0) and (Claim.ProfileID <> Stock.ProfileID) then
      raise EFixedSlipError.Create('Claimed profile does not match immutable stock.');
    if (Claim.ProfileRevision > 0) and (Claim.ProfileRevision <> Stock.Revision) then
      raise EFixedSlipError.Create('Claimed profile revision does not match immutable stock.');
    if (Claim.QueueName <> '') and (Claim.QueueName <> Stock.QueueName) then
      raise EFixedSlipError.Create('Claimed queue does not match immutable stock.');
    Geometry := GeometryFromStock(Stock);
    ValidateMonochromeProof(Geometry, ProofBytes);
    Result.ProofValid := True;
    Result.Material := Default(TQueuedPrintMaterial);
    Result.Material.ProofBytes := Copy(ProofBytes);
    Result.Material.ProofSHA256 := ProofHash;
    Result.Material.Backend := Stock.Backend;
    Result.Material.QueueName := Stock.QueueName;
    Result.Material.Media := Stock.Media;
    Result.Material.ThermalMode := Stock.ThermalMode;
    Result.Material.Geometry := Geometry;
    Result.Material.ProfileID := Stock.ProfileID;
    Result.Material.ProfileRevision := Stock.Revision;
    Result.Material.LabelID := Fields.LabelID;
    Result.Material.JobID := Claim.JobID;
    Result.Material.DispatchID := Claim.DispatchID;
    Result.Material.AttemptID := Claim.AttemptID;
    Result.Material.CopyNumber := Claim.CopyNumber;
    Result.Material.ProfileJSON := ProfileJSON;
    Missing := '';
    if Result.Material.AttemptID <= 0 then Missing := Missing + 'ATTEMPT_ID;';
    if Result.Material.JobID <= 0 then Missing := Missing + 'JOB_ID;';
    if Result.Material.DispatchID <= 0 then Missing := Missing + 'DISPATCH_ID;';
    if Result.Material.LabelID <= 0 then Missing := Missing + 'LABEL_ID;';
    if Result.Material.CopyNumber <= 0 then Missing := Missing + 'COPY_NUMBER;';
    if Claim.DispatchRevision <= 0 then Missing := Missing + 'DISPATCH_REVISION;';
    if Result.Material.ProfileID <= 0 then Missing := Missing + 'PROFILE_ID;';
    if Result.Material.ProfileRevision <= 0 then Missing := Missing + 'PROFILE_REVISION;';
    Result.MissingIdentityFields := Missing;
  except
    on E: Exception do
    begin
      Result.ErrorText := E.Message;
      Result.MissingIdentityFields := '';
    end;
  end;
end;

end.

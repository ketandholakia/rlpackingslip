unit RL.PrintAgentV2ContractTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.MigrationManifest,
  RL.SchemaCompatibility,
  RL.PrintAgentPorts,
  RL.PrintAgentQueueContract,
  RL.PrintRecovery,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.SlipPreviewData,
  RL.PrintTestFixtures;

type
  [TestFixture]
  TPrintAgentV2ContractTests = class
  private
    FData: TSlipPreviewData;
    FProof: TBytes;
    function CompleteClaim: TQueueClaim;
    function SnapshotJSON(LabelID: Int64): string;
  public
    [Setup] procedure Setup;
    [Test] procedure ManifestRequiresMigrationThirteen;
    [Test] procedure ManifestPreservesPriorChecksums;
    [Test] procedure ClaimDescriptorIsCompleteV2;
    [Test] procedure ReadDescriptorIsCompleteV2;
    [Test] procedure AttemptStateDescriptorIsObservationOnly;
    [Test] procedure RecoveryListDescriptorIsBounded;
    [Test] procedure FullCapabilitiesAdvertised;
    [Test] procedure LegacyPolicyAndWithheldProceduresDocumented;
    [Test] procedure CompleteClaimIdentityAccepted;
    [Test] procedure MissingJobAndItemIdentityRejected;
    [Test] procedure MissingAttemptAndLabelIdentityRejected;
    [Test] procedure MissingDispatchAndRevisionRejected;
    [Test] procedure MissingCopyNumberRejected;
    [Test] procedure MissingAgentAndGenerationRejected;
    [Test] procedure MissingFenceEpochAndQueueIdentityRejected;
    [Test] procedure MissingProfileIdentityRejected;
    [Test] procedure MissingSubmissionStateRejected;
    [Test] procedure ReadIdentityMatchingAccepted;
    [Test] procedure ReadIdentityMismatchRejected;
    [Test] procedure ParseProtectedReadCompleteIdentityAccepted;
    [Test] procedure ParseProtectedReadIncompleteIdentityReported;
    [Test] procedure ContractGapErrorKindRemainsAvailable;
  end;

implementation

procedure TPrintAgentV2ContractTests.Setup;
var
  Geometry: TSlipGeometry;
begin
  FData := SyntheticPreviewData;
  Geometry := MakeGeometry;
  FProof := MakeProof(Geometry);
end;

function TPrintAgentV2ContractTests.CompleteClaim: TQueueClaim;
begin
  Result := Default(TQueueClaim);
  Result.JobID := 1000;
  Result.JobItemID := 2000;
  Result.AttemptID := 5000;
  Result.DispatchID := 900;
  Result.LabelID := 9001;
  Result.CopyNumber := 1;
  Result.DispatchRevision := 2;
  Result.AgentID := 900;
  Result.AgentGeneration := 7;
  Result.ProfileID := 1;
  Result.ProfileRevision := 1;
  Result.Epoch := '10000000-0000-4000-8000-000000000001';
  Result.BindingHash := StringOfChar('a', 64);
  Result.FenceToken := '20000000-0000-4000-8000-000000000001';
  Result.QueueName := 'MOCK';
  Result.SubmissionState := 'CLAIMED_UNARMED';
end;

function TPrintAgentV2ContractTests.SnapshotJSON(LabelID: Int64): string;
begin
  Result := '{"schemaVersion":1,"labelId":' + IntToStr(LabelID) +
    ',"templateVersionId":1,"templateHash":"' + SHA256UTF8(FData.TemplateJSON) +
    '","customerName":"Example Customer","deliveryAddress":"Example Address",' +
    '"labelName":"TEST PRODUCT","quantity":6000,"packingText":"4 ROLL X 1500",' +
    '"boxNo":1,"boxTotal":17,"poNo":"5400094336","poDate":"2026-10-27",' +
    '"dispatchDate":"2026-11-05","companyName":"RADHE LABELS","location":"Sample location"}';
end;

procedure TPrintAgentV2ContractTests.ManifestRequiresMigrationThirteen;
var
  Manifest: TArray<TMigrationStamp>;
  I: Integer;
begin
  Manifest := CurrentMigrationManifest;
  // Current approved active baseline is migrations 001-018.
  Assert.AreEqual(18, Integer(Length(Manifest)));
  // Migration 013 retains its historical ordinal position and exact identity/checksum.
  for I := 0 to 12 do
    Assert.AreEqual(I + 1, Manifest[I].Version);
  Assert.AreEqual(13, Manifest[12].Version);
  Assert.AreEqual(ProtectedAgentQueueContractSHA256, Manifest[12].Checksum);
  Assert.AreEqual(64, Integer(Length(Manifest[12].Checksum)));
  Assert.IsTrue(Pos('013_protected_agent_queue_contract.sql', ProtectedAgentQueueContractFile) > 0);
  // Later forward migrations extend the baseline without replacing migration 013.
  Assert.AreEqual(14, Manifest[13].Version);
  Assert.AreEqual(PrintCenterReadersMigrationSHA256, Manifest[13].Checksum);
  Assert.AreEqual(15, Manifest[14].Version);
  Assert.AreEqual(OperationalStatusMigrationSHA256, Manifest[14].Checksum);
  Assert.AreEqual(16, Manifest[15].Version);
  Assert.AreEqual(ProtectedIssueMigrationSHA256, Manifest[15].Checksum);
  Assert.IsTrue(Pos('016_', ProtectedIssueMigrationFile) > 0);
  Assert.AreEqual(17, Manifest[16].Version);
  Assert.AreEqual(LabelSetupMigrationSHA256, Manifest[16].Checksum);
  Assert.IsTrue(Pos('017_', LabelSetupMigrationFile) > 0);
  Assert.AreEqual(18, Manifest[17].Version);
  Assert.AreEqual(DispatchImportMigrationSHA256, Manifest[17].Checksum);
  Assert.IsTrue(Pos('018_', DispatchImportMigrationFile) > 0);
  Assert.IsTrue(Pos('014_', PrintCenterReadersMigrationFile) > 0);
  Assert.IsTrue(Pos('015_', OperationalStatusMigrationFile) > 0);
end;

procedure TPrintAgentV2ContractTests.ManifestPreservesPriorChecksums;
var
  Manifest: TArray<TMigrationStamp>;
  I: Integer;
begin
  Manifest := CurrentMigrationManifest;
  for I := 0 to 11 do
    Assert.AreEqual(I + 1, Manifest[I].Version);
  Assert.AreEqual(12, Manifest[11].Version);
  Assert.AreEqual(PrintSupersessionMigrationSHA256, Manifest[11].Checksum);
  Assert.AreEqual(ProtectedQueueMigrationSHA256, Manifest[8].Checksum);
  Assert.AreEqual(IssuedCatalogMigrationSHA256, Manifest[10].Checksum);
end;

procedure TPrintAgentV2ContractTests.ClaimDescriptorIsCompleteV2;
var
  Descriptor: TAgentProcedureDescriptor;
begin
  Descriptor := AgentProcedureDescriptor(aqpClaim);
  Assert.AreEqual('RL_PRINT_CLAIM_V2', Descriptor.Name);
  Assert.AreEqual(Ord(aptWriteCommit), Ord(Descriptor.Transaction));
  for var FieldName in ['JOB_ID', 'JOB_ITEM_ID', 'ATTEMPT_ID', 'ISSUED_LABEL_ID',
    'DISPATCH_ID', 'DISPATCH_REVISION', 'COPY_NUMBER', 'AGENT_ID', 'AGENT_GENERATION',
    'FENCE_TOKEN', 'RESTORE_EPOCH', 'PROFILE_ID', 'PROFILE_REVISION', 'BINDING_HASH',
    'QUEUE_NAME', 'SUBMISSION_STATE'] do
    Assert.IsTrue(Pos(FieldName, Descriptor.Outputs) > 0, FieldName);
end;

procedure TPrintAgentV2ContractTests.ReadDescriptorIsCompleteV2;
var
  Descriptor: TAgentProcedureDescriptor;
begin
  Descriptor := AgentProcedureDescriptor(aqpRead);
  Assert.AreEqual('RL_PRINT_READ_V2', Descriptor.Name);
  Assert.AreEqual(Ord(aptReadRollback), Ord(Descriptor.Transaction));
  for var FieldName in ['JOB_ID', 'JOB_ITEM_ID', 'ISSUED_LABEL_ID', 'DISPATCH_ID',
    'DISPATCH_REVISION', 'COPY_NUMBER', 'AGENT_ID', 'AGENT_GENERATION', 'RESTORE_EPOCH',
    'PROFILE_ID', 'PROFILE_REVISION', 'BINDING_HASH', 'QUEUE_NAME', 'SNAPSHOT_JSON',
    'PROOF_BYTES', 'PROFILE_JSON', 'CONTENT_HASH', 'PROOF_HASH'] do
    Assert.IsTrue(Pos(FieldName, Descriptor.Outputs) > 0, FieldName);
end;

procedure TPrintAgentV2ContractTests.AttemptStateDescriptorIsObservationOnly;
var
  Descriptor: TAgentProcedureDescriptor;
begin
  Descriptor := AgentProcedureDescriptor(aqpAttemptState);
  Assert.AreEqual('RL_PRINT_ATTEMPT_STATE', Descriptor.Name);
  Assert.AreEqual(Ord(aptReadRollback), Ord(Descriptor.Transaction));
  for var FieldName in ['ATTEMPT_ID', 'JOB_ID', 'STATE_CODE', 'SUBMISSION_STATE',
    'DOCUMENT_TAG', 'SPOOL_ID', 'BYTE_COUNT', 'ERROR_TEXT', 'QUEUE_HELD'] do
    Assert.IsTrue(Pos(FieldName, Descriptor.Outputs) > 0, FieldName);
  Assert.IsTrue(Pos('FENCE_TOKEN', Descriptor.Outputs) = 0);
  Assert.IsTrue(Pos('PROOF_BYTES', Descriptor.Outputs) = 0);
  Assert.IsTrue(Pos('CUSTOMER', Descriptor.Outputs) = 0);
end;

procedure TPrintAgentV2ContractTests.RecoveryListDescriptorIsBounded;
var
  Descriptor: TAgentProcedureDescriptor;
begin
  Descriptor := AgentProcedureDescriptor(aqpRecoveryList);
  Assert.AreEqual('RL_PRINT_RECOVERY_LIST', Descriptor.Name);
  Assert.AreEqual(Ord(aptReadRollback), Ord(Descriptor.Transaction));
  for var FieldName in ['P_GENERATION', 'P_EPOCH', 'P_AFTER_ATTEMPT', 'P_MAX_ROWS'] do
    Assert.IsTrue(Pos(FieldName, Descriptor.Inputs) > 0, FieldName);
  for var FieldName in ['RECORD_KIND', 'RECOVERY_CLASS', 'OWNERSHIP_CLASS',
    'ATTEMPT_ID', 'STATE_CODE', 'SUBMISSION_STATE', 'DOCUMENT_TAG', 'QUEUE_HELD'] do
    Assert.IsTrue(Pos(FieldName, Descriptor.Outputs) > 0, FieldName);
end;

procedure TPrintAgentV2ContractTests.FullCapabilitiesAdvertised;
begin
  Assert.IsTrue(RequiredAgentCapabilities - SupportedProtectedAgentCapabilities = []);
  Assert.IsTrue(aqcAttemptStatus in SupportedProtectedAgentCapabilities);
  Assert.IsTrue(aqcSubmissionIdentity in SupportedProtectedAgentCapabilities);
  Assert.AreEqual('', AgentQueueContractGaps);
  Assert.AreEqual(13, AgentQueueContractVersion);
end;

procedure TPrintAgentV2ContractTests.LegacyPolicyAndWithheldProceduresDocumented;
begin
  Assert.IsTrue(Pos('MISSING_JOB_DISPATCH_COPY_IDENTITY', LegacyAgentQueueContractGaps) > 0);
  Assert.IsTrue(Pos('MISSING_ATTEMPT_STATE_QUERY', LegacyAgentQueueContractGaps) > 0);
  Assert.IsTrue(Pos('MISSING_STALE_INFLIGHT_INSPECTION', LegacyAgentQueueContractGaps) > 0);
  for var ProcName in ['RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2',
    'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST'] do
    Assert.IsTrue(Pos(ProcName, AgentQueueRequiredProcedures) > 0, ProcName);
  for var ProcName in ['RL_PRINT_RECOVER', 'RL_PRINT_RECONCILE', 'RL_PRINT_RELEASE',
    'RL_PRINT_ROTATE', 'RL_PRINT_CANCEL'] do
    Assert.IsTrue(Pos(ProcName, AgentQueueWithheldSupervisorProcedures) > 0, ProcName);
end;

procedure TPrintAgentV2ContractTests.CompleteClaimIdentityAccepted;
var
  Claim: TQueueClaim;
begin
  Claim := CompleteClaim;
  Assert.AreEqual('', MissingClaimIdentityFields(Claim));
  Assert.IsTrue(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingJobAndItemIdentityRejected;
var
  Claim: TQueueClaim;
  Missing: string;
begin
  Claim := CompleteClaim;
  Claim.JobID := 0;
  Claim.JobItemID := 0;
  Missing := MissingClaimIdentityFields(Claim);
  Assert.IsTrue(Pos('JOB_ID;', Missing) > 0);
  Assert.IsTrue(Pos('JOB_ITEM_ID;', Missing) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingAttemptAndLabelIdentityRejected;
var
  Claim: TQueueClaim;
  Missing: string;
begin
  Claim := CompleteClaim;
  Claim.AttemptID := 0;
  Claim.LabelID := 0;
  Missing := MissingClaimIdentityFields(Claim);
  Assert.IsTrue(Pos('ATTEMPT_ID;', Missing) > 0);
  Assert.IsTrue(Pos('ISSUED_LABEL_ID;', Missing) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingDispatchAndRevisionRejected;
var
  Claim: TQueueClaim;
  Missing: string;
begin
  Claim := CompleteClaim;
  Claim.DispatchID := 0;
  Claim.DispatchRevision := 0;
  Missing := MissingClaimIdentityFields(Claim);
  Assert.IsTrue(Pos('DISPATCH_ID;', Missing) > 0);
  Assert.IsTrue(Pos('DISPATCH_REVISION;', Missing) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingCopyNumberRejected;
var
  Claim: TQueueClaim;
begin
  Claim := CompleteClaim;
  Claim.CopyNumber := 0;
  Assert.IsTrue(Pos('COPY_NUMBER;', MissingClaimIdentityFields(Claim)) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingAgentAndGenerationRejected;
var
  Claim: TQueueClaim;
  Missing: string;
begin
  Claim := CompleteClaim;
  Claim.AgentID := 0;
  Claim.AgentGeneration := 0;
  Missing := MissingClaimIdentityFields(Claim);
  Assert.IsTrue(Pos('AGENT_ID;', Missing) > 0);
  Assert.IsTrue(Pos('AGENT_GENERATION;', Missing) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingFenceEpochAndQueueIdentityRejected;
var
  Claim: TQueueClaim;
  Missing: string;
begin
  Claim := CompleteClaim;
  Claim.FenceToken := '';
  Claim.Epoch := '';
  Claim.BindingHash := '';
  Claim.QueueName := '';
  Missing := MissingClaimIdentityFields(Claim);
  Assert.IsTrue(Pos('FENCE_TOKEN;', Missing) > 0);
  Assert.IsTrue(Pos('RESTORE_EPOCH;', Missing) > 0);
  Assert.IsTrue(Pos('BINDING_HASH;', Missing) > 0);
  Assert.IsTrue(Pos('QUEUE_NAME;', Missing) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingProfileIdentityRejected;
var
  Claim: TQueueClaim;
  Missing: string;
begin
  Claim := CompleteClaim;
  Claim.ProfileID := 0;
  Claim.ProfileRevision := 0;
  Missing := MissingClaimIdentityFields(Claim);
  Assert.IsTrue(Pos('PROFILE_ID;', Missing) > 0);
  Assert.IsTrue(Pos('PROFILE_REVISION;', Missing) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.MissingSubmissionStateRejected;
var
  Claim: TQueueClaim;
begin
  Claim := CompleteClaim;
  Claim.SubmissionState := '';
  Assert.IsTrue(Pos('SUBMISSION_STATE;', MissingClaimIdentityFields(Claim)) > 0);
  Assert.IsFalse(ClaimIdentityComplete(Claim));
end;

procedure TPrintAgentV2ContractTests.ReadIdentityMatchingAccepted;
var
  Claim: TQueueClaim;
begin
  Claim := CompleteClaim;
  Assert.IsTrue(ReadIdentityMatches(Claim, Claim.JobID, Claim.JobItemID, Claim.LabelID,
    Claim.DispatchID, Claim.DispatchRevision, Claim.CopyNumber, Claim.AgentID,
    Claim.AgentGeneration, Claim.ProfileID, Claim.ProfileRevision, Claim.Epoch,
    Claim.BindingHash, Claim.QueueName));
end;

procedure TPrintAgentV2ContractTests.ReadIdentityMismatchRejected;
var
  Claim: TQueueClaim;
begin
  Claim := CompleteClaim;
  Assert.IsFalse(ReadIdentityMatches(Claim, Claim.JobID + 1, Claim.JobItemID, Claim.LabelID,
    Claim.DispatchID, Claim.DispatchRevision, Claim.CopyNumber, Claim.AgentID,
    Claim.AgentGeneration, Claim.ProfileID, Claim.ProfileRevision, Claim.Epoch,
    Claim.BindingHash, Claim.QueueName));
  Assert.IsFalse(ReadIdentityMatches(Claim, Claim.JobID, Claim.JobItemID + 1, Claim.LabelID,
    Claim.DispatchID, Claim.DispatchRevision, Claim.CopyNumber, Claim.AgentID,
    Claim.AgentGeneration, Claim.ProfileID, Claim.ProfileRevision, Claim.Epoch,
    Claim.BindingHash, Claim.QueueName));
  Assert.IsFalse(ReadIdentityMatches(Claim, Claim.JobID, Claim.JobItemID, Claim.LabelID,
    Claim.DispatchID, Claim.DispatchRevision, Claim.CopyNumber, Claim.AgentID + 1,
    Claim.AgentGeneration, Claim.ProfileID, Claim.ProfileRevision, Claim.Epoch,
    Claim.BindingHash, Claim.QueueName));
  Assert.IsFalse(ReadIdentityMatches(Claim, Claim.JobID, Claim.JobItemID, Claim.LabelID,
    Claim.DispatchID, Claim.DispatchRevision, Claim.CopyNumber, Claim.AgentID,
    Claim.AgentGeneration + 1, Claim.ProfileID, Claim.ProfileRevision, Claim.Epoch,
    Claim.BindingHash, Claim.QueueName));
  Assert.IsFalse(ReadIdentityMatches(Claim, Claim.JobID, Claim.JobItemID, Claim.LabelID,
    Claim.DispatchID, Claim.DispatchRevision, Claim.CopyNumber, Claim.AgentID,
    Claim.AgentGeneration, Claim.ProfileID, Claim.ProfileRevision, Claim.Epoch,
    Claim.BindingHash, 'OTHER'));
  Assert.IsFalse(ReadIdentityMatches(Claim, 0, Claim.JobItemID, Claim.LabelID,
    Claim.DispatchID, Claim.DispatchRevision, Claim.CopyNumber, Claim.AgentID,
    Claim.AgentGeneration, Claim.ProfileID, Claim.ProfileRevision, Claim.Epoch,
    Claim.BindingHash, Claim.QueueName));
end;

procedure TPrintAgentV2ContractTests.ParseProtectedReadCompleteIdentityAccepted;
var
  Claim: TQueueClaim;
  Snapshot: string;
  Parsed: TAgentReadParseResult;
begin
  Claim := CompleteClaim;
  Claim.LabelID := 9001;
  Snapshot := SnapshotJSON(9001);
  Parsed := ParseProtectedQueueRead(Claim, Snapshot, FProof, FData.StockJSON,
    SHA256UTF8(Snapshot), SHA256Bytes(FProof));
  Assert.AreEqual('', Parsed.ErrorText);
  Assert.IsTrue(Parsed.ProofValid);
  Assert.AreEqual('', Parsed.MissingIdentityFields);
  Assert.AreEqual(Int64(1000), Parsed.Material.JobID);
  Assert.AreEqual(Int64(900), Parsed.Material.DispatchID);
  Assert.AreEqual(1, Parsed.Material.CopyNumber);
end;

procedure TPrintAgentV2ContractTests.ParseProtectedReadIncompleteIdentityReported;
var
  Claim: TQueueClaim;
  Snapshot: string;
  Parsed: TAgentReadParseResult;
begin
  Claim := CompleteClaim;
  Claim.LabelID := 9001;
  Claim.JobID := 0;
  Claim.JobItemID := 0;
  Claim.DispatchID := 0;
  Claim.CopyNumber := 0;
  Claim.DispatchRevision := 0;
  Claim.AgentID := 0;
  Claim.AgentGeneration := 0;
  Snapshot := SnapshotJSON(9001);
  Parsed := ParseProtectedQueueRead(Claim, Snapshot, FProof, FData.StockJSON,
    SHA256UTF8(Snapshot), SHA256Bytes(FProof));
  Assert.AreEqual('', Parsed.ErrorText);
  for var FieldName in ['JOB_ID;', 'DISPATCH_ID;', 'COPY_NUMBER;', 'DISPATCH_REVISION;'] do
    Assert.IsTrue(Pos(FieldName, Parsed.MissingIdentityFields) > 0, FieldName);
end;

procedure TPrintAgentV2ContractTests.ContractGapErrorKindRemainsAvailable;
var
  RaisedKind: TQueueErrorKind;
begin
  try
    raise EPrintQueueError.Create(qekContractGap, 'MIGRATION_013_REQUIRED');
  except
    on E: EPrintQueueError do
      RaisedKind := E.Kind;
  end;
  Assert.AreEqual(Ord(qekContractGap), Ord(RaisedKind));
  Assert.IsTrue(Pos('CONTRACT_GAP', QueueErrorKindCode(qekContractGap)) > 0);
end;

end.

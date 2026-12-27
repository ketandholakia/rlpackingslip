unit RL.PrintAgentQueueContractTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.SlipBitmap,
  RL.SlipPreviewData,
  RL.PrintAgentPorts,
  RL.PrinterProfile,
  RL.PrintAgentQueueContract,
  RL.PrintRecovery,
  RL.PrintTestFixtures;

type
  [TestFixture]
  TPrintAgentQueueContractTests = class
  private
    FData: TSlipPreviewData;
    FGeometry: TSlipGeometry;
    FProof: TBytes;
    FStock: TSlipStock;
    function SnapshotJSON(LabelID: Int64): string;
    function ValidClaim: TQueueClaim;
    procedure ExpectReadError(const Claim: TQueueClaim; const Snapshot, Profile,
      ContentHash, ProofHash: string; const Proof: TBytes);
  public
    [Setup] procedure Setup;
    [Test] procedure ProcedureDescriptorsMatchProtectedSurface;
    [Test] procedure SupportedCapabilitiesReportGap;
    [Test] procedure RequiredCapabilitiesIncludeEverySeam;
    [Test] procedure ErrorCodeMappingIsNumericAndConservative;
    [Test] procedure GeometryFromStockMatchesFixture;
    [Test] procedure GeometryFromStockRotatedSwapsAxes;
    [Test] procedure ParseProtectedReadValidMaterial;
    [Test] procedure ParseProtectedReadRejectsContentHash;
    [Test] procedure ParseProtectedReadRejectsProofHash;
    [Test] procedure ParseProtectedReadRejectsInvalidBitmap;
    [Test] procedure ParseProtectedReadRejectsLabelMismatch;
    [Test] procedure ParseProtectedReadRejectsProfileMismatch;
    [Test] procedure ParseProtectedReadRejectsQueueMismatch;
    [Test] procedure ParseProtectedReadReportsMissingIdentity;
    [Test] procedure ParseProtectedReadCarriesProfileJSON;
    [Test] procedure CarriedProfileJSONParsesAsPrinterProfile;
    [Test] procedure ContractGapTextListsProtectedMissingFields;
    [Test] procedure WithheldSupervisorProceduresAreExplicit;
  end;

implementation

procedure TPrintAgentQueueContractTests.Setup;
var
  Template: TSlipTemplate;
begin
  FData := SyntheticPreviewData;
  Template := ReadSlipTemplate(FData.TemplateJSON);
  FStock := ReadSlipStock(FData.StockJSON);
  FGeometry := MakeSlipGeometry(Template, FStock);
  FProof := MakeProof(FGeometry);
end;

function TPrintAgentQueueContractTests.SnapshotJSON(LabelID: Int64): string;
begin
  Result := '{"schemaVersion":1,"labelId":' + IntToStr(LabelID) +
    ',"templateVersionId":1,"templateHash":"' + SHA256UTF8(FData.TemplateJSON) +
    '","customerName":"Example Customer","deliveryAddress":"Example Address",' +
    '"labelName":"TEST PRODUCT","quantity":6000,"packingText":"4 ROLL X 1500",' +
    '"boxNo":1,"boxTotal":17,"poNo":"5400094336","poDate":"2026-10-27",' +
    '"dispatchDate":"2026-11-05","companyName":"RADHE LABELS","location":"Sample location"}';
end;

function TPrintAgentQueueContractTests.ValidClaim: TQueueClaim;
begin
  Result := Default(TQueueClaim);
  Result.JobID := 1000;
  Result.AttemptID := 5000;
  Result.DispatchID := 900;
  Result.LabelID := 9001;
  Result.CopyNumber := 1;
  Result.DispatchRevision := 1;
  Result.ProfileID := 1;
  Result.ProfileRevision := 1;
  Result.Epoch := '10000000-0000-4000-8000-000000000001';
  Result.BindingHash := StringOfChar('a', 64);
  Result.FenceToken := '20000000-0000-4000-8000-000000000001';
  Result.QueueName := 'MOCK';
end;

procedure TPrintAgentQueueContractTests.ExpectReadError(const Claim: TQueueClaim;
  const Snapshot, Profile, ContentHash, ProofHash: string; const Proof: TBytes);
var
  Parsed: TAgentReadParseResult;
begin
  Parsed := ParseProtectedQueueRead(Claim, Snapshot, Proof, Profile, ContentHash, ProofHash);
  Assert.IsTrue(Parsed.ErrorText <> '', 'Expected a read validation error.');
  Assert.IsFalse(Parsed.ProofValid);
end;

procedure TPrintAgentQueueContractTests.ProcedureDescriptorsMatchProtectedSurface;
var
  Kind: TAgentQueueProcedureKind;
  Descriptor: TAgentProcedureDescriptor;
  Names: string;
begin
  Names := '';
  for Kind := Low(TAgentQueueProcedureKind) to High(TAgentQueueProcedureKind) do
  begin
    Descriptor := AgentProcedureDescriptor(Kind);
    Assert.IsTrue(Pos('RL_', Descriptor.Name) = 1);
    Assert.AreEqual('RL_AGENT', Descriptor.Role);
    Assert.IsTrue(Pos('P_', Descriptor.Inputs) > 0);
    if Kind = aqpHeartbeat then
    begin
      Assert.AreEqual('RL_PRINT_HEARTBEAT', Descriptor.Name);
      Assert.AreEqual(Ord(aptWriteCommit), Ord(Descriptor.Transaction));
    end;
    if Kind = aqpNextAttempt then
    begin
      Assert.AreEqual('RL_NEXT_ATTEMPT', Descriptor.Name);
      Assert.AreEqual(Ord(aptReadRollback), Ord(Descriptor.Transaction));
    end;
    if Kind = aqpClaim then Assert.AreEqual('RL_PRINT_CLAIM_V2', Descriptor.Name);
    if Kind = aqpRead then Assert.AreEqual('RL_PRINT_READ_V2', Descriptor.Name);
    if Kind = aqpArm then Assert.AreEqual('RL_PRINT_ARM', Descriptor.Name);
    if Kind = aqpFinish then Assert.AreEqual('RL_PRINT_FINISH', Descriptor.Name);
    if Kind = aqpReceipt then Assert.AreEqual('RL_PRINT_RECEIPT', Descriptor.Name);
    if Kind = aqpAttemptState then Assert.AreEqual('RL_PRINT_ATTEMPT_STATE', Descriptor.Name);
    if Kind = aqpRecoveryList then Assert.AreEqual('RL_PRINT_RECOVERY_LIST', Descriptor.Name);
    Names := Names + Descriptor.Name + '|';
  end;
  Assert.IsTrue(Pos('RL_PRINT_CLAIM_V2|', Names) > 0);
  Assert.IsTrue(Pos('RL_PRINT_READ_V2|', Names) > 0);
  Assert.IsTrue(Pos('RL_PRINT_ATTEMPT_STATE|', Names) > 0);
  Assert.IsTrue(Pos('RL_PRINT_RECOVERY_LIST|', Names) > 0);
end;

procedure TPrintAgentQueueContractTests.SupportedCapabilitiesReportGap;
var
  Supported, Missing: TAgentQueueCapabilities;
begin
  Supported := SupportedProtectedAgentCapabilities;
  Assert.IsTrue(aqcHeartbeat in Supported);
  Assert.IsTrue(aqcAgentRegistration in Supported);
  Assert.IsTrue(aqcAttemptStatus in Supported);
  Assert.IsTrue(aqcSubmissionIdentity in Supported);
  Missing := RequiredAgentCapabilities - Supported;
  Assert.IsTrue(Missing = []);
  Assert.AreEqual('', AgentQueueContractGaps);
  Assert.IsTrue(Pos('RL_PRINT_CLAIM_V2', AgentQueueRequiredProcedures) > 0);
  Assert.IsTrue(Pos('RL_PRINT_RECOVERY_LIST', AgentQueueRequiredProcedures) > 0);
  Assert.AreEqual(13, AgentQueueContractVersion);
end;

procedure TPrintAgentQueueContractTests.RequiredCapabilitiesIncludeEverySeam;
var
  Required: TAgentQueueCapabilities;
  Capability: TAgentQueueCapability;
  Count: Integer;
begin
  Required := RequiredAgentCapabilities;
  Count := 0;
  for Capability in Required do Inc(Count);
  Assert.AreEqual(6, Count);
  Assert.IsTrue(aqcHeartbeat in Required);
  Assert.IsTrue(aqcGateInspection in Required);
  Assert.IsTrue(aqcAgentRegistration in Required);
  Assert.IsTrue(aqcAttemptStatus in Required);
  Assert.IsTrue(aqcOwnershipRelease in Required);
  Assert.IsTrue(aqcSubmissionIdentity in Required);
end;

procedure TPrintAgentQueueContractTests.ErrorCodeMappingIsNumericAndConservative;
begin
  Assert.AreEqual(Ord(qekPermissionDenied), Ord(MapAgentDatabaseErrorCode(335544352)));
  Assert.AreEqual(Ord(qekConflict), Ord(MapAgentDatabaseErrorCode(335544336)));
  Assert.AreEqual(Ord(qekConflict), Ord(MapAgentDatabaseErrorCode(335544345)));
  Assert.AreEqual(Ord(qekConflict), Ord(MapAgentDatabaseErrorCode(335544451)));
  Assert.AreEqual(Ord(qekConflict), Ord(MapAgentDatabaseErrorCode(335544517)));
  Assert.AreEqual(Ord(qekUnavailable), Ord(MapAgentDatabaseErrorCode(999999)));
end;

procedure TPrintAgentQueueContractTests.GeometryFromStockMatchesFixture;
var
  Geometry: TSlipGeometry;
begin
  Geometry := GeometryFromStock(FStock);
  Assert.AreEqual(FGeometry.WidthUm, Geometry.WidthUm);
  Assert.AreEqual(FGeometry.HeightUm, Geometry.HeightUm);
  Assert.AreEqual(FGeometry.PhysicalWidthDots, Geometry.PhysicalWidthDots);
  Assert.AreEqual(FGeometry.PhysicalHeightDots, Geometry.PhysicalHeightDots);
  Assert.AreEqual(FGeometry.LogicalWidthDots, Geometry.LogicalWidthDots);
  Assert.AreEqual(FGeometry.LogicalHeightDots, Geometry.LogicalHeightDots);
  Assert.AreEqual(FGeometry.Orientation, Geometry.Orientation);
end;

procedure TPrintAgentQueueContractTests.GeometryFromStockRotatedSwapsAxes;
var
  Rotated: TSlipStock;
  Geometry: TSlipGeometry;
begin
  Rotated := FStock;
  Rotated.Orientation := 90;
  Geometry := GeometryFromStock(Rotated);
  Assert.AreEqual(Rotated.HeightUm, Geometry.WidthUm);
  Assert.AreEqual(Rotated.WidthUm, Geometry.HeightUm);
  Assert.AreEqual(RoundDots(Rotated.WidthUm, Rotated.DotsPerMmX), Geometry.PhysicalWidthDots);
  Assert.AreEqual(RoundDots(Rotated.HeightUm, Rotated.DotsPerMmY), Geometry.PhysicalHeightDots);
  Assert.AreEqual(Geometry.PhysicalHeightDots, Geometry.LogicalWidthDots);
  Assert.AreEqual(Geometry.PhysicalWidthDots, Geometry.LogicalHeightDots);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadValidMaterial;
var
  Parsed: TAgentReadParseResult;
  Snapshot, ContentHash, ProofHash: string;
begin
  Snapshot := SnapshotJSON(9001);
  ContentHash := SHA256UTF8(Snapshot);
  ProofHash := SHA256Bytes(FProof);
  Parsed := ParseProtectedQueueRead(ValidClaim, Snapshot, FProof, FData.StockJSON,
    ContentHash, ProofHash);
  Assert.AreEqual('', Parsed.ErrorText);
  Assert.IsTrue(Parsed.ContentHashValid);
  Assert.IsTrue(Parsed.ProofHashValid);
  Assert.IsTrue(Parsed.ProofValid);
  Assert.AreEqual('', Parsed.MissingIdentityFields);
  Assert.AreEqual(Int64(9001), Parsed.Material.LabelID);
  Assert.AreEqual(Int64(5000), Parsed.Material.AttemptID);
  Assert.AreEqual(Int64(1), Parsed.Material.ProfileID);
  Assert.AreEqual('MOCK', Parsed.Material.QueueName);
  Assert.AreEqual('WINDOWS', Parsed.Material.Backend);
  Assert.AreEqual('GAP', Parsed.Material.Media);
  Assert.AreEqual('TRANSFER', Parsed.Material.ThermalMode);
  Assert.AreEqual(ProofHash, Parsed.Material.ProofSHA256);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadRejectsContentHash;
begin
  ExpectReadError(ValidClaim, SnapshotJSON(9001), FData.StockJSON,
    StringOfChar('0', 64), SHA256Bytes(FProof), FProof);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadRejectsProofHash;
var
  Snapshot: string;
begin
  Snapshot := SnapshotJSON(9001);
  ExpectReadError(ValidClaim, Snapshot, FData.StockJSON, SHA256UTF8(Snapshot),
    StringOfChar('0', 64), FProof);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadRejectsInvalidBitmap;
var
  Snapshot, ContentHash, ProofHash: string;
  Tampered: TBytes;
begin
  Snapshot := SnapshotJSON(9001);
  ContentHash := SHA256UTF8(Snapshot);
  Tampered := Copy(FProof);
  Tampered[0] := $00;
  ProofHash := SHA256Bytes(Tampered);
  ExpectReadError(ValidClaim, Snapshot, FData.StockJSON, ContentHash, ProofHash, Tampered);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadRejectsLabelMismatch;
var
  Claim: TQueueClaim;
  Snapshot: string;
begin
  Claim := ValidClaim;
  Claim.LabelID := 9002;
  Snapshot := SnapshotJSON(9001);
  ExpectReadError(Claim, Snapshot, FData.StockJSON, SHA256UTF8(Snapshot),
    SHA256Bytes(FProof), FProof);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadRejectsProfileMismatch;
var
  Claim: TQueueClaim;
  Snapshot: string;
begin
  Claim := ValidClaim;
  Claim.ProfileID := 99;
  Snapshot := SnapshotJSON(9001);
  ExpectReadError(Claim, Snapshot, FData.StockJSON, SHA256UTF8(Snapshot),
    SHA256Bytes(FProof), FProof);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadRejectsQueueMismatch;
var
  Claim: TQueueClaim;
  Snapshot: string;
begin
  Claim := ValidClaim;
  Claim.QueueName := 'OTHER';
  Snapshot := SnapshotJSON(9001);
  ExpectReadError(Claim, Snapshot, FData.StockJSON, SHA256UTF8(Snapshot),
    SHA256Bytes(FProof), FProof);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadReportsMissingIdentity;
var
  Claim: TQueueClaim;
  Snapshot: string;
  Parsed: TAgentReadParseResult;
begin
  Claim := ValidClaim;
  Claim.JobID := 0;
  Claim.DispatchID := 0;
  Claim.CopyNumber := 0;
  Claim.DispatchRevision := 0;
  Snapshot := SnapshotJSON(9001);
  Parsed := ParseProtectedQueueRead(Claim, Snapshot, FProof, FData.StockJSON,
    SHA256UTF8(Snapshot), SHA256Bytes(FProof));
  Assert.AreEqual('', Parsed.ErrorText);
  Assert.IsTrue(Pos('JOB_ID', Parsed.MissingIdentityFields) > 0);
  Assert.IsTrue(Pos('DISPATCH_ID', Parsed.MissingIdentityFields) > 0);
  Assert.IsTrue(Pos('COPY_NUMBER', Parsed.MissingIdentityFields) > 0);
  Assert.IsTrue(Pos('DISPATCH_REVISION', Parsed.MissingIdentityFields) > 0);
  Assert.AreEqual(Int64(0), Parsed.Material.JobID);
  Assert.AreEqual(Int64(0), Parsed.Material.DispatchID);
  Assert.AreEqual(0, Parsed.Material.CopyNumber);
end;

procedure TPrintAgentQueueContractTests.ParseProtectedReadCarriesProfileJSON;
var
  Parsed: TAgentReadParseResult;
  Snapshot: string;
begin
  // The frozen profile JSON is carried on the material record only after the
  // content hash, proof hash and cross-checks have all passed, so the
  // supervised test backend can rely on it.
  Snapshot := SnapshotJSON(9001);
  Parsed := ParseProtectedQueueRead(ValidClaim, Snapshot, FProof, FData.StockJSON,
    SHA256UTF8(Snapshot), SHA256Bytes(FProof));
  Assert.AreEqual('', Parsed.ErrorText);
  Assert.AreEqual(FData.StockJSON, Parsed.Material.ProfileJSON);
end;

procedure TPrintAgentQueueContractTests.CarriedProfileJSONParsesAsPrinterProfile;
var
  Profile: TPrinterProfile;
begin
  Profile := ReadPrinterProfile(FData.StockJSON);
  Assert.AreEqual(1, Profile.SchemaVersion);
  Assert.AreEqual(Int64(1), Profile.ProfileID);
  Assert.AreEqual(1, Profile.Revision);
  Assert.AreEqual('TEST-HOST', Profile.Host);
  Assert.AreEqual('MOCK', Profile.QueueName);
  Assert.AreEqual('WINDOWS', Profile.Backend);
  Assert.AreEqual(150000, Profile.WidthUm);
  Assert.AreEqual(100000, Profile.HeightUm);
  Assert.AreEqual(3000, Profile.GapUm);
end;

procedure TPrintAgentQueueContractTests.ContractGapTextListsProtectedMissingFields;
begin
  Assert.IsTrue(Pos('MISSING_JOB_DISPATCH_COPY_IDENTITY', LegacyAgentQueueContractGaps) > 0);
  Assert.IsTrue(Pos('MISSING_ATTEMPT_STATE_QUERY', LegacyAgentQueueContractGaps) > 0);
  Assert.IsTrue(Pos('MISSING_STALE_INFLIGHT_INSPECTION', LegacyAgentQueueContractGaps) > 0);
  Assert.AreEqual('', AgentQueueContractGaps);
end;

procedure TPrintAgentQueueContractTests.WithheldSupervisorProceduresAreExplicit;
begin
  Assert.IsTrue(Pos('RL_PRINT_RECOVER', AgentQueueWithheldSupervisorProcedures) > 0);
  Assert.IsTrue(Pos('RL_PRINT_RECONCILE', AgentQueueWithheldSupervisorProcedures) > 0);
  Assert.IsTrue(Pos('RL_PRINT_RELEASE', AgentQueueWithheldSupervisorProcedures) > 0);
  Assert.IsTrue(Pos('RL_PRINT_ROTATE', AgentQueueWithheldSupervisorProcedures) > 0);
end;

end.

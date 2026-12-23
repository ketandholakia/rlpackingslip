unit RL.PrintCenterTestDoubles;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  RL.PrintRequestTypes,
  RL.PrintQueue,
  RL.IssuedLabelCatalog,
  RL.DispatchWorkflow,
  RL.PrintProofValidation,
  RL.PrintRequests,
  RL.PrintCenterModels,
  RL.PrintCenterQueue,
  RL.PrintOperationalStatus;

type
  TPrintCenterTestCatalog = class(TInterfacedObject, IIssuedLabelCatalog)
  private
    FTemplateJSON, FStockJSON: string;
    FBytes: TBytes;
    FFaultLabels: TArray<Int64>;
    FFaultCodes: TArray<Integer>;
    function FaultFor(LabelID: Int64): Integer;
  public
    Rows: TArray<TIssuedLabelRow>;
    Binding: TPrintBinding;
    ReadBindingCalls, ReadProofCalls, ReadCatalogCalls: Integer;
    FailReadCatalog, FailReadProof: Boolean;
    constructor Create;
    procedure SeedDefault;
    procedure SeedSingle;
    procedure SeedManyBoxes(Count: Integer);
    procedure SetFault(LabelID: Int64; Fault: Integer);
    procedure SetAllFault(Fault: Integer);
    procedure ClearFaults;
    function ReadCatalog(const Dispatch: TGUID): TArray<TIssuedLabelRow>;
    function ReadProof(const Dispatch: TGUID; const Row: TIssuedLabelRow): TIssuedSlipSnapshot;
    function ReadBinding(const Dispatch: TGUID; const BindingHash: string): TPrintBinding;
  end;

  TPrintCenterTestQueueReader = class(TInterfacedObject, IPrintCenterQueueReader)
  public
    Page: TPrintCenterQueuePage;
    Detail: TPrintCenterQueueDetail;
    ListCalls, DetailCalls: Integer;
    FailList, FailDetail: Boolean;
    constructor Create;
    function ListJobs(const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function ReadJobDetail(JobID, AfterAttempt: Int64): TPrintCenterQueueDetail;
  end;

  TPrintCenterTestQueueRepository = class(TInterfacedObject, IPrintCenterQueueRepository)
  public
    Page: TPrintCenterQueuePage;
    Detail: TPrintCenterQueueDetail;
    ListCalls, DetailCalls: Integer;
    LastFilter: TPrintCenterQueueFilter;
    LastJobID, LastAfterAttempt: Int64;
    LastMaxRows: Integer;
    FailList, FailDetail: Boolean;
    OnList, OnDetail: TProc;
    constructor Create;
    function ListJobs(const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
    function ReadJobDetail(JobID, AfterAttempt, MaxRows: Integer):
      TPrintCenterQueueDetail;
  end;

  TPrintCenterTestBindingReader = class(TInterfacedObject, IPrintCenterBindingReader)
  public
    Bindings: TArray<TPrintCenterBindingRecord>;
    ReadResult: TPrintCenterBindingRead;
    ListCalls, ReadCalls: Integer;
    LastIncludeInactive: Boolean;
    LastAfterHash, LastReadHash: string;
    LastMaxRows: Integer;
    FailList, FailRead: Boolean;
    constructor Create;
    function ListBindings(IncludeInactive: Boolean; const AfterHash: string;
      MaxRows: Integer): TPrintCenterBindingPage;
    function ReadBinding(const BindingHash: string): TPrintCenterBindingRead;
  end;

  TPrintCenterTestStatusReader = class(TInterfacedObject, IPrintOperationalStatusReader)
  public
    Snapshot: TPrintOperationalSnapshot;
    ReadCalls: Integer;
    LastBindingHash, LastExpectedEpoch: string;
    FailWithException: Boolean;
    OnRead: TProc;
    constructor Create;
    function ReadStatus(const BindingHash, ExpectedEpoch: string):
      TPrintOperationalSnapshot;
  end;

  TPrintCenterTestRepository = class(TInterfacedObject, IPrintRequestRepository,
    IPrintRequestJournal)
  public
    Supervisor, HasReceipt, HasPending, FailEnqueue, PersistOnError: Boolean;
    EnqueueFailure: TPrintOutcome;
    StatusFailure, ObservationFailure, CancelFailure, ReconcileFailure: TPrintOutcome;
    Enqueues, Observations, Cancels, Reconciles, StatusCalls, Lookups: Integer;
    Receipt: TPrintReceipt;
    Pending: TPendingPrintRequest;
    StatusRows: TArray<TPrintCopyStatus>;
    LastObservationAttempt: Int64;
    LastObservationEvent, LastObservationReason: string;
    LastCancelJob: Int64;
    LastCancelReason: string;
    LastReconcileAttempt: Int64;
    LastReconcileDecision, LastReconcileReason: string;
    LastEvidenceAction, LastEvidence: string;
    DuringEnqueue, OnCancel: TProc;
    function Scope: string;
    function IsSupervisor: Boolean;
    function Lookup(const UUID: TGUID): TPrintReceipt;
    function Enqueue(const Command: TPrintCommand): TPrintReceipt;
    function Status(JobID, AfterAttempt: Int64): TArray<TPrintCopyStatus>;
    procedure Cancel(JobID: Int64; const Reason: string);
    procedure Reconcile(AttemptID: Int64; const Decision, Reason: string);
    procedure RecordObservation(AttemptID: Int64; const EventCode, Reason: string);
    function AcquireOperation: IInterface;
    function TryLoad(out Value: TPendingPrintRequest): Boolean;
    procedure Remember(const Value: TPendingPrintRequest);
    procedure Clear(const UUID: TGUID);
    procedure ClearWithEvidence(const UUID: TGUID; const Fingerprint, Action,
      Evidence: string);
  end;

  TPrintCenterTestWorkflowStore = class(TInterfacedObject, IDispatchWorkflowStore)
  public
    Rows: TArray<TDispatchListRow>;
    SearchCalls: Integer;
    LastCriteria: TDispatchSearchCriteria;
    function Search(const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
    function ApplyTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
    function ResolveTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
  end;

function MakeCenterDispatchUUID: TGUID;
function MakeCenterBinding(const Hash: string = ''): TPrintCenterApprovedBinding;
function MakeQualifiedPolicy: TPrintCenterProductionPolicy;
function MakeCenterAuth(const RoleName: string): TPrintCenterAuthorization;
function MakeCenterRow(DispatchUUID: TGUID; DispatchID, ItemID, ProductID, BoxID,
  LabelID: Int64; LineNumber, BoxNumber, BoxTotal: Integer;
  const State: string = 'ISSUED'; Eligible: Boolean = True): TIssuedLabelRow;
function MakeCenterStatusRow(JobID, LabelID, CopyNumber, AttemptID: Int64;
  const Outcome, Disposition: string; OnHold: Boolean = False; PriorID: Int64 = 0): TPrintCopyStatus;
function MakeQueueJob(JobID: Int64; const DispatchNumber, CustomerName: string): TPrintCenterQueueJob;
function MakeCenterBindingRecord(const Hash: string = ''): TPrintCenterBindingRecord;
function MakeQueueAttempt(JobID, AttemptID, LabelID: Int64;
  const State: string = 'SUBMITTED'): TPrintCenterQueueAttempt;

implementation

uses
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.SlipBitmap,
  RL.SlipPreviewData;

function MakeCenterDispatchUUID: TGUID;
begin
  Result := StringToGUID('{12345678-1234-4234-8234-123456789012}');
end;

function MakeCenterBinding(const Hash: string): TPrintCenterApprovedBinding;
begin
  Result := Default(TPrintCenterApprovedBinding);
  if Hash <> '' then Result.BindingHash := Hash
  else Result.BindingHash := StringOfChar('a', 64);
  Result.QueueName := 'TSC-TTP-384MT';
  Result.HostName := 'RL1';
  Result.Model := 'TSC TTP-384MT';
  Result.Backend := 'WINDOWS';
  Result.Media := 'GAP';
  Result.ThermalMode := 'TRANSFER';
  Result.QualificationStatus := 'Synthetic approved fixture (not hardware evidence).';
  Result.ProfileID := 1;
  Result.ProfileRevision := 1;
  Result.WidthUm := 150000;
  Result.HeightUm := 100000;
  Result.StockQualified := True;
  Result.ProfileApproved := True;
  Result.Active := True;
  Result.Revoked := False;
  Result.QualificationState := 'APPROVED_ACTIVE';
  Result.ApprovalStatus := 'APPROVED';
  Result.ProfileHash := StringOfChar('b', 64);
  Result.ProfileName := 'Synthetic TTP profile';
  Result.ContextID := 1;
  Result.StockIdentity := 1;
  Result.StockRevision := 1;
  Result.Available := True;
end;

function MakeCenterBindingRecord(const Hash: string): TPrintCenterBindingRecord;
begin
  Result := EmptyPrintCenterBindingRecord;
  if Hash <> '' then Result.BindingHash := Hash
  else Result.BindingHash := StringOfChar('a', 64);
  Result.ContextID := 1;
  Result.ProfileID := 1;
  Result.ProfileRevision := 1;
  Result.ProfileHash := StringOfChar('b', 64);
  Result.ProfileName := 'Synthetic TTP profile';
  Result.QueueName := 'TSC-TTP-384MT';
  Result.StockIdentity := 1;
  Result.StockRevision := 1;
  Result.Active := True;
  Result.Revoked := False;
  Result.QualificationState := 'APPROVED_ACTIVE';
  Result.ApprovalStatus := 'APPROVED';
  Result.ApprovedUTC := EncodeDate(2026, 12, 22);
end;

function MakeQueueAttempt(JobID, AttemptID, LabelID: Int64;
  const State: string): TPrintCenterQueueAttempt;
begin
  Result := Default(TPrintCenterQueueAttempt);
  Result.JobID := JobID;
  Result.JobItemID := AttemptID;
  Result.AttemptID := AttemptID;
  Result.LabelID := LabelID;
  Result.AttemptNumber := 1;
  Result.CopyNumber := 1;
  Result.Outcome := State;
  Result.ErrorReasonKnown := True;
  Result.UpdatedUTC := EncodeDate(2026, 12, 22) + 0.5;
  Result.Status := QueueStatusFromCopyStatus(MakeCenterStatusRow(
    JobID, LabelID, 1, AttemptID, State, ''));
end;

function MakeQualifiedPolicy: TPrintCenterProductionPolicy;
begin
  Result := Default(TPrintCenterProductionPolicy);
  Result.SubmissionQualified := True;
  Result.PhysicalBackendAvailable := True;
  Result.RendererQualified := True;
  Result.ApprovedStockQualified := True;
  Result.ProfileApproved := True;
end;

function MakeCenterAuth(const RoleName: string): TPrintCenterAuthorization;
begin
  Result := PrintCenterAuthorizationForRole(RoleName);
end;

function MakeCenterRow(DispatchUUID: TGUID; DispatchID, ItemID, ProductID,
  BoxID, LabelID: Int64; LineNumber, BoxNumber, BoxTotal: Integer;
  const State: string; Eligible: Boolean): TIssuedLabelRow;
begin
  Result := Default(TIssuedLabelRow);
  Result.DispatchUUID := DispatchUUID;
  Result.DispatchID := DispatchID;
  Result.ItemID := ItemID;
  Result.ProductID := ProductID;
  Result.BoxID := BoxID;
  Result.LabelID := LabelID;
  Result.IssueID := 60;
  Result.TemplateVersionID := 1;
  Result.ProfileID := 1;
  Result.Revision := 1;
  Result.ProfileRevision := 1;
  Result.LineNumber := LineNumber;
  Result.BoxNumber := BoxNumber;
  Result.BoxTotal := BoxTotal;
  Result.DispatchNumber := 'D1';
  Result.State := State;
  Result.PrintEligible := Eligible;
end;

function MakeCenterStatusRow(JobID, LabelID, CopyNumber, AttemptID: Int64;
  const Outcome, Disposition: string; OnHold: Boolean; PriorID: Int64):
  TPrintCopyStatus;
begin
  Result := Default(TPrintCopyStatus);
  Result.JobID := JobID;
  Result.LabelID := LabelID;
  Result.CopyNumber := CopyNumber;
  Result.AttemptID := AttemptID;
  Result.PriorID := PriorID;
  Result.Outcome := Outcome;
  Result.Disposition := Disposition;
  Result.OnHold := OnHold;
  Result.UpdatedUTC := EncodeDate(2026, 12, 22) + 0.5;
end;

function MakeQueueJob(JobID: Int64; const DispatchNumber, CustomerName: string):
  TPrintCenterQueueJob;
begin
  Result := Default(TPrintCenterQueueJob);
  Result.Known := True;
  Result.JobID := JobID;
  Result.DispatchNumber := DispatchNumber;
  Result.CustomerName := CustomerName;
  Result.RequestedBy := 'TEST_OPERATOR';
  Result.QueueName := 'TSC-TTP-384MT';
  Result.CurrentStatus := 'Submitted';
  Result.RequestedUTC := EncodeDate(2026, 12, 22) + 0.4;
  Result.LabelCount := 2;
  Result.CopyCount := 2;
  Result.SubmittedCount := 2;
end;

constructor TPrintCenterTestStatusReader.Create;
begin
  inherited Create;
  Snapshot := EmptyOperationalSnapshot;
  Snapshot.Outcome := posoSuccess;
  Snapshot.DatabaseServerObserved := True;
  Snapshot.ObservedUTC := EncodeDate(2026, 12, 22) + EncodeTime(12, 0, 0, 0);
  Snapshot.QueueGateAvailable := True;
  Snapshot.QueueState := pqosOpen;
  Snapshot.QueueHoldCategory := 'NONE';
  Snapshot.RestoreEpochPresent := True;
  Snapshot.RestoreEpochValid := True;
  Snapshot.RestoreEpochMatch := True;
  Snapshot.AgentConfigured := True;
  Snapshot.AgentActive := True;
  Snapshot.AgentPrincipalActive := True;
  Snapshot.AgentRoleValid := True;
  Snapshot.AgentGenerationValid := True;
  Snapshot.AgentAuthorizationValid := True;
  Snapshot.AgentHostDisplay := 'TEST-HOST';
  Snapshot.AgentState := paosHeartbeatCurrent;
  Snapshot.HeartbeatTimeoutSeconds := OperationalStatusHeartbeatTimeoutSeconds;
  Snapshot.BindingState := pbosApproved;
  Snapshot.ProfileApproved := True;
  Snapshot.ProfileApprovalState := ppasApproved;
  Snapshot.StockQualificationState := psosUnavailable;
  Snapshot.BackendState := pbkosUnavailable;
  Snapshot.PrinterState := pposUnknown;
  Snapshot.SafeReasonCode := 'STATUS_OBSERVED';
  Snapshot.SafeDetail := 'Synthetic operational status.';
end;

function TPrintCenterTestStatusReader.ReadStatus(const BindingHash,
  ExpectedEpoch: string): TPrintOperationalSnapshot;
begin
  Inc(ReadCalls);
  LastBindingHash := BindingHash;
  LastExpectedEpoch := ExpectedEpoch;
  if Assigned(OnRead) then OnRead();
  if FailWithException then
    raise Exception.Create('Synthetic status reader failure.');
  Result := Snapshot;
end;

constructor TPrintCenterTestCatalog.Create;
var
  Data: TSlipPreviewData;
  Template: TSlipTemplate;
  Stock: TSlipStock;
  Geometry: TSlipGeometry;
  Pixels: TBytes;
  I: Integer;
begin
  inherited Create;
  Data := SyntheticPreviewData;
  FTemplateJSON := Data.TemplateJSON;
  FStockJSON := StringReplace(Data.StockJSON, '"qualified":false', '"qualified":true', []);
  FStockJSON := StringReplace(FStockJSON, '"queueName":"MOCK"', '"queueName":"TSC-TTP-384MT"', []);
  FStockJSON := StringReplace(FStockJSON, '"host":"TEST-HOST"', '"host":"RL1"', []);
  FStockJSON := StringReplace(FStockJSON, '"model":"Synthetic unmeasured stock"',
    '"model":"TTP-384MT synthetic fixture"', []);
  Template := ReadSlipTemplate(FTemplateJSON);
  Stock := ReadSlipStock(FStockJSON);
  Geometry := MakeSlipGeometry(Template, Stock);
  SetLength(Pixels, Geometry.LogicalWidthDots * Geometry.LogicalHeightDots * 4);
  FillChar(Pixels[0], Length(Pixels), $FF);
  FBytes := EncodeMonochromeProof(Geometry, @Pixels[0], Length(Pixels));
  Binding := Default(TPrintBinding);
  Binding.Approved := True;
  Binding.OnHold := False;
  Binding.BitmapSize := Length(FBytes);
  for I := 0 to 61 do Binding.BitmapHeader := Binding.BitmapHeader + IntToHex(FBytes[I], 2);
  SeedDefault;
end;

procedure TPrintCenterTestCatalog.SeedDefault;
var
  D: TGUID;
begin
  D := MakeCenterDispatchUUID;
  SetLength(Rows, 5);
  Rows[0] := MakeCenterRow(D, 10, 20, 100, 40, 800, 1, 1, 2);
  Rows[1] := MakeCenterRow(D, 10, 20, 100, 41, 801, 1, 2, 2);
  Rows[2] := MakeCenterRow(D, 10, 21, 100, 42, 802, 2, 1, 2);
  Rows[3] := MakeCenterRow(D, 10, 21, 100, 43, 803, 2, 2, 2);
  Rows[4] := MakeCenterRow(D, 10, 22, 200, 44, 804, 3, 1, 1);
  ClearFaults;
end;

procedure TPrintCenterTestCatalog.SeedSingle;
var
  D: TGUID;
begin
  D := MakeCenterDispatchUUID;
  SetLength(Rows, 1);
  Rows[0] := MakeCenterRow(D, 10, 20, 100, 40, 800, 1, 1, 1);
  ClearFaults;
end;

procedure TPrintCenterTestCatalog.SeedManyBoxes(Count: Integer);
var
  D: TGUID;
  I: Integer;
begin
  if (Count < 1) or (Count > 1000) then raise Exception.Create('Invalid test box count.');
  D := MakeCenterDispatchUUID;
  SetLength(Rows, Count);
  for I := 0 to Count - 1 do
    Rows[I] := MakeCenterRow(D, 10, 20, 100, 40 + I, 800 + I, 1, I + 1, Count);
  ClearFaults;
end;

procedure TPrintCenterTestCatalog.SetFault(LabelID: Int64; Fault: Integer);
begin
  SetLength(FFaultLabels, Length(FFaultLabels) + 1);
  SetLength(FFaultCodes, Length(FFaultCodes) + 1);
  FFaultLabels[High(FFaultLabels)] := LabelID;
  FFaultCodes[High(FFaultCodes)] := Fault;
end;

procedure TPrintCenterTestCatalog.SetAllFault(Fault: Integer);
var
  I: Integer;
begin
  ClearFaults;
  for I := 0 to High(Rows) do SetFault(Rows[I].LabelID, Fault);
end;

procedure TPrintCenterTestCatalog.ClearFaults;
begin
  SetLength(FFaultLabels, 0);
  SetLength(FFaultCodes, 0);
end;

function TPrintCenterTestCatalog.FaultFor(LabelID: Int64): Integer;
var
  I: Integer;
begin
  for I := 0 to High(FFaultLabels) do
    if FFaultLabels[I] = LabelID then Exit(FFaultCodes[I]);
  Result := 0;
end;

function TPrintCenterTestCatalog.ReadCatalog(const Dispatch: TGUID):
  TArray<TIssuedLabelRow>;
var
  I: Integer;
  ResultRows: TArray<TIssuedLabelRow>;
begin
  Inc(ReadCatalogCalls);
  if FailReadCatalog then raise EPrintRequest.Create(poDatabaseUnavailable);
  SetLength(ResultRows, 0);
  for I := 0 to High(Rows) do
    if IsEqualGUID(Rows[I].DispatchUUID, Dispatch) then
    begin
      SetLength(ResultRows, Length(ResultRows) + 1);
      ResultRows[High(ResultRows)] := Rows[I];
    end;
  Result := ResultRows;
end;

function TPrintCenterTestCatalog.ReadProof(const Dispatch: TGUID;
  const Row: TIssuedLabelRow): TIssuedSlipSnapshot;
var
  Fault: Integer;
  FieldsJSON: string;
  StockJSON: string;
begin
  Inc(ReadProofCalls);
  if FailReadProof then raise EPrintRequest.Create(poDatabaseUnavailable);
  if not IsEqualGUID(Dispatch, Row.DispatchUUID) then
    raise EIssuedCatalog.Create('Foreign dispatch proof request.');
  Result := Default(TIssuedSlipSnapshot);
  Result.LabelID := Row.LabelID;
  Result.TemplateVersionID := Row.TemplateVersionID;
  Result.ProfileID := Row.ProfileID;
  Result.ProfileRevision := Row.ProfileRevision;
  Result.TemplateJSON := FTemplateJSON;
  StockJSON := FStockJSON;
  Fault := FaultFor(Row.LabelID);
  if Fault = 5 then
    StockJSON := StringReplace(StockJSON, '"qualified":true', '"qualified":false', []);
  if Fault = 6 then
    StockJSON := StringReplace(StockJSON, '"widthUm":150000', '"widthUm":0', []);
  if Fault = 4 then
    StockJSON := StringReplace(StockJSON, '"revision":1', '"revision":2', []);
  Result.StockJSON := StockJSON;
  FieldsJSON := '{"schemaVersion":1,"labelId":' + IntToStr(Row.LabelID) +
    ',"templateVersionId":1,"templateHash":"' + SHA256UTF8(FTemplateJSON) +
    '","companyName":"RADHE LABELS","location":"Sample location",' +
    '"customerName":"Frozen customer","deliveryAddress":"Frozen address\r\nUnit 5",' +
    '"labelName":"Frozen label ' + IntToStr(Row.ProductID) + '",' +
    '"quantity":6000,"packingText":"4 ROLL X 1500","boxNo":' +
    IntToStr(Row.BoxNumber) + ',"boxTotal":' + IntToStr(Row.BoxTotal) +
    ',"poNo":"000001","poDate":"2026-10-27","dispatchDate":"2026-11-05"}';
  if Fault = 7 then FieldsJSON := '{"schemaVersion":1,"labelId":';
  Result.FieldsJSON := FieldsJSON;
  Result.FieldsSHA256 := SHA256UTF8(FieldsJSON);
  Result.ProofBytes := Copy(FBytes);
  Result.ProofSHA256 := SHA256Bytes(FBytes);
  case Fault of
    1:
      begin
        Result.FieldsJSON := '';
        Result.FieldsSHA256 := '';
      end;
    2:
      begin
        Result.ProofBytes[0] := 0;
        Result.ProofSHA256 := SHA256Bytes(Result.ProofBytes);
      end;
    3: Result.ProofSHA256 := StringOfChar('0', 64);
    8: Result.ProofBytes := nil;
    9: Result.FieldsSHA256 := StringOfChar('0', 64);
  end;
end;

function TPrintCenterTestCatalog.ReadBinding(const Dispatch: TGUID;
  const BindingHash: string): TPrintBinding;
begin
  Inc(ReadBindingCalls);
  Result := Binding;
end;

constructor TPrintCenterTestQueueReader.Create;
begin
  inherited Create;
  Page := Default(TPrintCenterQueuePage);
  Page.Outcome := pqoSuccess;
  Detail := Default(TPrintCenterQueueDetail);
  Detail.Outcome := pqoSuccess;
end;

function TPrintCenterTestQueueReader.ListJobs(const Filter: TPrintCenterQueueFilter):
  TPrintCenterQueuePage;
begin
  Inc(ListCalls);
  if FailList then
  begin
    Result := Default(TPrintCenterQueuePage);
    Result.Outcome := pqoDatabaseUnavailable;
    Result.Detail := 'Synthetic queue list unavailable.';
    Exit;
  end;
  Result := Page;
end;

function TPrintCenterTestQueueReader.ReadJobDetail(JobID, AfterAttempt: Int64):
  TPrintCenterQueueDetail;
begin
  Inc(DetailCalls);
  if FailDetail then
  begin
    Result := Default(TPrintCenterQueueDetail);
    Result.Outcome := pqoDatabaseUnavailable;
    Result.Detail := 'Synthetic job detail unavailable.';
    Exit;
  end;
  Result := Detail;
  if Result.Job.JobID = 0 then Result.Job.JobID := JobID;
end;

constructor TPrintCenterTestQueueRepository.Create;
begin
  inherited Create;
  Page := Default(TPrintCenterQueuePage);
  Page.Outcome := pqoSuccess;
  Detail := Default(TPrintCenterQueueDetail);
  Detail.Outcome := pqoSuccess;
end;

function TPrintCenterTestQueueRepository.ListJobs(
  const Filter: TPrintCenterQueueFilter): TPrintCenterQueuePage;
begin
  Inc(ListCalls);
  LastFilter := Filter;
  if Assigned(OnList) then OnList();
  if FailList then
  begin
    Result := Default(TPrintCenterQueuePage);
    Result.Outcome := pqoDatabaseUnavailable;
    Result.Detail := 'Synthetic protected queue list failure.';
    Exit;
  end;
  Result := Page;
end;

function TPrintCenterTestQueueRepository.ReadJobDetail(JobID, AfterAttempt,
  MaxRows: Integer): TPrintCenterQueueDetail;
begin
  Inc(DetailCalls);
  LastJobID := JobID;
  LastAfterAttempt := AfterAttempt;
  LastMaxRows := MaxRows;
  if Assigned(OnDetail) then OnDetail();
  if FailDetail then
  begin
    Result := Default(TPrintCenterQueueDetail);
    Result.Outcome := pqoDatabaseUnavailable;
    Result.Detail := 'Synthetic protected job detail failure.';
    Exit;
  end;
  Result := Detail;
  if Result.Job.JobID = 0 then Result.Job.JobID := JobID;
end;

constructor TPrintCenterTestBindingReader.Create;
begin
  inherited Create;
  ReadResult := Default(TPrintCenterBindingRead);
  ReadResult.Outcome := pboSuccess;
end;

function TPrintCenterTestBindingReader.ListBindings(IncludeInactive: Boolean;
  const AfterHash: string; MaxRows: Integer): TPrintCenterBindingPage;
var
  I: Integer;
begin
  Inc(ListCalls);
  LastIncludeInactive := IncludeInactive;
  LastAfterHash := AfterHash;
  LastMaxRows := MaxRows;
  Result := Default(TPrintCenterBindingPage);
  if FailList then
  begin
    Result.Outcome := pboDatabaseUnavailable;
    Result.Detail := 'Synthetic binding discovery failure.';
    Exit;
  end;
  Result.Outcome := pboSuccess;
  for I := 0 to High(Bindings) do
  begin
    if (not IncludeInactive) and (not Bindings[I].Active) then Continue;
    if (AfterHash <> '') and (Bindings[I].BindingHash <= AfterHash) then Continue;
    SetLength(Result.Items, Length(Result.Items) + 1);
    Result.Items[High(Result.Items)] := Bindings[I];
    if Length(Result.Items) >= MaxRows then
    begin
      Result.HasMore := True;
      Break;
    end;
  end;
  if Length(Result.Items) > 0 then
    Result.NextHash := Result.Items[High(Result.Items)].BindingHash;
end;

function TPrintCenterTestBindingReader.ReadBinding(
  const BindingHash: string): TPrintCenterBindingRead;
var
  I: Integer;
  Hash: string;
begin
  Inc(ReadCalls);
  Hash := LowerCase(Trim(BindingHash));
  LastReadHash := Hash;
  Result := Default(TPrintCenterBindingRead);
  if FailRead then
  begin
    Result.Outcome := pboDatabaseUnavailable;
    Result.Detail := 'Synthetic binding read failure.';
    Exit;
  end;
  if (ReadResult.Outcome = pboSuccess) and ReadResult.Found and
     (LowerCase(Trim(ReadResult.Binding.BindingHash)) = Hash) then
  begin
    Result := ReadResult;
    Exit;
  end;
  if (Length(Hash) = 64) and (ReadResult.Found or (Length(Bindings) > 0)) then
  begin
    for I := 0 to High(Bindings) do
      if LowerCase(Bindings[I].BindingHash) = Hash then
      begin
        Result.Outcome := pboSuccess;
        Result.Found := True;
        Result.Binding := Bindings[I];
        Result.Detail := 'Synthetic protected binding read.';
        Exit;
      end;
  end;
  Result.Outcome := pboSuccess;
  Result.Found := False;
  Result.Detail := 'Synthetic binding not found.';
end;

function TPrintCenterTestRepository.Scope: string;
begin
  Result := 'DISPOSABLE-ID|TEST_OPERATOR';
end;

function TPrintCenterTestRepository.IsSupervisor: Boolean;
begin
  Result := Supervisor;
end;

function TPrintCenterTestRepository.Lookup(const UUID: TGUID): TPrintReceipt;
begin
  Inc(Lookups);
  Result := Default(TPrintReceipt);
  if HasReceipt then Result := Receipt;
end;

function TPrintCenterTestRepository.Enqueue(const Command: TPrintCommand): TPrintReceipt;
begin
  Inc(Enqueues);
  if Assigned(DuringEnqueue) then DuringEnqueue();
  if FailEnqueue then
  begin
    if PersistOnError then
    begin
      Receipt := Default(TPrintReceipt);
      Receipt.JobID := 700 + Enqueues;
      Receipt.Fingerprint := Command.Fingerprint;
      Receipt.Epoch := Command.Epoch;
      Receipt.State := 'PREPARED';
      Receipt.IsRequester := True;
      HasReceipt := True;
    end;
    raise EPrintRequest.Create(EnqueueFailure);
  end;
  Receipt := Default(TPrintReceipt);
  Receipt.JobID := 700 + Enqueues;
  Receipt.Fingerprint := Command.Fingerprint;
  Receipt.Epoch := Command.Epoch;
  Receipt.State := 'PREPARED';
  Receipt.IsRequester := True;
  HasReceipt := True;
  Result := Receipt;
end;

function TPrintCenterTestRepository.Status(JobID, AfterAttempt: Int64):
  TArray<TPrintCopyStatus>;
begin
  Inc(StatusCalls);
  if StatusFailure <> poSuccess then raise EPrintRequest.Create(StatusFailure);
  Result := Copy(StatusRows);
end;

procedure TPrintCenterTestRepository.Cancel(JobID: Int64; const Reason: string);
begin
  if CancelFailure <> poSuccess then raise EPrintRequest.Create(CancelFailure);
  PrintRequire(Supervisor, poPermissionDenied);
  if Assigned(OnCancel) then OnCancel();
  Inc(Cancels);
  LastCancelJob := JobID;
  LastCancelReason := Reason;
end;

procedure TPrintCenterTestRepository.Reconcile(AttemptID: Int64;
  const Decision, Reason: string);
begin
  if ReconcileFailure <> poSuccess then raise EPrintRequest.Create(ReconcileFailure);
  PrintRequire(Supervisor, poPermissionDenied);
  Inc(Reconciles);
  LastReconcileAttempt := AttemptID;
  LastReconcileDecision := Decision;
  LastReconcileReason := Reason;
end;

procedure TPrintCenterTestRepository.RecordObservation(AttemptID: Int64;
  const EventCode, Reason: string);
begin
  if ObservationFailure <> poSuccess then raise EPrintRequest.Create(ObservationFailure);
  Inc(Observations);
  LastObservationAttempt := AttemptID;
  LastObservationEvent := EventCode;
  LastObservationReason := Reason;
end;

function TPrintCenterTestRepository.AcquireOperation: IInterface;
begin
  Result := TInterfacedObject.Create;
end;

function TPrintCenterTestRepository.TryLoad(out Value: TPendingPrintRequest): Boolean;
begin
  Result := HasPending;
  Value := Pending;
  if Result then Value.Command := ClonePrintCommand(Pending.Command);
end;

procedure TPrintCenterTestRepository.Remember(const Value: TPendingPrintRequest);
begin
  Pending := Value;
  Pending.Command := ClonePrintCommand(Value.Command);
  HasPending := True;
end;

procedure TPrintCenterTestRepository.Clear(const UUID: TGUID);
begin
  if not HasPending or not IsEqualGUID(UUID, Pending.Command.UUID) then
    raise EPrintRequest.Create(poRecoveryRequired);
  HasPending := False;
end;

procedure TPrintCenterTestRepository.ClearWithEvidence(const UUID: TGUID;
  const Fingerprint, Action, Evidence: string);
begin
  if not HasPending or not IsEqualGUID(UUID, Pending.Command.UUID) or
     (Fingerprint <> Pending.Command.Fingerprint) then
    raise EPrintRequest.Create(poFingerprintConflict);
  LastEvidenceAction := Action;
  LastEvidence := Evidence;
  HasPending := False;
end;

function TPrintCenterTestWorkflowStore.Search(
  const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
begin
  Inc(SearchCalls);
  LastCriteria := Criteria;
  Result := Copy(Rows);
end;

function TPrintCenterTestWorkflowStore.ApplyTransition(
  const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Result := Default(TDispatchTransitionResult);
end;

function TPrintCenterTestWorkflowStore.ResolveTransition(
  const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Result := Default(TDispatchTransitionResult);
end;

end.

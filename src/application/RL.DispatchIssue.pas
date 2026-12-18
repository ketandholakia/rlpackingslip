unit RL.DispatchIssue;

interface

uses
  System.SysUtils,
  RL.DispatchDrafts;

type
  TDispatchIssueRequest = record
    DraftID: TGUID;
    DraftRevision: Integer;
    OperationID: TGUID;
    ApprovedContextID: Int64;
  end;

  TDispatchIssueReceipt = record
    IssueID: Int64;
    LabelCount: Int64;
  end;

  TDispatchIssueCandidate = record
    BoxID: Int64;
    SnapshotFieldsJSON: string; // The final database label ID is assigned at issue.
    FieldsHash: string;
    TemplateVersionID: Int64;
    ProfileID: Int64;
    ProfileRevision: Integer;
    TemplateConfigJSON: string;
    ProfileConfigJSON: string;
    LogoBytes: TBytes;
    LogoHash: string;
    MaxProofBytes: Int64;
  end;

  // P04 supplies the qualified canonical layout implementation. No printer or
  // spooler belongs to this interface. Any field-fit/stock failure must raise.
  IDispatchIssueLayoutValidator = interface
    function ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
  end;

  IDispatchIssueStore = interface
    // Resolve an exact token and original revision/context; mismatches conflict.
    function TryResolveIssue(const Request: TDispatchIssueRequest; out Receipt: TDispatchIssueReceipt): Boolean;
    // Lock and revalidate the persisted draft, validate every candidate through
    // the supplied layout implementation, and commit all labels and state once.
    function CommitIssue(const Request: TDispatchIssueRequest;
      const Validator: IDispatchIssueLayoutValidator): TDispatchIssueReceipt;
  end;

  TDispatchIssueService = class
  private
    FDrafts: TDispatchDraftService;
    FStore: IDispatchIssueStore;
    FValidator: IDispatchIssueLayoutValidator;
    procedure ValidateRequest(const Request: TDispatchIssueRequest);
    procedure RequireReceipt(const Receipt: TDispatchIssueReceipt);
  public
    constructor Create(Drafts: TDispatchDraftService; const Store: IDispatchIssueStore;
      const Validator: IDispatchIssueLayoutValidator);
    function Prepare(const SavedDraft: TDispatchDraft; ApprovedContextID: Int64): TDispatchIssueRequest;
    function Issue(const Request: TDispatchIssueRequest): TDispatchIssueReceipt;
    function TryResolve(const Request: TDispatchIssueRequest; out Receipt: TDispatchIssueReceipt): Boolean;
  end;

implementation

constructor TDispatchIssueService.Create(Drafts: TDispatchDraftService; const Store: IDispatchIssueStore;
  const Validator: IDispatchIssueLayoutValidator);
begin
  inherited Create;
  if (Drafts = nil) or (Store = nil) or (Validator = nil) then
    raise EDispatchDraftError.Create('Issue requires a draft service, transactional store and layout validator.');
  FDrafts := Drafts;
  FStore := Store;
  FValidator := Validator;
end;

procedure TDispatchIssueService.ValidateRequest(const Request: TDispatchIssueRequest);
begin
  if IsEqualGUID(Request.DraftID, TGUID.Empty) or IsEqualGUID(Request.OperationID, TGUID.Empty) or
     (Request.DraftRevision <= 0) or (Request.DraftRevision = High(Integer)) or (Request.ApprovedContextID <= 0) then
    raise EDispatchDraftInvalid.Create('Issue requires the saved revision, operation token and approved context.');
end;

procedure TDispatchIssueService.RequireReceipt(const Receipt: TDispatchIssueReceipt);
begin
  if (Receipt.IssueID <= 0) or (Receipt.LabelCount <= 0) then
    raise EDispatchDraftCommitUnknown.Create('The issue receipt is incomplete. Reconcile the original operation token.');
end;

function TDispatchIssueService.Prepare(const SavedDraft: TDispatchDraft;
  ApprovedContextID: Int64): TDispatchIssueRequest;
begin
  FDrafts.ValidatePackedDraft(SavedDraft);
  Result := Default(TDispatchIssueRequest);
  Result.DraftID := SavedDraft.DraftID;
  Result.DraftRevision := SavedDraft.Revision;
  Result.ApprovedContextID := ApprovedContextID;
  if CreateGUID(Result.OperationID) <> 0 then
    raise EDispatchDraftError.Create('Could not allocate the issue operation identity.');
  ValidateRequest(Result);
end;

function TDispatchIssueService.Issue(const Request: TDispatchIssueRequest): TDispatchIssueReceipt;
begin
  ValidateRequest(Request);
  if not FStore.TryResolveIssue(Request, Result) then
    Result := FStore.CommitIssue(Request, FValidator);
  RequireReceipt(Result);
end;

function TDispatchIssueService.TryResolve(const Request: TDispatchIssueRequest;
  out Receipt: TDispatchIssueReceipt): Boolean;
begin
  ValidateRequest(Request);
  Result := FStore.TryResolveIssue(Request, Receipt);
  if Result then RequireReceipt(Receipt);
end;

end.

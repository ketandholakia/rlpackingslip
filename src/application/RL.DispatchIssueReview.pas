unit RL.DispatchIssueReview;

interface

uses
  System.SysUtils,
  RL.DispatchDrafts, RL.DispatchIssue, RL.SlipRender;

type
  // An approved label setup: published template and logo with approved stock.
  TDispatchIssueContext = record
    ContextID, TemplateVersionID, ProfileID: Int64;
    TemplateVersion, ProfileRevision: Integer;
    TemplateName, ProfileName, CompanyName, LocationText: string;
    function Description: string;
  end;

  IDispatchIssueReviewSource = interface
    function ListContexts: TArray<TDispatchIssueContext>;
    // Reads what an issue would freeze now. Nothing is stored or kept locked.
    function ReadCandidates(const Request: TDispatchIssueRequest): TArray<TDispatchIssueCandidate>;
  end;

  TReviewedIssueLabel = record
    Candidate: TDispatchIssueCandidate;
    ProofSHA256: string;
  end;

  TDispatchIssueReview = record
    Request: TDispatchIssueRequest;
    DispatchNumber: string;
    Labels: TArray<TReviewedIssueLabel>;
  end;

  // Prepares the exact labels for a supervisor to review, then issues only
  // those labels. A label that differs at commit rejects the whole issue.
  TDispatchIssueReviewService = class
  private
    FDrafts: TDispatchDraftService;
    FStore: IDispatchIssueStore;
    FSource: IDispatchIssueReviewSource;
    FProofFactory: ISlipProofDeviceFactory;
    function IssueService(const Labels: TArray<TReviewedIssueLabel>): TDispatchIssueService;
  public
    constructor Create(Drafts: TDispatchDraftService; const Store: IDispatchIssueStore;
      const Source: IDispatchIssueReviewSource; const ProofFactory: ISlipProofDeviceFactory);
    function Contexts: TArray<TDispatchIssueContext>;
    function Prepare(const SavedDraft: TDispatchDraft; ContextID: Int64): TDispatchIssueReview;
    function Issue(const Review: TDispatchIssueReview): TDispatchIssueReceipt;
    // After an unconfirmed commit: True when the original request was recorded,
    // False only when it can no longer be recorded.
    function TryResolve(const Request: TDispatchIssueRequest; out Receipt: TDispatchIssueReceipt): Boolean;
    property ProofFactory: ISlipProofDeviceFactory read FProofFactory;
  end;

implementation

uses
  System.Generics.Collections,
  RL.FixedSlipModel, RL.FixedSlipLayout;

type
  // Used only to draw labels for review; its result never reaches the database.
  TReviewStageApproval = class(TInterfacedObject, ISlipIssueApproval)
  public
    function IsApproved(const Candidate: TDispatchIssueCandidate; const Scene: TSlipScene): Boolean;
  end;

  TReviewedLabels = class(TInterfacedObject, ISlipIssueApproval)
  private
    FLabels: TArray<TReviewedIssueLabel>;
    FIndex: TDictionary<Int64, Integer>;
  public
    constructor Create(const Labels: TArray<TReviewedIssueLabel>);
    destructor Destroy; override;
    function IsApproved(const Candidate: TDispatchIssueCandidate; const Scene: TSlipScene): Boolean;
  end;

  TReviewedIssueValidator = class(TInterfacedObject, IDispatchIssueLayoutValidator)
  private
    FLabels: TReviewedLabels;
    FApproval: ISlipIssueApproval;
    FLayout: IDispatchIssueLayoutValidator;
  public
    constructor Create(const Labels: TArray<TReviewedIssueLabel>; const Factory: ISlipProofDeviceFactory);
    function ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
  end;

function TDispatchIssueContext.Description: string;
begin
  Result := Format('%s v%d  |  %s rev %d  |  %s, %s',
    [TemplateName, TemplateVersion, ProfileName, ProfileRevision, CompanyName, LocationText]);
end;

function TReviewStageApproval.IsApproved(const Candidate: TDispatchIssueCandidate; const Scene: TSlipScene): Boolean;
begin
  Result := True;
end;

constructor TReviewedLabels.Create(const Labels: TArray<TReviewedIssueLabel>);
var
  Index: Integer;
begin
  inherited Create;
  FLabels := Copy(Labels);
  FIndex := TDictionary<Int64, Integer>.Create;
  for Index := 0 to High(FLabels) do
    FIndex.Add(FLabels[Index].Candidate.BoxID, Index);
end;

destructor TReviewedLabels.Destroy;
begin
  FIndex.Free;
  inherited;
end;

function TReviewedLabels.IsApproved(const Candidate: TDispatchIssueCandidate; const Scene: TSlipScene): Boolean;
var
  Index: Integer;
begin
  // The fields hash also covers the context, stock revision and approval.
  Result := FIndex.TryGetValue(Candidate.BoxID, Index) and
    (FLabels[Index].Candidate.FieldsHash = Candidate.FieldsHash) and
    (FLabels[Index].Candidate.LogoHash = Candidate.LogoHash);
end;

constructor TReviewedIssueValidator.Create(const Labels: TArray<TReviewedIssueLabel>;
  const Factory: ISlipProofDeviceFactory);
begin
  inherited Create;
  FLabels := TReviewedLabels.Create(Labels);
  FApproval := FLabels;
  FLayout := TCanonicalIssueLayoutValidator.Create(Factory, FApproval);
end;

function TReviewedIssueValidator.ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
const
  Changed = 'The labels changed after they were reviewed. Nothing was issued. Reload the draft and review them again.';
begin
  if not FApproval.IsApproved(Candidate, Default(TSlipScene)) then
    raise EDispatchDraftConflict.Create(Changed);
  Result := FLayout.ValidateAndRenderProof(Candidate);
  if SHA256Bytes(Result) <> FLabels.FLabels[FLabels.FIndex[Candidate.BoxID]].ProofSHA256 then
    raise EDispatchDraftConflict.Create(Changed);
end;

constructor TDispatchIssueReviewService.Create(Drafts: TDispatchDraftService; const Store: IDispatchIssueStore;
  const Source: IDispatchIssueReviewSource; const ProofFactory: ISlipProofDeviceFactory);
begin
  inherited Create;
  if (Drafts = nil) or (Store = nil) or (Source = nil) or (ProofFactory = nil) then
    raise EDispatchDraftError.Create('Issue review requires draft, issue, review and proof services.');
  FDrafts := Drafts;
  FStore := Store;
  FSource := Source;
  FProofFactory := ProofFactory;
end;

function TDispatchIssueReviewService.IssueService(const Labels: TArray<TReviewedIssueLabel>): TDispatchIssueService;
begin
  Result := TDispatchIssueService.Create(FDrafts, FStore, TReviewedIssueValidator.Create(Labels, FProofFactory));
end;

function TDispatchIssueReviewService.Contexts: TArray<TDispatchIssueContext>;
begin
  Result := FSource.ListContexts;
end;

function TDispatchIssueReviewService.Prepare(const SavedDraft: TDispatchDraft;
  ContextID: Int64): TDispatchIssueReview;
var
  Service: TDispatchIssueService;
  Layout: IDispatchIssueLayoutValidator;
  Candidates: TArray<TDispatchIssueCandidate>;
  Line: TDispatchDraftLine;
  Expected, Index: Integer;
begin
  if (Trim(SavedDraft.PONumber) = '') or not SavedDraft.HasPODate then
    raise EDispatchDraftInvalid.Create('Enter the PO number and PO date and save the draft before issuing.');
  Result := Default(TDispatchIssueReview);
  Service := IssueService(nil);
  try
    Result.Request := Service.Prepare(SavedDraft, ContextID);
  finally
    Service.Free;
  end;
  Result.DispatchNumber := SavedDraft.DispatchNumber;
  try
    Candidates := FSource.ReadCandidates(Result.Request);
  except
    on E: EDispatchDraftConflict do
      raise EDispatchDraftConflict.Create('The draft, its customer, address or a product was changed, ' +
        'deactivated or is being edited. Reload the draft and check it.');
  end;
  Expected := 0;
  for Line in SavedDraft.Lines do Inc(Expected, Length(Line.Boxes));
  if Length(Candidates) <> Expected then
    raise EDispatchDraftConflict.Create('The stored boxes do not match this draft. Reload the draft and check it.');
  // Lay out every label now, so that one that does not fit is found before approval.
  Layout := TCanonicalIssueLayoutValidator.Create(FProofFactory, TReviewStageApproval.Create);
  SetLength(Result.Labels, Length(Candidates));
  for Index := 0 to High(Candidates) do
  begin
    Result.Labels[Index].Candidate := Candidates[Index];
    try
      Result.Labels[Index].ProofSHA256 := SHA256Bytes(Layout.ValidateAndRenderProof(Candidates[Index]));
    except
      on E: EDispatchDraftInvalid do
        raise EDispatchDraftInvalid.CreateFmt('Label %d of %d cannot be issued: %s',
          [Index + 1, Length(Candidates), E.Message]);
    end;
  end;
end;

function TDispatchIssueReviewService.Issue(const Review: TDispatchIssueReview): TDispatchIssueReceipt;
var
  Service: TDispatchIssueService;
begin
  if Length(Review.Labels) = 0 then
    raise EDispatchDraftInvalid.Create('Review the final labels before issuing.');
  Service := IssueService(Review.Labels);
  try
    Result := Service.Issue(Review.Request);
  finally
    Service.Free;
  end;
end;

function TDispatchIssueReviewService.TryResolve(const Request: TDispatchIssueRequest;
  out Receipt: TDispatchIssueReceipt): Boolean;
var
  Service: TDispatchIssueService;
begin
  Service := IssueService(nil);
  try
    try
      Result := Service.TryResolve(Request, Receipt);
      // The original commit may still be running. It holds the draft row, so
      // reading the same revision here proves that it is over.
      if not Result then FSource.ReadCandidates(Request);
    except
      on E: EDispatchDraftConflict do
        raise EDispatchDraftError.Create('The dispatch is busy or was changed since. Try Resolve action again ' +
          'in a moment, or look up its state in the dispatch list.');
    end;
  finally
    Service.Free;
  end;
end;

end.

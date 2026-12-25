unit RL.DispatchWorkflow;

interface

uses
  System.SysUtils,
  RL.DispatchDrafts;

const
  DispatchPageSize = 100;

type
  EIssuedSlipMissingProof = class(EDispatchDraftError);

  TIssuedSlipItem = record
    ItemID: Int64;
    LineNumber, BoxCount: Integer;
  end;

  TIssuedSlipSnapshot = record
    LabelID, TemplateVersionID: Int64;
    ProfileID: Int64;
    ProfileRevision: Integer;
    FieldsJSON, FieldsSHA256, TemplateJSON, StockJSON, ProofSHA256: string;
    ProofBytes: TBytes;
  end;

  IIssuedSlipReader = interface
    function ListItems(const DispatchID: TGUID): TArray<TIssuedSlipItem>;
    function ReadBox(const DispatchID: TGUID; ItemID: Int64; BoxNumber: Integer): TIssuedSlipSnapshot;
  end;

  TDispatchState = (dsAny, dsDraft, dsIssued, dsClosed, dsCancelled);
  TDispatchTransitionAction = (dtCancel, dtClose);

  TDispatchSearchCriteria = record
    HasFromDate, HasToDate: Boolean;
    FromDate, ToDate: TDateTime;
    Customer, PONumber, Product, DispatchNumber: string;
    State: TDispatchState;
    BeforeID: Int64;
    ExactUUID: TGUID;
  end;

  TDispatchListRow = record
    ID: Int64;
    DraftID: TGUID;
    DispatchNumber: string;
    Revision: Integer;
    State: TDispatchState;
    DispatchDate: TDateTime;
    CustomerName, PONumber: string;
    HasPODate: Boolean;
    PODate: TDateTime;
    HasIssue: Boolean;
    CancellationReason: string;
  end;

  TDispatchTransitionRequest = record
    DraftID, OperationID: TGUID;
    ExpectedRevision: Integer;
    ExpectedState: TDispatchState;
    Action: TDispatchTransitionAction;
    Reason: string;
  end;

  TDispatchTransitionResult = record
    Committed: Boolean;
    Revision: Integer;
    State: TDispatchState;
  end;

  IDispatchWorkflowStore = interface
    function Search(const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
    function ApplyTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
    // Resolve under a lock on the exact dispatch. Even when the token is absent,
    // return the current authoritative revision and state.
    function ResolveTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
  end;

  IDispatchTransitionJournal = interface
    // Hold across submission or resolution so another desktop instance cannot
    // clear a token before the initiating instance has reached the database.
    function AcquireOperation: IInterface;
    function TryLoad(out Request: TDispatchTransitionRequest): Boolean;
    procedure Remember(const Request: TDispatchTransitionRequest);
    procedure Clear(const Request: TDispatchTransitionRequest);
  end;

  TDispatchWorkflowService = class
  private
    FStore: IDispatchWorkflowStore;
    FJournal: IDispatchTransitionJournal;
    procedure ValidateRequest(const Request: TDispatchTransitionRequest);
    procedure ValidateResult(const Request: TDispatchTransitionRequest; const Value: TDispatchTransitionResult);
  public
    constructor Create(const Store: IDispatchWorkflowStore; const Journal: IDispatchTransitionJournal = nil);
    function TryPending(out Request: TDispatchTransitionRequest): Boolean;
    function Search(Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
    function Prepare(const Row: TDispatchListRow; Action: TDispatchTransitionAction;
      const Reason: string): TDispatchTransitionRequest;
    function Apply(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
    function Resolve(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
  end;

function DispatchStateCode(State: TDispatchState): string;
function ParseDispatchState(const Value: string): TDispatchState;
function DispatchActionCode(Action: TDispatchTransitionAction): string;
function CanTransition(const Row: TDispatchListRow; Action: TDispatchTransitionAction): Boolean;
function TryParseDispatchDate(const Text: string; Required: Boolean; out Present: Boolean;
  out Value: TDateTime): Boolean;
// For typed input: also takes day/month/year, the order printed on the slip.
function TryReadDispatchDate(const Text: string; out Present: Boolean; out Value: TDateTime): Boolean;

implementation

uses
  System.Math, RL.Masters;

function DispatchStateCode(State: TDispatchState): string;
begin
  case State of
    dsAny: Result := '';
    dsDraft: Result := 'DRAFT';
    dsIssued: Result := 'ISSUED';
    dsClosed: Result := 'CLOSED';
    dsCancelled: Result := 'CANCELLED';
  else
    raise EDispatchDraftInvalid.Create('Invalid dispatch state.');
  end;
end;

function ParseDispatchState(const Value: string): TDispatchState;
var
  State: TDispatchState;
begin
  for State := dsDraft to dsCancelled do
    if Value = DispatchStateCode(State) then Exit(State);
  raise EDispatchDraftError.Create('The database returned an unknown dispatch state.');
end;

function DispatchActionCode(Action: TDispatchTransitionAction): string;
begin
  case Action of
    dtCancel: Result := 'CANCEL';
    dtClose: Result := 'CLOSE';
  else
    raise EDispatchDraftInvalid.Create('Invalid dispatch action.');
  end;
end;

function CanTransition(const Row: TDispatchListRow; Action: TDispatchTransitionAction): Boolean;
begin
  case Action of
    dtCancel: Result := ((Row.State = dsDraft) and not Row.HasIssue) or
      ((Row.State = dsIssued) and Row.HasIssue);
    dtClose: Result := (Row.State = dsIssued) and Row.HasIssue;
  else
    Result := False;
  end;
end;

function TryParseDispatchDate(const Text: string; Required: Boolean; out Present: Boolean;
  out Value: TDateTime): Boolean;
var
  Year, Month, Day, Index: Integer;
begin
  Present := Trim(Text) <> '';
  Value := 0;
  if not Present then Exit(not Required);
  if Length(Text) <> 10 then Exit(False);
  if (Text[5] <> '-') or (Text[8] <> '-') then Exit(False);
  for Index := 1 to Length(Text) do
    if (Index <> 5) and (Index <> 8) and not CharInSet(Text[Index], ['0'..'9']) then Exit(False);
  Result := TryStrToInt(Copy(Text, 1, 4), Year) and TryStrToInt(Copy(Text, 6, 2), Month) and
    TryStrToInt(Copy(Text, 9, 2), Day) and (Year >= 1) and (Year <= 9999) and
    (Month >= 1) and (Month <= 12) and (Day >= 1) and (Day <= 31) and
    TryEncodeDate(Word(Year), Word(Month), Word(Day), Value);
end;

function TryReadDispatchDate(const Text: string; out Present: Boolean; out Value: TDateTime): Boolean;
var
  Input: string;
  Parts: TArray<string>;
begin
  Input := Trim(Text);
  Parts := Input.Split(['/', '-', '.']);
  if (Length(Parts) = 3) and (Length(Parts[0]) in [1, 2]) and (Length(Parts[1]) in [1, 2]) and
     (Length(Parts[2]) = 4) then
    Input := Parts[2] + '-' + Parts[1].PadLeft(2, '0') + '-' + Parts[0].PadLeft(2, '0');
  Result := TryParseDispatchDate(Input, False, Present, Value);
end;

procedure ValidateWorkflowText(const Value, FieldName: string; Limit: Integer; Required: Boolean);
begin
  try
    RL.Masters.ValidateText(Value, FieldName, Limit, Required);
  except
    on E: EMastersInvalidInput do raise EDispatchDraftInvalid.Create(E.Message);
  end;
end;

procedure RequireCalendarDate(Value: TDateTime);
begin
  if IsNan(Value) or IsInfinite(Value) or (Value < EncodeDate(1,1,1)) or
     (Value > EncodeDate(9999,12,31)) or (Frac(Value) <> 0) then
    raise EDispatchDraftInvalid.Create('Enter a calendar date.');
end;

constructor TDispatchWorkflowService.Create(const Store: IDispatchWorkflowStore;
  const Journal: IDispatchTransitionJournal);
begin
  inherited Create;
  if Store = nil then raise EDispatchDraftError.Create('Dispatch workflow storage is required.');
  FStore := Store;
  FJournal := Journal;
end;

function TDispatchWorkflowService.TryPending(out Request: TDispatchTransitionRequest): Boolean;
begin
  Request := Default(TDispatchTransitionRequest);
  Result := (FJournal <> nil) and FJournal.TryLoad(Request);
  if Result then ValidateRequest(Request);
end;

function TDispatchWorkflowService.Search(Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
var
  Index: Integer;
  PreviousID: Int64;
begin
  if Criteria.BeforeID < 0 then raise EDispatchDraftInvalid.Create('Invalid dispatch list cursor.');
  if Criteria.HasFromDate then RequireCalendarDate(Criteria.FromDate);
  if Criteria.HasToDate then RequireCalendarDate(Criteria.ToDate);
  if Criteria.HasFromDate and Criteria.HasToDate and (Criteria.FromDate > Criteria.ToDate) then
    raise EDispatchDraftInvalid.Create('The start date must precede or equal the end date.');
  DispatchStateCode(Criteria.State);
  Criteria.Customer := Trim(Criteria.Customer);
  Criteria.PONumber := Trim(Criteria.PONumber);
  Criteria.Product := Trim(Criteria.Product);
  Criteria.DispatchNumber := Trim(Criteria.DispatchNumber);
  ValidateWorkflowText(Criteria.Customer, 'Customer filter', 250, False);
  ValidateWorkflowText(Criteria.PONumber, 'PO filter', 100, False);
  ValidateWorkflowText(Criteria.Product, 'Product filter', 250, False);
  ValidateWorkflowText(Criteria.DispatchNumber, 'Dispatch number filter', 60, False);
  Result := FStore.Search(Criteria);
  if Length(Result) > DispatchPageSize then raise EDispatchDraftError.Create('The dispatch page exceeds its limit.');
  PreviousID := Criteria.BeforeID;
  for Index := 0 to High(Result) do
  begin
    if (Result[Index].ID <= 0) or (Result[Index].Revision <= 0) or (Result[Index].State = dsAny) or
       IsEqualGUID(Result[Index].DraftID, TGUID.Empty) or
       ((PreviousID > 0) and (Result[Index].ID >= PreviousID)) or
       ((Criteria.State <> dsAny) and (Result[Index].State <> Criteria.State)) or
       (not IsEqualGUID(Criteria.ExactUUID, TGUID.Empty) and not IsEqualGUID(Result[Index].DraftID, Criteria.ExactUUID)) then
      raise EDispatchDraftError.Create('The database returned an inconsistent dispatch page.');
    PreviousID := Result[Index].ID;
  end;
end;

procedure TDispatchWorkflowService.ValidateRequest(const Request: TDispatchTransitionRequest);
begin
  if IsEqualGUID(Request.DraftID, TGUID.Empty) or IsEqualGUID(Request.OperationID, TGUID.Empty) or
     (Request.ExpectedRevision <= 0) or (Request.ExpectedRevision = High(Integer)) then
    raise EDispatchDraftInvalid.Create('A saved dispatch, revision and operation identity are required.');
  case Request.Action of
    dtCancel:
      begin
        if not (Request.ExpectedState in [dsDraft, dsIssued]) then
          raise EDispatchDraftInvalid.Create('Only a draft or issued dispatch can be cancelled.');
        ValidateWorkflowText(Request.Reason, 'Cancellation reason', 500, True);
      end;
    dtClose:
      if (Request.ExpectedState <> dsIssued) or (Request.Reason <> '') then
        raise EDispatchDraftInvalid.Create('Only an issued dispatch can be closed.');
  else
    raise EDispatchDraftInvalid.Create('Invalid dispatch action.');
  end;
end;

procedure TDispatchWorkflowService.ValidateResult(const Request: TDispatchTransitionRequest;
  const Value: TDispatchTransitionResult);
var
  Expected: TDispatchState;
begin
  if (Value.Revision <= 0) or (Value.State = dsAny) then
    raise EDispatchDraftCommitUnknown.Create('The lifecycle result is incomplete. Reconcile the original operation.');
  if Value.Committed then
  begin
    if Request.Action = dtCancel then Expected := dsCancelled else Expected := dsClosed;
    if (Value.State <> Expected) or (Value.Revision <> Request.ExpectedRevision + 1) then
      raise EDispatchDraftCommitUnknown.Create('The lifecycle result is inconsistent. Reconcile the original operation.');
  end;
end;

function TDispatchWorkflowService.Prepare(const Row: TDispatchListRow; Action: TDispatchTransitionAction;
  const Reason: string): TDispatchTransitionRequest;
begin
  if not CanTransition(Row, Action) then raise EDispatchDraftInvalid.Create('This state cannot perform the requested action.');
  Result := Default(TDispatchTransitionRequest);
  Result.DraftID := Row.DraftID;
  Result.ExpectedRevision := Row.Revision;
  Result.ExpectedState := Row.State;
  Result.Action := Action;
  Result.Reason := Trim(Reason);
  if CreateGUID(Result.OperationID) <> 0 then raise EDispatchDraftError.Create('Could not allocate lifecycle identity.');
  ValidateRequest(Result);
end;

function TDispatchWorkflowService.Apply(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
var
  Lease: IInterface;
begin
  ValidateRequest(Request);
  if FJournal <> nil then
  begin
    Lease := FJournal.AcquireOperation;
    FJournal.Remember(Request);
  end;
  try
    try
      Result := FStore.ApplyTransition(Request);
      ValidateResult(Request, Result);
      if not Result.Committed then
        raise EDispatchDraftCommitUnknown.Create('The lifecycle action was not acknowledged. Reconcile the original operation.');
    except
      on E: EDispatchDraftCommitUnknown do raise;
      else
      begin
        if FJournal <> nil then
          try
            FJournal.Clear(Request);
          except
            raise EDispatchDraftCommitUnknown.Create('The lifecycle recovery record remains. Reconcile the original operation.');
          end;
        raise;
      end;
    end;
    if FJournal <> nil then
      try
        FJournal.Clear(Request);
      except
        raise EDispatchDraftCommitUnknown.Create('The action was acknowledged but its local recovery record remains. Reconcile it.');
      end;
  finally
    Lease := nil;
  end;
end;

function TDispatchWorkflowService.Resolve(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
var
  Lease: IInterface;
begin
  ValidateRequest(Request);
  if FJournal <> nil then Lease := FJournal.AcquireOperation;
  try
    Result := FStore.ResolveTransition(Request);
    ValidateResult(Request, Result);
    if FJournal <> nil then FJournal.Clear(Request);
  finally
    Lease := nil;
  end;
end;

end.

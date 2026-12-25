unit RL.DispatchWorkflowTests;

interface

uses
  DUnitX.TestFramework,
  RL.DispatchWorkflow;

type
  [TestFixture]
  TDispatchWorkflowTests = class
  public
    [Test] procedure ValidatesFiltersAndCalendarDates;
    [Test] procedure RejectsUnorderedAndOversizedPages;
    [Test] procedure RestrictsTerminalTransitionsAndReasons;
    [Test] procedure UnknownActionResolvesOriginalTokenWithoutReplay;
    [Test] procedure ResolutionOfAbsentTokenReturnsAuthoritativeState;
    [Test] procedure PendingTokenSurvivesServiceRestart;
    [Test] procedure LocalJournalRoundTripAndExactClear;
  end;

implementation

uses
  System.SysUtils, System.IOUtils, RL.DispatchDrafts, RL.DatabaseConnections,
  RL.DispatchTransitionJournalFile;

type
  TTestWorkflowStore = class(TInterfacedObject, IDispatchWorkflowStore)
  public
    LastCriteria: TDispatchSearchCriteria;
    SearchCalls, ApplyCalls, ResolveCalls: Integer;
    Rows: TArray<TDispatchListRow>;
    SavedRequest: TDispatchTransitionRequest;
    Receipt: TDispatchTransitionResult;
    Unknown: Boolean;
    function Search(const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
    function ApplyTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
    function ResolveTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
  end;

  TTestTransitionJournal = class(TInterfacedObject, IDispatchTransitionJournal)
  public
    Pending: Boolean;
    Saved: TDispatchTransitionRequest;
    function AcquireOperation: IInterface;
    function TryLoad(out Request: TDispatchTransitionRequest): Boolean;
    procedure Remember(const Request: TDispatchTransitionRequest);
    procedure Clear(const Request: TDispatchTransitionRequest);
  end;

function TTestTransitionJournal.AcquireOperation: IInterface;
begin
  Result := TInterfacedObject.Create;
end;

function TTestTransitionJournal.TryLoad(out Request: TDispatchTransitionRequest): Boolean;
begin
  Request := Saved;
  Result := Pending;
end;

procedure TTestTransitionJournal.Remember(const Request: TDispatchTransitionRequest);
begin
  if Pending then raise EDispatchDraftConflict.Create('Pending test action must be resolved.');
  Saved := Request;
  Pending := True;
end;

procedure TTestTransitionJournal.Clear(const Request: TDispatchTransitionRequest);
begin
  if Pending and not IsEqualGUID(Saved.OperationID, Request.OperationID) then
    raise EDispatchDraftConflict.Create('Wrong test token.');
  Pending := False;
end;

function TTestWorkflowStore.Search(const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
begin
  Inc(SearchCalls);
  LastCriteria := Criteria;
  Result := Rows;
end;

function TTestWorkflowStore.ApplyTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Inc(ApplyCalls);
  SavedRequest := Request;
  Receipt.Committed := True;
  Receipt.Revision := Request.ExpectedRevision + 1;
  if Request.Action = dtCancel then Receipt.State := dsCancelled else Receipt.State := dsClosed;
  if Unknown then raise EDispatchDraftCommitUnknown.Create('Synthetic lost acknowledgement.');
  Result := Receipt;
end;

function TTestWorkflowStore.ResolveTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Inc(ResolveCalls);
  if Receipt.Committed and (not IsEqualGUID(Request.OperationID, SavedRequest.OperationID) or
     not IsEqualGUID(Request.DraftID, SavedRequest.DraftID) or (Request.Reason <> SavedRequest.Reason)) then
    raise EDispatchDraftConflict.Create('Synthetic token conflict.');
  Result := Receipt;
end;

function MakeRow(ID: Int64; State: TDispatchState; HasIssue: Boolean): TDispatchListRow;
begin
  Result := Default(TDispatchListRow);
  Result.ID := ID;
  if CreateGUID(Result.DraftID) <> 0 then raise Exception.Create('Could not create a test identity.');
  Result.DispatchNumber := 'D-' + IntToStr(ID);
  Result.State := State;
  Result.Revision := 2;
  Result.HasIssue := HasIssue;
end;

procedure TDispatchWorkflowTests.ValidatesFiltersAndCalendarDates;
var
  Store: TTestWorkflowStore;
  Service: TDispatchWorkflowService;
  Criteria: TDispatchSearchCriteria;
  Present: Boolean;
  Date: TDateTime;
  Typed: string;
begin
  Store := TTestWorkflowStore.Create;
  Service := TDispatchWorkflowService.Create(Store);
  try
    Criteria := Default(TDispatchSearchCriteria);
    Criteria.HasFromDate := True;
    Criteria.HasToDate := True;
    Criteria.FromDate := EncodeDate(2026,12,19);
    Criteria.ToDate := EncodeDate(2026,12,18);
    Assert.WillRaise(procedure begin Service.Search(Criteria); end, EDispatchDraftInvalid);
    Assert.AreEqual(0, Store.SearchCalls);
    Criteria.FromDate := Criteria.ToDate;
    Criteria.Customer := '  Customer  ';
    Criteria.PONumber := ' 000007 ';
    Criteria.Product := ' 000-P ';
    Criteria.State := dsDraft;
    Service.Search(Criteria);
    Assert.AreEqual('Customer', Store.LastCriteria.Customer);
    Assert.AreEqual('000007', Store.LastCriteria.PONumber);
    Assert.AreEqual('000-P', Store.LastCriteria.Product);
    Assert.IsTrue(Store.LastCriteria.State = dsDraft);
    Assert.IsTrue(TryParseDispatchDate('2024-02-29', False, Present, Date));
    Assert.IsTrue(Present);
    Assert.IsFalse(TryParseDispatchDate('2026-02-29', False, Present, Date));
    Assert.IsTrue(TryParseDispatchDate('', False, Present, Date));
    Assert.IsFalse(Present);
    // Stored values stay strict; typed values may use the order printed on the slip.
    Assert.IsFalse(TryParseDispatchDate('05/11/2026', False, Present, Date));
    for Typed in ['05/11/2026', '5/11/2026', '05-11-2026', ' 5.11.2026 ', '2026-11-05'] do
    begin
      Assert.IsTrue(TryReadDispatchDate(Typed, Present, Date), Typed);
      Assert.IsTrue(Present, Typed);
      Assert.AreEqual('2026-11-05', FormatDateTime('yyyy-mm-dd', Date), Typed);
    end;
    for Typed in ['29/02/2026', '12/24/2026', '05/11/26', '5/11', '1/2/3/2026', 'today', '-5/11/2026'] do
      Assert.IsFalse(TryReadDispatchDate(Typed, Present, Date), Typed);
    Assert.IsTrue(TryReadDispatchDate('  ', Present, Date));
    Assert.IsFalse(Present);
  finally
    Service.Free;
  end;
end;

procedure TDispatchWorkflowTests.RejectsUnorderedAndOversizedPages;
var
  Store: TTestWorkflowStore;
  Service: TDispatchWorkflowService;
  Criteria: TDispatchSearchCriteria;
begin
  Store := TTestWorkflowStore.Create;
  Service := TDispatchWorkflowService.Create(Store);
  try
    Criteria := Default(TDispatchSearchCriteria);
    Criteria.BeforeID := 10;
    Store.Rows := [MakeRow(9, dsDraft, False), MakeRow(9, dsIssued, True)];
    Assert.WillRaise(procedure begin Service.Search(Criteria); end, EDispatchDraftError);
    Store.Rows := [MakeRow(10, dsDraft, False)];
    Assert.WillRaise(procedure begin Service.Search(Criteria); end, EDispatchDraftError);
    SetLength(Store.Rows, DispatchPageSize + 1);
    Assert.WillRaise(procedure begin Service.Search(Criteria); end, EDispatchDraftError);
    Store.Rows := [MakeRow(9, dsDraft, False), MakeRow(8, dsIssued, True)];
    Assert.AreEqual(2, Integer(Length(Service.Search(Criteria))));
  finally
    Service.Free;
  end;
end;

procedure TDispatchWorkflowTests.RestrictsTerminalTransitionsAndReasons;
var
  Service: TDispatchWorkflowService;
  Row: TDispatchListRow;
  Request: TDispatchTransitionRequest;
begin
  Service := TDispatchWorkflowService.Create(TTestWorkflowStore.Create);
  try
    Row := MakeRow(1, dsDraft, False);
    Assert.IsTrue(CanTransition(Row, dtCancel));
    Assert.IsFalse(CanTransition(Row, dtClose));
    Assert.WillRaise(procedure begin Service.Prepare(Row, dtCancel, ' '); end, EDispatchDraftInvalid);
    Assert.WillRaise(procedure begin Service.Prepare(Row, dtClose, ''); end, EDispatchDraftInvalid);
    Request := Service.Prepare(Row, dtCancel, ' correction needed ');
    Assert.AreEqual('correction needed', Request.Reason);
    Row := MakeRow(2, dsIssued, True);
    Assert.IsTrue(CanTransition(Row, dtClose));
    Assert.IsTrue(CanTransition(Row, dtCancel));
    Assert.WillRaise(procedure begin Service.Prepare(Row, dtClose, 'invalid'); end, EDispatchDraftInvalid);
    Row.State := dsClosed;
    Assert.IsFalse(CanTransition(Row, dtCancel));
    Row.State := dsCancelled;
    Assert.IsFalse(CanTransition(Row, dtClose));
    Row.State := dsIssued;
    Row.HasIssue := False;
    Assert.IsFalse(CanTransition(Row, dtClose));
  finally
    Service.Free;
  end;
end;

procedure TDispatchWorkflowTests.UnknownActionResolvesOriginalTokenWithoutReplay;
var
  Store: TTestWorkflowStore;
  Service: TDispatchWorkflowService;
  Request, Changed: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
begin
  Store := TTestWorkflowStore.Create;
  Service := TDispatchWorkflowService.Create(Store);
  try
    Request := Service.Prepare(MakeRow(1, dsDraft, False), dtCancel, 'Operator confirmed');
    Store.Unknown := True;
    Assert.WillRaise(procedure begin Service.Apply(Request); end, EDispatchDraftCommitUnknown);
    Assert.AreEqual(1, Store.ApplyCalls);
    Receipt := Service.Resolve(Request);
    Assert.IsTrue(Receipt.Committed and (Receipt.State = dsCancelled));
    Assert.AreEqual(Request.ExpectedRevision + 1, Receipt.Revision);
    Assert.AreEqual(1, Store.ApplyCalls);
    Assert.AreEqual(1, Store.ResolveCalls);
    Changed := Request;
    Changed.Reason := 'Changed reason';
    Assert.WillRaise(procedure begin Service.Resolve(Changed); end, EDispatchDraftConflict);
    Assert.AreEqual(1, Store.ApplyCalls);
  finally
    Service.Free;
  end;
end;

procedure TDispatchWorkflowTests.ResolutionOfAbsentTokenReturnsAuthoritativeState;
var
  Store: TTestWorkflowStore;
  Service: TDispatchWorkflowService;
  Request: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
begin
  Store := TTestWorkflowStore.Create;
  Service := TDispatchWorkflowService.Create(Store);
  try
    Request := Service.Prepare(MakeRow(2, dsIssued, True), dtClose, '');
    Store.Receipt.Committed := False;
    Store.Receipt.Revision := Request.ExpectedRevision + 1;
    Store.Receipt.State := dsCancelled;
    Receipt := Service.Resolve(Request);
    Assert.IsFalse(Receipt.Committed);
    Assert.IsTrue(Receipt.State = dsCancelled);
    Assert.AreEqual(0, Store.ApplyCalls);
  finally
    Service.Free;
  end;
end;

procedure TDispatchWorkflowTests.PendingTokenSurvivesServiceRestart;
var
  StoreObject: TTestWorkflowStore;
  Store: IDispatchWorkflowStore;
  Journal: IDispatchTransitionJournal;
  Service: TDispatchWorkflowService;
  Request, Recovered: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
begin
  StoreObject := TTestWorkflowStore.Create;
  Store := StoreObject;
  Journal := TTestTransitionJournal.Create;
  Service := TDispatchWorkflowService.Create(Store, Journal);
  try
    Request := Service.Prepare(MakeRow(3, dsIssued, True), dtClose, '');
    StoreObject.Unknown := True;
    Assert.WillRaise(procedure begin Service.Apply(Request); end, EDispatchDraftCommitUnknown);
    FreeAndNil(Service);
    Service := TDispatchWorkflowService.Create(Store, Journal);
    Assert.IsTrue(Service.TryPending(Recovered));
    Assert.IsTrue(IsEqualGUID(Request.OperationID, Recovered.OperationID));
    Assert.AreEqual(Request.ExpectedRevision, Recovered.ExpectedRevision);
    Assert.IsTrue(Recovered.Action = dtClose);
    Receipt := Service.Resolve(Recovered);
    Assert.IsTrue(Receipt.Committed);
    Assert.IsFalse(Service.TryPending(Recovered));
    Assert.AreEqual(1, StoreObject.ApplyCalls);
  finally
    Service.Free;
  end;
end;

procedure TDispatchWorkflowTests.LocalJournalRoundTripAndExactClear;
var
  Profile: TDatabaseProfile;
  ID: TGUID;
  Root, Directory, FileName: string;
  Journal, Reopened: IDispatchTransitionJournal;
  Lease: IInterface;
  Request, Loaded, Wrong: TDispatchTransitionRequest;
begin
  Assert.AreEqual(0, CreateGUID(ID));
  Root := TPath.Combine(TPath.GetTempPath, 'RLWorkflowTest-' + Copy(GUIDToString(ID), 2, 36));
  Assert.IsFalse(TDirectory.Exists(Root));
  Assert.IsTrue(ForceDirectories(Root));
  Profile := Default(TDatabaseProfile);
  Profile.ExpectedDatabaseIdentity := GUIDToString(ID);
  Profile.CredentialKey := 'Synthetic-test';
  Directory := TPath.Combine(Root, 'RadheLabels\Lifecycle');
  try
    Journal := TDispatchTransitionJournalFile.Create(Profile, Root);
    Request := Default(TDispatchTransitionRequest);
    Request.DraftID := ID;
    Assert.AreEqual(0, CreateGUID(Request.OperationID));
    Request.ExpectedState := dsIssued;
    Request.ExpectedRevision := 3;
    Request.Action := dtCancel;
    Request.Reason := 'Why "cancel"' + #13#10 + #$0915;
    Assert.IsFalse(Journal.TryLoad(Loaded));
    Journal.Remember(Request);
    Journal := nil;
    Reopened := TDispatchTransitionJournalFile.Create(Profile, Root);
    Lease := Reopened.AcquireOperation;
    Journal := TDispatchTransitionJournalFile.Create(Profile, Root);
    Assert.WillRaise(procedure begin Journal.AcquireOperation; end, EDispatchDraftError);
    Lease := nil;
    Assert.IsTrue(Reopened.TryLoad(Loaded));
    Assert.IsTrue(IsEqualGUID(Request.DraftID, Loaded.DraftID));
    Assert.IsTrue(IsEqualGUID(Request.OperationID, Loaded.OperationID));
    Assert.AreEqual(Request.Reason, Loaded.Reason);
    Assert.AreEqual(Request.ExpectedRevision, Loaded.ExpectedRevision);
    Assert.IsTrue(Loaded.ExpectedState = dsIssued);
    Assert.IsTrue(Loaded.Action = dtCancel);
    Wrong := Loaded;
    Wrong.Reason := 'wrong reason';
    Assert.WillRaise(procedure begin Reopened.Clear(Wrong); end, EDispatchDraftConflict);
    Assert.IsTrue(Reopened.TryLoad(Loaded));
    Reopened.Clear(Request);
    Assert.IsFalse(Reopened.TryLoad(Loaded));
  finally
    Lease := nil;
    Reopened := nil;
    Journal := nil;
    if TDirectory.Exists(Directory) then
    begin
      for FileName in TDirectory.GetFiles(Directory) do TFile.Delete(FileName);
      TDirectory.Delete(Directory, False);
    end;
    if TDirectory.Exists(TPath.Combine(Root, 'RadheLabels')) then TDirectory.Delete(TPath.Combine(Root, 'RadheLabels'), False);
    TDirectory.Delete(Root, False);
  end;
end;

end.

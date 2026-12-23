unit RL.PrintCenterFormTests;

interface

uses
  System.SysUtils,
  System.SyncObjs,
  Vcl.Forms,
  DUnitX.TestFramework,
  RL.DispatchWorkflow,
  RL.PrintRequests,
  RL.PrintCenterForm,
  RL.PrintCenterQueue,
  RL.PrintCenterTestDoubles;

type
  TGatedWorkflowStore = class(TInterfacedObject, IDispatchWorkflowStore)
  public
    OnSearch: TProc;
    function Search(const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
    function ApplyTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
    function ResolveTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
  end;

  // Drives the real form without showing it.
  [TestFixture]
  TPrintCenterFormTests = class
  private
    FForm: TPrintCenterForm;
    FStore: TGatedWorkflowStore;
    FWorkflow: TDispatchWorkflowService;
    FRepo: TPrintCenterTestRepository;
    FRequests: TPrintRequestService;
    FQueue: TPrintCenterTestQueueRepository;
    FEntered, FGate: TEvent;
    FCloses: Integer;
    procedure FormClosed(Sender: TObject; var Action: TCloseAction);
    procedure Hold;
    procedure WaitEntered;
    procedure Finish;
    procedure PressEsc;
    procedure ClickButton(const Name: string);
    function Control(const Name: string): TObject;
    function StatusText: string;
    function QueueJobCount: Integer;
  public
    [Setup] procedure Setup;
    [TearDown] procedure TearDown;
    [Test] procedure EscCancelsSearchAndKeepsFormOpen;
    [Test] procedure SearchWorksAgainAfterEsc;
    [Test] procedure EscKeepsPreviousQueuePage;
    [Test] procedure EscNeverHidesQueueActionOutcome;
    [Test] procedure CloseDuringWorkStillClosesAfterItSettles;
  end;

implementation

uses
  Winapi.Windows,
  System.Classes,
  System.Rtti,
  Vcl.ComCtrls,
  Vcl.StdCtrls,
  RL.PrintProofValidation,
  RL.PrintCenterModels,
  RL.PrintCenterController;

function TGatedWorkflowStore.Search(
  const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
begin
  if Assigned(OnSearch) then OnSearch();
  SetLength(Result, 1);
  Result[0] := Default(TDispatchListRow);
  Result[0].ID := 10;
  Result[0].DraftID := MakeCenterDispatchUUID;
  Result[0].Revision := 1;
  Result[0].DispatchNumber := 'D1';
  Result[0].State := dsIssued;
end;

function TGatedWorkflowStore.ApplyTransition(
  const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Result := Default(TDispatchTransitionResult);
end;

function TGatedWorkflowStore.ResolveTransition(
  const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Result := Default(TDispatchTransitionResult);
end;

procedure TPrintCenterFormTests.Setup;
var
  Catalog: TPrintCenterTestCatalog;
begin
  FCloses := 0;
  FEntered := TEvent.Create(nil, False, False, '');
  FGate := TEvent.Create(nil, True, True, '');
  FStore := TGatedWorkflowStore.Create;
  FStore.OnSearch := Hold;
  FWorkflow := TDispatchWorkflowService.Create(FStore, nil);
  Catalog := TPrintCenterTestCatalog.Create;
  FRepo := TPrintCenterTestRepository.Create;
  FRepo.Supervisor := True;
  FRepo.OnCancel := Hold;
  FRequests := TPrintRequestService.Create(Catalog, FRepo, FRepo,
    TStoredPrintProofValidator.Create, '00000000-0000-4000-8000-000000000001');
  FQueue := TPrintCenterTestQueueRepository.Create;
  FQueue.OnList := Hold;
  FForm := TPrintCenterForm.Create(nil);
  // Without a window handle a list view always reports zero items.
  TListView(Control('DispatchList')).HandleNeeded;
  FForm.OnClose := FormClosed;
  FForm.Configure(
    TPrintCenterController.Create(FWorkflow, Catalog, FRequests,
      MakeCenterAuth('RL_SUPERVISOR'), MakeQualifiedPolicy),
    TPrintCenterQueueController.Create(FRequests,
      TPrintCenterProtectedQueueReader.Create(FQueue), MakeCenterAuth('RL_SUPERVISOR')));
end;

procedure TPrintCenterFormTests.TearDown;
begin
  FGate.SetEvent;
  FForm.Free;
  FRequests.Free;
  FWorkflow.Free;
  FGate.Free;
  FEntered.Free;
end;

procedure TPrintCenterFormTests.FormClosed(Sender: TObject; var Action: TCloseAction);
begin
  Inc(FCloses);
  Action := caNone;
end;

procedure TPrintCenterFormTests.Hold;
begin
  FEntered.SetEvent;
  FGate.WaitFor(10000);
end;

procedure TPrintCenterFormTests.WaitEntered;
var
  Deadline: UInt64;
begin
  Deadline := GetTickCount64 + 5000;
  while FEntered.WaitFor(5) <> wrSignaled do
  begin
    Application.ProcessMessages;
    Assert.IsTrue(GetTickCount64 < Deadline, 'The operation did not start');
  end;
end;

procedure TPrintCenterFormTests.Finish;
var
  Deadline: UInt64;
begin
  FGate.SetEvent;
  Deadline := GetTickCount64 + 5000;
  while Control('FWorker') <> nil do
  begin
    Application.ProcessMessages;
    CheckSynchronize(5);
    Assert.IsTrue(GetTickCount64 < Deadline, 'The operation did not finish');
  end;
end;

procedure TPrintCenterFormTests.PressEsc;
var
  Key: Word;
begin
  Key := VK_ESCAPE;
  FForm.OnKeyDown(FForm, Key, []);
end;

function TPrintCenterFormTests.Control(const Name: string): TObject;
var
  Context: TRttiContext;
begin
  Result := Context.GetType(TPrintCenterForm).GetField(Name).GetValue(FForm).AsObject;
end;

procedure TPrintCenterFormTests.ClickButton(const Name: string);
begin
  TButton(Control(Name)).Click;
end;

function TPrintCenterFormTests.StatusText: string;
begin
  Result := TLabel(Control('StatusLabel')).Caption;
end;

function TPrintCenterFormTests.QueueJobCount: Integer;
var
  Context: TRttiContext;
begin
  Result := Length(Context.GetType(TPrintCenterForm).GetField('FQueuePage')
    .GetValue(FForm).AsType<TPrintCenterQueuePage>.Jobs);
end;

procedure TPrintCenterFormTests.EscCancelsSearchAndKeepsFormOpen;
begin
  FGate.ResetEvent;
  ClickButton('SearchButton');
  WaitEntered;
  PressEsc;
  Finish;
  Assert.AreEqual(0, FCloses, 'Esc must not close Print Center');
  Assert.AreEqual('Operation cancelled.', StatusText);
  Assert.AreEqual(0, TListView(Control('DispatchList')).Items.Count);
end;

procedure TPrintCenterFormTests.SearchWorksAgainAfterEsc;
begin
  FGate.ResetEvent;
  ClickButton('SearchButton');
  WaitEntered;
  PressEsc;
  Finish;
  Assert.IsTrue(TButton(Control('SearchButton')).Enabled);
  ClickButton('SearchButton');
  Finish;
  Assert.AreEqual(1, TListView(Control('DispatchList')).Items.Count, StatusText);
  Assert.AreEqual(0, FCloses);
end;

procedure TPrintCenterFormTests.EscKeepsPreviousQueuePage;
begin
  FQueue.Page.Jobs := [MakeQueueJob(1, 'D1', 'C1')];
  ClickButton('QueueRefreshButton');
  WaitEntered;
  Finish;
  Assert.AreEqual(1, QueueJobCount);
  FQueue.Page.Jobs := [MakeQueueJob(1, 'D1', 'C1'), MakeQueueJob(2, 'D2', 'C2')];
  FGate.ResetEvent;
  ClickButton('QueueRefreshButton');
  WaitEntered;
  PressEsc;
  Finish;
  Assert.AreEqual(1, QueueJobCount);
  Assert.AreEqual('Operation cancelled.', StatusText);
end;

procedure TPrintCenterFormTests.EscNeverHidesQueueActionOutcome;
begin
  TEdit(Control('QueueJobEdit')).Text := '1';
  TEdit(Control('RecoveryReasonEdit')).Text := 'Operator request';
  FGate.ResetEvent;
  ClickButton('CancelQueueButton');
  WaitEntered;
  PressEsc;
  Assert.Contains(StatusText, 'cannot be cancelled');
  Finish;
  Assert.AreEqual(1, FRepo.Cancels);
  Assert.StartsWith('Recovery action outcome: ', StatusText);
  Assert.AreEqual(0, FCloses);
end;

procedure TPrintCenterFormTests.CloseDuringWorkStillClosesAfterItSettles;
begin
  FGate.ResetEvent;
  ClickButton('SearchButton');
  WaitEntered;
  FForm.Close;
  Assert.AreEqual(0, FCloses, 'Closing waits for the active operation');
  Finish;
  Assert.AreEqual(1, FCloses);
end;

end.

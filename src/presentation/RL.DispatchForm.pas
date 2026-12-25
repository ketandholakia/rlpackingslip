unit RL.DispatchForm;

interface

uses
  System.Classes, System.SysUtils, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls,
  Vcl.ExtCtrls, RL.DispatchDrafts, RL.DispatchEditor, RL.DispatchWorkflow, RL.SlipRender, RL.SlipPreviewData,
  RL.DispatchIssue, RL.DispatchIssueReview, RL.Masters;

type
  TDispatchForm = class(TForm)
  private
    FFactory: TFunc<TDispatchDraftService>;
    FWorkflowFactory: TFunc<TDispatchWorkflowService>;
    FProofFactory: ISlipProofDeviceFactory;
    FIssuedSlipReader: IIssuedSlipReader;
    FService: TDispatchDraftService;
    FWorkflow: TDispatchWorkflowService;
    FEditor: TDispatchEditor;
    FWorker: TThread;
    FComplete: TProc;
    FTimer: TTimer;
    FBody: TScrollBox;
    FStatus, FNumber, FNext, FCustomer, FAddress: TLabel;
    FPO, FPODate, FDispatchDate, FReference: TEdit;
    FNotes: TMemo;
    FLines, FBoxes: TListBox;
    FEditButtons: TArray<TButton>;
    FAdd, FQuantity, FRemove, FUp, FDown, FGenerate, FManual: TButton;
    FBoxesLabel: TLabel;
    FReturnFocus: TWinControl;
    FArranging: Boolean;
    FLoading, FHeaderDirty, FDateSuggested: Boolean;
    FSelection: TGUID;
    FDisplayCustomerID, FDisplayAddressID: Int64;
    FDisplayCustomerName, FDisplayAddressText: string;
    FSave, FReload, FReconcile, FPreview, FPrintCenter, FIssue, FImport, FMasters: TButton;
    FIssueFactory: TFunc<TDispatchDraftService, TDispatchIssueReviewService>;
    FIssues: TDispatchIssueReviewService;
    FHasPendingIssue: Boolean;
    FPendingIssue: TDispatchIssueRequest;
    FPendingIssueNumber: string;
    FLastIssued: TGUID;
    FOpenPrintCenter: TProc<TGUID>;
    FOpenImport, FOpenMasters: TProc;
    FCanTransition, FHasPendingTransition: Boolean;
    FPendingTransition: TDispatchTransitionRequest;
    function Px(Value: Integer): Integer;
    function AddLabel(const Caption: string; X, Y: Integer): TLabel;
    function AddHeading(const Caption: string; X, Y: Integer): TLabel;
    function AddEdit(const Caption: string; X, Y, EditWidth: Integer): TEdit;
    function AddButton(const Caption: string; X, Y, ButtonWidth: Integer;
      Handler: TNotifyEvent; Editing: Boolean = False): TButton;
    procedure RunRequest(const Caption: string; Work, Success: TProc;
      FailureHandler: TProc<Boolean> = nil);
    procedure CheckWorker(Sender: TObject);
    procedure RefreshView;
    procedure ReadDeliveryNames;
    procedure ShowProgress;
    procedure ChooseOnlyAddress;
    procedure SetAddress(const Address: TDeliveryAddressMaster);
    procedure UpdateControls;
    procedure Arrange(Sender: TObject);
    function CaptureHeader: Boolean;
    function ReadHeader(var Draft: TDispatchDraft): Boolean;
    function ConfirmDiscard: Boolean;
    function SelectedLine(out Line: TDispatchDraftLine): Boolean;
    procedure ShowForm(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure HeaderChanged(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure ReloadClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure BrowseClick(Sender: TObject);
    procedure ReconcileClick(Sender: TObject);
    procedure OpenDraftByID(const ID: TGUID);
    procedure CorrectDraftByID(const ID: TGUID);
    procedure TransitionRow(const Row: TDispatchListRow; Action: TDispatchTransitionAction);
    procedure FinishTransition(const Request: TDispatchTransitionRequest; const Receipt: TDispatchTransitionResult);
    function PendingAffectsEditor: Boolean;
    procedure CustomerClick(Sender: TObject);
    procedure AddressClick(Sender: TObject);
    procedure AddProductClick(Sender: TObject);
    procedure ChangeQuantityClick(Sender: TObject);
    procedure RemoveClick(Sender: TObject);
    procedure MoveUpClick(Sender: TObject);
    procedure MoveDownClick(Sender: TObject);
    procedure GenerateClick(Sender: TObject);
    procedure GenerateFor(const Line: TDispatchDraftLine; const Profile: TPackingProfileMaster);
    procedure ManualClick(Sender: TObject);
    procedure PreviewClick(Sender: TObject);
    procedure PrintCenterClick(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure MastersClick(Sender: TObject);
    procedure IssueClick(Sender: TObject);
    procedure PrepareIssue(const Draft: TDispatchDraft; const Context: TDispatchIssueContext);
    procedure ReviewIssue(const Review: TDispatchIssueReview; const Context: TDispatchIssueContext);
    procedure CommitIssue(const Review: TDispatchIssueReview);
    procedure FinishIssue(const Request: TDispatchIssueRequest; const Number: string; LabelCount: Int64);
    procedure ResolveIssue;
    procedure PreviewIssued(const DispatchID: TGUID);
    procedure ShowSlip(Session: TSlipPreviewSession; InitialBox: Integer);
    procedure SelectLineClick(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Configure(const Factory: TFunc<TDispatchDraftService>;
      const WorkflowFactory: TFunc<TDispatchWorkflowService>; CanTransition: Boolean;
      const ProofFactory: ISlipProofDeviceFactory; const IssuedReader: IIssuedSlipReader);
    procedure SetPrintCenterHandler(const Handler: TProc<TGUID>);
    procedure SetImportHandler(const Handler: TProc);
    procedure SetMastersHandler(const Handler: TProc);
    // Without a factory the form cannot issue.
    procedure SetIssueFactory(const Factory: TFunc<TDispatchDraftService, TDispatchIssueReviewService>);
  end;

implementation

uses
  Winapi.Windows, System.UITypes, System.Math, System.Types, Vcl.Dialogs, Vcl.Graphics,
  RL.ChooseRow, RL.PackingDialogs, RL.PackingPlanner, RL.DispatchListForm, RL.FixedSlipModel, RL.SlipPreviewForm;

function AskPositive(const Title, Prompt: string; out Value: Int64; Suggested: Int64 = 0): Boolean;
var
  Input: string;
begin
  Input := '';
  if Suggested > 0 then Input := IntToStr(Suggested);
  repeat
    Result := InputQuery(Title, Prompt, Input);
    if not Result or (TryStrToInt64(Trim(Input), Value) and (Value > 0)) then Exit;
    MessageDlg('Enter a positive whole number.', mtError, [mbOK], 0);
  until False;
end;

function TDispatchForm.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

function TDispatchForm.AddLabel(const Caption: string; X, Y: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := FBody;
  Result.SetBounds(Px(X), Px(Y), Px(100), Px(20));
  Result.Caption := Caption;
end;

function TDispatchForm.AddHeading(const Caption: string; X, Y: Integer): TLabel;
begin
  Result := AddLabel(Caption, X, Y);
  Result.Font.Style := [fsBold];
  Result.ShowAccelChar := False;
end;

function TDispatchForm.AddEdit(const Caption: string; X, Y, EditWidth: Integer): TEdit;
var
  LabelControl: TLabel;
begin
  LabelControl := AddLabel(Caption, X, Y);
  Result := TEdit.Create(Self);
  Result.Parent := FBody;
  Result.SetBounds(Px(X), Px(Y + 19), Px(EditWidth), Px(26));
  LabelControl.FocusControl := Result;
  Result.OnChange := HeaderChanged;
end;

function TDispatchForm.AddButton(const Caption: string; X, Y, ButtonWidth: Integer;
  Handler: TNotifyEvent; Editing: Boolean): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := FBody;
  Result.Caption := Caption;
  Result.SetBounds(Px(X), Px(Y), Px(ButtonWidth), Px(28));
  Result.OnClick := Handler;
  if Editing then
  begin
    SetLength(FEditButtons, Length(FEditButtons) + 1);
    FEditButtons[High(FEditButtons)] := Result;
  end;
end;

constructor TDispatchForm.Create(AOwner: TComponent);
var
  WorkArea: TRect;
begin
  inherited CreateNew(AOwner);
  // CreateNew, unlike Create, does not give the main window its taskbar button.
  ShowInTaskBar := True;
  Caption := 'Radhe Labels - Dispatch';
  Position := poScreenCenter;
  WorkArea := Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect;
  Width := Min(Px(1120), WorkArea.Width);
  Height := Min(Px(740), WorkArea.Height);
  KeyPreview := True;
  Scaled := True;
  Constraints.MinWidth := Px(620);
  Constraints.MinHeight := Px(400);
  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.AutoSize := False;
  FStatus.Height := Px(30);
  FStatus.Caption := 'Loading dispatch settings...';
  FBody := TScrollBox.Create(Self);
  FBody.Parent := Self;
  FBody.Align := alClient;
  AddButton('&New', 12, 8, 74, NewClick);
  AddButton('&Open...', 92, 8, 84, BrowseClick);
  FSave := AddButton('Sa&ve', 182, 8, 84, SaveClick, True);
  FReload := AddButton('&Reload', 272, 8, 78, ReloadClick);
  FImport := AddButton('I&mport from Excel...', 374, 8, 154, ImportClick);
  FPrintCenter := AddButton('&Print Center...', 534, 8, 118, PrintCenterClick);
  FMasters := AddButton('M&asters...', 658, 8, 94, MastersClick);
  FReconcile := AddButton('Check pending action', 776, 8, 170, ReconcileClick);
  FReconcile.Visible := False;
  FNumber := AddHeading('', 12, 44);
  FNumber.Font.Size := 13;
  FNext := AddLabel('', 12, 72);
  FNext.ShowAccelChar := False;
  AddHeading('1  Customer and delivery', 12, 98);
  AddButton('&Customer...', 12, 120, 126, CustomerClick, True);
  FCustomer := AddLabel('', 150, 126);
  FCustomer.ShowAccelChar := False;
  AddButton('A&ddress...', 12, 154, 126, AddressClick, True);
  FAddress := AddLabel('', 150, 156);
  FAddress.ShowAccelChar := False;
  FAddress.AutoSize := False;
  FAddress.WordWrap := True;
  FAddress.SetBounds(Px(150), Px(157), Px(838), Px(34));
  FDispatchDate := AddEdit('Dispatch date', 12, 190, 130);
  FDispatchDate.TextHint := 'yyyy-mm-dd';
  FPO := AddEdit('PO number', 154, 190, 220);
  FPO.MaxLength := 100;
  FPODate := AddEdit('PO date', 386, 190, 130);
  FPODate.TextHint := 'yyyy-mm-dd';
  FReference := AddEdit('Reference (optional)', 528, 190, 550);
  FReference.MaxLength := 500;
  AddLabel('Notes (optional)', 12, 242);
  FNotes := TMemo.Create(Self);
  FNotes.Parent := FBody;
  FNotes.SetBounds(Px(12), Px(261), Px(976), Px(46));
  FNotes.MaxLength := 2000;
  FNotes.OnChange := HeaderChanged;
  AddHeading('2  Products', 12, 320);
  FBoxesLabel := AddHeading('3  Boxes', 510, 320);
  FLines := TListBox.Create(Self);
  FLines.Parent := FBody;
  FLines.SetBounds(Px(12), Px(344), Px(484), Px(245));
  FLines.OnClick := SelectLineClick;
  FBoxes := TListBox.Create(Self);
  FBoxes.Parent := FBody;
  FBoxes.SetBounds(Px(510), Px(344), Px(478), Px(245));
  FAdd := AddButton('Add produc&t...', 12, 600, 112, AddProductClick, True);
  FQuantity := AddButton('Change &quantity...', 130, 600, 130, ChangeQuantityClick, True);
  FRemove := AddButton('Remove', 266, 600, 72, RemoveClick, True);
  FUp := AddButton('Up', 344, 600, 56, MoveUpClick, True);
  FDown := AddButton('Down', 406, 600, 64, MoveDownClick, True);
  FGenerate := AddButton('Pack a&utomatically...', 510, 600, 154, GenerateClick, True);
  FManual := AddButton('Pack by &hand...', 670, 600, 122, ManualClick, True);
  FPreview := AddButton('Previe&w slip...', 798, 600, 116, PreviewClick);
  FIssue := AddButton('&Issue dispatch...', 930, 600, 148, IssueClick);
  FIssue.Enabled := False;
  FIssue.Visible := False;
  FBody.OnResize := Arrange;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 80;
  FTimer.OnTimer := CheckWorker;
  OnShow := ShowForm;
  OnCloseQuery := FormCloseQuery;
  OnKeyDown := FormKey;
end;

destructor TDispatchForm.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  FComplete := nil;
  FreeAndNil(FEditor);
  FreeAndNil(FIssues);
  FreeAndNil(FService);
  FreeAndNil(FWorkflow);
  inherited;
end;

procedure TDispatchForm.SetPrintCenterHandler(const Handler: TProc<TGUID>);
begin
  FOpenPrintCenter := Handler;
end;

procedure TDispatchForm.SetImportHandler(const Handler: TProc);
begin
  FOpenImport := Handler;
  UpdateControls;
end;

procedure TDispatchForm.ImportClick(Sender: TObject);
begin
  FOpenImport();
end;

procedure TDispatchForm.SetMastersHandler(const Handler: TProc);
begin
  FOpenMasters := Handler;
  UpdateControls;
end;

procedure TDispatchForm.MastersClick(Sender: TObject);
begin
  FOpenMasters();
end;

procedure TDispatchForm.SetIssueFactory(
  const Factory: TFunc<TDispatchDraftService, TDispatchIssueReviewService>);
begin
  FIssueFactory := Factory;
  FIssue.Visible := Assigned(Factory);
end;

procedure TDispatchForm.Configure(const Factory: TFunc<TDispatchDraftService>;
  const WorkflowFactory: TFunc<TDispatchWorkflowService>; CanTransition: Boolean;
      const ProofFactory: ISlipProofDeviceFactory; const IssuedReader: IIssuedSlipReader);
begin
  FFactory := Factory;
  FWorkflowFactory := WorkflowFactory;
  FCanTransition := CanTransition;
  FProofFactory := ProofFactory;
  FIssuedSlipReader := IssuedReader;
end;

procedure TDispatchForm.RunRequest(const Caption: string; Work, Success: TProc;
  FailureHandler: TProc<Boolean>);
var
  Failure: string;
  Unknown: Boolean;
begin
  if FWorker <> nil then Exit;
  Failure := '';
  Unknown := False;
  FComplete :=
    procedure
    begin
      if Failure <> '' then
      begin
        FStatus.Caption := Failure;
        if Assigned(FailureHandler) then FailureHandler(Unknown)
        else if not FHeaderDirty or ((FEditor <> nil) and (FEditor.State = deCommitUnknown)) then RefreshView;
      end
      else
      begin
        FStatus.Caption := 'Ready';
        if Assigned(Success) then Success();
      end;
    end;
  FWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        Work();
      except
        on E: EDispatchDraftCommitUnknown do
        begin
          Failure := E.Message;
          Unknown := True;
        end;
        on E: EDispatchDraftError do Failure := E.Message;
        on E: EMastersError do Failure := E.Message;
        on E: EPackingValidation do Failure := E.Message;
        on E: EFixedSlipError do Failure := E.Message;
        else Failure := 'Could not complete the dispatch operation. Check the database connection and try again.';
      end;
    end);
  FWorker.FreeOnTerminate := False;
  FStatus.Caption := Caption;
  FReturnFocus := ActiveControl;
  UpdateControls;
  FTimer.Enabled := True;
  FWorker.Start;
end;

procedure TDispatchForm.CheckWorker(Sender: TObject);
var
  Complete: TProc;
begin
  if (FWorker = nil) or not FWorker.Finished then Exit;
  FTimer.Enabled := False;
  FreeAndNil(FWorker);
  Complete := FComplete;
  FComplete := nil;
  if Assigned(Complete) then Complete();
  UpdateControls;
  // Disabling the form during the request took the focus away.
  if (FWorker = nil) and (ActiveControl = nil) and (FReturnFocus <> nil) and FReturnFocus.CanFocus then
    ActiveControl := FReturnFocus;
end;

procedure TDispatchForm.Arrange(Sender: TObject);
var
  Extra, ListHeight, Shift, X, Y: Integer;

  procedure Place(Control: TControl; BaseX, BaseY: Integer);
  begin
    Control.SetBounds(BaseX - X, BaseY - Y, Control.Width, Control.Height);
  end;

begin
  if FArranging then Exit;
  FArranging := True;
  try
    // Below the design size the scroll bars take over.
    Extra := Max(0, FBody.ClientWidth - Px(1090));
    ListHeight := Max(Px(245), FBody.ClientHeight - Px(395));
    Shift := Extra div 2;
    X := FBody.HorzScrollBar.Position;
    Y := FBody.VertScrollBar.Position;
    FAddress.Width := Px(838) + Extra;
    FReference.Width := Px(550) + Extra;
    FNotes.Width := Px(1066) + Extra;
    FLines.SetBounds(Px(12) - X, Px(344) - Y, Px(484) + Shift, ListHeight);
    FBoxes.SetBounds(Px(510) + Shift - X, Px(344) - Y, Px(568) + Extra - Shift, ListHeight);
    Place(FBoxesLabel, Px(510) + Shift, Px(320));
    Y := Y - ListHeight - Px(355);
    Place(FAdd, Px(12), 0);
    Place(FQuantity, Px(130), 0);
    Place(FRemove, Px(266), 0);
    Place(FUp, Px(344), 0);
    Place(FDown, Px(406), 0);
    Place(FGenerate, Px(510) + Shift, 0);
    Place(FManual, Px(670) + Shift, 0);
    Place(FPreview, Px(798) + Shift, 0);
    Place(FIssue, Px(930) + Shift, 0);
  finally
    FArranging := False;
  end;
end;

procedure TDispatchForm.UpdateControls;
var
  Button: TButton;
  Editing, HasLine: Boolean;
begin
  FBody.Enabled := (FWorker = nil) and (FEditor <> nil);
  Editing := FBody.Enabled and (FEditor.State = deEditing) and not PendingAffectsEditor;
  for Button in FEditButtons do Button.Enabled := Editing;
  HasLine := Editing and (FLines.ItemIndex >= 0);
  FQuantity.Enabled := HasLine;
  FRemove.Enabled := HasLine;
  FGenerate.Enabled := HasLine;
  FManual.Enabled := HasLine;
  FUp.Enabled := HasLine and (FLines.ItemIndex > 0);
  FDown.Enabled := HasLine and (FLines.ItemIndex < FLines.Count - 1);
  FPO.ReadOnly := not Editing;
  FPODate.ReadOnly := not Editing;
  FDispatchDate.ReadOnly := not Editing;
  FReference.ReadOnly := not Editing;
  FNotes.ReadOnly := not Editing;
  FReload.Enabled := FBody.Enabled and (FEditor.State <> deNoDraft) and not PendingAffectsEditor;
  FReconcile.Visible := FHasPendingTransition or FHasPendingIssue;
  FReconcile.Enabled := FBody.Enabled;
  FIssue.Enabled := Editing and (FIssues <> nil) and not FHasPendingIssue;
  FPreview.Enabled := Editing and (FProofFactory <> nil) and (FLines.ItemIndex >= 0);
  FPrintCenter.Enabled := FWorker = nil;
  FImport.Enabled := (FWorker = nil) and Assigned(FOpenImport);
  FMasters.Enabled := (FWorker = nil) and Assigned(FOpenMasters);
  ShowProgress;
end;

procedure TDispatchForm.ShowProgress;
var
  Draft: TDispatchDraft;
  Title, Next: string;
  Value: TDateTime;
  HasValue, Unsaved: Boolean;
begin
  if FEditor = nil then Exit;
  Draft := FEditor.Draft;
  if FEditor.State = deNoDraft then
  begin
    FNumber.Caption := 'No dispatch is open';
    FNext.Caption := 'Press New to start one, or Open to find one.';
    Exit;
  end;
  Unsaved := FHeaderDirty or FEditor.HasWorkToLose;
  if Draft.Revision = 0 then Title := 'New dispatch'
  else Title := Draft.DispatchNumber;
  if FEditor.State in [deConflict, deCommitUnknown] then Title := Title + ' - reload needed'
  else if Unsaved then Title := Title + ' - not saved'
  else if Draft.Revision > 0 then Title := Title + ' - draft, saved';
  if not IsEqualGUID(Draft.SupersedesDraftID, TGUID.Empty) then
    Title := Title + '  (correction: ' + Draft.CorrectionReason + ')';
  if PendingAffectsEditor then Next := 'Press Check pending action to see what happened to this dispatch.'
  else if FEditor.State = deConflict then
    Next := 'Someone else changed this dispatch. Press Reload to get the latest version.'
  else if FEditor.State = deCommitUnknown then
    Next := 'It is not certain that the last save worked. Press Reload to check.'
  else
  begin
    // What is typed counts, even before it is stored in the draft.
    Draft.PONumber := FPO.Text;
    if TryReadDispatchDate(FPODate.Text, HasValue, Value) then Draft.HasPODate := HasValue;
    if TryReadDispatchDate(FDispatchDate.Text, HasValue, Value) then Draft.HasDispatchDate := HasValue;
    Next := DispatchNextStep(Draft);
    if Next <> '' then Next := 'Next: ' + Next
    else if Unsaved or (Draft.Revision = 0) then Next := 'Next: Save.'
    else if FIssue.Visible then Next := 'Everything is filled in. Issue it when you are ready.'
    else Next := 'Everything is filled in and saved. A supervisor can issue it.';
  end;
  if FNumber.Caption <> Title then FNumber.Caption := Title;
  if FNext.Caption <> Next then FNext.Caption := Next;
end;

procedure TDispatchForm.RefreshView;
var
  Draft: TDispatchDraft;
  Line: TDispatchDraftLine;
  Selected: Integer;
  Packing: string;
begin
  if FEditor = nil then Exit;
  Draft := FEditor.Draft;
  FLoading := True;
  try
    if Draft.CustomerID = 0 then FCustomer.Caption := 'Not chosen yet'
    else if (Draft.CustomerID = FDisplayCustomerID) and (FDisplayCustomerName <> '') then
      FCustomer.Caption := FDisplayCustomerName
    else FCustomer.Caption := 'Customer no longer found (number ' + IntToStr(Draft.CustomerID) + ')';
    if Draft.AddressID = 0 then FAddress.Caption := 'Not chosen yet'
    else if (Draft.AddressID = FDisplayAddressID) and (FDisplayAddressText <> '') then
      FAddress.Caption := StringReplace(AdjustLineBreaks(FDisplayAddressText), sLineBreak, ', ', [rfReplaceAll])
    else FAddress.Caption := 'Address no longer found (number ' + IntToStr(Draft.AddressID) + ')';
    FPO.Text := Draft.PONumber;
    FPODate.Text := '';
    if Draft.HasPODate then FPODate.Text := FormatDateTime('yyyy-mm-dd', Draft.PODate);
    FDispatchDate.Text := '';
    if Draft.HasDispatchDate then FDispatchDate.Text := FormatDateTime('yyyy-mm-dd', Draft.DispatchDate);
    // Shown at once so the operator can change it; it is stored with the next edit or save.
    FDateSuggested := (FEditor.State = deEditing) and (Draft.Revision = 0) and not Draft.HasDispatchDate;
    if FDateSuggested then FDispatchDate.Text := FormatDateTime('yyyy-mm-dd', Date);
    FReference.Text := Draft.ReferenceText;
    FNotes.Text := Draft.Notes;
    FLines.Items.BeginUpdate;
    try
      FLines.Clear;
      Selected := -1;
      for Line in Draft.Lines do
      begin
        if IsEqualGUID(Line.LineID, FSelection) then Selected := FLines.Count;
        case Length(Line.Boxes) of
          0: Packing := 'not packed';
          1: Packing := '1 box';
        else
          Packing := IntToStr(Length(Line.Boxes)) + ' boxes';
        end;
        FLines.Items.Add(Line.ProductCode + '  ' + Line.LabelName + '  |  ' + IntToStr(Line.Quantity) +
          ' ' + Line.UnitName + '  |  ' + Packing);
      end;
      if (Selected < 0) and (FLines.Count > 0) then Selected := 0;
      FLines.ItemIndex := Selected;
    finally
      FLines.Items.EndUpdate;
    end;
    FHeaderDirty := False;
    SelectLineClick(nil);
  finally
    FLoading := False;
    UpdateControls;
  end;
end;

procedure TDispatchForm.ReadDeliveryNames;
var
  Draft: TDispatchDraft;
  Criteria: TMasterSearch;
  Customers: TArray<TCustomerMaster>;
  Addresses: TArray<TDeliveryAddressMaster>;
begin
  Draft := FEditor.Draft;
  FDisplayCustomerID := Draft.CustomerID;
  FDisplayAddressID := Draft.AddressID;
  FDisplayCustomerName := '';
  FDisplayAddressText := '';
  // Names are a display aid. Loading a legacy or inactive reference must still
  // leave the committed draft available for the operator to repair.
  try
    Criteria := Default(TMasterSearch);
    if Draft.CustomerID > 0 then
    begin
      Criteria.AfterID := Draft.CustomerID - 1;
      Customers := FService.FindCustomers(Criteria);
      if (Length(Customers) > 0) and (Customers[0].State.Key.ID = Draft.CustomerID) then
        FDisplayCustomerName := Customers[0].Name;
    end;
    if (Draft.CustomerID > 0) and (Draft.AddressID > 0) then
    begin
      Criteria.AfterID := Draft.AddressID - 1;
      Addresses := FService.FindAddresses(Draft.CustomerID, Criteria);
      if (Length(Addresses) > 0) and (Addresses[0].State.Key.ID = Draft.AddressID) then
        FDisplayAddressText := Addresses[0].AddressText;
    end;
  except
    on E: EMastersError do
    begin
      FDisplayCustomerName := '';
      FDisplayAddressText := '';
    end;
  end;
end;

function TDispatchForm.CaptureHeader: Boolean;
var
  Draft: TDispatchDraft;
begin
  Result := False;
  if (FEditor = nil) or (FEditor.State <> deEditing) or (FWorker <> nil) or PendingAffectsEditor then Exit;
  if not FHeaderDirty and not FDateSuggested then Exit(True);
  Draft := FEditor.Draft;
  if not ReadHeader(Draft) then Exit;
  FEditor.UpdateHeader(Draft);
  FHeaderDirty := False;
  FDateSuggested := False;
  Result := True;
end;

function TDispatchForm.ReadHeader(var Draft: TDispatchDraft): Boolean;
begin
  Result := False;
  Draft.PONumber := FPO.Text;
  Draft.ReferenceText := FReference.Text;
  Draft.Notes := FNotes.Text;
  if not TryReadDispatchDate(FPODate.Text, Draft.HasPODate, Draft.PODate) or
     not TryReadDispatchDate(FDispatchDate.Text, Draft.HasDispatchDate, Draft.DispatchDate) then
  begin
    FStatus.Caption := 'Enter dates like 2026-12-31 or 31/12/2026. The PO date can wait until you issue.';
    Exit;
  end;
  Result := True;
end;

function TDispatchForm.ConfirmDiscard: Boolean;
var
  Prompt: string;
begin
  Result := True;
  if (FEditor <> nil) and (FHeaderDirty or FEditor.HasWorkToLose) then
  begin
    Prompt := 'This dispatch has unsaved changes. Discard them?';
    if FEditor.State = deCommitUnknown then
      Prompt := 'It is not confirmed whether the last save reached the database. Leave this draft anyway?';
    Result := MessageDlg(Prompt,
      mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes;
  end;
end;

function TDispatchForm.SelectedLine(out Line: TDispatchDraftLine): Boolean;
var
  Draft: TDispatchDraft;
begin
  Line := Default(TDispatchDraftLine);
  Result := False;
  if FEditor = nil then Exit;
  Draft := FEditor.Draft;
  if (FLines.ItemIndex >= 0) and (FLines.ItemIndex < Length(Draft.Lines)) then
  begin
    Line := Draft.Lines[FLines.ItemIndex];
    Result := True;
  end;
end;

procedure TDispatchForm.ShowForm(Sender: TObject);
var
  RecoveryError: Boolean;
begin
  OnShow := nil;
  RecoveryError := False;
  RunRequest('Connecting...',
    procedure
    begin
      FService := FFactory();
      FWorkflow := FWorkflowFactory();
      if Assigned(FIssueFactory) then FIssues := FIssueFactory(FService);
      FEditor := TDispatchEditor.Create(FService);
      FEditor.StartNew(False);
      if FCanTransition then
        try
          FHasPendingTransition := FWorkflow.TryPending(FPendingTransition);
        except
          on E: EDispatchDraftError do
          begin
            RecoveryError := True;
            FCanTransition := False;
          end;
        end;
    end,
    procedure
    begin
      RefreshView;
      if RecoveryError then FStatus.Caption := 'Cancelling and closing dispatches is not available: the record of unfinished actions could not be read. You can still edit drafts.'
      else if FHasPendingTransition then FStatus.Caption := 'An earlier cancel or close was not confirmed. Press Check pending action.';
    end,
    procedure(Unknown: Boolean)
    begin
      // Without an editor nothing on this form can work.
      FStatus.Caption := 'Dispatch could not be opened. Check the profile and the database connection, ' +
        'then close this window and start it again.';
    end);
end;

procedure TDispatchForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := (FWorker = nil) and ConfirmDiscard;
  if CanClose and FHasPendingTransition then
    CanClose := MessageDlg('It is not confirmed whether the last cancel or close of a dispatch worked. ' +
      'It is remembered, and you can check it with Check pending action when you return. Close?', mtWarning,
      [mbYes, mbNo], 0, mbNo) = mrYes;
  if CanClose and FHasPendingIssue then
    CanClose := MessageDlg('It is not confirmed whether ' + FPendingIssueNumber + ' was issued. ' +
      'If you close now, look up its state in the dispatch list before doing anything else with it. Close?',
      mtWarning, [mbYes, mbNo], 0, mbNo) = mrYes;
end;

procedure TDispatchForm.FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = Ord('S')) and (ssCtrl in Shift) then
  begin
    Key := 0;
    SaveClick(nil);
  end;
end;

procedure TDispatchForm.HeaderChanged(Sender: TObject);
begin
  if FLoading then Exit;
  FHeaderDirty := True;
  ShowProgress;
end;

procedure TDispatchForm.NewClick(Sender: TObject);
begin
  if (FWorker <> nil) or (FEditor = nil) or not ConfirmDiscard then Exit;
  FEditor.StartNew(True);
  FSelection := TGUID.Empty;
  RefreshView;
end;

procedure TDispatchForm.OpenDraftByID(const ID: TGUID);
var
  RequestedID: TGUID;
  Found: Boolean;
begin
  if not ConfirmDiscard then Exit;
  RequestedID := ID;
  if FHasPendingIssue and IsEqualGUID(RequestedID, FPendingIssue.DraftID) then
  begin
    FStatus.Caption := 'Press Check pending action to see whether this dispatch was issued.';
    Exit;
  end;
  if FHasPendingTransition and IsEqualGUID(RequestedID, FPendingTransition.DraftID) then
  begin
    FStatus.Caption := 'Press Check pending action before opening this dispatch.';
    Exit;
  end;
  RunRequest('Opening...',
    procedure begin Found := FEditor.TryOpen(RequestedID, True); if Found then ReadDeliveryNames; end,
    procedure
    begin
      if Found then RefreshView
      else FStatus.Caption := 'This dispatch no longer exists or is no longer a draft.';
    end);
end;

procedure TDispatchForm.ReloadClick(Sender: TObject);
var
  Found: Boolean;
begin
  if (FWorker <> nil) or (FEditor = nil) or PendingAffectsEditor or not ConfirmDiscard then Exit;
  RunRequest('Reloading...',
    procedure begin Found := FEditor.TryReload(True); if Found then ReadDeliveryNames; end,
    procedure
    begin
      if Found then RefreshView
      else FStatus.Caption := 'This draft no longer exists or can no longer be edited.';
    end);
end;

procedure TDispatchForm.SaveClick(Sender: TObject);
begin
  if not CaptureHeader then Exit;
  RunRequest('Saving...',
    procedure begin FEditor.Save; end,
    procedure begin RefreshView; FStatus.Caption := FEditor.Draft.DispatchNumber + ' saved.'; end);
end;

procedure TDispatchForm.CorrectDraftByID(const ID: TGUID);
var
  SourceID: TGUID;
  Reason: string;
begin
  SourceID := ID;
  if FHasPendingTransition and IsEqualGUID(SourceID, FPendingTransition.DraftID) then
  begin
    FStatus.Caption := 'Press Check pending action before correcting this dispatch.';
    Exit;
  end;
  Reason := '';
  if not InputQuery('Correct issued dispatch', 'Why is it corrected?', Reason) or not ConfirmDiscard then Exit;
  // The operation will retain its new UUID if the commit cannot be confirmed.
  RunRequest('Creating correction draft...',
    procedure begin FEditor.CreateCorrection(SourceID, Reason, True); ReadDeliveryNames; end,
    procedure begin RefreshView; FStatus.Caption := 'Correction draft created.'; end);
end;

function TDispatchForm.PendingAffectsEditor: Boolean;
var
  Draft: TDispatchDraft;
begin
  Result := False;
  if (FEditor = nil) or not (FHasPendingTransition or FHasPendingIssue) then Exit;
  Draft := FEditor.Draft;
  Result := (FHasPendingTransition and IsEqualGUID(Draft.DraftID, FPendingTransition.DraftID)) or
    (FHasPendingIssue and IsEqualGUID(Draft.DraftID, FPendingIssue.DraftID));
end;

procedure TDispatchForm.BrowseClick(Sender: TObject);
var
  Dialog: TDispatchListForm;
  Row: TDispatchListRow;
  Action: TDispatchListAction;
begin
  if (FWorker <> nil) or (FWorkflow = nil) then Exit;
  Dialog := TDispatchListForm.CreateForWorkflow(FWorkflow,
    FCanTransition and not FHasPendingTransition and not FHasPendingIssue);
  Dialog.OnPrintCenter := FOpenPrintCenter;
  try
    if Dialog.ShowModal <> mrOk then Exit;
    Row := Dialog.Selected;
    Action := Dialog.Action;
  finally
    Dialog.Free;
  end;
  case Action of
    dlaOpen: OpenDraftByID(Row.DraftID);
    dlaCorrect: CorrectDraftByID(Row.DraftID);
    dlaCancel: TransitionRow(Row, dtCancel);
    dlaClose: TransitionRow(Row, dtClose);
    dlaPreview: PreviewIssued(Row.DraftID);
    dlaPrintCenter:
      if Assigned(FOpenPrintCenter) then FOpenPrintCenter(Row.DraftID)
      else FStatus.Caption := 'Print Center is not available.';
  end;
end;

procedure TDispatchForm.ShowSlip(Session: TSlipPreviewSession; InitialBox: Integer);
var
  Dialog: TSlipPreviewForm;
begin
  try
    Dialog := TSlipPreviewForm.CreateForSession(Session, InitialBox);
    try
      Dialog.ShowModal;
    finally
      Dialog.Free;
    end;
  finally
    Session.Free;
  end;
end;

procedure TDispatchForm.PrintCenterClick(Sender: TObject);
begin
  if (FEditor = nil) or not Assigned(FOpenPrintCenter) then
  begin
    FStatus.Caption := 'Print Center is not available.';
    Exit;
  end;
  if (FEditor.State = deNoDraft) and not IsEqualGUID(FLastIssued, TGUID.Empty) then
    FOpenPrintCenter(FLastIssued)
  else if FEditor.Draft.Revision = 0 then // Never saved: there is nothing to open.
    FOpenPrintCenter(TGUID.Empty)
  else
    FOpenPrintCenter(FEditor.Draft.DraftID);
end;

procedure TDispatchForm.IssueClick(Sender: TObject);
var
  Draft: TDispatchDraft;
  Contexts: TArray<TDispatchIssueContext>;
begin
  if not FIssue.Enabled then Exit;
  Draft := FEditor.Draft;
  if FHeaderDirty or FEditor.Dirty or (Draft.Revision = 0) then
  begin
    FStatus.Caption := 'Save the draft before issuing it.';
    Exit;
  end;
  if (Trim(Draft.PONumber) = '') or not Draft.HasPODate then
  begin
    FStatus.Caption := 'Enter the PO number and PO date and save the draft before issuing.';
    Exit;
  end;
  RunRequest('Looking for approved label setups...',
    procedure
    begin
      Draft := FEditor.PackedDraftForIssue;
      Contexts := FIssues.Contexts;
    end,
    procedure
    var
      Choices: TArray<string>;
      Index: Integer;
    begin
      if Length(Contexts) = 0 then
      begin
        FStatus.Caption := 'This dispatch cannot be issued yet: no label setup (logo, template and label size) has been approved.';
        Exit;
      end;
      Index := 0;
      if Length(Contexts) > 1 then
      begin
        SetLength(Choices, Length(Contexts));
        for Index := 0 to High(Contexts) do Choices[Index] := Contexts[Index].Description;
        Index := ChooseRow('Choose the label setup', Choices);
      end;
      if Index >= 0 then PrepareIssue(Draft, Contexts[Index]);
    end);
end;

procedure TDispatchForm.PrepareIssue(const Draft: TDispatchDraft; const Context: TDispatchIssueContext);
var
  Saved: TDispatchDraft;
  Setup: TDispatchIssueContext;
  Review: TDispatchIssueReview;
begin
  Saved := Draft;
  Setup := Context;
  RunRequest('Preparing the final labels...',
    procedure begin Review := FIssues.Prepare(Saved, Setup.ContextID); end,
    procedure begin ReviewIssue(Review, Setup); end);
end;

procedure TDispatchForm.ReviewIssue(const Review: TDispatchIssueReview; const Context: TDispatchIssueContext);
var
  Session: TSlipPreviewSession;
  Dialog: TSlipPreviewForm;
  Accepted: Boolean;
begin
  Session := TSlipPreviewSession.CreateForIssue(Review, FIssues.ProofFactory,
    Format('Final labels for %s. Label setup: %s', [Review.DispatchNumber, Context.Description]));
  try
    Dialog := TSlipPreviewForm.CreateForApproval(Session, saIssue);
    try
      Accepted := Dialog.ShowModal = mrOk;
    finally
      Dialog.Free;
    end;
  finally
    Session.Free;
  end;
  if not Accepted or (MessageDlg(Format('Issue %s with %d label(s)?' + sLineBreak + sLineBreak +
      'The dispatch and its labels can no longer be edited; a later change needs a correction. ' +
      'Nothing is printed now.', [Review.DispatchNumber, Length(Review.Labels)]),
      mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes) then
  begin
    FStatus.Caption := 'Not issued. ' + Review.DispatchNumber + ' is still a draft.';
    Exit;
  end;
  CommitIssue(Review);
end;

procedure TDispatchForm.CommitIssue(const Review: TDispatchIssueReview);
var
  Approved: TDispatchIssueReview;
  Receipt: TDispatchIssueReceipt;
begin
  Approved := Review;
  RunRequest('Issuing ' + Approved.DispatchNumber + '...',
    procedure begin Receipt := FIssues.Issue(Approved); end,
    procedure begin FinishIssue(Approved.Request, Approved.DispatchNumber, Receipt.LabelCount); end,
    procedure(Unknown: Boolean)
    begin
      if not Unknown then Exit;
      FHasPendingIssue := True;
      FPendingIssue := Approved.Request;
      FPendingIssueNumber := Approved.DispatchNumber;
      FStatus.Caption := 'The connection was lost while issuing ' + Approved.DispatchNumber +
        '. Press Check pending action to see whether it was issued.';
    end);
end;

procedure TDispatchForm.FinishIssue(const Request: TDispatchIssueRequest; const Number: string;
  LabelCount: Int64);
begin
  FHasPendingIssue := False;
  FLastIssued := Request.DraftID;
  FEditor.ReconcileLifecycle(Request.DraftID, 0, False);
  RefreshView;
  FStatus.Caption := Format('%s issued with %d label(s). Nothing has been printed.', [Number, LabelCount]);
end;

procedure TDispatchForm.ResolveIssue;
var
  Request: TDispatchIssueRequest;
  Receipt: TDispatchIssueReceipt;
  Found: Boolean;
begin
  Request := FPendingIssue;
  RunRequest('Checking whether ' + FPendingIssueNumber + ' was issued...',
    procedure begin Found := FIssues.TryResolve(Request, Receipt); end,
    procedure
    begin
      if Found then
      begin
        FinishIssue(Request, FPendingIssueNumber, Receipt.LabelCount);
        Exit;
      end;
      // A dispatch can be issued only once, so a new attempt cannot duplicate it.
      FHasPendingIssue := False;
      FStatus.Caption := FPendingIssueNumber + ' was not issued and is still a draft. Reload it before trying again.';
    end);
end;

procedure TDispatchForm.PreviewClick(Sender: TObject);
var
  Draft: TDispatchDraft;
  Line: TDispatchDraftLine;
  Data: TSlipPreviewData;
  CustomerName, AddressText: string;
  InitialBox: Integer;
begin
  if not FPreview.Enabled or not SelectedLine(Line) then Exit;
  Draft := FEditor.Draft;
  if (FHeaderDirty or FDateSuggested) and not ReadHeader(Draft) then Exit;
  if (FDisplayCustomerID <> Draft.CustomerID) or (FDisplayAddressID <> Draft.AddressID) then
  begin
    FStatus.Caption := 'Choose the customer and delivery address first.';
    Exit;
  end;
  CustomerName := FDisplayCustomerName;
  AddressText := FDisplayAddressText;
  InitialBox := Max(0, FBoxes.ItemIndex);
  RunRequest('Preparing draft preview...',
    procedure
    begin
      FService.ValidatePacking(Line.Quantity, Line.Boxes, Line.PartialRollConfirmed);
      Data := SyntheticDraftPreview(Draft, Line.LineID, CustomerName, AddressText);
    end,
    procedure
    begin
      ShowSlip(TSlipPreviewSession.Create(Data, FProofFactory), InitialBox);
    end,
    procedure(Unknown: Boolean)
    begin
      // Keep any unsaved header fields after a preview validation error.
    end);
end;

procedure TDispatchForm.PreviewIssued(const DispatchID: TGUID);
var
  ID: TGUID;
  Items: TArray<TIssuedSlipItem>;
begin
  if FIssuedSlipReader = nil then Exit;
  ID := DispatchID;
  RunRequest('Loading issued items...',
    procedure
    begin
      Items := FIssuedSlipReader.ListItems(ID);
    end,
    procedure
    var
      Labels: TArray<string>;
      Index, Selected: Integer;
    begin
      if Length(Items) = 0 then
      begin
        FStatus.Caption := 'No issued labels are available for this dispatch.';
        Exit;
      end;
      SetLength(Labels, Length(Items));
      for Index := 0 to High(Items) do
        Labels[Index] := Format('Item %d - %d boxes', [Items[Index].LineNumber, Items[Index].BoxCount]);
      Selected := 0;
      if Length(Items) > 1 then Selected := ChooseRow('Choose issued item', Labels);
      if Selected >= 0 then
        try
          ShowSlip(TSlipPreviewSession.CreateIssued(FIssuedSlipReader, ID, Items[Selected]), 0);
        except
          on E: EFixedSlipError do FStatus.Caption := E.Message;
        end;
    end,
    procedure(Unknown: Boolean)
    begin
      // The dispatch editor and any unsaved header values remain as entered.
    end);
end;

procedure TDispatchForm.TransitionRow(const Row: TDispatchListRow; Action: TDispatchTransitionAction);
var
  Reason, Prompt: string;
  Request: TDispatchTransitionRequest;
  Recovered: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
  Draft: TDispatchDraft;
  RecoveryFound: Boolean;
begin
  if not FCanTransition or FHasPendingTransition or FHasPendingIssue or (FWorkflow = nil) or (FWorker <> nil) then Exit;
  Draft := FEditor.Draft;
  if IsEqualGUID(Draft.DraftID, Row.DraftID) and not ConfirmDiscard then Exit;
  Reason := '';
  if Action = dtCancel then
  begin
    if not InputQuery('Cancel dispatch ' + Row.DispatchNumber, 'Why is it cancelled?', Reason) then Exit;
    Prompt := 'Cancel ' + Row.DispatchNumber + '? It stays in the list as cancelled.';
  end
  else Prompt := 'Close issued dispatch ' + Row.DispatchNumber + '?';
  try
    Request := FWorkflow.Prepare(Row, Action, Reason);
  except
    on E: EDispatchDraftError do
    begin
      FStatus.Caption := E.Message;
      Exit;
    end;
  end;
  if MessageDlg(Prompt, mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  FPendingTransition := Request;
  RecoveryFound := False;
  RunRequest('Working...',
    procedure
    begin
      try
        Receipt := FWorkflow.Apply(Request);
      except
        try
          RecoveryFound := FWorkflow.TryPending(Recovered);
        except
          RecoveryFound := False;
        end;
        raise;
      end;
    end,
    procedure begin FinishTransition(Request, Receipt); end,
    procedure(Unknown: Boolean)
    begin
      FHasPendingTransition := Unknown or RecoveryFound;
      if RecoveryFound then FPendingTransition := Recovered;
      if FHasPendingTransition then
        FStatus.Caption := 'It is not certain that the last action worked. Press Check pending action.';
    end);
end;

procedure TDispatchForm.ReconcileClick(Sender: TObject);
var
  Request: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
begin
  if FWorker <> nil then Exit;
  if FHasPendingIssue then
  begin
    ResolveIssue;
    Exit;
  end;
  if not FHasPendingTransition then Exit;
  Request := FPendingTransition;
  RunRequest('Checking the last action...',
    procedure begin Receipt := FWorkflow.Resolve(Request); end,
    procedure begin FinishTransition(Request, Receipt); end,
    procedure(Unknown: Boolean)
    begin
      FStatus.Caption := 'It is still not certain that the last action worked. Try Check pending action again.';
    end);
end;

procedure TDispatchForm.FinishTransition(const Request: TDispatchTransitionRequest;
  const Receipt: TDispatchTransitionResult);
var
  Draft: TDispatchDraft;
  SameDraft: Boolean;
begin
  Draft := FEditor.Draft;
  SameDraft := IsEqualGUID(Draft.DraftID, Request.DraftID);
  FHasPendingTransition := False;
  FEditor.ReconcileLifecycle(Request.DraftID, Receipt.Revision, Receipt.State = dsDraft);
  if SameDraft and (Receipt.State <> dsDraft) then RefreshView;
  if Receipt.Committed then
    FStatus.Caption := 'Done. The dispatch is now ' + LowerCase(DispatchStateCode(Receipt.State)) + '.'
  else
    FStatus.Caption := 'The action did not take effect. The dispatch is still ' +
      LowerCase(DispatchStateCode(Receipt.State)) + '. Open the list again before another action.';
end;

function SearchFor(const Term: string): TMasterSearch;
begin
  Result := Default(TMasterSearch);
  Result.Term := Term;
end;

procedure TDispatchForm.CustomerClick(Sender: TObject);
var
  Rows: TArray<TCustomerMaster>;
  Index: Integer;
  Draft: TDispatchDraft;
begin
  if not CaptureHeader then Exit;
  Index := SearchRow('Choose the customer', 'Name or code',
    function(const Term: string): TArray<string>
    var
      Row: Integer;
    begin
      Rows := FService.FindCustomers(SearchFor(Term));
      SetLength(Result, Length(Rows));
      for Row := 0 to High(Rows) do Result[Row] := Rows[Row].Code + ' - ' + Rows[Row].Name;
    end);
  if Index < 0 then Exit;
  Draft := FEditor.Draft;
  if Draft.CustomerID <> Rows[Index].State.Key.ID then Draft.AddressID := 0;
  Draft.CustomerID := Rows[Index].State.Key.ID;
  FEditor.UpdateHeader(Draft);
  FDisplayCustomerID := Draft.CustomerID;
  FDisplayCustomerName := Rows[Index].Name;
  RefreshView;
  if Draft.AddressID = 0 then ChooseOnlyAddress;
end;

procedure TDispatchForm.ChooseOnlyAddress;
var
  Rows: TArray<TDeliveryAddressMaster>;
  CustomerID: Int64;
begin
  CustomerID := FEditor.Draft.CustomerID;
  RunRequest('Reading the delivery addresses...',
    procedure begin Rows := FService.FindAddresses(CustomerID, SearchFor('')); end,
    procedure
    begin
      if Length(Rows) = 0 then
        FStatus.Caption := 'This customer has no active delivery address. Add one in Masters.'
      else if Length(Rows) = 1 then
      begin
        SetAddress(Rows[0]);
        FStatus.Caption := 'The customer''s only address was filled in.';
      end
      else AddressClick(nil);
    end);
end;

procedure TDispatchForm.SetAddress(const Address: TDeliveryAddressMaster);
var
  Draft: TDispatchDraft;
begin
  Draft := FEditor.Draft;
  Draft.AddressID := Address.State.Key.ID;
  FEditor.UpdateHeader(Draft);
  FDisplayAddressID := Draft.AddressID;
  FDisplayAddressText := Address.AddressText;
  RefreshView;
end;

procedure TDispatchForm.AddressClick(Sender: TObject);
var
  Rows: TArray<TDeliveryAddressMaster>;
  CustomerID: Int64;
  Index: Integer;
begin
  if not CaptureHeader then Exit;
  CustomerID := FEditor.Draft.CustomerID;
  if CustomerID <= 0 then
  begin
    FStatus.Caption := 'Choose the customer first.';
    Exit;
  end;
  Index := SearchRow('Choose the delivery address', 'Any part of the address',
    function(const Term: string): TArray<string>
    var
      Row: Integer;
    begin
      Rows := FService.FindAddresses(CustomerID, SearchFor(Term));
      SetLength(Result, Length(Rows));
      for Row := 0 to High(Rows) do Result[Row] := Rows[Row].AddressText;
    end);
  if Index >= 0 then SetAddress(Rows[Index]);
end;

procedure TDispatchForm.AddProductClick(Sender: TObject);
var
  Rows: TArray<TProductMaster>;
  Index: Integer;
  ProductID, Quantity: Int64;
  NewID: TGUID;
begin
  if not CaptureHeader then Exit;
  Index := SearchRowWithQuantity('Add a product', 'Product code or label name', 'Total quantity',
    function(const Term: string): TArray<string>
    var
      Row: Integer;
    begin
      Rows := FService.FindProducts(SearchFor(Term));
      SetLength(Result, Length(Rows));
      for Row := 0 to High(Rows) do Result[Row] := Rows[Row].Code + ' - ' + Rows[Row].LabelName;
    end, Quantity);
  if Index < 0 then Exit;
  ProductID := Rows[Index].State.Key.ID;
  RunRequest('Adding product...',
    procedure begin NewID := FEditor.AddLine(ProductID, Quantity); end,
    procedure begin FSelection := NewID; RefreshView; end);
end;

procedure TDispatchForm.ChangeQuantityClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
  Quantity: Int64;
begin
  if not CaptureHeader or not SelectedLine(Line) or
     not AskPositive('Change quantity', 'New total quantity', Quantity, Line.Quantity) then Exit;
  if (Quantity <> Line.Quantity) and (Length(Line.Boxes) > 0) and
     (MessageDlg('The boxes of this product will be cleared and must be packed again. Continue?', mtConfirmation,
       [mbYes, mbNo], 0, mbNo) <> mrYes) then Exit;
  RunRequest('Changing line quantity...',
    procedure begin FEditor.ChangeLine(Line.LineID, Line.ProductID, Quantity, True); end,
    procedure begin RefreshView; end);
end;

procedure TDispatchForm.RemoveClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
begin
  if not CaptureHeader or not SelectedLine(Line) then Exit;
  if MessageDlg('Remove ' + Line.ProductCode + ' and its boxes from this dispatch?', mtConfirmation,
      [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  FEditor.RemoveLine(Line.LineID, True);
  FSelection := TGUID.Empty;
  RefreshView;
end;

procedure TDispatchForm.MoveUpClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
begin
  if not CaptureHeader or not SelectedLine(Line) or (FLines.ItemIndex <= 0) then Exit;
  FEditor.MoveLine(Line.LineID, FLines.ItemIndex - 1);
  RefreshView;
end;

procedure TDispatchForm.MoveDownClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
begin
  if not CaptureHeader or not SelectedLine(Line) or (FLines.ItemIndex >= FLines.Count - 1) then Exit;
  FEditor.MoveLine(Line.LineID, FLines.ItemIndex + 1);
  RefreshView;
end;

function PackingTitle(const Line: TDispatchDraftLine): string;
begin
  Result := Format('%s, %d %s', [Line.ProductCode, Line.Quantity, Line.UnitName]);
end;

procedure TDispatchForm.GenerateClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
  Profile: TPackingProfileMaster;
begin
  if not CaptureHeader or not SelectedLine(Line) then Exit;
  RunRequest('Reading the product''s packing profile...',
    procedure
    begin
      // Only a suggestion: without it the operator types the numbers.
      try
        FService.TryFindPackingDefault(Line.ProductID, Profile);
      except
        on E: EMastersError do Profile := Default(TPackingProfileMaster);
      end;
    end,
    procedure begin GenerateFor(Line, Profile); end);
end;

procedure TDispatchForm.GenerateFor(const Line: TDispatchDraftLine; const Profile: TPackingProfileMaster);
var
  Units, Rolls: Int64;
  Partial: Boolean;
begin
  if not AskUniformPacking(PackingTitle(Line), Line.Quantity, Profile.UnitsPerRoll, Profile.RollsPerBox,
      Length(Line.Boxes) > 0, FService.Limits.Packing, Units, Rolls, Partial) then Exit;
  try
    FEditor.GeneratePacking(Line.LineID, Units, Rolls, True, Partial);
    RefreshView;
    FStatus.Caption := 'Packed.';
  except
    on E: EPackingValidation do FStatus.Caption := E.Message;
    on E: EDispatchDraftInvalid do FStatus.Caption := E.Message;
  end;
end;

procedure TDispatchForm.ManualClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
  Boxes: TArray<TPackingBox>;
  Partial: Boolean;
begin
  if not CaptureHeader or not SelectedLine(Line) then Exit;
  Boxes := Line.Boxes;
  if not EditPackingByHand(PackingTitle(Line), Line.Quantity, FService.Limits.Packing, Boxes, Partial) then Exit;
  try
    FEditor.SetManualPacking(Line.LineID, Boxes, True, Partial);
    RefreshView;
    FStatus.Caption := 'Packed.';
  except
    on E: EPackingValidation do FStatus.Caption := E.Message;
    on E: EDispatchDraftInvalid do FStatus.Caption := E.Message;
  end;
end;

procedure TDispatchForm.SelectLineClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
  Box: TPackingBox;
begin
  FBoxes.Clear;
  if not SelectedLine(Line) then Exit;
  FSelection := Line.LineID;
  for Box in Line.Boxes do
    if Length(Box.Components) > 0 then
      FBoxes.Items.Add('Box ' + FormatBoxNumber(Box.Number) + '  |  ' + IntToStr(Box.Quantity) + '  |  ' + FormatPackingText(Box))
    else
      FBoxes.Items.Add('Box ' + FormatBoxNumber(Box.Number) + '  |  needs packing again');
  UpdateControls;
end;

end.

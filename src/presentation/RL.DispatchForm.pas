unit RL.DispatchForm;

interface

uses
  System.Classes, System.SysUtils, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls,
  Vcl.ExtCtrls, RL.DispatchDrafts, RL.DispatchEditor, RL.DispatchWorkflow, RL.SlipRender, RL.SlipPreviewData,
  RL.DispatchIssue, RL.DispatchIssueReview;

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
    FStatus, FNumber, FCustomer, FAddress: TLabel;
    FUUID, FPO, FPODate, FDispatchDate, FReference: TEdit;
    FNotes: TMemo;
    FLines, FBoxes: TListBox;
    FEditButtons: TArray<TButton>;
    FLoading, FHeaderDirty: Boolean;
    FSelection: TGUID;
    FDisplayCustomerID, FDisplayAddressID: Int64;
    FDisplayCustomerName, FDisplayAddressText: string;
    FSave, FReload, FReconcile, FPreview, FPrintCenter, FIssue: TButton;
    FIssueFactory: TFunc<TDispatchDraftService, TDispatchIssueReviewService>;
    FIssues: TDispatchIssueReviewService;
    FHasPendingIssue: Boolean;
    FPendingIssue: TDispatchIssueRequest;
    FPendingIssueNumber: string;
    FLastIssued: TGUID;
    FOpenPrintCenter: TProc<TGUID>;
    FCanTransition, FHasPendingTransition: Boolean;
    FPendingTransition: TDispatchTransitionRequest;
    function Px(Value: Integer): Integer;
    function AddLabel(const Caption: string; X, Y: Integer): TLabel;
    function AddEdit(const Caption: string; X, Y, EditWidth: Integer): TEdit;
    function AddButton(const Caption: string; X, Y, ButtonWidth: Integer;
      Handler: TNotifyEvent; Editing: Boolean = False): TButton;
    procedure RunRequest(const Caption: string; Work, Success: TProc;
      FailureHandler: TProc<Boolean> = nil);
    procedure CheckWorker(Sender: TObject);
    procedure RefreshView;
    procedure ReadDeliveryNames;
    procedure UpdateControls;
    function CaptureHeader: Boolean;
    function ReadHeader(var Draft: TDispatchDraft): Boolean;
    function ConfirmDiscard: Boolean;
    function SelectedLine(out Line: TDispatchDraftLine): Boolean;
    procedure ShowForm(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure HeaderChanged(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure ReloadClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure CorrectClick(Sender: TObject);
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
    procedure ManualClick(Sender: TObject);
    procedure PreviewClick(Sender: TObject);
    procedure PrintCenterClick(Sender: TObject);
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
    // Without a factory the form cannot issue.
    procedure SetIssueFactory(const Factory: TFunc<TDispatchDraftService, TDispatchIssueReviewService>);
  end;

implementation

uses
  Winapi.Windows, System.UITypes, System.Math, System.Types, Vcl.Dialogs,
  RL.Masters, RL.PackingPlanner, RL.DispatchListForm, RL.FixedSlipModel, RL.SlipPreviewForm;

function AskPositive(const Title, Prompt: string; out Value: Int64): Boolean;
var
  Input: string;
begin
  // Ask again after a typing error; giving up would discard a half-entered packing plan.
  Input := '';
  repeat
    Result := InputQuery(Title, Prompt, Input);
    if not Result or (TryStrToInt64(Trim(Input), Value) and (Value > 0)) then Exit;
    MessageDlg('Enter a positive whole number.', mtError, [mbOK], 0);
  until False;
end;

function ChooseRow(const Title: string; const Rows: TArray<string>): Integer;
var
  Dialog: TForm;
  List: TListBox;
  Buttons: TPanel;
  Accept, Cancel: TButton;
  Row: string;

  function Px(Value: Integer): Integer;
  begin
    Result := MulDiv(Value, Dialog.CurrentPPI, 96);
  end;

begin
  Result := -1;
  if Length(Rows) = 0 then
  begin
    MessageDlg('No matching active records. Refine the search.', mtInformation, [mbOK], 0);
    Exit;
  end;
  Dialog := TForm.CreateNew(nil);
  try
    Dialog.Caption := Title;
    Dialog.Position := poMainFormCenter;
    Dialog.Width := Px(640);
    Dialog.Height := Px(420);
    Dialog.BorderStyle := bsSizeable;
    List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    List.Align := alClient;
    for Row in Rows do
      List.Items.Add(StringReplace(AdjustLineBreaks(Row), sLineBreak, ', ', [rfReplaceAll]));
    List.ItemIndex := 0;
    Buttons := TPanel.Create(Dialog);
    Buttons.Parent := Dialog;
    Buttons.Align := alBottom;
    Buttons.Height := Px(44);
    Accept := TButton.Create(Dialog);
    Accept.Parent := Buttons;
    Accept.SetBounds(Px(12), Px(8), Px(100), Px(28));
    Accept.Caption := 'Choose';
    Accept.ModalResult := mrOk;
    Accept.Default := True;
    Cancel := TButton.Create(Dialog);
    Cancel.Parent := Buttons;
    Cancel.SetBounds(Px(122), Px(8), Px(100), Px(28));
    Cancel.Caption := 'Cancel';
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    if Dialog.ShowModal = mrOk then
      Result := List.ItemIndex;
  finally
    Dialog.Free;
  end;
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
  Caption := 'Radhe Labels - Dispatch drafts';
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
  FUUID := AddEdit('Draft UUID', 12, 8, 258);
  FUUID.OnChange := nil;
  AddButton('&Open', 280, 27, 72, OpenClick);
  AddButton('&New', 360, 27, 70, NewClick);
  FReload := AddButton('&Reload', 438, 27, 78, ReloadClick);
  FSave := AddButton('Sa&ve draft', 524, 27, 100, SaveClick, True);
  AddButton('Correct issued', 632, 27, 116, CorrectClick);
  AddButton('Dispatch &list', 756, 27, 110, BrowseClick);
  FReconcile := AddButton('Resolve action', 874, 27, 114, ReconcileClick);
  FPrintCenter := AddButton('Print Center', 994, 27, 84, PrintCenterClick);
  FNumber := AddLabel('Dispatch number assigned on save', 12, 68);
  FNumber.ShowAccelChar := False;
  AddButton('Find customer', 12, 100, 126, CustomerClick, True);
  FCustomer := AddLabel('No customer selected', 150, 106);
  FCustomer.ShowAccelChar := False;
  AddButton('Find address', 12, 136, 126, AddressClick, True);
  FAddress := AddLabel('No address selected', 150, 142);
  FAddress.ShowAccelChar := False;
  FAddress.AutoSize := False;
  FAddress.WordWrap := True;
  FAddress.SetBounds(Px(150), Px(140), Px(838), Px(34));
  FPO := AddEdit('PO number', 12, 178, 220);
  FPO.MaxLength := 100;
  FPODate := AddEdit('PO date (yyyy-mm-dd)', 244, 178, 170);
  FDispatchDate := AddEdit('Dispatch date (yyyy-mm-dd)', 426, 178, 180);
  FReference := AddEdit('Reference', 618, 178, 370);
  FReference.MaxLength := 500;
  AddLabel('Notes', 12, 232);
  FNotes := TMemo.Create(Self);
  FNotes.Parent := FBody;
  FNotes.SetBounds(Px(12), Px(251), Px(976), Px(58));
  FNotes.MaxLength := 2000;
  FNotes.OnChange := HeaderChanged;
  AddLabel('Item lines', 12, 323);
  AddLabel('Boxes and packing', 510, 323);
  FLines := TListBox.Create(Self);
  FLines.Parent := FBody;
  FLines.SetBounds(Px(12), Px(344), Px(484), Px(245));
  FLines.OnClick := SelectLineClick;
  FBoxes := TListBox.Create(Self);
  FBoxes.Parent := FBody;
  FBoxes.SetBounds(Px(510), Px(344), Px(478), Px(245));
  AddButton('Add product', 12, 600, 108, AddProductClick, True);
  AddButton('Quantity', 128, 600, 92, ChangeQuantityClick, True);
  AddButton('Remove', 228, 600, 78, RemoveClick, True);
  AddButton('Up', 314, 600, 66, MoveUpClick, True);
  AddButton('Down', 388, 600, 78, MoveDownClick, True);
  AddButton('Generate packing', 510, 600, 145, GenerateClick, True);
  AddButton('Manual packing', 663, 600, 136, ManualClick, True);
  FPreview := AddButton('Preview slip', 807, 600, 122, PreviewClick);
  FIssue := AddButton('Issue dispatch...', 937, 600, 141, IssueClick);
  FIssue.Enabled := False;
  FIssue.Visible := False;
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
end;

procedure TDispatchForm.UpdateControls;
var
  Button: TButton;
  Editing: Boolean;
begin
  FBody.Enabled := (FWorker = nil) and (FEditor <> nil);
  Editing := FBody.Enabled and (FEditor.State = deEditing) and not PendingAffectsEditor;
  for Button in FEditButtons do Button.Enabled := Editing;
  FPO.ReadOnly := not Editing;
  FPODate.ReadOnly := not Editing;
  FDispatchDate.ReadOnly := not Editing;
  FReference.ReadOnly := not Editing;
  FNotes.ReadOnly := not Editing;
  FReload.Enabled := FBody.Enabled and (FEditor.State <> deNoDraft) and not PendingAffectsEditor;
  FReconcile.Enabled := FBody.Enabled and (FHasPendingTransition or FHasPendingIssue);
  FIssue.Enabled := Editing and (FIssues <> nil) and not FHasPendingIssue;
  FPreview.Enabled := Editing and (FProofFactory <> nil) and (FLines.ItemIndex >= 0);
  FPrintCenter.Enabled := FWorker = nil;
end;

procedure TDispatchForm.RefreshView;
var
  Draft: TDispatchDraft;
  Line: TDispatchDraftLine;
  Selected: Integer;
begin
  if FEditor = nil then Exit;
  Draft := FEditor.Draft;
  FLoading := True;
  try
    FUUID.Text := GUIDToString(Draft.DraftID);
    if FEditor.State = deNoDraft then FNumber.Caption := 'Choose a draft from the dispatch list or create a new one'
    else if Draft.DispatchNumber = '' then FNumber.Caption := 'Dispatch number assigned on save'
    else FNumber.Caption := Draft.DispatchNumber + '  |  Revision ' + IntToStr(Draft.Revision);
    if not IsEqualGUID(Draft.SupersedesDraftID, TGUID.Empty) then
      FNumber.Caption := FNumber.Caption + '  |  Correction of ' + GUIDToString(Draft.SupersedesDraftID) +
        '  |  ' + Draft.CorrectionReason;
    if Draft.CustomerID = 0 then FCustomer.Caption := 'No customer selected'
    else if (Draft.CustomerID = FDisplayCustomerID) and (FDisplayCustomerName <> '') then
      FCustomer.Caption := FDisplayCustomerName
    else FCustomer.Caption := 'Customer ID ' + IntToStr(Draft.CustomerID);
    if Draft.AddressID = 0 then FAddress.Caption := 'No address selected'
    else if (Draft.AddressID = FDisplayAddressID) and (FDisplayAddressText <> '') then
      FAddress.Caption := StringReplace(AdjustLineBreaks(FDisplayAddressText), sLineBreak, ', ', [rfReplaceAll])
    else FAddress.Caption := 'Delivery ID ' + IntToStr(Draft.AddressID);
    FPO.Text := Draft.PONumber;
    FPODate.Text := '';
    if Draft.HasPODate then FPODate.Text := FormatDateTime('yyyy-mm-dd', Draft.PODate);
    FDispatchDate.Text := '';
    if Draft.HasDispatchDate then FDispatchDate.Text := FormatDateTime('yyyy-mm-dd', Draft.DispatchDate);
    FReference.Text := Draft.ReferenceText;
    FNotes.Text := Draft.Notes;
    FLines.Items.BeginUpdate;
    try
      FLines.Clear;
      Selected := -1;
      for Line in Draft.Lines do
      begin
        if IsEqualGUID(Line.LineID, FSelection) then Selected := FLines.Count;
        FLines.Items.Add(Line.ProductCode + '  ' + Line.LabelName + '  |  ' + IntToStr(Line.Quantity) +
          ' ' + Line.UnitName + '  |  ' + IntToStr(Length(Line.Boxes)) + ' boxes');
      end;
      if (Selected < 0) and (FLines.Count > 0) then Selected := 0;
      FLines.ItemIndex := Selected;
    finally
      FLines.Items.EndUpdate;
    end;
    FHeaderDirty := False;
    SelectLineClick(nil);
    if FEditor.State in [deConflict, deCommitUnknown] then
      FNumber.Caption := FNumber.Caption + '  |  Reload required';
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
  if not FHeaderDirty then Exit(True);
  Draft := FEditor.Draft;
  if not ReadHeader(Draft) then Exit;
  FEditor.UpdateHeader(Draft);
  FHeaderDirty := False;
  Result := True;
end;

function TDispatchForm.ReadHeader(var Draft: TDispatchDraft): Boolean;
begin
  Result := False;
  Draft.PONumber := FPO.Text;
  Draft.ReferenceText := FReference.Text;
  Draft.Notes := FNotes.Text;
  if not TryParseDispatchDate(FPODate.Text, False, Draft.HasPODate, Draft.PODate) or
     not TryParseDispatchDate(FDispatchDate.Text, False, Draft.HasDispatchDate, Draft.DispatchDate) then
  begin
    FStatus.Caption := 'Use yyyy-mm-dd for dates. PO date can be blank in a draft.';
    Exit;
  end;
  Result := True;
end;

function TDispatchForm.ConfirmDiscard: Boolean;
begin
  Result := True;
  if (FEditor <> nil) and (FHeaderDirty or FEditor.HasWorkToLose) then
    Result := MessageDlg('Discard the visible changes and reconcile or leave the current draft?',
      mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes;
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
  RunRequest('Opening verified dispatch profile...',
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
      if RecoveryError then FStatus.Caption := 'Lifecycle recovery is unavailable. Draft editing remains available.'
      else if FHasPendingTransition then FStatus.Caption := 'Resolve the saved lifecycle action before another terminal action.';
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
    CanClose := MessageDlg('Lifecycle action ' + GUIDToString(FPendingTransition.OperationID) +
      ' is still unconfirmed. Close the editor and reconcile the saved recovery record when you return?', mtWarning,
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
  if not FLoading then FHeaderDirty := True;
end;

procedure TDispatchForm.NewClick(Sender: TObject);
begin
  if (FWorker <> nil) or (FEditor = nil) or not ConfirmDiscard then Exit;
  FEditor.StartNew(True);
  FSelection := TGUID.Empty;
  RefreshView;
end;

procedure TDispatchForm.OpenClick(Sender: TObject);
var
  ID: TGUID;
  Text: string;
begin
  if (FWorker <> nil) or (FEditor = nil) then Exit;
  Text := Trim(FUUID.Text);
  if Length(Text) = 36 then Text := '{' + Text + '}';
  try
    ID := StringToGUID(Text);
  except
    on E: EConvertError do
    begin
      FStatus.Caption := 'Enter an exact draft UUID.';
      Exit;
    end;
  end;
  OpenDraftByID(ID);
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
    FStatus.Caption := 'Use Resolve action to check whether this dispatch was issued.';
    Exit;
  end;
  if FHasPendingTransition and IsEqualGUID(RequestedID, FPendingTransition.DraftID) then
  begin
    FStatus.Caption := 'Resolve the pending action before reopening this dispatch.';
    Exit;
  end;
  RunRequest('Loading draft...',
    procedure begin Found := FEditor.TryOpen(RequestedID, True); if Found then ReadDeliveryNames; end,
    procedure
    begin
      if Found then RefreshView
      else FStatus.Caption := 'Draft not found or no longer editable.';
    end);
end;

procedure TDispatchForm.ReloadClick(Sender: TObject);
var
  Found: Boolean;
begin
  if (FWorker <> nil) or (FEditor = nil) or PendingAffectsEditor or not ConfirmDiscard then Exit;
  RunRequest('Reloading exact draft...',
    procedure begin Found := FEditor.TryReload(True); if Found then ReadDeliveryNames; end,
    procedure
    begin
      if Found then RefreshView
      else FStatus.Caption := 'Draft not found or no longer editable. Reconciliation remains open.';
    end);
end;

procedure TDispatchForm.SaveClick(Sender: TObject);
begin
  if not CaptureHeader then Exit;
  RunRequest('Saving complete draft...',
    procedure begin FEditor.Save; end,
    procedure begin RefreshView; FStatus.Caption := 'Draft saved.'; end);
end;

procedure TDispatchForm.CorrectClick(Sender: TObject);
var
  SourceID: TGUID;
  Input: string;
begin
  if (FWorker <> nil) or (FEditor = nil) then Exit;
  Input := '';
  if not InputQuery('Correct issued dispatch', 'Original dispatch UUID', Input) then Exit;
  Input := Trim(Input);
  if Length(Input) = 36 then Input := '{' + Input + '}';
  try
    SourceID := StringToGUID(Input);
  except
    on E: EConvertError do
    begin
      FStatus.Caption := 'Enter an exact original dispatch UUID.';
      Exit;
    end;
  end;
  CorrectDraftByID(SourceID);
end;

procedure TDispatchForm.CorrectDraftByID(const ID: TGUID);
var
  SourceID: TGUID;
  Reason: string;
begin
  SourceID := ID;
  if FHasPendingTransition and IsEqualGUID(SourceID, FPendingTransition.DraftID) then
  begin
    FStatus.Caption := 'Resolve the pending action before correcting this dispatch.';
    Exit;
  end;
  Reason := '';
  if not InputQuery('Correct issued dispatch', 'Correction reason', Reason) or not ConfirmDiscard then Exit;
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
      else FStatus.Caption := 'Print Center is not configured.';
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
    FStatus.Caption := 'Print Center is not configured.';
    Exit;
  end;
  if (FEditor.State = deNoDraft) and not IsEqualGUID(FLastIssued, TGUID.Empty) then
    FOpenPrintCenter(FLastIssued)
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
        '. Use Resolve action to check whether it was issued.';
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
  if FHeaderDirty and not ReadHeader(Draft) then Exit;
  if (FDisplayCustomerID <> Draft.CustomerID) or (FDisplayAddressID <> Draft.AddressID) then
  begin
    FStatus.Caption := 'Select the customer and delivery address before preview.';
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
    if not InputQuery('Cancel dispatch ' + Row.DispatchNumber, 'Required cancellation reason', Reason) then Exit;
    Prompt := 'Cancel ' + Row.DispatchNumber + ' and retain its dispatch history?';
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
  RunRequest('Applying dispatch action...',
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
      if FHasPendingTransition then FStatus.Caption := 'Resolve pending action token ' + GUIDToString(FPendingTransition.OperationID);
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
  RunRequest('Reconciling original dispatch action...',
    procedure begin Receipt := FWorkflow.Resolve(Request); end,
    procedure begin FinishTransition(Request, Receipt); end,
    procedure(Unknown: Boolean)
    begin
      FStatus.Caption := 'Action remains unresolved. Original token ' + GUIDToString(Request.OperationID);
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
    FStatus.Caption := 'Dispatch ' + DispatchStateCode(Receipt.State) + ' at revision ' + IntToStr(Receipt.Revision) + '.'
  else
    FStatus.Caption := 'Original action was not committed. Current state ' + DispatchStateCode(Receipt.State) +
      ', revision ' + IntToStr(Receipt.Revision) + '. Refresh the list before another action.';
end;

procedure TDispatchForm.CustomerClick(Sender: TObject);
var
  Criteria: TMasterSearch;
  Rows: TArray<TCustomerMaster>;
  Term: string;
begin
  if not CaptureHeader then Exit;
  Term := '';
  if not InputQuery('Find customer', 'Search name or code (up to 100 matches)', Term) then Exit;
  Criteria := Default(TMasterSearch);
  Criteria.Term := Term;
  RunRequest('Searching customers...',
    procedure begin Rows := FService.FindCustomers(Criteria); end,
    procedure
    var
      Choices: TArray<string>;
      Index: Integer;
      Draft: TDispatchDraft;
    begin
      SetLength(Choices, Length(Rows));
      for Index := 0 to High(Rows) do Choices[Index] := Rows[Index].Code + ' - ' + Rows[Index].Name;
      Index := ChooseRow('Choose customer', Choices);
      if Index < 0 then Exit;
      Draft := FEditor.Draft;
      if Draft.CustomerID <> Rows[Index].State.Key.ID then Draft.AddressID := 0;
      Draft.CustomerID := Rows[Index].State.Key.ID;
      FEditor.UpdateHeader(Draft);
      FDisplayCustomerID := Draft.CustomerID;
      FDisplayCustomerName := Rows[Index].Name;
      RefreshView;
    end);
end;

procedure TDispatchForm.AddressClick(Sender: TObject);
var
  Criteria: TMasterSearch;
  Rows: TArray<TDeliveryAddressMaster>;
  Term: string;
  Draft: TDispatchDraft;
  CustomerID: Int64;
begin
  if not CaptureHeader then Exit;
  Draft := FEditor.Draft;
  CustomerID := Draft.CustomerID;
  if CustomerID <= 0 then
  begin
    FStatus.Caption := 'Choose the customer first.';
    Exit;
  end;
  Term := '';
  if not InputQuery('Find delivery address', 'Search address (up to 100 matches)', Term) then Exit;
  Criteria := Default(TMasterSearch);
  Criteria.Term := Term;
  RunRequest('Searching customer addresses...',
    procedure begin Rows := FService.FindAddresses(CustomerID, Criteria); end,
    procedure
    var
      Choices: TArray<string>;
      Index: Integer;
      Edited: TDispatchDraft;
    begin
      SetLength(Choices, Length(Rows));
      for Index := 0 to High(Rows) do Choices[Index] := Rows[Index].AddressText;
      Index := ChooseRow('Choose delivery address', Choices);
      if Index < 0 then Exit;
      Edited := FEditor.Draft;
      Edited.AddressID := Rows[Index].State.Key.ID;
      FEditor.UpdateHeader(Edited);
      FDisplayAddressID := Edited.AddressID;
      FDisplayAddressText := Rows[Index].AddressText;
      RefreshView;
    end);
end;

procedure TDispatchForm.AddProductClick(Sender: TObject);
var
  Criteria: TMasterSearch;
  Rows: TArray<TProductMaster>;
  Term: string;
begin
  if not CaptureHeader then Exit;
  Term := '';
  if not InputQuery('Find product', 'Search product code or label (up to 100 matches)', Term) then Exit;
  Criteria := Default(TMasterSearch);
  Criteria.Term := Term;
  RunRequest('Searching products...',
    procedure begin Rows := FService.FindProducts(Criteria); end,
    procedure
    var
      Choices: TArray<string>;
      Index: Integer;
      ProductID, Quantity: Int64;
      NewID: TGUID;
    begin
      SetLength(Choices, Length(Rows));
      for Index := 0 to High(Rows) do Choices[Index] := Rows[Index].Code + ' - ' + Rows[Index].LabelName;
      Index := ChooseRow('Choose product', Choices);
      if (Index < 0) or not AskPositive('Add product', 'Total quantity', Quantity) then Exit;
      ProductID := Rows[Index].State.Key.ID;
      RunRequest('Adding product...',
        procedure begin NewID := FEditor.AddLine(ProductID, Quantity); end,
        procedure begin FSelection := NewID; RefreshView; end);
    end);
end;

procedure TDispatchForm.ChangeQuantityClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
  Quantity: Int64;
begin
  if not CaptureHeader or not SelectedLine(Line) or
     not AskPositive('Change quantity', 'New total quantity', Quantity) then Exit;
  if (Quantity <> Line.Quantity) and (Length(Line.Boxes) > 0) and
     (MessageDlg('Replace existing packing with an unpacked line?', mtConfirmation,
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
  if MessageDlg('Remove the selected item line and its packing?', mtConfirmation,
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

procedure TDispatchForm.GenerateClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
  Units, Rolls: Int64;
  Partial: Boolean;
begin
  if not CaptureHeader or not SelectedLine(Line) or
     not AskPositive('Generate packing', 'Units per roll', Units) or
     not AskPositive('Generate packing', 'Rolls per full box', Rolls) then Exit;
  if (Length(Line.Boxes) > 0) and (MessageDlg('Replace the existing packing plan?', mtConfirmation,
      [mbYes, mbNo], 0, mbNo) <> mrYes) then Exit;
  Partial := Line.Quantity mod Units <> 0;
  if Partial and (MessageDlg('Confirm a partial roll for this plan?', mtConfirmation,
      [mbYes, mbNo], 0, mbNo) <> mrYes) then Exit;
  try
    FEditor.GeneratePacking(Line.LineID, Units, Rolls, True, Partial);
    RefreshView;
    FStatus.Caption := 'Packing generated.';
  except
    on E: EPackingValidation do FStatus.Caption := E.Message;
  end;
end;

procedure TDispatchForm.ManualClick(Sender: TObject);
var
  Line: TDispatchDraftLine;
  Boxes: TArray<TPackingBox>;
  Limits: TDispatchDraftLimits;
  BoxCount, Count, Rolls, Units, Quantity: Int64;
  B, C: Integer;
  Desc: string;
  Response: Integer;
  HasPartial: Boolean;
begin
  if not CaptureHeader or not SelectedLine(Line) then Exit;
  Limits := FService.Limits;
  if not AskPositive('Manual packing', 'Number of boxes', BoxCount) then Exit;
  if BoxCount > Limits.Packing.MaxBoxesPerItem then
  begin
    FStatus.Caption := 'Too many boxes for this item.';
    Exit;
  end;
  if (Length(Line.Boxes) > 0) and (MessageDlg('Replace the existing packing plan?', mtConfirmation,
      [mbYes, mbNo], 0, mbNo) <> mrYes) then Exit;
  SetLength(Boxes, Integer(BoxCount));
  HasPartial := False;
  for B := 0 to High(Boxes) do
  begin
    Boxes[B].Number := B + 1;
    if not AskPositive('Box ' + IntToStr(B + 1), 'Number of ordered packing components', Count) then Exit;
    if Count > Limits.Packing.MaxComponentsPerBox then
    begin
      FStatus.Caption := 'Too many components in this box.';
      Exit;
    end;
    SetLength(Boxes[B].Components, Integer(Count));
    for C := 0 to High(Boxes[B].Components) do
    begin
      if not AskPositive('Component ' + IntToStr(C + 1), 'Roll count', Rolls) or
         not AskPositive('Component ' + IntToStr(C + 1), 'Units per roll', Units) then Exit;
      if Rolls > High(Int64) div Units then
      begin
        FStatus.Caption := 'Component quantity is too large.';
        Exit;
      end;
      Quantity := Rolls * Units;
      if Boxes[B].Quantity > High(Int64) - Quantity then
      begin
        FStatus.Caption := 'Box quantity is too large.';
        Exit;
      end;
      Desc := '';
      if not InputQuery('Component ' + IntToStr(C + 1), 'Optional description', Desc) then Exit;
      Response := MessageDlg('Is this a partial roll?', mtConfirmation, [mbYes, mbNo, mbCancel], 0, mbNo);
      if Response = mrCancel then Exit;
      Boxes[B].Components[C].RollCount := Rolls;
      Boxes[B].Components[C].UnitsPerRoll := Units;
      Boxes[B].Components[C].Description := Desc;
      Boxes[B].Components[C].IsPartialRoll := Response = mrYes;
      HasPartial := HasPartial or (Response = mrYes);
      Boxes[B].Quantity := Boxes[B].Quantity + Quantity;
    end;
  end;
  if HasPartial and (MessageDlg('Confirm the marked partial rolls for this packing plan?', mtConfirmation,
      [mbYes, mbNo], 0, mbNo) <> mrYes) then Exit;
  try
    FEditor.SetManualPacking(Line.LineID, Boxes, True, HasPartial);
    RefreshView;
    FStatus.Caption := 'Manual packing accepted.';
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
      FBoxes.Items.Add(FormatBoxNumber(Box.Number) + '  |  ' + IntToStr(Box.Quantity) + '  |  ' + FormatPackingText(Box))
    else
      FBoxes.Items.Add(FormatBoxNumber(Box.Number) + '  |  Packing needs review');
  UpdateControls;
end;

end.

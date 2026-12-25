unit RL.DispatchListForm;

interface

uses
  System.Classes, System.SysUtils, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls,
  Vcl.ComCtrls, Vcl.ExtCtrls, RL.DispatchWorkflow;

type
  TDispatchListAction = (dlaOpen, dlaCorrect, dlaCancel, dlaClose, dlaPreview, dlaPrintCenter);

  TDispatchListForm = class(TForm)
  private
    FService: TDispatchWorkflowService;
    FCanTransition: Boolean;
    FWorker: TThread;
    FComplete: TProc;
    FTimer: TTimer;
    FReturnFocus: TWinControl;
    FFilters: TPanel;
    FNumber, FFrom, FTo, FCustomer, FPO, FProduct: TEdit;
    FState: TComboBox;
    FSearch, FNext, FOpen, FCorrect, FCancelDispatch, FCloseDispatch, FPreview, FPrintCenter: TButton;
    FList: TListView;
    FDetails: TMemo;
    FStatus: TLabel;
    FCriteria: TDispatchSearchCriteria;
    FRows: TArray<TDispatchListRow>;
    FFiltersChanged, FEndOfList: Boolean;
    FAction: TDispatchListAction;
    FSelected: TDispatchListRow;
    function Px(Value: Integer): Integer;
    function AddField(const Caption: string; X, Y, W: Integer): TEdit;
    function AddButton(Parent: TWinControl; const Caption: string; X, Y, W: Integer;
      Handler: TNotifyEvent): TButton;
    procedure AddColumn(const Caption: string; W: Integer);
    procedure FilterChanged(Sender: TObject);
    function ReadCriteria(out Criteria: TDispatchSearchCriteria): Boolean;
    procedure SearchPage(const Criteria: TDispatchSearchCriteria; NextPage: Boolean);
    procedure CheckWorker(Sender: TObject);
    procedure DisplayRows;
    procedure UpdateControls;
    function SelectedRow(out Row: TDispatchListRow): Boolean;
    procedure SelectionChanged(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure SearchClick(Sender: TObject);
    procedure NextClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure RowDoubleClick(Sender: TObject);
    procedure ListResized(Sender: TObject);
    procedure CorrectClick(Sender: TObject);
    procedure CancelClick(Sender: TObject);
    procedure PreviewClick(Sender: TObject);
    procedure PrintCenterClick(Sender: TObject);
    procedure CloseClick(Sender: TObject);
    procedure Choose(Action: TDispatchListAction);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormShown(Sender: TObject);
  public
    OnPrintCenter: TProc<TGUID>;
    constructor CreateForWorkflow(const Service: TDispatchWorkflowService; CanTransition: Boolean);
    destructor Destroy; override;
    property Selected: TDispatchListRow read FSelected;
    property Action: TDispatchListAction read FAction;
  end;

implementation

uses
  Winapi.Windows, System.Math, System.Types, System.UITypes, RL.DispatchDrafts;

function TDispatchListForm.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

function TDispatchListForm.AddField(const Caption: string; X, Y, W: Integer): TEdit;
var
  LabelControl: TLabel;
begin
  LabelControl := TLabel.Create(Self);
  LabelControl.Parent := FFilters;
  LabelControl.Caption := Caption;
  LabelControl.SetBounds(Px(X), Px(Y), Px(W), Px(20));
  Result := TEdit.Create(Self);
  Result.Parent := FFilters;
  Result.SetBounds(Px(X), Px(Y + 20), Px(W), Px(26));
  LabelControl.FocusControl := Result;
  Result.OnChange := FilterChanged;
end;

function TDispatchListForm.AddButton(Parent: TWinControl; const Caption: string; X, Y, W: Integer;
  Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Parent;
  Result.Caption := Caption;
  Result.SetBounds(Px(X), Px(Y), Px(W), Px(28));
  Result.OnClick := Handler;
end;

procedure TDispatchListForm.AddColumn(const Caption: string; W: Integer);
var
  Column: TListColumn;
begin
  Column := FList.Columns.Add;
  Column.Caption := Caption;
  Column.Width := Px(W);
end;

constructor TDispatchListForm.CreateForWorkflow(const Service: TDispatchWorkflowService; CanTransition: Boolean);
var
  WorkArea: TRect;
  Actions: TPanel;
  StateLabel: TLabel;
  ExitButton: TButton;
begin
  inherited CreateNew(nil);
  if Service = nil then raise EDispatchDraftError.Create('Dispatch list service is required.');
  FService := Service;
  FCanTransition := CanTransition;
  Caption := 'Radhe Labels - Find a dispatch';
  Position := poMainFormCenter;
  Scaled := True;
  WorkArea := Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect;
  Width := Min(Px(1040), WorkArea.Width);
  Height := Min(Px(630), WorkArea.Height);
  Constraints.MinWidth := Px(760);
  Constraints.MinHeight := Px(400);
  FFilters := TPanel.Create(Self);
  FFilters.Parent := Self;
  FFilters.Align := alTop;
  FFilters.Height := Px(112);
  FFilters.BevelOuter := bvNone;
  FNumber := AddField('Dispatch number', 12, 8, 144);
  FCustomer := AddField('Customer name or code', 166, 8, 220);
  FPO := AddField('PO number', 396, 8, 150);
  FProduct := AddField('Product name or code', 556, 8, 190);
  FFrom := AddField('Dispatched from', 12, 62, 144);
  FFrom.TextHint := 'yyyy-mm-dd';
  FTo := AddField('to', 166, 62, 144);
  FTo.TextHint := 'yyyy-mm-dd';
  StateLabel := TLabel.Create(Self);
  StateLabel.Parent := FFilters;
  StateLabel.Caption := 'State';
  StateLabel.SetBounds(Px(320), Px(62), Px(120), Px(20));
  FState := TComboBox.Create(Self);
  FState.Parent := FFilters;
  FState.Style := csDropDownList;
  FState.SetBounds(Px(320), Px(82), Px(140), Px(26));
  FState.Items.Add('All states');
  FState.Items.Add('Draft');
  FState.Items.Add('Issued');
  FState.Items.Add('Closed');
  FState.Items.Add('Cancelled');
  FState.ItemIndex := 0;
  FState.OnChange := FilterChanged;
  StateLabel.FocusControl := FState;
  FSearch := AddButton(FFilters, '&Search', 472, 81, 100, SearchClick);
  FSearch.Default := True;
  FNext := AddButton(FFilters, 'Show o&lder', 580, 81, 100, NextClick);
  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.AutoSize := False;
  FStatus.Height := Px(30);
  FStatus.Caption := 'Ready';
  Actions := TPanel.Create(Self);
  Actions.Parent := Self;
  Actions.Align := alBottom;
  Actions.Height := Px(42);
  Actions.BevelOuter := bvNone;
  FOpen := AddButton(Actions, '&Open draft', 12, 7, 104, OpenClick);
  FPreview := AddButton(Actions, 'Pre&view labels', 122, 7, 116, PreviewClick);
  FPrintCenter := AddButton(Actions, '&Print Center', 244, 7, 108, PrintCenterClick);
  FCorrect := AddButton(Actions, '&Correct...', 358, 7, 94, CorrectClick);
  FCancelDispatch := AddButton(Actions, 'C&ancel dispatch...', 458, 7, 136, CancelClick);
  FCancelDispatch.Visible := CanTransition;
  FCloseDispatch := AddButton(Actions, 'Mar&k closed...', 600, 7, 118, CloseClick);
  FCloseDispatch.Visible := CanTransition;
  ExitButton := AddButton(Actions, 'Back', 752, 7, 80, nil);
  ExitButton.Left := Actions.ClientWidth - Px(92);
  ExitButton.Anchors := [akTop, akRight];
  ExitButton.ModalResult := mrCancel;
  ExitButton.Cancel := True;
  FDetails := TMemo.Create(Self);
  FDetails.Parent := Self;
  FDetails.Align := alBottom;
  FDetails.Height := Px(78);
  FDetails.ReadOnly := True;
  FDetails.ScrollBars := ssVertical;
  FList := TListView.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.ViewStyle := vsReport;
  FList.ReadOnly := True;
  FList.RowSelect := True;
  FList.MultiSelect := False;
  FList.HideSelection := False;
  FList.OnSelectItem := SelectionChanged;
  FList.OnDblClick := RowDoubleClick;
  FList.OnResize := ListResized;
  AddColumn('Dispatch', 132);
  AddColumn('Date', 105);
  AddColumn('Customer', 250);
  AddColumn('PO number', 145);
  AddColumn('State', 100);
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 80;
  FTimer.OnTimer := CheckWorker;
  OnCloseQuery := FormCloseQuery;
  OnShow := FormShown;
  UpdateControls;
end;

destructor TDispatchListForm.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  FComplete := nil;
  if FList <> nil then FList.OnSelectItem := nil;
  inherited;
end;

procedure TDispatchListForm.FormShown(Sender: TObject);
begin
  OnShow := nil;
  SearchClick(nil);
end;

procedure TDispatchListForm.FilterChanged(Sender: TObject);
begin
  FFiltersChanged := True;
  if FNext <> nil then UpdateControls;
end;

function TDispatchListForm.ReadCriteria(out Criteria: TDispatchSearchCriteria): Boolean;
begin
  Criteria := Default(TDispatchSearchCriteria);
  Result := TryReadDispatchDate(FFrom.Text, Criteria.HasFromDate, Criteria.FromDate) and
    TryReadDispatchDate(FTo.Text, Criteria.HasToDate, Criteria.ToDate);
  if not Result then
  begin
    FStatus.Caption := 'Enter dates like 2026-12-31 or 31/12/2026, or leave them blank.';
    Exit;
  end;
  Criteria.DispatchNumber := FNumber.Text;
  Criteria.Customer := FCustomer.Text;
  Criteria.PONumber := FPO.Text;
  Criteria.Product := FProduct.Text;
  Criteria.State := TDispatchState(FState.ItemIndex);
end;

procedure TDispatchListForm.SearchPage(const Criteria: TDispatchSearchCriteria; NextPage: Boolean);
var
  Query: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
  Failure: string;
begin
  if FWorker <> nil then Exit;
  Query := Criteria;
  FComplete :=
    procedure
    begin
      if Failure <> '' then FStatus.Caption := Failure
      else if NextPage and (Length(Rows) = 0) then
      begin
        FStatus.Caption := 'No older matching dispatches.';
        FEndOfList := True;
      end
      else
      begin
        FCriteria := Query;
        FRows := Rows;
        FFiltersChanged := False;
        FEndOfList := Length(Rows) < DispatchPageSize;
        DisplayRows;
        if Length(Rows) = 0 then FStatus.Caption := 'No matching dispatches.'
        else if Length(Rows) = 1 then FStatus.Caption := '1 dispatch on this page.'
        else FStatus.Caption := IntToStr(Length(Rows)) + ' dispatches on this page.';
      end;
    end;
  FWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        Rows := FService.Search(Query);
      except
        on E: EDispatchDraftError do Failure := E.Message;
        else Failure := 'Could not load dispatches.';
      end;
    end);
  FWorker.FreeOnTerminate := False;
  FStatus.Caption := 'Loading dispatches...';
  FReturnFocus := ActiveControl;
  if FReturnFocus = nil then FReturnFocus := FList;
  UpdateControls;
  FTimer.Enabled := True;
  FWorker.Start;
end;

procedure TDispatchListForm.CheckWorker(Sender: TObject);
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
  if (FReturnFocus <> nil) and FReturnFocus.CanFocus then ActiveControl := FReturnFocus;
end;

procedure TDispatchListForm.DisplayRows;
var
  Row: TDispatchListRow;
  Item: TListItem;
begin
  FList.Items.BeginUpdate;
  try
    FList.Items.Clear;
    for Row in FRows do
    begin
      Item := FList.Items.Add;
      Item.Caption := Row.DispatchNumber;
      Item.SubItems.Add(FormatDateTime('yyyy-mm-dd', Row.DispatchDate));
      Item.SubItems.Add(Row.CustomerName);
      Item.SubItems.Add(Row.PONumber);
      Item.SubItems.Add(FState.Items[Ord(Row.State)]);
    end;
  finally
    FList.Items.EndUpdate;
  end;
  FDetails.Clear;
end;

function TDispatchListForm.SelectedRow(out Row: TDispatchListRow): Boolean;
begin
  Row := Default(TDispatchListRow);
  Result := (FList.Selected <> nil) and (FList.Selected.Index >= 0) and (FList.Selected.Index < Length(FRows));
  if Result then Row := FRows[FList.Selected.Index];
end;

procedure TDispatchListForm.UpdateControls;
var
  Row: TDispatchListRow;
  Ready, HasSelection: Boolean;
begin
  Ready := FWorker = nil;
  FFilters.Enabled := Ready;
  FList.Enabled := Ready;
  FSearch.Enabled := Ready;
  FNext.Enabled := Ready and not FFiltersChanged and not FEndOfList and (Length(FRows) = DispatchPageSize);
  Row := Default(TDispatchListRow);
  HasSelection := Ready and not FFiltersChanged and SelectedRow(Row);
  FOpen.Enabled := HasSelection and (Row.State = dsDraft);
  FPreview.Enabled := HasSelection and Row.HasIssue and (Row.State in [dsIssued, dsClosed, dsCancelled]);
  FPrintCenter.Enabled := HasSelection and Row.HasIssue and (Row.State in [dsIssued, dsClosed, dsCancelled]);
  FCorrect.Enabled := HasSelection and Row.HasIssue and (Row.State in [dsIssued, dsClosed, dsCancelled]);
  FCancelDispatch.Enabled := HasSelection and FCanTransition and CanTransition(Row, dtCancel);
  FCloseDispatch.Enabled := HasSelection and FCanTransition and CanTransition(Row, dtClose);
end;

procedure TDispatchListForm.SelectionChanged(Sender: TObject; Item: TListItem; Selected: Boolean);
var
  Row: TDispatchListRow;
begin
  FDetails.Clear;
  if SelectedRow(Row) then
  begin
    if Row.HasPODate then FDetails.Lines.Add('PO date ' + FormatDateTime('yyyy-mm-dd', Row.PODate));
    if Row.CancellationReason <> '' then FDetails.Lines.Add('Cancelled because: ' + Row.CancellationReason);
    FDetails.Lines.Add('Reference code for support: ' + GUIDToString(Row.DraftID));
  end;
  UpdateControls;
end;

procedure TDispatchListForm.SearchClick(Sender: TObject);
var
  Criteria: TDispatchSearchCriteria;
begin
  if ReadCriteria(Criteria) then SearchPage(Criteria, False);
end;

procedure TDispatchListForm.NextClick(Sender: TObject);
var
  Criteria: TDispatchSearchCriteria;
begin
  if FFiltersChanged or FEndOfList or (Length(FRows) <> DispatchPageSize) then Exit;
  Criteria := FCriteria;
  Criteria.BeforeID := FRows[High(FRows)].ID;
  SearchPage(Criteria, True);
end;

procedure TDispatchListForm.Choose(Action: TDispatchListAction);
var
  Row: TDispatchListRow;
begin
  if (FWorker <> nil) or FFiltersChanged or not SelectedRow(Row) then Exit;
  case Action of
    dlaOpen: if Row.State <> dsDraft then Exit;
    dlaPreview, dlaCorrect, dlaPrintCenter: if not Row.HasIssue or not (Row.State in [dsIssued, dsClosed, dsCancelled]) then Exit;
    dlaCancel: if not FCanTransition or not CanTransition(Row, dtCancel) then Exit;
    dlaClose: if not FCanTransition or not CanTransition(Row, dtClose) then Exit;
  end;
  FSelected := Row;
  FAction := Action;
  ModalResult := mrOk;
end;

procedure TDispatchListForm.OpenClick(Sender: TObject);
begin Choose(dlaOpen); end;

procedure TDispatchListForm.RowDoubleClick(Sender: TObject);
var
  Row: TDispatchListRow;
begin
  if not SelectedRow(Row) then Exit;
  if Row.State = dsDraft then Choose(dlaOpen) else Choose(dlaPreview);
end;

procedure TDispatchListForm.ListResized(Sender: TObject);
var
  Index, Others: Integer;
begin
  // The customer column takes the room the others leave.
  if FList.Columns.Count < 5 then Exit;
  Others := 0;
  for Index := 0 to FList.Columns.Count - 1 do
    if Index <> 2 then Inc(Others, FList.Columns[Index].Width);
  FList.Columns[2].Width := Max(Px(250), FList.ClientWidth - Others);
end;

procedure TDispatchListForm.CorrectClick(Sender: TObject);
begin Choose(dlaCorrect); end;

procedure TDispatchListForm.CancelClick(Sender: TObject);
begin Choose(dlaCancel); end;

procedure TDispatchListForm.PreviewClick(Sender: TObject);
begin
  Choose(dlaPreview);
end;

procedure TDispatchListForm.PrintCenterClick(Sender: TObject);
begin Choose(dlaPrintCenter); end;

procedure TDispatchListForm.CloseClick(Sender: TObject);
begin Choose(dlaClose); end;

procedure TDispatchListForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin CanClose := FWorker = nil; end;

end.

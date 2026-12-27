unit RL.PrintCenterForm;

interface

uses
  System.Classes,
  System.SysUtils,
  System.Types,
  Vcl.ComCtrls,
  Vcl.Controls,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.Graphics,
  Vcl.Grids,
  Vcl.StdCtrls,
  RL.DispatchWorkflow,
  RL.PrintQueue,
  RL.PrintRequestTypes,
  RL.PrintCenterModels,
  RL.PrintCenterController,
  RL.PrintCenterQueue,
  RL.PrintOperationalStatus,
  RL.PrintReadiness,
  RL.PrintStatusController;

type
  TPrintCenterAsyncKind = (pcakNone, pcakSearch, pcakDispatch, pcakPreview,
    pcakQueue, pcakQueueDetail, pcakBindings, pcakStatus, pcakSubmit, pcakRecovery);

  TPrintCenterConfirmForm = class(TForm)
  private
    FMemo: TMemo;
    FConfirm, FCancel: TButton;
  public
    constructor CreateForConfirmation(AOwner: TComponent;
      const Confirmation: TPrintCenterConfirmation);
  end;

  TPrintCenterForm = class(TForm)
  private
    FController: TPrintCenterController;
    FQueueController: TPrintCenterQueueController;
    FStatusController: TPrintStatusController;
    FStatusTimer: TTimer;
    FStatusDetailsVisible: Boolean;
    FAuth: TPrintCenterAuthorization;
    FPolicy: TPrintCenterProductionPolicy;
    FBinding: TPrintCenterApprovedBinding;
    FBindingHashes: TArray<string>;
    FWorker: TThread;
    FTimer: TTimer;
    FComplete: TProc;
    FWorkerFailure: string;
    FWorkerKind: TPrintCenterAsyncKind;
    FWorkerToken: Int64;
    FWorkerDispatch: TGUID;
    FWorkerLabelID: Int64;
    FClosing, FCancelRequested, FOperationCancelled, FFirstShow: Boolean;
    FInitialDispatch: TGUID;
    FDispatchRows: TArray<TDispatchListRow>;
    FQueuePage: TPrintCenterQueuePage;
    FQueueDetail: TPrintCenterQueueDetail;
    FPreviewZoom: Integer;
    FAspect: Double;
    FUpdating: Boolean;
    FPressedRow: Integer;
    FFocusBefore: TWinControl;
    Pages: TPageControl;
    PrintTab, QueueTab: TTabSheet;
    TitleLabel, AgentLabel, PrinterLabel, QueueLabel: TLabel;
    TestModePanel: TPanel;
    TestModeLabel: TLabel;
    StatusPanel, DetailsPanel, StepPanel: TPanel;
    StatusHeaderLabel, StatusDatabaseLabel, StatusAgentLabel, StatusHeartbeatLabel: TLabel;
    StatusQueueLabel, StatusBindingLabel, StatusProfileStockLabel, StatusBackendPrinterLabel: TLabel;
    StatusOverallLabel, StatusBlockingLabel, StatusLastRefreshLabel, StatusStaleLabel: TLabel;
    StatusDetailsMemo: TMemo;
    StatusRefreshButton, StatusDetailsButton: TButton;
    RefreshButton: TButton;
    MainPanel, SummaryPanel, PreviewPanel, PreviewToolbar: TPanel;
    DispatchFilterPanel: TPanel;
    DispatchNumberEdit, CustomerEdit, POEdit, ProductEdit, FromEdit, ToEdit: TEdit;
    StateCombo: TComboBox;
    IncludeHistoryCheck: TCheckBox;
    SearchButton, OpenDispatchButton: TButton;
    DispatchList: TListView;
    HeaderLabel: TLabel;
    LeftPanel, ProductPanel, BoxPanel: TPanel;
    MainSplitter, GridSplitter: TSplitter;
    ProductGrid, BoxGrid: TStringGrid;
    PreviewScroll: TScrollBox;
    PreviewImage: TImage;
    PreviewBoxEdit: TEdit;
    PreviewPositionLabel, StockLabel: TLabel;
    FirstButton, PreviousButton, NextButton, LastButton, GoButton, FitButton,
    ZoomOutButton, ZoomInButton: TButton;
    SummaryLabel, WarningsLabel, StatusLabel: TLabel;
    CopiesEdit: TEdit;
    SetCopiesButton, ConfirmCopiesButton, PrintSelectedButton: TButton;
    BindingCombo: TComboBox;
    BindingRefreshButton: TButton;
    BindingInfoLabel: TLabel;
    QueueFilterPanel: TPanel;
    QueueJobEdit, QueueDispatchEdit, QueueRequestEdit, QueueCustomerEdit, QueueRequesterEdit: TEdit;
    QueueFromEdit, QueueToEdit: TEdit;
    QueueStatusCombo: TComboBox;
    QueueRecoveryCheck: TCheckBox;
    QueueRefreshButton, QueueNextPageButton, QueueLookupButton: TButton;
    QueueGrid, AttemptGrid: TStringGrid;
    QueueGapLabel, QueueDetailLabel: TLabel;
    RecoveryPanel: TPanel;
    RecoveryCategoryCombo, DecisionCombo, JournalActionCombo: TComboBox;
    RecoveryReasonEdit, RecoveryEvidenceEdit, RecoveryPriorEdit: TEdit;
    CancelQueueButton, ReconcileButton, ConfirmPhysicalButton, VoidWasteButton,
    ResolveJournalButton, PrepareReplacementButton, SubmitPreparedButton: TButton;
    function DpiValue(Value: Integer): Integer;
    function AddLabel(Parent: TWinControl; const Caption: string; X, Y, W, H: Integer): TLabel;
    function AddButton(Parent: TWinControl; const Caption: string; X, Y, W: Integer;
      Handler: TNotifyEvent): TButton;
    function AddEdit(Parent: TWinControl; X, Y, W: Integer): TEdit;
    function AddHeading(Parent: TWinControl; const Caption: string; X, Y, W: Integer): TLabel;
    procedure BuildLayout;
    procedure FormResized(Sender: TObject);
    procedure SetColumnWidths(Grid: TStringGrid; const Widths: array of Integer);
    procedure SetDataRows(Grid: TStringGrid; Count: Integer);
    procedure RunAsync(Kind: TPrintCenterAsyncKind; Token: Int64; Work, Success: TProc);
    procedure CheckWorker(Sender: TObject);
    procedure FinishWorker;
    procedure CancelWorkerForClose;
    procedure UpdateControls;
    procedure UpdateStatus;
    procedure UpdateTestModeNotice;
    procedure UpdateOperationalStatus;
    procedure RequestStatusRefresh(Manual: Boolean);
    procedure ScheduleStatusPoll;
    procedure StatusTimerTick(Sender: TObject);
    procedure StatusRefreshClick(Sender: TObject);
    procedure StatusDetailsClick(Sender: TObject);
    procedure UpdateDispatchGrid;
    procedure UpdateDispatchHeader;
    procedure UpdateProductGrid;
    procedure UpdateBoxGrid;
    procedure UpdatePreview;
    procedure LoadPreviewBitmap;
    procedure UpdatePreviewImage;
    procedure UpdateSummary;
    procedure UpdateQueueGrid;
    procedure UpdateQueueDetail;
    procedure UpdateBindingDisplay;
    function ReadQueueFilter(out Filter: TPrintCenterQueueFilter): Boolean;
    procedure ShowStatus(const Text: string);
    procedure SearchClick(Sender: TObject);
    procedure HistoryClick(Sender: TObject);
    procedure OpenDispatchClick(Sender: TObject);
    procedure LoadDispatchByUUID(const UUID: TGUID);
    procedure DispatchListDblClick(Sender: TObject);
    procedure DispatchListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure RefreshClick(Sender: TObject);
    procedure GridMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure GridMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure ProductGridClick(Sender: TObject);
    procedure ProductGridKeyPress(Sender: TObject; var Key: Char);
    procedure BoxGridClick(Sender: TObject);
    procedure BoxGridKeyPress(Sender: TObject; var Key: Char);
    procedure PreviewNavigate(Sender: TObject);
    procedure PreviewGoClick(Sender: TObject);
    procedure PreviewZoomClick(Sender: TObject);
    procedure PreviewResize(Sender: TObject);
    function ApplyCopies: Boolean;
    procedure SetCopiesClick(Sender: TObject);
    procedure ConfirmCopiesClick(Sender: TObject);
    procedure PrintSelectedClick(Sender: TObject);
    procedure BindingRefreshClick(Sender: TObject);
    procedure BindingChanged(Sender: TObject);
    procedure QueueRefreshClick(Sender: TObject);
    procedure QueueNextPageClick(Sender: TObject);
    procedure ShowQueuePageStatus;
    procedure QueueLookupClick(Sender: TObject);
    procedure QueueGridDblClick(Sender: TObject);
    procedure QueueActionClick(Sender: TObject);
    procedure PrepareReplacementClick(Sender: TObject);
    procedure SubmitPreparedClick(Sender: TObject);
    procedure FormShown(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    constructor Create(AOwner: TComponent); override;
    function SelectedAttemptID: Int64;
    destructor Destroy; override;
    procedure Configure(const Controller: TPrintCenterController;
      const QueueController: TPrintCenterQueueController); overload;
    procedure Configure(const Controller: TPrintCenterController;
      const QueueController: TPrintCenterQueueController;
      const StatusController: TPrintStatusController); overload;
    procedure RequestDispatch(const DispatchUUID: TGUID);
  end;

implementation

uses
  Winapi.Windows,
  System.DateUtils,
  System.Math,
  System.UITypes,
  Vcl.Dialogs;

const
  // Stored values behind the plain texts of the two recovery lists.
  ReplacementCategories: array[0..1] of string = ('DAMAGED_LABEL', 'MISSING_LABEL');
  UnknownDecisions: array[0..1] of string = ('NO_REPRINT', 'REPLACE');

function CountText(Count: Int64; const One, Many: string): string;
begin
  if Count = 1 then Result := '1 ' + One else Result := IntToStr(Count) + ' ' + Many;
end;

function LabelSizeText(WidthUm, HeightUm: Int64): string;
begin
  if (WidthUm <= 0) or (HeightUm <= 0) then Exit('not known');
  Result := FormatFloat('0.##', WidthUm / 1000) + ' x ' + FormatFloat('0.##', HeightUm / 1000) + ' mm';
end;

// 'ISSUED' is shown as 'Issued', 'RECOVERY_REQUIRED' as 'Recovery required'.
function PlainCode(const Code: string): string;
begin
  Result := LowerCase(StringReplace(Trim(Code), '_', ' ', [rfReplaceAll]));
  if Result <> '' then Result[1] := UpCase(Result[1]);
end;

// Reasons arrive as 'SOME_CODE: text'. The code is for support; show the text.
function PlainReason(const Text: string): string;
var
  I, Split: Integer;
begin
  Result := Trim(Text);
  Split := Pos(': ', Result);
  if Split < 2 then Exit;
  for I := 1 to Split - 1 do
    if not CharInSet(Result[I], ['A'..'Z', '0'..'9', '_']) then Exit;
  Result := Trim(Copy(Result, Split + 2, MaxInt));
end;

constructor TPrintCenterConfirmForm.CreateForConfirmation(AOwner: TComponent;
  const Confirmation: TPrintCenterConfirmation);
var
  Details, StockText: string;
  ConfirmLabel: TLabel;
begin
  inherited CreateNew(AOwner);
  Caption := 'Print packing slips';
  Position := poOwnerFormCenter;
  Scaled := True;
  Width := 660;
  Height := 520;
  Constraints.MinWidth := 520;
  Constraints.MinHeight := 420;
  KeyPreview := True;
  FMemo := TMemo.Create(Self);
  FMemo.Parent := Self;
  FMemo.Align := alClient;
  FMemo.ReadOnly := True;
  FMemo.ScrollBars := ssVertical;
  FMemo.WordWrap := True;
  if Confirmation.CanConfirm then Details := ''
  else Details := 'CANNOT PRINT: ' + PlainReason(Confirmation.DisabledReason) + sLineBreak + sLineBreak;
  StockText := LabelSizeText(Confirmation.Summary.WidthUm, Confirmation.Summary.HeightUm);
  if not Confirmation.Summary.StockQualified then StockText := StockText + ' (not approved)';
  Details := Details + 'Dispatch: ' + Confirmation.Header.DispatchNumber + sLineBreak +
    'Customer: ' + Confirmation.Header.CustomerName + sLineBreak +
    'PO number: ' + Confirmation.Header.PONumber + sLineBreak +
    'Products: ' + Confirmation.ProductsText + sLineBreak +
    'Boxes: ' + IntToStr(Confirmation.Summary.SelectedBoxes) + sLineBreak +
    'Copies of each label: ' + IntToStr(Confirmation.Summary.CopiesPerLabel) + sLineBreak +
    'Labels in total: ' + IntToStr(Confirmation.Summary.TotalPhysicalLabels) + sLineBreak +
    'Printer: ' + Confirmation.PrinterText + sLineBreak +
    'Label size: ' + StockText + sLineBreak +
    'Earlier prints: ' + Confirmation.OriginalHistoryText + sLineBreak;
  if Confirmation.ReprintWarning <> '' then
    Details := Details + 'Warning: ' + Confirmation.ReprintWarning + sLineBreak;
  if Confirmation.CanConfirm then
    Details := Details + sLineBreak +
      'Sending the labels to the printer does not prove that they came out. Check the printed labels.';
  FMemo.Text := Details;
  ConfirmLabel := TLabel.Create(Self);
  ConfirmLabel.Parent := Self;
  ConfirmLabel.Align := alTop;
  ConfirmLabel.AlignWithMargins := True;
  if Confirmation.CanConfirm then
    ConfirmLabel.Caption := 'Check every line, then press "Print these labels".'
  else
    ConfirmLabel.Caption := 'These labels cannot be printed now. The reason is in the first line.';
  FCancel := TButton.Create(Self);
  FCancel.Parent := Self;
  FCancel.Align := alBottom;
  FCancel.Caption := 'Cancel';
  FCancel.ModalResult := mrCancel;
  FCancel.Cancel := True;
  FConfirm := TButton.Create(Self);
  FConfirm.Parent := Self;
  FConfirm.Align := alBottom;
  FConfirm.Caption := 'Print these labels';
  FConfirm.ModalResult := mrOk;
  FConfirm.Default := False;
  FConfirm.Enabled := Confirmation.CanConfirm;
end;

constructor TPrintCenterForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  // CreateNew, unlike Create, does not give the first window its taskbar button.
  if Application.MainForm = nil then ShowInTaskBar := True;
  Caption := 'Radhe Labels - Print Center';
  Position := poScreenCenter;
  Scaled := True;
  KeyPreview := True;
  Width := Min(DpiValue(1360), Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect.Width);
  Height := Min(DpiValue(840), Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect.Height);
  // Print Selected must stay reachable at the smallest size.
  Constraints.MinWidth := Min(DpiValue(1220), Width);
  Constraints.MinHeight := Min(DpiValue(760), Height);
  BuildLayout;
  OnShow := FormShown;
  OnResize := FormResized;
  OnCloseQuery := FormCloseQuery;
  OnKeyDown := FormKeyDown;
  UpdateControls;
end;

destructor TPrintCenterForm.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FStatusTimer <> nil then FStatusTimer.Enabled := False;
  CancelWorkerForClose;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  FComplete := nil;
  if FStatusController <> nil then
  begin
    FStatusController.Free;
    FStatusController := nil;
  end;
  if FController <> nil then
  begin
    FController.ReleasePreviewResources;
    FController.Free;
    FController := nil;
  end;
  if FQueueController <> nil then
  begin
    FQueueController.Free;
    FQueueController := nil;
  end;
  inherited;
end;

function TPrintCenterForm.DpiValue(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

function TPrintCenterForm.AddLabel(Parent: TWinControl; const Caption: string;
  X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Parent;
  Result.Caption := Caption;
  Result.AutoSize := False;
  Result.WordWrap := True;
  Result.ShowAccelChar := False; // Customer names may contain "&".
  Result.Anchors := [akLeft, akTop];
  Result.SetBounds(DpiValue(X), DpiValue(Y), DpiValue(W), DpiValue(H));
end;

function TPrintCenterForm.AddButton(Parent: TWinControl; const Caption: string;
  X, Y, W: Integer; Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := Parent;
  Result.Caption := Caption;
  Result.Anchors := [akLeft, akTop];
  Result.SetBounds(DpiValue(X), DpiValue(Y), DpiValue(W), DpiValue(28));
  Result.OnClick := Handler;
end;

function TPrintCenterForm.AddEdit(Parent: TWinControl; X, Y, W: Integer): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := Parent;
  Result.Anchors := [akLeft, akTop];
  Result.SetBounds(DpiValue(X), DpiValue(Y), DpiValue(W), DpiValue(26));
end;

function TPrintCenterForm.AddHeading(Parent: TWinControl; const Caption: string;
  X, Y, W: Integer): TLabel;
begin
  Result := AddLabel(Parent, Caption, X, Y, W, 18);
  Result.Font.Style := [fsBold];
end;

procedure TPrintCenterForm.SetColumnWidths(Grid: TStringGrid; const Widths: array of Integer);
var
  Index: Integer;
begin
  for Index := 0 to High(Widths) do Grid.ColWidths[Index] := DpiValue(Widths[Index]);
end;

// Shares the free height between the dispatch list, the products and the boxes.
procedure TPrintCenterForm.FormResized(Sender: TObject);
var
  Free, ListHeight: Integer;
begin
  if (PreviewPanel = nil) or (PrintTab.ClientHeight <= 0) then Exit;
  Free := PrintTab.ClientHeight - DispatchFilterPanel.Height + DispatchList.Height -
    SummaryPanel.Height - StepPanel.Height;
  ListHeight := EnsureRange(Free div 4, DpiValue(48), DpiValue(170));
  DispatchFilterPanel.Height := DispatchFilterPanel.Height - DispatchList.Height + ListHeight;
  DispatchList.Height := ListHeight;
  ProductPanel.Height := Max(DpiValue(80), (Free - ListHeight) * 2 div 5);
end;

procedure TPrintCenterForm.BuildLayout;
var
  FilterLabel: TLabel;
  GridCol: Integer;
  Toolbar: TPanel;
  RecoveryRow: TPanel;
begin
  Toolbar := TPanel.Create(Self);
  Toolbar.Parent := Self;
  Toolbar.Align := alTop;
  Toolbar.Height := DpiValue(42);
  Toolbar.BevelOuter := bvNone;
  TitleLabel := AddLabel(Toolbar, 'Print Center', 12, 8, 160, 26);
  TitleLabel.Font.Size := 14;
  TitleLabel.Font.Style := [fsBold];
  RefreshButton := AddButton(Toolbar, '&Refresh', 178, 7, 90, RefreshClick);
  StatusLabel := AddLabel(Toolbar, 'Ready', 284, 6, 900, 32);
  StatusLabel.Layout := tlCenter;

  TestModePanel := TPanel.Create(Self);
  TestModePanel.Parent := Self;
  TestModePanel.Align := alTop;
  TestModePanel.Height := DpiValue(30);
  TestModePanel.BevelOuter := bvNone;
  TestModePanel.Visible := False;
  TestModeLabel := AddLabel(TestModePanel, '', 12, 6, 1180, 20);
  TestModeLabel.Font.Style := [fsBold];
  TestModeLabel.ShowAccelChar := False;

  // One plain line says whether printing is possible; the rest is for support.
  StatusPanel := TPanel.Create(Self);
  StatusPanel.Parent := Self;
  StatusPanel.Top := Toolbar.Height;
  StatusPanel.Align := alTop;
  StatusPanel.Height := DpiValue(34);
  StatusPanel.BevelOuter := bvNone;
  StatusOverallLabel := AddHeading(StatusPanel, 'Printing status: not available', 12, 8, 730);
  StatusStaleLabel := AddLabel(StatusPanel, 'Not checked yet', 750, 8, 300, 18);
  StatusDetailsButton := AddButton(StatusPanel, 'Show &diagnostics', 1060, 2, 132, StatusDetailsClick);
  DetailsPanel := TPanel.Create(Self);
  DetailsPanel.Parent := StatusPanel;
  DetailsPanel.BevelOuter := bvNone;
  DetailsPanel.Visible := False;
  DetailsPanel.SetBounds(0, DpiValue(34), DpiValue(1200), DpiValue(230));
  StatusHeaderLabel := AddHeading(DetailsPanel,
    'Technical details for support (information only; the database checks again before anything is printed)',
    12, 6, 700);
  StatusRefreshButton := AddButton(DetailsPanel, 'Chec&k again', 1060, 2, 132, StatusRefreshClick);
  AgentLabel := AddLabel(DetailsPanel, 'Agent: unavailable', 12, 30, 380, 18);
  PrinterLabel := AddLabel(DetailsPanel, 'Printer: unavailable', 400, 30, 420, 18);
  QueueLabel := AddLabel(DetailsPanel, 'Queue: unavailable', 830, 30, 360, 18);
  StatusDatabaseLabel := AddLabel(DetailsPanel, 'Database: unknown', 12, 48, 380, 18);
  StatusAgentLabel := AddLabel(DetailsPanel, 'Agent: unknown', 400, 48, 420, 18);
  StatusHeartbeatLabel := AddLabel(DetailsPanel, 'Heartbeat: unknown', 830, 48, 360, 18);
  StatusQueueLabel := AddLabel(DetailsPanel, 'Queue: unknown', 12, 66, 380, 18);
  StatusBindingLabel := AddLabel(DetailsPanel, 'Binding: not selected', 400, 66, 420, 18);
  StatusBlockingLabel := AddLabel(DetailsPanel, 'Primary blocker: unavailable', 830, 66, 360, 18);
  StatusProfileStockLabel := AddLabel(DetailsPanel, 'Profile/Stock: unknown', 12, 84, 540, 18);
  StatusBackendPrinterLabel := AddLabel(DetailsPanel, 'Backend/Printer: unknown', 560, 84, 630, 18);
  StatusLastRefreshLabel := AddLabel(DetailsPanel, 'Last refresh: never', 12, 102, 1180, 18);
  StatusDetailsMemo := TMemo.Create(Self);
  StatusDetailsMemo.Parent := DetailsPanel;
  StatusDetailsMemo.ReadOnly := True;
  StatusDetailsMemo.ScrollBars := ssVertical;
  StatusDetailsMemo.WordWrap := True;
  StatusDetailsMemo.Visible := False;
  StatusDetailsMemo.SetBounds(DpiValue(12), DpiValue(124), DpiValue(1180), DpiValue(100));

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.Align := alClient;
  PrintTab := TTabSheet.Create(Pages);
  PrintTab.PageControl := Pages;
  PrintTab.Caption := 'Print';
  QueueTab := TTabSheet.Create(Pages);
  QueueTab.PageControl := Pages;
  QueueTab.Caption := 'Queue && Recovery';

  DispatchFilterPanel := TPanel.Create(PrintTab);
  DispatchFilterPanel.Parent := PrintTab;
  DispatchFilterPanel.Align := alTop;
  DispatchFilterPanel.Height := DpiValue(120);
  DispatchFilterPanel.BevelOuter := bvNone;
  AddHeading(DispatchFilterPanel, '1. Find the dispatch', 8, 4, 300);
  FilterLabel := AddLabel(DispatchFilterPanel, 'Dispatch no.', 8, 24, 110, 18);
  DispatchNumberEdit := AddEdit(DispatchFilterPanel, 8, 42, 110);
  FilterLabel.FocusControl := DispatchNumberEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'Customer', 126, 24, 150, 18);
  CustomerEdit := AddEdit(DispatchFilterPanel, 126, 42, 150);
  FilterLabel.FocusControl := CustomerEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'PO number', 284, 24, 130, 18);
  POEdit := AddEdit(DispatchFilterPanel, 284, 42, 130);
  FilterLabel.FocusControl := POEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'Product', 422, 24, 140, 18);
  ProductEdit := AddEdit(DispatchFilterPanel, 422, 42, 140);
  FilterLabel.FocusControl := ProductEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'From date', 570, 24, 130, 18);
  FromEdit := AddEdit(DispatchFilterPanel, 570, 42, 130);
  FilterLabel.FocusControl := FromEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'To date', 708, 24, 130, 18);
  ToEdit := AddEdit(DispatchFilterPanel, 708, 42, 130);
  FilterLabel.FocusControl := ToEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'State', 846, 24, 100, 18);
  StateCombo := TComboBox.Create(Self);
  StateCombo.Parent := DispatchFilterPanel;
  StateCombo.Style := csDropDownList;
  StateCombo.Items.Add('Issued');
  StateCombo.Items.Add('Draft');
  StateCombo.Items.Add('Closed');
  StateCombo.Items.Add('Cancelled');
  StateCombo.ItemIndex := 0;
  StateCombo.SetBounds(DpiValue(846), DpiValue(42), DpiValue(164), DpiValue(26));
  FilterLabel.FocusControl := StateCombo;
  IncludeHistoryCheck := TCheckBox.Create(Self);
  IncludeHistoryCheck.Parent := DispatchFilterPanel;
  IncludeHistoryCheck.Caption := 'Show drafts, closed and cancelled too';
  IncludeHistoryCheck.SetBounds(DpiValue(846), DpiValue(2), DpiValue(300), DpiValue(20));
  IncludeHistoryCheck.OnClick := HistoryClick;
  SearchButton := AddButton(DispatchFilterPanel, '&Search', 1018, 41, 82, SearchClick);
  SearchButton.Default := False;
  OpenDispatchButton := AddButton(DispatchFilterPanel, '&Open', 1108, 41, 82, OpenDispatchClick);
  DispatchList := TListView.Create(Self);
  DispatchList.Parent := DispatchFilterPanel;
  DispatchList.SetBounds(DpiValue(8), DpiValue(74), DpiValue(1100), DpiValue(44));
  DispatchList.Align := alBottom;
  DispatchList.ViewStyle := vsReport;
  DispatchList.ReadOnly := True;
  DispatchList.RowSelect := True;
  DispatchList.HideSelection := False;
  DispatchList.MultiSelect := False;
  DispatchList.OnDblClick := DispatchListDblClick;
  DispatchList.OnSelectItem := DispatchListSelect;
  with DispatchList.Columns.Add do begin Caption := 'Dispatch'; Width := DpiValue(120); end;
  with DispatchList.Columns.Add do begin Caption := 'Customer'; Width := DpiValue(220); end;
  with DispatchList.Columns.Add do begin Caption := 'PO number'; Width := DpiValue(130); end;
  with DispatchList.Columns.Add do begin Caption := 'Date'; Width := DpiValue(96); end;
  with DispatchList.Columns.Add do begin Caption := 'State'; Width := DpiValue(90); end;
  with DispatchList.Columns.Add do begin Caption := 'Revision'; Width := DpiValue(70); end;

  SummaryPanel := TPanel.Create(PrintTab);
  SummaryPanel.Parent := PrintTab;
  SummaryPanel.Align := alBottom;
  SummaryPanel.Height := DpiValue(144);
  SummaryPanel.BevelOuter := bvNone;
  AddHeading(SummaryPanel, '3. Choose the printer and print', 8, 6, 300);
  FilterLabel := AddLabel(SummaryPanel, 'Printer', 8, 26, 80, 18);
  BindingInfoLabel := AddLabel(SummaryPanel, 'No printer chosen.', 92, 26, 580, 18);
  BindingCombo := TComboBox.Create(Self);
  BindingCombo.Parent := SummaryPanel;
  BindingCombo.Style := csDropDownList;
  BindingCombo.Items.Add('Choose a printer');
  BindingCombo.ItemIndex := 0;
  BindingCombo.SetBounds(DpiValue(8), DpiValue(44), DpiValue(540), DpiValue(26));
  BindingCombo.OnChange := BindingChanged;
  FilterLabel.FocusControl := BindingCombo;
  BindingRefreshButton := AddButton(SummaryPanel, 'F&ind printers', 556, 43, 110, BindingRefreshClick);
  FilterLabel := AddLabel(SummaryPanel, 'Copies of each label', 690, 26, 140, 18);
  CopiesEdit := AddEdit(SummaryPanel, 690, 44, 64);
  CopiesEdit.Text := '1';
  FilterLabel.FocusControl := CopiesEdit;
  SetCopiesButton := AddButton(SummaryPanel, 'Set copies', 762, 43, 86, SetCopiesClick);
  ConfirmCopiesButton := AddButton(SummaryPanel, 'Confirm copies', 856, 43, 110, ConfirmCopiesClick);
  PrintSelectedButton := AddButton(SummaryPanel, 'Print Selected...', 1042, 43, 150, PrintSelectedClick);
  PrintSelectedButton.Font.Style := [fsBold];
  SummaryLabel := AddLabel(SummaryPanel, 'No boxes ticked.', 8, 78, 1180, 18);
  WarningsLabel := AddLabel(SummaryPanel, '', 8, 96, 1180, 46);
  PrintSelectedButton.Default := False;

  MainPanel := TPanel.Create(PrintTab);
  MainPanel.Parent := PrintTab;
  MainPanel.Align := alClient;
  MainPanel.BevelOuter := bvNone;
  StepPanel := TPanel.Create(MainPanel);
  StepPanel.Parent := MainPanel;
  StepPanel.Align := alTop;
  StepPanel.Height := DpiValue(44);
  StepPanel.BevelOuter := bvNone;
  AddHeading(StepPanel, '2. Tick the boxes to print', 8, 6, 300);
  HeaderLabel := AddLabel(StepPanel, 'No dispatch is open.', 8, 24, 1180, 18);
  LeftPanel := TPanel.Create(MainPanel);
  LeftPanel.Parent := MainPanel;
  LeftPanel.Align := alLeft;
  LeftPanel.Width := DpiValue(640);
  LeftPanel.BevelOuter := bvNone;
  ProductPanel := TPanel.Create(LeftPanel);
  ProductPanel.Parent := LeftPanel;
  ProductPanel.Align := alTop;
  ProductPanel.Height := DpiValue(238);
  ProductPanel.BevelOuter := bvNone;
  ProductGrid := TStringGrid.Create(Self);
  ProductGrid.Parent := ProductPanel;
  ProductGrid.Align := alClient;
  ProductGrid.RowCount := 2;
  ProductGrid.ColCount := 6;
  ProductGrid.FixedRows := 1;
  ProductGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing];
  ProductGrid.OnMouseDown := GridMouseDown;
  ProductGrid.OnMouseUp := GridMouseUp;
  ProductGrid.OnKeyPress := ProductGridKeyPress;
  for GridCol := 0 to 5 do ProductGrid.Cols[GridCol].Text := '';
  ProductGrid.Cells[0, 0] := 'Print';
  ProductGrid.Cells[1, 0] := 'Product code';
  ProductGrid.Cells[2, 0] := 'Product';
  ProductGrid.Cells[3, 0] := 'Quantity';
  ProductGrid.Cells[4, 0] := 'Boxes';
  ProductGrid.Cells[5, 0] := 'Ticked';
  SetColumnWidths(ProductGrid, [62, 112, 224, 92, 52, 60]);
  GridSplitter := TSplitter.Create(Self);
  GridSplitter.Parent := LeftPanel;
  GridSplitter.Align := alTop;
  GridSplitter.Height := 4;
  BoxPanel := TPanel.Create(LeftPanel);
  BoxPanel.Parent := LeftPanel;
  BoxPanel.Align := alClient;
  BoxPanel.BevelOuter := bvNone;
  BoxGrid := TStringGrid.Create(Self);
  BoxGrid.Parent := BoxPanel;
  BoxGrid.Align := alClient;
  BoxGrid.RowCount := 2;
  BoxGrid.ColCount := 6;
  BoxGrid.FixedRows := 1;
  BoxGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing];
  BoxGrid.OnMouseDown := GridMouseDown;
  BoxGrid.OnMouseUp := GridMouseUp;
  BoxGrid.OnKeyPress := BoxGridKeyPress;
  BoxGrid.Cells[0, 0] := 'Print';
  BoxGrid.Cells[1, 0] := 'Box';
  BoxGrid.Cells[2, 0] := 'Quantity';
  BoxGrid.Cells[3, 0] := 'Packing details';
  BoxGrid.Cells[4, 0] := 'Print status';
  BoxGrid.Cells[5, 0] := 'Label';
  SetColumnWidths(BoxGrid, [46, 66, 62, 174, 100, 160]);
  MainSplitter := TSplitter.Create(Self);
  MainSplitter.Parent := MainPanel;
  MainSplitter.Align := alLeft;
  MainSplitter.Width := 6;
  PreviewPanel := TPanel.Create(MainPanel);
  PreviewPanel.Parent := MainPanel;
  PreviewPanel.Align := alClient;
  PreviewPanel.BevelOuter := bvNone;
  PreviewToolbar := TPanel.Create(PreviewPanel);
  PreviewToolbar.Parent := PreviewPanel;
  PreviewToolbar.Align := alTop;
  PreviewToolbar.Height := DpiValue(74);
  PreviewToolbar.BevelOuter := bvNone;
  FirstButton := AddButton(PreviewToolbar, '&First', 6, 4, 52, PreviewNavigate);
  FirstButton.Tag := 0;
  PreviousButton := AddButton(PreviewToolbar, '&Prev', 62, 4, 52, PreviewNavigate);
  PreviousButton.Tag := 1;
  NextButton := AddButton(PreviewToolbar, '&Next', 118, 4, 52, PreviewNavigate);
  NextButton.Tag := 2;
  LastButton := AddButton(PreviewToolbar, '&Last', 174, 4, 52, PreviewNavigate);
  LastButton.Tag := 3;
  FilterLabel := AddLabel(PreviewToolbar, 'Box', 236, 8, 30, 18);
  PreviewBoxEdit := AddEdit(PreviewToolbar, 268, 4, 52);
  FilterLabel.FocusControl := PreviewBoxEdit;
  GoButton := AddButton(PreviewToolbar, '&Go', 326, 4, 48, PreviewGoClick);
  GoButton.Tag := 4;
  FitButton := AddButton(PreviewToolbar, 'Fit', 6, 40, 52, PreviewZoomClick);
  FitButton.Tag := 0;
  ZoomOutButton := AddButton(PreviewToolbar, 'Zoom out', 62, 40, 76, PreviewZoomClick);
  ZoomOutButton.Tag := 10;
  ZoomInButton := AddButton(PreviewToolbar, 'Zoom in', 142, 40, 76, PreviewZoomClick);
  ZoomInButton.Tag := 11;
  PreviewPositionLabel := AddLabel(PreviewToolbar, 'No slip shown', 230, 44, 200, 20);
  StockLabel := AddLabel(PreviewPanel, '', 4, 66, 420, 20);
  StockLabel.Align := alBottom;
  StockLabel.Height := DpiValue(20);
  PreviewScroll := TScrollBox.Create(Self);
  PreviewScroll.Parent := PreviewPanel;
  PreviewScroll.Align := alClient;
  PreviewScroll.Color := clBtnFace;
  PreviewScroll.OnResize := PreviewResize;
  PreviewImage := TImage.Create(Self);
  PreviewImage.Parent := PreviewScroll;
  PreviewImage.Stretch := True;
  PreviewImage.Visible := False;

  // Queue and recovery tab.
  QueueFilterPanel := TPanel.Create(QueueTab);
  QueueFilterPanel.Parent := QueueTab;
  QueueFilterPanel.Align := alTop;
  QueueFilterPanel.Height := DpiValue(154);
  QueueFilterPanel.BevelOuter := bvNone;
  FilterLabel := AddLabel(QueueFilterPanel, 'Job number', 8, 4, 90, 18);
  QueueJobEdit := AddEdit(QueueFilterPanel, 8, 22, 90);
  FilterLabel.FocusControl := QueueJobEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Dispatch no.', 106, 4, 120, 18);
  QueueDispatchEdit := AddEdit(QueueFilterPanel, 106, 22, 120);
  FilterLabel.FocusControl := QueueDispatchEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Request ID', 234, 4, 200, 18);
  QueueRequestEdit := AddEdit(QueueFilterPanel, 234, 22, 220);
  QueueRequestEdit.MaxLength := 36;
  FilterLabel.FocusControl := QueueRequestEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Customer', 462, 4, 130, 18);
  QueueCustomerEdit := AddEdit(QueueFilterPanel, 462, 22, 150);
  FilterLabel.FocusControl := QueueCustomerEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Requested by', 620, 4, 110, 18);
  QueueRequesterEdit := AddEdit(QueueFilterPanel, 620, 22, 140);
  QueueRequesterEdit.MaxLength := 80;
  FilterLabel.FocusControl := QueueRequesterEdit;
  AddLabel(QueueFilterPanel, 'State', 768, 4, 130, 18);
  QueueStatusCombo := TComboBox.Create(Self);
  QueueStatusCombo.Parent := QueueFilterPanel;
  QueueStatusCombo.Style := csDropDownList;
  QueueStatusCombo.Items.Add('Any');
  QueueStatusCombo.Items.Add('Prepared');
  QueueStatusCombo.Items.Add('Processing');
  QueueStatusCombo.Items.Add('Submitted');
  QueueStatusCombo.Items.Add('Failed, not printed');
  QueueStatusCombo.Items.Add('Unknown');
  QueueStatusCombo.Items.Add('Cancelled');
  QueueStatusCombo.Items.Add('Confirmed on paper');
  QueueStatusCombo.Items.Add('Needs attention');
  QueueStatusCombo.ItemIndex := 0;
  QueueStatusCombo.SetBounds(DpiValue(768), DpiValue(22), DpiValue(150), DpiValue(26));
  QueueRefreshButton := AddButton(QueueFilterPanel, 'S&how jobs', 926, 20, 112, QueueRefreshClick);
  QueueLookupButton := AddButton(QueueFilterPanel, '&Open job', 1046, 20, 112, QueueLookupClick);
  FilterLabel := AddLabel(QueueFilterPanel, 'From date', 8, 56, 110, 18);
  QueueFromEdit := AddEdit(QueueFilterPanel, 8, 74, 120);
  FilterLabel.FocusControl := QueueFromEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'To date', 136, 56, 110, 18);
  QueueToEdit := AddEdit(QueueFilterPanel, 136, 74, 120);
  FilterLabel.FocusControl := QueueToEdit;
  QueueRecoveryCheck := TCheckBox.Create(Self);
  QueueRecoveryCheck.Parent := QueueFilterPanel;
  QueueRecoveryCheck.Caption := 'Only jobs that need attention';
  QueueRecoveryCheck.SetBounds(DpiValue(266), DpiValue(76), DpiValue(300), DpiValue(24));
  QueueNextPageButton := AddButton(QueueFilterPanel, 'Next &page', 926, 72, 112, QueueNextPageClick);
  QueueGapLabel := AddLabel(QueueFilterPanel,
    'Choose "Show jobs", then double-click a job. "Submitted" means sent to the printer; it does not prove that the label came out.',
    8, 106, 1100, 40);

  QueueGrid := TStringGrid.Create(Self);
  QueueGrid.Parent := QueueTab;
  QueueGrid.Align := alTop;
  QueueGrid.Height := DpiValue(200);
  QueueGrid.FixedRows := 1;
  QueueGrid.RowCount := 2;
  QueueGrid.ColCount := 20;
  QueueGrid.ScrollBars := ssBoth;
  QueueGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing];
  QueueGrid.Cells[0, 0] := 'Job';
  QueueGrid.Cells[1, 0] := 'Request ID';
  QueueGrid.Cells[2, 0] := 'Dispatch';
  QueueGrid.Cells[3, 0] := 'Customer';
  QueueGrid.Cells[4, 0] := 'Requested by';
  QueueGrid.Cells[5, 0] := 'Requested (UTC)';
  QueueGrid.Cells[6, 0] := 'Type';
  QueueGrid.Cells[7, 0] := 'Labels';
  QueueGrid.Cells[8, 0] := 'Copies';
  QueueGrid.Cells[9, 0] := 'Prepared';
  QueueGrid.Cells[10, 0] := 'Processing';
  QueueGrid.Cells[11, 0] := 'Submitted';
  QueueGrid.Cells[12, 0] := 'Failed';
  QueueGrid.Cells[13, 0] := 'Unknown';
  QueueGrid.Cells[14, 0] := 'Cancelled';
  QueueGrid.Cells[15, 0] := 'Confirmed on paper';
  QueueGrid.Cells[16, 0] := 'State';
  QueueGrid.Cells[17, 0] := 'Needs attention';
  QueueGrid.Cells[18, 0] := 'Problem';
  QueueGrid.Cells[19, 0] := 'Last activity (UTC)';
  QueueGrid.OnDblClick := QueueGridDblClick;
  SetColumnWidths(QueueGrid, [60, 256, 110, 160, 110, 126, 120, 50, 50, 62, 72,
    66, 72, 78, 66, 126, 110, 116, 220, 126]);

  AttemptGrid := TStringGrid.Create(Self);
  AttemptGrid.Parent := QueueTab;
  AttemptGrid.Align := alClient;
  AttemptGrid.FixedRows := 1;
  AttemptGrid.RowCount := 2;
  AttemptGrid.ColCount := 12;
  AttemptGrid.ScrollBars := ssBoth;
  AttemptGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing];
  AttemptGrid.Cells[0, 0] := 'Attempt';
  AttemptGrid.Cells[1, 0] := 'Job';
  AttemptGrid.Cells[2, 0] := 'Job line';
  AttemptGrid.Cells[3, 0] := 'Label';
  AttemptGrid.Cells[4, 0] := 'Copy';
  AttemptGrid.Cells[5, 0] := 'Earlier attempt';
  AttemptGrid.Cells[6, 0] := 'State';
  AttemptGrid.Cells[7, 0] := 'Decision';
  AttemptGrid.Cells[8, 0] := 'Reason for decision';
  AttemptGrid.Cells[9, 0] := 'Problem';
  AttemptGrid.Cells[10, 0] := 'Seen on paper / wasted';
  AttemptGrid.Cells[11, 0] := 'What is needed / last seen';
  SetColumnWidths(AttemptGrid, [60, 60, 60, 60, 46, 90, 90, 100, 160, 160, 220, 260]);
  QueueDetailLabel := AddLabel(QueueTab, 'Double-click a job, or enter its number and choose Open job, to see each label.', 8, 8, 500, 20);
  QueueDetailLabel.Align := alTop;
  RecoveryPanel := TPanel.Create(QueueTab);
  RecoveryPanel.Parent := QueueTab;
  RecoveryPanel.Align := alBottom;
  RecoveryPanel.Height := DpiValue(126);
  RecoveryPanel.BevelOuter := bvNone;
  FilterLabel := AddLabel(RecoveryPanel, 'Why replace', 8, 4, 150, 18);
  RecoveryCategoryCombo := TComboBox.Create(Self);
  RecoveryCategoryCombo.Parent := RecoveryPanel;
  RecoveryCategoryCombo.Style := csDropDownList;
  RecoveryCategoryCombo.Items.Add('Label is damaged');
  RecoveryCategoryCombo.Items.Add('Label is missing');
  RecoveryCategoryCombo.ItemIndex := 0;
  RecoveryCategoryCombo.SetBounds(DpiValue(8), DpiValue(22), DpiValue(150), DpiValue(26));
  FilterLabel.FocusControl := RecoveryCategoryCombo;
  FilterLabel := AddLabel(RecoveryPanel, 'Reason', 168, 4, 180, 18);
  RecoveryReasonEdit := AddEdit(RecoveryPanel, 168, 22, 180);
  RecoveryReasonEdit.MaxLength := 200;
  FilterLabel.FocusControl := RecoveryReasonEdit;
  FilterLabel := AddLabel(RecoveryPanel, 'What you checked', 358, 4, 210, 18);
  RecoveryEvidenceEdit := AddEdit(RecoveryPanel, 358, 22, 210);
  RecoveryEvidenceEdit.MaxLength := 180;
  FilterLabel.FocusControl := RecoveryEvidenceEdit;
  FilterLabel := AddLabel(RecoveryPanel, 'Earlier attempt', 578, 4, 110, 18);
  RecoveryPriorEdit := AddEdit(RecoveryPanel, 578, 22, 90);
  FilterLabel.FocusControl := RecoveryPriorEdit;
  FilterLabel := AddLabel(RecoveryPanel, 'Unknown label', 678, 4, 130, 18);
  DecisionCombo := TComboBox.Create(Self);
  DecisionCombo.Parent := RecoveryPanel;
  DecisionCombo.Style := csDropDownList;
  DecisionCombo.Items.Add('Do not reprint');
  DecisionCombo.Items.Add('Replace it');
  DecisionCombo.ItemIndex := 0;
  DecisionCombo.SetBounds(DpiValue(678), DpiValue(22), DpiValue(116), DpiValue(26));
  FilterLabel.FocusControl := DecisionCombo;
  FilterLabel := AddLabel(RecoveryPanel, 'Unsettled request', 804, 4, 130, 18);
  JournalActionCombo := TComboBox.Create(Self);
  JournalActionCombo.Parent := RecoveryPanel;
  JournalActionCombo.Style := csDropDownList;
  JournalActionCombo.Items.Add('I checked: it was received');
  JournalActionCombo.Items.Add('I checked: it is not there');
  JournalActionCombo.ItemIndex := 0;
  JournalActionCombo.SetBounds(DpiValue(804), DpiValue(22), DpiValue(190), DpiValue(26));
  FilterLabel.FocusControl := JournalActionCombo;
  RecoveryRow := TPanel.Create(RecoveryPanel);
  RecoveryRow.Parent := RecoveryPanel;
  RecoveryRow.Align := alBottom;
  RecoveryRow.Height := DpiValue(42);
  RecoveryRow.BevelOuter := bvNone;
  CancelQueueButton := AddButton(RecoveryRow, 'Cancel rest of the job', 8, 6, 170, QueueActionClick);
  CancelQueueButton.Tag := 1;
  ReconcileButton := AddButton(RecoveryRow, 'Decide unknown', 186, 6, 132, QueueActionClick);
  ReconcileButton.Tag := 2;
  ConfirmPhysicalButton := AddButton(RecoveryRow, 'Label came out', 326, 6, 108, QueueActionClick);
  ConfirmPhysicalButton.Tag := 3;
  VoidWasteButton := AddButton(RecoveryRow, 'Wasted', 442, 6, 88, QueueActionClick);
  VoidWasteButton.Tag := 4;
  ResolveJournalButton := AddButton(RecoveryRow, 'Settle request', 538, 6, 106, QueueActionClick);
  ResolveJournalButton.Tag := 5;
  PrepareReplacementButton := AddButton(RecoveryRow, 'Prepare replacement', 652, 6, 132, PrepareReplacementClick);
  SubmitPreparedButton := AddButton(RecoveryRow, 'Print prepared', 792, 6, 112, SubmitPreparedClick);

  // Captions must not disappear while a panel is repainted.
  Toolbar.DoubleBuffered := True;
  Toolbar.ParentBackground := False;
  TestModePanel.DoubleBuffered := True;
  TestModePanel.ParentBackground := False;
  StatusPanel.DoubleBuffered := True;
  StatusPanel.ParentBackground := False;
  DispatchFilterPanel.DoubleBuffered := True;
  StepPanel.DoubleBuffered := True;
  SummaryPanel.DoubleBuffered := True;
  PreviewToolbar.DoubleBuffered := True;
  QueueFilterPanel.DoubleBuffered := True;
  RecoveryPanel.DoubleBuffered := True;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 80;
  FTimer.OnTimer := CheckWorker;
  FStatusTimer := TTimer.Create(Self);
  FStatusTimer.Enabled := False;
  FStatusTimer.Interval := OperationalStatusBasePollIntervalMs;
  FStatusTimer.OnTimer := StatusTimerTick;
  Pages.ActivePage := PrintTab;
end;

procedure TPrintCenterForm.Configure(const Controller: TPrintCenterController;
  const QueueController: TPrintCenterQueueController);
begin
  Configure(Controller, QueueController, nil);
end;

procedure TPrintCenterForm.Configure(const Controller: TPrintCenterController;
  const QueueController: TPrintCenterQueueController;
  const StatusController: TPrintStatusController);
begin
  FController := Controller;
  FQueueController := QueueController;
  if (FStatusController <> nil) and (FStatusController <> StatusController) then
    FStatusController.Free;
  FStatusController := StatusController;
  if FController <> nil then
  begin
    FAuth := FController.Authorization;
    FPolicy := FController.Policy;
    FBinding := FController.Binding;
  end;
  if FStatusController <> nil then
  begin
    FStatusController.ApplyAuthorization(FAuth);
    if FStatusTimer <> nil then
    begin
      FStatusTimer.Interval := 250;
      FStatusTimer.Enabled := not FClosing;
    end;
  end
  else if FStatusTimer <> nil then
  begin
    FStatusTimer.Enabled := False;
  end;
  UpdateControls;
  UpdateStatus;
  UpdateOperationalStatus;
end;

procedure TPrintCenterForm.UpdateTestModeNotice;
begin
  if (TestModePanel = nil) or (TestModeLabel = nil) then Exit;
  if (FController <> nil) and FController.TestModeActive then
  begin
    TestModePanel.Visible := True;
    TestModeLabel.Caption := FController.TestModeNotice +
      ' - this window uses a guarded test session; normal printing remains off.';
  end
  else
  begin
    TestModePanel.Visible := False;
    TestModeLabel.Caption := '';
  end;
end;

procedure TPrintCenterForm.ShowStatus(const Text: string);
begin
  if StatusLabel <> nil then StatusLabel.Caption := Text;
end;

procedure TPrintCenterForm.RequestDispatch(const DispatchUUID: TGUID);
begin
  FInitialDispatch := DispatchUUID;
end;

procedure TPrintCenterForm.FormShown(Sender: TObject);
begin
  if FFirstShow then Exit;
  FFirstShow := True;
  UpdateStatus;
  if not IsEqualGUID(FInitialDispatch, TGUID.Empty) then
    LoadDispatchByUUID(FInitialDispatch)
  else
    SearchClick(nil);
end;

procedure TPrintCenterForm.FormCloseQuery(Sender: TObject; var CanClose: Boolean);
begin
  if FStatusTimer <> nil then FStatusTimer.Enabled := False;
  if FWorker <> nil then
  begin
    FCancelRequested := True;
    FClosing := True;
    if FController <> nil then FController.CancelRequests;
    if FQueueController <> nil then FQueueController.CancelRequests;
    if FStatusController <> nil then FStatusController.CancelRequests;
    ShowStatus('Finishing the current step; the window will then close.');
    CanClose := False;
    Exit;
  end;
  CanClose := True;
end;

procedure TPrintCenterForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key <> VK_ESCAPE) or (FWorker = nil) or FClosing then Exit;
  case FWorkerKind of
    pcakSearch, pcakDispatch, pcakPreview, pcakQueue, pcakQueueDetail:
      begin
        FOperationCancelled := True;
        if FController <> nil then FController.CancelRequests;
        if FQueueController <> nil then FQueueController.CancelRequests;
        ShowStatus('Cancelling...');
      end;
    pcakStatus: ; // The automatic refresh is not an operator action.
  else
    // These may already have changed the queue; always show their outcome.
    ShowStatus('This step cannot be cancelled. Waiting for its result...');
  end;
  Key := 0;
end;

procedure TPrintCenterForm.RunAsync(Kind: TPrintCenterAsyncKind; Token: Int64;
  Work, Success: TProc);
var
  FailureText: string;
begin
  if FWorker <> nil then Exit;
  if (Kind = pcakStatus) and (FStatusTimer <> nil) then FStatusTimer.Enabled := False;
  FWorkerKind := Kind;
  FWorkerToken := Token;
  FailureText := '';
  FWorkerFailure := '';
  FOperationCancelled := False;
  FComplete :=
    procedure
    begin
      if FOperationCancelled then
        ShowStatus('Operation cancelled.')
      else if FailureText <> '' then
      begin
        ShowStatus(FailureText);
        FWorkerFailure := FailureText;
      end
      else if (not FCancelRequested) and Assigned(Success) then Success();
    end;
  FWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        Work();
      except
        on E: Exception do FailureText := E.Message;
      end;
    end);
  try
    FWorker.FreeOnTerminate := False;
    FTimer.Enabled := True;
    FFocusBefore := ActiveControl;
    UpdateControls;
    FWorker.Start;
  except
    FTimer.Enabled := False;
    FreeAndNil(FWorker);
    FComplete := nil;
    ShowStatus('The background operation could not be started.');
    UpdateControls;
  end;
end;

procedure TPrintCenterForm.CheckWorker(Sender: TObject);
begin
  if (FWorker = nil) or not FWorker.Finished then Exit;
  FTimer.Enabled := False;
  FreeAndNil(FWorker);
  FinishWorker;
end;

procedure TPrintCenterForm.FinishWorker;
var
  Complete: TProc;
  FinishedKind: TPrintCenterAsyncKind;
begin
  FinishedKind := FWorkerKind;
  Complete := FComplete;
  FComplete := nil;
  if Assigned(Complete) then Complete();
  if FCancelRequested then
  begin
    FClosing := True;
    Close;
    Exit;
  end;
  UpdateControls;
  // Disabling the focused control drops the focus; give it back, or the automatic
  // refresh would interrupt keyboard use every few seconds.
  if (FWorker = nil) and (ActiveControl = nil) and (FFocusBefore <> nil) and
     FFocusBefore.CanFocus then ActiveControl := FFocusBefore;
  if FinishedKind = pcakStatus then ScheduleStatusPoll;
end;

procedure TPrintCenterForm.CancelWorkerForClose;
begin
  FCancelRequested := True;
  if FStatusTimer <> nil then FStatusTimer.Enabled := False;
  if FController <> nil then FController.CancelRequests;
  if FQueueController <> nil then FQueueController.CancelRequests;
  if FStatusController <> nil then FStatusController.CancelRequests;
end;

procedure TPrintCenterForm.UpdateControls;
var
  CanAct, CanRecover: Boolean;
begin
  if FController = nil then
  begin
    if RefreshButton <> nil then RefreshButton.Enabled := False;
    if StatusRefreshButton <> nil then StatusRefreshButton.Enabled := False;
    if StatusDetailsButton <> nil then StatusDetailsButton.Enabled := False;
    Exit;
  end;
  CanAct := (FWorker = nil) and FAuth.CanPrepare;
  CanRecover := (FWorker = nil) and FAuth.IsSupervisor;
  RefreshButton.Enabled := FWorker = nil;
  SearchButton.Enabled := (FWorker = nil) and FAuth.CanSearch;
  IncludeHistoryCheck.Enabled := SearchButton.Enabled;
  StateCombo.Enabled := SearchButton.Enabled and not IncludeHistoryCheck.Checked;
  OpenDispatchButton.Enabled := (FWorker = nil) and FAuth.CanPreview and
    (DispatchList.ItemIndex >= 0);
  SetCopiesButton.Enabled := CanAct and (FController.SelectedLabelCount > 0);
  ConfirmCopiesButton.Enabled := CanAct and (FController.Copies > 1) and
    not FController.CopiesConfirmed;
  ConfirmCopiesButton.Visible := (FController.Copies > 1) and not FController.CopiesConfirmed;
  PrintSelectedButton.Enabled := (FWorker = nil) and (FController.SelectedLabelCount > 0);
  ProductGrid.Enabled := CanAct and (Length(FController.Boxes) > 0);
  BoxGrid.Enabled := CanAct and (Length(FController.Boxes) > 0);
  FirstButton.Enabled := (FWorker = nil) and (FController.NavigationCount > 0);
  PreviousButton.Enabled := FirstButton.Enabled;
  NextButton.Enabled := FirstButton.Enabled;
  LastButton.Enabled := FirstButton.Enabled;
  GoButton.Enabled := (FWorker = nil) and (Length(FController.Boxes) > 0);
  FitButton.Enabled := FWorker = nil;
  ZoomOutButton.Enabled := FWorker = nil;
  ZoomInButton.Enabled := FWorker = nil;
  BindingCombo.Enabled := (FWorker = nil) and (FController <> nil) and
    FController.BindingReaderAvailable;
  BindingRefreshButton.Enabled := (FWorker = nil) and (FController <> nil) and
    FController.BindingReaderAvailable;
  if StatusRefreshButton <> nil then
    StatusRefreshButton.Enabled := (FWorker = nil) and (FStatusController <> nil);
  if StatusDetailsButton <> nil then
    StatusDetailsButton.Enabled := FStatusController <> nil;
  QueueRefreshButton.Enabled := (FWorker = nil) and (FQueueController <> nil);
  QueueNextPageButton.Enabled := (FWorker = nil) and (FQueueController <> nil) and
    FQueuePage.HasMore and (FQueuePage.NextCursor > 0);
  QueueLookupButton.Enabled := (FWorker = nil) and (FQueueController <> nil);
  CancelQueueButton.Enabled := CanRecover;
  ReconcileButton.Enabled := CanRecover;
  ConfirmPhysicalButton.Enabled := (FWorker = nil) and FAuth.CanObservePhysical;
  VoidWasteButton.Enabled := (FWorker = nil) and FAuth.CanObservePhysical;
  ResolveJournalButton.Enabled := CanRecover;
  PrepareReplacementButton.Enabled := CanRecover and (FController.SelectedLabelCount > 0);
  SubmitPreparedButton.Enabled := (FWorker = nil) and
    (not IsEqualGUID(FController.PreparedUUID, TGUID.Empty)) and
    (not FController.RecoveryRequired);
end;

procedure TPrintCenterForm.UpdateStatus;
var
  Status: TPrintCenterAgentStatus;
begin
  UpdateTestModeNotice;
  if FController = nil then Exit;
  FBinding := FController.Binding;
  Status := FController.BuildAgentStatus;
  if Status.AgentAvailabilityKnown then AgentLabel.Caption := 'Agent: ' + Status.AgentAvailability
  else AgentLabel.Caption := 'Agent: unavailable';
  if IsValidPrintCenterBinding(FController.Binding) then
    PrinterLabel.Caption := 'Printer: ' + FController.Binding.QueueName + ' | profile ' +
      IntToStr(FController.Binding.ProfileID) + ' rev ' + IntToStr(FController.Binding.ProfileRevision) +
      ' | ' + FController.Binding.QualificationState
  else if FController.Binding.BindingHash <> '' then
    PrinterLabel.Caption := 'Printer binding blocked: ' +
      FController.Binding.QualificationState + ' / ' + FController.Binding.ApprovalStatus
  else PrinterLabel.Caption := 'Printer: no approved binding explicitly selected';
  if Status.QueueHoldKnown then
  begin
    if Status.QueueHeld then QueueLabel.Caption := 'Queue: HELD | ' + Status.BackendState
    else QueueLabel.Caption := 'Queue: not held | ' + Status.BackendState;
  end
  else QueueLabel.Caption := 'Queue: status unavailable | ' + Status.BackendState;
  UpdateBindingDisplay;
  if FStatusController <> nil then UpdateOperationalStatus;
end;

procedure TPrintCenterForm.UpdateOperationalStatus;
var
  Snapshot: TPrintOperationalSnapshot;
  Readiness: TPrintReadiness;
  Stale: Boolean;
  OutcomeText, DatabaseText, AgentText, HeartbeatText, QueueText,
  BindingText, ProfileStockText, BackendPrinterText, OverallText,
  BlockingText, LastRefreshText, StaleText: string;
  Lines: TStringBuilder;
  I: Integer;

  procedure AddDiag(const Text: string);
  begin
    Lines.AppendLine(Text);
  end;

begin
  if (StatusPanel = nil) or (StatusHeaderLabel = nil) then Exit;
  if FStatusController = nil then
  begin
    StatusStaleLabel.Caption := '';
    StatusDatabaseLabel.Caption := 'Database: unavailable';
    StatusAgentLabel.Caption := 'Agent: unavailable';
    StatusHeartbeatLabel.Caption := 'Heartbeat: unavailable';
    StatusQueueLabel.Caption := 'Queue: unavailable';
    StatusBindingLabel.Caption := 'Binding: unavailable';
    StatusProfileStockLabel.Caption := 'Profile/Stock: unavailable';
    StatusBackendPrinterLabel.Caption := 'Backend/Printer: unavailable';
    StatusOverallLabel.Caption := 'Printing status: not available';
    StatusBlockingLabel.Caption := 'Primary blocker: OPERATIONAL_STATUS_UNAVAILABLE';
    StatusLastRefreshLabel.Caption := 'Last refresh: never (protected status reader not configured)';
    StatusDetailsMemo.Text := 'The printing status is not available in this window.';
    StatusDetailsButton.Caption := 'Show &diagnostics';
    Exit;
  end;
  Snapshot := FStatusController.LastSnapshot;
  Readiness := FStatusController.LastReadiness;
  Stale := FStatusController.IsSnapshotStale;
  OutcomeText := PrintOperationalReadOutcomeCode(FStatusController.LastOutcome);
  if Snapshot.DatabaseServerObserved and (Snapshot.ObservedUTC > 0) then
    DatabaseText := 'Database: ' + DatabaseOperationalStateCode(Readiness.DatabaseState) +
      ' | server UTC ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Snapshot.ObservedUTC)
  else
    DatabaseText := 'Database: ' + DatabaseOperationalStateCode(Readiness.DatabaseState);
  // After a failed refresh the last values say nothing about the connection now.
  if Stale and FStatusController.HasLastSuccessfulRefresh then
    DatabaseText := 'Database: NOT CONFIRMED | last ' +
      FormatDateTime('yyyy-mm-dd hh:nn:ss', FStatusController.LastSuccessfulRefreshUTC) + ' UTC';
  AgentText := 'Agent: ' + AgentOperationalStateCode(Readiness.AgentState);
  if Snapshot.AgentConfigured then
    AgentText := AgentText + ' | auth ' + BoolToStr(Snapshot.AgentAuthorizationValid, True)
  else
    AgentText := AgentText + ' | not configured';
  if Readiness.HeartbeatAgeKnown then
    HeartbeatText := Format('Heartbeat: %s | age %d s / timeout %d s',
      [AgentOperationalStateCode(Readiness.AgentState), Readiness.HeartbeatAgeSeconds,
       Snapshot.HeartbeatTimeoutSeconds])
  else
    HeartbeatText := 'Heartbeat: ' + AgentOperationalStateCode(Readiness.AgentState) +
      ' | age unavailable';
  QueueText := 'Queue: ' + QueueOperationalStateCode(Readiness.QueueState) +
    ' | hold ' + SafeOperationalText(Snapshot.QueueHoldCategory, 24) +
    ' | recovery ' + BoolToStr(Snapshot.RecoveryRequired, True);
  BindingText := 'Binding: ' + BindingOperationalStateCode(Readiness.BindingState);
  if Snapshot.BindingQueueName <> '' then
    BindingText := BindingText + ' | queue ' + Snapshot.BindingQueueName;
  if Snapshot.BindingProfileID > 0 then
    BindingText := BindingText + Format(' | profile %d rev %d',
      [Snapshot.BindingProfileID, Snapshot.BindingProfileRevision]);
  ProfileStockText := 'Profile: ' + ProfileApprovalStateCode(Readiness.ProfileApprovalState) +
    ' | Stock: ' + StockOperationalStateCode(Readiness.StockState) +
    ' (process-only if unavailable)';
  BackendPrinterText := 'Backend: ' + BackendOperationalStateCode(Readiness.BackendState) +
    ' | Printer: ' + PrinterOperationalStateCode(Readiness.PrinterState) +
    ' (heartbeat is not printer readiness)';
  if not FStatusController.HasLastSuccessfulRefresh and
     (FStatusController.ConsecutiveFailures = 0) then
    OverallText := 'Checking whether printing is possible...'
  else if Readiness.SubmissionPreflightAvailable then
    OverallText := 'Ready to print. The database checks again when you print.'
  else
    OverallText := 'Printing is not possible. ' +
      SafeOperationalText(Readiness.PrimaryBlockingMessage, 160);
  if Readiness.PrimaryBlockingCode = 'PREFLIGHT_CHECKS_SATISFIED' then
    BlockingText := 'Primary blocker: none'
  else
    BlockingText := 'Primary blocker: ' +
      SafeOperationalText(Readiness.PrimaryBlockingCode, 64);
  if FStatusController.HasLastSuccessfulRefresh then
    LastRefreshText := Format(
      'Last DB-server observation: %s UTC | outcome: %s | failures: %d | detail: %s',
      [FormatDateTime('yyyy-mm-dd hh:nn:ss', FStatusController.LastSuccessfulRefreshUTC),
       OutcomeText, FStatusController.ConsecutiveFailures,
       SafeOperationalText(FStatusController.LastDetail, 140)])
  else
    LastRefreshText := 'No successful status refresh | outcome: ' + OutcomeText +
      ' | detail: ' + SafeOperationalText(FStatusController.LastDetail, 140);
  if not FStatusController.HasLastSuccessfulRefresh then
    StaleText := 'Not checked yet'
  else if Stale then
    StaleText := 'STALE - last checked ' + FormatDateTime('yyyy-mm-dd hh:nn',
      TTimeZone.Local.ToLocalTime(FStatusController.LastSuccessfulRefreshUTC))
  else
    StaleText := 'Checked ' + FormatDateTime('hh:nn:ss',
      TTimeZone.Local.ToLocalTime(FStatusController.LastSuccessfulRefreshUTC));

  StatusStaleLabel.Caption := StaleText;
  StatusDatabaseLabel.Caption := DatabaseText;
  StatusAgentLabel.Caption := AgentText;
  StatusHeartbeatLabel.Caption := HeartbeatText;
  StatusQueueLabel.Caption := QueueText;
  StatusBindingLabel.Caption := BindingText;
  StatusProfileStockLabel.Caption := ProfileStockText;
  StatusBackendPrinterLabel.Caption := BackendPrinterText;
  StatusOverallLabel.Caption := OverallText;
  StatusBlockingLabel.Caption := BlockingText;
  StatusLastRefreshLabel.Caption := LastRefreshText;
  if AgentLabel <> nil then
    AgentLabel.Caption := 'Agent: ' + AgentOperationalStateCode(Readiness.AgentState);
  if QueueLabel <> nil then
    QueueLabel.Caption := 'Queue: ' + QueueOperationalStateCode(Readiness.QueueState);
  if PrinterLabel <> nil then
    PrinterLabel.Caption := 'Printer: ' + BindingOperationalStateCode(Readiness.BindingState) +
      ' / ' + PrinterOperationalStateCode(Readiness.PrinterState);
  if Stale and (AgentLabel <> nil) and (QueueLabel <> nil) and (PrinterLabel <> nil) then
  begin
    AgentLabel.Caption := AgentLabel.Caption + ' (stale)';
    QueueLabel.Caption := QueueLabel.Caption + ' (stale)';
    PrinterLabel.Caption := PrinterLabel.Caption + ' (stale)';
  end;
  if FStatusDetailsVisible then
    StatusDetailsButton.Caption := 'Hide &diagnostics'
  else
    StatusDetailsButton.Caption := 'Show &diagnostics';

  Lines := TStringBuilder.Create;
  try
    AddDiag('Operational status diagnostics (informational preflight only)');
    AddDiag('Outcome: ' + OutcomeText + ' | stale: ' + BoolToStr(Stale, True));
    AddDiag('Detail: ' + SafeOperationalText(FStatusController.LastDetail, 256));
    AddDiag('Server reason code: ' + SafeOperationalText(Snapshot.SafeReasonCode, 64));
    AddDiag('Server safe detail: ' + SafeOperationalText(Snapshot.SafeDetail, 256));
    AddDiag('Database state: ' + DatabaseOperationalStateCode(Readiness.DatabaseState) +
      ' | server observed: ' + BoolToStr(Snapshot.DatabaseServerObserved, True));
    if Snapshot.ObservedUTC > 0 then
      AddDiag('Server observed UTC: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Snapshot.ObservedUTC));
    AddDiag('Agent state: ' + AgentOperationalStateCode(Readiness.AgentState));
    if Trim(Snapshot.AgentHostDisplay) <> '' then
      AddDiag('Designated host display: ' + SafeOperationalText(Snapshot.AgentHostDisplay, 128))
    else
      AddDiag('Designated host display: unavailable');
    AddDiag('Agent flags: configured=' + BoolToStr(Snapshot.AgentConfigured, True) +
      ' active=' + BoolToStr(Snapshot.AgentActive, True) +
      ' principalActive=' + BoolToStr(Snapshot.AgentPrincipalActive, True) +
      ' roleValid=' + BoolToStr(Snapshot.AgentRoleValid, True) +
      ' generationValid=' + BoolToStr(Snapshot.AgentGenerationValid, True) +
      ' authorizationValid=' + BoolToStr(Snapshot.AgentAuthorizationValid, True));
    if Snapshot.HasHeartbeat then
      AddDiag('Heartbeat UTC: ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Snapshot.AgentHeartbeatUTC))
    else
      AddDiag('Heartbeat UTC: never observed');
    if Snapshot.HasHeartbeatAge then
      AddDiag(Format('Heartbeat server age seconds: %d | timeout seconds: %d',
        [Snapshot.HeartbeatAgeSeconds, Snapshot.HeartbeatTimeoutSeconds]))
    else
      AddDiag(Format('Heartbeat server age: unavailable | timeout seconds: %d',
        [Snapshot.HeartbeatTimeoutSeconds]));
    if Readiness.HeartbeatAgeKnown then
      AddDiag(Format('Heartbeat computed age seconds: %d',
        [Readiness.HeartbeatAgeSeconds]));
    AddDiag('Queue: ' + QueueOperationalStateCode(Readiness.QueueState) +
      ' | gate available=' + BoolToStr(Snapshot.QueueGateAvailable, True) +
      ' | on hold=' + BoolToStr(Snapshot.QueueOnHold, True) +
      ' | hold category=' + SafeOperationalText(Snapshot.QueueHoldCategory, 32) +
      ' | recovery required=' + BoolToStr(Snapshot.RecoveryRequired, True));
    AddDiag('Restore epoch: present=' + BoolToStr(Snapshot.RestoreEpochPresent, True) +
      ' valid=' + BoolToStr(Snapshot.RestoreEpochValid, True) +
      ' matchKnown=' + BoolToStr(Snapshot.RestoreEpochMatchKnown, True) +
      ' match=' + BoolToStr(Snapshot.RestoreEpochMatch, True));
    AddDiag('Approved binding count: ' + IntToStr(Snapshot.ApprovedBindingCount) +
      ' | selected=' + BoolToStr(Snapshot.BindingSelected, True) +
      ' | state=' + BindingOperationalStateCode(Readiness.BindingState));
    AddDiag('Binding profile: ' + IntToStr(Snapshot.BindingProfileID) +
      ' rev ' + IntToStr(Snapshot.BindingProfileRevision) +
      ' | queue=' + SafeOperationalText(Snapshot.BindingQueueName, 128));
    AddDiag('Profile: ' + ProfileApprovalStateCode(Readiness.ProfileApprovalState) +
      ' | approved flag=' + BoolToStr(Snapshot.ProfileApproved, True));
    AddDiag('Stock: ' + StockOperationalStateCode(Readiness.StockState) +
      ' | qualification available=' + BoolToStr(Snapshot.StockQualificationAvailable, True));
    AddDiag('Backend: ' + BackendOperationalStateCode(Readiness.BackendState) +
      ' | qualification available=' + BoolToStr(Snapshot.BackendQualificationAvailable, True));
    AddDiag('Printer: ' + PrinterOperationalStateCode(Readiness.PrinterState) +
      ' | availability known=' + BoolToStr(Snapshot.PrinterAvailabilityKnown, True));
    AddDiag('Production policy: ' + ProductionPolicyStateCode(Readiness.ProductionPolicyState));
    if Length(Readiness.BlockingCodes) = 0 then
      AddDiag('Blocking codes: none')
    else
      for I := 0 to High(Readiness.BlockingCodes) do
        AddDiag('Blocking: ' + Readiness.BlockingCodes[I] + ' - ' +
          Readiness.BlockingMessages[I]);
    StatusDetailsMemo.Text := Lines.ToString;
  finally
    Lines.Free;
  end;
end;

procedure TPrintCenterForm.ScheduleStatusPoll;
begin
  if FStatusTimer = nil then Exit;
  if FClosing or (FStatusController = nil) then
  begin
    FStatusTimer.Enabled := False;
    Exit;
  end;
  FStatusTimer.Interval := FStatusController.SuggestedPollIntervalMs;
  FStatusTimer.Enabled := True;
end;

procedure TPrintCenterForm.RequestStatusRefresh(Manual: Boolean);
var
  Hash: string;
  Token: Int64;
  LocalBinding: TPrintCenterApprovedBinding;
  RefreshOutcome: TPrintOperationalReadOutcome;
  RefreshReadiness: TPrintReadiness;
begin
  if FStatusController = nil then
  begin
    if Manual then ShowStatus('The printing status is not available in this window.');
    Exit;
  end;
  if (FWorker <> nil) or FClosing then
  begin
    if Manual then
      ShowStatus('Please wait until the current step has finished.');
    Exit;
  end;
  LocalBinding := FBinding;
  Hash := NormalizeBindingHash(LocalBinding.BindingHash);
  Token := FStatusController.BeginRequest(Hash);
  if FStatusTimer <> nil then FStatusTimer.Enabled := False;
  if Manual then ShowStatus('Checking the printing status...');
  RunAsync(pcakStatus, Token,
    procedure
    begin
      RefreshOutcome := FStatusController.RefreshStatus(Token, Hash,
        LocalBinding, RefreshReadiness);
    end,
    procedure
    begin
      if (FStatusController = nil) or
         (not FStatusController.IsCurrentRequest(Token)) then Exit;
      UpdateOperationalStatus;
      // The automatic refresh must not replace the operator's last message.
      if Manual then
      begin
        if RefreshOutcome = posoSuccess then ShowStatus('Printing status checked.')
        else ShowStatus('Printing status could not be checked: ' + FStatusController.LastDetail);
      end;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.StatusTimerTick(Sender: TObject);
begin
  if FClosing or (FStatusController = nil) then
  begin
    if FStatusTimer <> nil then FStatusTimer.Enabled := False;
    Exit;
  end;
  if (FWorker <> nil) or FStatusController.Refreshing then
  begin
    if FStatusTimer <> nil then FStatusTimer.Interval := 1000;
    Exit;
  end;
  RequestStatusRefresh(False);
end;

procedure TPrintCenterForm.StatusRefreshClick(Sender: TObject);
begin
  RequestStatusRefresh(True);
end;

procedure TPrintCenterForm.StatusDetailsClick(Sender: TObject);
begin
  FStatusDetailsVisible := not FStatusDetailsVisible;
  if StatusDetailsMemo <> nil then StatusDetailsMemo.Visible := FStatusDetailsVisible;
  DetailsPanel.Visible := FStatusDetailsVisible;
  if FStatusDetailsVisible then
    StatusPanel.Height := DetailsPanel.Top + DetailsPanel.Height
  else
    StatusPanel.Height := DetailsPanel.Top;
  FormResized(nil);
  UpdateOperationalStatus;
end;

procedure TPrintCenterForm.UpdateBindingDisplay;
begin
  if BindingInfoLabel = nil then Exit;
  if (FController <> nil) and IsValidPrintCenterBinding(FController.Binding) then
    BindingInfoLabel.Caption := 'Chosen: ' + FController.Binding.QueueName
  else if (FController <> nil) and (FController.Binding.BindingHash <> '') then
    BindingInfoLabel.Caption := Format('%s cannot be used (%s, %s). Choose a printer again.',
      [FController.Binding.QueueName, PlainCode(FController.Binding.QualificationState),
       PlainCode(FController.Binding.ApprovalStatus)])
  else
    BindingInfoLabel.Caption := 'No printer chosen.';
end;

procedure TPrintCenterForm.BindingRefreshClick(Sender: TObject);
var
  BindingOutcome: TPrintCenterBindingOutcome;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if not FController.BindingReaderAvailable then
  begin
    ShowStatus('The list of printers is not available in this window.');
    Exit;
  end;
  RunAsync(pcakBindings, 0,
    procedure
    begin
      BindingOutcome := FController.RefreshBindings(True, '', PrintCenterMaxQueueRows);
    end,
    procedure
    begin
      FUpdating := True;
      BindingCombo.Items.Clear;
      BindingCombo.Items.Add('Choose a printer');
      SetLength(FBindingHashes, 0);
      if BindingOutcome = pboSuccess then
      begin
        for var I := 0 to High(FController.Bindings) do
        begin
          var Item := FController.Bindings[I];
          if Item.Active then
            BindingCombo.Items.Add(Format('%s - %s, revision %d',
              [Item.QueueName, Item.ProfileName, Item.ProfileRevision]))
          else
            BindingCombo.Items.Add(Format('%s - %s, revision %d (cannot be used: %s, %s)',
              [Item.QueueName, Item.ProfileName, Item.ProfileRevision,
               PlainCode(Item.QualificationState), PlainCode(Item.ApprovalStatus)]));
          SetLength(FBindingHashes, Length(FBindingHashes) + 1);
          FBindingHashes[High(FBindingHashes)] := Item.BindingHash;
        end;
        BindingCombo.ItemIndex := 0;
        if Length(FController.Bindings) = 0 then
          ShowStatus('No printer has been approved yet. An administrator approves printers.')
        else
          ShowStatus(CountText(Length(FController.Bindings), 'printer', 'printers') +
            ' found. Choose one from the list.');
      end
      else
      begin
        BindingCombo.ItemIndex := 0;
        ShowStatus('Printers could not be listed: ' + FController.LastDetail);
      end;
      FUpdating := False;
      UpdateBindingDisplay;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.BindingChanged(Sender: TObject);
var
  Hash: string;
  Outcome: TPrintCenterOutcome;
begin
  if FUpdating or (FWorker <> nil) or (FController = nil) then Exit;
  if BindingCombo.ItemIndex <= 0 then Exit;
  if (BindingCombo.ItemIndex - 1) > High(FBindingHashes) then Exit;
  Hash := FBindingHashes[BindingCombo.ItemIndex - 1];
  RunAsync(pcakBindings, 0,
    procedure
    begin
      Outcome := FController.SelectBinding(Hash);
    end,
    procedure
    begin
      if Outcome = pcoSuccess then
      begin
        FBinding := FController.Binding;
        if FStatusController <> nil then
          FStatusController.ApplyLocalBindingChange(FBinding);
        ShowStatus('Printer chosen: ' + FBinding.QueueName + '.');
      end
      else
        ShowStatus('This printer cannot be used: ' + FController.LastDetail);
      UpdateStatus;
      UpdateSummary;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.UpdateDispatchGrid;
var
  I: Integer;
  Item: TListItem;
begin
  DispatchList.Items.Clear;
  if FController = nil then Exit;
  // Rows are supplied by the bounded search result holder.
  for I := 0 to High(FDispatchRows) do
  begin
    Item := DispatchList.Items.Add;
    Item.Caption := FDispatchRows[I].DispatchNumber;
    Item.SubItems.Add(FDispatchRows[I].CustomerName);
    Item.SubItems.Add(FDispatchRows[I].PONumber);
    if FDispatchRows[I].DispatchDate > 0 then
      Item.SubItems.Add(FormatDateTime('yyyy-mm-dd', FDispatchRows[I].DispatchDate))
    else Item.SubItems.Add('');
    Item.SubItems.Add(PlainCode(DispatchStateCode(FDispatchRows[I].State)));
    Item.SubItems.Add(IntToStr(FDispatchRows[I].Revision));
  end;
end;

procedure TPrintCenterForm.UpdateDispatchHeader;
var
  HeaderText: string;
begin
  if FController = nil then Exit;
  if IsEqualGUID(FController.CurrentDispatch, TGUID.Empty) then
  begin
    HeaderLabel.Caption := 'No dispatch is open. Find one above and double-click it.';
    Exit;
  end;
  if Length(FController.Boxes) = 0 then
  begin
    HeaderLabel.Caption := 'This dispatch has no packing slips yet.';
    Exit;
  end;
  HeaderText := Format('Dispatch %s (%s)',
    [FController.Header.DispatchNumber, PlainCode(FController.Header.State)]);
  // An unreadable slip leaves these empty.
  if FController.Header.CustomerName <> '' then
    HeaderText := HeaderText + '  -  ' + FController.Header.CustomerName;
  if FController.Header.PONumber <> '' then
    HeaderText := HeaderText + '  -  PO number ' + FController.Header.PONumber;
  if FController.Header.DeliveryAddress <> '' then
    HeaderText := HeaderText + '  -  deliver to ' +
      StringReplace(FController.Header.DeliveryAddress, sLineBreak, ', ', [rfReplaceAll]);
  HeaderLabel.Caption := HeaderText;
end;

// A grid cannot drop its last data row, so an empty result must blank it.
procedure TPrintCenterForm.SetDataRows(Grid: TStringGrid; Count: Integer);
begin
  Grid.RowCount := Max(2, Count + 1);
  if Count = 0 then Grid.Rows[1].Clear;
end;

procedure TPrintCenterForm.UpdateProductGrid;
var
  Products: TArray<TPrintCenterProductRow>;
  I: Integer;
  Mark: string;
begin
  Products := FController.Products;
  FUpdating := True;
  try
    SetDataRows(ProductGrid, Length(Products));
    for I := 0 to High(Products) do
    begin
      case Products[I].SelectionState of
        pcssAll: Mark := '[x]';
        pcssPartial: Mark := '[-] some';
      else
        Mark := '[ ]';
      end;
      ProductGrid.Cells[0, I + 1] := Mark;
      ProductGrid.Cells[1, I + 1] := Products[I].ProductCode;
      ProductGrid.Cells[2, I + 1] := Products[I].ProductName;
      ProductGrid.Cells[3, I + 1] := IntToStr(Products[I].TotalQuantity);
      ProductGrid.Cells[4, I + 1] := IntToStr(Products[I].BoxCount);
      ProductGrid.Cells[5, I + 1] := IntToStr(Products[I].SelectedBoxCount);
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TPrintCenterForm.UpdateBoxGrid;
var
  Boxes: TArray<TPrintCenterBoxRow>;
  I: Integer;
  Mark: string;
begin
  Boxes := FController.Boxes;
  FUpdating := True;
  try
    SetDataRows(BoxGrid, Length(Boxes));
    for I := 0 to High(Boxes) do
    begin
      if Boxes[I].Selected then Mark := '[x]' else Mark := '[ ]';
      BoxGrid.Cells[0, I + 1] := Mark;
      BoxGrid.Cells[1, I + 1] := Format('%d of %d', [Boxes[I].BoxNumber, Boxes[I].BoxTotal]);
      BoxGrid.Cells[2, I + 1] := IntToStr(Boxes[I].Quantity);
      BoxGrid.Cells[3, I + 1] := Boxes[I].PackingText;
      if Boxes[I].PreviewLoaded and not Boxes[I].PreviewValid then
        BoxGrid.Cells[4, I + 1] := 'Slip has a problem'
      else if Boxes[I].HasPrintHistory then BoxGrid.Cells[4, I + 1] := 'Has print history'
      else if Boxes[I].PrintEligible then BoxGrid.Cells[4, I + 1] := 'Not printed yet'
      else BoxGrid.Cells[4, I + 1] := 'Cannot be printed';
      BoxGrid.Cells[5, I + 1] := Boxes[I].LabelName;
    end;
  finally
    FUpdating := False;
  end;
end;

procedure TPrintCenterForm.UpdatePreview;
var
  Preview: TPrintCenterProofPreview;
begin
  if FController = nil then Exit;
  Preview := FController.CurrentPreview;
  if (Preview.BoxNumber = 0) and (Preview.ErrorCode = '') then
  begin
    PreviewPositionLabel.Caption := 'No slip shown';
    StockLabel.Caption := 'Choose First or Next, or enter a box number, to see a slip.';
    PreviewImage.Visible := False;
    PreviewImage.Picture.Assign(nil);
    FAspect := 0;
    Exit;
  end;
  PreviewPositionLabel.Caption := Format('Box %d of %d', [Preview.BoxNumber, Preview.BoxTotal]);
  if Preview.BoxNumber > 0 then PreviewBoxEdit.Text := IntToStr(Preview.BoxNumber);
  if (Preview.ErrorCode <> '') and Preview.Valid then
    ShowStatus('This is the slip exactly as it was issued. ' + Preview.Detail)
  else if Preview.ErrorCode <> '' then
    ShowStatus('This slip cannot be shown: ' + Preview.Detail)
  else
    ShowStatus('This is the slip exactly as it was issued.');
  if Preview.Stock.WidthUm > 0 then
  begin
    StockLabel.Caption := 'Label size ' + LabelSizeText(Preview.Stock.WidthUm, Preview.Stock.HeightUm) + '.';
    if not Preview.Printable then
      StockLabel.Caption := StockLabel.Caption + ' For viewing only; it cannot be printed now.';
  end
  else
    StockLabel.Caption := 'The label size is not known.';
  if (Preview.Valid) and (Length(Preview.BitmapBytes) > 0) then
  begin
    try
      LoadPreviewBitmap;
    except
      PreviewImage.Visible := False;
      ShowStatus('The stored slip could not be displayed.');
    end;
  end
  else
  begin
    PreviewImage.Visible := False;
    PreviewImage.Picture.Assign(nil);
    FAspect := 0;
  end;
end;

procedure TPrintCenterForm.LoadPreviewBitmap;
var
  Stream: TBytesStream;
begin
  if FController = nil then Exit;
  if not FController.CurrentPreview.Valid then Exit;
  Stream := TBytesStream.Create(FController.CurrentPreview.BitmapBytes);
  try
    PreviewImage.Picture.Bitmap.LoadFromStream(Stream);
    FAspect := FController.CurrentPreview.Stock.WidthUm /
      Max(1, FController.CurrentPreview.Stock.HeightUm);
    PreviewImage.Visible := True;
    UpdatePreviewImage;
  finally
    Stream.Free;
  end;
end;

procedure TPrintCenterForm.PreviewResize(Sender: TObject);
begin
  if FPreviewZoom = 0 then UpdatePreviewImage;
end;

procedure TPrintCenterForm.UpdateSummary;
var
  Summary: TPrintCenterPrintSummary;
  WarningsText: string;
  I: Integer;
begin
  if (FController = nil) or (FController.SelectedLabelCount = 0) then
  begin
    SummaryLabel.Caption := 'No boxes ticked.';
    WarningsLabel.Caption := '';
    Exit;
  end;
  if FController.BuildSummary(Summary) <> pcoSuccess then
  begin
    SummaryLabel.Caption := 'The ticked boxes cannot be printed: ' + PlainReason(FController.LastDetail);
    WarningsLabel.Caption := '';
    Exit;
  end;
  SummaryLabel.Caption := CountText(Summary.SelectedBoxes, 'box', 'boxes') + ' of ' +
    CountText(Summary.SelectedProducts, 'product', 'products') + ', ' +
    CountText(Summary.CopiesPerLabel, 'copy', 'copies') + ' each: ' +
    CountText(Summary.TotalPhysicalLabels, 'label', 'labels') + ' to print. Label size ' +
    LabelSizeText(Summary.WidthUm, Summary.HeightUm) + '.';
  WarningsText := '';
  for I := 0 to High(Summary.Warnings) do
  begin
    if WarningsText <> '' then WarningsText := WarningsText + ' ';
    WarningsText := WarningsText + Summary.Warnings[I];
  end;
  if not Summary.ProductionSubmissionEnabled then
    WarningsText := 'Cannot be printed yet. ' + PlainReason(Summary.QualificationStatus) +
      sLineBreak + WarningsText;
  WarningsLabel.Caption := WarningsText;
end;

procedure TPrintCenterForm.RefreshClick(Sender: TObject);
begin
  if FWorker <> nil then Exit;
  if not IsEqualGUID(FController.CurrentDispatch, TGUID.Empty) then
    LoadDispatchByUUID(FController.CurrentDispatch)
  else RequestStatusRefresh(True);
end;

procedure TPrintCenterForm.SearchClick(Sender: TObject);
var
  Criteria: TDispatchSearchCriteria;
  IncludeHistory: Boolean;
  Rows: TArray<TDispatchListRow>;
  Failure: string;
  Token: Int64;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  Criteria := Default(TDispatchSearchCriteria);
  IncludeHistory := IncludeHistoryCheck.Checked;
  if not TryReadDispatchDate(FromEdit.Text, Criteria.HasFromDate, Criteria.FromDate) or
     not TryReadDispatchDate(ToEdit.Text, Criteria.HasToDate, Criteria.ToDate) then
  begin
    ShowStatus('Enter dates like 2026-12-31 or 31/12/2026, or leave them blank.');
    Exit;
  end;
  Criteria.Customer := CustomerEdit.Text;
  Criteria.PONumber := POEdit.Text;
  Criteria.Product := ProductEdit.Text;
  Criteria.DispatchNumber := Trim(DispatchNumberEdit.Text);
  case StateCombo.ItemIndex of
    1: Criteria.State := dsDraft;
    2: Criteria.State := dsClosed;
    3: Criteria.State := dsCancelled;
  else
    Criteria.State := dsIssued;
  end;
  if IncludeHistory then Criteria.State := dsAny;
  Failure := '';
  Token := FController.BeginRequest;
  RunAsync(pcakSearch, Token,
    procedure
    begin
      if FController.SearchDispatches(Criteria, IncludeHistory, Rows) <> pcoSuccess then
        Failure := 'Dispatch search failed: ' + FController.LastDetail;
    end,
    procedure
    begin
      if Failure <> '' then
      begin
        ShowStatus(Failure);
        Exit;
      end;
      FDispatchRows := Copy(Rows);
      UpdateDispatchGrid;
      if Length(FDispatchRows) = 0 then
        ShowStatus('No dispatches found. Change the search and try again.')
      else
        ShowStatus('Loaded ' + CountText(Length(FDispatchRows), 'dispatch', 'dispatches') +
          '. Double-click one to open it.');
    end);
end;

procedure TPrintCenterForm.HistoryClick(Sender: TObject);
begin
  SearchClick(Sender);
  UpdateControls;
end;

procedure TPrintCenterForm.OpenDispatchClick(Sender: TObject);
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if DispatchList.ItemIndex < 0 then
  begin
    ShowStatus('Choose a dispatch in the list first.');
    Exit;
  end;
  LoadDispatchByUUID(FDispatchRows[DispatchList.ItemIndex].DraftID);
end;

procedure TPrintCenterForm.LoadDispatchByUUID(const UUID: TGUID);
var
  Snapshot: TPrintCenterDispatchSnapshot;
  Token: Int64;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if IsEqualGUID(UUID, TGUID.Empty) then Exit;
  FController.CancelRequests;
  Token := FController.BeginRequest;
  FWorkerDispatch := UUID;
  RunAsync(pcakDispatch, Token,
    procedure
    begin
      Snapshot := FController.ReadDispatchSnapshot(UUID);
    end,
    procedure
    begin
      if FController.ApplyDispatchSnapshot(Token, Snapshot) <> pcoSuccess then
      begin
        ShowStatus('The dispatch could not be opened: ' + FController.LastDetail);
        Exit;
      end;
      UpdateDispatchHeader;
      UpdateProductGrid;
      UpdateBoxGrid;
      UpdatePreview;
      UpdateSummary;
      UpdateStatus;
      UpdateControls;
      ShowStatus(FController.LastDetail);
      // Opened from a draft: offer the dispatches that do have slips.
      if (Length(FController.Boxes) = 0) and (Length(FDispatchRows) = 0) then SearchClick(nil);
    end);
end;

procedure TPrintCenterForm.DispatchListDblClick(Sender: TObject);
begin
  OpenDispatchClick(Sender);
end;

procedure TPrintCenterForm.DispatchListSelect(Sender: TObject; Item: TListItem;
  Selected: Boolean);
begin
  UpdateControls;
end;

procedure TPrintCenterForm.GridMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  Col: Integer;
begin
  FPressedRow := -1;
  if Button = mbLeft then TStringGrid(Sender).MouseToCell(X, Y, Col, FPressedRow);
end;

// Only a click on a data row or the space bar changes what will be printed.
// The grid's own OnClick also fires for arrow keys, headers and empty space.
procedure TPrintCenterForm.GridMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
var
  Col, Row: Integer;
begin
  if Button <> mbLeft then Exit;
  TStringGrid(Sender).MouseToCell(X, Y, Col, Row);
  if (Row <= 0) or (Row <> FPressedRow) or (Row <> TStringGrid(Sender).Row) then Exit;
  if Sender = ProductGrid then ProductGridClick(Sender)
  else BoxGridClick(Sender);
end;

procedure TPrintCenterForm.ProductGridClick(Sender: TObject);
var
  Row: Integer;
  Products: TArray<TPrintCenterProductRow>;
  SelectIt: Boolean;
begin
  if FUpdating or (FWorker <> nil) then Exit;
  Row := ProductGrid.Row;
  if Row <= 0 then Exit;
  Products := FController.Products;
  if (Row - 1) > High(Products) then Exit;
  SelectIt := Products[Row - 1].SelectionState <> pcssAll;
  if FController.SetProductSelected(Products[Row - 1].ProductID, SelectIt) <> pcoSuccess then
    ShowStatus('Product selection failed: ' + FController.LastDetail);
  UpdateProductGrid;
  UpdateBoxGrid;
  UpdatePreview;
  UpdateSummary;
  UpdateControls;
end;

procedure TPrintCenterForm.ProductGridKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = ' ' then
  begin
    Key := #0;
    ProductGridClick(Sender);
  end;
end;

procedure TPrintCenterForm.BoxGridClick(Sender: TObject);
var
  Row: Integer;
  Boxes: TArray<TPrintCenterBoxRow>;
begin
  if FUpdating or (FWorker <> nil) then Exit;
  Row := BoxGrid.Row;
  if Row <= 0 then Exit;
  Boxes := FController.Boxes;
  if (Row - 1) > High(Boxes) then Exit;
  if FController.SetBoxSelected(Boxes[Row - 1].ItemID, Boxes[Row - 1].BoxID,
    not Boxes[Row - 1].Selected) <> pcoSuccess then
    ShowStatus('Box selection failed: ' + FController.LastDetail);
  UpdateProductGrid;
  UpdateBoxGrid;
  UpdatePreview;
  UpdateSummary;
  UpdateControls;
end;

procedure TPrintCenterForm.BoxGridKeyPress(Sender: TObject; var Key: Char);
begin
  if Key = ' ' then
  begin
    Key := #0;
    BoxGridClick(Sender);
  end;
end;

procedure TPrintCenterForm.PreviewNavigate(Sender: TObject);
var
  Index, I: Integer;
  Target, LabelID: Int64;
  Token: Int64;
  Preview: TPrintCenterProofPreview;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if FController.NavigationCount = 0 then Exit;
  Index := 0;
  for I := 0 to FController.NavigationCount - 1 do
    if FController.NavigationLabelAt(I) = FController.CurrentPreviewLabelID then
    begin
      Index := I;
      Break;
    end;
  case TButton(Sender).Tag of
    0: Index := 0;
    1: if Index > 0 then Dec(Index);
    2: if Index < FController.NavigationCount - 1 then Inc(Index);
    3: Index := FController.NavigationCount - 1;
  end;
  LabelID := FController.NavigationLabelAt(Index);
  if LabelID <= 0 then Exit;
  Token := FController.BeginRequest;
  Target := LabelID;
  FWorkerLabelID := LabelID;
  RunAsync(pcakPreview, Token,
    procedure
    begin
      Preview := FController.ReadProofPreviewByLabel(Target);
    end,
    procedure
    begin
      if FController.ApplyProofPreview(Token, Preview) <> pcoSuccess then
        ShowStatus('Preview: ' + FController.LastDetail)
      else
      begin
        UpdateBoxGrid;
        UpdatePreview;
      end;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.PreviewGoClick(Sender: TObject);
var
  BoxNo, Index: Integer;
  ItemID: Int64;
  Token: Int64;
  Preview: TPrintCenterProofPreview;
  TargetItem: Int64;
  TargetBox: Integer;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if not TryStrToInt(Trim(PreviewBoxEdit.Text), BoxNo) or (BoxNo < 1) then
  begin
    ShowStatus('Enter a positive box number.');
    Exit;
  end;
  ItemID := FController.CurrentPreview.ItemID;
  if ItemID <= 0 then
  begin
    Index := BoxGrid.Row - 1;
    if (Index >= 0) and (Index < Length(FController.Boxes)) then
      ItemID := FController.Boxes[Index].ItemID;
  end;
  if ItemID <= 0 then
  begin
    ShowStatus('Choose a box in the list first.');
    Exit;
  end;
  TargetItem := ItemID;
  TargetBox := BoxNo;
  Token := FController.BeginRequest;
  RunAsync(pcakPreview, Token,
    procedure
    begin
      Preview := FController.ReadProofPreviewByItemBox(TargetItem, TargetBox);
    end,
    procedure
    begin
      if FController.ApplyProofPreview(Token, Preview) <> pcoSuccess then
        ShowStatus('Preview: ' + FController.LastDetail)
      else
      begin
        UpdateBoxGrid;
        UpdatePreview;
      end;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.PreviewZoomClick(Sender: TObject);
begin
  if TButton(Sender).Tag = 0 then FPreviewZoom := 0
  else if TButton(Sender).Tag = 10 then FPreviewZoom := EnsureRange(FPreviewZoom - 1, -3, 5)
  else FPreviewZoom := EnsureRange(FPreviewZoom + 1, -3, 5);
  UpdatePreviewImage;
end;

procedure TPrintCenterForm.UpdatePreviewImage;
var
  AvailableWidth, AvailableHeight, W, H: Integer;
  Factor: Double;
begin
  if (PreviewImage = nil) or (FAspect <= 0) or not PreviewImage.Visible then Exit;
  AvailableWidth := Max(1, PreviewScroll.Width - DpiValue(24));
  AvailableHeight := Max(1, PreviewScroll.Height - DpiValue(24));
  Factor := Power(1.25, FPreviewZoom);
  W := Max(1, Round(Min(AvailableWidth * 1.0, AvailableHeight * FAspect) * Factor));
  H := Max(1, Round(W / FAspect));
  PreviewImage.SetBounds(Max(DpiValue(8), (AvailableWidth - W) div 2),
    Max(DpiValue(8), (AvailableHeight - H) div 2), W, H);
end;

// True when the number in the box is in force and, if above 1, confirmed.
function TPrintCenterForm.ApplyCopies: Boolean;
var
  Copies: Int64;
  Outcome: TPrintCenterOutcome;
begin
  Result := False;
  if not TryStrToInt64(Trim(CopiesEdit.Text), Copies) then
  begin
    ShowStatus('Enter a whole number of copies.');
    Exit;
  end;
  if (Copies <> FController.Copies) or not FController.CopiesConfirmed then
  begin
    Outcome := FController.SetCopies(Copies);
    if Outcome = pcoConfirmationRequired then ConfirmCopiesClick(nil)
    else if Outcome <> pcoSuccess then
    begin
      ShowStatus(FController.LastDetail);
      Exit;
    end;
  end;
  Result := (FController.Copies = Copies) and FController.CopiesConfirmed;
  if Result then ShowStatus('Each label will be printed ' + CountText(Copies, 'time.', 'times.'))
  else ShowStatus('The extra copies are not confirmed.');
end;

procedure TPrintCenterForm.SetCopiesClick(Sender: TObject);
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  ApplyCopies;
  UpdateSummary;
  UpdateControls;
end;

procedure TPrintCenterForm.ConfirmCopiesClick(Sender: TObject);
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if MessageDlg(Format('Print %d copies of each label?', [FController.Copies]), mtConfirmation,
    [mbYes, mbNo], 0, mbNo) = mrYes then
    FController.ConfirmAdditionalCopies(True)
  else
    FController.ConfirmAdditionalCopies(False);
  UpdateSummary;
  UpdateControls;
end;

procedure TPrintCenterForm.PrintSelectedClick(Sender: TObject);
var
  Confirmation: TPrintCenterConfirmation;
  Dialog: TPrintCenterConfirmForm;
  OpResult: TPrintResult;
  Token: Int64;
  NeedSubmit: Boolean;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if not ApplyCopies then
  begin
    UpdateSummary;
    UpdateControls;
    Exit;
  end;
  UpdateSummary;
  UpdateControls;
  if FController.BuildConfirmation(Confirmation) <> pcoSuccess then
  begin
    ShowStatus('These boxes cannot be printed: ' + PlainReason(FController.LastDetail));
    Exit;
  end;
  Dialog := TPrintCenterConfirmForm.CreateForConfirmation(Self, Confirmation);
  try
    NeedSubmit := Dialog.ShowModal = mrOk;
  finally
    Dialog.Free;
  end;
  if not NeedSubmit then
  begin
    ShowStatus('Nothing was printed.');
    Exit;
  end;
  if not Confirmation.CanConfirm then
  begin
    ShowStatus('Cannot print: ' + PlainReason(Confirmation.DisabledReason));
    Exit;
  end;
  Token := FController.BeginRequest;
  RunAsync(pcakSubmit, Token,
    procedure
    begin
      OpResult := FController.SubmitSelected(True);
    end,
    procedure
    begin
      if OpResult.Outcome = poSuccess then
        ShowStatus('Sent to the print queue. This does not prove that the labels came out; check the printed labels.')
      else
        ShowStatus('Print request: ' + PlainReason(FController.LastDetail) + ' (' +
          PlainCode(PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(OpResult.Outcome))) + ')');
      UpdateSummary;
      UpdateStatus;
      UpdateControls;
    end);
end;

function TPrintCenterForm.ReadQueueFilter(out Filter: TPrintCenterQueueFilter): Boolean;
var
  FromDate, ToDate: TDateTime;
  HasFrom, HasTo: Boolean;
  Status: TPrintCenterQueueStatus;
begin
  Result := False;
  Filter := Default(TPrintCenterQueueFilter);
  Filter.JobID := 0;
  if Trim(QueueJobEdit.Text) <> '' then
  begin
    if not TryStrToInt64(Trim(QueueJobEdit.Text), Filter.JobID) or (Filter.JobID <= 0) then
    begin
      ShowStatus('Enter a job number, or leave it blank.');
      Exit;
    end;
  end;
  Filter.DispatchNumber := Trim(QueueDispatchEdit.Text);
  Filter.RequestUUID := UpperCase(Trim(QueueRequestEdit.Text));
  Filter.CustomerName := Trim(QueueCustomerEdit.Text);
  Filter.Requester := Trim(QueueRequesterEdit.Text);
  if QueueStatusCombo.ItemIndex > 0 then
  begin
    case QueueStatusCombo.ItemIndex of
      1: Status := pcsPrepared;
      2: Status := pcsProcessing;
      3: Status := pcsSubmitted;
      4: Status := pcsFailedSafe;
      5: Status := pcsUnknown;
      6: Status := pcsCancelled;
      7: Status := pcsPhysicallyConfirmed;
    else
      Status := pcsRecoveryRequired;
    end;
    Filter.Status := QueueStatusSqlState(Status);
  end;
  if not TryReadDispatchDate(QueueFromEdit.Text, HasFrom, FromDate) or
     not TryReadDispatchDate(QueueToEdit.Text, HasTo, ToDate) then
  begin
    ShowStatus('Enter dates like 2026-12-31 or 31/12/2026, or leave them blank.');
    Exit;
  end;
  Filter.HasFromDate := HasFrom;
  Filter.FromDate := FromDate;
  Filter.HasToDate := HasTo;
  if HasTo then Filter.ToDate := ToDate + 0.9999999;
  Filter.RecoveryRequiredOnly := QueueRecoveryCheck.Checked;
  Filter.IncludeHistorical := True;
  Filter.MaxRows := PrintCenterMaxQueueRows;
  Filter.AfterID := 0;
  Result := True;
end;

procedure TPrintCenterForm.QueueRefreshClick(Sender: TObject);
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  if (FWorker <> nil) or (FQueueController = nil) then Exit;
  if not ReadQueueFilter(Filter) then Exit;
  RunAsync(pcakQueue, FQueueController.BeginRequest,
    procedure
    begin
      Page := FQueueController.RefreshJobs(Filter);
    end,
    procedure
    begin
      FQueuePage := Page;
      UpdateQueueGrid;
      ShowQueuePageStatus;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.ShowQueuePageStatus;
begin
  if FQueuePage.Outcome = pqoSuccess then ShowStatus('Print jobs updated.')
  else ShowStatus('Print jobs could not be read: ' +
    StringReplace(FQueuePage.Detail, sLineBreak, ' ', [rfReplaceAll]));
end;

procedure TPrintCenterForm.QueueNextPageClick(Sender: TObject);
var
  Filter: TPrintCenterQueueFilter;
  Page: TPrintCenterQueuePage;
begin
  if (FWorker <> nil) or (FQueueController = nil) then Exit;
  if (not FQueuePage.HasMore) or (FQueuePage.NextCursor <= 0) then Exit;
  if not ReadQueueFilter(Filter) then Exit;
  Filter.AfterID := FQueuePage.NextCursor;
  RunAsync(pcakQueue, FQueueController.BeginRequest,
    procedure
    begin
      Page := FQueueController.RefreshJobs(Filter);
    end,
    procedure
    begin
      FQueuePage := Page;
      UpdateQueueGrid;
      ShowQueuePageStatus;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.QueueLookupClick(Sender: TObject);
var
  JobID: Int64;
  Detail: TPrintCenterQueueDetail;
begin
  if (FWorker <> nil) or (FQueueController = nil) then Exit;
  if not TryStrToInt64(Trim(QueueJobEdit.Text), JobID) or (JobID <= 0) then
  begin
    ShowStatus('Enter a job number, or double-click a job in the list.');
    Exit;
  end;
  RunAsync(pcakQueueDetail, FQueueController.BeginRequest,
    procedure
    begin
      Detail := FQueueController.RefreshJobDetail(JobID, 0);
    end,
    procedure
    begin
      FQueueDetail := Detail;
      UpdateQueueDetail;
      ShowStatus('Job: ' + Detail.Detail);
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.QueueGridDblClick(Sender: TObject);
begin
  if (FWorker <> nil) or (QueueGrid.Row < 1) or (QueueGrid.Row > Length(FQueuePage.Jobs)) then Exit;
  QueueJobEdit.Text := IntToStr(FQueuePage.Jobs[QueueGrid.Row - 1].JobID);
  QueueLookupClick(Sender);
end;

procedure TPrintCenterForm.UpdateQueueGrid;
var
  I: Integer;
  Job: TPrintCenterQueueJob;
  RequestText, CustomerText, OperatorText, RequestedText, DispatchText: string;
  TypeText, FailureText, LastActivityText: string;
begin
  if FQueuePage.Outcome = pqoContractGap then
    QueueGapLabel.Caption := FQueuePage.ContractGapDetail
  else if FQueuePage.Outcome <> pqoSuccess then
    QueueGapLabel.Caption := 'Print jobs could not be read: ' + FQueuePage.Detail
  else if Length(FQueuePage.Jobs) = 0 then
    QueueGapLabel.Caption := 'No print jobs found. An empty list does not prove that nothing was printed.'
  else
    QueueGapLabel.Caption := CountText(Length(FQueuePage.Jobs), 'job', 'jobs') +
      ' shown. "Submitted" means sent to the printer; it does not prove that the label came out.';
  SetDataRows(QueueGrid, Length(FQueuePage.Jobs));
  for I := 0 to High(FQueuePage.Jobs) do
  begin
    Job := FQueuePage.Jobs[I];
    QueueGrid.Cells[0, I + 1] := IntToStr(Job.JobID);
    if Job.Known and (Job.RequestUUID <> '') then RequestText := Job.RequestUUID else RequestText := 'Not known';
    if Job.Known and (Job.DispatchNumber <> '') then
      DispatchText := Job.DispatchNumber + ' (revision ' + IntToStr(Job.DispatchRevision) + ')'
    else DispatchText := 'Not known';
    if Job.Known and (Job.CustomerName <> '') then CustomerText := Job.CustomerName else CustomerText := 'Not known';
    if Job.Known and (Job.RequestedBy <> '') then OperatorText := Job.RequestedBy else OperatorText := 'Not known';
    if Job.Known and (Job.RequestedUTC > 0) then
      RequestedText := FormatDateTime('yyyy-mm-dd hh:nn:ss', Job.RequestedUTC)
    else RequestedText := 'Not known';
    TypeText := PlainCode(Job.RequestType);
    if Job.IsReplacement then
      TypeText := TypeText + ' / replacement x' + IntToStr(Job.ReplacementCount);
    if Trim(Job.FailureCode) <> '' then
      FailureText := Job.FailureCode + ': ' + Job.FailureReason
    else if Job.FailureReasonKnown then
      FailureText := Job.FailureReason
    else FailureText := 'None recorded';
    if Job.LastActivityUTC > 0 then
      LastActivityText := FormatDateTime('yyyy-mm-dd hh:nn:ss', Job.LastActivityUTC)
    else LastActivityText := 'Not known';
    QueueGrid.Cells[1, I + 1] := RequestText;
    QueueGrid.Cells[2, I + 1] := DispatchText;
    QueueGrid.Cells[3, I + 1] := CustomerText;
    QueueGrid.Cells[4, I + 1] := OperatorText;
    QueueGrid.Cells[5, I + 1] := RequestedText;
    QueueGrid.Cells[6, I + 1] := TypeText;
    QueueGrid.Cells[7, I + 1] := IntToStr(Job.LabelCount);
    QueueGrid.Cells[8, I + 1] := IntToStr(Job.CopyCount);
    QueueGrid.Cells[9, I + 1] := IntToStr(Job.PreparedCount);
    QueueGrid.Cells[10, I + 1] := IntToStr(Job.ProcessingCount);
    QueueGrid.Cells[11, I + 1] := IntToStr(Job.SubmittedCount);
    QueueGrid.Cells[12, I + 1] := IntToStr(Job.FailedSafeCount);
    QueueGrid.Cells[13, I + 1] := IntToStr(Job.UnknownCount);
    QueueGrid.Cells[14, I + 1] := IntToStr(Job.CancelledCount);
    QueueGrid.Cells[15, I + 1] := IntToStr(Job.ConfirmedPhysicalCount);
    if Trim(Job.CurrentStatus) <> '' then QueueGrid.Cells[16, I + 1] := PlainCode(Job.CurrentStatus)
    else QueueGrid.Cells[16, I + 1] := 'Not known';
    if Job.RecoveryRequired then QueueGrid.Cells[17, I + 1] := 'Needs attention'
    else QueueGrid.Cells[17, I + 1] := 'No';
    QueueGrid.Cells[18, I + 1] := FailureText;
    QueueGrid.Cells[19, I + 1] := LastActivityText;
  end;
end;

procedure TPrintCenterForm.UpdateQueueDetail;
var
  I: Integer;
  Attempt: TPrintCenterQueueAttempt;
  ObservationText: string;
  RecoveryText: string;
begin
  if FQueueDetail.Job.JobID > 0 then
  begin
    QueueJobEdit.Text := IntToStr(FQueueDetail.Job.JobID);
    if FQueueDetail.Job.Known then
      QueueDetailLabel.Caption := Format(
        'Job %d  -  dispatch %s  -  %s  -  requested by %s  -  %s',
        [FQueueDetail.Job.JobID, FQueueDetail.Job.DispatchNumber, FQueueDetail.Job.CustomerName,
         FQueueDetail.Job.RequestedBy, PlainCode(FQueueDetail.Job.CurrentStatus)])
    else
      QueueDetailLabel.Caption := FQueueDetail.Detail;
  end
  else if FQueueDetail.Detail <> '' then
    QueueDetailLabel.Caption := FQueueDetail.Detail
  else
    QueueDetailLabel.Caption := 'Double-click a job, or enter its number and choose Open job, to see each label.';
  SetDataRows(AttemptGrid, Length(FQueueDetail.Attempts));
  for I := 0 to High(FQueueDetail.Attempts) do
  begin
    Attempt := FQueueDetail.Attempts[I];
    AttemptGrid.Cells[0, I + 1] := IntToStr(Attempt.AttemptID);
    AttemptGrid.Cells[1, I + 1] := IntToStr(Attempt.JobID);
    AttemptGrid.Cells[2, I + 1] := IntToStr(Attempt.JobItemID);
    AttemptGrid.Cells[3, I + 1] := IntToStr(Attempt.LabelID);
    AttemptGrid.Cells[4, I + 1] := IntToStr(Attempt.CopyNumber);
    if Attempt.PriorID > 0 then AttemptGrid.Cells[5, I + 1] := IntToStr(Attempt.PriorID)
    else AttemptGrid.Cells[5, I + 1] := '';
    AttemptGrid.Cells[6, I + 1] := PlainCode(Attempt.Outcome);
    AttemptGrid.Cells[7, I + 1] := PlainCode(Attempt.Disposition);
    AttemptGrid.Cells[8, I + 1] := Attempt.DecisionReason;
    if Attempt.ErrorReasonKnown then AttemptGrid.Cells[9, I + 1] := Attempt.ErrorReason
    else AttemptGrid.Cells[9, I + 1] := 'Not known';
    ObservationText := '';
    if Attempt.ConfirmedPhysical then ObservationText := 'Label came out';
    if Attempt.VoidWaste then
    begin
      if ObservationText <> '' then ObservationText := ObservationText + ' / ';
      ObservationText := ObservationText + 'Wasted';
    end;
    if Attempt.ObservationCount > 0 then
      ObservationText := ObservationText + ' (recorded ' + CountText(Attempt.ObservationCount, 'time', 'times') + ')';
    if Trim(Attempt.LastObservationEvent) <> '' then
      ObservationText := ObservationText + ' last: ' + PlainCode(Attempt.LastObservationEvent) + ', ' + Attempt.LastObservationReason;
    if ObservationText = '' then ObservationText := 'Nobody has checked yet';
    AttemptGrid.Cells[10, I + 1] := ObservationText;
    RecoveryText := QueueStatusLabel(Attempt.Status);
    if Attempt.RecoveryRequired then RecoveryText := RecoveryText + ' / NEEDS ATTENTION';
    if Attempt.HasLastObservationUTC then
      RecoveryText := RecoveryText + ' / seen ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Attempt.LastObservationUTC);
    AttemptGrid.Cells[11, I + 1] := RecoveryText;
  end;
end;

function TPrintCenterForm.SelectedAttemptID: Int64;
begin
  Result := 0;
  if (AttemptGrid.Row >= 1) and (AttemptGrid.Row <= Length(FQueueDetail.Attempts)) then
    Result := FQueueDetail.Attempts[AttemptGrid.Row - 1].AttemptID;
end;

procedure TPrintCenterForm.QueueActionClick(Sender: TObject);
var
  AttemptID, JobID: Int64;
  Outcome: TPrintOutcome;
  JournalResult: TPrintResult;
  Tag: Integer;
begin
  if (FWorker <> nil) or (FQueueController = nil) then Exit;
  Tag := TButton(Sender).Tag;
  if not TryStrToInt64(Trim(QueueJobEdit.Text), JobID) then JobID := 0;
  AttemptID := SelectedAttemptID;
  if (Tag = 1) and (JobID <= 0) then
  begin
    ShowStatus('Open a job first.');
    Exit;
  end;
  if (Tag in [2, 3, 4]) and (AttemptID <= 0) then
  begin
    ShowStatus('Open a job and choose a label in the lower list first.');
    Exit;
  end;
  if (Tag in [2, 3, 4]) and (MessageDlg(Format('Record "%s" for attempt %d (label %d, copy %d)? This cannot be undone.',
      [TButton(Sender).Caption, AttemptID, FQueueDetail.Attempts[AttemptGrid.Row - 1].LabelID,
       FQueueDetail.Attempts[AttemptGrid.Row - 1].CopyNumber]),
      mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes) then
  begin
    ShowStatus('Nothing was recorded.');
    Exit;
  end;
  RunAsync(pcakRecovery, 0,
    procedure
    begin
      case Tag of
        1: begin Outcome := FQueueController.CancelRemaining(JobID, RecoveryReasonEdit.Text); end;
        2: begin Outcome := FQueueController.ReconcileUnknown(AttemptID, UnknownDecisions[DecisionCombo.ItemIndex], RecoveryReasonEdit.Text); end;
        3: begin Outcome := FQueueController.RecordPhysicalObservation(AttemptID, 'CONFIRMED_PHYSICAL', RecoveryEvidenceEdit.Text); end;
        4: begin Outcome := FQueueController.RecordPhysicalObservation(AttemptID, 'VOID_WASTE', RecoveryReasonEdit.Text); end;
        5: begin
          if JournalActionCombo.ItemIndex = 0 then
            JournalResult := FQueueController.ResolveRecoveryJournal(sraResolveVerifiedReceipt, RecoveryEvidenceEdit.Text)
          else
            JournalResult := FQueueController.ResolveRecoveryJournal(sraResolveVerifiedAbsent, RecoveryEvidenceEdit.Text);
          Outcome := JournalResult.Outcome;
        end;
      else
        Outcome := poValidationFailed;
      end;
    end,
    procedure
    begin
      ShowStatus('Recovery action outcome: ' +
        PlainCode(PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(Outcome))) + '. ' + FQueueController.LastDetail);
      UpdateQueueDetail;
      UpdateSummary;
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.PrepareReplacementClick(Sender: TObject);
var
  Prior: TArray<TPrintSelection>;
  AttemptID, LabelID: Int64;
  OpResult: TPrintResult;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if FController.SelectedLabelCount <> 1 then
  begin
    ShowStatus('Tick exactly one box on the Print tab, then prepare its replacement.');
    Exit;
  end;
  if not TryStrToInt64(Trim(RecoveryPriorEdit.Text), AttemptID) or (AttemptID <= 0) then
  begin
    ShowStatus('Enter the number of the earlier attempt for this label.');
    Exit;
  end;
  LabelID := FController.SelectedLabels[0];
  SetLength(Prior, 1);
  Prior[0] := TPrintSelection.Original(LabelID);
  Prior[0].PriorID := AttemptID;
  RunAsync(pcakRecovery, 0,
    procedure
    begin
      OpResult := FController.PrepareReplacement(
        ReplacementCategories[RecoveryCategoryCombo.ItemIndex],
        RecoveryReasonEdit.Text, RecoveryEvidenceEdit.Text, Prior, True);
    end,
    procedure
    begin
      if OpResult.Outcome = poSuccess then
        ShowStatus('Replacement prepared. Nothing is printed until you choose "Print prepared".')
      else
        ShowStatus('Replacement: ' + PlainReason(FController.LastDetail) + ' (' +
          PlainCode(PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(OpResult.Outcome))) + ')');
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.SubmitPreparedClick(Sender: TObject);
var
  OpResult: TPrintResult;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if MessageDlg('Print the prepared replacement? Sending it to the printer does not prove that the label came out.',
    mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  RunAsync(pcakSubmit, 0,
    procedure
    begin
      OpResult := FController.SubmitPrepared;
    end,
    procedure
    begin
      ShowStatus('Prepared request: ' + PlainReason(FController.LastDetail) + ' (' +
        PlainCode(PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(OpResult.Outcome))) + ')');
      UpdateSummary;
      UpdateStatus;
      UpdateControls;
    end);
end;

end.

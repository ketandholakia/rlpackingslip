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
  RL.PrintCenterQueue;

type
  TPrintCenterAsyncKind = (pcakNone, pcakSearch, pcakDispatch, pcakPreview,
    pcakQueue, pcakQueueDetail, pcakBindings, pcakSubmit, pcakRecovery);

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
    FWorkerJobID: Int64;
    FClosing, FCancelRequested, FFirstShow: Boolean;
    FInitialDispatch: TGUID;
    FDispatchRows: TArray<TDispatchListRow>;
    FQueuePage: TPrintCenterQueuePage;
    FQueueDetail: TPrintCenterQueueDetail;
    FPreviewZoom: Integer;
    FAspect: Double;
    FUpdating: Boolean;
    Pages: TPageControl;
    PrintTab, QueueTab: TTabSheet;
    TitleLabel, AgentLabel, PrinterLabel, QueueStatusLabel: TLabel;
    RefreshButton: TButton;
    FilterPanel, MainPanel, SummaryPanel, PreviewPanel, PreviewToolbar: TPanel;
    DispatchFilterPanel: TPanel;
    DispatchNumberEdit, CustomerEdit, POEdit, ProductEdit, FromEdit, ToEdit: TEdit;
    StateCombo: TComboBox;
    IncludeHistoryCheck: TCheckBox;
    SearchButton, HistoryButton, OpenDispatchButton: TButton;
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
    QueueIncludeHistoryCheck, QueueRecoveryCheck: TCheckBox;
    QueueRefreshButton, QueueNextPageButton, QueueLookupButton: TButton;
    QueueGrid, AttemptGrid: TStringGrid;
    QueueGapLabel, QueueDetailLabel: TLabel;
    RecoveryPanel: TPanel;
    RecoveryCategoryCombo, DecisionCombo, JournalActionCombo: TComboBox;
    RecoveryReasonEdit, RecoveryEvidenceEdit, RecoveryPriorEdit: TEdit;
    CancelQueueButton, ReconcileButton, ConfirmPhysicalButton, VoidWasteButton,
    ResolveJournalButton, PrepareReplacementButton, SubmitPreparedButton: TButton;
    procedure Px;
    function DpiValue(Value: Integer): Integer;
    function AddLabel(Parent: TWinControl; const Caption: string; X, Y, W, H: Integer): TLabel;
    function AddButton(Parent: TWinControl; const Caption: string; X, Y, W: Integer;
      Handler: TNotifyEvent): TButton;
    function AddEdit(Parent: TWinControl; X, Y, W: Integer): TEdit;
    procedure BuildLayout;
    procedure RunAsync(Kind: TPrintCenterAsyncKind; Token: Int64; Work, Success: TProc);
    procedure CheckWorker(Sender: TObject);
    procedure FinishWorker;
    procedure CancelWorkerForClose;
    procedure UpdateControls;
    procedure UpdateStatus;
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
    procedure RefreshQueueFromControls;
    procedure ShowStatus(const Text: string);
    procedure SearchClick(Sender: TObject);
    procedure HistoryClick(Sender: TObject);
    procedure OpenDispatchClick(Sender: TObject);
    procedure LoadDispatchByUUID(const UUID: TGUID);
    procedure DispatchListDblClick(Sender: TObject);
    procedure DispatchListSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure RefreshClick(Sender: TObject);
    procedure ProductGridClick(Sender: TObject);
    procedure ProductGridKeyPress(Sender: TObject; var Key: Char);
    procedure BoxGridClick(Sender: TObject);
    procedure BoxGridKeyPress(Sender: TObject; var Key: Char);
    procedure PreviewNavigate(Sender: TObject);
    procedure PreviewGoClick(Sender: TObject);
    procedure PreviewZoomClick(Sender: TObject);
    procedure PreviewResize(Sender: TObject);
    procedure SetCopiesClick(Sender: TObject);
    procedure ConfirmCopiesClick(Sender: TObject);
    procedure PrintSelectedClick(Sender: TObject);
    procedure BindingRefreshClick(Sender: TObject);
    procedure BindingChanged(Sender: TObject);
    procedure QueueRefreshClick(Sender: TObject);
    procedure QueueNextPageClick(Sender: TObject);
    procedure QueueLookupClick(Sender: TObject);
    procedure QueueActionClick(Sender: TObject);
    procedure PrepareReplacementClick(Sender: TObject);
    procedure SubmitPreparedClick(Sender: TObject);
    procedure FormShown(Sender: TObject);
    procedure FormCloseQuery(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Configure(const Controller: TPrintCenterController;
      const QueueController: TPrintCenterQueueController);
    procedure RequestDispatch(const DispatchUUID: TGUID);
  end;

implementation

uses
  Winapi.Windows,
  System.Math,
  System.UITypes,
  Vcl.Dialogs,
  RL.DispatchWorkflow;

constructor TPrintCenterConfirmForm.CreateForConfirmation(AOwner: TComponent;
  const Confirmation: TPrintCenterConfirmation);
var
  Details: string;
  ConfirmLabel: TLabel;
begin
  inherited CreateNew(AOwner);
  Caption := 'Confirm packing-slip print request';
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
  Details := 'Dispatch: ' + Confirmation.Header.DispatchNumber + sLineBreak +
    'Customer: ' + Confirmation.Header.CustomerName + sLineBreak +
    'PO number: ' + Confirmation.Header.PONumber + sLineBreak +
    'Products: ' + Confirmation.ProductsText + sLineBreak +
    'Box scope: ' + Confirmation.BoxScopeText + sLineBreak +
    Format('Copies per label: %d | Total physical labels: %d',
      [Confirmation.Summary.CopiesPerLabel, Confirmation.Summary.TotalPhysicalLabels]) + sLineBreak +
    'Printer / profile: ' + Confirmation.PrinterText + sLineBreak +
    'Approved stock: ' + Confirmation.ApprovedStockText + sLineBreak +
    'Original history: ' + Confirmation.OriginalHistoryText + sLineBreak;
  if Confirmation.ReprintWarning <> '' then
    Details := Details + 'Reprint warning: ' + Confirmation.ReprintWarning + sLineBreak;
  if not Confirmation.CanConfirm then
    Details := Details + sLineBreak + 'CONFIRMATION DISABLED: ' + Confirmation.DisabledReason
  else
    Details := Details + sLineBreak +
      'Confirm deliberately. Spool acceptance is not physical output confirmation.';
  FMemo.Text := Details;
  ConfirmLabel := TLabel.Create(Self);
  ConfirmLabel.Parent := Self;
  ConfirmLabel.Align := alTop;
  ConfirmLabel.Height := 30;
  ConfirmLabel.Caption := 'Review every field before confirming. Enter does not submit by default.';
  FCancel := TButton.Create(Self);
  FCancel.Parent := Self;
  FCancel.Align := alBottom;
  FCancel.Caption := 'Cancel';
  FCancel.ModalResult := mrCancel;
  FCancel.Cancel := True;
  FConfirm := TButton.Create(Self);
  FConfirm.Parent := Self;
  FConfirm.Align := alBottom;
  FConfirm.Caption := 'Confirm deliberate print request';
  FConfirm.ModalResult := mrOk;
  FConfirm.Default := False;
  FConfirm.Enabled := Confirmation.CanConfirm;
end;

constructor TPrintCenterForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  Caption := 'Radhe Labels - Print Center';
  Position := poScreenCenter;
  Scaled := True;
  KeyPreview := True;
  Width := Min(DpiValue(1360), Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect.Width);
  Height := Min(DpiValue(840), Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect.Height);
  Constraints.MinWidth := DpiValue(1040);
  Constraints.MinHeight := DpiValue(660);
  BuildLayout;
  OnShow := FormShown;
  OnCloseQuery := FormCloseQuery;
  OnKeyDown := FormKeyDown;
  UpdateControls;
end;

destructor TPrintCenterForm.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  CancelWorkerForClose;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  FComplete := nil;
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

procedure TPrintCenterForm.Px;
begin
  // Kept as a named hook for DPI-aware layout readability.
end;

function TPrintCenterForm.AddLabel(Parent: TWinControl; const Caption: string;
  X, Y, W, H: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := Parent;
  Result.Caption := Caption;
  Result.AutoSize := False;
  Result.WordWrap := True;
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

procedure TPrintCenterForm.BuildLayout;
var
  FilterLabel: TLabel;
  GridCol: Integer;
  Toolbar: TPanel;
  QueueToolbar, RecoveryRow: TPanel;
begin
  Toolbar := TPanel.Create(Self);
  Toolbar.Parent := Self;
  Toolbar.Align := alTop;
  Toolbar.Height := DpiValue(54);
  Toolbar.BevelOuter := bvNone;
  TitleLabel := AddLabel(Toolbar, 'Print Center', 12, 8, 160, 26);
  TitleLabel.Font.Size := 14;
  TitleLabel.Font.Style := [fsBold];
  RefreshButton := AddButton(Toolbar, '&Refresh status', 178, 8, 116, RefreshClick);
  AgentLabel := AddLabel(Toolbar, 'Agent: unavailable (no fabricated status)', 306, 5, 300, 20);
  PrinterLabel := AddLabel(Toolbar, 'Printer: unavailable', 306, 25, 300, 20);
  QueueStatusLabel := AddLabel(Toolbar, 'Queue: unavailable', 616, 5, 380, 20);
  StatusLabel := AddLabel(Toolbar, 'Ready', 616, 25, 680, 20);

  Pages := TPageControl.Create(Self);
  Pages.Parent := Self;
  Pages.Align := alClient;
  PrintTab := TTabSheet.Create(Pages);
  PrintTab.PageControl := Pages;
  PrintTab.Caption := 'Print Center';
  QueueTab := TTabSheet.Create(Pages);
  QueueTab.PageControl := Pages;
  QueueTab.Caption := 'Queue & Recovery';

  DispatchFilterPanel := TPanel.Create(PrintTab);
  DispatchFilterPanel.Parent := PrintTab;
  DispatchFilterPanel.Align := alTop;
  DispatchFilterPanel.Height := DpiValue(184);
  DispatchFilterPanel.BevelOuter := bvNone;
  FilterLabel := AddLabel(DispatchFilterPanel, 'Dispatch no.', 8, 4, 110, 18);
  DispatchNumberEdit := AddEdit(DispatchFilterPanel, 8, 22, 110);
  FilterLabel.FocusControl := DispatchNumberEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'Customer', 126, 4, 150, 18);
  CustomerEdit := AddEdit(DispatchFilterPanel, 126, 22, 150);
  FilterLabel.FocusControl := CustomerEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'PO number', 284, 4, 130, 18);
  POEdit := AddEdit(DispatchFilterPanel, 284, 22, 130);
  FilterLabel.FocusControl := POEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'Product', 422, 4, 140, 18);
  ProductEdit := AddEdit(DispatchFilterPanel, 422, 22, 140);
  FilterLabel.FocusControl := ProductEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'From yyyy-mm-dd', 570, 4, 130, 18);
  FromEdit := AddEdit(DispatchFilterPanel, 570, 22, 130);
  FilterLabel.FocusControl := FromEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'To yyyy-mm-dd', 708, 4, 130, 18);
  ToEdit := AddEdit(DispatchFilterPanel, 708, 22, 130);
  FilterLabel.FocusControl := ToEdit;
  FilterLabel := AddLabel(DispatchFilterPanel, 'Lifecycle', 846, 4, 100, 18);
  StateCombo := TComboBox.Create(Self);
  StateCombo.Parent := DispatchFilterPanel;
  StateCombo.Style := csDropDownList;
  StateCombo.Items.Add('Eligible issued (default)');
  StateCombo.Items.Add('Draft');
  StateCombo.Items.Add('Issued');
  StateCombo.Items.Add('Closed');
  StateCombo.Items.Add('Cancelled');
  StateCombo.ItemIndex := 0;
  StateCombo.SetBounds(DpiValue(846), DpiValue(22), DpiValue(164), DpiValue(26));
  FilterLabel.FocusControl := StateCombo;
  IncludeHistoryCheck := TCheckBox.Create(Self);
  IncludeHistoryCheck.Parent := DispatchFilterPanel;
  IncludeHistoryCheck.Caption := 'Authorized historical inspection (separate from print eligibility)';
  IncludeHistoryCheck.SetBounds(DpiValue(8), DpiValue(58), DpiValue(410), DpiValue(24));
  SearchButton := AddButton(DispatchFilterPanel, '&Search dispatches', 430, 56, 142, SearchClick);
  SearchButton.Default := False;
  HistoryButton := AddButton(DispatchFilterPanel, '&Historical page', 580, 56, 126, HistoryClick);
  OpenDispatchButton := AddButton(DispatchFilterPanel, '&Load selected', 714, 56, 116, OpenDispatchClick);
  FilterLabel := AddLabel(DispatchFilterPanel, 'Approved printer binding (explicit selection; protected discovery)', 8, 88, 500, 18);
  BindingCombo := TComboBox.Create(Self);
  BindingCombo.Parent := DispatchFilterPanel;
  BindingCombo.Style := csDropDownList;
  BindingCombo.Items.Add('Select approved binding (explicit)');
  BindingCombo.ItemIndex := 0;
  BindingCombo.SetBounds(DpiValue(8), DpiValue(106), DpiValue(520), DpiValue(26));
  BindingCombo.OnChange := BindingChanged;
  FilterLabel.FocusControl := BindingCombo;
  BindingRefreshButton := AddButton(DispatchFilterPanel, '&Discover bindings', 536, 104, 142, BindingRefreshClick);
  BindingInfoLabel := AddLabel(DispatchFilterPanel, 'No binding selected; production printing disabled.', 688, 106, 560, 20);
  DispatchList := TListView.Create(Self);
  DispatchList.Parent := DispatchFilterPanel;
  DispatchList.SetBounds(DpiValue(8), DpiValue(136), DpiValue(1100), DpiValue(44));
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
  SummaryPanel.Height := DpiValue(106);
  SummaryPanel.BevelOuter := bvNone;
  HeaderLabel := AddLabel(SummaryPanel, 'Select a dispatch to review issued packing slips.', 10, 4, 760, 20);
  SummaryLabel := AddLabel(SummaryPanel, 'No selection', 10, 26, 640, 24);
  WarningsLabel := AddLabel(SummaryPanel, '', 10, 52, 760, 44);
  FilterLabel := AddLabel(SummaryPanel, 'Copies / label', 780, 4, 100, 18);
  CopiesEdit := AddEdit(SummaryPanel, 780, 24, 64);
  CopiesEdit.Text := '1';
  FilterLabel.FocusControl := CopiesEdit;
  SetCopiesButton := AddButton(SummaryPanel, 'Set copies', 850, 23, 86, SetCopiesClick);
  ConfirmCopiesButton := AddButton(SummaryPanel, 'Confirm copies', 942, 23, 104, ConfirmCopiesClick);
  PrintSelectedButton := AddButton(SummaryPanel, 'Print Selected...', 1054, 23, 132, PrintSelectedClick);
  PrintSelectedButton.Default := False;

  MainPanel := TPanel.Create(PrintTab);
  MainPanel.Parent := PrintTab;
  MainPanel.Align := alClient;
  MainPanel.BevelOuter := bvNone;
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
  ProductGrid.RowCount := 1;
  ProductGrid.ColCount := 6;
  ProductGrid.FixedRows := 1;
  ProductGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing, goColMoving];
  ProductGrid.OnClick := ProductGridClick;
  ProductGrid.OnKeyPress := ProductGridKeyPress;
  for GridCol := 0 to 5 do ProductGrid.Cols[GridCol].Text := '';
  ProductGrid.Cells[0, 0] := 'Select';
  ProductGrid.Cells[1, 0] := 'Product ID / code';
  ProductGrid.Cells[2, 0] := 'Product name';
  ProductGrid.Cells[3, 0] := 'Total quantity';
  ProductGrid.Cells[4, 0] := 'Boxes';
  ProductGrid.Cells[5, 0] := 'Selected';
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
  BoxGrid.RowCount := 1;
  BoxGrid.ColCount := 6;
  BoxGrid.FixedRows := 1;
  BoxGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing, goColMoving];
  BoxGrid.OnClick := BoxGridClick;
  BoxGrid.OnKeyPress := BoxGridKeyPress;
  BoxGrid.Cells[0, 0] := 'Select';
  BoxGrid.Cells[1, 0] := 'Box / total';
  BoxGrid.Cells[2, 0] := 'Quantity';
  BoxGrid.Cells[3, 0] := 'Packing details';
  BoxGrid.Cells[4, 0] := 'Print status';
  BoxGrid.Cells[5, 0] := 'Label / product';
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
  PreviewPositionLabel := AddLabel(PreviewToolbar, 'No label selected', 230, 44, 200, 20);
  StockLabel := AddLabel(PreviewPanel, 'Stock qualification unavailable', 4, 66, 420, 20);
  StockLabel.Align := alBottom;
  StockLabel.Height := DpiValue(34);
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
  FilterLabel := AddLabel(QueueFilterPanel, 'Known job ID', 8, 4, 90, 18);
  QueueJobEdit := AddEdit(QueueFilterPanel, 8, 22, 90);
  FilterLabel.FocusControl := QueueJobEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Dispatch no.', 106, 4, 120, 18);
  QueueDispatchEdit := AddEdit(QueueFilterPanel, 106, 22, 120);
  FilterLabel.FocusControl := QueueDispatchEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Request UUID', 234, 4, 200, 18);
  QueueRequestEdit := AddEdit(QueueFilterPanel, 234, 22, 220);
  QueueRequestEdit.MaxLength := 36;
  FilterLabel.FocusControl := QueueRequestEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Customer', 462, 4, 130, 18);
  QueueCustomerEdit := AddEdit(QueueFilterPanel, 462, 22, 150);
  FilterLabel.FocusControl := QueueCustomerEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Requester', 620, 4, 110, 18);
  QueueRequesterEdit := AddEdit(QueueFilterPanel, 620, 22, 140);
  QueueRequesterEdit.MaxLength := 80;
  FilterLabel.FocusControl := QueueRequesterEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'Queue state', 768, 4, 130, 18);
  QueueStatusCombo := TComboBox.Create(Self);
  QueueStatusCombo.Parent := QueueFilterPanel;
  QueueStatusCombo.Style := csDropDownList;
  QueueStatusCombo.Items.Add('Any');
  QueueStatusCombo.Items.Add('Prepared');
  QueueStatusCombo.Items.Add('Processing');
  QueueStatusCombo.Items.Add('Submitted');
  QueueStatusCombo.Items.Add('Failed safely');
  QueueStatusCombo.Items.Add('Unknown');
  QueueStatusCombo.Items.Add('Cancelled');
  QueueStatusCombo.Items.Add('Physically confirmed');
  QueueStatusCombo.Items.Add('Recovery required');
  QueueStatusCombo.ItemIndex := 0;
  QueueStatusCombo.SetBounds(DpiValue(768), DpiValue(22), DpiValue(150), DpiValue(26));
  QueueRefreshButton := AddButton(QueueFilterPanel, '&Refresh queue', 926, 20, 112, QueueRefreshClick);
  QueueLookupButton := AddButton(QueueFilterPanel, '&Lookup job', 1046, 20, 112, QueueLookupClick);
  FilterLabel := AddLabel(QueueFilterPanel, 'From date', 8, 56, 110, 18);
  QueueFromEdit := AddEdit(QueueFilterPanel, 8, 74, 120);
  FilterLabel.FocusControl := QueueFromEdit;
  FilterLabel := AddLabel(QueueFilterPanel, 'To date', 136, 56, 110, 18);
  QueueToEdit := AddEdit(QueueFilterPanel, 136, 74, 120);
  FilterLabel.FocusControl := QueueToEdit;
  QueueRecoveryCheck := TCheckBox.Create(Self);
  QueueRecoveryCheck.Parent := QueueFilterPanel;
  QueueRecoveryCheck.Caption := 'Recovery required only';
  QueueRecoveryCheck.SetBounds(DpiValue(266), DpiValue(76), DpiValue(190), DpiValue(24));
  QueueIncludeHistoryCheck := TCheckBox.Create(Self);
  QueueIncludeHistoryCheck.Parent := QueueFilterPanel;
  QueueIncludeHistoryCheck.Caption := 'Bounded visible jobs; historical states are not hidden';
  QueueIncludeHistoryCheck.Checked := True;
  QueueIncludeHistoryCheck.Enabled := False;
  QueueIncludeHistoryCheck.SetBounds(DpiValue(464), DpiValue(76), DpiValue(360), DpiValue(24));
  QueueNextPageButton := AddButton(QueueFilterPanel, 'Next &page', 926, 72, 112, QueueNextPageClick);
  QueueGapLabel := AddLabel(QueueFilterPanel,
    'Bounded protected queue page; spool submission is never physical confirmation.',
    8, 106, 1100, 40);

  QueueGrid := TStringGrid.Create(Self);
  QueueGrid.Parent := QueueTab;
  QueueGrid.Align := alTop;
  QueueGrid.Height := DpiValue(200);
  QueueGrid.FixedRows := 1;
  QueueGrid.RowCount := 1;
  QueueGrid.ColCount := 20;
  QueueGrid.ScrollBars := ssBoth;
  QueueGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing, goColMoving];
  QueueGrid.Cells[0, 0] := 'Job';
  QueueGrid.Cells[1, 0] := 'Request UUID';
  QueueGrid.Cells[2, 0] := 'Dispatch / rev';
  QueueGrid.Cells[3, 0] := 'Customer';
  QueueGrid.Cells[4, 0] := 'Requester';
  QueueGrid.Cells[5, 0] := 'Requested UTC';
  QueueGrid.Cells[6, 0] := 'Type / replacement';
  QueueGrid.Cells[7, 0] := 'Labels';
  QueueGrid.Cells[8, 0] := 'Copies';
  QueueGrid.Cells[9, 0] := 'Prepared';
  QueueGrid.Cells[10, 0] := 'Processing';
  QueueGrid.Cells[11, 0] := 'Submitted';
  QueueGrid.Cells[12, 0] := 'Failed safe';
  QueueGrid.Cells[13, 0] := 'UNKNOWN';
  QueueGrid.Cells[14, 0] := 'Cancelled';
  QueueGrid.Cells[15, 0] := 'Physically confirmed';
  QueueGrid.Cells[16, 0] := 'Queue state';
  QueueGrid.Cells[17, 0] := 'Recovery required';
  QueueGrid.Cells[18, 0] := 'Failure code / reason';
  QueueGrid.Cells[19, 0] := 'Last activity UTC';

  AttemptGrid := TStringGrid.Create(Self);
  AttemptGrid.Parent := QueueTab;
  AttemptGrid.Align := alClient;
  AttemptGrid.FixedRows := 1;
  AttemptGrid.RowCount := 1;
  AttemptGrid.ColCount := 12;
  AttemptGrid.ScrollBars := ssBoth;
  AttemptGrid.Options := [goFixedVertLine, goFixedHorzLine, goVertLine, goHorzLine, goRowSelect, goColSizing, goColMoving];
  AttemptGrid.Cells[0, 0] := 'Attempt';
  AttemptGrid.Cells[1, 0] := 'Job';
  AttemptGrid.Cells[2, 0] := 'Job item';
  AttemptGrid.Cells[3, 0] := 'Label';
  AttemptGrid.Cells[4, 0] := 'Copy';
  AttemptGrid.Cells[5, 0] := 'Prior attempt';
  AttemptGrid.Cells[6, 0] := 'State';
  AttemptGrid.Cells[7, 0] := 'Disposition';
  AttemptGrid.Cells[8, 0] := 'Decision reason';
  AttemptGrid.Cells[9, 0] := 'Error / reason';
  AttemptGrid.Cells[10, 0] := 'Physical / waste observation';
  AttemptGrid.Cells[11, 0] := 'Recovery / last observation';
  QueueDetailLabel := AddLabel(QueueTab, 'Select a known job to inspect attempts.', 8, 8, 500, 20);
  QueueDetailLabel.Align := alTop;
  RecoveryPanel := TPanel.Create(QueueTab);
  RecoveryPanel.Parent := QueueTab;
  RecoveryPanel.Align := alBottom;
  RecoveryPanel.Height := DpiValue(126);
  RecoveryPanel.BevelOuter := bvNone;
  FilterLabel := AddLabel(RecoveryPanel, 'Replacement category', 8, 4, 150, 18);
  RecoveryCategoryCombo := TComboBox.Create(Self);
  RecoveryCategoryCombo.Parent := RecoveryPanel;
  RecoveryCategoryCombo.Style := csDropDownList;
  RecoveryCategoryCombo.Items.Add('DAMAGED_LABEL');
  RecoveryCategoryCombo.Items.Add('MISSING_LABEL');
  RecoveryCategoryCombo.ItemIndex := 0;
  RecoveryCategoryCombo.SetBounds(DpiValue(8), DpiValue(22), DpiValue(150), DpiValue(26));
  FilterLabel.FocusControl := RecoveryCategoryCombo;
  FilterLabel := AddLabel(RecoveryPanel, 'Reason (bounded)', 168, 4, 180, 18);
  RecoveryReasonEdit := AddEdit(RecoveryPanel, 168, 22, 180);
  RecoveryReasonEdit.MaxLength := 200;
  FilterLabel.FocusControl := RecoveryReasonEdit;
  FilterLabel := AddLabel(RecoveryPanel, 'Evidence (bounded)', 358, 4, 210, 18);
  RecoveryEvidenceEdit := AddEdit(RecoveryPanel, 358, 22, 210);
  RecoveryEvidenceEdit.MaxLength := 180;
  FilterLabel.FocusControl := RecoveryEvidenceEdit;
  FilterLabel := AddLabel(RecoveryPanel, 'Prior attempt ID', 578, 4, 110, 18);
  RecoveryPriorEdit := AddEdit(RecoveryPanel, 578, 22, 90);
  FilterLabel.FocusControl := RecoveryPriorEdit;
  FilterLabel := AddLabel(RecoveryPanel, 'Reconcile decision', 678, 4, 130, 18);
  DecisionCombo := TComboBox.Create(Self);
  DecisionCombo.Parent := RecoveryPanel;
  DecisionCombo.Style := csDropDownList;
  DecisionCombo.Items.Add('NO_REPRINT');
  DecisionCombo.Items.Add('REPLACE');
  DecisionCombo.ItemIndex := 0;
  DecisionCombo.SetBounds(DpiValue(678), DpiValue(22), DpiValue(116), DpiValue(26));
  FilterLabel.FocusControl := DecisionCombo;
  FilterLabel := AddLabel(RecoveryPanel, 'Journal action', 804, 4, 130, 18);
  JournalActionCombo := TComboBox.Create(Self);
  JournalActionCombo.Parent := RecoveryPanel;
  JournalActionCombo.Style := csDropDownList;
  JournalActionCombo.Items.Add('Resolve verified receipt');
  JournalActionCombo.Items.Add('Resolve verified absent');
  JournalActionCombo.ItemIndex := 0;
  JournalActionCombo.SetBounds(DpiValue(804), DpiValue(22), DpiValue(190), DpiValue(26));
  FilterLabel.FocusControl := JournalActionCombo;
  RecoveryRow := TPanel.Create(RecoveryPanel);
  RecoveryRow.Parent := RecoveryPanel;
  RecoveryRow.Align := alBottom;
  RecoveryRow.Height := DpiValue(42);
  RecoveryRow.BevelOuter := bvNone;
  CancelQueueButton := AddButton(RecoveryRow, 'Cancel remaining (supervisor)', 8, 6, 170, QueueActionClick);
  CancelQueueButton.Tag := 1;
  ReconcileButton := AddButton(RecoveryRow, 'Reconcile UNKNOWN', 186, 6, 132, QueueActionClick);
  ReconcileButton.Tag := 2;
  ConfirmPhysicalButton := AddButton(RecoveryRow, 'Confirm physical', 326, 6, 108, QueueActionClick);
  ConfirmPhysicalButton.Tag := 3;
  VoidWasteButton := AddButton(RecoveryRow, 'Void waste', 442, 6, 88, QueueActionClick);
  VoidWasteButton.Tag := 4;
  ResolveJournalButton := AddButton(RecoveryRow, 'Resolve journal', 538, 6, 106, QueueActionClick);
  ResolveJournalButton.Tag := 5;
  PrepareReplacementButton := AddButton(RecoveryRow, 'Prepare replacement', 652, 6, 132, PrepareReplacementClick);
  SubmitPreparedButton := AddButton(RecoveryRow, 'Submit prepared', 792, 6, 112, SubmitPreparedClick);

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 80;
  FTimer.OnTimer := CheckWorker;
  Pages.ActivePage := PrintTab;
end;

procedure TPrintCenterForm.Configure(const Controller: TPrintCenterController;
  const QueueController: TPrintCenterQueueController);
begin
  FController := Controller;
  FQueueController := QueueController;
  if FController <> nil then
  begin
    FAuth := FController.Authorization;
    FPolicy := FController.Policy;
    FBinding := FController.Binding;
  end;
  UpdateControls;
  UpdateStatus;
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
  if FWorker <> nil then
  begin
    FCancelRequested := True;
    FClosing := True;
    if FController <> nil then FController.CancelRequests;
    if FQueueController <> nil then FQueueController.CancelRequests;
    ShowStatus('Cancelling active Print Center operation; the form will close when it settles safely.');
    CanClose := False;
    Exit;
  end;
  CanClose := True;
end;

procedure TPrintCenterForm.FormKeyDown(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    if FWorker <> nil then
    begin
      FCancelRequested := True;
      if FController <> nil then FController.CancelRequests;
      ShowStatus('Cancellation requested for the active operation.');
    end;
  end;
end;

procedure TPrintCenterForm.RunAsync(Kind: TPrintCenterAsyncKind; Token: Int64;
  Work, Success: TProc);
var
  FailureText: string;
begin
  if FWorker <> nil then Exit;
  FWorkerKind := Kind;
  FWorkerToken := Token;
  FailureText := '';
  FWorkerFailure := '';
  FComplete :=
    procedure
    begin
      if FailureText <> '' then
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
  FWorker.FreeOnTerminate := False;
  FTimer.Enabled := True;
  UpdateControls;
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
begin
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
end;

procedure TPrintCenterForm.CancelWorkerForClose;
begin
  FCancelRequested := True;
  if FController <> nil then FController.CancelRequests;
  if FQueueController <> nil then FQueueController.CancelRequests;
end;

procedure TPrintCenterForm.UpdateControls;
var
  CanAct, CanRecover: Boolean;
begin
  if FController = nil then
  begin
    if RefreshButton <> nil then RefreshButton.Enabled := False;
    Exit;
  end;
  CanAct := (FWorker = nil) and FAuth.CanPrepare;
  CanRecover := (FWorker = nil) and FAuth.IsSupervisor;
  RefreshButton.Enabled := FWorker = nil;
  SearchButton.Enabled := (FWorker = nil) and FAuth.CanSearch;
  HistoryButton.Enabled := (FWorker = nil) and FAuth.CanSearch and FAuth.CanPreview;
  OpenDispatchButton.Enabled := (FWorker = nil) and FAuth.CanPreview and
    (DispatchList.ItemIndex >= 0);
  SetCopiesButton.Enabled := CanAct and (FController.SelectedLabelCount > 0);
  ConfirmCopiesButton.Enabled := CanAct and (FController.Copies > 1) and
    not FController.CopiesConfirmed;
  PrintSelectedButton.Enabled := FWorker = nil;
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
  SubmitPreparedButton.Enabled := FWorker = nil and
    (not IsEqualGUID(FController.PreparedUUID, TGUID.Empty)) and
    (not FController.RecoveryRequired);
end;

procedure TPrintCenterForm.UpdateStatus;
var
  Status: TPrintCenterAgentStatus;
begin
  if FController = nil then Exit;
  Status := FController.BuildAgentStatus;
  if Status.AgentAvailabilityKnown then AgentLabel.Caption := 'Agent: ' + Status.AgentAvailability
  else AgentLabel.Caption := 'Agent: unavailable (no fabricated online status)';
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
    if Status.QueueHeld then QueueStatusLabel.Caption := 'Queue: HELD | ' + Status.BackendState
    else QueueStatusLabel.Caption := 'Queue: not held | ' + Status.BackendState;
  end
  else QueueStatusLabel.Caption := 'Queue: status unavailable | ' + Status.BackendState;
  if not Status.BackendAvailable then
    ShowStatus(Status.BackendState);
  UpdateBindingDisplay;
end;

procedure TPrintCenterForm.UpdateBindingDisplay;
begin
  if BindingInfoLabel = nil then Exit;
  if (FController <> nil) and IsValidPrintCenterBinding(FController.Binding) then
    BindingInfoLabel.Caption := Format(
      'Selected: %s | profile %d rev %d | hash %s... | %s',
      [FController.Binding.QueueName, FController.Binding.ProfileID,
       FController.Binding.ProfileRevision,
       Copy(FController.Binding.BindingHash, 1, 12),
       FController.Binding.QualificationState])
  else if (FController <> nil) and (FController.Binding.BindingHash <> '') then
    BindingInfoLabel.Caption := Format(
      'Blocked binding: profile %d rev %d | %s / %s | explicit re-selection required',
      [FController.Binding.ProfileID, FController.Binding.ProfileRevision,
       FController.Binding.QualificationState, FController.Binding.ApprovalStatus])
  else
    BindingInfoLabel.Caption := 'No binding selected; production printing remains disabled.';
end;

procedure TPrintCenterForm.BindingRefreshClick(Sender: TObject);
var
  BindingOutcome: TPrintCenterBindingOutcome;
  I: Integer;
  Item: TPrintCenterBindingRecord;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if not FController.BindingReaderAvailable then
  begin
    ShowStatus('Protected approved-binding discovery is not configured.');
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
      BindingCombo.Items.Add('Select approved binding (explicit)');
      SetLength(FBindingHashes, 0);
      if BindingOutcome = pboSuccess then
      begin
        for I := 0 to High(FController.Bindings) do
        begin
          Item := FController.Bindings[I];
          if Item.Active then
            BindingCombo.Items.Add(Format('%s | profile %s rev %d | %s | %s...',
              [Item.QueueName, Item.ProfileName, Item.ProfileRevision,
               Item.QualificationState, Copy(Item.BindingHash, 1, 12)]))
          else
            BindingCombo.Items.Add(Format('%s | profile %s rev %d | %s / %s (not selectable) | %s...',
              [Item.QueueName, Item.ProfileName, Item.ProfileRevision,
               Item.QualificationState, Item.ApprovalStatus, Copy(Item.BindingHash, 1, 12)]));
          SetLength(FBindingHashes, Length(FBindingHashes) + 1);
          FBindingHashes[High(FBindingHashes)] := Item.BindingHash;
        end;
        BindingCombo.ItemIndex := 0;
        ShowStatus(Format('Loaded %d binding metadata row(s); select one explicitly.',
          [Length(FController.Bindings)]));
      end
      else
      begin
        BindingCombo.ItemIndex := 0;
        ShowStatus('Binding discovery outcome: ' + PrintCenterBindingOutcomeCode(BindingOutcome) +
          ' - ' + FController.LastDetail);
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
        ShowStatus('Approved binding selected explicitly; submission still requires qualification confirmation.')
      else
        ShowStatus('Binding selection rejected: ' + PrintCenterOutcomeCode(Outcome) +
          ' - ' + FController.LastDetail);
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
    Item.SubItems.Add(DispatchStateCode(FDispatchRows[I].State));
    Item.SubItems.Add(IntToStr(FDispatchRows[I].Revision));
  end;
end;

procedure TPrintCenterForm.UpdateDispatchHeader;
begin
  if FController = nil then Exit;
  if IsEqualGUID(FController.CurrentDispatch, TGUID.Empty) then
  begin
    HeaderLabel.Caption := 'Select a dispatch to review issued packing slips.';
    Exit;
  end;
  HeaderLabel.Caption := Format(
    'Dispatch %s | state %s | revision %d | customer %s | PO %s | delivery %s | queue %s',
    [FController.Header.DispatchNumber, FController.Header.State,
     FController.Header.Revision, FController.Header.CustomerName,
     FController.Header.PONumber, StringReplace(FController.Header.DeliveryAddress, sLineBreak, ' ', [rfReplaceAll]),
     FController.Header.QueueName]);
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
    ProductGrid.RowCount := Max(2, Length(Products) + 1);
    for I := 0 to High(Products) do
    begin
      case Products[I].SelectionState of
        pcssAll: Mark := '[x]';
        pcssPartial: Mark := '[-] partial';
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
    BoxGrid.RowCount := Max(2, Length(Boxes) + 1);
    for I := 0 to High(Boxes) do
    begin
      if Boxes[I].Selected then Mark := '[x]' else Mark := '[ ]';
      BoxGrid.Cells[0, I + 1] := Mark;
      BoxGrid.Cells[1, I + 1] := Format('%d / %d', [Boxes[I].BoxNumber, Boxes[I].BoxTotal]);
      BoxGrid.Cells[2, I + 1] := IntToStr(Boxes[I].Quantity);
      BoxGrid.Cells[3, I + 1] := Boxes[I].PackingText;
      if Boxes[I].PreviewLoaded and not Boxes[I].PreviewValid then
        BoxGrid.Cells[4, I + 1] := 'Proof error: ' + Boxes[I].PreviewError
      else if Boxes[I].HasPrintHistory then BoxGrid.Cells[4, I + 1] := 'Has print history'
      else if Boxes[I].PrintEligible then BoxGrid.Cells[4, I + 1] := 'Eligible'
      else BoxGrid.Cells[4, I + 1] := 'Historical / not printable';
      BoxGrid.Cells[5, I + 1] := Boxes[I].LabelName + ' (item ' + IntToStr(Boxes[I].ItemID) + ')';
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
  PreviewPositionLabel.Caption := Format('Label %d | box %d of %d | nav %d',
    [FController.CurrentPreviewLabelID, Preview.BoxNumber, Preview.BoxTotal,
     FController.NavigationCount]);
  if Preview.BoxNumber > 0 then PreviewBoxEdit.Text := IntToStr(Preview.BoxNumber);
  if Preview.ErrorCode <> '' then
    ShowStatus('Preview state: ' + Preview.ErrorCode + ' — ' + Preview.Detail)
  else
    ShowStatus('Immutable stored proof preview; rendering does not regenerate historical content.');
  if Preview.Stock.WidthUm > 0 then
    StockLabel.Caption := Format('Stock %d x %d um | profile %d rev %d | qualified=%s | kind=%d | printable=%s',
      [Preview.Stock.WidthUm, Preview.Stock.HeightUm, Preview.ProfileID,
       Preview.ProfileRevision, BoolToStr(Preview.Stock.Qualified, True),
       Ord(Preview.Kind), BoolToStr(Preview.Printable, True)])
  else
    StockLabel.Caption := 'Stock qualification unavailable or proof invalid.';
  if (Preview.Valid) and (Length(Preview.BitmapBytes) > 0) then
  begin
    try
      LoadPreviewBitmap;
    except
      PreviewImage.Visible := False;
      ShowStatus('The immutable proof bitmap could not be displayed.');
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
    SummaryLabel.Caption := 'Selected products: 0 | selected boxes: 0 | copies/label: ' +
      IntToStr(FController.Copies) + ' | total physical labels: 0';
    WarningsLabel.Caption := 'No issued boxes selected.';
    Exit;
  end;
  if FController.BuildSummary(Summary) <> pcoSuccess then
  begin
    SummaryLabel.Caption := 'Selection requires correction: ' + FController.LastDetail;
    WarningsLabel.Caption := FController.LastDetail;
    Exit;
  end;
  SummaryLabel.Caption := Format(
    'Selected products: %d | selected boxes: %d | copies/label: %d | total physical labels: %d | queue: %s | profile %d rev %d | stock %d x %d um',
    [Summary.SelectedProducts, Summary.SelectedBoxes, Summary.CopiesPerLabel,
     Summary.TotalPhysicalLabels, Summary.QueueName, Summary.ProfileID,
     Summary.ProfileRevision, Summary.WidthUm, Summary.HeightUm]);
  WarningsText := '';
  for I := 0 to High(Summary.Warnings) do
  begin
    if WarningsText <> '' then WarningsText := WarningsText + ' | ';
    WarningsText := WarningsText + Summary.Warnings[I];
  end;
  if WarningsText = '' then WarningsText := Summary.QualificationStatus;
  WarningsLabel.Caption := Summary.QualificationStatus + sLineBreak + WarningsText;
end;

procedure TPrintCenterForm.RefreshClick(Sender: TObject);
begin
  if FWorker <> nil then Exit;
  if not IsEqualGUID(FController.CurrentDispatch, TGUID.Empty) then
    OpenDispatchClick(Sender)
  else UpdateStatus;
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
  if not TryParseDispatchDate(FromEdit.Text, False, Criteria.HasFromDate, Criteria.FromDate) or
     not TryParseDispatchDate(ToEdit.Text, False, Criteria.HasToDate, Criteria.ToDate) then
  begin
    ShowStatus('Enter dates in yyyy-mm-dd format or leave blank.');
    Exit;
  end;
  Criteria.Customer := CustomerEdit.Text;
  Criteria.PONumber := POEdit.Text;
  Criteria.Product := ProductEdit.Text;
  Criteria.DispatchNumber := Trim(DispatchNumberEdit.Text);
  case StateCombo.ItemIndex of
    0: Criteria.State := dsIssued;
    1: Criteria.State := dsDraft;
    2: Criteria.State := dsIssued;
    3: Criteria.State := dsClosed;
    4: Criteria.State := dsCancelled;
  else
    Criteria.State := dsIssued;
  end;
  if IncludeHistory and (StateCombo.ItemIndex = 0) then Criteria.State := dsAny;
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
      ShowStatus(Format('Loaded %d dispatch row(s) from server-side protected search.', [Length(FDispatchRows)]));
    end);
end;

procedure TPrintCenterForm.HistoryClick(Sender: TObject);
begin
  IncludeHistoryCheck.Checked := True;
  SearchClick(Sender);
end;

procedure TPrintCenterForm.OpenDispatchClick(Sender: TObject);
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if DispatchList.ItemIndex < 0 then
  begin
    ShowStatus('Select a dispatch row first.');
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
        ShowStatus('Dispatch load: ' + FController.LastDetail);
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
    ShowStatus('Select a box or preview first so the item scope is known.');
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

procedure TPrintCenterForm.SetCopiesClick(Sender: TObject);
var
  Copies: Int64;
  Outcome: TPrintCenterOutcome;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if not TryStrToInt64(Trim(CopiesEdit.Text), Copies) then
  begin
    ShowStatus('Enter a whole number of copies per label.');
    Exit;
  end;
  Outcome := FController.SetCopies(Copies);
  if Outcome = pcoInvalidCopyCount then
    ShowStatus(FController.LastDetail)
  else if Outcome = pcoConfirmationRequired then
    ShowStatus('Additional copies require explicit confirmation.')
  else ShowStatus('Copies per label set.');
  UpdateSummary;
  UpdateControls;
end;

procedure TPrintCenterForm.ConfirmCopiesClick(Sender: TObject);
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if MessageDlg('Confirm the requested additional copies per label?', mtConfirmation,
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
  if FController.BuildConfirmation(Confirmation) <> pcoSuccess then
  begin
    ShowStatus('Confirmation summary unavailable: ' + FController.LastDetail);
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
    ShowStatus('Print confirmation cancelled; no request was prepared or submitted.');
    Exit;
  end;
  if not Confirmation.CanConfirm then
  begin
    ShowStatus('Confirmation is disabled: ' + Confirmation.DisabledReason);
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
        ShowStatus('Request accepted into protected queue; physical output remains separate.')
      else
        ShowStatus('Print request outcome: ' + PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(OpResult.Outcome)) + ' — ' + FController.LastDetail);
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
      ShowStatus('Enter a positive known job ID or leave the field blank.');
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
  if not TryParseDispatchDate(QueueFromEdit.Text, False, HasFrom, FromDate) or
     not TryParseDispatchDate(QueueToEdit.Text, False, HasTo, ToDate) then
  begin
    ShowStatus('Enter queue date bounds in yyyy-mm-dd format or leave blank.');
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

procedure TPrintCenterForm.RefreshQueueFromControls;
var
  Filter: TPrintCenterQueueFilter;
begin
  if not ReadQueueFilter(Filter) then Exit;
  if FQueueController <> nil then
  begin
    FQueuePage := FQueueController.RefreshJobs(Filter);
    UpdateQueueGrid;
  end;
end;

procedure TPrintCenterForm.QueueRefreshClick(Sender: TObject);
var
  Filter: TPrintCenterQueueFilter;
begin
  if (FWorker <> nil) or (FQueueController = nil) then Exit;
  if not ReadQueueFilter(Filter) then Exit;
  RunAsync(pcakQueue, FQueueController.BeginRequest,
    procedure
    begin
      FQueuePage := FQueueController.RefreshJobs(Filter);
    end,
    procedure
    begin
      UpdateQueueGrid;
      ShowStatus('Queue refresh: ' + StringReplace(FQueuePage.Detail, sLineBreak, ' ', [rfReplaceAll]));
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.QueueNextPageClick(Sender: TObject);
var
  Filter: TPrintCenterQueueFilter;
begin
  if (FWorker <> nil) or (FQueueController = nil) then Exit;
  if (not FQueuePage.HasMore) or (FQueuePage.NextCursor <= 0) then Exit;
  if not ReadQueueFilter(Filter) then Exit;
  Filter.AfterID := FQueuePage.NextCursor;
  RunAsync(pcakQueue, FQueueController.BeginRequest,
    procedure
    begin
      FQueuePage := FQueueController.RefreshJobs(Filter);
    end,
    procedure
    begin
      UpdateQueueGrid;
      ShowStatus('Queue next page: ' + StringReplace(FQueuePage.Detail, sLineBreak, ' ', [rfReplaceAll]));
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
    ShowStatus('Enter a positive known job ID for protected attempt detail.');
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
      ShowStatus('Known job detail: ' + Detail.Detail);
      UpdateControls;
    end);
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
    QueueGapLabel.Caption := 'Queue refresh unavailable (' + PrintCenterQueueOutcomeCode(FQueuePage.Outcome) +
      '): ' + FQueuePage.Detail
  else if Length(FQueuePage.Jobs) = 0 then
    QueueGapLabel.Caption := 'No queue rows match the current bounded filters; empty is not physical output confirmation.'
  else
    QueueGapLabel.Caption := Format('Loaded %d bounded queue row(s); spool submission is never physical confirmation.',
      [Length(FQueuePage.Jobs)]);
  QueueGrid.RowCount := Max(2, Length(FQueuePage.Jobs) + 1);
  for I := 0 to High(FQueuePage.Jobs) do
  begin
    Job := FQueuePage.Jobs[I];
    QueueGrid.Cells[0, I + 1] := IntToStr(Job.JobID);
    if Job.Known and (Job.RequestUUID <> '') then RequestText := Job.RequestUUID else RequestText := 'Unavailable';
    if Job.Known and (Job.DispatchNumber <> '') then
      DispatchText := Job.DispatchNumber + ' rev ' + IntToStr(Job.DispatchRevision)
    else DispatchText := 'Unavailable';
    if Job.Known and (Job.CustomerName <> '') then CustomerText := Job.CustomerName else CustomerText := 'Unavailable';
    if Job.Known and (Job.RequestedBy <> '') then OperatorText := Job.RequestedBy else OperatorText := 'Unavailable';
    if Job.Known and (Job.RequestedUTC > 0) then
      RequestedText := FormatDateTime('yyyy-mm-dd hh:nn:ss', Job.RequestedUTC)
    else RequestedText := 'Unavailable';
    TypeText := Job.RequestType;
    if Job.IsReplacement then
      TypeText := TypeText + ' / replacement x' + IntToStr(Job.ReplacementCount);
    if Trim(Job.FailureCode) <> '' then
      FailureText := Job.FailureCode + ': ' + Job.FailureReason
    else if Job.FailureReasonKnown then
      FailureText := Job.FailureReason
    else FailureText := 'No failure code recorded';
    if Job.LastActivityUTC > 0 then
      LastActivityText := FormatDateTime('yyyy-mm-dd hh:nn:ss', Job.LastActivityUTC)
    else LastActivityText := 'Unavailable';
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
    if Trim(Job.CurrentStatus) <> '' then QueueGrid.Cells[16, I + 1] := Job.CurrentStatus
    else QueueGrid.Cells[16, I + 1] := 'Unavailable';
    if Job.RecoveryRequired then QueueGrid.Cells[17, I + 1] := 'Recovery required'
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
        'Job %d | request %s | dispatch %s rev %d | customer %s | requester %s | state %s | %s',
        [FQueueDetail.Job.JobID, FQueueDetail.Job.RequestUUID, FQueueDetail.Job.DispatchNumber,
         FQueueDetail.Job.DispatchRevision, FQueueDetail.Job.CustomerName,
         FQueueDetail.Job.RequestedBy, FQueueDetail.Job.CurrentStatus, FQueueDetail.Detail])
    else
      QueueDetailLabel.Caption := FQueueDetail.Detail;
  end
  else if FQueueDetail.Detail <> '' then
    QueueDetailLabel.Caption := FQueueDetail.Detail
  else
    QueueDetailLabel.Caption := 'Select a known visible job to inspect protected attempt history.';
  AttemptGrid.RowCount := Max(2, Length(FQueueDetail.Attempts) + 1);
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
    AttemptGrid.Cells[6, I + 1] := Attempt.Outcome;
    AttemptGrid.Cells[7, I + 1] := Attempt.Disposition;
    AttemptGrid.Cells[8, I + 1] := Attempt.DecisionReason;
    if Attempt.ErrorReasonKnown then AttemptGrid.Cells[9, I + 1] := Attempt.ErrorReason
    else AttemptGrid.Cells[9, I + 1] := 'Reason unavailable';
    ObservationText := '';
    if Attempt.ConfirmedPhysical then ObservationText := 'CONFIRMED_PHYSICAL';
    if Attempt.VoidWaste then
    begin
      if ObservationText <> '' then ObservationText := ObservationText + ' / ';
      ObservationText := ObservationText + 'VOID_WASTE';
    end;
    if Attempt.ObservationCount > 0 then
      ObservationText := ObservationText + ' (' + IntToStr(Attempt.ObservationCount) + ' observation(s))';
    if Trim(Attempt.LastObservationEvent) <> '' then
      ObservationText := ObservationText + ' last=' + Attempt.LastObservationEvent + ': ' + Attempt.LastObservationReason;
    if ObservationText = '' then ObservationText := 'No physical observation';
    AttemptGrid.Cells[10, I + 1] := ObservationText;
    RecoveryText := QueueStatusLabel(Attempt.Status);
    if Attempt.RecoveryRequired then RecoveryText := RecoveryText + ' / RECOVERY REQUIRED';
    if Attempt.HasLastObservationUTC then
      RecoveryText := RecoveryText + ' / obs ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', Attempt.LastObservationUTC);
    AttemptGrid.Cells[11, I + 1] := RecoveryText;
  end;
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
  if (AttemptGrid.Row > 1) then
  begin
    if not TryStrToInt64(AttemptGrid.Cells[0, AttemptGrid.Row], AttemptID) then
      AttemptID := 0;
  end else AttemptID := 0;
  if (Tag = 1) and (JobID <= 0) then
  begin
    ShowStatus('Enter a positive job ID before cancellation.');
    Exit;
  end;
  if (Tag in [2, 3, 4]) and (AttemptID <= 0) then
  begin
    ShowStatus('Select an attempt row before recording a decision or observation.');
    Exit;
  end;
  RunAsync(pcakRecovery, 0,
    procedure
    begin
      case Tag of
        1: begin Outcome := FQueueController.CancelRemaining(JobID, RecoveryReasonEdit.Text); end;
        2: begin Outcome := FQueueController.ReconcileUnknown(AttemptID, DecisionCombo.Items[DecisionCombo.ItemIndex], RecoveryReasonEdit.Text); end;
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
      ShowStatus('Recovery action outcome: ' + PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(Outcome)));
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
    ShowStatus('Select exactly one issued box in Print Center for a replacement.');
    Exit;
  end;
  if not TryStrToInt64(Trim(RecoveryPriorEdit.Text), AttemptID) or (AttemptID <= 0) then
  begin
    ShowStatus('Enter the positive prior attempt ID for the selected label.');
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
        RecoveryCategoryCombo.Items[RecoveryCategoryCombo.ItemIndex],
        RecoveryReasonEdit.Text, RecoveryEvidenceEdit.Text, Prior, True);
    end,
    procedure
    begin
      if OpResult.Outcome = poSuccess then
        ShowStatus('Replacement prepared under supervisor workflow; confirm and submit explicitly.')
      else
        ShowStatus('Replacement preparation outcome: ' +
          PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(OpResult.Outcome)));
      UpdateControls;
    end);
end;

procedure TPrintCenterForm.SubmitPreparedClick(Sender: TObject);
var
  OpResult: TPrintResult;
begin
  if (FWorker <> nil) or (FController = nil) then Exit;
  if MessageDlg('Submit the prepared replacement request? Spool acceptance is not physical output confirmation.',
    mtConfirmation, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  RunAsync(pcakSubmit, 0,
    procedure
    begin
      OpResult := FController.SubmitPrepared;
    end,
    procedure
    begin
      ShowStatus('Prepared submission outcome: ' +
        PrintCenterOutcomeCode(PrintOutcomeToCenterOutcome(OpResult.Outcome)));
      UpdateSummary;
      UpdateStatus;
      UpdateControls;
    end);
end;

end.

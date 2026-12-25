unit RL.ImportForm;

interface

uses
  System.Classes, System.SysUtils,
  Vcl.ComCtrls, Vcl.Controls, Vcl.ExtCtrls, Vcl.Forms, Vcl.StdCtrls,
  RL.ImportTable, RL.DispatchImport;

type
  // Turns a workbook or CSV file into dispatch drafts. The file is only read.
  // Problems are shown and solved by the operator; nothing is corrected silently.
  TImportForm = class(TForm)
  private
    FFactory: TFunc<TDispatchImportService>;
    FService: TDispatchImportService;
    FWorker: TThread;
    FComplete: TProc;
    FTimer: TTimer;
    FCanCancel, FLoading, FDecided, FHasPending: Boolean;
    FPending: TImportRequest;
    FBytes: TBytes;
    FFile: IImportFile; // Nil for CSV.
    FHash, FFileName: string;
    FEarlier: TArray<TEarlierImport>;
    FTable: TImportTable;
    FOptions: TImportOptions;
    FHasTable: Boolean;
    FReadAs: record
      Sheet, Separator: Integer;
      DayFirst, SavedResults: Boolean;
    end;
    FPlan: TImportPlan;
    FReport: string;
    FFileLabel, FStatus: TLabel;
    FSheet, FSeparator: TComboBox;
    FDayFirst, FSavedResults: TCheckBox;
    FGroups, FRows: TListView;
    FIssues: TMemo;
    FChoose, FColumns, FRecheck, FProduct, FCustomer, FAddress, FRenumber, FPacking, FPartial: TButton;
    FSkip, FSplit, FJoin, FSeparate, FImport, FSaveReport, FClose: TButton;
    function Px(Value: Integer): Integer;
    function AddLabel(ParentControl: TWinControl; const Text: string; X, Y: Integer): TLabel;
    function AddButton(ParentControl: TWinControl; const Text: string; X, Y, W: Integer; Handler: TNotifyEvent): TButton;
    function AddList(const Titles: array of string; const Widths: array of Integer): TListView;
    procedure RunRequest(const Text: string; CanCancel: Boolean; const Work, Success: TProc;
      const Failure: TProc<Exception> = nil);
    procedure CheckWorker(Sender: TObject);
    function Service: TDispatchImportService;
    procedure UpdateControls;
    procedure ShowError(E: Exception);
    procedure Attempt(const Work: TProc);
    function ConfirmDiscard: Boolean;
    procedure OpenFile(const FileName: string);
    procedure ReadTable(SheetIndex: Integer);
    procedure BuildPlan;
    procedure ClearPlan;
    procedure MatchNames(Refresh: Boolean);
    function AskColumns: Boolean;
    function AllMapped: Boolean;
    procedure RememberSource;
    function CurrentGroup: TImportGroup;
    function SelectedRows: TArray<Integer>;
    function GroupCells(Group: TImportGroup): TArray<string>;
    procedure ShowGroups;
    procedure ShowGroup;
    procedure Commit(const Request: TImportRequest);
    function EarlierText: string;
    procedure ChooseName(Kind: TImportMasterKind);
    procedure FirstShow(Sender: TObject);
    procedure CheckClose(Sender: TObject; var CanClose: Boolean);
    procedure ChooseClick(Sender: TObject);
    procedure SourceChange(Sender: TObject);
    procedure ColumnsClick(Sender: TObject);
    procedure RecheckClick(Sender: TObject);
    procedure GroupSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure GroupChecked(Sender: TObject; Item: TListItem);
    procedure RowSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
    procedure ProductClick(Sender: TObject);
    procedure CustomerClick(Sender: TObject);
    procedure AddressClick(Sender: TObject);
    procedure RenumberClick(Sender: TObject);
    procedure PackingClick(Sender: TObject);
    procedure PartialClick(Sender: TObject);
    procedure SkipClick(Sender: TObject);
    procedure SplitClick(Sender: TObject);
    procedure JoinClick(Sender: TObject);
    procedure SeparateClick(Sender: TObject);
    procedure ImportClick(Sender: TObject);
    procedure SaveReportClick(Sender: TObject);
  public
    constructor CreateForService(const Factory: TFunc<TDispatchImportService>);
    destructor Destroy; override;
  end;

implementation

uses
  Winapi.Windows, System.DateUtils, System.IOUtils, System.Math, System.StrUtils, System.Types, System.UITypes,
  Vcl.Dialogs,
  RL.ChooseRow, RL.DispatchDrafts, RL.FixedSlipModel, RL.ImportXlsx, RL.ImportXml, RL.Masters, RL.PackingPlanner;

const
  Separators: array[0..2] of Char = (',', ';', #9);

function TImportForm.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

function TImportForm.AddLabel(ParentControl: TWinControl; const Text: string; X, Y: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(Px(X), Px(Y), Px(100), Px(18));
  Result.Caption := Text;
end;

function TImportForm.AddButton(ParentControl: TWinControl; const Text: string; X, Y, W: Integer;
  Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := ParentControl;
  Result.Caption := Text;
  Result.SetBounds(Px(X), Px(Y), Px(W), Px(28));
  Result.OnClick := Handler;
end;

function TImportForm.AddList(const Titles: array of string; const Widths: array of Integer): TListView;
var
  Index: Integer;
begin
  Result := TListView.Create(Self);
  Result.Parent := Self;
  Result.ViewStyle := vsReport;
  Result.ReadOnly := True;
  Result.RowSelect := True;
  Result.HideSelection := False;
  for Index := 0 to High(Titles) do
    with Result.Columns.Add do
    begin
      Caption := Titles[Index];
      Width := Px(Widths[Index]);
    end;
end;

constructor TImportForm.CreateForService(const Factory: TFunc<TDispatchImportService>);
var
  Top, Middle, Bottom: TPanel;
  WorkArea: TRect;

  function AddPanel(Align: TAlign; PanelHeight: Integer): TPanel;
  begin
    Result := TPanel.Create(Self);
    Result.Parent := Self;
    Result.BevelOuter := bvNone;
    Result.Height := Px(PanelHeight);
    Result.Top := ClientHeight;
    Result.Align := Align;
  end;

  function AddCombo(const Text: string; X, W: Integer): TComboBox;
  begin
    AddLabel(Top, Text, X, 48);
    Result := TComboBox.Create(Self);
    Result.Parent := Top;
    Result.Style := csDropDownList;
    Result.SetBounds(Px(X + 62), Px(44), Px(W), Px(25));
    Result.OnChange := SourceChange;
  end;

  function AddCheck(const Text: string; X, W: Integer): TCheckBox;
  begin
    Result := TCheckBox.Create(Self);
    Result.Parent := Top;
    Result.Caption := Text;
    Result.SetBounds(Px(X), Px(47), Px(W), Px(20));
    Result.OnClick := SourceChange;
  end;

begin
  inherited CreateNew(nil);
  FFactory := Factory;
  Caption := 'Radhe Labels - Import dispatches';
  Position := poScreenCenter;
  Scaled := True;
  WorkArea := Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect;
  Width := Min(Px(1120), WorkArea.Width);
  Height := Min(Px(720), WorkArea.Height);
  Constraints.MinWidth := Min(Px(900), WorkArea.Width);
  Constraints.MinHeight := Min(Px(560), WorkArea.Height);

  Top := AddPanel(alTop, 98);
  FChoose := AddButton(Top, 'Choose &file...', 12, 8, 110, ChooseClick);
  FFileLabel := AddLabel(Top, 'Excel workbook (.xlsx) or CSV file. The file itself is never changed.', 132, 14);
  FFileLabel.ShowAccelChar := False;
  FSheet := AddCombo('Sheet', 12, 180);
  FSeparator := AddCombo('Separator', 264, 110);
  FSeparator.Items.Add('Comma');
  FSeparator.Items.Add('Semicolon');
  FSeparator.Items.Add('Tab');
  FLoading := True;
  FSeparator.ItemIndex := 0;
  FDayFirst := AddCheck('Text dates are day/month/year', 450, 206);
  FSavedResults := AddCheck('Use saved formula results', 664, 176);
  FLoading := False;
  FColumns := AddButton(Top, '&Columns...', 848, 42, 90, ColumnsClick);
  FRecheck := AddButton(Top, 'Check &Masters again', 946, 42, 146, RecheckClick);
  AddLabel(Top, 'Items found. Only ticked items are imported.', 12, 78);

  FGroups := AddList(['Item', 'State', 'Product', 'Customer', 'PO', 'Dispatch date', 'Boxes', 'Quantity', 'Rows'],
    [64, 86, 260, 230, 110, 92, 56, 80, 90]);
  FGroups.Checkboxes := True;
  FGroups.Top := ClientHeight;
  FGroups.Align := alTop;
  FGroups.Height := Px(176);
  FGroups.OnSelectItem := GroupSelect;
  FGroups.OnItemChecked := GroupChecked;

  FIssues := TMemo.Create(Self);
  FIssues.Parent := Self;
  FIssues.ReadOnly := True;
  FIssues.ScrollBars := ssVertical;
  FIssues.Height := Px(96);
  FIssues.Top := ClientHeight;
  FIssues.Align := alTop;

  Middle := AddPanel(alTop, 74);
  FProduct := AddButton(Middle, 'Choose &product...', 12, 6, 130, ProductClick);
  FCustomer := AddButton(Middle, 'Choose c&ustomer...', 150, 6, 130, CustomerClick);
  FAddress := AddButton(Middle, 'Choose &address...', 288, 6, 130, AddressClick);
  FRenumber := AddButton(Middle, 'Re&number boxes...', 426, 6, 130, RenumberClick);
  FPartial := AddButton(Middle, 'Partial &rolls...', 564, 6, 110, PartialClick);
  FJoin := AddButton(Middle, '&Join items', 682, 6, 96, JoinClick);
  FSeparate := AddButton(Middle, '&Keep separate', 786, 6, 110, SeparateClick);
  AddLabel(Middle, 'Selected rows:', 12, 46);
  FPacking := AddButton(Middle, '&Enter packing...', 112, 40, 120, PackingClick);
  FSkip := AddButton(Middle, 'S&kip rows', 240, 40, 100, SkipClick);
  FSplit := AddButton(Middle, 'Split &off as a new item', 348, 40, 156, SplitClick);

  Bottom := AddPanel(alBottom, 84);
  FImport := AddButton(Bottom, '&Import as drafts...', 12, 8, 150, ImportClick);
  FSaveReport := AddButton(Bottom, '&Save report...', 170, 8, 110, SaveReportClick);
  FClose := AddButton(Bottom, 'Close', 288, 8, 80, nil);
  FClose.Cancel := True;
  FClose.ModalResult := mrCancel;
  FStatus := AddLabel(Bottom, '', 12, 42);
  FStatus.AutoSize := False;
  FStatus.ShowAccelChar := False;
  FStatus.WordWrap := True;
  FStatus.SetBounds(Px(12), Px(42), Bottom.Width - Px(24), Px(38));
  FStatus.Anchors := [akLeft, akTop, akRight];

  FRows := AddList(['Row', 'Result', 'Box', 'Of', 'Quantity', 'Packing read as', 'Packing in file', 'PO date',
    'Delivery address', 'Original cells'], [54, 80, 76, 44, 76, 230, 180, 84, 220, 500]);
  FRows.MultiSelect := True;
  FRows.Align := alClient;
  FRows.OnSelectItem := RowSelect;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 80;
  FTimer.OnTimer := CheckWorker;
  OnShow := FirstShow;
  OnCloseQuery := CheckClose;
  UpdateControls;
end;

destructor TImportForm.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FWorker <> nil then
  begin
    if FService <> nil then FService.Cancelled := True;
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  FComplete := nil;
  FPlan.Free;
  FService.Free;
  inherited;
end;

// Only called from the worker, one request at a time.
function TImportForm.Service: TDispatchImportService;
begin
  if FService = nil then FService := FFactory();
  Result := FService;
end;

procedure TImportForm.RunRequest(const Text: string; CanCancel: Boolean; const Work, Success: TProc;
  const Failure: TProc<Exception>);
var
  Caught: TObject;
begin
  if FWorker <> nil then Exit;
  Caught := nil;
  FCanCancel := CanCancel;
  if FService <> nil then FService.Cancelled := False;
  FStatus.Caption := Text;
  FComplete :=
    procedure
    begin
      if Caught = nil then
      begin
        FStatus.Caption := '';
        if Assigned(Success) then Success();
        Exit;
      end;
      try
        if Assigned(Failure) then Failure(Caught as Exception) else ShowError(Caught as Exception);
      finally
        Caught.Free;
      end;
    end;
  FWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        Work();
      except
        Caught := AcquireExceptionObject;
      end;
    end);
  FWorker.FreeOnTerminate := False;
  UpdateControls;
  FTimer.Enabled := True;
  FWorker.Start;
end;

procedure TImportForm.CheckWorker(Sender: TObject);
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

procedure TImportForm.ShowError(E: Exception);
begin
  if E is EMastersConflict then
    FStatus.Caption := 'The database is busy with an earlier request. Wait a moment, then try again.'
  else if (E is EImportFile) or (E is EMastersError) or (E is EDispatchDraftError) then
    FStatus.Caption := E.Message
  else if E is EStreamError then
    FStatus.Caption := 'The file could not be read. Check that it still exists and that you may open it.'
  else
    FStatus.Caption := 'The operation could not be completed. Check the database connection and try again.';
end;

procedure TImportForm.Attempt(const Work: TProc);
begin
  FStatus.Caption := '';
  try
    Work();
    FDecided := True;
  except
    on E: Exception do ShowError(E);
  end;
  ShowGroups;
end;

procedure TImportForm.UpdateControls;
var
  Idle, Usable, HasRows, HasOther: Boolean;
  Group: TImportGroup;
  Index: Integer;
begin
  Idle := (FWorker = nil) and not FHasPending;
  Usable := Idle and (FPlan <> nil);
  Group := nil;
  HasOther := False;
  if FPlan <> nil then
  begin
    Group := CurrentGroup;
    if Group <> nil then HasOther := Length(FPlan.MergeTargets(Group)) > 0;
  end;
  Usable := Usable and (Group <> nil);
  HasRows := Usable and (FRows.SelCount > 0);
  FChoose.Enabled := Idle;
  FSheet.Enabled := Idle and (FFile <> nil);
  FSeparator.Enabled := Idle and FHasTable and (FFile = nil);
  FDayFirst.Enabled := Idle;
  FSavedResults.Enabled := Idle;
  FColumns.Enabled := Idle and FHasTable;
  FRecheck.Enabled := Idle and (FPlan <> nil);
  FGroups.Enabled := Idle;
  FProduct.Enabled := Usable and (Group.ProductKey <> '');
  FCustomer.Enabled := Usable and (Group.CustomerKey <> '');
  FAddress.Enabled := Usable and (Group.CustomerKey <> '') and (Group.AddressKey <> '');
  FRenumber.Enabled := Usable and not Group.Renumbered and (Group.ActiveRows > 0);
  FPartial.Enabled := Usable and Group.HasPartialQuestion;
  FJoin.Enabled := Usable and HasOther;
  FSeparate.Enabled := Usable and HasOther and not Group.KeepSeparate;
  FPacking.Enabled := HasRows;
  FSkip.Enabled := HasRows;
  FSplit.Enabled := HasRows and (FRows.SelCount < FRows.Items.Count);
  FSkip.Caption := 'S&kip rows';
  if HasRows then
  begin
    Index := FRows.Selected.Index;
    if FPlan.Records[Group.Rows[Index]].Skipped then FSkip.Caption := '&Use rows again';
  end;
  FImport.Enabled := FHasPending and (FWorker = nil) or Idle and (FPlan <> nil);
  if FHasPending then FImport.Caption := '&Finish import' else FImport.Caption := '&Import as drafts...';
  FSaveReport.Enabled := (FWorker = nil) and (FReport <> '');
  if (FWorker <> nil) and FCanCancel then FClose.Caption := 'Cancel' else FClose.Caption := 'Close';
end;

procedure TImportForm.FirstShow(Sender: TObject);
begin
  FChoose.SetFocus;
end;

function TImportForm.ConfirmDiscard: Boolean;
begin
  Result := not FDecided or (MessageDlg('Your choices for this file have not been imported. Discard them?',
    mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes);
end;

procedure TImportForm.ClearPlan;
begin
  FreeAndNil(FPlan);
  FDecided := False;
  FGroups.Clear;
  FRows.Clear;
  FIssues.Clear;
end;

procedure TImportForm.ChooseClick(Sender: TObject);
var
  Dialog: TOpenDialog;
begin
  if not ConfirmDiscard then Exit;
  Dialog := TOpenDialog.Create(nil);
  try
    Dialog.Title := 'Choose the file to import';
    Dialog.Filter := 'Excel workbook or CSV (*.xlsx;*.csv)|*.xlsx;*.csv';
    Dialog.Options := Dialog.Options + [ofFileMustExist, ofNoChangeDir];
    if Dialog.Execute(Handle) then OpenFile(Dialog.FileName);
  finally
    Dialog.Free;
  end;
end;

procedure TImportForm.OpenFile(const FileName: string);
var
  Path, Hash: string;
  Bytes: TBytes;
  Opened: IImportFile;
  Earlier: TArray<TEarlierImport>;
begin
  ClearPlan;
  FHasTable := False;
  FFile := nil;
  FBytes := nil;
  FReport := '';
  FFileName := '';
  FFileLabel.Caption := '';
  FLoading := True;
  FSheet.Clear;
  FLoading := False;
  Path := FileName;
  RunRequest('Reading the file...', True,
    procedure
    var
      Stream: TFileStream;
    begin
      // Excel may have the file open. It is only read, once, into memory.
      Stream := TFileStream.Create(Path, fmOpenRead or fmShareDenyNone);
      try
        if Stream.Size > MaxImportFileBytes then raise EImportFile.Create('The file is larger than 20 MB.');
        SetLength(Bytes, Stream.Size);
        if Length(Bytes) = 0 then raise EImportFile.Create('The file is empty.');
        Stream.ReadBuffer(Bytes[0], Length(Bytes));
      finally
        Stream.Free;
      end;
      Hash := SHA256Bytes(Bytes);
      if not SameText(TPath.GetExtension(Path), '.csv') then Opened := OpenXlsx(Bytes);
      Earlier := Service.Store.FindEarlier(Hash);
    end,
    procedure
    var
      Sheet: TImportSheet;
      First, Index: Integer;
    begin
      FBytes := Bytes;
      FHash := Hash;
      FFile := Opened;
      FEarlier := Earlier;
      FFileName := TPath.GetFileName(Path);
      FFileLabel.Caption := FFileName;
      First := 0;
      if FFile <> nil then
      begin
        FLoading := True;
        try
          Index := 0;
          First := -1;
          for Sheet in FFile.Sheets do
          begin
            if Sheet.Hidden then FSheet.Items.Add(Sheet.Name + ' (hidden)') else FSheet.Items.Add(Sheet.Name);
            if not Sheet.Hidden and (First < 0) then First := Index;
            Inc(Index);
          end;
          First := Max(First, 0);
          FSheet.ItemIndex := First;
        finally
          FLoading := False;
        end;
      end;
      ReadTable(First);
    end);
end;

procedure TImportForm.ReadTable(SheetIndex: Integer);
var
  Table: TImportTable;
  Separator: Char;
  Source: IImportFile;
  Bytes: TBytes;
begin
  ClearPlan;
  FHasTable := False;
  Separator := Separators[FSeparator.ItemIndex];
  RememberSource;
  Source := FFile;
  Bytes := FBytes;
  RunRequest('Reading the rows...', False,
    procedure
    begin
      if Source <> nil then Table := Source.ReadSheet(SheetIndex) else Table := ReadCsvTable(Bytes, Separator);
    end,
    procedure
    begin
      FTable := Table;
      FHasTable := Length(FTable.Rows) > 1;
      if not FHasTable then
      begin
        FStatus.Caption := 'There are no filled rows below the headings. Choose another sheet or file.';
        Exit;
      end;
      FOptions := SuggestImportOptions(FTable);
      if AllMapped then
        BuildPlan
      else if FFile <> nil then
        FStatus.Caption := 'Not every column was recognised. Choose Columns to say which is which.'
      else
        FStatus.Caption := 'Not every column was recognised. Check the separator, or choose Columns to say which is which.';
    end);
end;

procedure TImportForm.BuildPlan;
var
  Table: TImportTable;
  Options: TImportOptions;
  Plan: TImportPlan;
begin
  ClearPlan;
  RememberSource;
  Table := FTable;
  Options := FOptions;
  Options.DayFirst := FDayFirst.Checked;
  Options.UseSavedResults := FSavedResults.Checked;
  Plan := nil;
  RunRequest('Checking the rows...', False,
    procedure
    begin
      Plan := TImportPlan.Create(Table, Options, Service.Drafts.Limits);
    end,
    procedure
    begin
      FPlan := Plan;
      ShowGroups;
      MatchNames(False);
    end);
end;

procedure TImportForm.MatchNames(Refresh: Boolean);
var
  Names: TArray<TImportName>;
begin
  Names := FPlan.Names;
  RunRequest('Looking up customers, addresses and products...', True,
    procedure
    begin
      if Refresh then Names := Service.Refresh(Names);
      Names := Service.Match(Names);
    end,
    procedure
    var
      Name: TImportName;
    begin
      // Customers come first, so their addresses are not cleared again.
      for Name in Names do if Name.Kind = mkCustomer then FPlan.SetName(Name);
      for Name in Names do if Name.Kind <> mkCustomer then FPlan.SetName(Name);
      FPlan.Check;
      ShowGroups;
      if Length(FEarlier) > 0 then FStatus.Caption := EarlierText;
    end);
end;

function TImportForm.EarlierText: string;
var
  First: TEarlierImport;
begin
  First := FEarlier[0];
  Result := Format('This same file was already imported on %s by %s (dispatches: %d, rows: %d).',
    [FormatDateTime('yyyy-mm-dd hh:nn', TTimeZone.Local.ToLocalTime(First.ImportedUTC)), First.ImportedBy,
     First.DispatchCount, First.RowCount]);
end;

function TImportForm.AllMapped: Boolean;
var
  Column: Integer;
begin
  Result := True;
  for Column in FOptions.Mapping do Result := Result and (Column >= 0);
end;

procedure TImportForm.RememberSource;
begin
  FReadAs.Sheet := FSheet.ItemIndex;
  FReadAs.Separator := FSeparator.ItemIndex;
  FReadAs.DayFirst := FDayFirst.Checked;
  FReadAs.SavedResults := FSavedResults.Checked;
end;

procedure TImportForm.SourceChange(Sender: TObject);
begin
  if FLoading or (FWorker <> nil) or ((FFile = nil) and not FHasTable) then Exit;
  if not ConfirmDiscard then
  begin
    FLoading := True;
    try
      FSheet.ItemIndex := FReadAs.Sheet;
      FSeparator.ItemIndex := FReadAs.Separator;
      FDayFirst.Checked := FReadAs.DayFirst;
      FSavedResults.Checked := FReadAs.SavedResults;
    finally
      FLoading := False;
    end;
    Exit;
  end;
  if (Sender = FSheet) or (Sender = FSeparator) then
    ReadTable(FSheet.ItemIndex)
  else if FHasTable and AllMapped then
    BuildPlan;
end;

function TImportForm.AskColumns: Boolean;
var
  Dialog: TForm;
  Combos: array[TImportField] of TComboBox;
  Field: TImportField;
  Line: Integer;
  Title: TLabel;
  Row: TImportRow;
  Column, Count: Integer;
  Caption: string;

  function DialogButton(const Text: string; X: Integer; Modal: TModalResult): TButton;
  begin
    Result := TButton.Create(Dialog);
    Result.Parent := Dialog;
    Result.Caption := Text;
    Result.SetBounds(Px(X), Px(346), Px(90), Px(28));
    Result.ModalResult := Modal;
  end;

begin
  Dialog := TForm.CreateNew(nil);
  try
    Dialog.Caption := 'Which column holds what?';
    Dialog.BorderStyle := bsDialog;
    Dialog.Position := poMainFormCenter;
    Dialog.ClientWidth := Px(430);
    Dialog.ClientHeight := Px(384);
    Row := FTable.Rows[FOptions.HeaderIndex];
    Count := 0;
    for Line := FOptions.HeaderIndex to Min(High(FTable.Rows), FOptions.HeaderIndex + 50) do
      Count := Max(Count, Length(FTable.Rows[Line].Cells));
    for Field := Low(TImportField) to High(TImportField) do
    begin
      Line := Ord(Field);
      Title := TLabel.Create(Dialog);
      Title.Parent := Dialog;
      Title.Caption := ImportFieldNames[Field];
      Title.SetBounds(Px(12), Px(16 + Line * 32), Px(120), Px(18));
      Combos[Field] := TComboBox.Create(Dialog);
      Combos[Field].Parent := Dialog;
      Combos[Field].Style := csDropDownList;
      Combos[Field].SetBounds(Px(140), Px(12 + Line * 32), Px(278), Px(25));
      Title.FocusControl := Combos[Field];
      for Column := 0 to Count - 1 do
      begin
        Caption := NormalizeImportText(Row.Cell(Column).Text);
        if Caption = '' then Caption := '(no heading)';
        Combos[Field].Items.Add(ImportColumnName(Column) + ': ' + Copy(Caption, 1, 60));
      end;
      Combos[Field].ItemIndex := FOptions.Mapping[Field];
    end;
    DialogButton('OK', 230, mrOk).Default := True;
    DialogButton('Cancel', 328, mrCancel).Cancel := True;
    Result := Dialog.ShowModal = mrOk;
    if Result then
      for Field := Low(TImportField) to High(TImportField) do FOptions.Mapping[Field] := Combos[Field].ItemIndex;
  finally
    Dialog.Free;
  end;
end;

procedure TImportForm.ColumnsClick(Sender: TObject);
begin
  if ConfirmDiscard and AskColumns then BuildPlan;
end;

procedure TImportForm.RecheckClick(Sender: TObject);
begin
  MatchNames(True);
end;

function TImportForm.CurrentGroup: TImportGroup;
begin
  Result := nil;
  if (FPlan <> nil) and (FGroups.Selected <> nil) and (FGroups.Selected.Index < FPlan.Groups.Count) then
    Result := FPlan.Groups[FGroups.Selected.Index];
end;

function TImportForm.SelectedRows: TArray<Integer>;
var
  Group: TImportGroup;
  Item: TListItem;
begin
  Result := nil;
  Group := CurrentGroup;
  if Group = nil then Exit;
  Item := FRows.Selected;
  while Item <> nil do
  begin
    Result := Result + [Group.Rows[Item.Index]];
    Item := FRows.GetNextItem(Item, sdAll, [isSelected]);
  end;
end;

function DateOrDash(Value: TDateTime): string;
begin
  if Value > 0 then Result := FormatDateTime('yyyy"-"mm"-"dd', Value) else Result := '-';
end;

function TImportForm.GroupCells(Group: TImportGroup): TArray<string>;
var
  First: TImportRecord;
  Row, Boxes: Integer;
  Quantity: Int64;
  State, Rows: string;
begin
  First := FPlan.Records[Group.Rows[0]];
  Boxes := 0;
  Quantity := 0;
  for Row in Group.Rows do
    if not FPlan.Records[Row].Skipped then
    begin
      Inc(Boxes);
      Inc(Quantity, FPlan.Records[Row].Quantity);
    end;
  if Boxes = 0 then State := 'Skipped'
  else if Group.Ready then State := 'Ready'
  else State := 'Problem';
  Rows := IntToStr(First.SourceRow);
  if Length(Group.Rows) > 1 then
    Rows := Rows + ' to ' + IntToStr(FPlan.Records[Group.Rows[High(Group.Rows)]].SourceRow);
  Result := [State, First.LabelName, First.CustomerName, First.PONumber, DateOrDash(First.DispatchDate),
    IntToStr(Boxes), IntToStr(Quantity), Rows];
end;

procedure TImportForm.ShowGroups;
var
  Index, Selected, Column: Integer;
  Item: TListItem;
  Cells: TArray<string>;
begin
  Selected := 0;
  if FGroups.Selected <> nil then Selected := FGroups.Selected.Index;
  FLoading := True;
  FGroups.Items.BeginUpdate;
  try
    while FGroups.Items.Count > FPlan.Groups.Count do FGroups.Items.Delete(FGroups.Items.Count - 1);
    for Index := 0 to FPlan.Groups.Count - 1 do
    begin
      Cells := GroupCells(FPlan.Groups[Index]);
      if Index < FGroups.Items.Count then Item := FGroups.Items[Index] else Item := FGroups.Items.Add;
      Item.Caption := IntToStr(Index + 1);
      while Item.SubItems.Count < Length(Cells) do Item.SubItems.Add('');
      for Column := 0 to High(Cells) do Item.SubItems[Column] := Cells[Column];
      Item.Checked := FPlan.Groups[Index].Selected;
    end;
    if FGroups.Items.Count > 0 then
    begin
      Item := FGroups.Items[Min(Selected, FGroups.Items.Count - 1)];
      Item.Selected := True;
      Item.Focused := True;
    end;
  finally
    FGroups.Items.EndUpdate;
    FLoading := False;
  end;
  ShowGroup;
end;

procedure TImportForm.ShowGroup;
var
  Group: TImportGroup;
  Text: string;
  Row, Selected: Integer;
  Item: TListItem;
  Value: TImportRecord;
  Box: TPackingBox;
  Name: TImportName;
  Kept: TArray<Integer>;

  function OneLine(const Source: string): string;
  begin
    Result := StringReplace(Source, sLineBreak, ', ', [rfReplaceAll]);
  end;

begin
  Kept := nil;
  Item := FRows.Selected;
  while Item <> nil do
  begin
    Kept := Kept + [Integer(Item.Data)];
    Item := FRows.GetNextItem(Item, sdAll, [isSelected]);
  end;
  Group := CurrentGroup;
  FLoading := True;
  FRows.Items.BeginUpdate;
  FIssues.Lines.BeginUpdate;
  try
    FRows.Clear;
    FIssues.Clear;
    if Group = nil then Exit;
    if Group.ActiveRows = 0 then FIssues.Lines.Add('Every row of this item is skipped.');
    for Text in Group.Errors do FIssues.Lines.Add('Problem: ' + Text);
    for Text in Group.Notices do FIssues.Lines.Add('Note: ' + Text);
    for Name in FPlan.Names do
      if (Name.ID > 0) and ((Name.Kind = mkCustomer) and (Name.Key = Group.CustomerKey) or
         (Name.Kind = mkAddress) and (Name.Key = Group.AddressKey) and (Name.CustomerKey = Group.CustomerKey) or
         (Name.Kind = mkProduct) and (Name.Key = Group.ProductKey)) then
      begin
        case Name.Kind of
          mkCustomer: Text := 'Customer: ';
          mkAddress: Text := 'Delivery address: ';
        else
          Text := 'Product: ';
        end;
        Text := Text + Name.Display;
        if Name.Chosen then Text := Text + ' (chosen by you)';
        FIssues.Lines.Add(Text);
      end;
    for Row in Group.Rows do
    begin
      Value := FPlan.Records[Row];
      Item := FRows.Items.Add;
      Item.Data := Pointer(Row);
      Item.Caption := IntToStr(Value.SourceRow);
      if Value.Skipped then Text := 'Skipped'
      else if Length(Value.Errors) > 0 then Text := 'Problem'
      else Text := '';
      Item.SubItems.Add(Text);
      if Value.Skipped or (FPlan.BoxNumber(Group, Row) = Value.BoxNo) then
        Text := IntToStr(Value.BoxNo)
      else
        Text := Format('%d (was %d)', [FPlan.BoxNumber(Group, Row), Value.BoxNo]);
      Item.SubItems.Add(Text);
      if Group.Renumbered and not Value.Skipped then Text := IntToStr(Group.ActiveRows) else Text := IntToStr(Value.BoxTotal);
      Item.SubItems.Add(Text);
      Item.SubItems.Add(IntToStr(Value.Quantity));
      Text := '';
      if Value.Components <> nil then
      begin
        Box.Components := Value.Components;
        Text := FormatPackingText(Box);
      end;
      Item.SubItems.Add(Text);
      Item.SubItems.Add(OneLine(Value.PackingText));
      Item.SubItems.Add(DateOrDash(Value.PODate));
      Item.SubItems.Add(OneLine(Value.AddressText));
      Item.SubItems.Add(Value.RawJSON);
      for Selected in Kept do
        if Selected = Row then Item.Selected := True;
    end;
  finally
    FIssues.SelStart := 0;
    FIssues.Lines.EndUpdate;
    FRows.Items.EndUpdate;
    FLoading := False;
    UpdateControls;
  end;
end;

procedure TImportForm.GroupSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not FLoading and Selected then
  begin
    FRows.Clear;
    ShowGroup;
  end;
end;

procedure TImportForm.GroupChecked(Sender: TObject; Item: TListItem);
begin
  if FLoading or (FPlan = nil) or (Item.Index >= FPlan.Groups.Count) then Exit;
  FPlan.Groups[Item.Index].Selected := Item.Checked;
end;

procedure TImportForm.RowSelect(Sender: TObject; Item: TListItem; Selected: Boolean);
begin
  if not FLoading then UpdateControls;
end;

procedure TImportForm.ProductClick(Sender: TObject);
begin
  ChooseName(mkProduct);
end;

procedure TImportForm.CustomerClick(Sender: TObject);
begin
  ChooseName(mkCustomer);
end;

procedure TImportForm.AddressClick(Sender: TObject);
begin
  ChooseName(mkAddress);
end;

procedure TImportForm.ChooseName(Kind: TImportMasterKind);
const
  Titles: array[TImportMasterKind] of string = ('customer', 'delivery address', 'product');
var
  Group: TImportGroup;
  Item, Target: TImportName;
  Choices: TArray<TImportName>;
  Criteria: TMasterSearch;
  CustomerID: Int64;
begin
  Group := CurrentGroup;
  CustomerID := 0;
  Target := Default(TImportName);
  for Item in FPlan.Names do
  begin
    if (Item.Kind = mkCustomer) and (Item.Key = Group.CustomerKey) then CustomerID := Item.ID;
    if (Item.Kind = Kind) and ((Kind = mkProduct) and (Item.Key = Group.ProductKey) or
       (Kind = mkCustomer) and (Item.Key = Group.CustomerKey) or
       (Kind = mkAddress) and (Item.Key = Group.AddressKey) and (Item.CustomerKey = Group.CustomerKey)) then
      Target := Item;
  end;
  if (Kind = mkAddress) and (CustomerID = 0) then
  begin
    FStatus.Caption := 'Choose the customer first.';
    Exit;
  end;
  Criteria := Default(TMasterSearch);
  if not InputQuery('Find ' + Titles[Kind], 'The file says "' + Copy(NormalizeImportText(Target.Text), 1, 120) + '".' +
    sLineBreak + 'Search Masters (up to 100 matches)', Criteria.Term) then Exit;
  RunRequest('Searching...', False,
    procedure
    var
      Customer: TCustomerMaster;
      Address: TDeliveryAddressMaster;
      Product: TProductMaster;

      procedure Add(const State: TMasterState; const Display: string);
      var
        Choice: TImportName;
      begin
        Choice := Target;
        Choice.ID := State.Key.ID;
        Choice.Revision := State.Key.Revision;
        Choice.Display := Display;
        Choice.Chosen := True;
        Choice.Note := '';
        Choices := Choices + [Choice];
      end;

    begin
      case Kind of
        mkCustomer:
          for Customer in Service.Drafts.FindCustomers(Criteria) do
            Add(Customer.State, Customer.Code + ' - ' + Customer.Name);
        mkAddress:
          for Address in Service.Drafts.FindAddresses(CustomerID, Criteria) do
            Add(Address.State, NormalizeImportText(Address.AddressText));
        mkProduct:
          for Product in Service.Drafts.FindProducts(Criteria) do
            Add(Product.State, Product.Code + ' - ' + Product.LabelName);
      end;
    end,
    procedure
    var
      Texts: TArray<string>;
      Index: Integer;
      Choice: TImportName;
    begin
      for Choice in Choices do Texts := Texts + [Choice.Display];
      Index := ChooseRow('Choose ' + Titles[Kind] + ' for "' + Copy(NormalizeImportText(Target.Text), 1, 80) + '"', Texts);
      if Index < 0 then Exit;
      Attempt(
        procedure
        begin
          FPlan.SetName(Choices[Index]);
          FPlan.Check;
        end);
      if Kind = mkCustomer then MatchNames(False);
    end);
end;

procedure TImportForm.RenumberClick(Sender: TObject);
var
  Group: TImportGroup;
begin
  Group := CurrentGroup;
  if MessageDlg(Format('Number the boxes of this item 1 to %d in the order of the file?', [Group.ActiveRows]) +
    sLineBreak + sLineBreak + 'Do this only if every row really is a separate box. The box numbers in the file ' +
    'are then not used. The file is not changed.', mtWarning, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  Attempt(procedure begin FPlan.Renumber(Group); end);
end;

procedure TImportForm.PartialClick(Sender: TObject);
var
  Group: TImportGroup;
  Answer: Integer;
begin
  Group := CurrentGroup;
  Answer := ChooseRow('A single roll holds fewer labels than the others',
    ['It is a partial roll (marked PARTIAL on the slip)', 'It is a full roll of another size']);
  if Answer < 0 then Exit;
  Attempt(
    procedure
    begin
      if Answer = 0 then FPlan.DecidePartial(Group, pdPartialRolls) else FPlan.DecidePartial(Group, pdFullRolls);
    end);
end;

procedure TImportForm.JoinClick(Sender: TObject);
var
  Group: TImportGroup;
begin
  Group := CurrentGroup;
  Attempt(
    procedure
    begin
      FPlan.Merge(Group);
      FGroups.Selected := FGroups.Items[FPlan.Groups.IndexOf(Group)];
    end);
end;

procedure TImportForm.SeparateClick(Sender: TObject);
var
  Group: TImportGroup;
begin
  Group := CurrentGroup;
  Attempt(procedure begin FPlan.KeepSeparate(Group); end);
end;

procedure TImportForm.PackingClick(Sender: TObject);
var
  Rows: TArray<Integer>;
  Text: string;
begin
  Rows := SelectedRows;
  Text := '';
  if not InputQuery('Enter packing', Format('Packing of each of the %d selected boxes, as rolls x labels' + sLineBreak +
    'Example: 9 x 1500 + 1 x 1000 + 1 x 500', [Length(Rows)]), Text) then Exit;
  Attempt(procedure begin FPlan.SetPacking(Rows, Text); end);
end;

procedure TImportForm.SkipClick(Sender: TObject);
var
  Rows: TArray<Integer>;
begin
  Rows := SelectedRows;
  Attempt(procedure begin FPlan.SetSkipped(Rows, not FPlan.Records[Rows[0]].Skipped); end);
end;

procedure TImportForm.SplitClick(Sender: TObject);
var
  Rows: TArray<Integer>;
begin
  Rows := SelectedRows;
  Attempt(procedure begin FPlan.Split(Rows); end);
end;

procedure TImportForm.ImportClick(Sender: TObject);
var
  Request: TImportRequest;
  Question, SheetName: string;
  Repeated: Boolean;
begin
  if FHasPending then
  begin
    Commit(FPending);
    Exit;
  end;
  Repeated := Length(FEarlier) > 0;
  SheetName := '';
  if FFile <> nil then SheetName := Copy(FFile.Sheets[FSheet.ItemIndex].Name, 1, 100);
  try
    Request := FPlan.BuildRequest(FHash, Copy(FFileName, 1, 255), SheetName, Repeated);
  except
    on E: Exception do
    begin
      ShowError(E);
      Exit;
    end;
  end;
  Question := Format('Create %d dispatch draft(s) from %d row(s) of %s?',
    [Length(Request.Drafts), Request.Count(rsImported), FFileName]);
  if Request.Count(rsSkipped) + Request.Count(rsNotSelected) > 0 then
    Question := Question + sLineBreak + sLineBreak + Format('NOT imported: %d row(s). Items without a tick: ' +
      '%d. Skipped: %d. The report lists them.', [Request.Count(rsSkipped) + Request.Count(rsNotSelected),
      Request.Count(rsNotSelected), Request.Count(rsSkipped)]);
  if Repeated then
    Question := Question + sLineBreak + sLineBreak + EarlierText +
      ' Importing it again creates a second set of drafts.';
  Question := Question + sLineBreak + sLineBreak + 'Nothing is issued or printed.';
  if MessageDlg(Question, TMsgDlgType(IfThen(Repeated or (Request.Count(rsImported) < Length(Request.Rows)),
    Ord(mtWarning), Ord(mtConfirmation))), [mbYes, mbNo], 0, mbNo) <> mrYes then
  begin
    FStatus.Caption := 'Nothing was imported.';
    Exit;
  end;
  Commit(Request);
end;

procedure TImportForm.Commit(const Request: TImportRequest);
const
  Unconfirmed = 'It is not confirmed whether the import was saved. Choose Finish import to check; ' +
    'it cannot be saved twice.';
var
  Values: TImportRequest;
  Numbers: TArray<string>;
  Saved: string;
begin
  Values := Request;
  RunRequest('Saving the drafts...', False,
    procedure
    begin
      Numbers := Service.Store.Commit(Values);
    end,
    procedure
    begin
      if Length(Numbers) <= 5 then
        Saved := string.Join(', ', Numbers)
      else
        Saved := Format('%d drafts, first %s, last %s', [Length(Numbers), Numbers[0], Numbers[High(Numbers)]]);
      FHasPending := False;
      FPending := Default(TImportRequest);
      FReport := ImportReport(Values, Numbers);
      ClearPlan;
      FHasTable := False;
      FFile := nil;
      FBytes := nil;
      FLoading := True;
      FSheet.Clear;
      FLoading := False;
      FStatus.Caption := Format('Imported %d row(s) as %s. Not imported: %d. Save the report, then open the ' +
        'drafts from the Dispatch list to check and issue them.',
        [Values.Count(rsImported), Saved, Length(Values.Rows) - Values.Count(rsImported)]);
    end,
    procedure(E: Exception)
    begin
      if E is EMastersCommitUnknown then
      begin
        FHasPending := True;
        FPending := Values;
        FStatus.Caption := Unconfirmed;
      end
      else if FHasPending and (E is EMastersConflict) then
        FStatus.Caption := 'The first attempt is still being processed. Wait a moment, then choose Finish import ' +
          'again; it cannot be saved twice.'
      else if FHasPending and not (E is EMastersInvalidInput) and not (E is EMastersDuplicate) then
      begin
        ShowError(E);
        FStatus.Caption := Unconfirmed + ' ' + FStatus.Caption;
      end
      else
      begin
        FHasPending := False;
        FPending := Default(TImportRequest);
        if E is EMastersDuplicate then
          FStatus.Caption := 'Nothing was imported. Someone else has just imported this same file. Choose the file ' +
            'again to see it.'
        else if E is EMastersConflict then
          FStatus.Caption := 'Nothing was imported. A customer, address or product was changed or is in use. ' +
            'Choose Check Masters again, then import.'
        else
        begin
          ShowError(E);
          FStatus.Caption := 'Nothing was imported. ' + FStatus.Caption;
        end;
      end;
    end);
end;

procedure TImportForm.SaveReportClick(Sender: TObject);
var
  Dialog: TSaveDialog;
begin
  Dialog := TSaveDialog.Create(nil);
  try
    Dialog.Title := 'Save the import report';
    Dialog.Filter := 'CSV file (*.csv)|*.csv';
    Dialog.DefaultExt := 'csv';
    Dialog.FileName := 'Import report ' + FormatDateTime('yyyy-mm-dd hhnn', Now) + '.csv';
    Dialog.Options := Dialog.Options + [ofOverwritePrompt, ofPathMustExist, ofNoChangeDir];
    if not Dialog.Execute(Handle) then Exit;
    try
      TFile.WriteAllText(Dialog.FileName, FReport, TEncoding.UTF8);
      FStatus.Caption := 'Report saved as ' + Dialog.FileName;
    except
      on E: Exception do
        FStatus.Caption := 'The report could not be saved there. Close the file if it is open, or choose another folder.';
    end;
  finally
    Dialog.Free;
  end;
end;

procedure TImportForm.CheckClose(Sender: TObject; var CanClose: Boolean);
begin
  if FWorker <> nil then
  begin
    CanClose := False;
    if FCanCancel and (FService <> nil) then
    begin
      FService.Cancelled := True;
      FStatus.Caption := 'Stopping...';
    end
    else
      FStatus.Caption := 'Please wait until this step has finished.';
  end
  else if FHasPending then
    CanClose := MessageDlg('It is not confirmed whether this import was saved. If you close now, look in the ' +
      'Dispatch list before importing the file again. Close?', mtWarning, [mbYes, mbNo], 0, mbNo) = mrYes
  else
    CanClose := ConfirmDiscard;
end;

end.

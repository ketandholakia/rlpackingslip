unit RL.LabelSetupForm;

interface

uses
  System.Classes, System.SysUtils,
  Vcl.Controls, Vcl.Forms, Vcl.StdCtrls,
  RL.LabelSetup;

type
  // Administrator screen: publish a new label setup or stop offering one.
  // A published setup is never edited here or in the database.
  TLabelSetupForm = class(TForm)
  private
    FService: TLabelSetupService;
    FRows: TArray<TPublishedLabelSetup>;
    FLogo: TBytes;
    FDirty, FLoading, FHasPending: Boolean;
    FPending: TLabelSetupReview;
    FList: TListBox;
    FArea: TScrollBox;
    FName, FCompany, FLocation, FFontSize, FStroke: TEdit;
    FWidth, FHeight, FGap, FMeasuredBy, FMeasuredOn, FMeasureNote: TEdit;
    FHost, FQueue, FModel, FDpiX, FDpiY, FOffsetX, FOffsetY: TEdit;
    FFont, FMedia, FThermal, FDirection: TComboBox;
    FLogoText, FStatus: TLabel;
    FChooseLogo, FPublish, FCopy, FStop, FRefresh: TButton;
    function Px(Value: Integer): Integer;
    function AddLabel(ParentControl: TWinControl; const Text: string; X, Y: Integer): TLabel;
    function AddEdit(const Text: string; X, Y, W: Integer): TEdit;
    function AddCombo(const Text: string; X, Y: Integer; const Items: array of string): TComboBox;
    function AddButton(const Text: string; X, W: Integer; Handler: TNotifyEvent): TButton;
    function Number(Edit: TEdit; const FieldName: string; Decimals: Integer): Integer;
    function ReadForm: TLabelSetup;
    procedure ShowSetup(const Setup: TLabelSetup);
    procedure ShowLogo(const Text: string);
    procedure ShowError(E: Exception; const Prefix: string = '');
    procedure UpdateControls;
    procedure LoadList(const DoneText: string);
    procedure Commit(const Review: TLabelSetupReview);
    procedure Changed(Sender: TObject);
    procedure ListClick(Sender: TObject);
    procedure ChooseLogoClick(Sender: TObject);
    procedure PublishClick(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure StopClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure FirstShow(Sender: TObject);
    procedure CheckClose(Sender: TObject; var CanClose: Boolean);
  public
    // Takes ownership of the service.
    constructor CreateForService(Service: TLabelSetupService);
    destructor Destroy; override;
  end;

implementation

uses
  Winapi.Windows, System.DateUtils, System.IOUtils, System.Math, System.Types, System.UITypes,
  Vcl.Dialogs, Vcl.ExtCtrls,
  RL.FixedSlipModel, RL.Masters, RL.SlipPreviewData, RL.SlipPreviewForm;

const
  MediaCodes: array[0..2] of string = ('GAP', 'BLACK_MARK', 'CONTINUOUS');
  ThermalCodes: array[0..1] of string = ('TRANSFER', 'DIRECT');
  FieldWidth = 272;
  HalfWidth = 130;

function CodeAt(const Codes: array of string; Index: Integer): string;
begin
  Result := '';
  if (Index >= 0) and (Index <= High(Codes)) then Result := Codes[Index];
end;

function IndexOfCode(const Codes: array of string; const Code: string): Integer;
begin
  Result := High(Codes);
  while (Result >= 0) and (Codes[Result] <> Code) do Dec(Result);
end;

function TLabelSetupForm.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

function TLabelSetupForm.AddLabel(ParentControl: TWinControl; const Text: string; X, Y: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(Px(X), Px(Y), Px(100), Px(18));
  Result.Caption := Text;
end;

function TLabelSetupForm.AddEdit(const Text: string; X, Y, W: Integer): TEdit;
var
  Title: TLabel;
begin
  Title := AddLabel(FArea, Text, X, Y);
  Result := TEdit.Create(Self);
  Result.Parent := FArea;
  Result.SetBounds(Px(X), Px(Y + 19), Px(W), Px(25));
  Result.OnChange := Changed;
  Title.FocusControl := Result;
end;

function TLabelSetupForm.AddCombo(const Text: string; X, Y: Integer; const Items: array of string): TComboBox;
var
  Title: TLabel;
  Item: string;
begin
  Title := AddLabel(FArea, Text, X, Y);
  Result := TComboBox.Create(Self);
  Result.Parent := FArea;
  Result.SetBounds(Px(X), Px(Y + 19), Px(FieldWidth), Px(25));
  Result.Style := csDropDownList;
  for Item in Items do Result.Items.Add(Item);
  Result.OnChange := Changed;
  Title.FocusControl := Result;
end;

function TLabelSetupForm.AddButton(const Text: string; X, W: Integer; Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Caption := Text;
  Result.SetBounds(Px(X), Px(8), Px(W), Px(28));
  Result.OnClick := Handler;
end;

constructor TLabelSetupForm.CreateForService(Service: TLabelSetupService);
const
  A = 12;
  B = 304;
  C = 596;
  Row = 48;
var
  Top, Bottom: TPanel;
  CloseButton: TButton;
  WorkArea: TRect;
  Index: Integer;

  function Y(Line: Integer): Integer;
  begin
    Result := 30 + Line * Row;
  end;

  procedure Heading(const Text: string; X: Integer);
  begin
    AddLabel(FArea, Text, X, 6).Font.Style := [TFontStyle.fsBold];
  end;

begin
  inherited CreateNew(nil);
  FService := Service;
  FLoading := True;
  Caption := 'Radhe Labels - Label setups';
  Position := poScreenCenter;
  Scaled := True;
  WorkArea := Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect;
  Width := Min(Px(910), WorkArea.Width);
  Height := Min(Px(680), WorkArea.Height);
  Constraints.MinWidth := Min(Px(700), WorkArea.Width);
  Constraints.MinHeight := Min(Px(420), WorkArea.Height);

  Top := TPanel.Create(Self);
  Top.Parent := Self;
  Top.Align := alTop;
  Top.BevelOuter := bvNone;
  Top.Height := Px(134);
  AddLabel(Top, 'Published setups (cannot be edited; publish a new version instead)', A, 8);
  FList := TListBox.Create(Self);
  FList.Parent := Top;
  FList.SetBounds(Px(A), Px(28), Top.Width - Px(A * 2), Px(100));
  FList.Anchors := [akLeft, akTop, akRight, akBottom];
  FList.OnClick := ListClick;

  Bottom := TPanel.Create(Self);
  Bottom.Parent := Self;
  Bottom.Align := alBottom;
  Bottom.BevelOuter := bvNone;
  Bottom.Height := Px(88);
  FPublish := AddButton('&Preview and publish...', A, 160, PublishClick);
  FCopy := AddButton('&Copy selected to form', 180, 152, CopyClick);
  FStop := AddButton('&Stop offering...', 340, 116, StopClick);
  FRefresh := AddButton('&Refresh', 464, 76, RefreshClick);
  CloseButton := AddButton('Close', 548, 76, nil);
  CloseButton.Cancel := True;
  CloseButton.ModalResult := mrCancel;
  FPublish.Parent := Bottom;
  FCopy.Parent := Bottom;
  FStop.Parent := Bottom;
  FRefresh.Parent := Bottom;
  CloseButton.Parent := Bottom;
  FStatus := AddLabel(Bottom, '', A, 44);
  FStatus.AutoSize := False;
  FStatus.ShowAccelChar := False;
  FStatus.WordWrap := True;
  FStatus.SetBounds(Px(A), Px(44), Bottom.Width - Px(A * 2), Px(40));
  FStatus.Anchors := [akLeft, akTop, akRight];

  FArea := TScrollBox.Create(Self);
  FArea.Parent := Self;
  FArea.Align := alClient;
  FArea.HorzScrollBar.Tracking := True;
  FArea.VertScrollBar.Tracking := True;

  Heading('What the label shows', A);
  FName := AddEdit('Setup name (a used name adds a new version)', A, Y(0), FieldWidth);
  FCompany := AddEdit('Company name', A, Y(1), FieldWidth);
  FLocation := AddEdit('Location', A, Y(2), FieldWidth);
  AddLabel(FArea, 'Logo (PNG file)', A, Y(3));
  FChooseLogo := AddButton('Choose &logo...', A, 100, ChooseLogoClick);
  FChooseLogo.Parent := FArea;
  FChooseLogo.Top := Px(Y(3) + 17);
  FLogoText := AddLabel(FArea, '', A + 108, Y(3) + 23);
  FLogoText.AutoSize := False;
  FLogoText.ShowAccelChar := False;
  FLogoText.EllipsisPosition := epEndEllipsis;
  FLogoText.Width := Px(FieldWidth - 108);
  FFont := AddCombo('Font', A, Y(4), []);
  for Index := 0 to Screen.Fonts.Count - 1 do
    if not Screen.Fonts[Index].StartsWith('@') then FFont.Items.Add(Screen.Fonts[Index]);
  FFontSize := AddEdit('Smallest text (pt)', A, Y(5), HalfWidth);
  FStroke := AddEdit('Line thickness (mm)', A + 142, Y(5), HalfWidth);

  Heading('The label, measured with a ruler', B);
  FWidth := AddEdit('Width across (mm)', B, Y(0), HalfWidth);
  FHeight := AddEdit('Length along feed (mm)', B + 142, Y(0), HalfWidth);
  FMedia := AddCombo('Labels are separated by', B, Y(1), ['Gap', 'Black mark', 'Nothing (continuous roll)']);
  FGap := AddEdit('Gap or mark height (mm)', B, Y(2), HalfWidth);
  FMeasuredOn := AddEdit('Date, yyyy-mm-dd', B + 142, Y(2), HalfWidth);
  FMeasuredBy := AddEdit('Measured by', B, Y(3), FieldWidth);
  FMeasureNote := AddEdit('How it was measured', B, Y(4), FieldWidth);
  FDirection := AddCombo('Slip direction', B, Y(5), ['Across the label', 'Turned 90 degrees']);

  Heading('The printer, from its Windows settings', C);
  FHost := AddEdit('Computer name', C, Y(0), FieldWidth);
  FQueue := AddEdit('Printer name in Windows', C, Y(1), FieldWidth);
  FModel := AddEdit('Printer model', C, Y(2), FieldWidth);
  FDpiX := AddEdit('Resolution across (dpi)', C, Y(3), HalfWidth);
  FDpiY := AddEdit('Resolution along (dpi)', C + 142, Y(3), HalfWidth);
  FThermal := AddCombo('Print method', C, Y(4), ['Ribbon (thermal transfer)', 'No ribbon (direct thermal)']);
  FOffsetX := AddEdit('Shift across (mm)', C, Y(5), HalfWidth);
  FOffsetY := AddEdit('Shift along (mm)', C + 142, Y(5), HalfWidth);
  // Leaves a margin under the last row when the area scrolls.
  AddLabel(FArea, ' ', A, Y(6));

  // Only the appearance has suggested values. Measurements never do.
  FFont.ItemIndex := FFont.Items.IndexOf('Arial');
  FFontSize.Text := '9';
  FStroke.Text := '0.5';
  FOffsetX.Text := '0';
  FOffsetY.Text := '0';
  FDirection.ItemIndex := 0;
  ShowLogo('No file chosen');
  FLoading := False;
  OnShow := FirstShow;
  OnCloseQuery := CheckClose;
  UpdateControls;
end;

destructor TLabelSetupForm.Destroy;
begin
  FService.Free;
  inherited;
end;

procedure TLabelSetupForm.UpdateControls;
var
  Selected: Boolean;
begin
  Selected := (FList.ItemIndex >= 0) and (FList.ItemIndex <= High(FRows));
  FArea.Enabled := not FHasPending;
  FCopy.Enabled := Selected and not FHasPending;
  FStop.Enabled := Selected and not FHasPending and FRows[FList.ItemIndex].Offered;
  if FHasPending then
    FPublish.Caption := '&Finish publishing'
  else
    FPublish.Caption := '&Preview and publish...';
end;

procedure TLabelSetupForm.ShowError(E: Exception; const Prefix: string);
begin
  if (E is EMastersError) or (E is EFixedSlipError) then
    FStatus.Caption := Prefix + E.Message
  else
    FStatus.Caption := Prefix + 'The operation could not be completed.';
end;

procedure TLabelSetupForm.Changed(Sender: TObject);
begin
  if not FLoading then FDirty := True;
end;

procedure TLabelSetupForm.ListClick(Sender: TObject);
begin
  UpdateControls;
end;

procedure TLabelSetupForm.FirstShow(Sender: TObject);
begin
  LoadList('');
end;

procedure TLabelSetupForm.RefreshClick(Sender: TObject);
begin
  LoadList('List refreshed.');
end;

procedure TLabelSetupForm.LoadList(const DoneText: string);
var
  Row: TPublishedLabelSetup;
begin
  Screen.Cursor := crHourGlass;
  try
    try
      FRows := FService.List;
      FList.Items.BeginUpdate;
      try
        FList.Clear;
        for Row in FRows do FList.Items.Add(Row.Description);
      finally
        FList.Items.EndUpdate;
      end;
      if DoneText <> '' then
        FStatus.Caption := DoneText
      else if Length(FRows) = 0 then
        FStatus.Caption := 'Nothing is published yet, so no dispatch can be issued. Fill in the form and preview it.'
      else
        FStatus.Caption := '';
    except
      on E: Exception do
        ShowError(E, Trim(DoneText + ' The list could not be loaded.') + ' ');
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  UpdateControls;
end;

procedure TLabelSetupForm.ShowLogo(const Text: string);
begin
  FLogoText.Caption := Text;
  FLogoText.Hint := Text;
  FLogoText.ShowHint := True;
end;

procedure TLabelSetupForm.ChooseLogoClick(Sender: TObject);
var
  Dialog: TOpenDialog;
  Stream: TFileStream;
  Bytes: TBytes;
  Logo: TSlipLogo;
begin
  Dialog := TOpenDialog.Create(nil);
  try
    Dialog.Title := 'Choose the approved logo';
    Dialog.Filter := 'PNG picture (*.png)|*.png';
    Dialog.Options := Dialog.Options + [ofFileMustExist, ofNoChangeDir];
    if not Dialog.Execute(Handle) then Exit;
    try
      Stream := TFileStream.Create(Dialog.FileName, fmOpenRead or fmShareDenyWrite);
      try
        if Stream.Size > MaxSlipLogoBytes then
          raise EMastersInvalidInput.Create('The logo file is larger than 8 MB.');
        SetLength(Bytes, Stream.Size);
        if Length(Bytes) > 0 then Stream.ReadBuffer(Bytes[0], Length(Bytes));
      finally
        Stream.Free;
      end;
      try
        Logo := ReadSlipLogo(Bytes, SHA256Bytes(Bytes));
      except
        on E: EFixedSlipError do
          raise EMastersInvalidInput.Create('The file is not a usable PNG picture.');
      end;
      FLogo := Bytes;
      ShowLogo(Format('%s (%d x %d)', [TPath.GetFileName(Dialog.FileName), Logo.WidthPx, Logo.HeightPx]));
      FDirty := True;
      FStatus.Caption := '';
    except
      on E: EStreamError do FStatus.Caption := 'The logo file could not be read.';
      on E: Exception do ShowError(E, 'The logo was not changed. ');
    end;
  finally
    Dialog.Free;
  end;
end;

function TLabelSetupForm.Number(Edit: TEdit; const FieldName: string; Decimals: Integer): Integer;
begin
  try
    Result := ParseFixed(Edit.Text, FieldName, Decimals);
  except
    Edit.SetFocus;
    raise;
  end;
end;

function TLabelSetupForm.ReadForm: TLabelSetup;
var
  Settings: TFormatSettings;
begin
  Result := Default(TLabelSetup);
  Result.Name := FName.Text;
  Result.CompanyName := FCompany.Text;
  Result.LocationText := FLocation.Text;
  Result.LogoBytes := FLogo;
  Result.FontFamily := FFont.Text;
  Result.FontCentiPt := Number(FFontSize, 'Smallest text', 2);
  Result.StrokeUm := Number(FStroke, 'Line thickness', 3);
  Result.WidthUm := Number(FWidth, 'Label width', 3);
  Result.HeightUm := Number(FHeight, 'Label length', 3);
  Result.Media := CodeAt(MediaCodes, FMedia.ItemIndex);
  if (Result.Media <> 'CONTINUOUS') or (Trim(FGap.Text) <> '') then
    Result.GapUm := Number(FGap, 'Gap or mark height', 3);
  Settings := TFormatSettings.Invariant;
  Settings.DateSeparator := '-';
  Settings.ShortDateFormat := 'yyyy-mm-dd';
  if not TryStrToDate(Trim(FMeasuredOn.Text), Result.MeasuredOn, Settings) then
  begin
    FMeasuredOn.SetFocus;
    raise EMastersInvalidInput.Create('Enter the measuring date as yyyy-mm-dd.');
  end;
  Result.MeasuredBy := FMeasuredBy.Text;
  Result.MeasureNote := FMeasureNote.Text;
  if FDirection.ItemIndex = 1 then Result.Orientation := 90;
  Result.Host := FHost.Text;
  Result.QueueName := FQueue.Text;
  Result.Model := FModel.Text;
  Result.DpiX := Number(FDpiX, 'Resolution across', 0);
  Result.DpiY := Number(FDpiY, 'Resolution along', 0);
  Result.ThermalMode := CodeAt(ThermalCodes, FThermal.ItemIndex);
  Result.OffsetXUm := Number(FOffsetX, 'Shift across', 3);
  Result.OffsetYUm := Number(FOffsetY, 'Shift along', 3);
end;

procedure TLabelSetupForm.ShowSetup(const Setup: TLabelSetup);
var
  Logo: TSlipLogo;
begin
  Logo := ReadSlipLogo(Setup.LogoBytes, SHA256Bytes(Setup.LogoBytes));
  FLoading := True;
  try
    FName.Text := Setup.Name;
    FCompany.Text := Setup.CompanyName;
    FLocation.Text := Setup.LocationText;
    FLogo := Setup.LogoBytes;
    ShowLogo(Format('Published logo (%d x %d)', [Logo.WidthPx, Logo.HeightPx]));
    if FFont.Items.IndexOf(Setup.FontFamily) < 0 then FFont.Items.Add(Setup.FontFamily);
    FFont.ItemIndex := FFont.Items.IndexOf(Setup.FontFamily);
    FFontSize.Text := FormatFixed(Setup.FontCentiPt, 2);
    FStroke.Text := FormatFixed(Setup.StrokeUm, 3);
    FWidth.Text := FormatFixed(Setup.WidthUm, 3);
    FHeight.Text := FormatFixed(Setup.HeightUm, 3);
    FMedia.ItemIndex := IndexOfCode(MediaCodes, Setup.Media);
    FGap.Text := FormatFixed(Setup.GapUm, 3);
    FMeasuredOn.Text := FormatDateTime('yyyy-mm-dd', Setup.MeasuredOn);
    FMeasuredBy.Text := Setup.MeasuredBy;
    FMeasureNote.Text := Setup.MeasureNote;
    FDirection.ItemIndex := Ord(Setup.Orientation = 90);
    FHost.Text := Setup.Host;
    FQueue.Text := Setup.QueueName;
    FModel.Text := Setup.Model;
    FDpiX.Text := IntToStr(Setup.DpiX);
    FDpiY.Text := IntToStr(Setup.DpiY);
    FThermal.ItemIndex := IndexOfCode(ThermalCodes, Setup.ThermalMode);
    FOffsetX.Text := FormatFixed(Setup.OffsetXUm, 3);
    FOffsetY.Text := FormatFixed(Setup.OffsetYUm, 3);
  finally
    FLoading := False;
  end;
  FDirty := False;
end;

procedure TLabelSetupForm.CopyClick(Sender: TObject);
var
  Published: TPublishedLabelSetup;
begin
  Published := FRows[FList.ItemIndex];
  if FDirty and (MessageDlg('Replace what is in the form with ' + Published.Title + '?', mtConfirmation,
    [mbYes, mbNo], 0, mbNo) <> mrYes) then Exit;
  Screen.Cursor := crHourGlass;
  try
    try
      ShowSetup(FService.Load(Published));
      FStatus.Caption := Published.Title + ' copied. Change what is needed, then preview and publish a new version.';
    except
      on E: Exception do ShowError(E);
    end;
  finally
    Screen.Cursor := crDefault;
  end;
end;

procedure TLabelSetupForm.PublishClick(Sender: TObject);
var
  Review: TLabelSetupReview;
  Session: TSlipPreviewSession;
  Preview: TSlipPreviewForm;
  Row: TPublishedLabelSetup;
  Question: string;
begin
  if FHasPending then
  begin
    Commit(FPending);
    Exit;
  end;
  try
    Screen.Cursor := crHourGlass;
    try
      Review := FService.Prepare(ReadForm, Date);
    finally
      Screen.Cursor := crDefault;
    end;
    FStatus.Caption := '';
    Preview := nil;
    Session := TSlipPreviewSession.Create(Review.Preview, FService.ProofFactory);
    try
      Preview := TSlipPreviewForm.CreateForApproval(Session, saSetup);
      if Preview.ShowModal <> mrOk then
      begin
        FStatus.Caption := 'Nothing was published.';
        Exit;
      end;
    finally
      Preview.Free;
      Session.Free;
    end;
  except
    on E: Exception do
    begin
      ShowError(E);
      Exit;
    end;
  end;
  Question := Format('Publish "%s" for a label measured as %s x %s mm, at %d x %d dpi?', [Review.Setup.Name,
    FormatFixed(Review.Setup.WidthUm, 3), FormatFixed(Review.Setup.HeightUm, 3), Review.Setup.DpiX,
    Review.Setup.DpiY]) + sLineBreak + sLineBreak +
    'Supervisors can then issue dispatches with it. Issued labels keep this size and resolution for good, ' +
    'so a wrong value cannot be corrected on them later.';
  for Row in FRows do
    if Row.Offered and SameText(Row.Setup.Name, Review.Setup.Name) then
      Question := Question + sLineBreak + sLineBreak + 'It replaces ' + Row.Title +
        ', which will no longer be offered.';
  if MessageDlg(Question, mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes then
    Commit(Review)
  else
    FStatus.Caption := 'Nothing was published.';
end;

procedure TLabelSetupForm.Commit(const Review: TLabelSetupReview);
const
  Unconfirmed = 'It is not confirmed whether this setup was published. Choose Finish publishing to check; ' +
    'it cannot be published twice.';
var
  Published: TPublishedLabelSetup;
begin
  Screen.Cursor := crHourGlass;
  try
    try
      Published := FService.Publish(Review);
    except
      on E: EMastersCommitUnknown do
      begin
        FHasPending := True;
        FPending := Review;
        FStatus.Caption := Unconfirmed;
        UpdateControls;
        Exit;
      end;
      on E: EMastersInvalidInput do
      begin
        FHasPending := False;
        FStatus.Caption := 'Nothing was published. The database refused these values.';
        UpdateControls;
        Exit;
      end;
      on E: Exception do
      begin
        if FHasPending and (E is EMastersConflict) then
          FStatus.Caption := 'The first attempt is still being processed. Wait a moment, then choose Finish ' +
            'publishing again; it cannot be published twice.'
        else if FHasPending then
          ShowError(E, Unconfirmed + ' ')
        else if (E is EMastersConflict) or (E is EMastersDuplicate) then
          FStatus.Caption := 'Nothing was published. A dispatch is being issued or another administrator is ' +
            'publishing. Try again in a moment.'
        else
          ShowError(E, 'Nothing was published. ');
        Exit;
      end;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  FHasPending := False;
  FPending := Default(TLabelSetupReview);
  FDirty := False;
  LoadList(Published.Title + ' is published. Supervisors can now issue dispatches with it.');
end;

procedure TLabelSetupForm.StopClick(Sender: TObject);
var
  Published: TPublishedLabelSetup;
begin
  Published := FRows[FList.ItemIndex];
  if MessageDlg('Stop offering ' + Published.Title + '?' + sLineBreak + sLineBreak +
    'Supervisors can no longer issue with it. Labels already issued are not affected. It cannot be offered ' +
    'again, but you can copy it and publish a new version.', mtWarning, [mbYes, mbNo], 0, mbNo) <> mrYes then Exit;
  try
    Screen.Cursor := crHourGlass;
    try
      FService.Close(Published.ContextID);
    finally
      Screen.Cursor := crDefault;
    end;
    LoadList(Published.Title + ' is no longer offered.');
  except
    on E: EMastersCommitUnknown do
      FStatus.Caption := 'It is not confirmed whether the change was saved. Choose Refresh to see the current state.';
    on E: EMastersConflict do
      FStatus.Caption := 'Nothing was changed. A dispatch is being issued with it, or it was already stopped. ' +
        'Choose Refresh and try again.';
    on E: Exception do ShowError(E);
  end;
end;

procedure TLabelSetupForm.CheckClose(Sender: TObject; var CanClose: Boolean);
begin
  if FHasPending then
    CanClose := MessageDlg('It is not confirmed whether "' + FPending.Setup.Name + '" was published. If you close ' +
      'now, open this window again and look at the list before publishing it once more. Close?',
      mtWarning, [mbYes, mbNo], 0, mbNo) = mrYes
  else if FDirty then
    CanClose := MessageDlg('Discard what you entered? It has not been published.', mtConfirmation,
      [mbYes, mbNo], 0, mbNo) = mrYes;
end;

end.

unit RL.MastersForm;

interface

uses
  System.Classes, System.SysUtils,
  Vcl.ComCtrls, Vcl.Controls, Vcl.ExtCtrls, Vcl.Forms, Vcl.StdCtrls,
  RL.Masters, RL.MastersViewData;

type
  TMastersForm = class(TForm)
  private
    FFactory: TFunc<IMastersOperations>;
    FWorker: TThread;
    FOnFinished: TProc;
    FTimer: TTimer;
    FReturnFocus: TWinControl;
    FCanEdit, FLoading, FHasEditor, FDirty, FReloadRequired, FSaveUnknown: Boolean;
    FView: TMasterView;
    FCustomerID: Int64;
    FCustomerName: string;
    FRows: TArray<TMasterViewRow>;
    FMoreRows: Boolean;
    FLastSearch: TMasterSearch;
    FEditor: TMasterViewRow;
    FProfiles: TArray<TPackingProfileMaster>;
    FMoreProfiles: Boolean;
    FLastProfileTerm, FSelectedProfileName: string;
    FTabs: TTabControl;
    FSearchText: TEdit;
    FIncludeInactive: TCheckBox;
    FFind, FNext, FOpen, FAddresses, FNew, FReload, FSave, FLabelSetups: TButton;
    FOpenLabelSetups: TProc;
    FList: TListBox;
    FEditorPanel: TScrollBox;
    FEditorTitle, FWarning, FProfileLabel, FProfileSearchLabel: TLabel;
    FLabels: array[0..2] of TLabel;
    FFields: array[0..2] of TEdit;
    FAddressText: TMemo;
    FActive: TCheckBox;
    FProfileSearch: TEdit;
    FFindProfiles, FNextProfiles: TButton;
    FProfileChoices: TComboBox;
    FStatus: TStatusBar;
    function Px(Value: Integer): Integer;
    function AddPanel(ParentControl: TWinControl; Alignment: TAlign; Size: Integer): TPanel;
    function AddLabel(ParentControl: TWinControl; const Text: string; X, Y: Integer): TLabel;
    function AddButton(ParentControl: TWinControl; const Text: string;
      X, Y, ButtonWidth: Integer; Handler: TNotifyEvent): TButton;
    function AddEdit(ParentControl: TWinControl; X, Y, EditWidth: Integer): TEdit;
    function ScopeReady: Boolean;
    function ConfirmReplace: Boolean;
    function SearchMatchesLastPage: Boolean;
    procedure UpdateControls;
    procedure SetView(View: TMasterView);
    procedure DisplayPage(const Rows: TArray<TMasterViewRow>);
    procedure DisplayEditor(const Row: TMasterViewRow; HasEditor: Boolean);
    procedure ShowProfile;
    procedure LoadRecord(RecordID: Int64);
    procedure StartSearch(NextPage: Boolean);
    procedure StartProfileSearch(NextPage: Boolean);
    procedure RunRequest(const WaitText: string; Work: TProc<IMastersOperations>;
      Success: TProc; IsSave: Boolean = False);
    procedure CheckRequest(Sender: TObject);
    procedure ShowFirstPage(Sender: TObject);
    procedure TabsChanging(Sender: TObject; var AllowChange: Boolean);
    procedure TabsChanged(Sender: TObject);
    procedure CloseQueryHandler(Sender: TObject; var CanClose: Boolean);
    procedure FormKeyHandler(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure FindClick(Sender: TObject);
    procedure NextClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure AddressesClick(Sender: TObject);
    procedure NewClick(Sender: TObject);
    procedure ReloadClick(Sender: TObject);
    procedure SaveClick(Sender: TObject);
    procedure LabelSetupsClick(Sender: TObject);
    procedure EditChanged(Sender: TObject);
    procedure SearchChanged(Sender: TObject);
    procedure FindProfilesClick(Sender: TObject);
    procedure NextProfilesClick(Sender: TObject);
    procedure ProfileChanged(Sender: TObject);
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure Configure(const Factory: TFunc<IMastersOperations>; AllowEdits: Boolean);
    // Without a handler the button stays hidden.
    procedure SetLabelSetupHandler(const Handler: TProc);
  end;

implementation

uses
  Winapi.Windows, System.Math, System.Types, System.UITypes, Vcl.Dialogs;

const
  PageSize = 100;

function TMastersForm.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

function TMastersForm.AddPanel(ParentControl: TWinControl; Alignment: TAlign; Size: Integer): TPanel;
begin
  Result := TPanel.Create(Self);
  Result.Parent := ParentControl;
  Result.BevelOuter := bvNone;
  Result.Align := Alignment;
  if Alignment = alLeft then
    Result.Width := Px(Size)
  else if Alignment in [alTop, alBottom] then
    Result.Height := Px(Size);
end;

function TMastersForm.AddLabel(ParentControl: TWinControl; const Text: string; X, Y: Integer): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(Px(X), Px(Y), Px(100), Px(20));
  Result.Caption := Text;
end;

function TMastersForm.AddButton(ParentControl: TWinControl; const Text: string;
  X, Y, ButtonWidth: Integer; Handler: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(Px(X), Px(Y), Px(ButtonWidth), Px(28));
  Result.Caption := Text;
  Result.OnClick := Handler;
end;

function TMastersForm.AddEdit(ParentControl: TWinControl; X, Y, EditWidth: Integer): TEdit;
begin
  Result := TEdit.Create(Self);
  Result.Parent := ParentControl;
  Result.SetBounds(Px(X), Px(Y), Px(EditWidth), Px(26));
end;

constructor TMastersForm.Create(AOwner: TComponent);
var
  SearchBar, Content, ListPanel, ListActions, EditorHost, EditorActions: TPanel;
  SearchLabel: TLabel;
  Index: Integer;
  WorkArea: TRect;
begin
  inherited CreateNew(AOwner);
  // CreateNew, unlike Create, does not give the first window its taskbar button.
  if Application.MainForm = nil then ShowInTaskBar := True;
  Caption := 'Radhe Labels - Masters';
  Position := poScreenCenter;
  KeyPreview := True;
  Scaled := True;
  WorkArea := Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect;
  Constraints.MinWidth := Px(640);
  Constraints.MinHeight := Px(310);
  Width := Min(Px(950), WorkArea.Width);
  Height := Min(Px(670), WorkArea.Height);

  FTabs := TTabControl.Create(Self);
  FTabs.Parent := Self;
  FTabs.Align := alTop;
  FTabs.Height := Px(34);
  FTabs.Tabs.Add('Companies');
  FTabs.Tabs.Add('Customers');
  FTabs.Tabs.Add('Delivery addresses');
  FTabs.Tabs.Add('Products');
  FTabs.Tabs.Add('Packing profiles');
  FTabs.TabIndex := Ord(mvCompanies);
  FTabs.OnChanging := TabsChanging;
  FTabs.OnChange := TabsChanged;

  SearchBar := AddPanel(Self, alTop, 42);
  SearchBar.Top := FTabs.Top + FTabs.Height;
  SearchLabel := AddLabel(SearchBar, '&Search', 12, 12);
  FSearchText := AddEdit(SearchBar, 70, 8, 170);
  SearchLabel.FocusControl := FSearchText;
  FSearchText.OnChange := SearchChanged;
  FFind := AddButton(SearchBar, '&Find', 248, 7, 64, FindClick);
  FNext := AddButton(SearchBar, 'Next page', 320, 7, 86, NextClick);
  FIncludeInactive := TCheckBox.Create(Self);
  FIncludeInactive.Parent := SearchBar;
  FIncludeInactive.SetBounds(Px(418), Px(7), Px(135), Px(28));
  FIncludeInactive.Caption := 'Include inactive';
  FIncludeInactive.OnClick := SearchChanged;

  FStatus := TStatusBar.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.SimplePanel := True;

  Content := AddPanel(Self, alClient, 0);
  ListPanel := AddPanel(Content, alLeft, 330);
  ListActions := AddPanel(ListPanel, alBottom, 42);
  FOpen := AddButton(ListActions, '&Open', 8, 6, 60, OpenClick);
  FAddresses := AddButton(ListActions, 'Delivery addresses', 76, 6, 130, AddressesClick);
  FList := TListBox.Create(Self);
  FList.Parent := ListPanel;
  FList.Align := alClient;
  FList.OnClick := SearchChanged;
  FList.OnDblClick := OpenClick;

  EditorHost := AddPanel(Content, alClient, 0);
  EditorActions := AddPanel(EditorHost, alBottom, 42);
  FNew := AddButton(EditorActions, '&New', 10, 6, 65, NewClick);
  FSave := AddButton(EditorActions, 'Sa&ve', 83, 6, 65, SaveClick);
  FReload := AddButton(EditorActions, 'Reload latest', 156, 6, 112, ReloadClick);
  FLabelSetups := AddButton(EditorActions, 'Label setups...', 276, 6, 112, LabelSetupsClick);
  FLabelSetups.Visible := False;

  FEditorPanel := TScrollBox.Create(Self);
  FEditorPanel.Parent := EditorHost;
  FEditorPanel.Align := alClient;
  FEditorPanel.HorzScrollBar.Tracking := True;
  FEditorPanel.VertScrollBar.Tracking := True;
  FEditorTitle := AddLabel(FEditorPanel, '', 12, 12);
  FEditorTitle.AutoSize := False;
  FEditorTitle.ShowAccelChar := False;
  FEditorTitle.Width := Px(310);
  FWarning := AddLabel(FEditorPanel, '', 12, 38);
  FWarning.AutoSize := False;
  FWarning.SetBounds(Px(12), Px(38), Px(290), Px(57));
  FWarning.WordWrap := True;
  for Index := Low(FFields) to High(FFields) do
  begin
    FLabels[Index] := AddLabel(FEditorPanel, '', 12, 100 + Index * 50);
    FFields[Index] := AddEdit(FEditorPanel, 12, 120 + Index * 50, 285);
    FLabels[Index].FocusControl := FFields[Index];
    FFields[Index].OnChange := EditChanged;
  end;

  FAddressText := TMemo.Create(Self);
  FAddressText.Parent := FEditorPanel;
  FAddressText.SetBounds(Px(12), Px(120), Px(285), Px(124));
  FAddressText.ScrollBars := ssVertical;
  FAddressText.OnChange := EditChanged;
  FActive := TCheckBox.Create(Self);
  FActive.Parent := FEditorPanel;
  FActive.SetBounds(Px(12), Px(268), Px(140), Px(24));
  FActive.Caption := '&Active';
  FActive.OnClick := EditChanged;

  FProfileLabel := AddLabel(FEditorPanel, '', 12, 301);
  FProfileLabel.AutoSize := False;
  FProfileLabel.ShowAccelChar := False;
  FProfileLabel.Width := Px(290);
  FProfileSearchLabel := AddLabel(FEditorPanel, 'Find a packing profile', 12, 328);
  FProfileSearch := AddEdit(FEditorPanel, 12, 350, 141);
  FProfileSearchLabel.FocusControl := FProfileSearch;
  FProfileSearch.OnChange := SearchChanged;
  FFindProfiles := AddButton(FEditorPanel, 'Find', 161, 348, 62, FindProfilesClick);
  FNextProfiles := AddButton(FEditorPanel, 'Next', 231, 348, 66, NextProfilesClick);
  FProfileChoices := TComboBox.Create(Self);
  FProfileChoices.Parent := FEditorPanel;
  FProfileChoices.SetBounds(Px(12), Px(384), Px(285), Px(25));
  FProfileChoices.Style := csDropDownList;
  FProfileChoices.OnChange := ProfileChanged;
  FProfileLabel.FocusControl := FProfileChoices;

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 80;
  FTimer.OnTimer := CheckRequest;
  OnKeyDown := FormKeyHandler;
  OnCloseQuery := CloseQueryHandler;
  OnShow := ShowFirstPage;
  SetView(mvCompanies);
end;

destructor TMastersForm.Destroy;
begin
  if FTimer <> nil then
    FTimer.Enabled := False;
  // The worker owns its connection and never calls form controls. Wait before
  // releasing the form state the worker may still be reading.
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  FOnFinished := nil;
  inherited;
end;

procedure TMastersForm.Configure(const Factory: TFunc<IMastersOperations>; AllowEdits: Boolean);
begin
  FFactory := Factory;
  FCanEdit := AllowEdits;
  FIncludeInactive.Visible := AllowEdits;
  UpdateControls;
end;

procedure TMastersForm.SetLabelSetupHandler(const Handler: TProc);
begin
  FOpenLabelSetups := Handler;
  FLabelSetups.Visible := Assigned(Handler);
end;

procedure TMastersForm.LabelSetupsClick(Sender: TObject);
begin
  if Assigned(FOpenLabelSetups) and FLabelSetups.Enabled then FOpenLabelSetups();
end;

function TMastersForm.ScopeReady: Boolean;
begin
  Result := (FView <> mvAddresses) or (FCustomerID <> 0);
end;

function TMastersForm.ConfirmReplace: Boolean;
begin
  if FSaveUnknown then
    Exit(MessageDlg('The previous save could not be confirmed. Leave this editor and reconcile the record?',
      mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes);
  if FDirty then
    Exit(MessageDlg('Discard the unsaved edits?', mtConfirmation, [mbYes, mbNo], 0, mbNo) = mrYes);
  Result := True;
end;

function TMastersForm.SearchMatchesLastPage: Boolean;
begin
  Result := (FSearchText.Text = FLastSearch.Term) and
    (FIncludeInactive.Checked = FLastSearch.IncludeInactive);
end;

procedure TMastersForm.UpdateControls;
var
  Ready, Editable, ProfileEditor: Boolean;
begin
  Ready := Assigned(FFactory) and (FWorker = nil);
  Editable := Ready and FCanEdit and FHasEditor;
  ProfileEditor := Editable and (FView = mvProducts);
  FTabs.Enabled := Ready;
  FSearchText.Enabled := Ready and ScopeReady;
  FIncludeInactive.Enabled := Ready and ScopeReady;
  FFind.Enabled := Ready and ScopeReady;
  FNext.Enabled := FFind.Enabled and FMoreRows and SearchMatchesLastPage;
  FList.Enabled := Ready;
  FOpen.Enabled := Ready and (FList.ItemIndex >= 0);
  FAddresses.Visible := FView in [mvCustomers, mvAddresses];
  FAddresses.Enabled := Ready and ((FView = mvAddresses) or (FList.ItemIndex >= 0));
  FNew.Visible := FCanEdit;
  FSave.Visible := FCanEdit;
  FNew.Enabled := Ready and ScopeReady and not FSaveUnknown;
  FSave.Enabled := Editable and FDirty and not FReloadRequired and not FSaveUnknown;
  FLabelSetups.Enabled := Ready;
  FReload.Enabled := Ready and FHasEditor and (FEditor.State.Key.ID > 0);
  FEditorPanel.Enabled := Ready and FHasEditor;
  FFields[0].ReadOnly := not Editable;
  FFields[1].ReadOnly := not Editable;
  FFields[2].ReadOnly := not Editable;
  FAddressText.ReadOnly := not Editable;
  FActive.Enabled := Editable;
  FProfileSearch.Enabled := ProfileEditor;
  FFindProfiles.Enabled := ProfileEditor;
  FNextProfiles.Enabled := ProfileEditor and FMoreProfiles and
    (FProfileSearch.Text = FLastProfileTerm);
  FProfileChoices.Enabled := ProfileEditor;
end;

procedure TMastersForm.SetView(View: TMasterView);
begin
  FLoading := True;
  try
    FView := View;
    FTabs.TabIndex := Ord(View);
    FSearchText.Clear;
    FLastSearch := Default(TMasterSearch);
    DisplayPage(nil);

    FLabels[0].FocusControl := FFields[0];
    FFields[0].Visible := View <> mvAddresses;
    FFields[1].Visible := View <> mvAddresses;
    FLabels[1].Visible := FFields[1].Visible;
    FFields[2].Visible := View in [mvProducts, mvPackingProfiles];
    FLabels[2].Visible := FFields[2].Visible;
    FAddressText.Visible := View = mvAddresses;
    FProfileLabel.Visible := View = mvProducts;
    FProfileSearchLabel.Visible := FProfileLabel.Visible;
    FProfileSearch.Visible := FProfileLabel.Visible;
    FFindProfiles.Visible := FProfileLabel.Visible;
    FNextProfiles.Visible := FProfileLabel.Visible;
    FProfileChoices.Visible := FProfileLabel.Visible;

    FAddresses.Caption := 'Delivery addresses';
    case View of
      mvCompanies:
        begin
          FLabels[0].Caption := 'Company name';
          FLabels[1].Caption := 'Location';
        end;
      mvCustomers:
        begin
          FLabels[0].Caption := 'Customer code';
          FLabels[1].Caption := 'Customer name';
        end;
      mvAddresses:
        begin
          FLabels[0].Caption := 'Address';
          FLabels[0].FocusControl := FAddressText;
          FAddresses.Caption := 'Choose customer';
        end;
      mvProducts:
        begin
          FLabels[0].Caption := 'Product code';
          FLabels[1].Caption := 'Label name';
          FLabels[2].Caption := 'Unit';
        end;
      mvPackingProfiles:
        begin
          FLabels[0].Caption := 'Profile name';
          FLabels[1].Caption := 'Units per roll';
          FLabels[2].Caption := 'Rolls per box';
        end;
    end;
  finally
    FLoading := False;
  end;
  DisplayEditor(Default(TMasterViewRow), False);
  if not ScopeReady then
    FStatus.SimpleText := 'Choose a customer to see its delivery addresses.'
  else if FView = mvAddresses then
    FStatus.SimpleText := 'Delivery addresses for ' + FCustomerName
  else
    FStatus.SimpleText := 'Find records to get started.';
  UpdateControls;
end;

procedure TMastersForm.DisplayPage(const Rows: TArray<TMasterViewRow>);
var
  Row: TMasterViewRow;
  Text: string;
begin
  FRows := Rows;
  FMoreRows := Length(Rows) = PageSize;
  FList.Items.BeginUpdate;
  try
    FList.Clear;
    for Row in Rows do
    begin
      Text := Row.PrimaryText;
      if FView in [mvCustomers, mvProducts] then
        Text := Text + ' | ' + Row.SecondaryText;
      Text := StringReplace(Text, #13, ' ', [rfReplaceAll]);
      Text := StringReplace(Text, #10, ' ', [rfReplaceAll]);
      if not Row.State.Active then
        Text := '[Inactive] ' + Text;
      FList.Items.Add(Text);
    end;
  finally
    FList.Items.EndUpdate;
  end;
end;

procedure TMastersForm.DisplayEditor(const Row: TMasterViewRow; HasEditor: Boolean);
begin
  FLoading := True;
  try
    FEditor := Row;
    FHasEditor := HasEditor;
    FDirty := False;
    FReloadRequired := False;
    FSaveUnknown := False;
    FWarning.Caption := '';
    FEditorTitle.Caption := 'Open a record';
    if (FView = mvAddresses) and (FCustomerID <> 0) then
      FEditorTitle.Caption := 'Addresses for ' + FCustomerName;
    if HasEditor then
    begin
      if Row.State.Key.ID = 0 then
        FEditorTitle.Caption := 'New record'
      else
        FEditorTitle.Caption := Format('Record %d   Revision %d', [Row.State.Key.ID, Row.State.Key.Revision]);
      if FView = mvAddresses then
        FEditorTitle.Caption := FEditorTitle.Caption + '   ' + FCustomerName;
    end;
    FFields[0].Text := Row.PrimaryText;
    FFields[1].Text := Row.SecondaryText;
    FFields[2].Text := Row.UnitName;
    if FView = mvAddresses then
      FAddressText.Text := Row.PrimaryText;
    if FView = mvPackingProfiles then
    begin
      FFields[1].Text := Row.UnitsPerRoll;
      FFields[2].Text := Row.RollsPerBox;
    end;
    FActive.Checked := Row.State.Active;
    FSelectedProfileName := '';
    FProfiles := nil;
    FMoreProfiles := False;
    FLastProfileTerm := '';
    FProfileSearch.Clear;
    FProfileChoices.Clear;
    FProfileChoices.Items.Add('No preferred profile');
    FProfileChoices.ItemIndex := -1;
    ShowProfile;
  finally
    FLoading := False;
  end;
  UpdateControls;
end;

procedure TMastersForm.ShowProfile;
var
  Name: string;
begin
  if FEditor.ProfileID = 0 then
    FProfileLabel.Caption := 'Preferred profile: none'
  else
  begin
    Name := FSelectedProfileName;
    if Name = '' then
      Name := 'ID ' + IntToStr(FEditor.ProfileID);
    if not FEditor.ProfileActive then
      Name := Name + ' (inactive)';
    FProfileLabel.Caption := 'Preferred profile: ' + Name;
  end;
end;

procedure TMastersForm.RunRequest(const WaitText: string; Work: TProc<IMastersOperations>;
  Success: TProc; IsSave: Boolean);
type
  TFailure = (mfNone, mfConflict, mfUnknown, mfOther);
var
  Factory: TFunc<IMastersOperations>;
  Failure: TFailure;
  FailureText: string;
begin
  if (FWorker <> nil) or not Assigned(FFactory) then
    Exit;
  Factory := FFactory;
  Failure := mfNone;
  FailureText := '';
  FOnFinished :=
    procedure
    begin
      case Failure of
        mfNone: Success();
        mfConflict:
          begin
            if IsSave and (FEditor.State.Key.ID > 0) then
            begin
              FReloadRequired := True;
              FWarning.Caption := 'The record or a related master changed. Reload latest to check the saved values.';
            end;
            FStatus.SimpleText := FailureText;
          end;
        mfUnknown:
          begin
            FSaveUnknown := True;
            FWarning.Caption := 'Save unconfirmed. Use Find or Reload latest to reconcile the record before saving again.';
            FStatus.SimpleText := FailureText;
          end;
        mfOther: FStatus.SimpleText := FailureText;
      end;
    end;

  FWorker := TThread.CreateAnonymousThread(
    procedure
    var
      Service: IMastersOperations;
    begin
      try
        Service := Factory();
        Work(Service);
      except
        on Error: EMastersCommitUnknown do
        begin
          Failure := mfUnknown;
          FailureText := Error.Message;
        end;
        on Error: EMastersConflict do
        begin
          Failure := mfConflict;
          FailureText := Error.Message;
        end;
        on Error: EMastersError do
        begin
          Failure := mfOther;
          FailureText := Error.Message;
        end;
        else
        begin
          Failure := mfOther;
          FailureText := 'Could not use the approved Masters database profile. ' +
            'Check the profile file and the database connection.';
        end;
      end;
    end);
  FWorker.FreeOnTerminate := False;
  FStatus.SimpleText := WaitText;
  FReturnFocus := ActiveControl;
  if FReturnFocus = nil then FReturnFocus := FSearchText;
  UpdateControls;
  FTimer.Enabled := True;
  FWorker.Start;
end;

procedure TMastersForm.CheckRequest(Sender: TObject);
var
  Complete: TProc;
begin
  if (FWorker = nil) or not FWorker.Finished then
    Exit;
  FTimer.Enabled := False;
  FreeAndNil(FWorker);
  Complete := FOnFinished;
  FOnFinished := nil;
  try
    if Assigned(Complete) then
      Complete();
  finally
    UpdateControls;
    // Disabling the controls during the request took the focus away.
    if (FWorker = nil) and (ActiveControl = nil) and (FReturnFocus <> nil) and FReturnFocus.CanFocus then
      ActiveControl := FReturnFocus;
  end;
end;

procedure TMastersForm.ShowFirstPage(Sender: TObject);
begin
  StartSearch(False);
end;

procedure TMastersForm.TabsChanging(Sender: TObject; var AllowChange: Boolean);
begin
  AllowChange := FLoading or ((FWorker = nil) and ConfirmReplace);
end;

procedure TMastersForm.TabsChanged(Sender: TObject);
begin
  if FLoading or (FTabs.TabIndex < 0) then
    Exit;
  SetView(TMasterView(FTabs.TabIndex));
  StartSearch(False);
end;

procedure TMastersForm.CloseQueryHandler(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := (FWorker = nil) and ConfirmReplace;
end;

procedure TMastersForm.FormKeyHandler(Sender: TObject; var Key: Word; Shift: TShiftState);
begin
  if (Key = Ord('S')) and (ssCtrl in Shift) then
  begin
    Key := 0;
    SaveClick(Sender);
  end
  else if Key = VK_RETURN then
  begin
    if ActiveControl = FSearchText then
      FindClick(Sender)
    else if ActiveControl = FProfileSearch then
      FindProfilesClick(Sender)
    else if ActiveControl = FList then
      OpenClick(Sender)
    else
      Exit;
    Key := 0;
  end;
end;

function CountText(Count: Integer; const One, Many: string): string;
begin
  if Count = 0 then Result := 'No matching ' + Many + '.'
  else if Count = 1 then Result := '1 ' + One + ' found.'
  else if Count = PageSize then Result := Format('%d %s shown. There may be more on the next page.', [Count, Many])
  else Result := Format('%d %s found.', [Count, Many]);
end;

procedure TMastersForm.StartSearch(NextPage: Boolean);
var
  View: TMasterView;
  CustomerID: Int64;
  Criteria: TMasterSearch;
  Rows: TArray<TMasterViewRow>;
begin
  if not ScopeReady then
    Exit;
  View := FView;
  CustomerID := FCustomerID;
  Criteria := Default(TMasterSearch);
  Criteria.Term := FSearchText.Text;
  Criteria.IncludeInactive := FCanEdit and FIncludeInactive.Checked;
  if NextPage and (Length(FRows) > 0) then
    Criteria.AfterID := FRows[High(FRows)].State.Key.ID;

  RunRequest('Searching Masters...',
    procedure(Service: IMastersOperations)
    begin
      Rows := SearchMasterView(Service, View, CustomerID, Criteria);
    end,
    procedure
    begin
      if NextPage and (Length(Rows) = 0) then
      begin
        FMoreRows := False;
        FStatus.SimpleText := 'No more matching records.';
        Exit;
      end;
      FLastSearch := Criteria;
      DisplayPage(Rows);
      if View = mvAddresses then
        FStatus.SimpleText := Format('%s   |   %s', [FCustomerName, CountText(Length(Rows), 'address', 'addresses')])
      else
        FStatus.SimpleText := CountText(Length(Rows), 'record', 'records');
    end);
end;

procedure TMastersForm.FindClick(Sender: TObject);
begin
  if FFind.Enabled then
    StartSearch(False);
end;

procedure TMastersForm.NextClick(Sender: TObject);
begin
  if FNext.Enabled then
    StartSearch(True);
end;

// The name is a display aid; without it the editor shows the profile ID.
function FindProfileName(const Service: IMastersOperations; ProfileID: Int64;
  IncludeInactive: Boolean): string;
var
  Criteria: TMasterSearch;
  Rows: TArray<TPackingProfileMaster>;
begin
  Result := '';
  Criteria := Default(TMasterSearch);
  Criteria.AfterID := ProfileID - 1;
  Criteria.IncludeInactive := IncludeInactive;
  try
    Rows := Service.SearchPackingProfiles(Criteria);
  except
    on EMastersError do Exit;
  end;
  if (Length(Rows) <> 0) and (Rows[0].State.Key.ID = ProfileID) then
    Result := Rows[0].Name;
end;

procedure TMastersForm.LoadRecord(RecordID: Int64);
var
  View: TMasterView;
  CustomerID: Int64;
  IncludeInactive, Found: Boolean;
  Row: TMasterViewRow;
  ProfileName: string;
begin
  if not ConfirmReplace then
    Exit;
  View := FView;
  CustomerID := FCustomerID;
  IncludeInactive := FCanEdit;
  RunRequest('Loading the latest saved revision...',
    procedure(Service: IMastersOperations)
    begin
      Found := FindMasterViewRow(Service, View, CustomerID, RecordID, IncludeInactive, Row);
      if Found and (Row.ProfileID <> 0) then
        ProfileName := FindProfileName(Service, Row.ProfileID, IncludeInactive);
    end,
    procedure
    begin
      if not Found then
      begin
        FStatus.SimpleText := 'This record is no longer available. Any unsaved edits are still in the editor.';
        Exit;
      end;
      DisplayEditor(Row, True);
      FSelectedProfileName := ProfileName;
      ShowProfile;
      FStatus.SimpleText := Format('Loaded revision %d.', [Row.State.Key.Revision]);
    end);
end;

procedure TMastersForm.OpenClick(Sender: TObject);
var
  Index: Integer;
begin
  Index := FList.ItemIndex;
  if FOpen.Enabled and (Index >= 0) and (Index < Length(FRows)) then
    LoadRecord(FRows[Index].State.Key.ID);
end;

procedure TMastersForm.AddressesClick(Sender: TObject);
var
  Customer: TMasterViewRow;
begin
  if not FAddresses.Enabled or not ConfirmReplace then
    Exit;
  if FView = mvAddresses then
    SetView(mvCustomers)
  else if (FList.ItemIndex >= 0) and (FList.ItemIndex < Length(FRows)) then
  begin
    Customer := FRows[FList.ItemIndex];
    FCustomerID := Customer.State.Key.ID;
    FCustomerName := Customer.SecondaryText;
    SetView(mvAddresses);
  end;
  StartSearch(False);
end;

procedure TMastersForm.NewClick(Sender: TObject);
var
  Row: TMasterViewRow;
begin
  if not FNew.Visible or not FNew.Enabled or not ConfirmReplace then
    Exit;
  Row := Default(TMasterViewRow);
  Row.State.Active := True;
  if FView = mvProducts then
    Row.UnitName := 'NOS';
  if FView = mvPackingProfiles then
  begin
    Row.UnitsPerRoll := '1';
    Row.RollsPerBox := '1';
  end;
  DisplayEditor(Row, True);
  if FView = mvAddresses then
    FAddressText.SetFocus
  else
    FFields[0].SetFocus;
  FStatus.SimpleText := 'Enter the new record details.';
end;

procedure TMastersForm.ReloadClick(Sender: TObject);
begin
  if FReload.Enabled then
    LoadRecord(FEditor.State.Key.ID);
end;

procedure TMastersForm.SaveClick(Sender: TObject);
var
  Row: TMasterViewRow;
  Saved: TMasterKey;
  View: TMasterView;
  CustomerID: Int64;
  ProfileName: string;
  Criteria: TMasterSearch;
  Rows: TArray<TMasterViewRow>;
  Listed: Boolean;
begin
  if not FSave.Enabled then
    Exit;
  View := FView;
  CustomerID := FCustomerID;
  Row := FEditor;
  ProfileName := FSelectedProfileName;
  Row.State.Active := FActive.Checked;
  Row.PrimaryText := FFields[0].Text;
  Row.SecondaryText := FFields[1].Text;
  Row.UnitName := FFields[2].Text;
  case View of
    mvAddresses: Row.PrimaryText := FAddressText.Text;
    mvPackingProfiles:
      begin
        Row.UnitsPerRoll := FFields[1].Text;
        Row.RollsPerBox := FFields[2].Text;
      end;
  end;

  Criteria := FLastSearch;
  Criteria.AfterID := 0;
  Listed := False;
  RunRequest('Saving master record...',
    procedure(Service: IMastersOperations)
    begin
      Saved := SaveMasterView(Service, View, CustomerID, Row);
      // The save is final here, so a failed refresh must not look like a failed save.
      try
        Rows := SearchMasterView(Service, View, CustomerID, Criteria);
        Listed := True;
      except
        on Exception do Listed := False;
      end;
    end,
    procedure
    var
      Index: Integer;
    begin
      Row.State.Key := Saved;
      if (View = mvProducts) and (Trim(Row.UnitName) = '') then
        Row.UnitName := 'NOS';
      DisplayEditor(Row, True);
      FSelectedProfileName := ProfileName;
      ShowProfile;
      if not Listed then
      begin
        DisplayPage(nil);
        FStatus.SimpleText := 'Saved. The list could not be refreshed; use Find to load it again.';
        Exit;
      end;
      FLastSearch := Criteria;
      DisplayPage(Rows);
      FStatus.SimpleText := 'Saved. This record is not in the list shown; search for it by name.';
      for Index := 0 to High(Rows) do
        if Rows[Index].State.Key.ID = Saved.ID then
        begin
          FList.ItemIndex := Index;
          FStatus.SimpleText := 'Saved.';
        end;
    end, True);
end;

procedure TMastersForm.EditChanged(Sender: TObject);
begin
  if not FLoading and FHasEditor and FCanEdit then
  begin
    FDirty := True;
    UpdateControls;
  end;
end;

procedure TMastersForm.SearchChanged(Sender: TObject);
begin
  if not FLoading then
    UpdateControls;
end;

procedure TMastersForm.StartProfileSearch(NextPage: Boolean);
var
  Criteria: TMasterSearch;
  Rows: TArray<TPackingProfileMaster>;
begin
  Criteria := Default(TMasterSearch);
  Criteria.Term := FProfileSearch.Text;
  if NextPage and (Length(FProfiles) <> 0) then
    Criteria.AfterID := FProfiles[High(FProfiles)].State.Key.ID;
  RunRequest('Finding active packing profiles...',
    procedure(Service: IMastersOperations)
    begin
      Rows := Service.SearchPackingProfiles(Criteria);
    end,
    procedure
    var
      Profile: TPackingProfileMaster;
    begin
      if NextPage and (Length(Rows) = 0) then
      begin
        FMoreProfiles := False;
        FStatus.SimpleText := 'No more matching packing profiles.';
        Exit;
      end;
      FProfiles := Rows;
      FMoreProfiles := Length(Rows) = PageSize;
      FLastProfileTerm := Criteria.Term;
      FLoading := True;
      try
        FProfileChoices.Items.BeginUpdate;
        try
          FProfileChoices.Clear;
          FProfileChoices.Items.Add('No preferred profile');
          for Profile in Rows do
            FProfileChoices.Items.Add(Profile.Name);
          FProfileChoices.ItemIndex := -1;
        finally
          FProfileChoices.Items.EndUpdate;
        end;
      finally
        FLoading := False;
      end;
      FStatus.SimpleText := Format('%d active profiles on this page. Choose a profile from the list.', [Length(Rows)]);
    end);
end;

procedure TMastersForm.FindProfilesClick(Sender: TObject);
begin
  if FFindProfiles.Enabled then
    StartProfileSearch(False);
end;

procedure TMastersForm.NextProfilesClick(Sender: TObject);
begin
  if FNextProfiles.Enabled then
    StartProfileSearch(True);
end;

procedure TMastersForm.ProfileChanged(Sender: TObject);
var
  Index: Integer;
begin
  if FLoading or not FProfileChoices.Enabled then
    Exit;
  Index := FProfileChoices.ItemIndex;
  if Index < 0 then
    Exit;
  if Index = 0 then
  begin
    FEditor.ProfileID := 0;
    FEditor.ProfileActive := False;
    FSelectedProfileName := '';
  end
  else if Index <= Length(FProfiles) then
  begin
    FEditor.ProfileID := FProfiles[Index - 1].State.Key.ID;
    FEditor.ProfileActive := FProfiles[Index - 1].State.Active;
    FSelectedProfileName := FProfiles[Index - 1].Name;
  end;
  ShowProfile;
  EditChanged(Sender);
end;

end.

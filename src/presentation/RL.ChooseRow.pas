unit RL.ChooseRow;

interface

type
  // Runs outside the main thread; returns the text of each row found.
  TRowSearch = reference to function(const Term: string): TArray<string>;

// Shows a list and returns the chosen index, or -1.
function ChooseRow(const Title: string; const Rows: TArray<string>): Integer;
// Searches while the operator types and returns the chosen index, or -1.
// The index refers to the rows of the last search that ran.
function SearchRow(const Title, Prompt: string; const Search: TRowSearch): Integer;
// The same window, which also asks for a quantity.
function SearchRowWithQuantity(const Title, Prompt, QuantityPrompt: string;
  const Search: TRowSearch; out Quantity: Int64): Integer;

implementation

uses
  Winapi.Windows, System.Classes, System.Math, System.SysUtils, System.UITypes, Vcl.Controls, Vcl.Dialogs,
  Vcl.ExtCtrls, Vcl.Forms, Vcl.StdCtrls, RL.Masters;

type
  TRowList = class(TListBox)
  private
    procedure Choose(Sender: TObject);
  end;

  TSearchDialog = class(TForm)
  private
    FSearch: TRowSearch;
    FTerm, FQuantity: TEdit;
    FList: TListBox;
    FStatus: TLabel;
    FChoose: TButton;
    FTimer: TTimer;
    FWorker: TThread;
    FRows: TArray<string>;
    FFailure, FSearched, FAcceptCaption: string;
    FStarted: Boolean;
    FTypedAt: UInt64;
    FQuantityValue: Int64;
    function Px(Value: Integer): Integer;
    function Current: Boolean;
    procedure StartSearch;
    procedure Tick(Sender: TObject);
    procedure TermChanged(Sender: TObject);
    procedure TermKey(Sender: TObject; var Key: Word; Shift: TShiftState);
    procedure ChooseClick(Sender: TObject);
  public
    constructor CreateSearch(const Title, Prompt, QuantityPrompt: string; const Search: TRowSearch);
    destructor Destroy; override;
  end;

const
  SearchPageSize = 100;
  TypingPauseMs = 250;

function OneLine(const Text: string): string;
begin
  Result := StringReplace(AdjustLineBreaks(Text), sLineBreak, ', ', [rfReplaceAll]);
end;

procedure TRowList.Choose(Sender: TObject);
begin
  if ItemIndex >= 0 then GetParentForm(Self).ModalResult := mrOk;
end;

function ChooseRow(const Title: string; const Rows: TArray<string>): Integer;
var
  Dialog: TForm;
  List: TRowList;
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
    MessageDlg('Nothing was found. Try a shorter search, or check in Masters that the record exists and is active.', mtInformation, [mbOK], 0);
    Exit;
  end;
  Dialog := TForm.CreateNew(nil);
  try
    Dialog.Caption := Title;
    Dialog.Position := poMainFormCenter;
    Dialog.Width := Px(640);
    Dialog.Height := Px(420);
    Dialog.BorderStyle := bsSizeable;
    List := TRowList.Create(Dialog);
    List.Parent := Dialog;
    List.Align := alClient;
    for Row in Rows do List.Items.Add(OneLine(Row));
    List.ItemIndex := 0;
    List.OnDblClick := List.Choose;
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

function TSearchDialog.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

constructor TSearchDialog.CreateSearch(const Title, Prompt, QuantityPrompt: string; const Search: TRowSearch);
var
  Top, Bottom: TPanel;
  Cancel: TButton;
  Caption1, Caption2: TLabel;
begin
  inherited CreateNew(nil);
  FSearch := Search;
  Caption := Title;
  Position := poMainFormCenter;
  Width := Min(Px(700), Screen.WorkAreaWidth);
  Height := Min(Px(460), Screen.WorkAreaHeight);
  Constraints.MinWidth := Px(480);
  Constraints.MinHeight := Px(300);
  Top := TPanel.Create(Self);
  Top.Parent := Self;
  Top.Align := alTop;
  Top.Height := Px(62);
  Top.BevelOuter := bvNone;
  Caption1 := TLabel.Create(Self);
  Caption1.Parent := Top;
  Caption1.Caption := Prompt;
  Caption1.SetBounds(Px(12), Px(8), Px(400), Px(20));
  FTerm := TEdit.Create(Self);
  FTerm.Parent := Top;
  FTerm.SetBounds(Px(12), Px(28), Top.ClientWidth - Px(24), Px(26));
  FTerm.Anchors := [akLeft, akTop, akRight];
  FTerm.MaxLength := 100;
  FTerm.OnChange := TermChanged;
  FTerm.OnKeyDown := TermKey;
  Caption1.FocusControl := FTerm;
  Bottom := TPanel.Create(Self);
  Bottom.Parent := Self;
  Bottom.Align := alBottom;
  Bottom.Height := Px(72);
  Bottom.BevelOuter := bvNone;
  FStatus := TLabel.Create(Self);
  FStatus.Parent := Bottom;
  FStatus.ShowAccelChar := False;
  FStatus.SetBounds(Px(12), Px(8), Px(660), Px(20));
  if QuantityPrompt <> '' then
  begin
    Caption2 := TLabel.Create(Self);
    Caption2.Parent := Bottom;
    Caption2.Caption := QuantityPrompt;
    Caption2.SetBounds(Px(12), Px(41), Px(100), Px(20));
    FQuantity := TEdit.Create(Self);
    FQuantity.Parent := Bottom;
    FQuantity.SetBounds(Px(118), Px(37), Px(110), Px(26));
    FQuantity.MaxLength := 18;
    Caption2.FocusControl := FQuantity;
  end;
  FChoose := TButton.Create(Self);
  FChoose.Parent := Bottom;
  FChoose.SetBounds(Bottom.ClientWidth - Px(224), Px(36), Px(100), Px(28));
  FChoose.Anchors := [akTop, akRight];
  FAcceptCaption := 'Choose';
  if QuantityPrompt <> '' then FAcceptCaption := 'Add';
  FChoose.Caption := FAcceptCaption;
  FChoose.Default := True;
  FChoose.OnClick := ChooseClick;
  Cancel := TButton.Create(Self);
  Cancel.Parent := Bottom;
  Cancel.SetBounds(Bottom.ClientWidth - Px(112), Px(36), Px(100), Px(28));
  Cancel.Anchors := [akTop, akRight];
  Cancel.Caption := 'Cancel';
  Cancel.ModalResult := mrCancel;
  Cancel.Cancel := True;
  FList := TListBox.Create(Self);
  FList.Parent := Self;
  FList.Align := alClient;
  FList.TabStop := True;
  FList.OnDblClick := ChooseClick;
  Top.TabOrder := 0;
  FList.TabOrder := 1;
  Bottom.TabOrder := 2;
  ActiveControl := FTerm;
  FTimer := TTimer.Create(Self);
  FTimer.Interval := 50;
  FTimer.OnTimer := Tick;
  StartSearch;
end;

destructor TSearchDialog.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  inherited;
end;

function TSearchDialog.Current: Boolean;
begin
  Result := (FWorker = nil) and FStarted and (FSearched = Trim(FTerm.Text));
end;

procedure TSearchDialog.StartSearch;
var
  Term: string;
begin
  if FWorker <> nil then Exit;
  FStarted := True;
  FSearched := Trim(FTerm.Text);
  Term := FSearched;
  FFailure := '';
  FRows := nil;
  FChoose.Enabled := False;
  FStatus.Caption := 'Searching...';
  FWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        FRows := FSearch(Term);
      except
        on E: EMastersError do FFailure := E.Message;
        else FFailure := 'The search did not work. Check the database connection and try again.';
      end;
    end);
  FWorker.FreeOnTerminate := False;
  FWorker.Start;
end;

procedure TSearchDialog.Tick(Sender: TObject);
var
  Row: string;
begin
  if FWorker <> nil then
  begin
    if not FWorker.Finished then Exit;
    FreeAndNil(FWorker);
    if Current then
    begin
      FList.Items.BeginUpdate;
      try
        FList.Clear;
        for Row in FRows do FList.Items.Add(OneLine(Row));
        if FList.Count > 0 then FList.ItemIndex := 0;
      finally
        FList.Items.EndUpdate;
      end;
      FChoose.Enabled := (FList.Count > 0) or (FFailure <> '');
      if FFailure <> '' then FChoose.Caption := 'Try again' else FChoose.Caption := FAcceptCaption;
      if FFailure <> '' then FStatus.Caption := FFailure
      else if FList.Count = 0 then
        FStatus.Caption := 'Nothing found. Check the spelling, or check in Masters that it exists and is active.'
      else if FList.Count >= SearchPageSize then
        FStatus.Caption := 'Only the first ' + IntToStr(FList.Count) + ' are shown. Type more to find the right one.'
      else if FList.Count = 1 then FStatus.Caption := '1 found.'
      else FStatus.Caption := IntToStr(FList.Count) + ' found.';
    end;
  end;
  if (FSearched <> Trim(FTerm.Text)) and (GetTickCount64 - FTypedAt >= TypingPauseMs) then StartSearch;
end;

procedure TSearchDialog.TermChanged(Sender: TObject);
begin
  FTypedAt := GetTickCount64;
  // The rows on screen do not belong to the new text.
  if Current then Exit;
  FChoose.Enabled := False;
  FStatus.Caption := 'Searching...';
end;

procedure TSearchDialog.TermKey(Sender: TObject; var Key: Word; Shift: TShiftState);
var
  Step: Integer;
begin
  case Key of
    VK_DOWN: Step := 1;
    VK_UP: Step := -1;
    VK_NEXT: Step := 10;
    VK_PRIOR: Step := -10;
  else
    Exit;
  end;
  Key := 0;
  if FList.Count > 0 then FList.ItemIndex := EnsureRange(FList.ItemIndex + Step, 0, FList.Count - 1);
end;

procedure TSearchDialog.ChooseClick(Sender: TObject);
begin
  if not Current then Exit;
  if FFailure <> '' then
  begin
    StartSearch;
    Exit;
  end;
  if FList.ItemIndex < 0 then Exit;
  if (FQuantity <> nil) and
     (not TryStrToInt64(Trim(FQuantity.Text), FQuantityValue) or (FQuantityValue <= 0)) then
  begin
    if Trim(FQuantity.Text) = '' then FStatus.Caption := 'Now enter the quantity.'
    else FStatus.Caption := 'The quantity must be a whole number above zero.';
    ActiveControl := FQuantity;
    FQuantity.SelectAll;
    Exit;
  end;
  ModalResult := mrOk;
end;

function RunSearch(const Title, Prompt, QuantityPrompt: string; const Search: TRowSearch;
  out Quantity: Int64): Integer;
var
  Dialog: TSearchDialog;
begin
  Result := -1;
  Quantity := 0;
  Dialog := TSearchDialog.CreateSearch(Title, Prompt, QuantityPrompt, Search);
  try
    if Dialog.ShowModal <> mrOk then Exit;
    Result := Dialog.FList.ItemIndex;
    Quantity := Dialog.FQuantityValue;
  finally
    Dialog.Free;
  end;
end;

function SearchRow(const Title, Prompt: string; const Search: TRowSearch): Integer;
var
  Quantity: Int64;
begin
  Result := RunSearch(Title, Prompt, '', Search, Quantity);
end;

function SearchRowWithQuantity(const Title, Prompt, QuantityPrompt: string;
  const Search: TRowSearch; out Quantity: Int64): Integer;
begin
  Result := RunSearch(Title, Prompt, QuantityPrompt, Search, Quantity);
end;

end.

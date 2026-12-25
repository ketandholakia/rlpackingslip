unit RL.PackingDialogs;

interface

uses
  RL.PackingPlanner;

// Both windows show the resulting boxes before anything is changed.
// SuggestedUnits and SuggestedRolls may be 0. Partial is True only when the
// operator ticked the partial-roll confirmation.
function AskUniformPacking(const Item: string; ItemQuantity, SuggestedUnits, SuggestedRolls: Int64;
  Replaces: Boolean; const Limits: TPackingLimits; out UnitsPerRoll, RollsPerBox: Int64;
  out Partial: Boolean): Boolean;
function EditPackingByHand(const Item: string; ItemQuantity: Int64; const Limits: TPackingLimits;
  var Boxes: TArray<TPackingBox>; out Partial: Boolean): Boolean;

implementation

uses
  Winapi.Windows, System.Classes, System.Math, System.SysUtils, System.UITypes, Vcl.Controls, Vcl.ExtCtrls, Vcl.Forms,
  Vcl.Grids, Vcl.StdCtrls;

type
  TPackingDialog = class(TForm)
  private
    FLimits: TPackingLimits;
    FItemQuantity: Int64;
    FFooter: TPanel;
    FResult: TLabel;
    FPartial: TCheckBox;
    FAccept: TButton;
    function Px(Value: Integer): Integer;
  public
    constructor CreateDialog(const Title: string; ItemQuantity: Int64; const Limits: TPackingLimits;
      const AcceptCaption: string; DialogWidth, DialogHeight, FooterHeight: Integer);
  end;

  TUniformDialog = class(TPackingDialog)
  private
    FUnitsEdit, FRollsEdit: TEdit;
    FUnits, FRolls: Int64;
    procedure Changed(Sender: TObject);
  end;

  THandDialog = class(TPackingDialog)
  private
    FGrid: TStringGrid;
    FBoxes: TArray<TPackingBox>;
    procedure CellEdited(Sender: TObject; ACol, ARow: Integer; const Value: string);
    procedure CellSelected(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
    procedure GridKey(Sender: TObject; var Key: Char);
    procedure GridMouse(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
    procedure TogglePartial(Row: Integer);
    procedure RemoveClick(Sender: TObject);
    procedure PartialClick(Sender: TObject);
    procedure Check;
  end;

const
  ColBox = 0;
  ColRolls = 1;
  ColUnits = 2;
  ColPartial = 3;
  ColNote = 4;
  SpareRows = 12;

function TPackingDialog.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

constructor TPackingDialog.CreateDialog(const Title: string; ItemQuantity: Int64; const Limits: TPackingLimits;
  const AcceptCaption: string; DialogWidth, DialogHeight, FooterHeight: Integer);
var
  Cancel: TButton;
begin
  inherited CreateNew(nil);
  FItemQuantity := ItemQuantity;
  FLimits := Limits;
  Caption := Title;
  Position := poMainFormCenter;
  Width := Min(Px(DialogWidth), Screen.WorkAreaWidth);
  Height := Min(Px(DialogHeight), Screen.WorkAreaHeight);
  FFooter := TPanel.Create(Self);
  FFooter.Parent := Self;
  FFooter.Align := alBottom;
  FFooter.Height := Px(FooterHeight);
  FFooter.BevelOuter := bvNone;
  FResult := TLabel.Create(Self);
  FResult.Parent := FFooter;
  FResult.AutoSize := False;
  FResult.WordWrap := True;
  FResult.ShowAccelChar := False;
  FResult.SetBounds(Px(12), Px(8), FFooter.ClientWidth - Px(24), Px(FooterHeight - 78));
  FResult.Anchors := [akLeft, akTop, akRight];
  FPartial := TCheckBox.Create(Self);
  FPartial.Parent := FFooter;
  FPartial.SetBounds(Px(12), Px(FooterHeight - 66), FFooter.ClientWidth - Px(24), Px(22));
  FPartial.Anchors := [akLeft, akTop, akRight];
  FPartial.Visible := False;
  FAccept := TButton.Create(Self);
  FAccept.Parent := FFooter;
  FAccept.SetBounds(FFooter.ClientWidth - Px(264), Px(FooterHeight - 38), Px(140), Px(28));
  FAccept.Anchors := [akTop, akRight];
  FAccept.Caption := AcceptCaption;
  FAccept.ModalResult := mrOk;
  FAccept.Default := True;
  FAccept.Enabled := False;
  Cancel := TButton.Create(Self);
  Cancel.Parent := FFooter;
  Cancel.SetBounds(FFooter.ClientWidth - Px(112), Px(FooterHeight - 38), Px(100), Px(28));
  Cancel.Anchors := [akTop, akRight];
  Cancel.Caption := 'Cancel';
  Cancel.ModalResult := mrCancel;
  Cancel.Cancel := True;
end;

procedure TUniformDialog.Changed(Sender: TObject);
var
  Boxes: TArray<TPackingBox>;
  Leftover: Int64;
begin
  if Sender <> FPartial then FPartial.Checked := False;
  FAccept.Enabled := False;
  if not TryStrToInt64(Trim(FUnitsEdit.Text), FUnits) or (FUnits <= 0) or
     not TryStrToInt64(Trim(FRollsEdit.Text), FRolls) or (FRolls <= 0) then
  begin
    FPartial.Visible := False;
    FResult.Caption := 'Enter both numbers to see the boxes.';
    Exit;
  end;
  try
    Boxes := PlanUniformPacking(FItemQuantity, FUnits, FRolls, FLimits, True);
  except
    on E: EPackingValidation do
    begin
      FPartial.Visible := False;
      FResult.Caption := E.Message;
      Exit;
    end;
  end;
  if Length(Boxes) = 1 then
    FResult.Caption := '1 box: ' + FormatPackingText(Boxes[0])
  else if FormatPackingText(Boxes[0]) = FormatPackingText(Boxes[High(Boxes)]) then
    FResult.Caption := Format('%d boxes, each %s', [Length(Boxes), FormatPackingText(Boxes[0])])
  else if Length(Boxes) = 2 then
    FResult.Caption := Format('2 boxes' + sLineBreak + 'Box 1: %s' + sLineBreak + 'Box 2: %s',
      [FormatPackingText(Boxes[0]), FormatPackingText(Boxes[1])])
  else
    FResult.Caption := Format('%d boxes' + sLineBreak + 'Boxes 1 to %d: %s each' + sLineBreak + 'Box %d: %s',
      [Length(Boxes), High(Boxes), FormatPackingText(Boxes[0]), Length(Boxes), FormatPackingText(Boxes[High(Boxes)])]);
  Leftover := FItemQuantity mod FUnits;
  FPartial.Visible := Leftover <> 0;
  if Leftover <> 0 then
    FPartial.Caption := Format('The last roll will hold only %d instead of %d. That is right.', [Leftover, FUnits]);
  FAccept.Enabled := (Leftover = 0) or FPartial.Checked;
end;

function AskUniformPacking(const Item: string; ItemQuantity, SuggestedUnits, SuggestedRolls: Int64;
  Replaces: Boolean; const Limits: TPackingLimits; out UnitsPerRoll, RollsPerBox: Int64;
  out Partial: Boolean): Boolean;
var
  Dialog: TUniformDialog;
  AcceptCaption: string;

  function AddNumber(const Prompt: string; Y: Integer; Suggested: Int64): TEdit;
  var
    Prompter: TLabel;
  begin
    Prompter := TLabel.Create(Dialog);
    Prompter.Parent := Dialog;
    Prompter.Caption := Prompt;
    Prompter.SetBounds(Dialog.Px(12), Dialog.Px(Y + 4), Dialog.Px(150), Dialog.Px(20));
    Result := TEdit.Create(Dialog);
    Result.Parent := Dialog;
    Result.SetBounds(Dialog.Px(170), Dialog.Px(Y), Dialog.Px(110), Dialog.Px(26));
    Result.MaxLength := 18;
    if Suggested > 0 then Result.Text := IntToStr(Suggested);
    Prompter.FocusControl := Result;
  end;

begin
  AcceptCaption := 'Pack';
  if Replaces then AcceptCaption := 'Replace packing';
  Dialog := TUniformDialog.CreateDialog('Pack automatically - ' + Item, ItemQuantity, Limits,
    AcceptCaption, 520, 274, 138);
  try
    Dialog.BorderStyle := bsDialog;
    Dialog.FUnitsEdit := AddNumber('Units on one roll', 16, SuggestedUnits);
    Dialog.FRollsEdit := AddNumber('Rolls in a full box', 52, SuggestedRolls);
    Dialog.FUnitsEdit.TabOrder := 0;
    Dialog.FRollsEdit.TabOrder := 1;
    Dialog.FUnitsEdit.OnChange := Dialog.Changed;
    Dialog.FRollsEdit.OnChange := Dialog.Changed;
    Dialog.FPartial.OnClick := Dialog.Changed;
    Dialog.ActiveControl := Dialog.FUnitsEdit;
    Dialog.Changed(nil);
    Result := Dialog.ShowModal = mrOk;
    UnitsPerRoll := Dialog.FUnits;
    RollsPerBox := Dialog.FRolls;
    Partial := Result and Dialog.FPartial.Visible and Dialog.FPartial.Checked;
  finally
    Dialog.Free;
  end;
end;

procedure THandDialog.Check;
var
  Rows: TArray<TPackingRow>;
  Box: TPackingBox;
  Component: TPackingComponent;
  Index: Integer;
  PackedTotal: Int64;
  HasPartial: Boolean;
begin
  FAccept.Enabled := False;
  SetLength(Rows, FGrid.RowCount - 1);
  for Index := 0 to High(Rows) do
  begin
    Rows[Index].Box := FGrid.Cells[ColBox, Index + 1];
    Rows[Index].Rolls := FGrid.Cells[ColRolls, Index + 1];
    Rows[Index].Units := FGrid.Cells[ColUnits, Index + 1];
    Rows[Index].Partial := FGrid.Cells[ColPartial, Index + 1] <> '';
    Rows[Index].Description := FGrid.Cells[ColNote, Index + 1];
  end;
  HasPartial := False;
  try
    FBoxes := ReadPackingRows(Rows, FLimits, PackedTotal);
    for Box in FBoxes do
      for Component in Box.Components do HasPartial := HasPartial or Component.IsPartialRoll;
    if PackedTotal < FItemQuantity then
      FResult.Caption := Format('%d of %d packed. %d still to pack.', [PackedTotal, FItemQuantity, FItemQuantity - PackedTotal])
    else if PackedTotal > FItemQuantity then
      FResult.Caption := Format('%d packed, but the item is only %d. Take out %d.',
        [PackedTotal, FItemQuantity, PackedTotal - FItemQuantity])
    else
    begin
      ValidateItemPacking(FItemQuantity, FBoxes, FLimits, True);
      if Length(FBoxes) = 1 then FResult.Caption := Format('All %d packed in 1 box.', [FItemQuantity])
      else FResult.Caption := Format('All %d packed in %d boxes.', [FItemQuantity, Length(FBoxes)]);
      FAccept.Enabled := not HasPartial or FPartial.Checked;
    end;
  except
    on E: EPackingValidation do FResult.Caption := E.Message;
  end;
  FPartial.Visible := HasPartial;
end;

procedure THandDialog.CellEdited(Sender: TObject; ACol, ARow: Integer; const Value: string);
var
  Row, Previous: Integer;
begin
  if (Value <> '') and (ACol <> ColBox) and (Trim(FGrid.Cells[ColBox, ARow]) = '') then
  begin
    // Offer the box after the nearest one above.
    Row := ARow - 1;
    while (Row > 0) and (Trim(FGrid.Cells[ColBox, Row]) = '') do Dec(Row);
    Previous := 0;
    if Row > 0 then Previous := StrToIntDef(Trim(FGrid.Cells[ColBox, Row]), -1);
    if (Previous >= 0) and (Previous < MaxInt) then FGrid.Cells[ColBox, ARow] := IntToStr(Previous + 1);
  end;
  FPartial.Checked := False;
  Check;
end;

procedure THandDialog.CellSelected(Sender: TObject; ACol, ARow: Integer; var CanSelect: Boolean);
begin
  if ARow = FGrid.RowCount - 1 then FGrid.RowCount := FGrid.RowCount + SpareRows;
  if ACol = ColPartial then FGrid.Options := FGrid.Options - [goEditing]
  else FGrid.Options := FGrid.Options + [goEditing];
end;

procedure THandDialog.TogglePartial(Row: Integer);
begin
  if (Row < 1) or ((FGrid.Cells[ColPartial, Row] = '') and (Trim(FGrid.Cells[ColRolls, Row]) = '')) then Exit;
  if FGrid.Cells[ColPartial, Row] = '' then FGrid.Cells[ColPartial, Row] := 'Yes'
  else FGrid.Cells[ColPartial, Row] := '';
  FPartial.Checked := False;
  Check;
end;

procedure THandDialog.GridKey(Sender: TObject; var Key: Char);
begin
  if (FGrid.Col <> ColPartial) or (Key <> ' ') then Exit;
  Key := #0;
  TogglePartial(FGrid.Row);
end;

procedure THandDialog.GridMouse(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: Integer);
var
  ACol, ARow: Integer;
begin
  FGrid.MouseToCell(X, Y, ACol, ARow);
  if (Button = mbLeft) and (ACol = ColPartial) then TogglePartial(ARow);
end;

procedure THandDialog.PartialClick(Sender: TObject);
begin
  Check;
end;

procedure THandDialog.RemoveClick(Sender: TObject);
var
  Column, Row, Removed, Number: Integer;
  Shared: Boolean;
begin
  Removed := StrToIntDef(Trim(FGrid.Cells[ColBox, FGrid.Row]), 0);
  for Row := FGrid.Row to FGrid.RowCount - 2 do
    for Column := ColBox to ColNote do FGrid.Cells[Column, Row] := FGrid.Cells[Column, Row + 1];
  for Column := ColBox to ColNote do FGrid.Cells[Column, FGrid.RowCount - 1] := '';
  Shared := False;
  for Row := 1 to FGrid.RowCount - 1 do
    Shared := Shared or (StrToIntDef(Trim(FGrid.Cells[ColBox, Row]), 0) = Removed);
  // Close the gap when the last row of a box went.
  if (Removed > 0) and not Shared then
    for Row := 1 to FGrid.RowCount - 1 do
    begin
      Number := StrToIntDef(Trim(FGrid.Cells[ColBox, Row]), 0);
      if Number > Removed then FGrid.Cells[ColBox, Row] := IntToStr(Number - 1);
    end;
  FPartial.Checked := False;
  Check;
end;

function EditPackingByHand(const Item: string; ItemQuantity: Int64; const Limits: TPackingLimits;
  var Boxes: TArray<TPackingBox>; out Partial: Boolean): Boolean;
const
  Titles: array[ColBox..ColNote] of string = ('Box', 'Rolls', 'Units on a roll', 'Partial roll', 'Note');
  Widths: array[ColBox..ColNote] of Integer = (60, 80, 120, 100, 210);
var
  Dialog: THandDialog;
  Help: TLabel;
  Remove: TButton;
  Column, Row, Count: Integer;
  Box: TPackingBox;
  Component: TPackingComponent;
begin
  Dialog := THandDialog.CreateDialog('Pack by hand - ' + Item, ItemQuantity, Limits, 'Use these boxes', 640, 480, 104);
  try
    Dialog.Constraints.MinWidth := Dialog.Px(520);
    Dialog.Constraints.MinHeight := Dialog.Px(320);
    Help := TLabel.Create(Dialog);
    Help.Parent := Dialog;
    Help.AlignWithMargins := True;
    Help.Align := alTop;
    Help.WordWrap := True;
    Help.Caption := 'One row for each box. If a box holds rolls of different sizes, use another row with the same ' +
      'box number. Click under Partial roll to mark a roll that is not full.';
    Dialog.FGrid := TStringGrid.Create(Dialog);
    Dialog.FGrid.Parent := Dialog;
    Dialog.FGrid.Align := alClient;
    Dialog.FGrid.FixedCols := 0;
    Dialog.FGrid.ColCount := Length(Titles);
    Dialog.FGrid.DefaultRowHeight := Dialog.Px(24);
    Count := 0;
    for Box in Boxes do Inc(Count, Length(Box.Components));
    Dialog.FGrid.RowCount := 1 + Count + SpareRows;
    Dialog.FGrid.Options := Dialog.FGrid.Options + [goEditing, goAlwaysShowEditor, goTabs] - [goRangeSelect];
    for Column := ColBox to ColNote do
    begin
      Dialog.FGrid.Cells[Column, 0] := Titles[Column];
      Dialog.FGrid.ColWidths[Column] := Dialog.Px(Widths[Column]);
    end;
    Row := 0;
    for Box in Boxes do
      for Component in Box.Components do
      begin
        Inc(Row);
        Dialog.FGrid.Cells[ColBox, Row] := IntToStr(Box.Number);
        Dialog.FGrid.Cells[ColRolls, Row] := IntToStr(Component.RollCount);
        Dialog.FGrid.Cells[ColUnits, Row] := IntToStr(Component.UnitsPerRoll);
        if Component.IsPartialRoll then Dialog.FGrid.Cells[ColPartial, Row] := 'Yes';
        Dialog.FGrid.Cells[ColNote, Row] := Component.Description;
      end;
    Dialog.FGrid.Col := ColRolls;
    Dialog.FGrid.OnSetEditText := Dialog.CellEdited;
    Dialog.FGrid.OnSelectCell := Dialog.CellSelected;
    Dialog.FGrid.OnKeyPress := Dialog.GridKey;
    Dialog.FGrid.OnMouseUp := Dialog.GridMouse;
    Remove := TButton.Create(Dialog);
    Remove.Parent := Dialog.FFooter;
    Remove.SetBounds(Dialog.Px(12), Dialog.Px(66), Dialog.Px(110), Dialog.Px(28));
    Remove.Caption := '&Remove row';
    Remove.OnClick := Dialog.RemoveClick;
    Dialog.FPartial.Caption := 'The rolls marked as partial are right.';
    Dialog.FPartial.OnClick := Dialog.PartialClick;
    Dialog.FGrid.TabOrder := 0;
    Dialog.ActiveControl := Dialog.FGrid;
    Dialog.Check;
    Result := Dialog.ShowModal = mrOk;
    Partial := Result and Dialog.FPartial.Visible and Dialog.FPartial.Checked;
    if Result then Boxes := Dialog.FBoxes;
  finally
    Dialog.Free;
  end;
end;

end.

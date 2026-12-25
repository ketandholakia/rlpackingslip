unit RL.PackingPlanner;

interface

uses
  System.SysUtils;

type
  EPackingValidation = class(Exception);
  EPartialRollConfirmationRequired = class(EPackingValidation);

  TPackingLimits = record
    MaxItemQuantity: Int64;
    MaxBoxesPerItem: Integer;
    MaxComponentsPerBox: Integer;
  end;

  TPackingComponent = record
    RollCount: Int64;
    UnitsPerRoll: Int64;
    Description: string;
    IsPartialRoll: Boolean;
  end;

  TPackingBox = record
    Number: Integer;
    Quantity: Int64;
    Components: TArray<TPackingComponent>;
  end;

  // One typed row of a packing plan. Rows with the same box number share a box.
  TPackingRow = record
    Box, Rolls, Units, Description: string;
    Partial: Boolean;
  end;

// Call once for each dispatch item, including repeated products.
function PlanUniformPacking(ItemQuantity, UnitsPerRoll, RollsPerFullBox: Int64;
  const Limits: TPackingLimits; PartialRollConfirmed: Boolean): TArray<TPackingBox>;
procedure ValidateItemPacking(ItemQuantity: Int64; const Boxes: TArray<TPackingBox>;
  const Limits: TPackingLimits; PartialRollConfirmed: Boolean);
// Empty rows are skipped. The result still needs ValidateItemPacking.
function ReadPackingRows(const Rows: TArray<TPackingRow>; const Limits: TPackingLimits;
  out PackedQuantity: Int64): TArray<TPackingBox>;
function ClonePackingBoxes(const Boxes: TArray<TPackingBox>): TArray<TPackingBox>;
function FormatBoxNumber(Number: Integer): string;
// Format a box after ValidateItemPacking has accepted the complete plan.
function FormatPackingText(const Box: TPackingBox): string;

implementation

function ClonePackingBoxes(const Boxes: TArray<TPackingBox>): TArray<TPackingBox>;
var
  Index: Integer;
begin
  Result := Copy(Boxes);
  for Index := 0 to High(Boxes) do
    Result[Index].Components := Copy(Boxes[Index].Components);
end;

procedure ValidateQuantityAndLimits(ItemQuantity: Int64; const Limits: TPackingLimits);
begin
  if (Limits.MaxItemQuantity <= 0) or (Limits.MaxBoxesPerItem <= 0) or
     (Limits.MaxComponentsPerBox <= 0) then
    raise EPackingValidation.Create('Packing limits must be positive.');
  if (ItemQuantity <= 0) or (ItemQuantity > Limits.MaxItemQuantity) then
    raise EPackingValidation.Create('Item quantity is outside the packing limit.');
end;

function CheckedProduct(Count, Units: Int64): Int64;
begin
  if (Count <= 0) or (Units <= 0) then
    raise EPackingValidation.Create('Roll count and units per roll must be positive.');
  if Count > High(Int64) div Units then
    raise EPackingValidation.Create('Packing quantity exceeds the Int64 range.');
  Result := Count * Units;
end;

function CheckedAdd(Total, Quantity: Int64): Int64;
begin
  if Total > High(Int64) - Quantity then
    raise EPackingValidation.Create('Packing total exceeds the Int64 range.');
  Result := Total + Quantity;
end;

procedure RequirePartialConfirmation(Confirmed: Boolean);
begin
  if not Confirmed then
    raise EPartialRollConfirmationRequired.Create('Confirm the partial roll for this packing plan.');
end;

procedure SetUniformBox(var Box: TPackingBox; Number: Integer;
  Quantity, FullRolls, UnitsPerRoll, PartialUnits: Int64);
var
  Count, PartialIndex: Integer;
begin
  Box.Number := Number;
  Box.Quantity := Quantity;
  Count := Ord(FullRolls > 0) + Ord(PartialUnits > 0);
  SetLength(Box.Components, Count);
  if FullRolls > 0 then
  begin
    Box.Components[0].RollCount := FullRolls;
    Box.Components[0].UnitsPerRoll := UnitsPerRoll;
  end;
  if PartialUnits > 0 then
  begin
    PartialIndex := Count - 1;
    Box.Components[PartialIndex].RollCount := 1;
    Box.Components[PartialIndex].UnitsPerRoll := PartialUnits;
    Box.Components[PartialIndex].IsPartialRoll := True;
  end;
end;

function PlanUniformPacking(ItemQuantity, UnitsPerRoll, RollsPerFullBox: Int64;
  const Limits: TPackingLimits; PartialRollConfirmed: Boolean): TArray<TPackingBox>;
var
  Capacity, FullBoxes, Remainder, BoxCount, RemainingFullRolls, PartialUnits: Int64;
  Index: Integer;
begin
  ValidateQuantityAndLimits(ItemQuantity, Limits);
  Capacity := CheckedProduct(RollsPerFullBox, UnitsPerRoll);
  FullBoxes := ItemQuantity div Capacity;
  Remainder := ItemQuantity mod Capacity;
  // A remainder implies FullBoxes is strictly less than ItemQuantity.
  BoxCount := FullBoxes + Ord(Remainder > 0);
  if BoxCount > Limits.MaxBoxesPerItem then
    raise EPackingValidation.Create('The plan exceeds the maximum boxes per item.');
  RemainingFullRolls := Remainder div UnitsPerRoll;
  PartialUnits := Remainder mod UnitsPerRoll;
  if Ord(RemainingFullRolls > 0) + Ord(PartialUnits > 0) > Limits.MaxComponentsPerBox then
    raise EPackingValidation.Create('The last box exceeds the maximum components per box.');
  if PartialUnits > 0 then
    RequirePartialConfirmation(PartialRollConfirmed);

  SetLength(Result, Integer(BoxCount));
  for Index := 0 to Integer(FullBoxes) - 1 do
    SetUniformBox(Result[Index], Index + 1, Capacity, RollsPerFullBox, UnitsPerRoll, 0);
  if Remainder > 0 then
    SetUniformBox(Result[Integer(FullBoxes)], Integer(BoxCount), Remainder,
      RemainingFullRolls, UnitsPerRoll, PartialUnits);
end;

procedure ValidateItemPacking(ItemQuantity: Int64; const Boxes: TArray<TPackingBox>;
  const Limits: TPackingLimits; PartialRollConfirmed: Boolean);
var
  Index: Integer;
  Box: TPackingBox;
  Component: TPackingComponent;
  BoxTotal, ItemTotal: Int64;
begin
  ValidateQuantityAndLimits(ItemQuantity, Limits);
  if (Length(Boxes) = 0) or (Length(Boxes) > Limits.MaxBoxesPerItem) then
    raise EPackingValidation.Create('The item has an invalid number of boxes.');

  ItemTotal := 0;
  for Index := 0 to High(Boxes) do
  begin
    Box := Boxes[Index];
    if Box.Number <> Index + 1 then
      raise EPackingValidation.Create('Box numbers must be contiguous, unique and ordered for the item.');
    if Box.Quantity <= 0 then
      raise EPackingValidation.Create('Box quantity must be positive.');
    if (Length(Box.Components) = 0) or (Length(Box.Components) > Limits.MaxComponentsPerBox) then
      raise EPackingValidation.Create('The box has an invalid number of packing components.');

    BoxTotal := 0;
    for Component in Box.Components do
    begin
      BoxTotal := CheckedAdd(BoxTotal, CheckedProduct(Component.RollCount, Component.UnitsPerRoll));
      if Component.IsPartialRoll then
      begin
        if Component.RollCount <> 1 then
          raise EPackingValidation.Create('A partial roll component must describe one roll.');
        RequirePartialConfirmation(PartialRollConfirmed);
      end;
    end;
    if BoxTotal <> Box.Quantity then
      raise EPackingValidation.Create('Packing components do not equal the box quantity.');
    ItemTotal := CheckedAdd(ItemTotal, BoxTotal);
  end;
  if ItemTotal <> ItemQuantity then
    raise EPackingValidation.Create('Box quantities do not equal the item quantity.');
end;

function ReadPackingRows(const Rows: TArray<TPackingRow>; const Limits: TPackingLimits;
  out PackedQuantity: Int64): TArray<TPackingBox>;
var
  Row: TPackingRow;
  Component: TPackingComponent;
  Index, BoxNumber, Last, Next: Integer;
  Quantity: Int64;

  procedure Fail(const Problem: string);
  begin
    raise EPackingValidation.CreateFmt('Row %d: %s', [Index + 1, Problem]);
  end;

begin
  Result := nil;
  PackedQuantity := 0;
  for Index := 0 to High(Rows) do
  begin
    Row := Rows[Index];
    if Trim(Row.Box + Row.Rolls + Row.Units + Row.Description) = '' then Continue;
    Component := Default(TPackingComponent);
    if not TryStrToInt(Trim(Row.Box), BoxNumber) or (BoxNumber <= 0) then Fail('enter the box number.');
    if not TryStrToInt64(Trim(Row.Rolls), Component.RollCount) or (Component.RollCount <= 0) then
      Fail('enter how many rolls.');
    if not TryStrToInt64(Trim(Row.Units), Component.UnitsPerRoll) or (Component.UnitsPerRoll <= 0) then
      Fail('enter the units on a roll.');
    if Row.Partial and (Component.RollCount <> 1) then Fail('a partial roll needs a row of its own, with 1 roll.');
    Last := Length(Result);
    if (BoxNumber <> Last + 1) and ((Last = 0) or (BoxNumber <> Last)) then
      if Last = 0 then Fail('start with box 1.')
      else Fail(Format('the box number must be %d or %d.', [Last, Last + 1]));
    if BoxNumber > Limits.MaxBoxesPerItem then
      Fail(Format('an item can have at most %d boxes.', [Limits.MaxBoxesPerItem]));
    Component.Description := Trim(Row.Description);
    Component.IsPartialRoll := Row.Partial;
    Quantity := CheckedProduct(Component.RollCount, Component.UnitsPerRoll);
    PackedQuantity := CheckedAdd(PackedQuantity, Quantity);
    if BoxNumber > Last then
    begin
      SetLength(Result, BoxNumber);
      Result[BoxNumber - 1].Number := BoxNumber;
    end;
    Next := Length(Result[BoxNumber - 1].Components);
    if Next >= Limits.MaxComponentsPerBox then
      Fail(Format('a box can have at most %d rows.', [Limits.MaxComponentsPerBox]));
    SetLength(Result[BoxNumber - 1].Components, Next + 1);
    Result[BoxNumber - 1].Components[Next] := Component;
    Result[BoxNumber - 1].Quantity := Result[BoxNumber - 1].Quantity + Quantity;
  end;
end;

function FormatBoxNumber(Number: Integer): string;
begin
  if Number <= 0 then
    raise EPackingValidation.Create('Box number must be positive.');
  Result := IntToStr(Number);
  if Number < 10 then
    Result := '0' + Result;
end;

function FormatPackingText(const Box: TPackingBox): string;
var
  Index: Integer;
  Component: TPackingComponent;
  Builder: TStringBuilder;
begin
  if Length(Box.Components) = 0 then
    raise EPackingValidation.Create('The box has no packing components.');
  Builder := TStringBuilder.Create;
  try
    for Index := 0 to High(Box.Components) do
    begin
      Component := Box.Components[Index];
      if Index > 0 then
        Builder.Append(' + ');
      Builder.Append(IntToStr(Component.RollCount)).Append(' ROLL X ')
        .Append(IntToStr(Component.UnitsPerRoll));
      if Component.IsPartialRoll then
        Builder.Append(' (PARTIAL)');
      if Component.Description <> '' then
        Builder.Append(' (').Append(Component.Description).Append(')');
    end;
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

end.

unit RL.PackingPlannerTests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TPackingPlannerTests = class
  public
    [Test] procedure FullBoxesAndWholeRollRemainder;
    [Test] procedure ExactCapacityHasNoEmptyBox;
    [Test] procedure PartialRollRequiresConfirmation;
    [Test] procedure RemainderCanContainWholeAndPartialRolls;
    [Test] procedure RejectsNonPositiveQuantitiesAndLimits;
    [Test] procedure RejectsOverflowAndLimitsBeforeAllocation;
    [Test] procedure SupportsExactInt64Capacity;
    [Test] procedure ValidatesOrderedMixedComponents;
    [Test] procedure RejectsMissingDuplicateAndOutOfOrderNumbers;
    [Test] procedure RejectsInvalidComponentsAndMismatchedTotals;
    [Test] procedure ChecksComponentAndItemSumOverflow;
    [Test] procedure ManualPartialRequiresConfirmationAndOneRoll;
    [Test] procedure SequencesRestartPerItemAndNeverTruncate;
    [Test] procedure PackingTextRetainsOrderedComponents;
    [Test] procedure TypedRowsBecomeOrderedBoxes;
    [Test] procedure TypedRowsNameTheRowThatIsWrong;
    [Test] procedure TypedRowsRespectLimits;
  end;

implementation

uses
  RL.PackingPlanner;

function LimitsForTest(MaxBoxes: Integer = 200; MaxComponents: Integer = 20): TPackingLimits;
begin
  Result.MaxItemQuantity := High(Int64);
  Result.MaxBoxesPerItem := MaxBoxes;
  Result.MaxComponentsPerBox := MaxComponents;
end;

function Component(Rolls, Units: Int64; const Description: string = '';
  Partial: Boolean = False): TPackingComponent;
begin
  Result.RollCount := Rolls;
  Result.UnitsPerRoll := Units;
  Result.Description := Description;
  Result.IsPartialRoll := Partial;
end;

procedure TPackingPlannerTests.FullBoxesAndWholeRollRemainder;
var
  Boxes: TArray<TPackingBox>;
  Index: Integer;
begin
  Boxes := PlanUniformPacking(100500, 1500, 4, LimitsForTest(), False);
  Assert.AreEqual(17, Integer(Length(Boxes)));
  for Index := 0 to 15 do
  begin
    Assert.AreEqual(Index + 1, Boxes[Index].Number);
    Assert.AreEqual<Int64>(6000, Boxes[Index].Quantity);
    Assert.AreEqual<Int64>(4, Boxes[Index].Components[0].RollCount);
  end;
  Assert.AreEqual(17, Boxes[16].Number);
  Assert.AreEqual<Int64>(4500, Boxes[16].Quantity);
  Assert.AreEqual<Int64>(3, Boxes[16].Components[0].RollCount);
  Assert.IsFalse(Boxes[16].Components[0].IsPartialRoll);
  ValidateItemPacking(100500, Boxes, LimitsForTest(), False);
end;

procedure TPackingPlannerTests.ExactCapacityHasNoEmptyBox;
var
  Boxes: TArray<TPackingBox>;
begin
  Boxes := PlanUniformPacking(6000, 1500, 4, LimitsForTest(), False);
  Assert.AreEqual(1, Integer(Length(Boxes)));
  Assert.AreEqual(1, Boxes[0].Number);
  Assert.AreEqual<Int64>(6000, Boxes[0].Quantity);
  ValidateItemPacking(6000, Boxes, LimitsForTest(), False);
end;

procedure TPackingPlannerTests.PartialRollRequiresConfirmation;
var
  Boxes: TArray<TPackingBox>;
begin
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(1, 1500, 4, LimitsForTest(), False);
    end,
    EPartialRollConfirmationRequired);
  Boxes := PlanUniformPacking(1, 1500, 4, LimitsForTest(), True);
  Assert.AreEqual(1, Integer(Length(Boxes)));
  Assert.AreEqual(1, Integer(Length(Boxes[0].Components)));
  Assert.AreEqual<Int64>(1, Boxes[0].Quantity);
  Assert.AreEqual<Int64>(1, Boxes[0].Components[0].UnitsPerRoll);
  Assert.IsTrue(Boxes[0].Components[0].IsPartialRoll);
  ValidateItemPacking(1, Boxes, LimitsForTest(), True);
end;

procedure TPackingPlannerTests.RemainderCanContainWholeAndPartialRolls;
var
  Boxes: TArray<TPackingBox>;
begin
  Boxes := PlanUniformPacking(7501, 1500, 4, LimitsForTest(), True);
  Assert.AreEqual(2, Integer(Length(Boxes)));
  Assert.AreEqual<Int64>(1501, Boxes[1].Quantity);
  Assert.AreEqual(2, Integer(Length(Boxes[1].Components)));
  Assert.AreEqual<Int64>(1500, Boxes[1].Components[0].UnitsPerRoll);
  Assert.IsFalse(Boxes[1].Components[0].IsPartialRoll);
  Assert.AreEqual<Int64>(1, Boxes[1].Components[1].UnitsPerRoll);
  Assert.IsTrue(Boxes[1].Components[1].IsPartialRoll);
  ValidateItemPacking(7501, Boxes, LimitsForTest(), True);
end;

procedure TPackingPlannerTests.RejectsNonPositiveQuantitiesAndLimits;
begin
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(0, 1500, 4, LimitsForTest(), False);
    end, EPackingValidation);
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(-1, 1500, 4, LimitsForTest(), False);
    end, EPackingValidation);
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(1, 0, 4, LimitsForTest(), False);
    end, EPackingValidation);
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(1, 1500, -4, LimitsForTest(), False);
    end, EPackingValidation);
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(1, 1, 1, LimitsForTest(0, 1), False);
    end, EPackingValidation);
end;

procedure TPackingPlannerTests.RejectsOverflowAndLimitsBeforeAllocation;
var
  Limits: TPackingLimits;
begin
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(1, High(Int64), 2, LimitsForTest(), True);
    end, EPackingValidation);
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(High(Int64), 1, 1, LimitsForTest(2), False);
    end, EPackingValidation);
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(1501, 1500, 4, LimitsForTest(1, 1), True);
    end, EPackingValidation);
  Limits := LimitsForTest;
  Limits.MaxItemQuantity := 1;
  Assert.WillRaise(
    procedure
    begin
      PlanUniformPacking(2, 1, 1, Limits, False);
    end, EPackingValidation);
end;

procedure TPackingPlannerTests.SupportsExactInt64Capacity;
var
  Boxes: TArray<TPackingBox>;
begin
  Boxes := PlanUniformPacking(High(Int64), High(Int64), 1, LimitsForTest(1, 1), False);
  Assert.AreEqual(1, Integer(Length(Boxes)));
  Assert.AreEqual<Int64>(High(Int64), Boxes[0].Quantity);
  ValidateItemPacking(High(Int64), Boxes, LimitsForTest(1, 1), False);
end;

procedure TPackingPlannerTests.ValidatesOrderedMixedComponents;
var
  Boxes: TArray<TPackingBox>;
begin
  SetLength(Boxes, 1);
  Boxes[0].Number := 1;
  Boxes[0].Quantity := 15000;
  Boxes[0].Components := [Component(9, 1500, 'standard'), Component(1, 1000, 'short'),
    Component(1, 500, 'small')];
  ValidateItemPacking(15000, Boxes, LimitsForTest(), False);
  Assert.AreEqual('standard', Boxes[0].Components[0].Description);
  Assert.AreEqual('short', Boxes[0].Components[1].Description);
  Assert.AreEqual('small', Boxes[0].Components[2].Description);
end;

procedure TPackingPlannerTests.RejectsMissingDuplicateAndOutOfOrderNumbers;
var
  Boxes: TArray<TPackingBox>;
begin
  Boxes := PlanUniformPacking(2, 1, 1, LimitsForTest(), False);
  Boxes[1].Number := 1;
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(2, Boxes, LimitsForTest(), False);
    end, EPackingValidation);
  Boxes[1].Number := 3;
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(2, Boxes, LimitsForTest(), False);
    end, EPackingValidation);
  Boxes[0].Number := 2;
  Boxes[1].Number := 1;
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(2, Boxes, LimitsForTest(), False);
    end, EPackingValidation);
end;

procedure TPackingPlannerTests.RejectsInvalidComponentsAndMismatchedTotals;
var
  Boxes: TArray<TPackingBox>;
begin
  Boxes := PlanUniformPacking(2, 1, 1, LimitsForTest(), False);
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(3, Boxes, LimitsForTest(), False);
    end, EPackingValidation);
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(2, Boxes, LimitsForTest(1), False);
    end, EPackingValidation);
  Boxes[0].Quantity := 2;
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(3, Boxes, LimitsForTest(), False);
    end, EPackingValidation);
  Boxes[0].Components := [Component(0, 1)];
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(3, Boxes, LimitsForTest(), False);
    end, EPackingValidation);
  Boxes[0].Components := [Component(1, 1), Component(1, 1)];
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(3, Boxes, LimitsForTest(2, 1), False);
    end, EPackingValidation);
  Boxes[0].Components := nil;
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(3, Boxes, LimitsForTest(), False);
    end, EPackingValidation);
end;

procedure TPackingPlannerTests.ChecksComponentAndItemSumOverflow;
var
  Boxes: TArray<TPackingBox>;
begin
  SetLength(Boxes, 2);
  Boxes[0].Number := 1;
  Boxes[0].Quantity := High(Int64);
  Boxes[1].Number := 2;
  Boxes[1].Quantity := 1;
  Boxes[1].Components := [Component(1, 1)];
  Boxes[0].Components := [Component(2, High(Int64))];
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(High(Int64), Boxes, LimitsForTest(), False);
    end, EPackingValidation);
  Boxes[0].Components := [Component(1, High(Int64)), Component(1, 1)];
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(High(Int64), Boxes, LimitsForTest(), False);
    end, EPackingValidation);
  SetLength(Boxes[0].Components, 1);
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(High(Int64), Boxes, LimitsForTest(), False);
    end, EPackingValidation);
end;

procedure TPackingPlannerTests.ManualPartialRequiresConfirmationAndOneRoll;
var
  Boxes: TArray<TPackingBox>;
begin
  SetLength(Boxes, 1);
  Boxes[0].Number := 1;
  Boxes[0].Quantity := 2;
  Boxes[0].Components := [Component(1, 2, 'partial', True)];
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(2, Boxes, LimitsForTest(), False);
    end, EPartialRollConfirmationRequired);
  ValidateItemPacking(2, Boxes, LimitsForTest(), True);
  Boxes[0].Components := [Component(2, 1, 'partial', True)];
  Assert.WillRaise(
    procedure
    begin
      ValidateItemPacking(2, Boxes, LimitsForTest(), True);
    end, EPackingValidation);
end;

procedure TPackingPlannerTests.SequencesRestartPerItemAndNeverTruncate;
var
  FirstItem, SecondItem: TArray<TPackingBox>;
begin
  FirstItem := PlanUniformPacking(100, 1, 1, LimitsForTest(), False);
  SecondItem := PlanUniformPacking(1, 1, 1, LimitsForTest(), False);
  Assert.AreEqual(1, FirstItem[0].Number);
  Assert.AreEqual(1, SecondItem[0].Number);
  Assert.AreEqual('01', FormatBoxNumber(FirstItem[0].Number));
  Assert.AreEqual('100', FormatBoxNumber(FirstItem[99].Number));
  FirstItem[0].Components[0].UnitsPerRoll := 2;
  Assert.AreEqual<Int64>(1, FirstItem[1].Components[0].UnitsPerRoll);
  Assert.AreEqual<Int64>(1, SecondItem[0].Components[0].UnitsPerRoll);
  Assert.WillRaise(
    procedure
    begin
      FormatBoxNumber(0);
    end, EPackingValidation);
end;

procedure TPackingPlannerTests.PackingTextRetainsOrderedComponents;
var
  Boxes: TArray<TPackingBox>;
begin
  Boxes := PlanUniformPacking(100500, 1500, 4, LimitsForTest(), False);
  Assert.AreEqual('3 ROLL X 1500', FormatPackingText(Boxes[16]));
  Boxes[16].Components := [Component(2, 1500, 'Standard'), Component(1, 1000),
    Component(1, 500, '', True)];
  ValidateItemPacking(100500, Boxes, LimitsForTest(), True);
  Assert.AreEqual('2 ROLL X 1500 (Standard) + 1 ROLL X 1000 + 1 ROLL X 500 (PARTIAL)',
    FormatPackingText(Boxes[16]));
end;

function TypedRow(const Box, Rolls, Units: string; Partial: Boolean = False;
  const Description: string = ''): TPackingRow;
begin
  Result.Box := Box;
  Result.Rolls := Rolls;
  Result.Units := Units;
  Result.Partial := Partial;
  Result.Description := Description;
end;

procedure TPackingPlannerTests.TypedRowsBecomeOrderedBoxes;
var
  Boxes: TArray<TPackingBox>;
  PackedQuantity: Int64;
begin
  Boxes := ReadPackingRows([TypedRow('1', ' 4 ', '500'), TypedRow('', '', ''), TypedRow('2', '3', '500', False, ' Blue '),
    TypedRow('2', '1', '200', True), TypedRow('', '', '')], LimitsForTest(), PackedQuantity);
  Assert.AreEqual<Int64>(3700, PackedQuantity);
  Assert.AreEqual(2, Integer(Length(Boxes)));
  Assert.AreEqual<Int64>(2000, Boxes[0].Quantity);
  Assert.AreEqual<Int64>(1700, Boxes[1].Quantity);
  Assert.AreEqual('Blue', Boxes[1].Components[0].Description);
  Assert.IsTrue(Boxes[1].Components[1].IsPartialRoll);
  ValidateItemPacking(3700, Boxes, LimitsForTest(), True);
  Boxes := ReadPackingRows([TypedRow('', '', '')], LimitsForTest(), PackedQuantity);
  Assert.AreEqual(0, Integer(Length(Boxes)));
  Assert.AreEqual<Int64>(0, PackedQuantity);
end;

procedure ExpectRowProblem(const Rows: TArray<TPackingRow>; const Limits: TPackingLimits; const Problem: string);
var
  PackedQuantity: Int64;
  Actual: string;
begin
  Actual := '';
  try
    ReadPackingRows(Rows, Limits, PackedQuantity);
  except
    on E: EPackingValidation do Actual := E.Message;
  end;
  Assert.AreEqual(Problem, Actual);
end;

procedure TPackingPlannerTests.TypedRowsNameTheRowThatIsWrong;
var
  First: TPackingRow;
begin
  First := TypedRow('1', '1', '10');
  ExpectRowProblem([TypedRow('', '1', '10')], LimitsForTest(), 'Row 1: enter the box number.');
  ExpectRowProblem([First, TypedRow('2', 'x', '10')], LimitsForTest(), 'Row 2: enter how many rolls.');
  ExpectRowProblem([First, TypedRow('2', '1', '-5')], LimitsForTest(), 'Row 2: enter the units on a roll.');
  ExpectRowProblem([TypedRow('2', '1', '10')], LimitsForTest(), 'Row 1: start with box 1.');
  ExpectRowProblem([First, TypedRow('3', '1', '10')], LimitsForTest(), 'Row 2: the box number must be 1 or 2.');
  ExpectRowProblem([First, TypedRow('2', '1', '10'), TypedRow('1', '1', '10')], LimitsForTest(),
    'Row 3: the box number must be 2 or 3.');
  ExpectRowProblem([TypedRow('1', '2', '10', True)], LimitsForTest(),
    'Row 1: a partial roll needs a row of its own, with 1 roll.');
end;

procedure TPackingPlannerTests.TypedRowsRespectLimits;
var
  First, Second: TPackingRow;
begin
  First := TypedRow('1', '1', '10');
  Second := TypedRow('2', '1', '10');
  ExpectRowProblem([First, Second], LimitsForTest(1), 'Row 2: an item can have at most 1 boxes.');
  ExpectRowProblem([First, First], LimitsForTest(5, 1), 'Row 2: a box can have at most 1 rows.');
  ExpectRowProblem([TypedRow('1', '9223372036854775807', '2')], LimitsForTest(),
    'Packing quantity exceeds the Int64 range.');
  ExpectRowProblem([First, TypedRow('2', '1', '9223372036854775807')], LimitsForTest(),
    'Packing total exceeds the Int64 range.');
end;

end.

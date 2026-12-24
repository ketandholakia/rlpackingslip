unit RL.DispatchImport;

interface

uses
  System.SysUtils, System.Generics.Collections,
  RL.ImportXml, RL.ImportTable, RL.PackingPlanner, RL.DispatchDrafts;

const
  ImportFormatVersion = 1;

type
  EImportNotReady = class(EImportFile);

  TImportField = (ifLabelName, ifQuantity, ifPacking, ifBoxNo, ifBoxTotal, ifCustomerName,
    ifDeliveryAddress, ifDispatchDate, ifPONumber, ifPODate);

  TImportOptions = record
    HeaderIndex: Integer; // Index of the heading row in the table.
    Mapping: array[TImportField] of Integer; // Column, or -1.
    DayFirst: Boolean;    // Dates written as text mean day/month/year.
    UseSavedResults: Boolean; // Accept the results Excel saved for formulas.
  end;

  TImportRecord = record
    SourceRow: Integer;
    RawJSON: string;
    LabelName, PackingText, CustomerName, AddressText, PONumber: string;
    Quantity: Int64;
    BoxNo, BoxTotal: Integer;
    DispatchDate, PODate: TDateTime; // Zero when missing.
    Components: TArray<TPackingComponent>;
    PackingEntered: Boolean; // Packing typed by the operator.
    Skipped: Boolean;
    Errors, Notices: TArray<string>;
  end;

  TImportMasterKind = (mkCustomer, mkAddress, mkProduct);

  // One name found in the file and the record it stands for.
  TImportName = record
    Kind: TImportMasterKind;
    Key, CustomerKey: string;
    Text: string;
    ID: Int64; // Zero until matched.
    Revision: Integer;
    Display: string;
    Chosen: Boolean; // By the operator, not by an exact match.
    Note: string;
  end;

  TPartialDecision = (pdAsk, pdPartialRolls, pdFullRolls);

  // Rows that describe the boxes of one product in one dispatch.
  TImportGroup = class
  public
    BaseKey, HeaderKey, CustomerKey, AddressKey, ProductKey: string;
    Rows: TArray<Integer>; // Indexes of records, in file order.
    Selected, Renumbered, KeepSeparate: Boolean;
    PartialDecision: TPartialDecision;
    HasPartialQuestion: Boolean;
    ActiveRows: Integer;
    Errors, Notices: TArray<string>;
    function Ready: Boolean;
  end;

  TImportRowStatus = (rsImported, rsSkipped, rsNotSelected);

  TImportRequestRow = record
    SourceRow: Integer;
    Status: TImportRowStatus;
    RawJSON, NormalizedJSON, IssueText: string;
    DraftIndex, LineIndex, BoxNo: Integer; // -1, -1 and 0 unless imported.
  end;

  // Everything one import saves. It keeps its identities, so repeating it after
  // a lost answer can never import twice.
  TImportRequest = record
    BatchID: TGUID;
    SourceHash, SourceName, SheetName, MappingJSON: string;
    AllowRepeat: Boolean;
    Drafts: TArray<TDispatchDraft>;
    Rows: TArray<TImportRequestRow>;
    function Hash: string;
    function Count(Status: TImportRowStatus): Integer;
  end;

  TEarlierImport = record
    SourceName, SheetName, ImportedBy: string;
    ImportedUTC: TDateTime;
    DispatchCount, RowCount: Integer;
  end;

  IDispatchImportStore = interface
    function FindEarlier(const SourceHash: string): TArray<TEarlierImport>;
    // Saves every draft and row in one transaction and returns the dispatch
    // numbers in draft order. A repeat of the same request returns the first
    // result. An unconfirmed commit raises EMastersCommitUnknown.
    function Commit(const Request: TImportRequest): TArray<string>;
  end;

  // Owns the draft service it is given.
  TDispatchImportService = class
  private
    FDrafts: TDispatchDraftService;
    FStore: IDispatchImportStore;
    FCancelled: Boolean;
    procedure CheckCancelled;
  public
    constructor Create(Drafts: TDispatchDraftService; const Store: IDispatchImportStore);
    destructor Destroy; override;
    // Fills in only names with exactly one identical active record.
    function Match(const Names: TArray<TImportName>): TArray<TImportName>;
    // Reads matched records again and clears those that are no longer active.
    function Refresh(const Names: TArray<TImportName>): TArray<TImportName>;
    // Set from another thread to stop looking up names.
    property Cancelled: Boolean read FCancelled write FCancelled;
    property Drafts: TDispatchDraftService read FDrafts;
    property Store: IDispatchImportStore read FStore;
  end;

  TImportPlan = class
  private
    FRecords: TArray<TImportRecord>;
    FGroups: TObjectList<TImportGroup>;
    FNames: TDictionary<string, TImportName>;
    FNameOrder: TArray<string>;
    FLimits: TDispatchDraftLimits;
    FOptions: TImportOptions;
    FHeadings: TArray<string>;
    FSiblings: TDictionary<string, Integer>; // Groups in use per product and dispatch.
    procedure AddName(Kind: TImportMasterKind; const Key, CustomerKey, Text: string);
    procedure GroupRows;
    function GroupOfRows(const RowIndexes: TArray<Integer>): TImportGroup;
    function BoxesOf(Group: TImportGroup; out RowOrder: TArray<Integer>): TArray<TPackingBox>;
    procedure CheckGroup(Group: TImportGroup);
    function MappingJSON: string;
    function NormalizedJSON(const Item: TImportRecord): string;
  public
    constructor Create(const Table: TImportTable; const Options: TImportOptions; const Limits: TDispatchDraftLimits);
    destructor Destroy; override;
    procedure Check;
    function Names: TArray<TImportName>;
    procedure SetName(const Value: TImportName);
    procedure SetSkipped(const RowIndexes: TArray<Integer>; Skipped: Boolean);
    procedure SetPacking(const RowIndexes: TArray<Integer>; const Text: string);
    procedure Renumber(Group: TImportGroup);
    procedure DecidePartial(Group: TImportGroup; Decision: TPartialDecision);
    procedure KeepSeparate(Group: TImportGroup);
    procedure Split(const RowIndexes: TArray<Integer>);
    function MergeTargets(Group: TImportGroup): TArray<TImportGroup>;
    procedure Merge(Group: TImportGroup);
    function BoxNumber(Group: TImportGroup; RowIndex: Integer): Integer;
    function BuildRequest(const SourceHash, SourceName, SheetName: string; AllowRepeat: Boolean): TImportRequest;
    property Records: TArray<TImportRecord> read FRecords;
    property Groups: TObjectList<TImportGroup> read FGroups;
  end;

const
  ImportFieldNames: array[TImportField] of string = ('Label Name', 'Quantity', 'Packing', 'Box No', 'Box Total',
    'Customer Name', 'Delivery Address', 'Dispatch Date', 'PO No', 'PO Date');
  ImportRowStatusCodes: array[TImportRowStatus] of string = ('IMPORTED', 'SKIPPED', 'NOT_SELECTED');

function NormalizeImportText(const Value: string): string;
function ImportColumnName(Column: Integer): string;
// Finds the heading row and every heading that occurs exactly once.
function SuggestImportOptions(const Table: TImportTable): TImportOptions;
function TryParsePacking(const Text: string; out Components: TArray<TPackingComponent>): Boolean;
function ImportReport(const Request: TImportRequest; const Numbers: TArray<string>): string;

implementation

uses
  System.Character, System.DateUtils, System.JSON, System.Math, System.StrUtils, System.Generics.Defaults,
  RL.Masters, RL.FixedSlipModel;

const
  KeyMark = #1;

function NormalizeImportText(const Value: string): string;
var
  Builder: TStringBuilder;
  Item: Char;
  Space: Boolean;
begin
  Space := False;
  Builder := TStringBuilder.Create;
  try
    for Item in Value do
      if Item.IsWhiteSpace or (Item = #$200B) or (Item = #$FEFF) then
        Space := Builder.Length > 0
      else
      begin
        if Space then Builder.Append(' ');
        Space := False;
        Builder.Append(Item);
      end;
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function KeyOf(const Value: string): string;
begin
  Result := NormalizeImportText(Value).ToUpperInvariant;
end;

function NameID(Kind: TImportMasterKind; const Key, CustomerKey: string): string;
begin
  Result := IntToStr(Ord(Kind)) + KeyMark + CustomerKey + KeyMark + Key;
end;

function ImportColumnName(Column: Integer): string;
begin
  Result := '';
  Inc(Column);
  while Column > 0 do
  begin
    Result := Char(Ord('A') + (Column - 1) mod 26) + Result;
    Column := (Column - 1) div 26;
  end;
end;

function RowsText(const SourceRows: TArray<Integer>): string;
var
  Index, First, Shown: Integer;
begin
  Result := '';
  Index := 0;
  Shown := 0;
  while Index <= High(SourceRows) do
  begin
    First := Index;
    while (Index < High(SourceRows)) and (SourceRows[Index + 1] = SourceRows[Index] + 1) do Inc(Index);
    if Result <> '' then Result := Result + ', ';
    if Shown = 8 then Exit(Result + '...');
    Result := Result + IntToStr(SourceRows[First]);
    if Index > First then Result := Result + '-' + IntToStr(SourceRows[Index]);
    Inc(Shown);
    Inc(Index);
  end;
  if Length(SourceRows) = 1 then Result := 'Row ' + Result else Result := 'Rows ' + Result;
end;

function SuggestImportOptions(const Table: TImportTable): TImportOptions;
var
  Row, Column, Matched, Best, Index: Integer;
  Field: TImportField;
  Found: TImportOptions;
  Repeated: Boolean;
begin
  Result := Default(TImportOptions);
  for Field := Low(TImportField) to High(TImportField) do Result.Mapping[Field] := -1;
  Best := 0;
  for Row := 0 to Min(High(Table.Rows), 19) do
  begin
    Found := Default(TImportOptions);
    Found.HeaderIndex := Row;
    Matched := 0;
    for Field := Low(TImportField) to High(TImportField) do
    begin
      Index := -1;
      Repeated := False;
      for Column := 0 to High(Table.Rows[Row].Cells) do
        if (Table.Rows[Row].Cells[Column].Kind = ckText) and
           (KeyOf(Table.Rows[Row].Cells[Column].Text) = KeyOf(ImportFieldNames[Field])) then
        begin
          Repeated := Index >= 0;
          Index := Column;
          if Repeated then Break;
        end;
      if Repeated then Index := -1;
      Found.Mapping[Field] := Index;
      Inc(Matched, Ord(Index >= 0));
    end;
    if Matched > Best then
    begin
      Best := Matched;
      Result := Found;
    end;
  end;
end;

function TryParsePacking(const Text: string; out Components: TArray<TPackingComponent>): Boolean;
var
  Source: string;
  Position: Integer;
  Item: TPackingComponent;

  procedure SkipSpace;
  begin
    while (Position <= Length(Source)) and (Source[Position] = ' ') do Inc(Position);
  end;

  function ReadNumber(out Value: Int64): Boolean;
  var
    First: Integer;
  begin
    SkipSpace;
    First := Position;
    while (Position <= Length(Source)) and CharInSet(Source[Position], ['0'..'9']) do Inc(Position);
    Result := (Position > First) and (Position - First <= 12) and
      TryStrToInt64(Copy(Source, First, Position - First), Value) and (Value > 0);
  end;

  function ReadWord(const Allowed: array of string): Boolean;
  var
    First: Integer;
    Found, Candidate: string;
  begin
    SkipSpace;
    First := Position;
    while (Position <= Length(Source)) and CharInSet(Source[Position], ['A'..'Z']) do Inc(Position);
    Found := Copy(Source, First, Position - First);
    // "9RLX1500": the multiplication sign is written against the unit.
    if (Length(Found) > 1) and Found.EndsWith('X') then
    begin
      SetLength(Found, Length(Found) - 1);
      Dec(Position);
    end;
    if Found = 'X' then
    begin
      Position := First;
      Exit(True);
    end;
    Result := Found = '';
    for Candidate in Allowed do Result := Result or (Found = Candidate);
    if (Found <> '') and (Position <= Length(Source)) and (Source[Position] = '.') then Inc(Position);
  end;

begin
  Result := False;
  Components := nil;
  Source := StringReplace(AdjustLineBreaks(Trim(Text), tlbsLF), #10, '+', [rfReplaceAll]);
  Source := StringReplace(NormalizeImportText(Source).ToUpperInvariant, #$00D7, 'X', [rfReplaceAll]);
  Position := 1;
  repeat
    Item := Default(TPackingComponent);
    if not ReadNumber(Item.RollCount) then Exit;
    if not ReadWord(['RL', 'RLS', 'ROLL', 'ROLLS']) then Exit;
    SkipSpace;
    if (Position > Length(Source)) or not CharInSet(Source[Position], ['X', '*']) then Exit;
    Inc(Position);
    if not ReadNumber(Item.UnitsPerRoll) then Exit;
    if not ReadWord(['NO', 'NOS', 'PCS', 'LABEL', 'LABELS']) then Exit;
    if Length(Components) >= 100 then Exit;
    Components := Components + [Item];
    SkipSpace;
    if Position > Length(Source) then Exit(True);
    if not CharInSet(Source[Position], ['+', '&']) then Exit;
    Inc(Position);
  until False;
end;

// The integer a number cell holds, digit for digit, or '' if it holds none.
function ExactDigits(const Value: string): string;
var
  Source, Digits: string;
  Mark, Exponent, Point: Integer;
begin
  Result := '';
  Source := Trim(Value).ToUpperInvariant;
  Exponent := 0;
  Mark := Pos('E', Source);
  if Mark > 0 then
  begin
    if not TryStrToInt(StringReplace(Copy(Source, Mark + 1, MaxInt), '+', '', []), Exponent) or
       (Abs(Exponent) > 30) then Exit;
    SetLength(Source, Mark - 1);
  end;
  Point := Pos('.', Source);
  if Point = 0 then Point := Length(Source) + 1;
  Digits := StringReplace(Source, '.', '', []);
  if (Digits = '') or (Length(Digits) > 40) then Exit;
  for Mark := 1 to Length(Digits) do
    if not CharInSet(Digits[Mark], ['0'..'9']) then Exit;
  Point := Point - 1 + Exponent;
  while (Digits <> '') and (Length(Digits) > Max(Point, 0)) do
  begin
    if Digits[Length(Digits)] <> '0' then Exit;
    SetLength(Digits, Length(Digits) - 1);
  end;
  if Point > Length(Digits) then Digits := Digits + StringOfChar('0', Point - Length(Digits));
  Result := Digits.TrimLeft(['0']);
  if Result = '' then Result := '0';
end;

function TryReadTextDate(const Text: string; DayFirst: Boolean; out Value: TDateTime): Boolean;
var
  Source: string;
  Parts: TArray<string>;
  Year, Month, Day: Integer;

  function Digits(const Part: string; Least, Most: Integer; out Number: Integer): Boolean;
  var
    Item: Char;
  begin
    for Item in Part do
      if not CharInSet(Item, ['0'..'9']) then Exit(False);
    Result := (Length(Part) >= Least) and (Length(Part) <= Most) and TryStrToInt(Part, Number);
  end;

begin
  Result := False;
  Source := Trim(Text);
  if (Length(Source) > 10) and Source.Substring(10).StartsWith('T00:00:00') then
    if MatchStr(Source.Substring(19), ['', 'Z', '.000', '.000Z']) then SetLength(Source, 10);
  Parts := Source.Split(['-']);
  if (Length(Parts) = 3) and Digits(Parts[0], 4, 4, Year) then
  begin
    if not Digits(Parts[1], 2, 2, Month) or not Digits(Parts[2], 2, 2, Day) then Exit;
    Exit(TryEncodeDate(Year, Month, Day, Value));
  end;
  if not DayFirst then Exit;
  Parts := StringReplace(StringReplace(Source, '-', '/', [rfReplaceAll]), '.', '/', [rfReplaceAll]).Split(['/']);
  Result := (Length(Parts) = 3) and Digits(Parts[0], 1, 2, Day) and Digits(Parts[1], 1, 2, Month) and
    Digits(Parts[2], 4, 4, Year) and TryEncodeDate(Year, Month, Day, Value);
end;

function ReadRecord(const Row: TImportRow; const Options: TImportOptions): TImportRecord;
var
  Item: TImportRecord;
  Column: Integer;
  Raw: TJSONObject;
  Formulas: TJSONArray;

  procedure AddError(const Text: string);
  begin
    Item.Errors := Item.Errors + [Text];
  end;

  // False when the cell cannot be used; the reason is already recorded.
  function Take(Field: TImportField; out Cell: TImportCell): Boolean;
  begin
    Cell := Row.Cell(Options.Mapping[Field]);
    Result := False;
    if Cell.Kind = ckBlank then
      AddError(ImportFieldNames[Field] + ' is empty.')
    else if Cell.IsFormula and not Options.UseSavedResults then
      AddError(ImportFieldNames[Field] + ' is a formula. Tick "Use saved formula results", or replace it with its value in Excel.')
    else if Cell.Kind = ckOther then
      AddError(ImportFieldNames[Field] + ' holds an Excel error, a true/false value or an impossible date.')
    else
    begin
      Result := True;
      if Cell.IsFormula then
        Item.Notices := Item.Notices + [ImportFieldNames[Field] + ' is the result Excel last saved for a formula.'];
    end;
  end;

  function TakeText(Field: TImportField; MaxLength: Integer; KeepLines: Boolean): string;
  var
    Cell: TImportCell;
    Lines: TArray<string>;
    Line: string;
    Mark: Char;
  begin
    Result := '';
    if not Take(Field, Cell) then Exit;
    if Cell.Kind = ckDate then
    begin
      AddError(ImportFieldNames[Field] + ' is formatted as a date in Excel.');
      Exit;
    end;
    if Cell.Kind = ckNumber then
    begin
      Result := ExactDigits(Cell.Text);
      if (Result = '') or (Length(Result) > 15) then
      begin
        Result := '';
        AddError(ImportFieldNames[Field] +
          ' is a number that Excel does not keep exactly. Enter it as text in Excel.');
      end
      else if Cell.PaddedByFormat then
        Item.Notices := Item.Notices + [ImportFieldNames[Field] +
          ' shows leading zeros in Excel, but the file does not hold them. It is read as ' + Result + '.'];
      Exit;
    end;
    if KeepLines then
    begin
      Lines := AdjustLineBreaks(Cell.Text, tlbsLF).Split([#10]);
      for Line in Lines do
        if NormalizeImportText(Line) <> '' then
        begin
          if Result <> '' then Result := Result + sLineBreak;
          Result := Result + NormalizeImportText(Line);
        end;
    end
    else
      Result := NormalizeImportText(Cell.Text);
    for Mark in Result do
      if ((Mark < ' ') and not CharInSet(Mark, [#10, #13])) or (Mark = #$FFFE) or (Mark = #$FFFF) then
      begin
        AddError(ImportFieldNames[Field] + ' contains characters that cannot be printed.');
        Exit('');
      end;
    try
      ValidateText(Result, ImportFieldNames[Field], MaxLength, True);
    except
      on E: EMastersError do
      begin
        AddError(E.Message);
        Result := '';
      end;
    end;
  end;

  function TakeCount(Field: TImportField; Limit: Int64): Int64;
  var
    Cell: TImportCell;
    Digits: string;
    Index: Integer;
  begin
    Result := 0;
    if not Take(Field, Cell) then Exit;
    Digits := '';
    if Cell.Kind = ckNumber then
      Digits := ExactDigits(Cell.Text)
    else if Cell.Kind = ckText then
    begin
      Digits := Trim(Cell.Text);
      for Index := 1 to Length(Digits) do
        if not CharInSet(Digits[Index], ['0'..'9']) then
        begin
          Digits := '';
          Break;
        end;
    end;
    if (Digits = '') or (Length(Digits) > 15) or not TryStrToInt64(Digits, Result) or (Result <= 0) or (Result > Limit) then
    begin
      Result := 0;
      AddError(ImportFieldNames[Field] + ' must be a whole number above zero.');
    end;
  end;

  function TakeDate(Field: TImportField): TDateTime;
  var
    Cell: TImportCell;
  begin
    Result := 0;
    if not Take(Field, Cell) then Exit;
    if Cell.Kind = ckDate then
    begin
      Result := Trunc(Cell.Date);
      if Frac(Cell.Date) <> 0 then
        Item.Notices := Item.Notices + [ImportFieldNames[Field] + ' also holds a time, which is left out.'];
    end
    else if Cell.Kind = ckNumber then
    begin
      AddError(ImportFieldNames[Field] + ' is a plain number, not a date.');
      Exit;
    end
    else if not TryReadTextDate(Cell.Text, Options.DayFirst, Result) then
    begin
      Result := 0;
      if Options.DayFirst then
        AddError(ImportFieldNames[Field] + ' is not a date written as day/month/year.')
      else
        AddError(ImportFieldNames[Field] +
          ' is text. If it means day/month/year, tick "Text dates are day/month/year".');
      Exit;
    end;
    if (YearOf(Result) < 2000) or (YearOf(Result) > 2100) then
    begin
      AddError(ImportFieldNames[Field] + ' has the year ' + IntToStr(YearOf(Result)) + '.');
      Result := 0;
    end;
  end;

begin
  Item := Default(TImportRecord);
  Item.SourceRow := Row.SourceRow;
  Formulas := nil;
  Raw := TJSONObject.Create;
  try
    for Column := 0 to High(Row.Cells) do
      if Row.Cells[Column].Kind <> ckBlank then
      begin
        Raw.AddPair(ImportColumnName(Column), Row.Cells[Column].Text);
        if Row.Cells[Column].IsFormula then
        begin
          if Formulas = nil then Formulas := TJSONArray.Create;
          Formulas.Add(ImportColumnName(Column));
        end;
      end;
    if Formulas <> nil then Raw.AddPair('formulas', Formulas);
    Item.RawJSON := Raw.ToJSON;
  finally
    Raw.Free;
  end;
  if Row.Hidden then Item.Notices := ['The row is hidden in Excel.'];
  Item.LabelName := TakeText(ifLabelName, 250, False);
  Item.Quantity := TakeCount(ifQuantity, High(Int64));
  Item.PackingText := TakeText(ifPacking, 500, True);
  Item.BoxNo := TakeCount(ifBoxNo, 1000000);
  Item.BoxTotal := TakeCount(ifBoxTotal, 1000000);
  Item.CustomerName := TakeText(ifCustomerName, 250, False);
  Item.AddressText := TakeText(ifDeliveryAddress, 1000, True);
  Item.DispatchDate := TakeDate(ifDispatchDate);
  Item.PONumber := TakeText(ifPONumber, 100, False);
  Item.PODate := TakeDate(ifPODate);
  if (Item.PODate > 0) and (Item.DispatchDate > 0) and (Item.DispatchDate < Item.PODate) then
    Item.Notices := Item.Notices + ['The dispatch date is before the PO date.'];
  if not TryParsePacking(Item.PackingText, Item.Components) then Item.Components := nil;
  Result := Item;
end;

{ TImportGroup }

function TImportGroup.Ready: Boolean;
begin
  Result := (ActiveRows > 0) and (Length(Errors) = 0);
end;

{ TImportRequest }

function TImportRequest.Count(Status: TImportRowStatus): Integer;
var
  Row: TImportRequestRow;
begin
  Result := 0;
  for Row in Rows do Inc(Result, Ord(Row.Status = Status));
end;

function TImportRequest.Hash: string;
var
  Builder: TStringBuilder;
  Draft: TDispatchDraft;
  Line: TDispatchDraftLine;
  Box: TPackingBox;
  Component: TPackingComponent;
  Row: TImportRequestRow;

  procedure Add(const Value: string); overload;
  begin
    // The length keeps neighbouring values apart.
    Builder.Append(Length(Value)).Append(':').Append(Value);
  end;

  procedure Add(Value: Int64); overload;
  begin
    Add(IntToStr(Value));
  end;

begin
  Builder := TStringBuilder.Create;
  try
    Add(ImportFormatVersion);
    Add(GUIDToString(BatchID));
    Add(SourceHash);
    Add(SourceName);
    Add(SheetName);
    Add(MappingJSON);
    Add(Ord(AllowRepeat));
    Add(Length(Drafts));
    for Draft in Drafts do
    begin
      Add(GUIDToString(Draft.DraftID));
      Add(Draft.CustomerID);
      Add(Draft.AddressID);
      Add(Draft.PONumber);
      Add(Trunc(Draft.PODate));
      Add(Trunc(Draft.DispatchDate));
      Add(Length(Draft.Lines));
      for Line in Draft.Lines do
      begin
        Add(GUIDToString(Line.LineID));
        Add(Line.ProductID);
        Add(Line.ProductRevision);
        Add(Line.Quantity);
        Add(Ord(Line.PartialRollConfirmed));
        Add(Length(Line.Boxes));
        for Box in Line.Boxes do
        begin
          Add(Box.Quantity);
          Add(Length(Box.Components));
          for Component in Box.Components do
          begin
            Add(Component.RollCount);
            Add(Component.UnitsPerRoll);
            Add(Ord(Component.IsPartialRoll));
          end;
        end;
      end;
    end;
    Add(Length(Rows));
    for Row in Rows do
    begin
      Add(Row.SourceRow);
      Add(Ord(Row.Status));
      Add(Row.RawJSON);
      Add(Row.NormalizedJSON);
      Add(Row.IssueText);
      Add(Row.DraftIndex);
      Add(Row.LineIndex);
      Add(Row.BoxNo);
    end;
    Result := SHA256Bytes(TEncoding.UTF8.GetBytes(Builder.ToString));
  finally
    Builder.Free;
  end;
end;

{ TImportPlan }

constructor TImportPlan.Create(const Table: TImportTable; const Options: TImportOptions;
  const Limits: TDispatchDraftLimits);
var
  Field, Other: TImportField;
  Index, Count: Integer;
begin
  inherited Create;
  FOptions := Options;
  FLimits := Limits;
  if (Options.HeaderIndex < 0) or (Options.HeaderIndex >= High(Table.Rows)) then
    raise EImportNotReady.Create('There are no filled rows below the headings.');
  for Field := Low(TImportField) to High(TImportField) do
  begin
    if Options.Mapping[Field] < 0 then
      raise EImportNotReady.Create('Choose the column that holds "' + ImportFieldNames[Field] + '".');
    for Other := Low(TImportField) to Field do
      if (Other <> Field) and (Options.Mapping[Field] = Options.Mapping[Other]) then
        raise EImportNotReady.CreateFmt('Column %s is used for both "%s" and "%s".',
          [ImportColumnName(Options.Mapping[Field]), ImportFieldNames[Other], ImportFieldNames[Field]]);
  end;
  SetLength(FHeadings, Ord(High(TImportField)) + 1);
  for Field := Low(TImportField) to High(TImportField) do
    FHeadings[Ord(Field)] := NormalizeImportText(Table.Rows[Options.HeaderIndex].Cell(Options.Mapping[Field]).Text);
  Count := High(Table.Rows) - Options.HeaderIndex;
  SetLength(FRecords, Count);
  for Index := 0 to Count - 1 do
    FRecords[Index] := ReadRecord(Table.Rows[Options.HeaderIndex + 1 + Index], Options);
  FNames := TDictionary<string, TImportName>.Create;
  FGroups := TObjectList<TImportGroup>.Create;
  FSiblings := TDictionary<string, Integer>.Create;
  GroupRows;
  Check;
end;

destructor TImportPlan.Destroy;
begin
  FGroups.Free;
  FSiblings.Free;
  FNames.Free;
  inherited;
end;

procedure TImportPlan.AddName(Kind: TImportMasterKind; const Key, CustomerKey, Text: string);
var
  Name: TImportName;
  ID: string;
begin
  ID := NameID(Kind, Key, CustomerKey);
  if (Key = '') or FNames.ContainsKey(ID) then Exit;
  Name := Default(TImportName);
  Name.Kind := Kind;
  Name.Key := Key;
  Name.CustomerKey := CustomerKey;
  Name.Text := Text;
  FNames.Add(ID, Name);
  FNameOrder := FNameOrder + [ID];
end;

procedure TImportPlan.GroupRows;
var
  ByKey: TDictionary<string, TImportGroup>;
  Index: Integer;
  Item: TImportRecord;
  Group: TImportGroup;
  Customer, Address, Product, Header, Key: string;
begin
  ByKey := TDictionary<string, TImportGroup>.Create;
  try
    for Index := 0 to High(FRecords) do
    begin
      Item := FRecords[Index];
      Customer := KeyOf(Item.CustomerName);
      Address := KeyOf(Item.AddressText);
      Product := KeyOf(Item.LabelName);
      Header := Customer + KeyMark + Address + KeyMark + KeyOf(Item.PONumber) + KeyMark +
        IntToStr(Trunc(Item.PODate)) + KeyMark + IntToStr(Trunc(Item.DispatchDate));
      Key := Header + KeyMark + Product + KeyMark + IntToStr(Item.BoxTotal);
      if not ByKey.TryGetValue(Key, Group) then
      begin
        Group := TImportGroup.Create;
        FGroups.Add(Group);
        ByKey.Add(Key, Group);
        Group.HeaderKey := Header;
        Group.BaseKey := Header + KeyMark + Product;
        Group.CustomerKey := Customer;
        Group.AddressKey := Address;
        Group.ProductKey := Product;
        Group.Selected := True;
        AddName(mkCustomer, Customer, '', Item.CustomerName);
        if Customer <> '' then AddName(mkAddress, Address, Customer, Item.AddressText);
        AddName(mkProduct, Product, '', Item.LabelName);
      end;
      Group.Rows := Group.Rows + [Index];
    end;
  finally
    ByKey.Free;
  end;
end;

function TImportPlan.Names: TArray<TImportName>;
var
  Index: Integer;
begin
  SetLength(Result, Length(FNameOrder));
  for Index := 0 to High(FNameOrder) do Result[Index] := FNames[FNameOrder[Index]];
end;

procedure TImportPlan.SetName(const Value: TImportName);
var
  ID: string;
  Changed: Boolean;
  Other: TImportName;
begin
  ID := NameID(Value.Kind, Value.Key, Value.CustomerKey);
  if not FNames.ContainsKey(ID) then raise EImportNotReady.Create('That name is not in the file.');
  Changed := FNames[ID].ID <> Value.ID;
  FNames[ID] := Value;
  if (Value.Kind = mkCustomer) and Changed then
    // An address belongs to one customer, so its match no longer holds.
    for ID in FNameOrder do
    begin
      Other := FNames[ID];
      if (Other.Kind <> mkAddress) or (Other.CustomerKey <> Value.Key) then Continue;
      Other.ID := 0;
      Other.Revision := 0;
      Other.Display := '';
      Other.Chosen := False;
      Other.Note := '';
      FNames[ID] := Other;
    end;
end;

function TImportPlan.BoxNumber(Group: TImportGroup; RowIndex: Integer): Integer;
var
  Index: Integer;
begin
  if not Group.Renumbered then Exit(FRecords[RowIndex].BoxNo);
  Result := 0;
  for Index in Group.Rows do
    if not FRecords[Index].Skipped then
    begin
      Inc(Result);
      if Index = RowIndex then Exit;
    end;
  Result := 0;
end;

function TImportPlan.BoxesOf(Group: TImportGroup; out RowOrder: TArray<Integer>): TArray<TPackingBox>;
var
  Index, Row, Part: Integer;
  Largest: Int64;
  Component: TPackingComponent;
begin
  RowOrder := nil;
  Largest := 0;
  for Row in Group.Rows do
    if not FRecords[Row].Skipped then
    begin
      RowOrder := RowOrder + [Row];
      for Component in FRecords[Row].Components do Largest := Max(Largest, Component.UnitsPerRoll);
    end;
  if not Group.Renumbered then
    TArray.Sort<Integer>(RowOrder, TComparer<Integer>.Construct(
      function(const Left, Right: Integer): Integer
      begin
        Result := FRecords[Left].BoxNo - FRecords[Right].BoxNo;
        if Result = 0 then Result := Left - Right;
      end));
  SetLength(Result, Length(RowOrder));
  Group.HasPartialQuestion := False;
  for Index := 0 to High(RowOrder) do
  begin
    Row := RowOrder[Index];
    if Group.Renumbered then Result[Index].Number := Index + 1 else Result[Index].Number := FRecords[Row].BoxNo;
    Result[Index].Quantity := FRecords[Row].Quantity;
    Result[Index].Components := Copy(FRecords[Row].Components);
    for Part := 0 to High(Result[Index].Components) do
      if (Result[Index].Components[Part].RollCount = 1) and (Result[Index].Components[Part].UnitsPerRoll < Largest) then
      begin
        Group.HasPartialQuestion := True;
        Result[Index].Components[Part].IsPartialRoll := Group.PartialDecision = pdPartialRolls;
      end;
  end;
end;

procedure TImportPlan.CheckGroup(Group: TImportGroup);
var
  Row, Index, Total, Seen: Integer;
  Text: string;
  Boxes: TArray<TPackingBox>;
  Order, Missing, Wrong, Unread: TArray<Integer>;
  Conflict: Boolean;
  Quantity, Sum: Int64;
  Component: TPackingComponent;

  procedure AddRowTexts(Notices: Boolean);
  var
    Item: Integer;
    ByText: TDictionary<string, TArray<Integer>>;
    Order, Source: TArray<string>;
    Found: TArray<Integer>;
    Line: string;
  begin
    ByText := TDictionary<string, TArray<Integer>>.Create;
    try
      Order := nil;
      for Item in Group.Rows do
      begin
        if FRecords[Item].Skipped then Continue;
        if Notices then Source := FRecords[Item].Notices else Source := FRecords[Item].Errors;
        for Line in Source do
        begin
          if not ByText.TryGetValue(Line, Found) then
          begin
            Found := nil;
            Order := Order + [Line];
          end;
          ByText.AddOrSetValue(Line, Found + [FRecords[Item].SourceRow]);
        end;
      end;
      for Line in Order do
        if Notices then
          Group.Notices := Group.Notices + [RowsText(ByText[Line]) + ': ' + Line]
        else
          Group.Errors := Group.Errors + [RowsText(ByText[Line]) + ': ' + Line];
    finally
      ByText.Free;
    end;
  end;

  procedure RequireName(Kind: TImportMasterKind; const Key, CustomerKey, What: string);
  var
    Name: TImportName;
  begin
    if not FNames.TryGetValue(NameID(Kind, Key, CustomerKey), Name) then Exit; // Reported on its rows.
    if Name.ID > 0 then Exit;
    if Name.Note <> '' then
      Group.Errors := Group.Errors + [Name.Note]
    else
      Group.Errors := Group.Errors + ['No ' + What + ' in Masters is exactly "' + NormalizeImportText(Name.Text) +
        '". Choose one, or add it in Masters.'];
  end;

begin
  Group.Errors := nil;
  Group.Notices := nil;
  Group.ActiveRows := 0;
  Boxes := BoxesOf(Group, Order);
  Group.ActiveRows := Length(Order);
  if Group.ActiveRows = 0 then Exit;

  AddRowTexts(False);
  RequireName(mkCustomer, Group.CustomerKey, '', 'customer');
  RequireName(mkAddress, Group.AddressKey, Group.CustomerKey, 'delivery address of this customer');
  RequireName(mkProduct, Group.ProductKey, '', 'product');

  if Group.Renumbered then
    Group.Notices := Group.Notices + ['The boxes were renumbered 1 to ' + IntToStr(Length(Order)) + ' in file order.']
  else
  begin
    Total := FRecords[Order[0]].BoxTotal;
    Conflict := False;
    for Row in Order do Conflict := Conflict or (FRecords[Row].BoxTotal <> Total);
    if Conflict then
      Group.Errors := Group.Errors + ['The rows give different box totals.']
    else if Total > 0 then
    begin
      Index := 0;
      while Index <= High(Order) do
      begin
        Seen := Index;
        while (Seen < High(Order)) and (FRecords[Order[Seen + 1]].BoxNo = FRecords[Order[Index]].BoxNo) do Inc(Seen);
        if (Seen > Index) and (FRecords[Order[Index]].BoxNo > 0) then
        begin
          Wrong := nil;
          for Row := Index to Seen do Wrong := Wrong + [FRecords[Order[Row]].SourceRow];
          Group.Errors := Group.Errors + [Format('%s are all box %d of %d.',
            [RowsText(Wrong), FRecords[Order[Index]].BoxNo, Total])];
        end;
        if FRecords[Order[Index]].BoxNo > Total then
          Group.Errors := Group.Errors + [Format('Row %d is box %d, but there are only %d boxes.',
            [FRecords[Order[Index]].SourceRow, FRecords[Order[Index]].BoxNo, Total])];
        Index := Seen + 1;
      end;
      Missing := nil;
      Index := 0;
      Seen := 1;
      while (Seen <= Total) and (Length(Missing) < 50) do
      begin
        while (Index <= High(Order)) and (FRecords[Order[Index]].BoxNo < Seen) do Inc(Index);
        if (Index > High(Order)) or (FRecords[Order[Index]].BoxNo <> Seen) then Missing := Missing + [Seen];
        Inc(Seen);
      end;
      if Length(Missing) > 0 then
      begin
        Text := RowsText(Missing);
        Text := Copy(Text, Pos(' ', Text) + 1, MaxInt);
        if Length(Missing) = 1 then
          Group.Errors := Group.Errors + [Format('Box %s of %d is missing.', [Text, Total])]
        else
          Group.Errors := Group.Errors + [Format('Boxes %s of %d are missing.', [Text, Total])];
      end;
    end;
  end;

  Unread := nil;
  Wrong := nil;
  Quantity := 0;
  for Row in Group.Rows do
  begin
    if FRecords[Row].Skipped then Continue;
    Inc(Quantity, FRecords[Row].Quantity);
    if FRecords[Row].PackingEntered then
      Group.Notices := Group.Notices + ['Row ' + IntToStr(FRecords[Row].SourceRow) + ': the packing was entered by hand.'];
    if FRecords[Row].PackingText = '' then Continue;
    if FRecords[Row].Components = nil then
    begin
      Unread := Unread + [FRecords[Row].SourceRow];
      Continue;
    end;
    Sum := 0;
    for Component in FRecords[Row].Components do
      if (Component.RollCount <= High(Int64) div Component.UnitsPerRoll) and
         (Sum <= High(Int64) - Component.RollCount * Component.UnitsPerRoll) then
        Inc(Sum, Component.RollCount * Component.UnitsPerRoll)
      else
      begin
        Sum := -1;
        Break;
      end;
    if (FRecords[Row].Quantity > 0) and (Sum <> FRecords[Row].Quantity) then
      Wrong := Wrong + [FRecords[Row].SourceRow];
  end;
  if Length(Unread) > 0 then
    Group.Errors := Group.Errors + [RowsText(Unread) + ': the packing text is not understood. Enter the packing.'];
  if Length(Wrong) > 0 then
    Group.Errors := Group.Errors + [RowsText(Wrong) + ': the packing does not add up to the quantity.'];

  if Group.HasPartialQuestion then
    case Group.PartialDecision of
      pdAsk: Group.Errors := Group.Errors + ['One roll holds fewer labels than the others. Say whether it is a partial roll.'];
      pdPartialRolls: Group.Notices := Group.Notices + ['The smaller single rolls are confirmed as partial rolls.'];
      pdFullRolls: Group.Notices := Group.Notices + ['The smaller single rolls are confirmed as full rolls of another size.'];
    end;

  if (Group.ProductKey <> '') and (Group.CustomerKey <> '') and (FSiblings[Group.BaseKey] > 1) then
    if Group.KeepSeparate then
      Group.Notices := Group.Notices + ['The same product is a separate item elsewhere in this dispatch.']
    else
      Group.Errors := Group.Errors +
        ['The same product is in another item of this dispatch. Join them, or keep them separate.'];

  if Length(Group.Errors) = 0 then
    try
      ValidateItemPacking(Quantity, Boxes, FLimits.Packing, Group.PartialDecision = pdPartialRolls);
      for Index := 0 to High(Boxes) do
        if Length(FormatPackingText(Boxes[Index])) > 500 then
          raise EPackingValidation.Create('The packing of one box is too long.');
    except
      on E: EPackingValidation do Group.Errors := [E.Message];
    end;
  AddRowTexts(True);
end;

procedure TImportPlan.Check;
var
  Group: TImportGroup;
  Row, Count: Integer;
begin
  FSiblings.Clear;
  for Group in FGroups do
  begin
    Group.ActiveRows := 0;
    for Row in Group.Rows do Inc(Group.ActiveRows, Ord(not FRecords[Row].Skipped));
    if not FSiblings.TryGetValue(Group.BaseKey, Count) then Count := 0;
    FSiblings.AddOrSetValue(Group.BaseKey, Count + Ord(Group.ActiveRows > 0));
  end;
  for Group in FGroups do CheckGroup(Group);
end;

function TImportPlan.GroupOfRows(const RowIndexes: TArray<Integer>): TImportGroup;
var
  Group: TImportGroup;
  Row: Integer;
begin
  Result := nil;
  if Length(RowIndexes) = 0 then raise EImportNotReady.Create('Select one or more rows.');
  for Group in FGroups do
    if TArray.Contains<Integer>(Group.Rows, RowIndexes[0]) then Result := Group;
  if Result <> nil then
    for Row in RowIndexes do
      if not TArray.Contains<Integer>(Result.Rows, Row) then Result := nil;
  if Result = nil then raise EImportNotReady.Create('Select rows of one item.');
end;

procedure TImportPlan.SetSkipped(const RowIndexes: TArray<Integer>; Skipped: Boolean);
var
  Row: Integer;
begin
  GroupOfRows(RowIndexes);
  for Row in RowIndexes do FRecords[Row].Skipped := Skipped;
  Check;
end;

procedure TImportPlan.SetPacking(const RowIndexes: TArray<Integer>; const Text: string);
var
  Row: Integer;
  Components: TArray<TPackingComponent>;
begin
  GroupOfRows(RowIndexes);
  if not TryParsePacking(Text, Components) then
    raise EImportNotReady.Create('Enter the packing as rolls x labels, for example 5 x 1500 + 1 x 500.');
  for Row in RowIndexes do
  begin
    FRecords[Row].Components := Copy(Components);
    FRecords[Row].PackingEntered := True;
  end;
  Check;
end;

procedure TImportPlan.Renumber(Group: TImportGroup);
begin
  Group.Renumbered := True;
  Check;
end;

procedure TImportPlan.DecidePartial(Group: TImportGroup; Decision: TPartialDecision);
begin
  Group.PartialDecision := Decision;
  Check;
end;

procedure TImportPlan.KeepSeparate(Group: TImportGroup);
var
  Other: TImportGroup;
begin
  Group.KeepSeparate := True;
  for Other in MergeTargets(Group) do Other.KeepSeparate := True;
  Check;
end;

procedure TImportPlan.Split(const RowIndexes: TArray<Integer>);
var
  Group, Added: TImportGroup;
  Row: Integer;
  Kept, Moved: TArray<Integer>;
begin
  Group := GroupOfRows(RowIndexes);
  for Row in Group.Rows do
    if TArray.Contains<Integer>(RowIndexes, Row) then Moved := Moved + [Row] else Kept := Kept + [Row];
  if Length(Kept) = 0 then raise EImportNotReady.Create('Leave at least one row in the item.');
  Added := TImportGroup.Create;
  FGroups.Insert(FGroups.IndexOf(Group) + 1, Added);
  Added.BaseKey := Group.BaseKey;
  Added.HeaderKey := Group.HeaderKey;
  Added.CustomerKey := Group.CustomerKey;
  Added.AddressKey := Group.AddressKey;
  Added.ProductKey := Group.ProductKey;
  Added.Selected := Group.Selected;
  Added.Rows := Moved;
  Added.KeepSeparate := True;
  Group.Rows := Kept;
  Group.KeepSeparate := True;
  Group.Renumbered := False;
  Group.PartialDecision := pdAsk;
  Check;
end;

function TImportPlan.MergeTargets(Group: TImportGroup): TArray<TImportGroup>;
var
  Other: TImportGroup;
begin
  Result := nil;
  if (Group.ProductKey = '') or (Group.CustomerKey = '') then Exit;
  for Other in FGroups do
    if (Other <> Group) and (Other.ActiveRows > 0) and (Other.BaseKey = Group.BaseKey) then Result := Result + [Other];
end;

procedure TImportPlan.Merge(Group: TImportGroup);
var
  Other: TImportGroup;
  Targets: TArray<TImportGroup>;
begin
  Targets := MergeTargets(Group);
  if Length(Targets) = 0 then
    raise EImportNotReady.Create('No other item has the same product, customer, address, PO and dates.');
  for Other in Targets do
  begin
    Group.Rows := Group.Rows + Other.Rows;
    FGroups.Remove(Other);
  end;
  TArray.Sort<Integer>(Group.Rows);
  Group.KeepSeparate := False;
  Group.Renumbered := False;
  Group.PartialDecision := pdAsk;
  Check;
end;

function DateText(Value: TDateTime): string;
begin
  Result := '';
  if Value > 0 then Result := FormatDateTime('yyyy"-"mm"-"dd', Value);
end;

function TImportPlan.MappingJSON: string;
var
  Json, Columns: TJSONObject;
  Field: TImportField;
begin
  Json := TJSONObject.Create;
  try
    Json.AddPair('version', TJSONNumber.Create(ImportFormatVersion));
    Json.AddPair('dayFirst', TJSONBool.Create(FOptions.DayFirst));
    Json.AddPair('savedResults', TJSONBool.Create(FOptions.UseSavedResults));
    Columns := TJSONObject.Create;
    Json.AddPair('columns', Columns);
    for Field := Low(TImportField) to High(TImportField) do
      Columns.AddPair(ImportFieldNames[Field], ImportColumnName(FOptions.Mapping[Field]) + ' ' +
        Copy(FHeadings[Ord(Field)], 1, 60));
    Result := Json.ToJSON;
  finally
    Json.Free;
  end;
end;

function TImportPlan.NormalizedJSON(const Item: TImportRecord): string;
var
  Json: TJSONObject;
begin
  Json := TJSONObject.Create;
  try
    Json.AddPair('schemaVersion', TJSONNumber.Create(ImportFormatVersion));
    Json.AddPair('sourceRow', TJSONNumber.Create(Item.SourceRow));
    Json.AddPair('labelName', Item.LabelName);
    Json.AddPair('quantity', TJSONNumber.Create(Item.Quantity));
    Json.AddPair('packing', Item.PackingText);
    Json.AddPair('boxNo', TJSONNumber.Create(Item.BoxNo));
    Json.AddPair('boxTotal', TJSONNumber.Create(Item.BoxTotal));
    Json.AddPair('customerName', Item.CustomerName);
    Json.AddPair('deliveryAddress', Item.AddressText);
    Json.AddPair('dispatchDate', DateText(Item.DispatchDate));
    Json.AddPair('poNo', Item.PONumber);
    Json.AddPair('poDate', DateText(Item.PODate));
    Result := Json.ToJSON;
  finally
    Json.Free;
  end;
end;

function TImportPlan.BuildRequest(const SourceHash, SourceName, SheetName: string;
  AllowRepeat: Boolean): TImportRequest;
var
  Group: TImportGroup;
  Headers: TDictionary<string, Integer>;
  Header, Text: string;
  Row, DraftIndex, LineIndex, Box: Integer;
  Order: TArray<Integer>;
  Boxes: TArray<TPackingBox>;
  Draft: TDispatchDraft;
  Line: TDispatchDraftLine;
  Customer, Address, Product: TImportName;
  First: TImportRecord;
begin
  Check;
  Result := Default(TImportRequest);
  Result.BatchID := TGUID.NewGuid;
  Result.SourceHash := SourceHash;
  Result.SourceName := SourceName;
  Result.SheetName := SheetName;
  Result.MappingJSON := MappingJSON;
  Result.AllowRepeat := AllowRepeat;
  SetLength(Result.Rows, Length(FRecords));
  Headers := TDictionary<string, Integer>.Create;
  try
    for Group in FGroups do
    begin
      if Group.Selected and (Group.ActiveRows > 0) and not Group.Ready then
        raise EImportNotReady.CreateFmt('Item %d still has problems. Solve them, or clear its tick to leave it out.',
          [FGroups.IndexOf(Group) + 1]);
      Text := string.Join(' ', Group.Notices + Group.Errors);
      if Length(Text) > 1000 then
      begin
        SetLength(Text, 997);
        if Text[997].IsHighSurrogate then SetLength(Text, 996);
        Text := Text + '...';
      end;
      for Row in Group.Rows do
      begin
        Result.Rows[Row].SourceRow := FRecords[Row].SourceRow;
        Result.Rows[Row].RawJSON := FRecords[Row].RawJSON;
        Result.Rows[Row].NormalizedJSON := NormalizedJSON(FRecords[Row]);
        Result.Rows[Row].IssueText := Text;
        Result.Rows[Row].DraftIndex := -1;
        Result.Rows[Row].LineIndex := -1;
        if FRecords[Row].Skipped then
          Result.Rows[Row].Status := rsSkipped
        else if not Group.Selected then
          Result.Rows[Row].Status := rsNotSelected;
      end;
      if not Group.Selected or (Group.ActiveRows = 0) then Continue;

      Boxes := BoxesOf(Group, Order);
      First := FRecords[Order[0]];
      Customer := FNames[NameID(mkCustomer, Group.CustomerKey, '')];
      Address := FNames[NameID(mkAddress, Group.AddressKey, Group.CustomerKey)];
      Product := FNames[NameID(mkProduct, Group.ProductKey, '')];
      // Two spellings of one customer or address still make one dispatch.
      Header := Format('%d %d %d %d ', [Customer.ID, Address.ID, Trunc(First.PODate), Trunc(First.DispatchDate)]) +
        KeyOf(First.PONumber);
      if not Headers.TryGetValue(Header, DraftIndex) then
      begin
        Draft := Default(TDispatchDraft);
        Draft.DraftID := TGUID.NewGuid;
        Draft.CustomerID := Customer.ID;
        Draft.AddressID := Address.ID;
        Draft.PONumber := First.PONumber;
        Draft.HasPODate := True;
        Draft.PODate := First.PODate;
        Draft.HasDispatchDate := True;
        Draft.DispatchDate := First.DispatchDate;
        DraftIndex := Length(Result.Drafts);
        Result.Drafts := Result.Drafts + [Draft];
        Headers.Add(Header, DraftIndex);
      end;
      Line := Default(TDispatchDraftLine);
      Line.LineID := TGUID.NewGuid;
      Line.ProductID := Product.ID;
      Line.ProductRevision := Product.Revision;
      Line.LabelName := Product.Display;
      Line.PartialRollConfirmed := Group.HasPartialQuestion and (Group.PartialDecision = pdPartialRolls);
      Line.Boxes := Boxes;
      for Box := 0 to High(Boxes) do Inc(Line.Quantity, Boxes[Box].Quantity);
      LineIndex := Length(Result.Drafts[DraftIndex].Lines);
      if LineIndex >= FLimits.MaxLines then
        raise EImportNotReady.CreateFmt('One dispatch would have more than %d items. Leave some items out and ' +
          'import them separately.', [FLimits.MaxLines]);
      Result.Drafts[DraftIndex].Lines := Result.Drafts[DraftIndex].Lines + [Line];
      for Box := 0 to High(Order) do
      begin
        Result.Rows[Order[Box]].Status := rsImported;
        Result.Rows[Order[Box]].DraftIndex := DraftIndex;
        Result.Rows[Order[Box]].LineIndex := LineIndex;
        Result.Rows[Order[Box]].BoxNo := Boxes[Box].Number;
      end;
    end;
  finally
    Headers.Free;
  end;
  if Length(Result.Drafts) = 0 then raise EImportNotReady.Create('Tick at least one item to import.');
end;

constructor TDispatchImportService.Create(Drafts: TDispatchDraftService; const Store: IDispatchImportStore);
begin
  inherited Create;
  FDrafts := Drafts;
  FStore := Store;
end;

destructor TDispatchImportService.Destroy;
begin
  FDrafts.Free;
  inherited;
end;

procedure TDispatchImportService.CheckCancelled;
begin
  if FCancelled then raise EImportNotReady.Create('Stopped. Choose Check Masters again to continue.');
end;

function TDispatchImportService.Refresh(const Names: TArray<TImportName>): TArray<TImportName>;
var
  Index, Other: Integer;
  Criteria: TMasterSearch;
  Customers: TArray<TCustomerMaster>;
  Addresses: TArray<TDeliveryAddressMaster>;
  Products: TArray<TProductMaster>;
  State: TMasterState;
  CustomerID: Int64;

  procedure Forget(var Name: TImportName);
  begin
    Name.ID := 0;
    Name.Revision := 0;
    Name.Display := '';
    Name.Chosen := False;
  end;

begin
  Result := Copy(Names);
  for Index := 0 to High(Result) do
  begin
    Result[Index].Note := '';
    if Result[Index].ID <= 0 then Continue;
    // An exact match must still be exact, so it is looked up again; only a choice keeps its record.
    if not Result[Index].Chosen then
    begin
      Forget(Result[Index]);
      Continue;
    end;
    CheckCancelled;
    Criteria := Default(TMasterSearch);
    Criteria.AfterID := Result[Index].ID - 1;
    State := Default(TMasterState);
    case Result[Index].Kind of
      mkCustomer:
        begin
          Customers := FDrafts.FindCustomers(Criteria);
          if Length(Customers) > 0 then State := Customers[0].State;
          if State.Key.ID = Result[Index].ID then
            Result[Index].Display := Customers[0].Code + ' - ' + Customers[0].Name;
        end;
      mkAddress:
        begin
          CustomerID := 0;
          for Other := 0 to High(Names) do
            if (Names[Other].Kind = mkCustomer) and (Names[Other].Key = Result[Index].CustomerKey) then
              CustomerID := Names[Other].ID;
          Addresses := FDrafts.FindAddresses(CustomerID, Criteria);
          if Length(Addresses) > 0 then State := Addresses[0].State;
          if State.Key.ID = Result[Index].ID then
            Result[Index].Display := NormalizeImportText(Addresses[0].AddressText);
        end;
      mkProduct:
        begin
          Products := FDrafts.FindProducts(Criteria);
          if Length(Products) > 0 then State := Products[0].State;
          if State.Key.ID = Result[Index].ID then
            Result[Index].Display := Products[0].Code + ' - ' + Products[0].LabelName;
        end;
    end;
    if State.Key.ID = Result[Index].ID then
      Result[Index].Revision := State.Key.Revision
    else
      Forget(Result[Index]);
  end;
end;

function TDispatchImportService.Match(const Names: TArray<TImportName>): TArray<TImportName>;
type
  TFoundMaster = record
    ID: Int64; // -1: more than one record has this name.
    Revision: Integer;
    Display: string;
  end;
  TMasterIndex = TDictionary<string, TFoundMaster>;
const
  MaxPages = 20;
  PageSize = 100;
var
  CustomerIDs: TDictionary<string, Int64>;
  Indexes: TObjectDictionary<string, TMasterIndex>;
  Index: Integer;

  function LongestWord(const Key: string): string;
  var
    Word: string;
  begin
    Result := '';
    for Word in Key.Split([' ']) do
      if Length(Word) > Length(Result) then Result := Word;
    Result := Copy(Result, 1, 200);
  end;

  procedure Add(Found: TMasterIndex; const Name: string; const State: TMasterState; const Display: string);
  var
    Item: TFoundMaster;
    Key: string;
  begin
    Key := KeyOf(Name);
    if not Found.TryGetValue(Key, Item) then
    begin
      Item.ID := State.Key.ID;
      Item.Revision := State.Key.Revision;
      Item.Display := Display;
    end
    else if Item.ID <> State.Key.ID then
      Item.ID := -1;
    Found.AddOrSetValue(Key, Item);
  end;

  // Every search opens its own verified connection, so pages are worth saving.
  // Returns False when there are more records than Pages holds.
  function Load(Found: TMasterIndex; Kind: TImportMasterKind; CustomerID: Int64; const Term: string;
    Pages: Integer): Boolean;
  var
    Criteria: TMasterSearch;
    Page, Count: Integer;
    Customer: TCustomerMaster;
    Address: TDeliveryAddressMaster;
    Product: TProductMaster;
  begin
    Criteria := Default(TMasterSearch);
    Criteria.Term := Term;
    for Page := 1 to Pages do
    begin
      CheckCancelled;
      Count := 0;
      case Kind of
        mkCustomer:
          for Customer in FDrafts.FindCustomers(Criteria) do
          begin
            Inc(Count);
            Criteria.AfterID := Customer.State.Key.ID;
            Add(Found, Customer.Name, Customer.State, Customer.Code + ' - ' + Customer.Name);
            Add(Found, Customer.Code, Customer.State, Customer.Code + ' - ' + Customer.Name);
          end;
        mkAddress:
          for Address in FDrafts.FindAddresses(CustomerID, Criteria) do
          begin
            Inc(Count);
            Criteria.AfterID := Address.State.Key.ID;
            Add(Found, Address.AddressText, Address.State, NormalizeImportText(Address.AddressText));
          end;
        mkProduct:
          for Product in FDrafts.FindProducts(Criteria) do
          begin
            Inc(Count);
            Criteria.AfterID := Product.State.Key.ID;
            Add(Found, Product.LabelName, Product.State, Product.Code + ' - ' + Product.LabelName);
            Add(Found, Product.Code, Product.State, Product.Code + ' - ' + Product.LabelName);
            Add(Found, Product.Code + ' ' + Product.LabelName, Product.State, Product.Code + ' - ' + Product.LabelName);
          end;
      end;
      if Count < PageSize then Exit(True);
    end;
    Result := False;
  end;

  // Reads a whole list once when that costs less than searching for each name.
  procedure LoadList(Kind: TImportMasterKind);
  var
    Name: TImportName;
    Wanted: Integer;
    Found: TMasterIndex;
  begin
    Wanted := 0;
    for Name in Result do
      if (Name.Kind = Kind) and (Name.ID = 0) then Inc(Wanted);
    if Wanted < 4 then Exit;
    Found := TMasterIndex.Create;
    try
      if Load(Found, Kind, 0, '', Wanted div 2) then
      begin
        Indexes.Add(NameID(Kind, '', ''), Found);
        Found := nil;
      end;
    finally
      Found.Free;
    end;
  end;

  procedure Match(var Name: TImportName; CustomerID: Int64);
  var
    Found: TMasterIndex;
    Item: TFoundMaster;
    ListID, Term: string;
    Complete: Boolean;
  begin
    if Name.ID <> 0 then Exit;
    Name.Note := '';
    ListID := NameID(Name.Kind, '', Name.CustomerKey);
    Complete := True;
    if not Indexes.TryGetValue(ListID, Found) then
    begin
      Term := '';
      if Name.Kind <> mkAddress then
      begin
        ListID := NameID(Name.Kind, Name.Key, '');
        Term := LongestWord(Name.Key);
      end;
      Found := TMasterIndex.Create;
      Indexes.Add(ListID, Found);
      Complete := Load(Found, Name.Kind, CustomerID, Term, MaxPages);
      // An unfinished list cannot prove that a name is the only one.
      if not Complete then Indexes.Remove(ListID);
    end;
    if Complete and not Found.TryGetValue(Name.Key, Item) then Exit;
    if Complete and (Item.ID > 0) then
    begin
      Name.ID := Item.ID;
      Name.Revision := Item.Revision;
      Name.Display := Item.Display;
    end
    else
      Name.Note := 'More than one record in Masters could be "' + NormalizeImportText(Name.Text) + '". Choose one.';
  end;

var
  CustomerID: Int64;
begin
  Result := Copy(Names);
  Indexes := nil;
  CustomerIDs := TDictionary<string, Int64>.Create;
  try
    Indexes := TObjectDictionary<string, TMasterIndex>.Create([doOwnsValues]);
    LoadList(mkCustomer);
    LoadList(mkProduct);
    for Index := 0 to High(Result) do
      if Result[Index].Kind = mkCustomer then
      begin
        Match(Result[Index], 0);
        CustomerIDs.Add(Result[Index].Key, Result[Index].ID);
      end;
    for Index := 0 to High(Result) do
      if Result[Index].Kind = mkProduct then
        Match(Result[Index], 0)
      else if (Result[Index].Kind = mkAddress) and CustomerIDs.TryGetValue(Result[Index].CustomerKey, CustomerID) then
        if CustomerID > 0 then
          Match(Result[Index], CustomerID)
        else
          Result[Index].Note := 'Choose the customer first, then the delivery address.';
  finally
    Indexes.Free;
    CustomerIDs.Free;
  end;
end;

function ImportReport(const Request: TImportRequest; const Numbers: TArray<string>): string;
const
  Statuses: array[TImportRowStatus] of string = ('Imported', 'Skipped', 'Not selected');
var
  Builder: TStringBuilder;
  Row: TImportRequestRow;
  Line: TDispatchDraftLine;

  procedure Add(const Values: array of string);
  var
    Index: Integer;
  begin
    for Index := 0 to High(Values) do
    begin
      if Index > 0 then Builder.Append(',');
      Builder.Append(SafeCsvField(Values[Index]));
    end;
    Builder.Append(#13#10);
  end;

begin
  Builder := TStringBuilder.Create;
  try
    Add(['File', Request.SourceName]);
    Add(['Sheet', Request.SheetName]);
    Add(['File SHA-256', Request.SourceHash]);
    Add(['Import', GUIDToString(Request.BatchID)]);
    Add(['Source row', 'Result', 'Dispatch', 'Item', 'Product', 'Box', 'Boxes', 'Quantity', 'Notes', 'Original cells']);
    for Row in Request.Rows do
      if Row.Status = rsImported then
      begin
        Line := Request.Drafts[Row.DraftIndex].Lines[Row.LineIndex];
        Add([IntToStr(Row.SourceRow), Statuses[Row.Status], Numbers[Row.DraftIndex], IntToStr(Row.LineIndex + 1),
          Line.LabelName, IntToStr(Row.BoxNo), IntToStr(Length(Line.Boxes)),
          IntToStr(Line.Boxes[Row.BoxNo - 1].Quantity), Row.IssueText, Row.RawJSON]);
      end
      else
        Add([IntToStr(Row.SourceRow), Statuses[Row.Status], '', '', '', '', '', '', Row.IssueText, Row.RawJSON]);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

end.

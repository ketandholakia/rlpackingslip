unit RL.ImportTable;

interface

uses
  System.SysUtils, RL.ImportXml;

const
  MaxImportFileBytes = 20 * 1024 * 1024;
  MaxImportRows = 10000;    // Filled rows below the headings.
  MaxImportColumns = 256;
  MaxImportCellText = 4000;

type
  TImportCellKind = (ckBlank, ckText, ckNumber, ckDate, ckOther);

  TImportCell = record
    Kind: TImportCellKind;
    Text: string;            // Exactly what the file holds, before any conversion.
    Date: TDateTime;         // For ckDate.
    IsFormula: Boolean;      // Text is the result Excel saved, not the formula.
    PaddedByFormat: Boolean; // The cell format shows leading zeros that Text lacks.
  end;

  TImportRow = record
    SourceRow: Integer;      // As numbered by Excel; for CSV, the record number.
    Hidden: Boolean;
    Cells: TArray<TImportCell>;
    function Cell(Column: Integer): TImportCell;
  end;

  TImportSheet = record
    Name: string;
    Hidden: Boolean;
  end;

  TImportTable = record
    Rows: TArray<TImportRow>; // Filled rows only. The first one holds the headings.
  end;

  IImportFile = interface
    function Sheets: TArray<TImportSheet>;
    function ReadSheet(Index: Integer): TImportTable;
  end;

function ReadCsvTable(const Bytes: TBytes; Separator: Char): TImportTable;
// Quotes a value for CSV and stops a spreadsheet from running it as a formula.
function SafeCsvField(const Value: string): string;

implementation

function TImportRow.Cell(Column: Integer): TImportCell;
begin
  if (Column >= 0) and (Column < Length(Cells)) then
    Result := Cells[Column]
  else
    Result := Default(TImportCell);
end;

function SafeCsvField(const Value: string): string;
begin
  Result := Value;
  if (Result <> '') and CharInSet(Result[1], ['=', '+', '-', '@', #9, #13]) then Result := '''' + Result;
  Result := '"' + StringReplace(Result, '"', '""', [rfReplaceAll]) + '"';
end;

function ReadCsvTable(const Bytes: TBytes; Separator: Char): TImportTable;
var
  Text: string;
  Index, Start, RecordNumber, RowCount: Integer;
  Row: TImportRow;
  Filled, Quoted: Boolean;
  Builder: TStringBuilder;

  procedure Fail(const MessageText: string);
  begin
    raise EImportFile.CreateFmt('Record %d: %s', [RecordNumber, MessageText]);
  end;

  procedure AddField(const Value: string);
  var
    Count: Integer;
  begin
    Count := Length(Row.Cells);
    if Count >= MaxImportColumns then Fail('there are too many columns.');
    if Length(Value) > MaxImportCellText then Fail('a field is too long.');
    SetLength(Row.Cells, Count + 1);
    if Trim(Value) = '' then Exit;
    Row.Cells[Count].Kind := ckText;
    Row.Cells[Count].Text := Value;
    Filled := True;
  end;

  procedure EndRecord;
  begin
    if Filled then
    begin
      if RowCount > MaxImportRows then
        raise EImportFile.CreateFmt('The file has more than %d rows. Split it into smaller files.', [MaxImportRows]);
      if RowCount = Length(Result.Rows) then SetLength(Result.Rows, RowCount * 2 + 32);
      Row.SourceRow := RecordNumber;
      Result.Rows[RowCount] := Row;
      Inc(RowCount);
    end;
    Row := Default(TImportRow);
    Filled := False;
    Inc(RecordNumber);
  end;

begin
  Result := Default(TImportTable);
  if Length(Bytes) > MaxImportFileBytes then raise EImportFile.Create('The file is larger than 20 MB.');
  Text := DecodeImportText(Bytes, False);
  if Pos(#0, Text) > 0 then raise EImportFile.Create('The file is not a text file.');
  Row := Default(TImportRow);
  Filled := False;
  RowCount := 0;
  RecordNumber := 1;
  Index := 1;
  Builder := TStringBuilder.Create;
  try
    while Index <= Length(Text) do
    begin
      Quoted := Text[Index] = '"';
      if Quoted then
      begin
        Builder.Clear;
        Inc(Index);
        repeat
          Start := Index;
          Index := Pos('"', Text, Index);
          if Index = 0 then Fail('a quotation mark is not closed.');
          Builder.Append(Text, Start - 1, Index - Start);
          Inc(Index);
          if (Index > Length(Text)) or (Text[Index] <> '"') then Break;
          Builder.Append('"');
          Inc(Index);
        until False;
        AddField(Builder.ToString);
        if (Index <= Length(Text)) and (Text[Index] <> Separator) and not CharInSet(Text[Index], [#10, #13]) then
          Fail('there is text after a closing quotation mark.');
      end
      else
      begin
        Start := Index;
        while (Index <= Length(Text)) and (Text[Index] <> Separator) and not CharInSet(Text[Index], [#10, #13]) do
        begin
          if Text[Index] = '"' then Fail('a quotation mark is inside an unquoted field.');
          Inc(Index);
        end;
        AddField(Copy(Text, Start, Index - Start));
      end;
      if Index > Length(Text) then Break;
      if Text[Index] = Separator then
      begin
        Inc(Index);
        if Index > Length(Text) then AddField('');
        Continue;
      end;
      if (Text[Index] = #13) and (Index < Length(Text)) and (Text[Index + 1] = #10) then Inc(Index);
      Inc(Index);
      EndRecord;
    end;
    EndRecord;
  finally
    Builder.Free;
  end;
  SetLength(Result.Rows, RowCount);
end;

end.

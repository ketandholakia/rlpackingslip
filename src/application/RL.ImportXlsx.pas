unit RL.ImportXlsx;

interface

uses
  System.SysUtils, RL.ImportTable;

// Reads an .xlsx workbook from memory. Macros, links, pictures and formulas are
// never followed or run, and nothing is written to disk.
function OpenXlsx(const Bytes: TBytes): IImportFile;

implementation

uses
  System.Classes, System.Math, System.StrUtils, System.Zip, System.ZLib, System.Generics.Collections, RL.ImportXml;

const
  MaxEntries = 2000;
  MaxPartBytes = 64 * 1024 * 1024;
  MaxAllPartsBytes = 128 * 1024 * 1024;
  MaxSharedStrings = 200000;
  MaxStyles = 70000;
  ExcelLastSerial = 2958465; // 31 December 9999.

type
  TCellStyle = record
    IsDate, IsPadded: Boolean;
    PadWidth: Integer;
  end;

  TXlsxFile = class(TInterfacedObject, IImportFile)
  private
    FStream: TBytesStream;
    FZip: TZipFile;
    FParts: TDictionary<string, Integer>;
    FReadBytes: Int64;
    FSheets: TArray<TImportSheet>;
    FSheetParts: TArray<string>;
    FStrings: TArray<string>;
    FStyles: TArray<TCellStyle>;
    FUses1904, FHasStrings, FHasStyles: Boolean;
    FStringsPart, FStylesPart: string;
    procedure IndexParts;
    function ReadPart(const Name: string): TBytes;
    function OpenPart(const Name: string): TXmlScanner;
    procedure ReadWorkbook;
    procedure ReadStrings;
    procedure ReadStyles;
    function CellFrom(const CellType, Value: string; Style: Integer; IsFormula: Boolean): TImportCell;
  public
    constructor Create(const Bytes: TBytes);
    destructor Destroy; override;
    function Sheets: TArray<TImportSheet>;
    function ReadSheet(Index: Integer): TImportTable;
  end;

procedure Damaged;
begin
  raise EImportFile.Create('The workbook is damaged or uses unsupported content.');
end;

function OpenXlsx(const Bytes: TBytes): IImportFile;
begin
  Result := TXlsxFile.Create(Bytes);
end;

constructor TXlsxFile.Create(const Bytes: TBytes);
begin
  inherited Create;
  if Length(Bytes) > MaxImportFileBytes then raise EImportFile.Create('The file is larger than 20 MB.');
  if (Length(Bytes) >= 4) and (Bytes[0] = $D0) and (Bytes[1] = $CF) and (Bytes[2] = $11) and (Bytes[3] = $E0) then
    raise EImportFile.Create('The workbook has a password or is in the old .xls format. ' +
      'Remove the password and save it as .xlsx.');
  if (Length(Bytes) < 4) or (Bytes[0] <> Ord('P')) or (Bytes[1] <> Ord('K')) then
    raise EImportFile.Create('The file is not an Excel .xlsx workbook.');
  FParts := TDictionary<string, Integer>.Create;
  FStream := TBytesStream.Create(Bytes);
  FZip := TZipFile.Create;
  try
    FZip.Open(FStream, zmRead);
    IndexParts;
    ReadWorkbook;
  except
    on EImportFile do raise;
    on Exception do Damaged;
  end;
end;

destructor TXlsxFile.Destroy;
begin
  FZip.Free;
  FStream.Free;
  FParts.Free;
  inherited;
end;

procedure TXlsxFile.IndexParts;
var
  Index: Integer;
  Name: string;
begin
  if FZip.FileCount > MaxEntries then Damaged;
  for Index := 0 to FZip.FileCount - 1 do
  begin
    Name := LowerCase(StringReplace(FZip.FileNames[Index], '\', '/', [rfReplaceAll]));
    if FZip.FileInfos[Index].Flag and 1 <> 0 then
      raise EImportFile.Create('The workbook is password protected. Remove the password and save it again.');
    // Two parts with one name could show a reader something else than Excel shows.
    if FParts.ContainsKey(Name) or (Pos('..', Name) > 0) then Damaged;
    FParts.Add(Name, Index);
  end;
end;

function TXlsxFile.ReadPart(const Name: string): TBytes;
var
  Index, Count, Total: Integer;
  Source: TStream;
  Header: TZipHeader;
  Buffer: TBytes;
  Check: Cardinal;
begin
  if not FParts.TryGetValue(LowerCase(Name), Index) then Damaged;
  Source := nil;
  FZip.Read(Index, Source, Header);
  try
    // The size written in the file is only a claim; count what really comes out.
    SetLength(Buffer, 65536);
    SetLength(Result, 0);
    Total := 0;
    Check := crc32(0, nil, 0);
    repeat
      Count := Source.Read(Buffer[0], Length(Buffer));
      if Count <= 0 then Break;
      Inc(FReadBytes, Count);
      if (Total + Count > MaxPartBytes) or (FReadBytes > MaxAllPartsBytes) then
        raise EImportFile.Create('The workbook unpacks to far more data than an import needs. ' +
          'Copy the rows into a new workbook and try again.');
      if Total + Count > Length(Result) then SetLength(Result, Max(Total + Count, Length(Result) * 2));
      Move(Buffer[0], Result[Total], Count);
      Check := crc32(Check, @Buffer[0], Count);
      Inc(Total, Count);
    until False;
    SetLength(Result, Total);
    if Check <> FZip.FileInfos[Index].CRC32 then Damaged;
  finally
    Source.Free;
  end;
end;

function TXlsxFile.OpenPart(const Name: string): TXmlScanner;
begin
  Result := TXmlScanner.Create(ReadPart(Name));
end;

function ResolveTarget(const Folder, Target: string): string;
begin
  if Target.StartsWith('/') then
    Result := Copy(Target, 2, MaxInt)
  else
    Result := Folder + Target;
  if (Pos('..', Result) > 0) or (Pos(':', Result) > 0) then Damaged;
end;

procedure TXlsxFile.ReadWorkbook;
var
  Xml: TXmlScanner;
  Targets, Kinds: TDictionary<string, string>;
  Folder, BookPart, Kind, State, Key: string;
  Sheet: TImportSheet;

  procedure ReadRelations(const Part, BaseFolder: string);
  begin
    Targets.Clear;
    Kinds.Clear;
    Xml := OpenPart(Part);
    try
      while True do
        case Xml.Next of
          xeStart:
            if (Xml.Name = 'Relationship') and not SameText(Xml.Attribute('TargetMode'), 'External') then
            begin
              Key := Xml.Attribute('Id');
              if Targets.ContainsKey(Key) then Damaged;
              Kind := Xml.Attribute('Type');
              Kinds.Add(Key, Copy(Kind, LastDelimiter('/', Kind) + 1, MaxInt));
              if MatchText(Kinds[Key], ['worksheet', 'sharedStrings', 'styles', 'officeDocument']) then
                Targets.Add(Key, ResolveTarget(BaseFolder, Xml.Attribute('Target')))
              else
                Targets.Add(Key, '');
            end;
          xeDone: Break;
        end;
    finally
      Xml.Free;
    end;
  end;

begin
  Targets := nil;
  Kinds := TDictionary<string, string>.Create;
  try
    Targets := TDictionary<string, string>.Create;
    ReadRelations('_rels/.rels', '');
    BookPart := '';
    for Key in Kinds.Keys do
      if Kinds[Key] = 'officeDocument' then BookPart := Targets[Key];
    if BookPart = '' then Damaged;
    Folder := Copy(BookPart, 1, LastDelimiter('/', BookPart));
    ReadRelations(Folder + '_rels/' + Copy(BookPart, Length(Folder) + 1, MaxInt) + '.rels', Folder);
    for Key in Kinds.Keys do
      if Kinds[Key] = 'sharedStrings' then FStringsPart := Targets[Key]
      else if Kinds[Key] = 'styles' then FStylesPart := Targets[Key];
    Xml := OpenPart(BookPart);
    try
      while True do
        case Xml.Next of
          xeStart:
            if Xml.Name = 'workbookPr' then
              FUses1904 := MatchText(Xml.Attribute('date1904'), ['1', 'true'])
            else if Xml.Name = 'sheet' then
            begin
              Key := Xml.Attribute('id');
              if not Kinds.ContainsKey(Key) then Damaged;
              // Chart and dialog sheets hold no rows.
              if Kinds[Key] <> 'worksheet' then Continue;
              State := Xml.Attribute('state');
              Sheet.Name := Xml.Attribute('name');
              Sheet.Hidden := (State <> '') and (State <> 'visible');
              FSheets := FSheets + [Sheet];
              FSheetParts := FSheetParts + [Targets[Key]];
              if Length(FSheets) > 200 then Damaged;
            end;
          xeDone: Break;
        end;
    finally
      Xml.Free;
    end;
  finally
    Targets.Free;
    Kinds.Free;
  end;
  if FSheets = nil then raise EImportFile.Create('The workbook has no worksheet.');
end;

// Excel writes characters that XML cannot hold as _x000D_.
function UnescapeText(const Text: string): string;
var
  Mark, Code: Integer;
begin
  Result := Text;
  Mark := Pos('_x', Result);
  while Mark > 0 do
  begin
    if (Mark + 6 <= Length(Result)) and (Result[Mark + 6] = '_') and
       TryStrToInt('$' + Copy(Result, Mark + 2, 4), Code) then
      Result := Copy(Result, 1, Mark - 1) + Char(Code) + Copy(Result, Mark + 7, MaxInt);
    Mark := Pos('_x', Result, Mark + 1);
  end;
end;

// Text of a string item: plain or in formatted runs, without phonetic hints.
function ReadRichText(Xml: TXmlScanner): string;
var
  Level: Integer;
begin
  Result := '';
  Level := Xml.Depth;
  repeat
    case Xml.Next of
      xeStart:
        if Xml.Name = 't' then Result := Result + Xml.ElementText
        else if (Xml.Name = 'rPh') or (Xml.Name = 'rPr') then Xml.SkipElement;
      xeEnd: if Xml.Depth < Level then Break;
      xeDone: Damaged;
    end;
  until False;
  Result := UnescapeText(Result);
end;

procedure TXlsxFile.ReadStrings;
var
  Xml: TXmlScanner;
  Count: Integer;
begin
  if FHasStrings then Exit;
  Count := 0;
  if FStringsPart <> '' then
  begin
    Xml := OpenPart(FStringsPart);
    try
      while True do
        case Xml.Next of
          xeStart:
            if Xml.Name = 'si' then
            begin
              if Count >= MaxSharedStrings then
                raise EImportFile.Create('The workbook holds too much text for an import.');
              if Count = Length(FStrings) then SetLength(FStrings, Count * 2 + 64);
              FStrings[Count] := ReadRichText(Xml);
              Inc(Count);
            end;
          xeDone: Break;
        end;
    finally
      Xml.Free;
    end;
  end;
  SetLength(FStrings, Count);
  FHasStrings := True;
end;

function StyleOfFormat(ID: Integer; const Code: string): TCellStyle;
var
  Index: Integer;
  Plain: string;
begin
  Result := Default(TCellStyle);
  case ID of
    14..17, 22, 27..31, 34..36, 50..54, 57, 58:
      begin
        Result.IsDate := True;
        Exit;
      end;
  end;
  Plain := '';
  Index := 1;
  while Index <= Length(Code) do
  begin
    case Code[Index] of
      ';': Break;
      '"':
        begin
          Index := Pos('"', Code, Index + 1);
          if Index = 0 then Exit;
        end;
      '[':
        begin
          Index := Pos(']', Code, Index + 1);
          if Index = 0 then Exit;
        end;
      '\', '_', '*': Inc(Index);
    else
      Plain := Plain + LowerCase(Code[Index]);
    end;
    Inc(Index);
  end;
  Result.IsDate := (Pos('d', Plain) > 0) or (Pos('y', Plain) > 0);
  if (Length(Plain) > 1) and (Plain = StringOfChar('0', Length(Plain))) then
  begin
    Result.IsPadded := True;
    Result.PadWidth := Length(Plain);
  end;
end;

procedure TXlsxFile.ReadStyles;
var
  Xml: TXmlScanner;
  Formats: TDictionary<Integer, string>;
  ID, Count: Integer;
  Code: string;
  InCells: Boolean;
begin
  if FHasStyles then Exit;
  Count := 0;
  if FStylesPart <> '' then
  begin
    InCells := False;
    Xml := nil;
    Formats := TDictionary<Integer, string>.Create;
    try
      Xml := OpenPart(FStylesPart);
      while True do
        case Xml.Next of
          xeStart:
            if Xml.Name = 'numFmt' then
            begin
              if Formats.Count >= MaxStyles then Damaged;
              Formats.AddOrSetValue(StrToIntDef(Xml.Attribute('numFmtId'), -1), Xml.Attribute('formatCode'));
            end
            else if Xml.Name = 'cellXfs' then
              InCells := True
            else if InCells and (Xml.Name = 'xf') then
            begin
              if Count >= MaxStyles then Damaged;
              if Count = Length(FStyles) then SetLength(FStyles, Count * 2 + 64);
              ID := StrToIntDef(Xml.Attribute('numFmtId'), 0);
              if not Formats.TryGetValue(ID, Code) then Code := '';
              FStyles[Count] := StyleOfFormat(ID, Code);
              Inc(Count);
            end;
          xeEnd: if Xml.Name = 'cellXfs' then InCells := False;
          xeDone: Break;
        end;
    finally
      Xml.Free;
      Formats.Free;
    end;
  end;
  SetLength(FStyles, Count);
  FHasStyles := True;
end;

function TXlsxFile.CellFrom(const CellType, Value: string; Style: Integer; IsFormula: Boolean): TImportCell;
var
  Index: Integer;
  Serial: Double;
begin
  Result := Default(TImportCell);
  if Length(Value) > MaxImportCellText then raise EImportFile.Create('A cell holds more text than an import allows.');
  Result.Text := Value;
  Result.IsFormula := IsFormula;
  if CellType = 's' then
  begin
    if Value = '' then Exit;
    if not TryStrToInt(Value, Index) or (Index < 0) or (Index > High(FStrings)) then Damaged;
    Result.Text := FStrings[Index];
    if Length(Result.Text) > MaxImportCellText then
      raise EImportFile.Create('A cell holds more text than an import allows.');
    Result.Kind := ckText;
  end
  else if (CellType = 'str') or (CellType = 'inlineStr') then
    Result.Kind := ckText
  else if (CellType = 'b') or (CellType = 'e') then
    Result.Kind := ckOther
  else if CellType = 'd' then
    Result.Kind := ckText // An ISO date; read like a date written as text.
  else if (CellType = '') or (CellType = 'n') then
  begin
    if Trim(Value) = '' then
    begin
      Result.Text := '';
      Exit;
    end;
    if not TryStrToFloat(Value, Serial, TFormatSettings.Invariant) or IsNan(Serial) or IsInfinite(Serial) then Damaged;
    Result.Kind := ckNumber;
    if (Style >= 0) and (Style <= High(FStyles)) then
    begin
      Result.PaddedByFormat := FStyles[Style].IsPadded and (Length(Value) < FStyles[Style].PadWidth);
      if FStyles[Style].IsDate then
      begin
        // Outside this range, or on Excel's invented 29 February 1900, it is no date.
        Result.Kind := ckOther;
        if FUses1904 then
        begin
          if (Serial >= 0) and (Serial <= ExcelLastSerial - 1462) then
          begin
            Result.Kind := ckDate;
            Result.Date := Serial + 1462;
          end;
        end
        else if (Serial >= 1) and (Serial < ExcelLastSerial + 1) and (Trunc(Serial) <> 60) then
        begin
          Result.Kind := ckDate;
          Result.Date := Serial;
          if Serial < 60 then Result.Date := Serial + 1;
        end;
      end;
    end;
  end
  else
    Damaged;
  if (Result.Kind = ckText) and (Trim(Result.Text) = '') then Result := Default(TImportCell);
end;

function TXlsxFile.Sheets: TArray<TImportSheet>;
begin
  Result := Copy(FSheets);
end;

function TXlsxFile.ReadSheet(Index: Integer): TImportTable;
var
  Xml: TXmlScanner;
  Row: TImportRow;
  Cell: TImportCell;
  RowCount, LastRow, LastColumn, Column, Style: Integer;
  InData, Filled, HasFormula: Boolean;
  CellType, Value: string;

  function ColumnOf(const Reference: string): Integer;
  var
    Position: Integer;
  begin
    Result := 0;
    Position := 1;
    while (Position <= Length(Reference)) and CharInSet(Reference[Position], ['A'..'Z']) do
    begin
      Result := Result * 26 + Ord(Reference[Position]) - Ord('A') + 1;
      if Result > 16384 then Damaged;
      Inc(Position);
    end;
    if (Result = 0) or (StrToIntDef(Copy(Reference, Position, MaxInt), -1) <> Row.SourceRow) then Damaged;
    Dec(Result);
  end;

  procedure ReadCell;
  var
    Level: Integer;
    Reference: string;
  begin
    Reference := Xml.Attribute('r');
    if Reference <> '' then Column := ColumnOf(Reference) else Column := LastColumn + 1;
    if Column <= LastColumn then Damaged;
    LastColumn := Column;
    CellType := Xml.Attribute('t');
    Style := StrToIntDef(Xml.Attribute('s'), 0);
    Value := '';
    HasFormula := False;
    Level := Xml.Depth;
    repeat
      case Xml.Next of
        xeStart:
          if Xml.Name = 'v' then
          begin
            Value := Xml.ElementText;
            if CellType = 'str' then Value := UnescapeText(Value);
          end
          else if Xml.Name = 'f' then
          begin
            HasFormula := True;
            Xml.SkipElement;
          end
          else if Xml.Name = 'is' then Value := ReadRichText(Xml)
          else Xml.SkipElement;
        xeEnd: if Xml.Depth < Level then Break;
        xeDone: Damaged;
      end;
    until False;
    Cell := CellFrom(CellType, Value, Style, HasFormula);
    if HasFormula and (Cell.Kind = ckBlank) then Cell.Kind := ckOther;
    if Cell.Kind = ckBlank then Exit;
    if Column >= MaxImportColumns then
      raise EImportFile.CreateFmt('Row %d has data beyond column %d.', [Row.SourceRow, MaxImportColumns]);
    if Column >= Length(Row.Cells) then SetLength(Row.Cells, Column + 1);
    Row.Cells[Column] := Cell;
    Filled := True;
  end;

  procedure ReadRow;
  var
    Level: Integer;
  begin
    Row := Default(TImportRow);
    Row.SourceRow := StrToIntDef(Xml.Attribute('r', IntToStr(LastRow + 1)), -1);
    if (Row.SourceRow <= LastRow) or (Row.SourceRow > 1048576) then Damaged;
    LastRow := Row.SourceRow;
    Row.Hidden := MatchText(Xml.Attribute('hidden'), ['1', 'true']);
    Filled := False;
    LastColumn := -1;
    Level := Xml.Depth;
    repeat
      case Xml.Next of
        xeStart: if Xml.Name = 'c' then ReadCell else Xml.SkipElement;
        xeEnd: if Xml.Depth < Level then Break;
        xeDone: Damaged;
      end;
    until False;
    if not Filled then Exit;
    if RowCount > MaxImportRows then
      raise EImportFile.CreateFmt('The sheet has more than %d filled rows. Split it into smaller files.', [MaxImportRows]);
    if RowCount = Length(Result.Rows) then SetLength(Result.Rows, RowCount * 2 + 32);
    Result.Rows[RowCount] := Row;
    Inc(RowCount);
  end;

begin
  Result := Default(TImportTable);
  if (Index < 0) or (Index > High(FSheets)) then raise EImportFile.Create('Choose a sheet.');
  RowCount := 0;
  LastRow := 0;
  InData := False;
  Xml := nil;
  try
    try
      FReadBytes := 0;
      ReadStrings;
      ReadStyles;
      Xml := OpenPart(FSheetParts[Index]);
      while True do
        case Xml.Next of
          xeStart:
            if Xml.Name = 'sheetData' then InData := True
            else if InData and (Xml.Name = 'row') then ReadRow;
          xeEnd: if Xml.Name = 'sheetData' then InData := False;
          xeDone: Break;
        end;
    except
      on EImportFile do raise;
      on EOutOfMemory do raise;
      on Exception do Damaged;
    end;
  finally
    Xml.Free;
  end;
  SetLength(Result.Rows, RowCount);
end;

end.

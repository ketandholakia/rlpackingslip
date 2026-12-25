unit RL.ImportXml;

interface

uses
  System.SysUtils;

type
  EImportFile = class(Exception);

  TXmlEvent = (xeStart, xeEnd, xeText, xeDone);

  TXmlAttribute = record
    Name, Value: string;
  end;

  // Forward-only reader for the XML parts of a workbook. It knows no DTD, no
  // external entity and no file access, so a hostile part can only be refused.
  TXmlScanner = class
  private
    FText: string;
    FPos, FDepth: Integer;
    FOpen: TArray<string>;
    FName, FValue: string;
    FAttributes: TArray<TXmlAttribute>;
    FEmpty: Boolean;
    procedure Fail;
    function ReadName: string;
    function Decode(First, Last: Integer): string;
    procedure SkipPast(const Mark: string);
    procedure ReadStart;
    procedure ReadClose;
  public
    constructor Create(const Bytes: TBytes);
    function Next: TXmlEvent;
    // Name without its namespace prefix.
    property Name: string read FName;
    property Value: string read FValue;
    property Depth: Integer read FDepth;
    function Attribute(const LocalName: string; const Missing: string = ''): string;
    // Call right after xeStart: skips the element with everything in it.
    procedure SkipElement;
    // Call right after xeStart: joins the text directly inside the element.
    function ElementText: string;
  end;

// UTF-8 (with or without a mark) or UTF-16 with a mark. Invalid bytes are refused.
function DecodeImportText(const Bytes: TBytes; AllowUtf16: Boolean): string;

implementation

uses
  System.Character;

const
  MaxDepth = 64;
  MaxAttributes = 64;

function LocalPart(const Name: string): string;
begin
  Result := Copy(Name, Pos(':', Name) + 1, MaxInt);
end;

function DecodeImportText(const Bytes: TBytes; AllowUtf16: Boolean): string;
var
  Strict: TEncoding;
  Start: Integer;
begin
  if (Length(Bytes) >= 2) and (((Bytes[0] = $FF) and (Bytes[1] = $FE)) or ((Bytes[0] = $FE) and (Bytes[1] = $FF))) then
  begin
    if not AllowUtf16 or Odd(Length(Bytes)) then
      raise EImportFile.Create('The file is not saved as UTF-8. Save it again as "CSV UTF-8".');
    if Bytes[0] = $FF then
      Exit(TEncoding.Unicode.GetString(Bytes, 2, Length(Bytes) - 2));
    Exit(TEncoding.BigEndianUnicode.GetString(Bytes, 2, Length(Bytes) - 2));
  end;
  Start := 0;
  if (Length(Bytes) >= 3) and (Bytes[0] = $EF) and (Bytes[1] = $BB) and (Bytes[2] = $BF) then Start := 3;
  if Length(Bytes) = Start then Exit('');
  Strict := TMBCSEncoding.Create(65001, 8 {MB_ERR_INVALID_CHARS}, 0);
  try
    try
      Result := Strict.GetString(Bytes, Start, Length(Bytes) - Start);
    except
      Result := '';
    end;
  finally
    Strict.Free;
  end;
  if Result = '' then
    raise EImportFile.Create('The file contains text that is not valid UTF-8. Save it again as "CSV UTF-8" or .xlsx.');
end;

constructor TXmlScanner.Create(const Bytes: TBytes);
begin
  inherited Create;
  try
    FText := DecodeImportText(Bytes, True);
  except
    on EImportFile do Fail;
  end;
  FPos := 1;
end;

procedure TXmlScanner.Fail;
begin
  raise EImportFile.Create('The workbook is damaged or uses unsupported content.');
end;

procedure TXmlScanner.SkipPast(const Mark: string);
var
  Found: Integer;
begin
  Found := Pos(Mark, FText, FPos);
  if Found = 0 then Fail;
  FPos := Found + Length(Mark);
end;

function TXmlScanner.ReadName: string;
var
  Start: Integer;
begin
  Start := FPos;
  while (FPos <= Length(FText)) and not CharInSet(FText[FPos], [#0..' ', '/', '>', '<', '=', '"', '''', '&']) do
    Inc(FPos);
  if (FPos = Start) or (FPos - Start > 200) then Fail;
  Result := Copy(FText, Start, FPos - Start);
end;

function TXmlScanner.Decode(First, Last: Integer): string;
var
  Builder: TStringBuilder;
  Mark, Finish, Code: Integer;
  Entity: string;

  // Never looks past Last: the rest of the document may be very long.
  function NextMark(From: Integer): Integer;
  begin
    Result := From;
    while (Result <= Last) and (FText[Result] <> '&') do Inc(Result);
    if Result > Last then Result := 0;
  end;

begin
  Mark := NextMark(First);
  if Mark = 0 then Exit(Copy(FText, First, Last - First + 1));
  Builder := TStringBuilder.Create;
  try
    while Mark > 0 do
    begin
      Builder.Append(FText, First - 1, Mark - First);
      Finish := Pos(';', FText, Mark);
      if (Finish = 0) or (Finish > Last) or (Finish - Mark > 10) then Fail;
      Entity := Copy(FText, Mark + 1, Finish - Mark - 1);
      if Entity = 'lt' then Builder.Append('<')
      else if Entity = 'gt' then Builder.Append('>')
      else if Entity = 'amp' then Builder.Append('&')
      else if Entity = 'quot' then Builder.Append('"')
      else if Entity = 'apos' then Builder.Append('''')
      else
      begin
        Code := 0;
        if Entity.StartsWith('#x') then
        begin
          if not TryStrToInt('$' + Copy(Entity, 3, 8), Code) then Fail;
        end
        else if not Entity.StartsWith('#') or not TryStrToInt(Copy(Entity, 2, 8), Code) then Fail;
        if (Code <= 0) or (Code > $10FFFF) or ((Code >= $D800) and (Code <= $DFFF)) then Fail;
        Builder.Append(Char.ConvertFromUtf32(UCS4Char(Code)));
      end;
      First := Finish + 1;
      Mark := NextMark(First);
    end;
    Builder.Append(FText, First - 1, Last - First + 1);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

procedure TXmlScanner.ReadStart;
var
  Quote: Char;
  Finish, Count: Integer;
begin
  FName := ReadName;
  Count := 0;
  SetLength(FAttributes, 0);
  FEmpty := False;
  repeat
    while (FPos <= Length(FText)) and (FText[FPos] <= ' ') do Inc(FPos);
    if FPos > Length(FText) then Fail;
    if FText[FPos] = '>' then
    begin
      Inc(FPos);
      Break;
    end;
    if FText[FPos] = '/' then
    begin
      Inc(FPos);
      if (FPos > Length(FText)) or (FText[FPos] <> '>') then Fail;
      Inc(FPos);
      FEmpty := True;
      Break;
    end;
    if Count >= MaxAttributes then Fail;
    SetLength(FAttributes, Count + 1);
    FAttributes[Count].Name := ReadName;
    while (FPos <= Length(FText)) and (FText[FPos] <= ' ') do Inc(FPos);
    if (FPos > Length(FText)) or (FText[FPos] <> '=') then Fail;
    Inc(FPos);
    while (FPos <= Length(FText)) and (FText[FPos] <= ' ') do Inc(FPos);
    if (FPos > Length(FText)) or not CharInSet(FText[FPos], ['"', '''']) then Fail;
    Quote := FText[FPos];
    Finish := Pos(Quote, FText, FPos + 1);
    if Finish = 0 then Fail;
    FAttributes[Count].Value := Decode(FPos + 1, Finish - 1);
    FPos := Finish + 1;
    Inc(Count);
  until False;
  if FDepth >= MaxDepth then Fail;
  if FDepth >= Length(FOpen) then SetLength(FOpen, FDepth + 16);
  FOpen[FDepth] := FName;
  Inc(FDepth);
  FName := LocalPart(FName);
end;

procedure TXmlScanner.ReadClose;
begin
  if FDepth = 0 then Fail;
  FName := ReadName;
  while (FPos <= Length(FText)) and (FText[FPos] <= ' ') do Inc(FPos);
  if (FPos > Length(FText)) or (FText[FPos] <> '>') or (FOpen[FDepth - 1] <> FName) then Fail;
  Inc(FPos);
  Dec(FDepth);
  FName := LocalPart(FName);
end;

function TXmlScanner.Next: TXmlEvent;
var
  Finish: Integer;
begin
  if FEmpty then
  begin
    FEmpty := False;
    Dec(FDepth);
    Exit(xeEnd);
  end;
  while FPos <= Length(FText) do
  begin
    if FText[FPos] <> '<' then
    begin
      Finish := Pos('<', FText, FPos);
      if Finish = 0 then Finish := Length(FText) + 1;
      FValue := Decode(FPos, Finish - 1);
      FPos := Finish;
      if FDepth > 0 then Exit(xeText);
      if Trim(FValue) <> '' then Fail;
      Continue;
    end;
    Inc(FPos);
    if FPos > Length(FText) then Fail;
    case FText[FPos] of
      '?': SkipPast('?>');
      '/':
        begin
          Inc(FPos);
          ReadClose;
          Exit(xeEnd);
        end;
      '!':
        if Copy(FText, FPos, 3) = '!--' then
        begin
          Inc(FPos, 3);
          SkipPast('-->');
        end
        else if (Copy(FText, FPos, 8) = '![CDATA[') and (FDepth > 0) then
        begin
          Inc(FPos, 8);
          Finish := Pos(']]>', FText, FPos);
          if Finish = 0 then Fail;
          FValue := Copy(FText, FPos, Finish - FPos);
          FPos := Finish + 3;
          Exit(xeText);
        end
        else
          Fail; // Includes every document type declaration.
    else
      ReadStart;
      Exit(xeStart);
    end;
  end;
  if FDepth <> 0 then Fail;
  Result := xeDone;
end;

function TXmlScanner.Attribute(const LocalName, Missing: string): string;
var
  Item: TXmlAttribute;
begin
  for Item in FAttributes do
    if LocalPart(Item.Name) = LocalName then Exit(Item.Value);
  Result := Missing;
end;

procedure TXmlScanner.SkipElement;
var
  Level: Integer;
begin
  Level := FDepth;
  while (Next <> xeEnd) or (FDepth >= Level) do ;
end;

function TXmlScanner.ElementText: string;
var
  Level: Integer;
begin
  Result := '';
  Level := FDepth;
  repeat
    case Next of
      xeText: if FDepth = Level then Result := Result + FValue;
      xeEnd: if FDepth < Level then Exit;
      xeDone: Fail;
    end;
  until False;
end;

end.

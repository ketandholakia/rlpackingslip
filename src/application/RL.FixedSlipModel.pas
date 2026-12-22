unit RL.FixedSlipModel;

interface

uses
  System.SysUtils;

const
  // Technical allocation bounds, not approved production stock dimensions.
  MaxSlipUm = 1000000;
  MaxSlipPixels = 16 * 1024 * 1024;
  MaxSlipAxisDots = 32768;
  MaxSlipLogoBytes = 8 * 1024 * 1024;
  MaxSlipLogoPixels = 16 * 1024 * 1024;
  MaxSlipJSONChars = 65536;

type
  EFixedSlipError = class(Exception);
  ESlipFieldOverflow = class(EFixedSlipError);
  ESlipFontError = class(EFixedSlipError);

  TSlipTemplate = record
    Version: Integer;
    CompanyName, Location, LogoSHA256, FontFamily: string;
    WidthUm, HeightUm, MinimumFontCentiPt, StrokeUm: Integer;
  end;

  TSlipStock = record
    ProfileID: Int64;
    Revision: Integer;
    Host, QueueName, Model, Backend, Media, ThermalMode: string;
    WidthUm, HeightUm, GapUm, OffsetXUm, OffsetYUm, Orientation: Integer;
    DotsPerMmX, DotsPerMmY: Double;
    Qualified: Boolean;
  end;

  TSlipFields = record
    LabelID, TemplateVersionID: Int64;
    TemplateHash, CompanyName, Location, CustomerName, DeliveryAddress, LabelName: string;
    Quantity: Int64;
    PackingText, PONumber: string;
    BoxNumber, BoxTotal: Integer;
    PODate, DispatchDate: TDateTime;
    HasPODate: Boolean;
  end;

  TSlipLogo = record
    Bytes: TBytes;
    SHA256: string;
    WidthPx, HeightPx: Integer;
  end;

function ReadSlipTemplate(const JSON: string): TSlipTemplate;
function ReadSlipStock(const JSON: string): TSlipStock;
function ReadSlipFields(const JSON: string; RequireLabelID: Boolean): TSlipFields;
procedure ValidateSlipTemplate(const Value: TSlipTemplate);
procedure ValidateSlipStock(const Value: TSlipStock);
procedure ValidateSlipFields(const Value: TSlipFields; ForIssue: Boolean);
function ReadSlipLogo(const Bytes: TBytes; const ExpectedSHA256: string): TSlipLogo;
function SHA256Bytes(const Bytes: TBytes): string;
function SHA256UTF8(const Value: string): string;
function FormatSlipDate(Value: TDateTime): string;
function IsSHA256(const Value: string): Boolean;

implementation

uses
  System.Classes, System.Generics.Collections, System.Hash, System.JSON, System.Math,
  RL.Masters, RL.DispatchWorkflow;

procedure Require(Condition: Boolean; const MessageText: string);
begin
  if not Condition then raise EFixedSlipError.Create(MessageText);
end;

function IsSHA256(const Value: string): Boolean;
var
  C: Char;
begin
  if Length(Value) <> 64 then Exit(False);
  for C in Value do
    if not CharInSet(C, ['0'..'9','a'..'f']) then Exit(False);
  Result := True;
end;

function SHA256Bytes(const Bytes: TBytes): string;
var
  Stream: TBytesStream;
begin
  Stream := TBytesStream.Create(Bytes);
  try
    Result := LowerCase(THashSHA2.GetHashString(Stream));
  finally
    Stream.Free;
  end;
end;

function SHA256UTF8(const Value: string): string;
begin
  Result := SHA256Bytes(TEncoding.UTF8.GetBytes(Value));
end;

procedure CheckText(const Value, Field: string; Limit: Integer; Required: Boolean = True);
var
  C: Char;
begin
  try
    ValidateText(Value, Field, Limit, Required);
  except
    on E: EMastersInvalidInput do raise EFixedSlipError.Create(E.Message);
  end;
  for C in Value do
    if (Ord(C) < 32) and not CharInSet(C, [#9,#10,#13]) then
      raise EFixedSlipError.Create(Field + ' contains an unsupported control character.');
end;

procedure CheckDate(Value: TDateTime; const Field: string);
begin
  Require(not IsNan(Value) and not IsInfinite(Value), Field + ' is invalid.');
  Require((Value >= EncodeDate(1,1,1)) and (Value <= EncodeDate(9999,12,31)) and (Frac(Value) = 0),
    Field + ' must be a calendar date.');
end;

function FormatSlipDate(Value: TDateTime): string;
begin
  CheckDate(Value, 'Date');
  Result := FormatDateTime('dd"/"mm"/"yyyy', Value);
end;

procedure ValidateSlipTemplate(const Value: TSlipTemplate);
begin
  Require(Value.Version > 0, 'Template version must be positive.');
  CheckText(Value.CompanyName, 'Company name', 500);
  CheckText(Value.Location, 'Company location', 500);
  CheckText(Value.FontFamily, 'Font family', 500);
  Require(IsSHA256(Value.LogoSHA256), 'Template logo hash is invalid.');
  Require((Value.WidthUm > 0) and (Value.WidthUm <= MaxSlipUm) and
    (Value.HeightUm > 0) and (Value.HeightUm <= MaxSlipUm), 'Template dimensions are outside supported bounds.');
  Require((Value.MinimumFontCentiPt > 0) and (Value.MinimumFontCentiPt <= 7200), 'Minimum font size is invalid.');
  Require((Value.StrokeUm > 0) and (Value.StrokeUm < Value.WidthUm) and (Value.StrokeUm < Value.HeightUm),
    'Template stroke is invalid.');
end;

procedure ValidateSlipStock(const Value: TSlipStock);
begin
  Require((Value.ProfileID > 0) and (Value.Revision > 0), 'Stock profile identity is invalid.');
  CheckText(Value.Host, 'Stock host', 500);
  CheckText(Value.QueueName, 'Stock queue', 500);
  CheckText(Value.Model, 'Stock model', 500);
  Require((Value.Backend = 'WINDOWS') or (Value.Backend = 'TSPL'), 'Unknown profile backend.');
  Require((Value.Media = 'GAP') or (Value.Media = 'BLACK_MARK') or (Value.Media = 'CONTINUOUS'), 'Unknown stock media.');
  Require((Value.ThermalMode = 'TRANSFER') or (Value.ThermalMode = 'DIRECT'), 'Unknown thermal mode.');
  Require((Value.WidthUm > 0) and (Value.WidthUm <= MaxSlipUm) and (Value.HeightUm > 0) and
    (Value.HeightUm <= MaxSlipUm) and (Value.GapUm >= 0) and (Value.GapUm <= MaxSlipUm), 'Stock dimensions are outside supported bounds.');
  Require(not IsNan(Value.DotsPerMmX) and not IsInfinite(Value.DotsPerMmX) and
    not IsNan(Value.DotsPerMmY) and not IsInfinite(Value.DotsPerMmY) and
    (Value.DotsPerMmX > 0) and (Value.DotsPerMmY > 0), 'Stock dot density must be finite and positive.');
  Require((Value.Orientation = 0) or (Value.Orientation = 90) or (Value.Orientation = 180) or
    (Value.Orientation = 270), 'Stock orientation is invalid.');
  Require((Abs(Int64(Value.OffsetXUm)) <= MaxSlipUm) and (Abs(Int64(Value.OffsetYUm)) <= MaxSlipUm),
    'Calibration offset is outside supported bounds.');
end;

procedure ValidateSlipFields(const Value: TSlipFields; ForIssue: Boolean);
begin
  Require((Value.LabelID >= 0) and (Value.TemplateVersionID > 0) and IsSHA256(Value.TemplateHash), 'Snapshot identity or version hash is invalid.');
  CheckText(Value.CompanyName, 'Company name', 500);
  CheckText(Value.Location, 'Company location', 500);
  CheckText(Value.CustomerName, 'Customer', 500);
  CheckText(Value.DeliveryAddress, 'Delivery address', 1000);
  CheckText(Value.LabelName, 'Label name', 500);
  CheckText(Value.PackingText, 'Packing text', 500);
  CheckText(Value.PONumber, 'PO number', 500, ForIssue);
  Require((Value.Quantity > 0) and (Value.BoxNumber > 0) and (Value.BoxTotal >= Value.BoxNumber), 'Box quantity or sequence is invalid.');
  CheckDate(Value.DispatchDate, 'Dispatch date');
  if Value.HasPODate then CheckDate(Value.PODate, 'PO date')
  else Require(not ForIssue, 'PO date is required for issue.');
end;

function BigEndian32(const Bytes: TBytes; Offset: Integer): Cardinal;
begin
  Result := (Cardinal(Bytes[Offset]) shl 24) or (Cardinal(Bytes[Offset+1]) shl 16) or
    (Cardinal(Bytes[Offset+2]) shl 8) or Cardinal(Bytes[Offset+3]);
end;

function ReadSlipLogo(const Bytes: TBytes; const ExpectedSHA256: string): TSlipLogo;
const
  Signature: array[0..7] of Byte = ($89,$50,$4E,$47,$0D,$0A,$1A,$0A);
var
  Index: Integer;
  W,H: Cardinal;
begin
  Require(IsSHA256(ExpectedSHA256), 'Expected logo hash is invalid.');
  Require((Length(Bytes) >= 33) and (Length(Bytes) <= MaxSlipLogoBytes), 'Logo byte count is outside supported bounds.');
  for Index := 0 to High(Signature) do Require(Bytes[Index] = Signature[Index], 'Only embedded PNG logos are supported.');
  Require((BigEndian32(Bytes,8) = 13) and (BigEndian32(Bytes,12) = $49484452), 'Logo PNG header is invalid.');
  W := BigEndian32(Bytes,16);
  H := BigEndian32(Bytes,20);
  Require((W > 0) and (H > 0) and (W <= MaxSlipAxisDots) and (H <= MaxSlipAxisDots) and
    (Int64(W) * H <= MaxSlipLogoPixels), 'Logo dimensions exceed supported bounds.');
  Result.SHA256 := SHA256Bytes(Bytes);
  Require(Result.SHA256 = ExpectedSHA256, 'Embedded logo hash does not match the template.');
  Result.Bytes := Copy(Bytes);
  Result.WidthPx := Integer(W);
  Result.HeightPx := Integer(H);
end;

procedure RequireFlatJSON(const JSON: string);
var
  C: Char;
  InString, Escaped, Opened, Closed: Boolean;
begin
  Require((Length(JSON) > 0) and (Length(JSON) <= MaxSlipJSONChars), 'Configuration JSON size is outside supported bounds.');
  InString := False;
  Escaped := False;
  Opened := False;
  Closed := False;
  for C in JSON do
    if InString then
    begin
      if Escaped then Escaped := False
      else if C = '\' then Escaped := True
      else if C = '"' then InString := False;
    end
    else if not CharInSet(C, [#9,#10,#13,' ']) then
    begin
      Require(not Closed, 'Unexpected content after JSON object.');
      if not Opened then
      begin
        Require(C = '{', 'A flat JSON object is required.');
        Opened := True;
      end
      else
      begin
        Require(not CharInSet(C, ['{','[',']']), 'Nested JSON configuration is not allowed.');
        if C = '}' then Closed := True
        else if C = '"' then InString := True;
      end;
    end;
  Require(Opened and Closed and not InString and not Escaped, 'JSON object is incomplete.');
end;

function ParseObject(const JSON: string; const Names: array of string; OptionalLabelID: Boolean): TJSONObject;
var
  Parsed: TJSONValue;
  Index, Other: Integer;
  Name, Allowed: string;
  Found: Boolean;
begin
  RequireFlatJSON(JSON);
  Parsed := TJSONObject.ParseJSONValue(JSON, True, False);
  try
    Require(Parsed is TJSONObject, 'Configuration JSON is invalid.');
    Result := TJSONObject(Parsed);
    for Index := 0 to Result.Count - 1 do
    begin
      Name := Result.Pairs[Index].JsonString.Value;
      Found := OptionalLabelID and (Name = 'labelId');
      for Allowed in Names do if Name = Allowed then Found := True;
      Require(Found, 'Unknown fixed configuration field.');
      for Other := 0 to Index - 1 do Require(Result.Pairs[Other].JsonString.Value <> Name, 'Duplicate configuration field.');
    end;
    for Allowed in Names do Require(Result.GetValue(Allowed) <> nil, 'Required field missing: ' + Allowed);
    Parsed := nil;
  finally
    Parsed.Free;
  end;
end;

function TextField(Obj: TJSONObject; const Name: string): string;
var
  Value: TJSONValue;
begin
  Value := Obj.GetValue(Name);
  Require(Value is TJSONString, Name + ' must be text.');
  Result := Value.Value;
end;

function IntField(Obj: TJSONObject; const Name: string; Minimum, Maximum: Int64): Int64;
var
  Value: TJSONValue;
begin
  Value := Obj.GetValue(Name);
  Require(Value is TJSONNumber, Name + ' must be an integer.');
  Require(TryStrToInt64(Value.Value, Result) and (Result >= Minimum) and (Result <= Maximum), Name + ' is outside its integer bounds.');
end;

function FloatField(Obj: TJSONObject; const Name: string): Double;
var
  Value: TJSONValue;
begin
  Value := Obj.GetValue(Name);
  Require(Value is TJSONNumber, Name + ' must be numeric.');
  Require(TryStrToFloat(Value.Value, Result, TFormatSettings.Invariant) and not IsNan(Result) and not IsInfinite(Result),
    Name + ' must be finite.');
end;

function BoolField(Obj: TJSONObject; const Name: string): Boolean;
var
  Value: TJSONValue;
begin
  Value := Obj.GetValue(Name);
  Require(Value is TJSONBool, Name + ' must be boolean.');
  Result := TJSONBool(Value).AsBoolean;
end;

function DateField(Obj: TJSONObject; const Name: string): TDateTime;
var
  Present: Boolean;
begin
  Require(TryParseDispatchDate(TextField(Obj, Name), True, Present, Result), Name + ' must be an ISO calendar date.');
end;

function ReadSlipTemplate(const JSON: string): TSlipTemplate;
var
  Obj: TJSONObject;
begin
  Obj := ParseObject(JSON, ['schemaVersion','layout','version','companyName','location','logoSha256','widthUm','heightUm',
    'fontFamily','minimumFontCentiPt','strokeUm','dateFormat','boxMinDigits'], False);
  try
    IntField(Obj,'schemaVersion',1,1);
    Require(TextField(Obj,'layout') = 'radhe-packing-slip', 'Unknown fixed layout.');
    Require(TextField(Obj,'dateFormat') = 'dd/MM/yyyy', 'Unsupported fixed date format.');
    IntField(Obj,'boxMinDigits',2,2);
    Result.Version := Integer(IntField(Obj,'version',1,High(Integer)));
    Result.CompanyName := TextField(Obj,'companyName');
    Result.Location := TextField(Obj,'location');
    Result.LogoSHA256 := TextField(Obj,'logoSha256');
    Result.WidthUm := Integer(IntField(Obj,'widthUm',1,MaxSlipUm));
    Result.HeightUm := Integer(IntField(Obj,'heightUm',1,MaxSlipUm));
    Result.FontFamily := TextField(Obj,'fontFamily');
    Result.MinimumFontCentiPt := Integer(IntField(Obj,'minimumFontCentiPt',1,7200));
    Result.StrokeUm := Integer(IntField(Obj,'strokeUm',1,MaxSlipUm));
    ValidateSlipTemplate(Result);
  finally
    Obj.Free;
  end;
end;

function ReadSlipStock(const JSON: string): TSlipStock;
var
  Obj: TJSONObject;
begin
  Obj := ParseObject(JSON, ['schemaVersion','profileId','revision','host','queueName','model','backend','widthUm','heightUm',
    'gapUm','media','thermalMode','dotsPerMmX','dotsPerMmY','offsetXUm','offsetYUm','orientation','qualified'], False);
  try
    IntField(Obj,'schemaVersion',1,1);
    Result.ProfileID := IntField(Obj,'profileId',1,High(Int64));
    Result.Revision := Integer(IntField(Obj,'revision',1,High(Integer)));
    Result.Host := TextField(Obj,'host');
    Result.QueueName := TextField(Obj,'queueName');
    Result.Model := TextField(Obj,'model');
    Result.Backend := TextField(Obj,'backend');
    Result.Media := TextField(Obj,'media');
    Result.ThermalMode := TextField(Obj,'thermalMode');
    Result.WidthUm := Integer(IntField(Obj,'widthUm',1,MaxSlipUm));
    Result.HeightUm := Integer(IntField(Obj,'heightUm',1,MaxSlipUm));
    Result.GapUm := Integer(IntField(Obj,'gapUm',0,MaxSlipUm));
    Result.OffsetXUm := Integer(IntField(Obj,'offsetXUm',-MaxSlipUm,MaxSlipUm));
    Result.OffsetYUm := Integer(IntField(Obj,'offsetYUm',-MaxSlipUm,MaxSlipUm));
    Result.DotsPerMmX := FloatField(Obj,'dotsPerMmX');
    Result.DotsPerMmY := FloatField(Obj,'dotsPerMmY');
    Result.Orientation := Integer(IntField(Obj,'orientation',0,270));
    Result.Qualified := BoolField(Obj,'qualified');
    ValidateSlipStock(Result);
  finally
    Obj.Free;
  end;
end;

function ReadSlipFields(const JSON: string; RequireLabelID: Boolean): TSlipFields;
var
  Obj: TJSONObject;
begin
  Obj := ParseObject(JSON, ['schemaVersion','templateVersionId','templateHash','customerName','deliveryAddress','labelName',
    'quantity','packingText','boxNo','boxTotal','poNo','poDate','dispatchDate','companyName','location'], True);
  try
    Result := Default(TSlipFields);
    IntField(Obj,'schemaVersion',1,1);
    if RequireLabelID or (Obj.GetValue('labelId') <> nil) then Result.LabelID := IntField(Obj,'labelId',1,High(Int64));
    Result.TemplateVersionID := IntField(Obj,'templateVersionId',1,High(Int64));
    Result.TemplateHash := TextField(Obj,'templateHash');
    Result.CustomerName := TextField(Obj,'customerName');
    Result.DeliveryAddress := TextField(Obj,'deliveryAddress');
    Result.LabelName := TextField(Obj,'labelName');
    Result.Quantity := IntField(Obj,'quantity',1,High(Int64));
    Result.PackingText := TextField(Obj,'packingText');
    Result.BoxNumber := Integer(IntField(Obj,'boxNo',1,High(Integer)));
    Result.BoxTotal := Integer(IntField(Obj,'boxTotal',1,High(Integer)));
    Result.PONumber := TextField(Obj,'poNo');
    Result.PODate := DateField(Obj,'poDate');
    Result.HasPODate := True;
    Result.DispatchDate := DateField(Obj,'dispatchDate');
    Result.CompanyName := TextField(Obj,'companyName');
    Result.Location := TextField(Obj,'location');
    ValidateSlipFields(Result, True);
  finally
    Obj.Free;
  end;
end;

end.

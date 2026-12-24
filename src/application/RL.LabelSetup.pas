unit RL.LabelSetup;

interface

uses
  System.SysUtils,
  RL.FixedSlipModel, RL.SlipRender, RL.SlipPreviewData;

type
  // Everything an administrator approves for a label. Lengths are micrometres.
  TLabelSetup = record
    Name, CompanyName, LocationText, FontFamily: string;
    LogoBytes: TBytes;
    FontCentiPt, StrokeUm: Integer;
    Host, QueueName, Model, Media, ThermalMode: string;
    WidthUm, HeightUm, GapUm, OffsetXUm, OffsetYUm, Orientation: Integer;
    // As reported by the Windows driver: printing compares it with the driver.
    DpiX, DpiY: Integer;
    MeasuredBy, MeasureNote: string;
    MeasuredOn: TDateTime;
  end;

  // Setup.LogoBytes is empty here; ReadLogo loads it.
  TPublishedLabelSetup = record
    ContextID: Int64;
    Version: Integer;
    Offered: Boolean;
    Setup: TLabelSetup;
    TemplateJSON, StockJSON, PublishedBy: string;
    PublishedUTC: TDateTime;
    function Title: string;
    function Description: string;
  end;

  TLabelSetupCheck = reference to procedure(const Stored: TPublishedLabelSetup; const StoredLogo: TBytes);

  ILabelSetupStore = interface
    function List: TArray<TPublishedLabelSetup>;
    function ReadLogo(ContextID: Int64): TBytes;
    // Check sees the stored rows before the commit; raising there publishes nothing.
    // The same operation returns the setup it already published.
    function Publish(const OperationID: TGUID; const Setup: TLabelSetup;
      const Check: TLabelSetupCheck): TPublishedLabelSetup;
    procedure Close(ContextID: Int64);
  end;

  TLabelSetupReview = record
    OperationID: TGUID;
    Setup: TLabelSetup;
    Preview: TSlipPreviewData;
  end;

  TLabelSetupService = class
  private
    FStore: ILabelSetupStore;
    FProofFactory: ISlipProofDeviceFactory;
  public
    constructor Create(const Store: ILabelSetupStore; const ProofFactory: ISlipProofDeviceFactory);
    function List: TArray<TPublishedLabelSetup>;
    function Load(const Published: TPublishedLabelSetup): TLabelSetup;
    // Checks the values and draws a sample label with them. Stores nothing.
    function Prepare(const Setup: TLabelSetup; Today: TDateTime): TLabelSetupReview;
    function Publish(const Review: TLabelSetupReview): TPublishedLabelSetup;
    procedure Close(ContextID: Int64);
    property ProofFactory: ISlipProofDeviceFactory read FProofFactory;
  end;

// Reads a plain decimal such as 100.5 into units of 10^-Decimals.
function ParseFixed(const Text, FieldName: string; Decimals: Integer): Integer;
function FormatFixed(Value, Decimals: Integer): string;
// The exact text migration 017 stores for the same values.
function LabelTemplateJSON(const Setup: TLabelSetup; Version: Integer): string;
function LabelStockJSON(const Setup: TLabelSetup; ProfileID: Int64): string;
function LabelSetupFromJSON(const TemplateJSON, StockJSON: string): TLabelSetup;

implementation

uses
  System.Math, RL.Masters;

const
  MaxSetupProofBytes = MaxSlipPixels div 8 + MaxSlipAxisDots * 4 + 62;

procedure Invalid(const MessageText: string);
begin
  raise EMastersInvalidInput.Create(MessageText);
end;

function Power10(Count: Integer): Integer;
begin
  Result := 1;
  while Count > 0 do
  begin
    Result := Result * 10;
    Dec(Count);
  end;
end;

function ParseFixed(const Text, FieldName: string; Decimals: Integer): Integer;
var
  Value: string;
  Index, Point, Digits: Integer;
  Total: Int64;
  Negative: Boolean;
begin
  Value := Trim(Text);
  if Value = '' then Invalid(FieldName + ' is required.');
  Negative := Value[1] = '-';
  if Negative then Delete(Value, 1, 1);
  Point := 0;
  Digits := 0;
  Total := 0;
  for Index := 1 to Length(Value) do
    if (Value[Index] = '.') and (Point = 0) and (Decimals > 0) then
      Point := Index
    else if CharInSet(Value[Index], ['0'..'9']) and ((Point = 0) or (Index - Point <= Decimals)) then
    begin
      Inc(Digits);
      Total := Total * 10 + Ord(Value[Index]) - Ord('0');
      if Total > High(Integer) then Invalid(FieldName + ' is too large.');
    end
    else if Decimals = 0 then
      Invalid(FieldName + ' must be a whole number.')
    else
      Invalid(Format('%s must be a number with a decimal point and at most %d decimals, such as 100.5.',
        [FieldName, Decimals]));
  if Digits = 0 then Invalid(FieldName + ' must be a number.');
  if Point = 0 then
    Total := Total * Power10(Decimals)
  else
    Total := Total * Power10(Decimals - (Length(Value) - Point));
  if Total > High(Integer) then Invalid(FieldName + ' is too large.');
  if Negative then Total := -Total;
  Result := Integer(Total);
end;

function FormatFixed(Value, Decimals: Integer): string;
var
  Scale: Integer;
  Fraction: string;
begin
  Scale := Power10(Decimals);
  Result := IntToStr(Abs(Int64(Value)) div Scale);
  Fraction := Copy(IntToStr(Int64(Scale) + Abs(Int64(Value)) mod Scale), 2, Decimals);
  while (Fraction <> '') and (Fraction[Length(Fraction)] = '0') do SetLength(Fraction, Length(Fraction) - 1);
  if Fraction <> '' then Result := Result + '.' + Fraction;
  if Value < 0 then Result := '-' + Result;
end;

function Quoted(const Value: string): string;
begin
  // Validation has already refused control characters.
  Result := '"' + StringReplace(StringReplace(Value, '\', '\\', [rfReplaceAll]), '"', '\"', [rfReplaceAll]) + '"';
end;

function DotsPerMm(Dpi: Integer): string;
var
  Micro: Int64;
begin
  Micro := (Int64(Dpi) * 10000000 + 127) div 254;
  Result := Format('%d.%.6d', [Micro div 1000000, Micro mod 1000000]);
end;

function LabelTemplateJSON(const Setup: TLabelSetup; Version: Integer): string;
var
  PageWidth, PageHeight: Integer;
begin
  PageWidth := Setup.WidthUm;
  PageHeight := Setup.HeightUm;
  if Setup.Orientation = 90 then
  begin
    PageWidth := Setup.HeightUm;
    PageHeight := Setup.WidthUm;
  end;
  Result := Format('{"schemaVersion":1,"layout":"radhe-packing-slip","version":%d,"companyName":%s,"location":%s,' +
    '"logoSha256":"%s","widthUm":%d,"heightUm":%d,"fontFamily":%s,"minimumFontCentiPt":%d,"strokeUm":%d,' +
    '"dateFormat":"dd/MM/yyyy","boxMinDigits":2}', [Version, Quoted(Setup.CompanyName), Quoted(Setup.LocationText),
    SHA256Bytes(Setup.LogoBytes), PageWidth, PageHeight, Quoted(Setup.FontFamily), Setup.FontCentiPt, Setup.StrokeUm]);
end;

function LabelStockJSON(const Setup: TLabelSetup; ProfileID: Int64): string;
begin
  Result := Format('{"schemaVersion":1,"profileId":%d,"revision":1,"host":%s,"queueName":%s,"model":%s,' +
    '"backend":"WINDOWS","widthUm":%d,"heightUm":%d,"gapUm":%d,"media":"%s","thermalMode":"%s",' +
    '"dotsPerMmX":%s,"dotsPerMmY":%s,"offsetXUm":%d,"offsetYUm":%d,"orientation":%d,"qualified":true}',
    [ProfileID, Quoted(Setup.Host), Quoted(Setup.QueueName), Quoted(Setup.Model), Setup.WidthUm, Setup.HeightUm,
    Setup.GapUm, Setup.Media, Setup.ThermalMode, DotsPerMm(Setup.DpiX), DotsPerMm(Setup.DpiY),
    Setup.OffsetXUm, Setup.OffsetYUm, Setup.Orientation]);
end;

function LabelSetupFromJSON(const TemplateJSON, StockJSON: string): TLabelSetup;
var
  Template: TSlipTemplate;
  Stock: TSlipStock;
begin
  Template := ReadSlipTemplate(TemplateJSON);
  Stock := ReadSlipStock(StockJSON);
  Result := Default(TLabelSetup);
  Result.CompanyName := Template.CompanyName;
  Result.LocationText := Template.Location;
  Result.FontFamily := Template.FontFamily;
  Result.FontCentiPt := Template.MinimumFontCentiPt;
  Result.StrokeUm := Template.StrokeUm;
  Result.Host := Stock.Host;
  Result.QueueName := Stock.QueueName;
  Result.Model := Stock.Model;
  Result.Media := Stock.Media;
  Result.ThermalMode := Stock.ThermalMode;
  Result.WidthUm := Stock.WidthUm;
  Result.HeightUm := Stock.HeightUm;
  Result.GapUm := Stock.GapUm;
  Result.OffsetXUm := Stock.OffsetXUm;
  Result.OffsetYUm := Stock.OffsetYUm;
  Result.Orientation := Stock.Orientation;
  Result.DpiX := Round(Stock.DotsPerMmX * 25.4);
  Result.DpiY := Round(Stock.DotsPerMmY * 25.4);
end;

function TPublishedLabelSetup.Title: string;
begin
  Result := Format('%s v%d', [Setup.Name, Version]);
end;

function TPublishedLabelSetup.Description: string;
const
  States: array[Boolean] of string = ('No longer offered', 'Offered');
begin
  Result := Format('%s  |  %s x %s mm, %d dpi  |  %s  |  published %s by %s', [Title, FormatFixed(Setup.WidthUm, 3),
    FormatFixed(Setup.HeightUm, 3), Setup.DpiX, States[Offered], FormatDateTime('yyyy-mm-dd', PublishedUTC),
    PublishedBy]);
end;

function CleanText(const Value, FieldName: string; Limit: Integer): string;
var
  C: Char;
begin
  Result := Trim(Value);
  ValidateText(Result, FieldName, Limit, True);
  for C in Result do
    if Ord(C) < 32 then Invalid(FieldName + ' must be a single line.');
end;

procedure RequireRange(Value, Low, High: Integer; const MessageText: string);
begin
  if (Value < Low) or (Value > High) then Invalid(MessageText);
end;

function Cleaned(const Setup: TLabelSetup; Today: TDateTime): TLabelSetup;
begin
  Result := Setup;
  Result.LogoBytes := Copy(Setup.LogoBytes);
  Result.Name := CleanText(Setup.Name, 'Setup name', 60);
  Result.CompanyName := CleanText(Setup.CompanyName, 'Company name', 200);
  Result.LocationText := CleanText(Setup.LocationText, 'Location', 200);
  if Length(Result.LogoBytes) = 0 then Invalid('Choose the logo file.');
  Result.FontFamily := CleanText(Setup.FontFamily, 'Font', 100);
  RequireRange(Setup.FontCentiPt, 1, 7200, 'Smallest text must be more than 0 and at most 72 points.');
  RequireRange(Setup.WidthUm, 1, MaxSlipUm, 'Label width must be more than 0 and at most 1000 mm.');
  RequireRange(Setup.HeightUm, 1, MaxSlipUm, 'Label length must be more than 0 and at most 1000 mm.');
  RequireRange(Setup.StrokeUm, 1, Min(Setup.WidthUm, Setup.HeightUm) - 1,
    'Line thickness must be more than 0 and smaller than the label.');
  if (Setup.Media <> 'GAP') and (Setup.Media <> 'BLACK_MARK') and (Setup.Media <> 'CONTINUOUS') then
    Invalid('Choose how the labels are separated.');
  if Setup.Media = 'CONTINUOUS' then
    RequireRange(Setup.GapUm, 0, 0, 'A continuous roll has no gap. Enter 0.')
  else
    RequireRange(Setup.GapUm, 1, MaxSlipUm, 'Measure the gap or black mark and enter its height.');
  Result.MeasuredBy := CleanText(Setup.MeasuredBy, 'Measured by', 100);
  if (Setup.MeasuredOn < EncodeDate(2000, 1, 1)) or (Frac(Setup.MeasuredOn) <> 0) then
    Invalid('Enter the date the label was measured.');
  if Setup.MeasuredOn > Today then Invalid('The measuring date is in the future.');
  Result.MeasureNote := CleanText(Setup.MeasureNote, 'How it was measured', 500);
  Result.Host := CleanText(Setup.Host, 'Computer name', 255);
  Result.QueueName := CleanText(Setup.QueueName, 'Windows printer name', 255);
  Result.Model := CleanText(Setup.Model, 'Printer model', 100);
  RequireRange(Setup.DpiX, 50, 2540, 'Printer resolution must be from 50 to 2540 dpi.');
  RequireRange(Setup.DpiY, 50, 2540, 'Printer resolution must be from 50 to 2540 dpi.');
  if (Setup.ThermalMode <> 'TRANSFER') and (Setup.ThermalMode <> 'DIRECT') then
    Invalid('Choose whether the printer uses a ribbon.');
  if (Setup.Orientation <> 0) and (Setup.Orientation <> 90) then Invalid('Choose the slip direction.');
  if (Abs(Int64(Setup.OffsetXUm)) >= Setup.WidthUm) or (Abs(Int64(Setup.OffsetYUm)) >= Setup.HeightUm) then
    Invalid('An offset moves the slip off the label.');
end;

function SampleLabels(const Setup: TLabelSetup): TSlipPreviewData;
var
  Fields: TSlipFields;
begin
  Result := Default(TSlipPreviewData);
  Result.TemplateJSON := LabelTemplateJSON(Setup, 1);
  Result.StockJSON := LabelStockJSON(Setup, 1);
  Result.LogoBytes := Setup.LogoBytes;
  Result.Description := 'Sample text with your logo and label size. Compare it with a real label. ' +
    'The last sample shows a long name and address.';
  Fields := Default(TSlipFields);
  Fields.TemplateVersionID := 1;
  Fields.TemplateHash := SHA256UTF8(Result.TemplateJSON);
  Fields.CompanyName := Setup.CompanyName;
  Fields.Location := Setup.LocationText;
  Fields.CustomerName := 'Sample Customer';
  Fields.DeliveryAddress := 'Unit 5, Sample Estate' + #13#10 + 'Sample City 360003';
  Fields.LabelName := 'SAMPLE PRODUCT 50 x 25';
  Fields.Quantity := 6000;
  Fields.PackingText := '4 ROLL X 1500';
  Fields.BoxNumber := 1;
  Fields.BoxTotal := 12;
  Fields.PONumber := 'PO/2026/0123';
  Fields.HasPODate := True;
  Fields.PODate := EncodeDate(2026, 10, 27);
  Fields.DispatchDate := EncodeDate(2026, 11, 5);
  Result.Fields := [Fields];
  Fields.BoxNumber := 12;
  Fields.Quantity := 4750;
  Fields.PackingText := '3 ROLL X 1500 + 1 ROLL X 250 (PARTIAL)';
  Result.Fields := Result.Fields + [Fields];
  Fields.CustomerName := 'Sample Industrial Packaging and Trading Company Private Limited';
  Fields.DeliveryAddress := 'Plot 14, Phase II, Sample Industrial Estate, Behind Water Tank' + #13#10 +
    'National Highway 27, Sample City 360003, Sample State';
  Fields.LabelName := 'Sample Barcode Ribbon 110 mm x 300 m Black Wax Resin Premium';
  Result.Fields := Result.Fields + [Fields];
end;

constructor TLabelSetupService.Create(const Store: ILabelSetupStore; const ProofFactory: ISlipProofDeviceFactory);
begin
  inherited Create;
  if (Store = nil) or (ProofFactory = nil) then
    raise EMastersError.Create('Label setups require a store and a proof renderer.');
  FStore := Store;
  FProofFactory := ProofFactory;
end;

function TLabelSetupService.List: TArray<TPublishedLabelSetup>;
begin
  Result := FStore.List;
end;

function TLabelSetupService.Load(const Published: TPublishedLabelSetup): TLabelSetup;
begin
  Result := Published.Setup;
  Result.LogoBytes := FStore.ReadLogo(Published.ContextID);
end;

function TLabelSetupService.Prepare(const Setup: TLabelSetup; Today: TDateTime): TLabelSetupReview;
var
  Renderer: TSlipRenderService;
begin
  Result := Default(TLabelSetupReview);
  Result.Setup := Cleaned(Setup, Today);
  Result.Preview := SampleLabels(Result.Setup);
  Renderer := TSlipRenderService.Create(FProofFactory);
  try
    try
      // The same strict rendering an issue uses.
      Renderer.Render(Result.Preview.TemplateJSON, Result.Preview.StockJSON, Result.Preview.Fields[0],
        Result.Preview.LogoBytes, True, MaxSetupProofBytes);
    except
      on E: ESlipFieldOverflow do
        Invalid('An ordinary label does not fit this size: ' + E.Message);
      on E: EFixedSlipError do
        Invalid('A label cannot be drawn with these values: ' + E.Message);
    end;
  finally
    Renderer.Free;
  end;
  if CreateGUID(Result.OperationID) <> 0 then
    raise EMastersError.Create('Could not create a publication identity.');
end;

function TLabelSetupService.Publish(const Review: TLabelSetupReview): TPublishedLabelSetup;
var
  Setup: TLabelSetup;
begin
  if IsEqualGUID(Review.OperationID, TGUID.Empty) then Invalid('Preview the label before publishing it.');
  Setup := Review.Setup;
  Result := FStore.Publish(Review.OperationID, Setup,
    procedure(const Stored: TPublishedLabelSetup; const StoredLogo: TBytes)
    begin
      if (Stored.TemplateJSON <> LabelTemplateJSON(Setup, Stored.Version)) or
         (Stored.StockJSON <> LabelStockJSON(Setup, ReadSlipStock(Stored.StockJSON).ProfileID)) or
         (SHA256Bytes(StoredLogo) <> SHA256Bytes(Setup.LogoBytes)) then
        raise EMastersError.Create('The database stored different values than you previewed. Nothing was published.');
    end);
end;

procedure TLabelSetupService.Close(ContextID: Int64);
begin
  FStore.Close(ContextID);
end;

end.

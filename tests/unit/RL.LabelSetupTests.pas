unit RL.LabelSetupTests;

interface

uses
  System.SysUtils, DUnitX.TestFramework,
  RL.LabelSetup, RL.SlipRender;

type
  [TestFixture]
  TLabelSetupTests = class
  private
    FStore: ILabelSetupStore;
    FFactory: ISlipProofDeviceFactory;
    FService: TLabelSetupService;
    procedure Refused(const Setup: TLabelSetup; const Expected: string);
  public
    [Setup] procedure SetUp;
    [TearDown] procedure TearDown;
    [Test] procedure NumbersAreReadStrictly;
    [Test] procedure NumbersAreWrittenAsRead;
    [Test] procedure ConfigurationMatchesTheDatabaseText;
    [Test] procedure ConfigurationSurvivesQuotesAndUnicode;
    [Test] procedure ResolutionIsStoredAsDotsPerMillimetre;
    [Test] procedure PrepareDrawsSamplesAndStoresNothing;
    [Test] procedure MeasurementsAreRequired;
    [Test] procedure PrinterAndAppearanceAreChecked;
    [Test] procedure SizeThatCannotHoldALabelIsRefused;
    [Test] procedure PublishStoresExactlyWhatWasPreviewed;
    [Test] procedure DifferentStoredValuesAreRefused;
    [Test] procedure LostAnswerCanBeFinishedWithoutPublishingTwice;
    [Test] procedure PublishNeedsAPreview;
    [Test] procedure LoadBringsBackTheLogo;
  end;

implementation

uses
  RL.FixedSlipModel, RL.FixedSlipLayout, RL.SlipGeometry, RL.SlipBitmap, RL.SlipPreviewData, RL.Masters;

type
  TSetupDevice = class(TInterfacedObject, ISlipProofDevice)
  private
    FGeometry: TSlipGeometry;
  public
    constructor Create(const Geometry: TSlipGeometry);
    function ResolveFont(const Family: string): TSlipFontIdentity;
    function Measure(const Font: TSlipFontIdentity; const Text: string; CentiPt: Integer): TSlipTextMeasurement;
    function Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
  end;

  TSetupFactory = class(TInterfacedObject, ISlipProofDeviceFactory)
  public
    function OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
  end;

  // Stands for the database. Tamper changes what it stores.
  TSetupStore = class(TInterfacedObject, ILabelSetupStore)
  public
    Rows: TArray<TPublishedLabelSetup>;
    Logos: TArray<TBytes>;
    Operation: TGUID;
    Calls: Integer;
    LoseAnswer: Boolean;
    Tamper: TProc<TArray<TPublishedLabelSetup>, TArray<TBytes>>;
    function List: TArray<TPublishedLabelSetup>;
    function ReadLogo(ContextID: Int64): TBytes;
    function Publish(const OperationID: TGUID; const Setup: TLabelSetup;
      const Check: TLabelSetupCheck): TPublishedLabelSetup;
    procedure Close(ContextID: Int64);
  end;

constructor TSetupDevice.Create(const Geometry: TSlipGeometry);
begin
  inherited Create;
  FGeometry := Geometry;
end;

function TSetupDevice.ResolveFont(const Family: string): TSlipFontIdentity;
begin
  Result.Family := Family;
  Result.SHA256 := StringOfChar('a', 64);
end;

function TSetupDevice.Measure(const Font: TSlipFontIdentity; const Text: string;
  CentiPt: Integer): TSlipTextMeasurement;
begin
  Result.WidthUm := Length(Text) * CentiPt;
  Result.HeightUm := 2 * CentiPt;
  Result.HasGlyphs := True;
end;

function TSetupDevice.Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
var
  Pixels: TBytes;
begin
  SetLength(Pixels, FGeometry.LogicalWidthDots * FGeometry.LogicalHeightDots * 4);
  FillChar(Pixels[0], Length(Pixels), $FF);
  Result := EncodeMonochromeProof(FGeometry, @Pixels[0], Length(Pixels));
end;

function TSetupFactory.OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
begin
  Result := TSetupDevice.Create(Geometry);
end;

function TSetupStore.List: TArray<TPublishedLabelSetup>;
begin
  Result := Rows;
end;

function TSetupStore.ReadLogo(ContextID: Int64): TBytes;
begin
  Result := Logos[ContextID - 1];
end;

function TSetupStore.Publish(const OperationID: TGUID; const Setup: TLabelSetup;
  const Check: TLabelSetupCheck): TPublishedLabelSetup;
var
  Row: TPublishedLabelSetup;
  NewRows: TArray<TPublishedLabelSetup>;
  NewLogos: TArray<TBytes>;
begin
  Inc(Calls);
  if (Length(Rows) > 0) and IsEqualGUID(OperationID, Operation) then
  begin
    Check(Rows[High(Rows)], Logos[High(Logos)]);
    Exit(Rows[High(Rows)]);
  end;
  Row := Default(TPublishedLabelSetup);
  Row.ContextID := Length(Rows) + 1;
  Row.Version := Length(Rows) + 1;
  Row.Offered := True;
  Row.TemplateJSON := LabelTemplateJSON(Setup, Row.Version);
  Row.StockJSON := LabelStockJSON(Setup, 40 + Row.Version);
  Row.Setup := Setup;
  Row.Setup.LogoBytes := nil;
  NewRows := Rows + [Row];
  NewLogos := Logos + [Copy(Setup.LogoBytes)];
  if Assigned(Tamper) then Tamper(NewRows, NewLogos);
  Check(NewRows[High(NewRows)], NewLogos[High(NewLogos)]);
  Rows := NewRows;
  Logos := NewLogos;
  Operation := OperationID;
  if LoseAnswer then
  begin
    LoseAnswer := False;
    raise EMastersCommitUnknown.Create('The answer was lost.');
  end;
  Result := Row;
end;

procedure TSetupStore.Close(ContextID: Int64);
begin
  Rows[ContextID - 1].Offered := False;
end;

function MeasuredDay: TDateTime;
begin
  Result := EncodeDate(2026, 12, 24);
end;

function GoodSetup: TLabelSetup;
begin
  Result := Default(TLabelSetup);
  Result.Name := 'Dispatch label';
  Result.CompanyName := 'RADHE LABELS';
  Result.LocationText := 'Rajkot';
  Result.LogoBytes := SyntheticPreviewData.LogoBytes;
  Result.FontFamily := 'Arial';
  Result.FontCentiPt := 900;
  Result.StrokeUm := 500;
  Result.Host := 'PC1';
  Result.QueueName := 'TSC TTP-384MT';
  Result.Model := 'TTP-384MT';
  Result.Media := 'GAP';
  Result.ThermalMode := 'TRANSFER';
  Result.WidthUm := 150000;
  Result.HeightUm := 100000;
  Result.GapUm := 3000;
  Result.DpiX := 300;
  Result.DpiY := 300;
  Result.MeasuredBy := 'Asha';
  Result.MeasuredOn := MeasuredDay;
  Result.MeasureNote := 'Steel ruler';
end;

procedure TLabelSetupTests.SetUp;
begin
  FStore := TSetupStore.Create;
  FFactory := TSetupFactory.Create;
  FService := TLabelSetupService.Create(FStore, FFactory);
end;

procedure TLabelSetupTests.TearDown;
begin
  FreeAndNil(FService);
  FStore := nil;
  FFactory := nil;
end;

procedure TLabelSetupTests.Refused(const Setup: TLabelSetup; const Expected: string);
var
  Message: string;
begin
  Message := '';
  try
    FService.Prepare(Setup, MeasuredDay);
  except
    on E: EMastersInvalidInput do Message := E.Message;
  end;
  Assert.IsTrue(Message.Contains(Expected), Format('"%s" instead of "%s"', [Message, Expected]));
  Assert.AreEqual(0, (FStore as TSetupStore).Calls);
end;

procedure TLabelSetupTests.NumbersAreReadStrictly;
const
  Wrong: array[0..11] of string = ('', ' ', '-', '.', '1,5', '1.2345', '1.2.3', '1e3', '$10', '+5', '12 5',
    '99999999999');
var
  Value: string;
begin
  Assert.AreEqual(100500, ParseFixed('100.5', 'Width', 3));
  Assert.AreEqual(100000, ParseFixed(' 100 ', 'Width', 3));
  Assert.AreEqual(1, ParseFixed('0.001', 'Width', 3));
  Assert.AreEqual(500, ParseFixed('.5', 'Width', 3));
  Assert.AreEqual(-1250, ParseFixed('-1.25', 'Offset', 3));
  Assert.AreEqual(300, ParseFixed('300', 'Resolution', 0));
  for Value in Wrong do
    Assert.WillRaise(procedure begin ParseFixed(Value, 'Width', 3); end, EMastersInvalidInput, Value);
  Assert.WillRaise(procedure begin ParseFixed('300.5', 'Resolution', 0); end, EMastersInvalidInput);
end;

procedure TLabelSetupTests.NumbersAreWrittenAsRead;
const
  Texts: array[0..5] of string = ('100.5', '100', '0.001', '0', '-0.25', '1000');
var
  Text: string;
begin
  for Text in Texts do Assert.AreEqual(Text, FormatFixed(ParseFixed(Text, 'Value', 3), 3));
end;

procedure TLabelSetupTests.ConfigurationMatchesTheDatabaseText;
var
  Setup: TLabelSetup;
begin
  Setup := GoodSetup;
  Setup.Orientation := 90;
  // Migration 017 builds this text; the integration test compares it with the real database.
  Assert.AreEqual('{"schemaVersion":1,"layout":"radhe-packing-slip","version":2,"companyName":"RADHE LABELS",' +
    '"location":"Rajkot","logoSha256":"' + SHA256Bytes(Setup.LogoBytes) + '","widthUm":100000,"heightUm":150000,' +
    '"fontFamily":"Arial","minimumFontCentiPt":900,"strokeUm":500,"dateFormat":"dd/MM/yyyy","boxMinDigits":2}',
    LabelTemplateJSON(Setup, 2));
  Assert.AreEqual('{"schemaVersion":1,"profileId":7,"revision":1,"host":"PC1","queueName":"TSC TTP-384MT",' +
    '"model":"TTP-384MT","backend":"WINDOWS","widthUm":150000,"heightUm":100000,"gapUm":3000,"media":"GAP",' +
    '"thermalMode":"TRANSFER","dotsPerMmX":11.811024,"dotsPerMmY":11.811024,"offsetXUm":0,"offsetYUm":0,' +
    '"orientation":90,"qualified":true}', LabelStockJSON(Setup, 7));
end;

procedure TLabelSetupTests.ConfigurationSurvivesQuotesAndUnicode;
var
  Setup, Copied: TLabelSetup;
begin
  Setup := GoodSetup;
  Setup.CompanyName := 'Radhe "Labels" \ ' + #$0930#$093E#$0927#$0947;
  Setup.QueueName := '\\SERVER\TSC "1"';
  Copied := LabelSetupFromJSON(LabelTemplateJSON(Setup, 1), LabelStockJSON(Setup, 1));
  Assert.AreEqual(Setup.CompanyName, Copied.CompanyName);
  Assert.AreEqual(Setup.QueueName, Copied.QueueName);
  Assert.AreEqual(Setup.WidthUm, Copied.WidthUm);
  Assert.AreEqual(Setup.GapUm, Copied.GapUm);
  Assert.AreEqual(Setup.FontCentiPt, Copied.FontCentiPt);
end;

procedure TLabelSetupTests.ResolutionIsStoredAsDotsPerMillimetre;
var
  Setup, Copied: TLabelSetup;
  Dpi: Integer;
begin
  Setup := GoodSetup;
  for Dpi := 50 to 2540 do
  begin
    Setup.DpiX := Dpi;
    Copied := LabelSetupFromJSON(LabelTemplateJSON(Setup, 1), LabelStockJSON(Setup, 1));
    if Copied.DpiX <> Dpi then Assert.Fail(Format('%d dpi came back as %d', [Dpi, Copied.DpiX]));
  end;
  Assert.AreEqual(300, Copied.DpiY);
end;

procedure TLabelSetupTests.PrepareDrawsSamplesAndStoresNothing;
var
  Setup: TLabelSetup;
  Review: TLabelSetupReview;
begin
  Setup := GoodSetup;
  Setup.Name := '  Dispatch label ';
  Review := FService.Prepare(Setup, MeasuredDay);
  Assert.AreEqual('Dispatch label', Review.Setup.Name);
  Assert.IsFalse(IsEqualGUID(Review.OperationID, TGUID.Empty));
  Assert.AreEqual(3, Integer(Length(Review.Preview.Fields)));
  Assert.AreEqual('RADHE LABELS', Review.Preview.Fields[0].CompanyName);
  Assert.AreEqual(150000, ReadSlipStock(Review.Preview.StockJSON).WidthUm);
  Assert.AreEqual(0, (FStore as TSetupStore).Calls);
end;

procedure TLabelSetupTests.MeasurementsAreRequired;
var
  Setup: TLabelSetup;
begin
  Setup := GoodSetup; Setup.WidthUm := 0; Refused(Setup, 'Label width');
  Setup := GoodSetup; Setup.HeightUm := MaxSlipUm + 1; Refused(Setup, 'Label length');
  Setup := GoodSetup; Setup.GapUm := 0; Refused(Setup, 'gap or black mark');
  Setup := GoodSetup; Setup.Media := 'CONTINUOUS'; Refused(Setup, 'no gap');
  Setup := GoodSetup; Setup.Media := ''; Refused(Setup, 'separated');
  Setup := GoodSetup; Setup.MeasuredBy := ' '; Refused(Setup, 'Measured by');
  Setup := GoodSetup; Setup.MeasureNote := ''; Refused(Setup, 'How it was measured');
  Setup := GoodSetup; Setup.MeasuredOn := 0; Refused(Setup, 'date the label was measured');
  Setup := GoodSetup; Setup.MeasuredOn := MeasuredDay + 1; Refused(Setup, 'future');
end;

procedure TLabelSetupTests.PrinterAndAppearanceAreChecked;
var
  Setup: TLabelSetup;
begin
  Setup := GoodSetup; Setup.Name := StringOfChar('n', 61); Refused(Setup, 'Setup name');
  Setup := GoodSetup; Setup.CompanyName := 'Two' + #10 + 'lines'; Refused(Setup, 'single line');
  Setup := GoodSetup; Setup.LogoBytes := nil; Refused(Setup, 'logo');
  Setup := GoodSetup; Setup.LogoBytes := TEncoding.ASCII.GetBytes('not a picture'); Refused(Setup, 'cannot be drawn');
  Setup := GoodSetup; Setup.FontFamily := ''; Refused(Setup, 'Font');
  Setup := GoodSetup; Setup.FontCentiPt := 0; Refused(Setup, 'Smallest text');
  Setup := GoodSetup; Setup.StrokeUm := 100000; Refused(Setup, 'Line thickness');
  Setup := GoodSetup; Setup.Host := ''; Refused(Setup, 'Computer name');
  Setup := GoodSetup; Setup.QueueName := ''; Refused(Setup, 'Windows printer name');
  Setup := GoodSetup; Setup.Model := ''; Refused(Setup, 'Printer model');
  Setup := GoodSetup; Setup.DpiY := 49; Refused(Setup, 'resolution');
  Setup := GoodSetup; Setup.ThermalMode := ''; Refused(Setup, 'ribbon');
  Setup := GoodSetup; Setup.Orientation := 180; Refused(Setup, 'direction');
  Setup := GoodSetup; Setup.OffsetXUm := 150000; Refused(Setup, 'offset');
end;

procedure TLabelSetupTests.SizeThatCannotHoldALabelIsRefused;
var
  Setup: TLabelSetup;
begin
  Setup := GoodSetup;
  Setup.WidthUm := 20000;
  Setup.HeightUm := 15000;
  Refused(Setup, 'does not fit this size');
end;

procedure TLabelSetupTests.PublishStoresExactlyWhatWasPreviewed;
var
  Review: TLabelSetupReview;
  Published: TPublishedLabelSetup;
begin
  Review := FService.Prepare(GoodSetup, MeasuredDay);
  Published := FService.Publish(Review);
  Assert.AreEqual<Int64>(1, Published.ContextID);
  Assert.AreEqual('Dispatch label v1', Published.Title);
  Assert.AreEqual(1, Integer(Length(FService.List)));
  FService.Close(1);
  Assert.IsFalse(FService.List[0].Offered);
end;

procedure TLabelSetupTests.DifferentStoredValuesAreRefused;
var
  Review: TLabelSetupReview;
  Store: TSetupStore;

  procedure Expect(const Change: TProc<TArray<TPublishedLabelSetup>, TArray<TBytes>>);
  begin
    Store.Tamper := Change;
    Assert.WillRaise(procedure begin FService.Publish(Review); end, EMastersError);
    Assert.AreEqual(0, Integer(Length(Store.Rows)));
  end;

begin
  Store := FStore as TSetupStore;
  Review := FService.Prepare(GoodSetup, MeasuredDay);
  Expect(procedure(Rows: TArray<TPublishedLabelSetup>; Logos: TArray<TBytes>)
    begin
      Rows[0].StockJSON := StringReplace(Rows[0].StockJSON, '"widthUm":150000', '"widthUm":150001', []);
    end);
  Expect(procedure(Rows: TArray<TPublishedLabelSetup>; Logos: TArray<TBytes>)
    begin
      Rows[0].TemplateJSON := StringReplace(Rows[0].TemplateJSON, 'Rajkot', 'Surat', []);
    end);
  Expect(procedure(Rows: TArray<TPublishedLabelSetup>; Logos: TArray<TBytes>)
    begin
      Logos[0] := Logos[0] + [0];
    end);
end;

procedure TLabelSetupTests.LostAnswerCanBeFinishedWithoutPublishingTwice;
var
  Review: TLabelSetupReview;
  Store: TSetupStore;
begin
  Store := FStore as TSetupStore;
  Store.LoseAnswer := True;
  Review := FService.Prepare(GoodSetup, MeasuredDay);
  Assert.WillRaise(procedure begin FService.Publish(Review); end, EMastersCommitUnknown);
  Assert.AreEqual(1, FService.Publish(Review).Version);
  Assert.AreEqual(1, Integer(Length(Store.Rows)));
end;

procedure TLabelSetupTests.PublishNeedsAPreview;
var
  Review: TLabelSetupReview;
begin
  Review := Default(TLabelSetupReview);
  Review.Setup := GoodSetup;
  Assert.WillRaise(procedure begin FService.Publish(Review); end, EMastersInvalidInput);
  Assert.AreEqual(0, (FStore as TSetupStore).Calls);
end;

procedure TLabelSetupTests.LoadBringsBackTheLogo;
var
  Setup: TLabelSetup;
begin
  FService.Publish(FService.Prepare(GoodSetup, MeasuredDay));
  Assert.AreEqual(0, Integer(Length(FService.List[0].Setup.LogoBytes)));
  Setup := FService.Load(FService.List[0]);
  Assert.AreEqual(SHA256Bytes(GoodSetup.LogoBytes), SHA256Bytes(Setup.LogoBytes));
  Assert.AreEqual('Asha', Setup.MeasuredBy);
end;

end.

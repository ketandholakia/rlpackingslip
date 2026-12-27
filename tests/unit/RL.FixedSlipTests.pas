unit RL.FixedSlipTests;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TFixedSlipTests = class
  public
    [Test] procedure DensityAndAbsoluteRounding;
    [Test] procedure DimensionsAndResolutionAreBounded;
    [Test] procedure OrientationAndOffset;
    [Test] procedure GoldenBorderAndAllRegions;
    [Test] procedure WrappingAndMixedPacking;
    [Test] procedure MinimumFontAndOverflow;
    [Test] procedure InvalidLogoAndFonts;
    [Test] procedure DatesAndBoxNumbers;
    [Test] procedure DraftPreviewIsItemScopedAndIsolated;
    [Test] procedure HistoricalProofIsImmutable;
    [Test] procedure ProductionRequiresApprovalAndQualifiedStock;
    [Test] procedure DeviceReleasedOnFailure;
    [Test] procedure DeterministicSceneAndProof;
    [Test] procedure WindowsOffscreenProofIsRepeatable;
    [Test] procedure SampleSlip148x100At300DpiFitsWithoutClipping;
  end;

implementation

uses
  System.SysUtils, Winapi.Windows, RL.FixedSlipModel, RL.SlipGeometry, RL.FixedSlipLayout,
  RL.SlipRender, RL.SlipPreviewData, RL.SlipBitmap, RL.DispatchDrafts, RL.DispatchIssue,
  RL.DispatchWorkflow, RL.PackingPlanner, RL.WindowsSlipProof;

type
  TMockDevice = class(TInterfacedObject, ISlipProofDevice)
  private
    FGeometry: TSlipGeometry;
    FDestroyed: PInteger;
  public
    FontOverride: string;
    MissingGlyphs, FailRender: Boolean;
    constructor Create(const Geometry: TSlipGeometry; Destroyed: PInteger);
    destructor Destroy; override;
    function ResolveFont(const Family: string): TSlipFontIdentity;
    function Measure(const Font: TSlipFontIdentity; const Text: string; CentiPt: Integer): TSlipTextMeasurement;
    function Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
  end;

  TMockFactory = class(TInterfacedObject, ISlipProofDeviceFactory)
  public
    Opened, Destroyed: Integer;
    FontOverride: string;
    MissingGlyphs, FailRender: Boolean;
    function OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
  end;

  TMockIssuedReader = class(TInterfacedObject, IIssuedSlipReader)
  public
    Item: TIssuedSlipItem;
    Snapshot: TIssuedSlipSnapshot;
    function ListItems(const DispatchID: TGUID): TArray<TIssuedSlipItem>;
    function ReadBox(const DispatchID: TGUID; ItemID: Int64; BoxNumber: Integer): TIssuedSlipSnapshot;
  end;

constructor TMockDevice.Create(const Geometry: TSlipGeometry; Destroyed: PInteger);
begin
  inherited Create;
  FGeometry := Geometry;
  FDestroyed := Destroyed;
end;

destructor TMockDevice.Destroy;
begin
  Inc(FDestroyed^);
  inherited;
end;

function TMockDevice.ResolveFont(const Family: string): TSlipFontIdentity;
begin
  Result.Family := Family;
  if FontOverride <> '' then Result.Family := FontOverride;
  Result.SHA256 := StringOfChar('a', 64);
end;

function TMockDevice.Measure(const Font: TSlipFontIdentity; const Text: string;
  CentiPt: Integer): TSlipTextMeasurement;
begin
  Result.WidthUm := Length(Text) * CentiPt;
  Result.HeightUm := 2 * CentiPt;
  Result.HasGlyphs := not MissingGlyphs;
end;

function TMockDevice.Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
var
  Pixels: TBytes;
begin
  if FailRender then raise EFixedSlipError.Create('Injected raster failure.');
  SetLength(Pixels, FGeometry.LogicalWidthDots * FGeometry.LogicalHeightDots * 4);
  FillChar(Pixels[0], Length(Pixels), $FF);
  Result := EncodeMonochromeProof(FGeometry, @Pixels[0], Length(Pixels));
end;

function TMockFactory.OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
var
  Device: TMockDevice;
begin
  Inc(Opened);
  Device := TMockDevice.Create(Geometry, @Destroyed);
  Device.FontOverride := FontOverride;
  Device.MissingGlyphs := MissingGlyphs;
  Device.FailRender := FailRender;
  Result := Device;
end;

function TMockIssuedReader.ListItems(const DispatchID: TGUID): TArray<TIssuedSlipItem>;
begin
  Result := [Item];
end;

function TMockIssuedReader.ReadBox(const DispatchID: TGUID; ItemID: Int64;
  BoxNumber: Integer): TIssuedSlipSnapshot;
begin
  Assert.AreEqual(Item.ItemID, ItemID);
  Assert.AreEqual(1, BoxNumber);
  Result := Snapshot;
end;

function RenderFixture(const Data: TSlipPreviewData; const Factory: ISlipProofDeviceFactory;
  ForIssue: Boolean = False): TSlipProof;
var
  Service: TSlipRenderService;
begin
  Service := TSlipRenderService.Create(Factory);
  try
    Result := Service.Render(Data.TemplateJSON, Data.StockJSON, Data.Fields[0],
      Data.LogoBytes, ForIssue, 3000000);
  finally
    Service.Free;
  end;
end;

function SlotText(const Scene: TSlipScene; const Slot: string): string;
var
  Primitive: TSlipPrimitive;
begin
  Result := '';
  for Primitive in Scene.Primitives do
    if (Primitive.Kind = spText) and (Primitive.Slot = Slot) then
      Result := Result + Primitive.Text;
end;

procedure TFixedSlipTests.DensityAndAbsoluteRounding;
var
  Data: TSlipPreviewData;
  Template: TSlipTemplate;
  Stock: TSlipStock;
  Geometry: TSlipGeometry;
  A, B: TSlipRect;
begin
  Data := SyntheticPreviewData;
  Template := ReadSlipTemplate(Data.TemplateJSON);
  Stock := ReadSlipStock(Data.StockJSON);
  Stock.DotsPerMmX := 203 / 25.4;
  Stock.DotsPerMmY := Stock.DotsPerMmX;
  Geometry := MakeSlipGeometry(Template, Stock);
  Assert.AreEqual(1199, Geometry.PhysicalWidthDots);
  Assert.AreEqual(799, Geometry.PhysicalHeightDots);
  Assert.AreEqual(121510, MonochromeProofByteCount(Geometry));
  Stock.DotsPerMmX := 300 / 25.4;
  Stock.DotsPerMmY := Stock.DotsPerMmX;
  Geometry := MakeSlipGeometry(Template, Stock);
  Assert.AreEqual(1772, Geometry.PhysicalWidthDots);
  Assert.AreEqual(1181, Geometry.PhysicalHeightDots);
  Assert.AreEqual(264606, MonochromeProofByteCount(Geometry));

  A := LogicalDotRect(Geometry, TSlipRect.Create(0, 0, 130, 1000));
  B := LogicalDotRect(Geometry, TSlipRect.Create(130, 0, 260, 1000));
  Assert.AreEqual(A.Right, B.Left);
  Assert.AreEqual(2, A.Width);
  Assert.AreEqual(1, B.Width);
  Assert.AreEqual(-1, RoundDots(-125, 4));
end;

procedure TFixedSlipTests.DimensionsAndResolutionAreBounded;
var
  Data: TSlipPreviewData;
  Template: TSlipTemplate;
  Stock: TSlipStock;
begin
  Data := SyntheticPreviewData;
  Template := ReadSlipTemplate(Data.TemplateJSON);
  Stock := ReadSlipStock(Data.StockJSON);
  Stock.WidthUm := 0;
  Assert.WillRaise(procedure begin MakeSlipGeometry(Template, Stock); end, EFixedSlipError);
  Stock.WidthUm := Template.WidthUm + 1;
  Assert.WillRaise(procedure begin MakeSlipGeometry(Template, Stock); end, EFixedSlipError);
  Stock.WidthUm := Template.WidthUm;
  Stock.DotsPerMmX := 0;
  Assert.WillRaise(procedure begin MakeSlipGeometry(Template, Stock); end, EFixedSlipError);
  Stock.DotsPerMmX := 10000;
  Assert.WillRaise(procedure begin MakeSlipGeometry(Template, Stock); end, EFixedSlipError);
  Assert.WillRaise(procedure begin ReadSlipStock('{"schemaVersion":[] }'); end, EFixedSlipError);
end;

procedure TFixedSlipTests.OrientationAndOffset;
const
  Angles: array[0..3] of Integer = (0, 90, 180, 270);
  Lefts: array[0..3] of Integer = (13, 1165, 1765, 27);
  Tops: array[0..3] of Integer = (22, 8, 1160, 1760);
var
  Data: TSlipPreviewData;
  Template: TSlipTemplate;
  Stock: TSlipStock;
  Geometry: TSlipGeometry;
  Bounds: TSlipRect;
  Index: Integer;
begin
  Data := SyntheticPreviewData;
  Template := ReadSlipTemplate(Data.TemplateJSON);
  for Index := 0 to High(Angles) do
  begin
    Stock := ReadSlipStock(Data.StockJSON);
    Stock.Orientation := Angles[Index];
    if Odd(Index) then
    begin
      Stock.WidthUm := Template.HeightUm;
      Stock.HeightUm := Template.WidthUm;
    end;
    Stock.OffsetXUm := 250;
    Stock.OffsetYUm := -167;
    Geometry := MakeSlipGeometry(Template, Stock);
    Bounds := PhysicalDotRect(Geometry, TSlipRect.Create(10, 24, 38, 38));
    Assert.AreEqual(Lefts[Index], Bounds.Left);
    Assert.AreEqual(Tops[Index], Bounds.Top);
    Assert.WillRaise(procedure begin RequireVisibleRect(Geometry,
      TSlipRect.Create(0, 0, Template.WidthUm, Template.HeightUm)); end, EFixedSlipError);
  end;
end;

procedure TFixedSlipTests.GoldenBorderAndAllRegions;
const
  Border: array[0..11, 0..3] of Integer = (
    (4650,5100,145350,5600), (4650,94300,145350,94800),
    (4650,5100,5150,94800), (144850,5100,145350,94800),
    (4650,23500,145350,24000), (4650,32700,145350,33200),
    (4650,48700,145350,49200), (4650,57800,145350,58300),
    (4650,66800,93900,67300), (4650,75800,93900,76300),
    (4650,84800,145350,85300), (93900,57800,94400,94800));
  Slots: array[0..11] of string = ('company.name','company.location','dispatch.customer_name',
    'dispatch.delivery_address','item.label_name','box.quantity','box.packing_text',
    'dispatch.dispatch_date','box.number_total','dispatch.po_number','dispatch.po_date','box.caption');
var
  Proof: TSlipProof;
  Primitive: TSlipPrimitive;
  Bounds: TSlipRect;
  Slot: string;
  Count, LogoCount: Integer;
begin
  Proof := RenderFixture(SyntheticPreviewData, TMockFactory.Create);
  Count := 0;
  LogoCount := 0;
  for Primitive in Proof.Scene.Primitives do
  begin
    Bounds := Primitive.Bounds;
    RequireVisibleRect(Proof.Scene.Geometry, Bounds, Primitive.Kind = spFill);
    if Primitive.Kind = spLogo then
    begin
      Inc(LogoCount);
      Assert.AreEqual(Bounds.Width, Bounds.Height);
    end;
    if Primitive.Kind <> spFill then Continue;
    Assert.IsTrue(Count <= High(Border));
    Assert.AreEqual(Border[Count,0], Bounds.Left);
    Assert.AreEqual(Border[Count,1], Bounds.Top);
    Assert.AreEqual(Border[Count,2], Bounds.Right);
    Assert.AreEqual(Border[Count,3], Bounds.Bottom);
    Inc(Count);
  end;
  Assert.AreEqual(Integer(Length(Border)), Count);
  Assert.AreEqual(1, LogoCount);
  for Slot in Slots do Assert.IsTrue(SlotText(Proof.Scene, Slot) <> '', Slot);
end;

procedure TFixedSlipTests.WrappingAndMixedPacking;
var
  Data: TSlipPreviewData;
  Proof: TSlipProof;
  Primitive: TSlipPrimitive;
  AddressLines: Integer;
begin
  Data := SyntheticPreviewData;
  Data.Fields[0].DeliveryAddress := 'Warehouse A' + #13#10 + 'Loading area';
  Data.Fields[0].LabelName := 'Synthetic Industrial Product Labels With A Longer Display Name';
  Data.Fields[0].PackingText := '9 ROLL X 1500 + 1 ROLL X 1000 + 1 ROLL X 500';
  Proof := RenderFixture(Data, TMockFactory.Create);
  AddressLines := 0;
  for Primitive in Proof.Scene.Primitives do
    if Primitive.Slot = 'dispatch.delivery_address' then Inc(AddressLines);
  Assert.AreEqual(2, AddressLines);
  Assert.AreEqual('Warehouse ALoading area', SlotText(Proof.Scene, 'dispatch.delivery_address'));
  Assert.AreEqual(Data.Fields[0].LabelName, SlotText(Proof.Scene, 'item.label_name'));
  Assert.AreEqual(Data.Fields[0].PackingText, SlotText(Proof.Scene, 'box.packing_text'));
end;

procedure TFixedSlipTests.MinimumFontAndOverflow;
var
  Data: TSlipPreviewData;
  Proof: TSlipProof;
  Primitive: TSlipPrimitive;
begin
  Data := SyntheticPreviewData;
  Proof := RenderFixture(Data, TMockFactory.Create);
  for Primitive in Proof.Scene.Primitives do
    if Primitive.Kind = spText then Assert.IsTrue(Primitive.FontCentiPt >= 900);
  Data.Fields[0].LabelName := StringOfChar('W', 500);
  try
    RenderFixture(Data, TMockFactory.Create);
    Assert.Fail('The oversized value should fail.');
  except
    on E: ESlipFieldOverflow do Assert.IsTrue(Pos('item.label_name', E.Message) > 0);
  end;
end;

procedure TFixedSlipTests.InvalidLogoAndFonts;
var
  Data: TSlipPreviewData;
  Factory: TMockFactory;
  DeviceFactory: ISlipProofDeviceFactory;
  Device: ISlipProofDevice;
begin
  Data := SyntheticPreviewData;
  Data.LogoBytes := nil;
  Assert.WillRaise(procedure begin RenderFixture(Data, TMockFactory.Create); end, EFixedSlipError);
  Data := SyntheticPreviewData;
  Data.LogoBytes[32] := Data.LogoBytes[32] xor 1;
  Assert.WillRaise(procedure begin RenderFixture(Data, TMockFactory.Create); end, EFixedSlipError);
  Data := SyntheticPreviewData;
  Factory := TMockFactory.Create;
  DeviceFactory := Factory;
  Factory.FontOverride := 'Substituted face';
  Assert.WillRaise(procedure begin RenderFixture(Data, DeviceFactory); end, ESlipFontError);
  Factory.FontOverride := '';
  Factory.MissingGlyphs := True;
  Assert.WillRaise(procedure begin RenderFixture(Data, DeviceFactory); end, ESlipFontError);

  Device := CreateWindowsSlipProofFactory.OpenDevice(
    MakeSlipGeometry(ReadSlipTemplate(Data.TemplateJSON), ReadSlipStock(Data.StockJSON)));
  Assert.WillRaise(procedure begin Device.ResolveFont('RL Missing T04 Face 7F9'); end, ESlipFontError);
end;

procedure TFixedSlipTests.DatesAndBoxNumbers;
var
  Data: TSlipPreviewData;
  Proof: TSlipProof;
  Index: Integer;
begin
  Assert.AreEqual('05/11/2026', FormatSlipDate(EncodeDate(2026, 11, 5)));
  for Index := 1 to 99 do Assert.AreEqual(Format('%.2d', [Index]), FormatBoxNumber(Index));
  Data := SyntheticPreviewData;
  Data.Fields[0].BoxNumber := 100;
  Data.Fields[0].BoxTotal := 109;
  Proof := RenderFixture(Data, TMockFactory.Create);
  Assert.AreEqual('100 / 109', SlotText(Proof.Scene, 'box.number_total'));
end;

procedure TFixedSlipTests.DraftPreviewIsItemScopedAndIsolated;
var
  Draft: TDispatchDraft;
  LineID: TGUID;
  Limits: TPackingLimits;
  Data: TSlipPreviewData;
  Session: TSlipPreviewSession;
begin
  Draft := Default(TDispatchDraft);
  Draft.HasDispatchDate := True;
  Draft.DispatchDate := EncodeDate(2026, 11, 5);
  SetLength(Draft.Lines, 2);
  CreateGUID(LineID);
  Draft.Lines[1].LineID := LineID;
  Draft.Lines[1].LabelName := 'Selected label';
  Limits.MaxItemQuantity := 100000;
  Limits.MaxBoxesPerItem := 10;
  Limits.MaxComponentsPerBox := 10;
  Draft.Lines[1].Quantity := 6500;
  Draft.Lines[1].Boxes := PlanUniformPacking(6500, 1500, 4, Limits, True);
  Data := SyntheticDraftPreview(Draft, LineID, 'Fixture customer', 'Fixture delivery');
  Session := TSlipPreviewSession.Create(Data, TMockFactory.Create);
  try
    Draft.Lines[1].Boxes[0].Quantity := 1;
    Data.Fields[0].LabelName := 'Changed after opening';
    Data.LogoBytes[0] := 0;
    Assert.AreEqual(2, Session.Count);
    Assert.AreEqual<Int64>(6000, Session.FieldsAt(0).Quantity);
    Assert.AreEqual<Int64>(500, Session.FieldsAt(1).Quantity);
    Assert.IsTrue(Pos('PARTIAL', Session.FieldsAt(1).PackingText) > 0);
    Assert.AreEqual('Selected label', Session.RenderAt(0).LabelName);
    Assert.WillRaise(procedure begin Session.RenderAt(2); end, EFixedSlipError);
  finally
    Session.Free;
  end;
end;

procedure TFixedSlipTests.HistoricalProofIsImmutable;
var
  Data: TSlipPreviewData;
  Proof, Original: TSlipProof;
  Reader: IIssuedSlipReader;
  Source: TMockIssuedReader;
  Session: TSlipPreviewSession;
  DispatchID: TGUID;
begin
  Data := SyntheticPreviewData;
  Original := RenderFixture(Data, TMockFactory.Create);
  Source := TMockIssuedReader.Create;
  Reader := Source;
  Source.Item.ItemID := 42;
  Source.Item.BoxCount := 1;
  Source.Snapshot.LabelID := 101;
  Source.Snapshot.TemplateVersionID := 1;
  Source.Snapshot.ProfileID := 1;
  Source.Snapshot.ProfileRevision := 1;
  Source.Snapshot.TemplateJSON := Data.TemplateJSON;
  Source.Snapshot.StockJSON := Data.StockJSON;
  Source.Snapshot.FieldsJSON :=
    '{"schemaVersion":1,"labelId":101,"templateVersionId":1,"templateHash":"' +
    SHA256UTF8(Data.TemplateJSON) + '","companyName":"RADHE LABELS","location":"Sample location",' +
    '"customerName":"Frozen customer","deliveryAddress":"Frozen address","labelName":"Frozen label",' +
    '"quantity":6000,"packingText":"4 ROLL X 1500","boxNo":1,"boxTotal":1,' +
    '"poNo":"000001","poDate":"2026-10-27","dispatchDate":"2026-11-05"}';
  Source.Snapshot.FieldsSHA256 := SHA256UTF8(Source.Snapshot.FieldsJSON);
  Source.Snapshot.ProofSHA256 := Original.SHA256;
  Source.Snapshot.ProofBytes := Copy(Original.BitmapBytes);
  CreateGUID(DispatchID);
  Session := TSlipPreviewSession.CreateIssued(Reader, DispatchID, Source.Item);
  try
    Proof := Session.RenderAt(0);
    Assert.IsTrue(Proof.Historical);
    Assert.AreEqual('Frozen label', Proof.LabelName);
    Assert.AreEqual(Original.SHA256, Proof.SHA256);
    Proof.BitmapBytes[0] := 0;
    Assert.AreEqual(Original.SHA256, Session.RenderAt(0).SHA256);
    Source.Snapshot.FieldsJSON := StringReplace(Source.Snapshot.FieldsJSON, 'Frozen', 'Changed', [rfReplaceAll]);
    Assert.WillRaise(procedure begin Session.RenderAt(0); end, EFixedSlipError);
  finally
    Session.Free;
  end;
end;

procedure TFixedSlipTests.ProductionRequiresApprovalAndQualifiedStock;
var
  Data: TSlipPreviewData;
  Factory: TMockFactory;
  DeviceFactory: ISlipProofDeviceFactory;
  Validator: IDispatchIssueLayoutValidator;
  Candidate: TDispatchIssueCandidate;
begin
  Data := SyntheticPreviewData;
  Factory := TMockFactory.Create;
  DeviceFactory := Factory;
  Assert.WillRaise(procedure begin RenderFixture(Data, DeviceFactory, True); end, EFixedSlipError);
  Validator := TCanonicalIssueLayoutValidator.Create(DeviceFactory);
  Candidate := Default(TDispatchIssueCandidate);
  Assert.WillRaise(procedure begin Validator.ValidateAndRenderProof(Candidate); end, EDispatchDraftInvalid);
  Assert.AreEqual(0, Factory.Opened);
end;

procedure TFixedSlipTests.DeviceReleasedOnFailure;
var
  Data: TSlipPreviewData;
  Factory: TMockFactory;
  DeviceFactory: ISlipProofDeviceFactory;
  Index: Integer;
begin
  Data := SyntheticPreviewData;
  Factory := TMockFactory.Create;
  DeviceFactory := Factory;
  Factory.FailRender := True;
  for Index := 1 to 3 do
    Assert.WillRaise(procedure begin RenderFixture(Data, DeviceFactory); end, EFixedSlipError);
  Assert.AreEqual(3, Factory.Opened);
  Assert.AreEqual(3, Factory.Destroyed);
end;

procedure TFixedSlipTests.DeterministicSceneAndProof;
var
  Data: TSlipPreviewData;
  First, Second: TSlipProof;
  A, B: TSlipPrimitive;
  Index: Integer;
begin
  Data := SyntheticPreviewData;
  First := RenderFixture(Data, TMockFactory.Create);
  Second := RenderFixture(Data, TMockFactory.Create);
  Assert.AreEqual(First.SHA256, Second.SHA256);
  Assert.AreEqual(Integer(Length(First.Scene.Primitives)), Integer(Length(Second.Scene.Primitives)));
  for Index := 0 to High(First.Scene.Primitives) do
  begin
    A := First.Scene.Primitives[Index];
    B := Second.Scene.Primitives[Index];
    Assert.AreEqual(Ord(A.Kind), Ord(B.Kind));
    Assert.AreEqual(A.Slot, B.Slot);
    Assert.AreEqual(A.Text, B.Text);
    Assert.AreEqual(A.FontCentiPt, B.FontCentiPt);
    Assert.AreEqual(A.Bounds.Left, B.Bounds.Left);
    Assert.AreEqual(A.Bounds.Top, B.Bounds.Top);
    Assert.AreEqual(A.Bounds.Right, B.Bounds.Right);
    Assert.AreEqual(A.Bounds.Bottom, B.Bounds.Bottom);
  end;
end;

procedure TFixedSlipTests.WindowsOffscreenProofIsRepeatable;
var
  Data: TSlipPreviewData;
  Factory: ISlipProofDeviceFactory;
  First, Later: TSlipProof;
  GDIObjectsBefore: DWORD;
  Index: Integer;
begin
  Data := SyntheticPreviewData;
  Factory := CreateWindowsSlipProofFactory;
  First := RenderFixture(Data, Factory);
  GDIObjectsBefore := GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS);
  for Index := 1 to 3 do
  begin
    Later := RenderFixture(Data, Factory);
    Assert.AreEqual(First.SHA256, Later.SHA256);
    Assert.AreEqual(First.Scene.Font.SHA256, Later.Scene.Font.SHA256);
    Assert.IsTrue(Length(Later.BitmapBytes) > 62);
  end;
  Assert.AreEqual<DWORD>(GDIObjectsBefore, GetGuiResources(GetCurrentProcess, GR_GDIOBJECTS));
end;

procedure TFixedSlipTests.SampleSlip148x100At300DpiFitsWithoutClipping;
const
  Slots: array[0..11] of string = ('company.name','company.location',
    'dispatch.customer_name','dispatch.delivery_address','item.label_name',
    'box.quantity','box.packing_text','dispatch.dispatch_date',
    'box.number_total','dispatch.po_number','dispatch.po_date','box.caption');
var
  Data: TSlipPreviewData;
  Template: TSlipTemplate;
  Stock: TSlipStock;
  Geometry: TSlipGeometry;
  Proof: TSlipProof;
  Primitive: TSlipPrimitive;
  Slot: string;
  FillCount, TextCount, LogoCount: Integer;
begin
  // Full sample slip on 148 x 100 mm stock, 2.75 mm gap and 300 dpi. The mock
  // proof device is deterministic and performs no hardware or Windows access.
  Data := SyntheticPreviewData;
  Data.TemplateJSON := StringReplace(Data.TemplateJSON,
    '"widthUm":150000,"heightUm":100000',
    '"widthUm":148000,"heightUm":100000', [rfReplaceAll]);
  Data.StockJSON := StringReplace(Data.StockJSON,
    '"widthUm":150000,"heightUm":100000,"gapUm":3000',
    '"widthUm":148000,"heightUm":100000,"gapUm":2750', [rfReplaceAll]);
  Data.StockJSON := StringReplace(Data.StockJSON,
    '"dotsPerMmX":12,"dotsPerMmY":12',
    '"dotsPerMmX":11.811024,"dotsPerMmY":11.811024', [rfReplaceAll]);
  Data.Fields[0].TemplateHash := SHA256UTF8(Data.TemplateJSON);

  Template := ReadSlipTemplate(Data.TemplateJSON);
  Stock := ReadSlipStock(Data.StockJSON);
  Assert.AreEqual(148000, Template.WidthUm);
  Assert.AreEqual(100000, Template.HeightUm);
  Assert.AreEqual(148000, Stock.WidthUm);
  Assert.AreEqual(100000, Stock.HeightUm);
  Assert.AreEqual(2750, Stock.GapUm);
  Assert.AreEqual('TRANSFER', Stock.ThermalMode);
  Assert.IsTrue(Abs(Stock.DotsPerMmX * 25.4 - 300) < 0.0001);
  Assert.IsTrue(Abs(Stock.DotsPerMmY * 25.4 - 300) < 0.0001);

  Geometry := MakeSlipGeometry(Template, Stock);
  Assert.AreEqual(148000, Geometry.WidthUm);
  Assert.AreEqual(100000, Geometry.HeightUm);
  Assert.AreEqual(1748, Geometry.PhysicalWidthDots);
  Assert.AreEqual(1181, Geometry.PhysicalHeightDots);

  Proof := RenderFixture(Data, TMockFactory.Create);
  Assert.AreEqual(1748, Proof.Scene.Geometry.PhysicalWidthDots);
  Assert.AreEqual(1181, Proof.Scene.Geometry.PhysicalHeightDots);
  Assert.IsTrue(Length(Proof.BitmapBytes) > 62);

  FillCount := 0;
  TextCount := 0;
  LogoCount := 0;
  for Primitive in Proof.Scene.Primitives do
  begin
    // The scene builder refuses any primitive that would clip; assert the
    // exact logical page and physical dot bounds again for every field.
    RequireVisibleRect(Proof.Scene.Geometry, Primitive.Bounds,
      Primitive.Kind = spFill);
    Assert.IsTrue(Primitive.Bounds.Left >= 0, Primitive.Slot);
    Assert.IsTrue(Primitive.Bounds.Top >= 0, Primitive.Slot);
    Assert.IsTrue(Primitive.Bounds.Right <= 148000, Primitive.Slot);
    Assert.IsTrue(Primitive.Bounds.Bottom <= 100000, Primitive.Slot);
    case Primitive.Kind of
      spFill: Inc(FillCount);
      spText: Inc(TextCount);
      spLogo: Inc(LogoCount);
    end;
  end;
  Assert.AreEqual(12, FillCount);
  Assert.AreEqual(1, LogoCount);
  Assert.IsTrue(TextCount >= 12);

  for Slot in Slots do
    Assert.IsTrue(SlotText(Proof.Scene, Slot) <> '', Slot);
  Assert.AreEqual('RADHE LABELS', SlotText(Proof.Scene, 'company.name'));
  Assert.AreEqual('Example Customer', SlotText(Proof.Scene, 'dispatch.customer_name'));
  Assert.AreEqual('TEST PRODUCT', SlotText(Proof.Scene, 'item.label_name'));
  Assert.AreEqual('6000', SlotText(Proof.Scene, 'box.quantity'));
  Assert.AreEqual('4 ROLL X 1500', SlotText(Proof.Scene, 'box.packing_text'));
  Assert.AreEqual('05/11/2026', SlotText(Proof.Scene, 'dispatch.dispatch_date'));
  Assert.AreEqual('01 / 17', SlotText(Proof.Scene, 'box.number_total'));
  Assert.AreEqual('5400094336', SlotText(Proof.Scene, 'dispatch.po_number'));
  Assert.AreEqual('27/10/2026', SlotText(Proof.Scene, 'dispatch.po_date'));
end;

end.

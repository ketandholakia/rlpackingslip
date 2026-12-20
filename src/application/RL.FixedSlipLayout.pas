unit RL.FixedSlipLayout;

interface

uses
  RL.FixedSlipModel, RL.SlipGeometry;

type
  TSlipFontIdentity = record
    Family, SHA256: string;
  end;

  TSlipTextMeasurement = record
    WidthUm, HeightUm: Integer;
    HasGlyphs: Boolean;
  end;

  ISlipTextMetrics = interface
    function ResolveFont(const Family: string): TSlipFontIdentity;
    function Measure(const Font: TSlipFontIdentity; const Text: string;
      CentiPt: Integer): TSlipTextMeasurement;
  end;

  TSlipPrimitiveKind = (spFill, spText, spLogo);
  TSlipTextAlign = (saLeft, saCenter);

  TSlipPrimitive = record
    Kind: TSlipPrimitiveKind;
    Slot: string;
    Bounds: TSlipRect;
    Text: string;
    FontCentiPt: Integer;
    Align: TSlipTextAlign;
  end;

  TSlipScene = record
    Geometry: TSlipGeometry;
    TemplateVersionID, ProfileID: Int64;
    TemplateVersion, ProfileRevision: Integer;
    TemplateHash, LogoHash: string;
    Font: TSlipFontIdentity;
    Primitives: TArray<TSlipPrimitive>;
  end;

function BuildFixedSlipScene(const Template: TSlipTemplate; const Stock: TSlipStock;
  const Fields: TSlipFields; const Logo: TSlipLogo; const Metrics: ISlipTextMetrics;
  ForIssue: Boolean): TSlipScene;

implementation

uses
  System.SysUtils, System.Math, System.Generics.Collections, RL.PackingPlanner;

type
  TMeasuredLine = record
    Text: string;
    HeightUm: Integer;
  end;

  TSceneBuilder = class
  private
    FTemplate: TSlipTemplate;
    FGeometry: TSlipGeometry;
    FFont: TSlipFontIdentity;
    FMetrics: ISlipTextMetrics;
    FElements: TList<TSlipPrimitive>;
    function Measure(const Slot, Text: string; CentiPt: Integer): TSlipTextMeasurement;
    function FittingPrefix(const Slot, Text: string; CentiPt, WidthUm: Integer): Integer;
    function Wrap(const Slot, Text: string; CentiPt: Integer; const Bounds: TSlipRect;
      out Lines: TArray<TMeasuredLine>; out TotalHeight: Integer): Boolean;
    procedure Add(const Primitive: TSlipPrimitive);
    procedure Text(const Slot, Value: string; const Bounds: TSlipRect; Align: TSlipTextAlign; MaxPercent: Integer);
    procedure Fill(const Slot: string; const Bounds: TSlipRect);
    function Inset(const Bounds: TSlipRect): TSlipRect;
    procedure CaptionAndValue(const Slot, Caption, Value: string; const Row: TSlipRect; CaptionPercent: Integer);
    procedure Horizontal(X1, X2, Y: Integer);
    procedure Vertical(X, Y1, Y2: Integer);
    procedure AddLogo(const Logo: TSlipLogo; const Region: TSlipRect);
  public
    constructor Create(const Template: TSlipTemplate; const Geometry: TSlipGeometry; const Metrics: ISlipTextMetrics);
    destructor Destroy; override;
    function Build(const Fields: TSlipFields; const Logo: TSlipLogo): TSlipScene;
  end;

constructor TSceneBuilder.Create(const Template: TSlipTemplate; const Geometry: TSlipGeometry;
  const Metrics: ISlipTextMetrics);
begin
  inherited Create;
  if Metrics = nil then raise ESlipFontError.Create('Text metrics are required.');
  FTemplate := Template;
  FGeometry := Geometry;
  FMetrics := Metrics;
  FElements := TList<TSlipPrimitive>.Create;
  FFont := Metrics.ResolveFont(Template.FontFamily);
  if not SameText(FFont.Family, Template.FontFamily) or not IsSHA256(FFont.SHA256) then
    raise ESlipFontError.Create('The exact configured font is unavailable.');
end;

destructor TSceneBuilder.Destroy;
begin
  FElements.Free;
  inherited;
end;

function TSceneBuilder.Measure(const Slot, Text: string; CentiPt: Integer): TSlipTextMeasurement;
begin
  Result := FMetrics.Measure(FFont, Text, CentiPt);
  if not Result.HasGlyphs then raise ESlipFontError.Create(Slot + ' has missing glyphs in the configured font.');
  if (Result.WidthUm < 0) or (Result.HeightUm <= 0) then
    raise ESlipFontError.Create(Slot + ' has invalid font measurements.');
end;

function TSceneBuilder.FittingPrefix(const Slot, Text: string; CentiPt, WidthUm: Integer): Integer;
var
  LowIndex, HighIndex, Mid, Prefix, Space: Integer;
begin
  if Measure(Slot, Text, CentiPt).WidthUm <= WidthUm then Exit(Length(Text));
  Result := 0;
  LowIndex := 1;
  HighIndex := Length(Text) - 1;
  while LowIndex <= HighIndex do
  begin
    Mid := LowIndex + (HighIndex - LowIndex) div 2;
    Prefix := Mid;
    // Never divide a UTF-16 surrogate pair across lines.
    if (Prefix > 0) and (Ord(Text[Prefix]) >= $D800) and (Ord(Text[Prefix]) <= $DBFF) then Dec(Prefix);
    if (Prefix = 0) or (Measure(Slot, Copy(Text,1,Prefix), CentiPt).WidthUm <= WidthUm) then
    begin
      Result := Max(Result, Prefix);
      LowIndex := Mid + 1;
    end
    else HighIndex := Mid - 1;
  end;
  for Space := Result downto 1 do
    if Text[Space] = ' ' then Exit(Space);
end;

function TSceneBuilder.Wrap(const Slot, Text: string; CentiPt: Integer; const Bounds: TSlipRect;
  out Lines: TArray<TMeasuredLine>; out TotalHeight: Integer): Boolean;
var
  Paragraphs: TArray<string>;
  Paragraph, Remaining, Normalized: string;
  Prefix: Integer;
  Line: TMeasuredLine;
  Measurement: TSlipTextMeasurement;
  List: TList<TMeasuredLine>;
begin
  Lines := nil;
  TotalHeight := 0;
  Normalized := StringReplace(Text, #13#10, #10, [rfReplaceAll]);
  Normalized := StringReplace(Normalized, #13, #10, [rfReplaceAll]);
  Normalized := StringReplace(Normalized, #9, '    ', [rfReplaceAll]);
  Paragraphs := Normalized.Split([#10], TStringSplitOptions.None);
  if Length(Paragraphs) = 0 then Paragraphs := [''];
  List := TList<TMeasuredLine>.Create;
  try
    for Paragraph in Paragraphs do
    begin
      Remaining := Paragraph;
      repeat
        if Remaining = '' then Prefix := 0
        else
        begin
          Prefix := FittingPrefix(Slot, Remaining, CentiPt, Bounds.Width);
          if Prefix = 0 then Exit(False);
        end;
        Line.Text := Copy(Remaining,1,Prefix);
        Measurement := Measure(Slot, Line.Text, CentiPt);
        if (Measurement.WidthUm > Bounds.Width) or (Measurement.HeightUm > Bounds.Height - TotalHeight) then Exit(False);
        Line.HeightUm := Measurement.HeightUm;
        TotalHeight := TotalHeight + Line.HeightUm;
        List.Add(Line);
        Delete(Remaining,1,Prefix);
      until Remaining = '';
    end;
    Lines := List.ToArray;
    Result := True;
  finally
    List.Free;
  end;
end;

procedure TSceneBuilder.Add(const Primitive: TSlipPrimitive);
begin
  try
    RequireVisibleRect(FGeometry, Primitive.Bounds, Primitive.Kind = spFill);
  except
    on E: EFixedSlipError do raise ESlipFieldOverflow.Create(Primitive.Slot + ': ' + E.Message);
  end;
  FElements.Add(Primitive);
end;

procedure TSceneBuilder.Text(const Slot, Value: string; const Bounds: TSlipRect; Align: TSlipTextAlign;
  MaxPercent: Integer);
var
  Size, TotalHeight, Y: Integer;
  Lines: TArray<TMeasuredLine>;
  Line: TMeasuredLine;
  Primitive: TSlipPrimitive;
  Fits: Boolean;
begin
  if Value = '' then Exit;
  if (Bounds.Width <= 0) or (Bounds.Height <= 0) then raise ESlipFieldOverflow.Create(Slot + ' has no available space.');
  // Derive a starting point size from this physical slot. The approved minimum
  // is always tried exactly, even if it is between the quarter-point steps.
  Size := Min(7200, Max(FTemplate.MinimumFontCentiPt,
    Integer(Int64(Bounds.Height) * 7200 * MaxPercent div 2540000)));
  repeat
    Fits := Wrap(Slot, Value, Size, Bounds, Lines, TotalHeight);
    if Fits or (Size = FTemplate.MinimumFontCentiPt) then Break;
    Size := Max(FTemplate.MinimumFontCentiPt, Size - 25);
  until False;
  if not Fits then raise ESlipFieldOverflow.Create(Slot + ' cannot fit at the approved minimum font size.');
  Y := Bounds.Top + (Bounds.Height - TotalHeight) div 2;
  for Line in Lines do
  begin
    if Line.Text <> '' then
    begin
      Primitive := Default(TSlipPrimitive);
      Primitive.Kind := spText;
      Primitive.Slot := Slot;
      Primitive.Bounds := TSlipRect.Create(Bounds.Left,Y,Bounds.Right,Y+Line.HeightUm);
      Primitive.Text := Line.Text;
      Primitive.FontCentiPt := Size;
      Primitive.Align := Align;
      Add(Primitive);
    end;
    Inc(Y,Line.HeightUm);
  end;
end;

procedure TSceneBuilder.Fill(const Slot: string; const Bounds: TSlipRect);
var
  Primitive: TSlipPrimitive;
begin
  Primitive := Default(TSlipPrimitive);
  Primitive.Kind := spFill;
  Primitive.Slot := Slot;
  Primitive.Bounds := Bounds;
  Add(Primitive);
end;

function TSceneBuilder.Inset(const Bounds: TSlipRect): TSlipRect;
var
  Pad: Integer;
begin
  Pad := Max(400, FTemplate.StrokeUm + 250);
  Result := TSlipRect.Create(Bounds.Left+Pad,Bounds.Top+Pad,Bounds.Right-Pad,Bounds.Bottom-Pad);
end;

procedure TSceneBuilder.CaptionAndValue(const Slot, Caption, Value: string; const Row: TSlipRect; CaptionPercent: Integer);
var
  Divider: Integer;
begin
  Divider := Row.Left + Integer(Int64(Row.Width) * CaptionPercent div 100);
  Text(Slot + '.caption', Caption, Inset(TSlipRect.Create(Row.Left,Row.Top,Divider,Row.Bottom)), saLeft, 55);
  Text(Slot, Value, Inset(TSlipRect.Create(Divider,Row.Top,Row.Right,Row.Bottom)), saLeft, 75);
end;

procedure TSceneBuilder.Horizontal(X1, X2, Y: Integer);
begin
  Fill('border', TSlipRect.Create(X1,Y,X2,Y+FTemplate.StrokeUm));
end;

procedure TSceneBuilder.Vertical(X, Y1, Y2: Integer);
begin
  Fill('border', TSlipRect.Create(X,Y1,X+FTemplate.StrokeUm,Y2));
end;

procedure TSceneBuilder.AddLogo(const Logo: TSlipLogo; const Region: TSlipRect);
var
  Available: TSlipRect;
  W,H,X,Y: Integer;
  Primitive: TSlipPrimitive;
begin
  Available := Inset(Region);
  if (Available.Width <= 0) or (Available.Height <= 0) or (Logo.WidthPx <= 0) or (Logo.HeightPx <= 0) then
    raise ESlipFieldOverflow.Create('company.logo has no usable region.');
  if Int64(Available.Width) * Logo.HeightPx <= Int64(Available.Height) * Logo.WidthPx then
  begin
    W := Available.Width;
    H := Integer(Int64(W) * Logo.HeightPx div Logo.WidthPx);
  end
  else
  begin
    H := Available.Height;
    W := Integer(Int64(H) * Logo.WidthPx div Logo.HeightPx);
  end;
  if (W <= 0) or (H <= 0) then raise ESlipFieldOverflow.Create('company.logo aspect ratio cannot fit.');
  X := Available.Left + (Available.Width-W) div 2;
  Y := Available.Top + (Available.Height-H) div 2;
  Primitive := Default(TSlipPrimitive);
  Primitive.Kind := spLogo;
  Primitive.Slot := 'company.logo';
  Primitive.Bounds := TSlipRect.Create(X,Y,X+W,Y+H);
  Add(Primitive);
end;

function TSceneBuilder.Build(const Fields: TSlipFields; const Logo: TSlipLogo): TSlipScene;
var
  W,H,L,R,T,B, HeaderY, CustomerY, DeliveryY, ProductY, QuantityY, PackingY, DispatchY,
  SplitX, LogoRight, TitleBottom, BoxHeadingBottom: Integer;
  PODateText: string;
begin
  W := FGeometry.WidthUm;
  H := FGeometry.HeightUm;
  L := RelativeEdge(W,310);
  R := RelativeEdge(W,9690);
  T := RelativeEdge(H,510);
  B := RelativeEdge(H,9480);
  HeaderY := RelativeEdge(H,2350);
  CustomerY := RelativeEdge(H,3270);
  DeliveryY := RelativeEdge(H,4870);
  ProductY := RelativeEdge(H,5780);
  QuantityY := RelativeEdge(H,6680);
  PackingY := RelativeEdge(H,7580);
  DispatchY := RelativeEdge(H,8480);
  SplitX := RelativeEdge(W,6260);
  Horizontal(L,R,T);
  Horizontal(L,R,B-FTemplate.StrokeUm);
  Vertical(L,T,B);
  Vertical(R-FTemplate.StrokeUm,T,B);
  Horizontal(L,R,HeaderY);
  Horizontal(L,R,CustomerY);
  Horizontal(L,R,DeliveryY);
  Horizontal(L,R,ProductY);
  Horizontal(L,SplitX,QuantityY);
  Horizontal(L,SplitX,PackingY);
  Horizontal(L,R,DispatchY);
  Vertical(SplitX,ProductY,B);

  LogoRight := L + (R-L) div 5;
  TitleBottom := T + (HeaderY-T)*2 div 3;
  AddLogo(Logo,TSlipRect.Create(L,T,LogoRight,HeaderY));
  Text('company.name',Fields.CompanyName,Inset(TSlipRect.Create(LogoRight,T,R,TitleBottom)),saCenter,85);
  Text('company.location',Fields.Location,Inset(TSlipRect.Create(LogoRight,TitleBottom,R,HeaderY)),saCenter,80);
  CaptionAndValue('dispatch.customer_name','Customer',Fields.CustomerName,TSlipRect.Create(L,HeaderY,R,CustomerY),20);
  CaptionAndValue('dispatch.delivery_address','Delivery',Fields.DeliveryAddress,TSlipRect.Create(L,CustomerY,R,DeliveryY),20);
  CaptionAndValue('item.label_name','Label',Fields.LabelName,TSlipRect.Create(L,DeliveryY,R,ProductY),20);
  CaptionAndValue('box.quantity','Quantity',IntToStr(Fields.Quantity),TSlipRect.Create(L,ProductY,SplitX,QuantityY),32);
  CaptionAndValue('box.packing_text','Packing',Fields.PackingText,TSlipRect.Create(L,QuantityY,SplitX,PackingY),32);
  CaptionAndValue('dispatch.dispatch_date','Dispatch Date',FormatSlipDate(Fields.DispatchDate),TSlipRect.Create(L,PackingY,SplitX,DispatchY),32);
  BoxHeadingBottom := ProductY + (DispatchY-ProductY) div 4;
  Text('box.caption','BOX #',Inset(TSlipRect.Create(SplitX,ProductY,R,BoxHeadingBottom)),saCenter,75);
  Text('box.number_total',FormatBoxNumber(Fields.BoxNumber) + ' / ' + FormatBoxNumber(Fields.BoxTotal),
    Inset(TSlipRect.Create(SplitX,BoxHeadingBottom,R,DispatchY)),saCenter,90);
  CaptionAndValue('dispatch.po_number','PO No.',Fields.PONumber,TSlipRect.Create(L,DispatchY,SplitX,B),27);
  PODateText := '';
  if Fields.HasPODate then PODateText := FormatSlipDate(Fields.PODate);
  CaptionAndValue('dispatch.po_date','PO Date',PODateText,TSlipRect.Create(SplitX,DispatchY,R,B),40);

  Result.Geometry := FGeometry;
  Result.TemplateVersionID := Fields.TemplateVersionID;
  Result.TemplateVersion := FTemplate.Version;
  Result.TemplateHash := Fields.TemplateHash;
  Result.LogoHash := Logo.SHA256;
  Result.Font := FFont;
  Result.Primitives := FElements.ToArray;
end;

function BuildFixedSlipScene(const Template: TSlipTemplate; const Stock: TSlipStock;
  const Fields: TSlipFields; const Logo: TSlipLogo; const Metrics: ISlipTextMetrics;
  ForIssue: Boolean): TSlipScene;
var
  Builder: TSceneBuilder;
begin
  ValidateSlipFields(Fields, ForIssue);
  if (Fields.CompanyName <> Template.CompanyName) or (Fields.Location <> Template.Location) then
    raise EFixedSlipError.Create('Resolved company fields do not match the template version.');
  if (Logo.SHA256 <> Template.LogoSHA256) or (Logo.WidthPx <= 0) or (Logo.HeightPx <= 0) then
    raise EFixedSlipError.Create('Logo does not match the fixed template.');
  if ForIssue and not Stock.Qualified then raise EFixedSlipError.Create('Issue requires qualified stock.');
  Builder := TSceneBuilder.Create(Template,MakeSlipGeometry(Template,Stock),Metrics);
  try
    Result := Builder.Build(Fields,Logo);
    Result.ProfileID := Stock.ProfileID;
    Result.ProfileRevision := Stock.Revision;
  finally
    Builder.Free;
  end;
end;

end.

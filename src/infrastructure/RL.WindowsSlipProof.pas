unit RL.WindowsSlipProof;

interface

uses
  RL.SlipRender;

function CreateWindowsSlipProofFactory: ISlipProofDeviceFactory;

implementation

uses
  System.SysUtils, System.Classes, System.Math, System.Types, System.Generics.Collections,
  Winapi.Windows, Vcl.Graphics, Vcl.Imaging.pngimage,
  RL.FixedSlipModel, RL.SlipGeometry, RL.FixedSlipLayout, RL.SlipBitmap;

const
  MaxFontDataBytes = 32 * 1024 * 1024;

type
  TWindowsSlipProofDevice = class(TInterfacedObject, ISlipProofDevice)
  private
    FGeometry: TSlipGeometry;
    FDC: HDC;
    FBitmap: HBITMAP;
    FPreviousBitmap: HGDIOBJ;
    FPixels: Pointer;
    FByteCount: NativeInt;
    FFonts: TDictionary<Integer,HFONT>;
    FIdentity: TSlipFontIdentity;
    FFontSize: DWORD;
    FFontHead: TBytes;
    FFamily: string;
    function FontForSize(CentiPt: Integer): HFONT;
    function CreateExactFont(CentiPt: Integer): HFONT;
    function InspectSelectedFont: TSlipFontIdentity;
    function ReadFontHead: TBytes;
    function SelectFont(Font: HFONT): HGDIOBJ;
    function MeasurePixels(const Text: string; out Width, Height: Integer): Boolean;
    procedure DrawTextRun(const Primitive: TSlipPrimitive; const Font: TSlipFontIdentity; const Rect: TRect);
    procedure DrawLogo(const Logo: TSlipLogo; const Rect: TRect);
  public
    constructor Create(const Geometry: TSlipGeometry);
    destructor Destroy; override;
    function ResolveFont(const Family: string): TSlipFontIdentity;
    function Measure(const Font: TSlipFontIdentity; const Text: string; CentiPt: Integer): TSlipTextMeasurement;
    function Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
  end;

  TWindowsSlipProofFactory = class(TInterfacedObject, ISlipProofDeviceFactory)
  public
    function OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
  end;

procedure RequireGDI(Condition: Boolean; const MessageText: string);
begin
  if not Condition then raise EFixedSlipError.Create(MessageText);
end;

function CreateWindowsSlipProofFactory: ISlipProofDeviceFactory;
begin
  Result := TWindowsSlipProofFactory.Create;
end;

function TWindowsSlipProofFactory.OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
begin
  Result := TWindowsSlipProofDevice.Create(Geometry);
end;

constructor TWindowsSlipProofDevice.Create(const Geometry: TSlipGeometry);
var
  Info: TBitmapInfo;
begin
  inherited Create;
  MonochromeProofByteCount(Geometry);
  if (Geometry.LogicalWidthDots <= 0) or (Geometry.LogicalHeightDots <= 0) or
     (Int64(Geometry.LogicalWidthDots)*Geometry.LogicalHeightDots > MaxSlipPixels) then
    raise EFixedSlipError.Create('The logical proof surface exceeds supported bounds.');
  FGeometry := Geometry;
  FByteCount := NativeInt(Int64(Geometry.LogicalWidthDots)*Geometry.LogicalHeightDots*4);
  FFonts := TDictionary<Integer,HFONT>.Create;
  FDC := CreateCompatibleDC(0);
  RequireGDI(FDC <> 0,'Could not create the offscreen proof device.');
  Info := Default(TBitmapInfo);
  Info.bmiHeader.biSize := SizeOf(TBitmapInfoHeader);
  Info.bmiHeader.biWidth := Geometry.LogicalWidthDots;
  Info.bmiHeader.biHeight := -Geometry.LogicalHeightDots;
  Info.bmiHeader.biPlanes := 1;
  Info.bmiHeader.biBitCount := 32;
  Info.bmiHeader.biCompression := BI_RGB;
  FBitmap := CreateDIBSection(FDC,Info,DIB_RGB_COLORS,FPixels,0,0);
  RequireGDI((FBitmap <> 0) and (FPixels <> nil),'Could not allocate the offscreen proof surface.');
  FPreviousBitmap := SelectObject(FDC,FBitmap);
  RequireGDI((FPreviousBitmap <> 0) and (FPreviousBitmap <> HGDI_ERROR),'Could not select the proof surface.');
end;

destructor TWindowsSlipProofDevice.Destroy;
var
  Font: HFONT;
begin
  if (FDC <> 0) and (FPreviousBitmap <> 0) and (FPreviousBitmap <> HGDI_ERROR) then
    SelectObject(FDC,FPreviousBitmap);
  if FDC <> 0 then DeleteDC(FDC);
  if FBitmap <> 0 then DeleteObject(FBitmap);
  if FFonts <> nil then
  begin
    for Font in FFonts.Values do DeleteObject(Font);
    FFonts.Free;
  end;
  inherited;
end;

function TWindowsSlipProofDevice.SelectFont(Font: HFONT): HGDIOBJ;
begin
  Result := SelectObject(FDC,Font);
  if (Result = 0) or (Result = HGDI_ERROR) then raise ESlipFontError.Create('Could not select the exact proof font.');
end;

function TWindowsSlipProofDevice.CreateExactFont(CentiPt: Integer): HFONT;
var
  LogFont: TLogFontW;
  HeightPx, WidthPx: Double;
  TM: TTextMetricW;
  Previous: HGDIOBJ;
  Normal: HFONT;
begin
  if (Length(FFamily) = 0) or (Length(FFamily) >= LF_FACESIZE) then
    raise ESlipFontError.Create('The configured font family cannot be represented exactly by GDI.');
  if (CentiPt <= 0) or (CentiPt > 7200) then raise ESlipFontError.Create('Unsupported proof font size.');
  HeightPx := CentiPt*25400.0/7200.0*FGeometry.LogicalDotsPerMmY/1000.0;
  if HeightPx > MaxSlipAxisDots then raise ESlipFontError.Create('Proof font height exceeds supported bounds.');
  LogFont := Default(TLogFontW);
  LogFont.lfHeight := -Max(1,Integer(Trunc(HeightPx+0.5)));
  LogFont.lfWeight := FW_NORMAL;
  LogFont.lfCharSet := DEFAULT_CHARSET;
  LogFont.lfOutPrecision := OUT_TT_ONLY_PRECIS;
  LogFont.lfQuality := NONANTIALIASED_QUALITY;
  StrPLCopy(PChar(@LogFont.lfFaceName[0]),FFamily,LF_FACESIZE-1);
  Normal := CreateFontIndirectW(LogFont);
  if Normal = 0 then raise ESlipFontError.Create('Could not create the configured proof font.');
  try
    if FGeometry.LogicalDotsPerMmX <> FGeometry.LogicalDotsPerMmY then
    begin
      Previous := SelectFont(Normal);
      try
        if not GetTextMetricsW(FDC,TM) then raise ESlipFontError.Create('Could not measure the font for unequal dot densities.');
        WidthPx := TM.tmAveCharWidth*FGeometry.LogicalDotsPerMmX/FGeometry.LogicalDotsPerMmY;
        if WidthPx > MaxSlipAxisDots then raise ESlipFontError.Create('Proof font width exceeds supported bounds.');
        LogFont.lfWidth := Max(1,Integer(Trunc(WidthPx+0.5)));
      finally
        SelectObject(FDC,Previous);
      end;
      Result := CreateFontIndirectW(LogFont);
      if Result = 0 then raise ESlipFontError.Create('Could not create the density-adjusted proof font.');
    end
    else
    begin
      Result := Normal;
      Normal := 0;
    end;
  finally
    if Normal <> 0 then DeleteObject(Normal);
  end;
end;

// The 'head' table holds the checksum of the whole font file.
function TWindowsSlipProofDevice.ReadFontHead: TBytes;
const
  HeadTable = $64616568;
  HeadBytes = 54;
begin
  SetLength(Result,HeadBytes);
  if GetFontData(FDC,HeadTable,0,@Result[0],HeadBytes) <> HeadBytes then
    raise ESlipFontError.Create('Could not read the font header.');
end;

function TWindowsSlipProofDevice.InspectSelectedFont: TSlipFontIdentity;
var
  Face: array[0..LF_FACESIZE-1] of WideChar;
  Size: DWORD;
  Bytes, Head: TBytes;
begin
  FillChar(Face,SizeOf(Face),0);
  if GetTextFaceW(FDC,Length(Face),@Face[0]) = 0 then raise ESlipFontError.Create('Could not identify the selected font.');
  Result.Family := string(PWideChar(@Face[0]));
  if not SameText(Result.Family,FFamily) then raise ESlipFontError.Create('Configured font is missing or GDI substituted another face.');
  Size := GetFontData(FDC,0,0,nil,0);
  if (Size = GDI_ERROR) or (Size = 0) or (Size > MaxFontDataBytes) then
    raise ESlipFontError.Create('The selected font cannot be fingerprinted within the supported bounds.');
  Head := ReadFontHead;
  if FIdentity.SHA256 <> '' then
  begin
    // Hashing the whole font for every size tried made one label take seconds.
    if (Size <> FFontSize) or not CompareMem(@Head[0],@FFontHead[0],Length(Head)) then
      raise ESlipFontError.Create('Font fingerprint changed across layout sizes.');
    Exit(FIdentity);
  end;
  SetLength(Bytes,Integer(Size));
  if GetFontData(FDC,0,0,@Bytes[0],Size) <> Size then raise ESlipFontError.Create('Could not read the exact font fingerprint.');
  Result.SHA256 := SHA256Bytes(Bytes);
  FFontSize := Size;
  FFontHead := Head;
end;

function TWindowsSlipProofDevice.FontForSize(CentiPt: Integer): HFONT;
var
  Previous: HGDIOBJ;
  Identity: TSlipFontIdentity;
begin
  if FFonts.TryGetValue(CentiPt,Result) then Exit;
  Result := CreateExactFont(CentiPt);
  try
    Previous := SelectFont(Result);
    try
      Identity := InspectSelectedFont;
      FIdentity := Identity;
    finally
      SelectObject(FDC,Previous);
    end;
    FFonts.Add(CentiPt,Result);
  except
    DeleteObject(Result);
    raise;
  end;
end;

function TWindowsSlipProofDevice.ResolveFont(const Family: string): TSlipFontIdentity;
begin
  if FFamily = '' then
  begin
    FFamily := Family;
    FontForSize(1000);
  end
  else if not SameText(FFamily,Family) then raise ESlipFontError.Create('A proof device is bound to one exact font family.');
  Result := FIdentity;
end;

function TWindowsSlipProofDevice.MeasurePixels(const Text: string; out Width, Height: Integer): Boolean;
var
  Glyphs: TArray<Word>;
  Glyph: Word;
  TM: TTextMetricW;
  Extent: TSize;
  Rect: TRect;
begin
  Width := 0;
  if not GetTextMetricsW(FDC,TM) then raise ESlipFontError.Create('Could not read proof text metrics.');
  Height := TM.tmHeight;
  if Text = '' then Exit(True);
  SetLength(Glyphs,Length(Text));
  if GetGlyphIndicesW(FDC,PWideChar(Text),Length(Text),@Glyphs[0],GGI_MARK_NONEXISTING_GLYPHS) <> DWORD(Length(Text)) then
    raise ESlipFontError.Create('Could not check the configured font glyphs.');
  for Glyph in Glyphs do if Glyph = $FFFF then Exit(False);
  if not GetTextExtentPoint32W(FDC,PWideChar(Text),Length(Text),Extent) then
    raise ESlipFontError.Create('Could not measure proof text.');
  Rect := System.Types.Rect(0,0,0,0);
  if DrawTextW(FDC,PWideChar(Text),Length(Text),Rect,DT_CALCRECT or DT_SINGLELINE or DT_NOPREFIX) = 0 then
    raise ESlipFontError.Create('Could not calculate the text run bounds.');
  Width := Max(Extent.cx,Rect.Right-Rect.Left) + Max(0,TM.tmOverhang);
  Height := Max(Height,Rect.Bottom-Rect.Top);
  Result := True;
end;

function PixelsToUm(Pixels: Integer; DotsPerMm: Double): Integer;
var
  Scaled: Double;
begin
  if Pixels = 0 then Exit(0);
  // Reserve one target dot for absolute-edge rounding at the final placement.
  Scaled := (Pixels+1)*1000.0/DotsPerMm;
  if IsNan(Scaled) or IsInfinite(Scaled) or (Scaled > High(Integer)) then
    raise ESlipFontError.Create('Measured font dimensions exceed supported bounds.');
  Result := Integer(Ceil(Scaled));
end;

function TWindowsSlipProofDevice.Measure(const Font: TSlipFontIdentity; const Text: string;
  CentiPt: Integer): TSlipTextMeasurement;
var
  Previous: HGDIOBJ;
  Width,Height: Integer;
begin
  if not SameText(Font.Family,FFamily) or (Font.SHA256 <> FIdentity.SHA256) or (Font.SHA256 = '') then
    raise ESlipFontError.Create('Proof metrics font identity does not match.');
  Previous := SelectFont(FontForSize(CentiPt));
  try
    Result.HasGlyphs := MeasurePixels(Text,Width,Height);
    Result.WidthUm := PixelsToUm(Width,FGeometry.LogicalDotsPerMmX);
    Result.HeightUm := PixelsToUm(Height,FGeometry.LogicalDotsPerMmY);
  finally
    SelectObject(FDC,Previous);
  end;
end;

procedure TWindowsSlipProofDevice.DrawTextRun(const Primitive: TSlipPrimitive; const Font: TSlipFontIdentity; const Rect: TRect);
var
  Previous: HGDIOBJ;
  Width,Height: Integer;
  Target: TRect;
  Flags: UINT;
begin
  if not SameText(Font.Family,FFamily) or (Font.SHA256 <> FIdentity.SHA256) then
    raise ESlipFontError.Create('Scene font fingerprint does not match the proof font.');
  Previous := SelectFont(FontForSize(Primitive.FontCentiPt));
  try
    if not MeasurePixels(Primitive.Text,Width,Height) then raise ESlipFontError.Create(Primitive.Slot + ' has missing glyphs.');
    if (Width > Rect.Width) or (Height > Rect.Height) then
      raise ESlipFieldOverflow.Create(Primitive.Slot + ' would clip on the target dot grid.');
    Target := Rect;
    Flags := DT_SINGLELINE or DT_NOPREFIX or DT_TOP;
    if Primitive.Align = saCenter then Flags := Flags or DT_CENTER else Flags := Flags or DT_LEFT;
    if SetBkMode(FDC,TRANSPARENT) = 0 then raise EFixedSlipError.Create('Could not configure transparent text rendering.');
    if SetTextColor(FDC,RGB(0,0,0)) = CLR_INVALID then raise EFixedSlipError.Create('Could not configure proof text color.');
    if DrawTextW(FDC,PWideChar(Primitive.Text),Length(Primitive.Text),Target,Flags) = 0 then
      raise EFixedSlipError.Create(Primitive.Slot + ' could not be rendered.');
  finally
    SelectObject(FDC,Previous);
  end;
end;

procedure TWindowsSlipProofDevice.DrawLogo(const Logo: TSlipLogo; const Rect: TRect);
var
  PNG: TPngImage;
  Stream: TBytesStream;
  Canvas: TCanvas;
  Checked: TSlipLogo;
  X,Y: Integer;
  Pixel: PByte;
  HasInk: Boolean;
begin
  Checked := ReadSlipLogo(Logo.Bytes,Logo.SHA256);
  if (Checked.WidthPx <> Logo.WidthPx) or (Checked.HeightPx <> Logo.HeightPx) then
    raise EFixedSlipError.Create('Embedded logo dimensions changed.');
  PNG := nil;
  Stream := nil;
  Canvas := nil;
  try
    Stream := TBytesStream.Create(Checked.Bytes);
    PNG := TPngImage.Create;
    try
      PNG.LoadFromStream(Stream);
    except
      raise EFixedSlipError.Create('The embedded logo PNG could not be decoded.');
    end;
    if (PNG.Width <> Checked.WidthPx) or (PNG.Height <> Checked.HeightPx) then
      raise EFixedSlipError.Create('Decoded logo dimensions do not match the checked PNG header.');
    Canvas := TCanvas.Create;
    Canvas.Handle := FDC;
    RequireGDI(SetStretchBltMode(FDC,HALFTONE) <> 0,'Could not set logo resampling mode.');
    RequireGDI(SetBrushOrgEx(FDC,0,0,nil),'Could not set logo resampling origin.');
    Canvas.StretchDraw(Rect,PNG);
    RequireGDI(GdiFlush,'Could not finish drawing the embedded logo.');
    HasInk := False;
    for Y := Rect.Top to Rect.Bottom-1 do
    begin
      Pixel := PByte(NativeUInt(FPixels) + NativeUInt((Int64(Y)*FGeometry.LogicalWidthDots+Rect.Left)*4));
      for X := Rect.Left to Rect.Right-1 do
      begin
        if (114*Pixel^ + 587*PByte(NativeUInt(Pixel)+1)^ + 299*PByte(NativeUInt(Pixel)+2)^) < 128000 then
        begin
          HasInk := True;
          Break;
        end;
        Inc(Pixel,4);
      end;
      if HasInk then Break;
    end;
    if not HasInk then raise EFixedSlipError.Create('company.logo has no visible monochrome proof pixels.');
  finally
    if Canvas <> nil then Canvas.Handle := 0;
    Canvas.Free;
    PNG.Free;
    Stream.Free;
  end;
end;

function TWindowsSlipProofDevice.Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
var
  Primitive: TSlipPrimitive;
  Dots: TSlipRect;
  Rect: TRect;
begin
  if (Scene.Geometry.WidthUm <> FGeometry.WidthUm) or (Scene.Geometry.HeightUm <> FGeometry.HeightUm) or
     (Scene.Geometry.LogicalWidthDots <> FGeometry.LogicalWidthDots) or
     (Scene.Geometry.LogicalHeightDots <> FGeometry.LogicalHeightDots) or
     (Scene.Geometry.PhysicalWidthDots <> FGeometry.PhysicalWidthDots) or
     (Scene.Geometry.PhysicalHeightDots <> FGeometry.PhysicalHeightDots) or
     (Scene.Geometry.Orientation <> FGeometry.Orientation) or
     (Scene.Geometry.OffsetXDots <> FGeometry.OffsetXDots) or (Scene.Geometry.OffsetYDots <> FGeometry.OffsetYDots) or
     (Scene.Geometry.LogicalDotsPerMmX <> FGeometry.LogicalDotsPerMmX) or
     (Scene.Geometry.LogicalDotsPerMmY <> FGeometry.LogicalDotsPerMmY) or (Scene.LogoHash <> Logo.SHA256) then
    raise EFixedSlipError.Create('Scene geometry or logo differs from the proof device binding.');
  RequireGDI(GdiFlush,'Could not finish previous GDI drawing.');
  FillChar(PByte(FPixels)^,FByteCount,$FF);
  for Primitive in Scene.Primitives do
  begin
    RequireVisibleRect(FGeometry,Primitive.Bounds,Primitive.Kind = spFill);
    Dots := LogicalDotRect(FGeometry,Primitive.Bounds,Primitive.Kind = spFill);
    Rect := System.Types.Rect(Dots.Left,Dots.Top,Dots.Right,Dots.Bottom);
    case Primitive.Kind of
      spFill: RequireGDI(FillRect(FDC,Rect,HBRUSH(GetStockObject(BLACK_BRUSH))) <> 0,'Could not render the fixed border.');
      spText: DrawTextRun(Primitive,Scene.Font,Rect);
      spLogo: DrawLogo(Logo,Rect);
    else
      raise EFixedSlipError.Create('Unsupported fixed scene element.');
    end;
  end;
  RequireGDI(GdiFlush,'Could not finish rendering the proof.');
  Result := EncodeMonochromeProof(FGeometry,PByte(FPixels),FByteCount);
end;

end.

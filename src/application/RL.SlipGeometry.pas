unit RL.SlipGeometry;

interface

uses
  RL.FixedSlipModel;

type
  TSlipRect = record
    Left, Top, Right, Bottom: Integer;
    class function Create(ALeft, ATop, ARight, ABottom: Integer): TSlipRect; static;
    function Width: Integer;
    function Height: Integer;
  end;

  TSlipGeometry = record
    WidthUm, HeightUm: Integer;
    LogicalWidthDots, LogicalHeightDots: Integer;
    PhysicalWidthDots, PhysicalHeightDots: Integer;
    LogicalDotsPerMmX, LogicalDotsPerMmY: Double;
    PhysicalDotsPerMmX, PhysicalDotsPerMmY: Double;
    OffsetXDots, OffsetYDots, Orientation: Integer;
  end;

function RoundDots(Um: Integer; DotsPerMm: Double): Integer;
function MakeSlipGeometry(const Template: TSlipTemplate; const Stock: TSlipStock): TSlipGeometry;
// TSlipGeometry.WidthUm/HeightUm describe the slip as it is read. A printer
// profile describes the label stock as it lies in the printer. For a slip
// turned 90 or 270 degrees the two are swapped; compare through this.
procedure StockSizeUm(const Geometry: TSlipGeometry; out WidthUm, HeightUm: Integer);
function RelativeEdge(Extent, BasisPoints: Integer): Integer;
function RelativeRect(WidthUm, HeightUm, L,T,R,B: Integer): TSlipRect;
function LogicalDotRect(const Geometry: TSlipGeometry; const Bounds: TSlipRect; MinimumDot: Boolean = False): TSlipRect;
function PhysicalDotRect(const Geometry: TSlipGeometry; const LogicalDots: TSlipRect): TSlipRect;
procedure RequireVisibleRect(const Geometry: TSlipGeometry; const Bounds: TSlipRect; MinimumDot: Boolean = False);
function MonochromeProofByteCount(const Geometry: TSlipGeometry): Integer;

implementation

uses
  System.SysUtils, System.Math;

class function TSlipRect.Create(ALeft, ATop, ARight, ABottom: Integer): TSlipRect;
begin
  Result.Left := ALeft;
  Result.Top := ATop;
  Result.Right := ARight;
  Result.Bottom := ABottom;
end;

function TSlipRect.Width: Integer;
begin
  Result := Right - Left;
end;

function TSlipRect.Height: Integer;
begin
  Result := Bottom - Top;
end;

function RoundDots(Um: Integer; DotsPerMm: Double): Integer;
var
  Scaled: Double;
begin
  if IsNan(DotsPerMm) or IsInfinite(DotsPerMm) or (DotsPerMm <= 0) then
    raise EFixedSlipError.Create('Invalid dot density.');
  if Um = 0 then Exit(0);
  if DotsPerMm > (High(Integer) - 0.5) * 1000.0 / Abs(Int64(Um)) then
    raise EFixedSlipError.Create('Dot coordinate exceeds the supported range.');
  Scaled := Abs(Int64(Um)) * DotsPerMm / 1000.0;
  Result := Integer(Trunc(Scaled + 0.5));
  if Um < 0 then Result := -Result;
end;

function MakeSlipGeometry(const Template: TSlipTemplate; const Stock: TSlipStock): TSlipGeometry;
var
  Rotated: Boolean;
begin
  ValidateSlipTemplate(Template);
  ValidateSlipStock(Stock);
  Rotated := (Stock.Orientation = 90) or (Stock.Orientation = 270);
  if Rotated then
  begin
    if (Template.WidthUm <> Stock.HeightUm) or (Template.HeightUm <> Stock.WidthUm) then
      raise EFixedSlipError.Create('Rotated template dimensions do not match the stock.');
  end
  else if (Template.WidthUm <> Stock.WidthUm) or (Template.HeightUm <> Stock.HeightUm) then
    raise EFixedSlipError.Create('Template dimensions do not match the stock.');
  Result.WidthUm := Template.WidthUm;
  Result.HeightUm := Template.HeightUm;
  Result.Orientation := Stock.Orientation;
  Result.PhysicalDotsPerMmX := Stock.DotsPerMmX;
  Result.PhysicalDotsPerMmY := Stock.DotsPerMmY;
  RoundDots(1000000, Stock.DotsPerMmX);
  RoundDots(1000000, Stock.DotsPerMmY);
  Result.PhysicalWidthDots := RoundDots(Stock.WidthUm, Stock.DotsPerMmX);
  Result.PhysicalHeightDots := RoundDots(Stock.HeightUm, Stock.DotsPerMmY);
  if (Result.PhysicalWidthDots < 1) or (Result.PhysicalHeightDots < 1) or
     (Result.PhysicalWidthDots > MaxSlipAxisDots) or (Result.PhysicalHeightDots > MaxSlipAxisDots) or
     (Int64(Result.PhysicalWidthDots) * Result.PhysicalHeightDots > MaxSlipPixels) then
    raise EFixedSlipError.Create('Stock proof raster exceeds its supported bounds.');
  if Rotated then
  begin
    Result.LogicalWidthDots := Result.PhysicalHeightDots;
    Result.LogicalHeightDots := Result.PhysicalWidthDots;
    Result.LogicalDotsPerMmX := Stock.DotsPerMmY;
    Result.LogicalDotsPerMmY := Stock.DotsPerMmX;
  end
  else
  begin
    Result.LogicalWidthDots := Result.PhysicalWidthDots;
    Result.LogicalHeightDots := Result.PhysicalHeightDots;
    Result.LogicalDotsPerMmX := Stock.DotsPerMmX;
    Result.LogicalDotsPerMmY := Stock.DotsPerMmY;
  end;
  Result.OffsetXDots := RoundDots(Stock.OffsetXUm, Stock.DotsPerMmX);
  Result.OffsetYDots := RoundDots(Stock.OffsetYUm, Stock.DotsPerMmY);
  if (Abs(Int64(Result.OffsetXDots)) >= Result.PhysicalWidthDots) or
     (Abs(Int64(Result.OffsetYDots)) >= Result.PhysicalHeightDots) then
    raise EFixedSlipError.Create('Calibration offset moves the slip outside the stock.');
end;

procedure StockSizeUm(const Geometry: TSlipGeometry; out WidthUm, HeightUm: Integer);
begin
  if (Geometry.Orientation = 90) or (Geometry.Orientation = 270) then
  begin
    WidthUm := Geometry.HeightUm;
    HeightUm := Geometry.WidthUm;
  end
  else
  begin
    WidthUm := Geometry.WidthUm;
    HeightUm := Geometry.HeightUm;
  end;
end;

function RelativeEdge(Extent, BasisPoints: Integer): Integer;
begin
  if (Extent <= 0) or (BasisPoints < 0) or (BasisPoints > 10000) then
    raise EFixedSlipError.Create('Invalid fixed-slot relative coordinate.');
  Result := Integer((Int64(Extent) * BasisPoints + 5000) div 10000);
end;

function RelativeRect(WidthUm, HeightUm, L,T,R,B: Integer): TSlipRect;
begin
  Result := TSlipRect.Create(RelativeEdge(WidthUm,L), RelativeEdge(HeightUm,T), RelativeEdge(WidthUm,R), RelativeEdge(HeightUm,B));
end;

function LogicalDotRect(const Geometry: TSlipGeometry; const Bounds: TSlipRect; MinimumDot: Boolean): TSlipRect;
begin
  if (Bounds.Left < 0) or (Bounds.Top < 0) or (Bounds.Right > Geometry.WidthUm) or
     (Bounds.Bottom > Geometry.HeightUm) or (Bounds.Width <= 0) or (Bounds.Height <= 0) then
    raise EFixedSlipError.Create('Scene rectangle lies outside the fixed page.');
  Result := TSlipRect.Create(RoundDots(Bounds.Left,Geometry.LogicalDotsPerMmX),
    RoundDots(Bounds.Top,Geometry.LogicalDotsPerMmY), RoundDots(Bounds.Right,Geometry.LogicalDotsPerMmX),
    RoundDots(Bounds.Bottom,Geometry.LogicalDotsPerMmY));
  if MinimumDot then
  begin
    if Result.Right = Result.Left then Inc(Result.Right);
    if Result.Bottom = Result.Top then Inc(Result.Bottom);
  end;
  if (Result.Width <= 0) or (Result.Height <= 0) or (Result.Right > Geometry.LogicalWidthDots) or
     (Result.Bottom > Geometry.LogicalHeightDots) then
    raise EFixedSlipError.Create('Scene rectangle cannot be represented on the selected dot grid.');
end;

function PhysicalDotRect(const Geometry: TSlipGeometry; const LogicalDots: TSlipRect): TSlipRect;
begin
  case Geometry.Orientation of
    0: Result := LogicalDots;
    90: Result := TSlipRect.Create(Geometry.LogicalHeightDots - LogicalDots.Bottom, LogicalDots.Left,
      Geometry.LogicalHeightDots - LogicalDots.Top, LogicalDots.Right);
    180: Result := TSlipRect.Create(Geometry.LogicalWidthDots - LogicalDots.Right, Geometry.LogicalHeightDots - LogicalDots.Bottom,
      Geometry.LogicalWidthDots - LogicalDots.Left, Geometry.LogicalHeightDots - LogicalDots.Top);
    270: Result := TSlipRect.Create(LogicalDots.Top, Geometry.LogicalWidthDots - LogicalDots.Right,
      LogicalDots.Bottom, Geometry.LogicalWidthDots - LogicalDots.Left);
  else
    raise EFixedSlipError.Create('Invalid proof orientation.');
  end;
  Inc(Result.Left, Geometry.OffsetXDots);
  Inc(Result.Right, Geometry.OffsetXDots);
  Inc(Result.Top, Geometry.OffsetYDots);
  Inc(Result.Bottom, Geometry.OffsetYDots);
end;

procedure RequireVisibleRect(const Geometry: TSlipGeometry; const Bounds: TSlipRect; MinimumDot: Boolean);
var
  Dots: TSlipRect;
begin
  Dots := PhysicalDotRect(Geometry, LogicalDotRect(Geometry, Bounds, MinimumDot));
  if (Dots.Left < 0) or (Dots.Top < 0) or (Dots.Right > Geometry.PhysicalWidthDots) or
     (Dots.Bottom > Geometry.PhysicalHeightDots) then
    raise EFixedSlipError.Create('Calibrated scene would clip the selected stock.');
end;

function MonochromeProofByteCount(const Geometry: TSlipGeometry): Integer;
var
  Stride: Int64;
begin
  if (Geometry.PhysicalWidthDots < 1) or (Geometry.PhysicalWidthDots > MaxSlipAxisDots) or
     (Geometry.PhysicalHeightDots < 1) or (Geometry.PhysicalHeightDots > MaxSlipAxisDots) or
     (Int64(Geometry.PhysicalWidthDots) * Geometry.PhysicalHeightDots > MaxSlipPixels) then
    raise EFixedSlipError.Create('Proof dimensions exceed supported bounds.');
  Stride := ((Int64(Geometry.PhysicalWidthDots) + 31) div 32) * 4;
  Result := Integer(62 + Stride * Geometry.PhysicalHeightDots);
end;

end.

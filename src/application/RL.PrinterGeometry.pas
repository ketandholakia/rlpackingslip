unit RL.PrinterGeometry;

interface

uses
  System.SysUtils,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrinterProfile,
  RL.PrinterPlatform;

type
  TPrinterInkBounds = record
    HasInk: Boolean;
    Left, Top, Right, Bottom: Integer;
  end;

  TPrinterGeometryPlan = record
    Valid: Boolean;
    ReasonCode, Detail: string;
    ProofOriginX, ProofOriginY: Integer;
    DrawX, DrawY: Integer;
    SourceLeft, SourceTop, SourceWidth, SourceHeight: Integer;
    PrintableLeft, PrintableTop, PrintableRight, PrintableBottom: Integer;
    Ink: TPrinterInkBounds;
  end;

function MeasureProofInk(const Geometry: TSlipGeometry; const ProofBytes: TBytes):
  TPrinterInkBounds;
function GeometryProfileMismatch(const Profile: TPrinterProfile;
  const Geometry: TSlipGeometry): string;
function PlanPhysicalGeometry(const Profile: TPrinterProfile;
  const Geometry: TSlipGeometry; const Caps: TPrinterDeviceCaps;
  const DevMode: TPrinterDevMode; const ProofBytes: TBytes;
  ConnectionType: TPrinterConnectionType = pctUsb): TPrinterGeometryPlan;

implementation

uses
  System.Math,
  RL.SlipBitmap;

function GeometryProfileMismatch(const Profile: TPrinterProfile;
  const Geometry: TSlipGeometry): string;
var
  StockWidthUm, StockHeightUm: Integer;
begin
  Result := '';
  StockSizeUm(Geometry, StockWidthUm, StockHeightUm);
  if (Profile.WidthUm <> StockWidthUm) or
     (Profile.HeightUm <> StockHeightUm) then
    Result := 'STOCK_DIMENSIONS'
  else if (Abs(Profile.DotsPerMmX - Geometry.PhysicalDotsPerMmX) > 0.000001) or
          (Abs(Profile.DotsPerMmY - Geometry.PhysicalDotsPerMmY) > 0.000001) then
    Result := 'RESOLUTION_DENSITY'
  else if Profile.Orientation <> Geometry.Orientation then
    Result := 'ORIENTATION'
  else if (Geometry.PhysicalWidthDots <> RoundDots(Profile.WidthUm, Profile.DotsPerMmX)) or
          (Geometry.PhysicalHeightDots <> RoundDots(Profile.HeightUm, Profile.DotsPerMmY)) then
    Result := 'PHYSICAL_DOT_DIMENSIONS'
  else if (Geometry.OffsetXDots <> RoundDots(Profile.OffsetXUm, Profile.DotsPerMmX)) or
          (Geometry.OffsetYDots <> RoundDots(Profile.OffsetYUm, Profile.DotsPerMmY)) then
    Result := 'CALIBRATION_OFFSET'
  else if (Geometry.Orientation = 90) or (Geometry.Orientation = 270) then
  begin
    if (Geometry.LogicalWidthDots <> Geometry.PhysicalHeightDots) or
       (Geometry.LogicalHeightDots <> Geometry.PhysicalWidthDots) or
       (Abs(Geometry.LogicalDotsPerMmX - Profile.DotsPerMmY) > 0.000001) or
       (Abs(Geometry.LogicalDotsPerMmY - Profile.DotsPerMmX) > 0.000001) then
      Result := 'ROTATED_GEOMETRY_INCONSISTENT';
  end
  else if (Geometry.LogicalWidthDots <> Geometry.PhysicalWidthDots) or
          (Geometry.LogicalHeightDots <> Geometry.PhysicalHeightDots) or
          (Abs(Geometry.LogicalDotsPerMmX - Profile.DotsPerMmX) > 0.000001) or
          (Abs(Geometry.LogicalDotsPerMmY - Profile.DotsPerMmY) > 0.000001) then
    Result := 'GEOMETRY_INCONSISTENT';
end;

function MeasureProofInk(const Geometry: TSlipGeometry;
  const ProofBytes: TBytes): TPrinterInkBounds;
var
  X, Y, Stride, Offset: Integer;
  Mask: Byte;
begin
  ValidateMonochromeProof(Geometry, ProofBytes);
  Result := Default(TPrinterInkBounds);
  Result.Left := Geometry.PhysicalWidthDots;
  Result.Top := Geometry.PhysicalHeightDots;
  Result.Right := 0;
  Result.Bottom := 0;
  Stride := ((Geometry.PhysicalWidthDots + 31) div 32) * 4;
  for Y := 0 to Geometry.PhysicalHeightDots - 1 do
    for X := 0 to Geometry.PhysicalWidthDots - 1 do
    begin
      Offset := 62 + (Geometry.PhysicalHeightDots - 1 - Y) * Stride + X div 8;
      Mask := Byte($80 shr (X mod 8));
      if (ProofBytes[Offset] and Mask) = 0 then
      begin
        Result.HasInk := True;
        if X < Result.Left then Result.Left := X;
        if Y < Result.Top then Result.Top := Y;
        if X + 1 > Result.Right then Result.Right := X + 1;
        if Y + 1 > Result.Bottom then Result.Bottom := Y + 1;
      end;
    end;
  if not Result.HasInk then
  begin
    Result.Left := 0;
    Result.Top := 0;
    Result.Right := 0;
    Result.Bottom := 0;
  end;
end;

function PlanPhysicalGeometry(const Profile: TPrinterProfile;
  const Geometry: TSlipGeometry; const Caps: TPrinterDeviceCaps;
  const DevMode: TPrinterDevMode; const ProofBytes: TBytes;
  ConnectionType: TPrinterConnectionType): TPrinterGeometryPlan;
var
  Reason: string;
  Plan: TPrinterGeometryPlan;
begin
  Result := Default(TPrinterGeometryPlan);
  try
    ValidatePrinterProfile(Profile);
  except
    on E: Exception do
    begin
      Result.ReasonCode := 'INVALID_PROFILE';
      Result.Detail := E.Message;
      Exit;
    end;
  end;

  Reason := GeometryProfileMismatch(Profile, Geometry);
  if Reason <> '' then
  begin
    Result.ReasonCode := Reason;
    Result.Detail := 'Immutable proof geometry does not match the approved printer profile.';
    Exit;
  end;

  try
    ValidateMonochromeProof(Geometry, ProofBytes);
    Plan.Ink := MeasureProofInk(Geometry, ProofBytes);
  except
    on E: Exception do
    begin
      Result.ReasonCode := 'INVALID_PROOF';
      Result.Detail := E.Message;
      Exit;
    end;
  end;

  // The connection rule applied here must match the approved session type:
  // USB sessions keep the USB-only validator, direct-network sessions are
  // checked against the network rules (the live port check itself ran during
  // discovery, immediately before this plan).
  if ConnectionType = pctDirectNetwork then
    Reason := NetworkCapabilitiesMismatchReason(Caps, Profile)
  else
    Reason := CapabilitiesMismatchReason(Caps, Profile);
  if Reason <> '' then
  begin
    Result.ReasonCode := Reason;
    Result.Detail := 'Effective Windows device capabilities do not match the approved profile.';
    Exit;
  end;

  Reason := DevModeMismatchReason(DevMode, Profile, Caps);
  if Reason <> '' then
  begin
    Result.ReasonCode := 'DEVMODE_MISMATCH:' + Reason;
    Result.Detail := 'Per-job DEVMODE validation failed: ' + Reason;
    Exit;
  end;

  // A driver rounds a metric page to whole dots and may report one dot more
  // than the proof. The proof is still drawn one-for-one; a smaller or
  // larger page is refused.
  if (Caps.PhysicalWidthPx < Geometry.PhysicalWidthDots) or
     (Caps.PhysicalWidthPx > Geometry.PhysicalWidthDots + 1) or
     (Caps.PhysicalHeightPx < Geometry.PhysicalHeightDots) or
     (Caps.PhysicalHeightPx > Geometry.PhysicalHeightDots + 1) then
  begin
    Result.ReasonCode := 'PHYSICAL_SIZE_MISMATCH';
    Result.Detail := 'Device physical pixels do not map one-for-one to the immutable proof raster.';
    Exit;
  end;

  Plan.PrintableLeft := Caps.OffsetXPx;
  Plan.PrintableTop := Caps.OffsetYPx;
  // Clip the extra rounding dot so the source never leaves the proof raster.
  Plan.PrintableRight := Min(Caps.OffsetXPx + Caps.PrintableWidthPx,
    Geometry.PhysicalWidthDots);
  Plan.PrintableBottom := Min(Caps.OffsetYPx + Caps.PrintableHeightPx,
    Geometry.PhysicalHeightDots);
  Plan.ProofOriginX := -Caps.OffsetXPx;
  Plan.ProofOriginY := -Caps.OffsetYPx;
  Plan.DrawX := 0;
  Plan.DrawY := 0;
  Plan.SourceLeft := Plan.PrintableLeft;
  Plan.SourceTop := Plan.PrintableTop;
  Plan.SourceWidth := Plan.PrintableRight - Plan.PrintableLeft;
  Plan.SourceHeight := Plan.PrintableBottom - Plan.PrintableTop;

  if (Plan.PrintableLeft < 0) or (Plan.PrintableTop < 0) or
     (Plan.PrintableRight > Geometry.PhysicalWidthDots) or
     (Plan.PrintableBottom > Geometry.PhysicalHeightDots) then
  begin
    Result.ReasonCode := 'PRINTABLE_AREA_INVALID';
    Result.Detail := 'Printable extents lie outside the physical proof raster.';
    Exit;
  end;

  if Plan.Ink.HasInk and
     ((Plan.Ink.Left < Plan.PrintableLeft) or
      (Plan.Ink.Top < Plan.PrintableTop) or
      (Plan.Ink.Right > Plan.PrintableRight) or
      (Plan.Ink.Bottom > Plan.PrintableBottom)) then
  begin
    Result.ReasonCode := 'INK_OUTSIDE_PRINTABLE_AREA';
    Result.Detail := 'Black proof pixels fall outside the proven printable area; clipping is blocked.';
    Exit;
  end;

  Plan.Valid := True;
  Plan.ReasonCode := '';
  Plan.Detail := 'Proof maps one-for-one; only blank margin outside the printable area is clipped.';
  Result := Plan;
end;

end.

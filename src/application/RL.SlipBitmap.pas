unit RL.SlipBitmap;

interface

uses
  System.SysUtils, RL.SlipGeometry;

// Source is a top-down, opaque-white-backed BGRA 32-bit surface at logical dots.
// Output is a bottom-up, one-bit BMP at exact physical stock dots.
function EncodeMonochromeProof(const Geometry: TSlipGeometry; Pixels: PByte; ByteCount: NativeInt): TBytes;
procedure ValidateMonochromeProof(const Geometry: TSlipGeometry; const Bytes: TBytes);

implementation

uses
  RL.FixedSlipModel;

procedure Put16(var Bytes: TBytes; Offset: Integer; Value: Word);
begin
  Bytes[Offset] := Byte(Value and $FF);
  Bytes[Offset+1] := Byte(Value shr 8);
end;

procedure Put32(var Bytes: TBytes; Offset: Integer; Value: Cardinal);
var
  Index: Integer;
begin
  for Index := 0 to 3 do Bytes[Offset+Index] := Byte((Value shr (8*Index)) and $FF);
end;

function Get16(const Bytes: TBytes; Offset: Integer): Word;
begin
  Result := Word(Bytes[Offset]) or (Word(Bytes[Offset+1]) shl 8);
end;

function Get32(const Bytes: TBytes; Offset: Integer): Cardinal;
begin
  Result := Cardinal(Bytes[Offset]) or (Cardinal(Bytes[Offset+1]) shl 8) or
    (Cardinal(Bytes[Offset+2]) shl 16) or (Cardinal(Bytes[Offset+3]) shl 24);
end;

procedure MapPixel(const Geometry: TSlipGeometry; X,Y: Integer; out PX,PY: Integer);
begin
  case Geometry.Orientation of
    0: begin PX := X; PY := Y; end;
    90: begin PX := Geometry.LogicalHeightDots-1-Y; PY := X; end;
    180: begin PX := Geometry.LogicalWidthDots-1-X; PY := Geometry.LogicalHeightDots-1-Y; end;
    270: begin PX := Y; PY := Geometry.LogicalWidthDots-1-X; end;
  else
    raise EFixedSlipError.Create('Invalid bitmap orientation.');
  end;
  Inc(PX,Geometry.OffsetXDots);
  Inc(PY,Geometry.OffsetYDots);
end;

function EncodeMonochromeProof(const Geometry: TSlipGeometry; Pixels: PByte; ByteCount: NativeInt): TBytes;
var
  X,Y,PX,PY,Stride,Offset,Size: Integer;
  B,G,R: Integer;
  Cursor: PByte;
begin
  Size := MonochromeProofByteCount(Geometry);
  if (Geometry.Orientation <> 0) and (Geometry.Orientation <> 90) and
     (Geometry.Orientation <> 180) and (Geometry.Orientation <> 270) then
    raise EFixedSlipError.Create('Invalid proof orientation.');
  if (Pixels = nil) or (Geometry.LogicalWidthDots < 1) or (Geometry.LogicalHeightDots < 1) or
     (Int64(Geometry.LogicalWidthDots)*Geometry.LogicalHeightDots > MaxSlipPixels) or
     (ByteCount <> Int64(Geometry.LogicalWidthDots)*Geometry.LogicalHeightDots*4) then
    raise EFixedSlipError.Create('Invalid logical proof raster buffer.');
  if (Geometry.Orientation = 90) or (Geometry.Orientation = 270) then
  begin
    if (Geometry.LogicalWidthDots <> Geometry.PhysicalHeightDots) or
       (Geometry.LogicalHeightDots <> Geometry.PhysicalWidthDots) then raise EFixedSlipError.Create('Rotated proof geometry is inconsistent.');
  end
  else if (Geometry.LogicalWidthDots <> Geometry.PhysicalWidthDots) or
          (Geometry.LogicalHeightDots <> Geometry.PhysicalHeightDots) then raise EFixedSlipError.Create('Proof geometry is inconsistent.');
  Stride := ((Geometry.PhysicalWidthDots+31) div 32)*4;
  SetLength(Result,Size);
  Put16(Result,0,$4D42);
  Put32(Result,2,Size);
  Put32(Result,10,62);
  Put32(Result,14,40);
  Put32(Result,18,Geometry.PhysicalWidthDots);
  Put32(Result,22,Geometry.PhysicalHeightDots);
  Put16(Result,26,1);
  Put16(Result,28,1);
  Put32(Result,34,Stride*Geometry.PhysicalHeightDots);
  Put32(Result,38,RoundDots(1000000,Geometry.PhysicalDotsPerMmX));
  Put32(Result,42,RoundDots(1000000,Geometry.PhysicalDotsPerMmY));
  Put32(Result,46,2);
  Put32(Result,50,2);
  // Palette entry zero is black, entry one is white (including unused row bits).
  Result[58] := $FF;
  Result[59] := $FF;
  Result[60] := $FF;
  FillChar(Result[62],Size-62,$FF);
  Cursor := Pixels;
  for Y := 0 to Geometry.LogicalHeightDots-1 do
    for X := 0 to Geometry.LogicalWidthDots-1 do
    begin
      B := Cursor^; Inc(Cursor);
      G := Cursor^; Inc(Cursor);
      R := Cursor^; Inc(Cursor,2);
      if (299*R + 587*G + 114*B) < 128000 then
      begin
        MapPixel(Geometry,X,Y,PX,PY);
        if (PX < 0) or (PX >= Geometry.PhysicalWidthDots) or (PY < 0) or (PY >= Geometry.PhysicalHeightDots) then
          raise EFixedSlipError.Create('Calibration would clip black proof pixels.');
        Offset := 62 + (Geometry.PhysicalHeightDots-1-PY)*Stride + PX div 8;
        Result[Offset] := Result[Offset] and Byte($FF xor ($80 shr (PX mod 8)));
      end;
    end;
  ValidateMonochromeProof(Geometry,Result);
end;

procedure ValidateMonochromeProof(const Geometry: TSlipGeometry; const Bytes: TBytes);
var
  Expected: Integer;
begin
  Expected := MonochromeProofByteCount(Geometry);
  if Length(Bytes) <> Expected then raise EFixedSlipError.Create('Proof byte count does not match the stock raster.');
  if (Get16(Bytes,0) <> $4D42) or (Get32(Bytes,2) <> Cardinal(Expected)) or (Get32(Bytes,10) <> 62) or
     (Get32(Bytes,14) <> 40) or (Get32(Bytes,18) <> Cardinal(Geometry.PhysicalWidthDots)) or
     (Get32(Bytes,22) <> Cardinal(Geometry.PhysicalHeightDots)) or (Get16(Bytes,26) <> 1) or
     (Get16(Bytes,28) <> 1) or (Get32(Bytes,30) <> 0) or (Get32(Bytes,34) <> Cardinal(Expected-62)) or
     (Get32(Bytes,38) <> Cardinal(RoundDots(1000000,Geometry.PhysicalDotsPerMmX))) or
     (Get32(Bytes,42) <> Cardinal(RoundDots(1000000,Geometry.PhysicalDotsPerMmY))) or
     (Get32(Bytes,46) <> 2) or (Get32(Bytes,54) <> 0) or (Get32(Bytes,58) <> $00FFFFFF) then
    raise EFixedSlipError.Create('Proof format, dimensions, density or palette do not match the canonical bitmap.');
end;

end.

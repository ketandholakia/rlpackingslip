unit RL.PrinterGeometryTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.SlipGeometry,
  RL.PrinterProfile,
  RL.PrinterPlatform,
  RL.PrinterGeometry,
  RL.WindowsPrinterTestFixtures;

type
  [TestFixture]
  TPrinterGeometryTests = class
  public
    [Test] procedure GeometryMatchesNominalProfile;
    [Test] procedure GeometryRejectsProfileDimensionMismatch;
    [Test] procedure GeometryRejectsResolutionMismatch;
    [Test] procedure GeometryRejectsOrientationMismatch;
    [Test] procedure GeometryRejectsOffsetMismatch;
    [Test] procedure GeometryRejectsInvalidProof;
    [Test] procedure BlankProofFullAreaAccepted;
    [Test] procedure BlankProofWithMarginsClipsOnlyBlankMargin;
    [Test] procedure InkInsidePrintableAreaAccepted;
    [Test] procedure InkOutsideLeftMarginRejected;
    [Test] procedure InkOutsideBottomMarginRejected;
    [Test] procedure PhysicalSizeMismatchRejected;
    [Test] procedure DevModeScalingRejected;
    [Test] procedure CapabilityPrintableAreaInvalidRejected;
    [Test] procedure ProofOriginAnchoredUsingOffsetsOnce;
    [Test] procedure MeasureProofInkReturnsExactBounds;
    [Test] procedure MeasureBlankProofHasNoInk;
    [Test] procedure InvalidProfileRejected;
  end;

implementation

function CapsFor(const Profile: TPrinterProfile; OffsetX, OffsetY,
  PrintableWidth, PrintableHeight: Integer): TPrinterDeviceCaps;
begin
  Result := Default(TPrinterDeviceCaps);
  Result.QueueName := Profile.QueueName;
  Result.HostName := Profile.Host;
  Result.DriverName := 'TSC TTP-384MT Windows Driver';
  Result.PortName := 'USB001';
  Result.Provider := 'WIN32_SPOOLER';
  Result.DriverVersion := '1';
  Result.IsLocalUsb := True;
  Result.DpiX := 300;
  Result.DpiY := 300;
  Result.PhysicalWidthPx := RoundDots(Profile.WidthUm, Profile.DotsPerMmX);
  Result.PhysicalHeightPx := RoundDots(Profile.HeightUm, Profile.DotsPerMmY);
  if PrintableWidth = 0 then PrintableWidth := Result.PhysicalWidthPx - OffsetX;
  if PrintableHeight = 0 then PrintableHeight := Result.PhysicalHeightPx - OffsetY;
  Result.PrintableWidthPx := PrintableWidth;
  Result.PrintableHeightPx := PrintableHeight;
  Result.OffsetXPx := OffsetX;
  Result.OffsetYPx := OffsetY;
  Result.BitsPerPixel := 1;
  Result.ColorCount := 2;
  Result.MaxCopies := 1;
  Result.Monochrome := True;
  Result.SupportsScaling := True;
  Result.HasStretchDib := True;
end;

function DevModeFor(const Profile: TPrinterProfile;
  const Caps: TPrinterDeviceCaps): TPrinterDevMode;
begin
  Result := Default(TPrinterDevMode);
  Result.Built := True;
  Result.DriverValidated := True;
  SetLength(Result.Data, 220);
  Result.EffectiveWidthUm := Profile.WidthUm;
  Result.EffectiveHeightUm := Profile.HeightUm;
  Result.Orientation := Profile.Orientation;
  Result.Copies := 1;
  Result.Scale := 100;
  Result.DpiX := Caps.DpiX;
  Result.DpiY := Caps.DpiY;
  Result.Color := 1;
  Result.Detail := 'Synthetic driver-validated private DEVMODE.';
end;

procedure TPrinterGeometryTests.GeometryMatchesNominalProfile;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Assert.AreEqual('', GeometryProfileMismatch(P, G));
  Assert.AreEqual(1772, G.PhysicalWidthDots);
  Assert.AreEqual(1181, G.PhysicalHeightDots);
  Assert.AreEqual(0, G.Orientation);
end;

procedure TPrinterGeometryTests.GeometryRejectsProfileDimensionMismatch;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  G.WidthUm := 149000;
  Assert.AreEqual('STOCK_DIMENSIONS', GeometryProfileMismatch(P, G));
end;

procedure TPrinterGeometryTests.GeometryRejectsResolutionMismatch;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  G.PhysicalDotsPerMmX := 12.0;
  Assert.AreEqual('RESOLUTION_DENSITY', GeometryProfileMismatch(P, G));
end;

procedure TPrinterGeometryTests.GeometryRejectsOrientationMismatch;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  G.Orientation := 180;
  Assert.AreEqual('ORIENTATION', GeometryProfileMismatch(P, G));
end;

procedure TPrinterGeometryTests.GeometryRejectsOffsetMismatch;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  G.OffsetXDots := 5;
  Assert.AreEqual('CALIBRATION_OFFSET', GeometryProfileMismatch(P, G));
end;

procedure TPrinterGeometryTests.GeometryRejectsInvalidProof;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Proof := MakeBlankProof(G);
  Proof[0] := $00;
  Caps := CapsFor(P, 0, 0, 0, 0);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsFalse(Plan.Valid);
  Assert.AreEqual('INVALID_PROOF', Plan.ReasonCode);
end;

procedure TPrinterGeometryTests.BlankProofFullAreaAccepted;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 0, 0, 0, 0);
  Proof := MakeBlankProof(G);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsTrue(Plan.Valid);
  Assert.IsFalse(Plan.Ink.HasInk);
  Assert.AreEqual(0, Plan.ProofOriginX);
  Assert.AreEqual(0, Plan.ProofOriginY);
  Assert.AreEqual(0, Plan.DrawX);
  Assert.AreEqual(0, Plan.DrawY);
  Assert.AreEqual(0, Plan.SourceLeft);
  Assert.AreEqual(0, Plan.SourceTop);
  Assert.AreEqual(G.PhysicalWidthDots, Plan.SourceWidth);
  Assert.AreEqual(G.PhysicalHeightDots, Plan.SourceHeight);
end;

procedure TPrinterGeometryTests.BlankProofWithMarginsClipsOnlyBlankMargin;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 20, 10, G.PhysicalWidthDots - 50,
    G.PhysicalHeightDots - 40);
  Proof := MakeBlankProof(G);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsTrue(Plan.Valid);
  Assert.IsFalse(Plan.Ink.HasInk);
  Assert.AreEqual(-20, Plan.ProofOriginX);
  Assert.AreEqual(-10, Plan.ProofOriginY);
  Assert.AreEqual(0, Plan.DrawX);
  Assert.AreEqual(0, Plan.DrawY);
  Assert.AreEqual(20, Plan.SourceLeft);
  Assert.AreEqual(10, Plan.SourceTop);
  Assert.AreEqual(G.PhysicalWidthDots - 50, Plan.SourceWidth);
  Assert.AreEqual(G.PhysicalHeightDots - 40, Plan.SourceHeight);
end;

procedure TPrinterGeometryTests.InkInsidePrintableAreaAccepted;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 20, 10, G.PhysicalWidthDots - 50,
    G.PhysicalHeightDots - 40);
  Proof := MakeProofWithInk(G, 40, 40, 100, 100);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsTrue(Plan.Valid);
  Assert.IsTrue(Plan.Ink.HasInk);
  Assert.AreEqual(40, Plan.Ink.Left);
  Assert.AreEqual(40, Plan.Ink.Top);
  Assert.AreEqual(100, Plan.Ink.Right);
  Assert.AreEqual(100, Plan.Ink.Bottom);
end;

procedure TPrinterGeometryTests.InkOutsideLeftMarginRejected;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 20, 10, G.PhysicalWidthDots - 50,
    G.PhysicalHeightDots - 40);
  Proof := MakeProofWithInk(G, 5, 40, 15, 50);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsFalse(Plan.Valid);
  Assert.AreEqual('INK_OUTSIDE_PRINTABLE_AREA', Plan.ReasonCode);
end;

procedure TPrinterGeometryTests.InkOutsideBottomMarginRejected;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 20, 10, G.PhysicalWidthDots - 50,
    G.PhysicalHeightDots - 40);
  Proof := MakeProofWithInk(G, 40, G.PhysicalHeightDots - 20, 50,
    G.PhysicalHeightDots - 10);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsFalse(Plan.Valid);
  Assert.AreEqual('INK_OUTSIDE_PRINTABLE_AREA', Plan.ReasonCode);
end;

procedure TPrinterGeometryTests.PhysicalSizeMismatchRejected;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 0, 0, 0, 0);
  Caps.PhysicalWidthPx := Caps.PhysicalWidthPx + 1;
  Proof := MakeBlankProof(G);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsFalse(Plan.Valid);
  Assert.AreEqual('PHYSICAL_SIZE_MISMATCH', Plan.ReasonCode);
end;

procedure TPrinterGeometryTests.DevModeScalingRejected;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 0, 0, 0, 0);
  DevMode := DevModeFor(P, Caps);
  DevMode.Scale := 95;
  Proof := MakeBlankProof(G);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevMode, Proof);
  Assert.IsFalse(Plan.Valid);
  Assert.AreEqual('DEVMODE_MISMATCH:DRIVER_SCALING_ACTIVE', Plan.ReasonCode);
end;

procedure TPrinterGeometryTests.CapabilityPrintableAreaInvalidRejected;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 0, 0, 0, 0);
  Caps.OffsetXPx := 10;
  Caps.PrintableWidthPx := Caps.PhysicalWidthPx;
  Proof := MakeBlankProof(G);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsFalse(Plan.Valid);
  Assert.AreEqual('PRINTABLE_AREA_INVALID', Plan.ReasonCode);
end;

procedure TPrinterGeometryTests.ProofOriginAnchoredUsingOffsetsOnce;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 30, 25, 0, 0);
  Proof := MakeBlankProof(G);
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsTrue(Plan.Valid);
  Assert.AreEqual(-30, Plan.ProofOriginX);
  Assert.AreEqual(-25, Plan.ProofOriginY);
  Assert.AreEqual(0, Plan.DrawX);
  Assert.AreEqual(0, Plan.DrawY);
  Assert.AreEqual(30, Plan.SourceLeft);
  Assert.AreEqual(25, Plan.SourceTop);
  Assert.AreEqual(Plan.PrintableLeft, Plan.SourceLeft);
  Assert.AreEqual(Plan.PrintableTop, Plan.SourceTop);
end;

procedure TPrinterGeometryTests.MeasureProofInkReturnsExactBounds;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Proof: TBytes;
  Ink: TPrinterInkBounds;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Proof := MakeProofWithInk(G, 12, 23, 45, 67);
  Ink := MeasureProofInk(G, Proof);
  Assert.IsTrue(Ink.HasInk);
  Assert.AreEqual(12, Ink.Left);
  Assert.AreEqual(23, Ink.Top);
  Assert.AreEqual(45, Ink.Right);
  Assert.AreEqual(67, Ink.Bottom);
end;

procedure TPrinterGeometryTests.MeasureBlankProofHasNoInk;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Proof: TBytes;
  Ink: TPrinterInkBounds;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Proof := MakeBlankProof(G);
  Ink := MeasureProofInk(G, Proof);
  Assert.IsFalse(Ink.HasInk);
  Assert.AreEqual(0, Ink.Left);
  Assert.AreEqual(0, Ink.Top);
  Assert.AreEqual(0, Ink.Right);
  Assert.AreEqual(0, Ink.Bottom);
end;

procedure TPrinterGeometryTests.InvalidProfileRejected;
var
  P: TPrinterProfile;
  G: TSlipGeometry;
  Caps: TPrinterDeviceCaps;
  Proof: TBytes;
  Plan: TPrinterGeometryPlan;
begin
  P := MakeNominalProfile;
  G := MakeNominalGeometry(P);
  Caps := CapsFor(P, 0, 0, 0, 0);
  Proof := MakeBlankProof(G);
  P.ProfileID := 0;
  Plan := PlanPhysicalGeometry(P, G, Caps, DevModeFor(P, Caps), Proof);
  Assert.IsFalse(Plan.Valid);
  Assert.AreEqual('INVALID_PROFILE', Plan.ReasonCode);
end;

end.

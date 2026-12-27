unit RL.PrinterProfileTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrinterProfile,
  RL.WindowsPrinterTestFixtures;

type
  [TestFixture]
  TPrinterProfileTests = class
  public
    [Test] procedure NominalProfileIsValid;
    [Test] procedure ProfileIdentityBoundsRejected;
    [Test] procedure ProfileTextBoundsRejected;
    [Test] procedure ProfileBackendMediaAndThermalRejected;
    [Test] procedure ProfileDimensionsAndGapRejected;
    [Test] procedure ProfileDotDensityRejected;
    [Test] procedure ProfileOffsetOutsideStockRejected;
    [Test] procedure ProfileOrientationRejected;
    [Test] procedure NominalResolutionRecognition;
    [Test] procedure WindowsOrientationSupport;
    [Test] procedure ProfileStockConversionMatches;
    [Test] procedure RotatedProfileGeometrySwapsLogicalAxes;
    [Test] procedure ProfileRequestMismatchDetected;
    [Test] procedure QualificationBackendUnavailable;
    [Test] procedure QualificationHardwareApisDisabled;
    [Test] procedure QualificationRequiresQualifiedProfile;
    [Test] procedure QualificationRejectsHostMismatch;
    [Test] procedure QualificationRejectsApprovedBindingMismatch;
    [Test] procedure QualificationDefersTsplAndOffNominalResolution;
    [Test] procedure QualificationReadyForQualifiedNominalProfile;
    [Test] procedure ReadPrinterProfileAcceptsApprovedProfile;
    [Test] procedure ReadPrinterProfileRejectsUnknownOrNestedFields;
    [Test] procedure ReadPrinterProfileRejectsWrongValueTypes;
    [Test] procedure ReadPrinterProfileRejectsOversizedOrIncompleteJSON;
    [Test] procedure ReadPrinterProfileRejectsDuplicateFields;
    [Test] procedure ReadPrinterProfileRejectsInvalidProfileValues;
  end;

implementation

const
  ApprovedPrinterProfileJSON =
    '{"schemaVersion":1,"profileId":1,"revision":1,"host":"RL1","queueName":"TSC-TTP-384MT",' +
    '"model":"TSC TTP-384MT","backend":"WINDOWS","widthUm":150000,"heightUm":100000,' +
    '"gapUm":3000,"media":"GAP","thermalMode":"TRANSFER","dotsPerMmX":11.811,' +
    '"dotsPerMmY":11.811,"offsetXUm":0,"offsetYUm":0,"orientation":0,"qualified":true}';

procedure TPrinterProfileTests.NominalProfileIsValid;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  ValidatePrinterProfile(P);
  Assert.AreEqual(PrinterProfileSchemaVersion, P.SchemaVersion);
  Assert.AreEqual(Int64(1), P.ProfileID);
  Assert.AreEqual(1, P.Revision);
  Assert.AreEqual('WINDOWS', P.Backend);
  Assert.AreEqual(150000, P.WidthUm);
  Assert.AreEqual(100000, P.HeightUm);
  Assert.IsTrue(P.Qualified);
  Assert.IsTrue(ProfileBackendSupported(P));
end;

procedure TPrinterProfileTests.ReadPrinterProfileAcceptsApprovedProfile;
var
  Profile: TPrinterProfile;
begin
  // The frozen profile JSON carried by the protected queue read must parse
  // into the same record the preflight compares against the claim.
  Profile := ReadPrinterProfile(ApprovedPrinterProfileJSON);
  Assert.AreEqual(1, Profile.SchemaVersion);
  Assert.AreEqual(Int64(1), Profile.ProfileID);
  Assert.AreEqual(1, Profile.Revision);
  Assert.AreEqual('RL1', Profile.Host);
  Assert.AreEqual('TSC-TTP-384MT', Profile.QueueName);
  Assert.AreEqual('TSC TTP-384MT', Profile.Model);
  Assert.AreEqual('WINDOWS', Profile.Backend);
  Assert.AreEqual(150000, Profile.WidthUm);
  Assert.AreEqual(100000, Profile.HeightUm);
  Assert.AreEqual(3000, Profile.GapUm);
  Assert.AreEqual('GAP', Profile.Media);
  Assert.AreEqual('TRANSFER', Profile.ThermalMode);
  Assert.AreEqual(11.811, Profile.DotsPerMmX, 0.000001);
  Assert.AreEqual(11.811, Profile.DotsPerMmY, 0.000001);
  Assert.AreEqual(0, Profile.OffsetXUm);
  Assert.AreEqual(0, Profile.OffsetYUm);
  Assert.AreEqual(0, Profile.Orientation);
  Assert.IsTrue(Profile.Qualified);
end;

procedure TPrinterProfileTests.ProfileIdentityBoundsRejected;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  P.ProfileID := 0;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.Revision := 0;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.SchemaVersion := 2;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.ProfileTextBoundsRejected;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  P.Host := '';
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.QueueName := StringOfChar('Q', MaxPrinterProfileText + 1);
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.Model := 'TSC'#13#10'TTP';
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.QueueName := ' TSC-TTP-384MT';
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.ProfileBackendMediaAndThermalRejected;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  P.Backend := 'RAW';
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.Media := 'CONTINUOUS_ROLL';
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.ThermalMode := 'LASER';
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.ProfileDimensionsAndGapRejected;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  P.WidthUm := 0;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.HeightUm := MaxSlipUm + 1;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.GapUm := -1;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.ProfileDotDensityRejected;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  P.DotsPerMmX := 0;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.DotsPerMmY := -1;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.DotsPerMmX := MaxPrinterDotsPerMm + 1;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.ProfileOffsetOutsideStockRejected;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  P.OffsetXUm := P.WidthUm;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
  P := MakeNominalProfile;
  P.OffsetYUm := -P.HeightUm;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.ProfileOrientationRejected;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  P.Orientation := 45;
  Assert.WillRaise(procedure begin ValidatePrinterProfile(P); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.NominalResolutionRecognition;
var
  P: TPrinterProfile;
begin
  P := MakeNominalProfile;
  Assert.IsTrue(IsNominalTtp384mtResolution(P));
  Assert.IsTrue(Abs(P.DotsPerMmX - (300.0 / 25.4)) < 0.000001);
  P.DotsPerMmX := 12.0;
  P.DotsPerMmY := 12.0;
  ValidatePrinterProfile(P);
  Assert.IsFalse(IsNominalTtp384mtResolution(P));
  P.DotsPerMmX := NominalTtp384mtDotsPerMm + 0.002;
  P.DotsPerMmY := NominalTtp384mtDotsPerMm;
  Assert.IsFalse(IsNominalTtp384mtResolution(P));
end;

procedure TPrinterProfileTests.WindowsOrientationSupport;
begin
  Assert.IsTrue(IsWindowsDevModeOrientationSupported(0));
  Assert.IsTrue(IsWindowsDevModeOrientationSupported(90));
  Assert.IsFalse(IsWindowsDevModeOrientationSupported(180));
  Assert.IsFalse(IsWindowsDevModeOrientationSupported(270));
  Assert.IsFalse(IsWindowsDevModeOrientationSupported(45));
end;

procedure TPrinterProfileTests.ProfileStockConversionMatches;
var
  P: TPrinterProfile;
  Stock: TSlipStock;
  Geometry: TSlipGeometry;
begin
  P := MakeNominalProfile;
  Stock := PrinterProfileStock(P);
  Assert.AreEqual(Int64(1), Stock.ProfileID);
  Assert.AreEqual(1, Stock.Revision);
  Assert.AreEqual('RL1', Stock.Host);
  Assert.AreEqual('TSC-TTP-384MT', Stock.QueueName);
  Assert.AreEqual(P.Backend, Stock.Backend);
  Assert.AreEqual(P.Media, Stock.Media);
  Assert.AreEqual(P.ThermalMode, Stock.ThermalMode);
  Assert.IsTrue(Abs(P.DotsPerMmX - Stock.DotsPerMmX) < 0.000001);
  Assert.IsTrue(Abs(P.DotsPerMmY - Stock.DotsPerMmY) < 0.000001);
  Assert.IsTrue(Stock.Qualified);
  Geometry := PrinterProfileGeometry(P, MakeNominalTemplate);
  Assert.AreEqual(150000, Geometry.WidthUm);
  Assert.AreEqual(100000, Geometry.HeightUm);
  Assert.AreEqual(RoundDots(100000, NominalTtp384mtDotsPerMm), Geometry.PhysicalHeightDots);
  Assert.AreEqual(0, Geometry.Orientation);
end;

procedure TPrinterProfileTests.RotatedProfileGeometrySwapsLogicalAxes;
var
  P: TPrinterProfile;
  Geometry: TSlipGeometry;
begin
  P := MakeNominalProfile(False, 90);
  ValidatePrinterProfile(P);
  Geometry := PrinterProfileGeometry(P, MakeNominalTemplate);
  Assert.AreEqual(90, Geometry.Orientation);
  Assert.AreEqual(Geometry.PhysicalHeightDots, Geometry.LogicalWidthDots);
  Assert.AreEqual(Geometry.PhysicalWidthDots, Geometry.LogicalHeightDots);
  Assert.IsTrue(Abs(Geometry.LogicalDotsPerMmX - P.DotsPerMmY) < 0.000001);
  Assert.IsTrue(Abs(Geometry.LogicalDotsPerMmY - P.DotsPerMmX) < 0.000001);
end;

procedure TPrinterProfileTests.ProfileRequestMismatchDetected;
var
  P: TPrinterProfile;
  Geometry: TSlipGeometry;
  Proof: TBytes;
  Request: TPrintSubmissionRequest;
begin
  P := MakeNominalProfile;
  Geometry := MakeNominalGeometry(P);
  Proof := MakeBlankProof(Geometry);
  Request := MakeSubmissionRequest(P, Geometry, Proof);
  Assert.AreEqual('', ProfileRequestMismatch(P, Request));
  Request.ProfileRevision := 2;
  Assert.AreEqual('PROFILE_ID_OR_REVISION', ProfileRequestMismatch(P, Request));
  Request := MakeSubmissionRequest(P, Geometry, Proof);
  Request.QueueName := 'OTHER';
  Assert.AreEqual('QUEUE', ProfileRequestMismatch(P, Request));
  Request := MakeSubmissionRequest(P, Geometry, Proof);
  Request.Geometry.PhysicalDotsPerMmX := 12.0;
  Assert.AreEqual('RESOLUTION', ProfileRequestMismatch(P, Request));
  Request := MakeSubmissionRequest(P, Geometry, Proof);
  Request.Geometry.Orientation := 90;
  Assert.AreEqual('ORIENTATION', ProfileRequestMismatch(P, Request));
end;

procedure TPrinterProfileTests.QualificationBackendUnavailable;
var
  P: TPrinterProfile;
  D: TPrinterQualificationDecision;
begin
  P := MakeNominalProfile;
  D := DecidePrinterQualification(P, P.Host, P.ProfileID, P.Revision, False, True);
  Assert.AreEqual(Ord(pqsBackendUnavailable), Ord(D.State));
  Assert.AreEqual('BACKEND_UNAVAILABLE', D.Code);
  Assert.AreEqual('BACKEND_UNAVAILABLE', PrinterQualificationStateCode(D.State));
end;

procedure TPrinterProfileTests.QualificationHardwareApisDisabled;
var
  P: TPrinterProfile;
  D: TPrinterQualificationDecision;
begin
  P := MakeNominalProfile;
  D := DecidePrinterQualification(P, P.Host, P.ProfileID, P.Revision, True, False);
  Assert.AreEqual(Ord(pqsQualificationRequired), Ord(D.State));
  Assert.AreEqual('QUALIFICATION_REQUIRED', D.Code);
end;

procedure TPrinterProfileTests.QualificationRequiresQualifiedProfile;
var
  P: TPrinterProfile;
  D: TPrinterQualificationDecision;
begin
  P := MakeNominalProfile;
  P.Qualified := False;
  D := DecidePrinterQualification(P, P.Host, P.ProfileID, P.Revision, True, True);
  Assert.AreEqual(Ord(pqsQualificationRequired), Ord(D.State));
  Assert.AreEqual('PROFILE_NOT_QUALIFIED', D.Code);
end;

procedure TPrinterProfileTests.QualificationRejectsHostMismatch;
var
  P: TPrinterProfile;
  D: TPrinterQualificationDecision;
begin
  P := MakeNominalProfile;
  D := DecidePrinterQualification(P, 'OTHER-HOST', P.ProfileID, P.Revision,
    True, True);
  Assert.AreEqual(Ord(pqsQualificationRequired), Ord(D.State));
  Assert.AreEqual('HOST_MISMATCH', D.Code);
end;

procedure TPrinterProfileTests.QualificationRejectsApprovedBindingMismatch;
var
  P: TPrinterProfile;
  D: TPrinterQualificationDecision;
begin
  P := MakeNominalProfile;
  D := DecidePrinterQualification(P, P.Host, P.ProfileID, P.Revision + 1,
    True, True);
  Assert.AreEqual(Ord(pqsQualificationRequired), Ord(D.State));
  Assert.AreEqual('PROFILE_NOT_APPROVED', D.Code);
end;

procedure TPrinterProfileTests.QualificationDefersTsplAndOffNominalResolution;
var
  P: TPrinterProfile;
  D: TPrinterQualificationDecision;
begin
  P := MakeNominalProfile;
  P.Backend := 'TSPL';
  D := DecidePrinterQualification(P, P.Host, P.ProfileID, P.Revision, True, True);
  Assert.AreEqual(Ord(pqsQualificationRequired), Ord(D.State));
  Assert.AreEqual('BACKEND_DEFERRED', D.Code);
  P := MakeNominalProfile;
  P.DotsPerMmX := 12.0;
  P.DotsPerMmY := 12.0;
  D := DecidePrinterQualification(P, P.Host, P.ProfileID, P.Revision, True, True);
  Assert.AreEqual(Ord(pqsQualificationRequired), Ord(D.State));
  Assert.AreEqual('RESOLUTION_NOT_QUALIFIED', D.Code);
end;

procedure TPrinterProfileTests.QualificationReadyForQualifiedNominalProfile;
var
  P: TPrinterProfile;
  D: TPrinterQualificationDecision;
begin
  P := MakeNominalProfile;
  D := DecidePrinterQualification(P, P.Host, P.ProfileID, P.Revision, True, True);
  Assert.AreEqual(Ord(pqsReady), Ord(D.State));
  Assert.AreEqual('READY', D.Code);
  Assert.AreEqual('QUALIFICATION_REQUIRED',
    PrinterQualificationStateCode(pqsQualificationRequired));
end;

procedure TPrinterProfileTests.ReadPrinterProfileRejectsUnknownOrNestedFields;
begin
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"gapUm":3000', '"gapUm":3000,"color":"red"', []));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"host":"RL1"', '"host":"RL1","extra":{"x":1}', []));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin ReadPrinterProfile('[1,2]'); end, EPrinterProfileError);
end;

procedure TPrinterProfileTests.ReadPrinterProfileRejectsWrongValueTypes;
begin
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"widthUm":150000', '"widthUm":"150000"', []));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"qualified":true', '"qualified":1', []));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"schemaVersion":1', '"schemaVersion":1.5', []));
    end, EPrinterProfileError);
end;

procedure TPrinterProfileTests.ReadPrinterProfileRejectsOversizedOrIncompleteJSON;
begin
  Assert.WillRaise(procedure
    begin ReadPrinterProfile(StringOfChar('a', 70000)); end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin ReadPrinterProfile(''); end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(Copy(ApprovedPrinterProfileJSON, 1, 40));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin ReadPrinterProfile('{"schemaVersion":1,"profileId":1}'); end,
    EPrinterProfileError);
end;

procedure TPrinterProfileTests.ReadPrinterProfileRejectsDuplicateFields;
begin
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"gapUm":3000', '"gapUm":3000,"gapUm":3000', []));
    end, EPrinterProfileError);
end;

procedure TPrinterProfileTests.ReadPrinterProfileRejectsInvalidProfileValues;
begin
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"orientation":0', '"orientation":45', []));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"media":"GAP"', '"media":"VINYL"', []));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"dotsPerMmX":11.811', '"dotsPerMmX":0', []));
    end, EPrinterProfileError);
  Assert.WillRaise(procedure
    begin
      ReadPrinterProfile(StringReplace(ApprovedPrinterProfileJSON,
        '"offsetXUm":0', '"offsetXUm":150001', []));
    end, EPrinterProfileError);
end;

end.

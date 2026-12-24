unit RL.WindowsPrinterTestFixtures;

interface

uses
  System.SysUtils,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrinterProfile,
  RL.WindowsPrintBackend;

function MakeNominalProfile(Qualified: Boolean = True;
  Orientation: Integer = 0): TPrinterProfile;
function MakeNominalTemplate: TSlipTemplate;
function MakeNominalGeometry(const Profile: TPrinterProfile): TSlipGeometry;
function MakeBlankProof(const Geometry: TSlipGeometry): TBytes;
function MakeProofWithInk(const Geometry: TSlipGeometry; Left, Top, Right,
  Bottom: Integer): TBytes;
function MakeSubmissionRequest(const Profile: TPrinterProfile;
  const Geometry: TSlipGeometry; const Proof: TBytes; AttemptID: Int64 = 1;
  const Tag: string = 'RL-WIN-1'): TPrintSubmissionRequest;
function MakeBackendOptions(const Profile: TPrinterProfile;
  HardwareApisEnabled: Boolean = True): TWindowsPrintBackendOptions;

implementation

uses
  RL.SlipPreviewData,
  RL.SlipBitmap;

function MakeNominalProfile(Qualified: Boolean; Orientation: Integer):
  TPrinterProfile;
begin
  Result := NominalTtp384mtProfile(1, 1, 'TSC-TTP-384MT');
  Result.Host := 'RL1';
  Result.Qualified := Qualified;
  Result.Orientation := Orientation;
  if (Orientation = 90) or (Orientation = 270) then
  begin
    Result.WidthUm := 100000;
    Result.HeightUm := 150000;
  end;
end;

function MakeNominalTemplate: TSlipTemplate;
var
  Data: TSlipPreviewData;
begin
  Data := SyntheticPreviewData;
  Result := ReadSlipTemplate(Data.TemplateJSON);
end;

function MakeNominalGeometry(const Profile: TPrinterProfile): TSlipGeometry;
begin
  Result := PrinterProfileGeometry(Profile, MakeNominalTemplate);
end;

function MakeBlankProof(const Geometry: TSlipGeometry): TBytes;
var
  Pixels: TBytes;
begin
  SetLength(Pixels, Geometry.LogicalWidthDots * Geometry.LogicalHeightDots * 4);
  if Length(Pixels) > 0 then FillChar(Pixels[0], Length(Pixels), $FF);
  Result := EncodeMonochromeProof(Geometry, @Pixels[0], Length(Pixels));
end;

function MakeProofWithInk(const Geometry: TSlipGeometry; Left, Top, Right,
  Bottom: Integer): TBytes;
var
  Pixels: TBytes;
  X, Y, Offset: Integer;
begin
  SetLength(Pixels, Geometry.LogicalWidthDots * Geometry.LogicalHeightDots * 4);
  if Length(Pixels) > 0 then FillChar(Pixels[0], Length(Pixels), $FF);
  if (Left < 0) or (Top < 0) or (Right > Geometry.LogicalWidthDots) or
     (Bottom > Geometry.LogicalHeightDots) or (Right <= Left) or (Bottom <= Top) then
    raise EFixedSlipError.Create('Test ink rectangle lies outside the logical proof.');
  for Y := Top to Bottom - 1 do
    for X := Left to Right - 1 do
    begin
      Offset := (Y * Geometry.LogicalWidthDots + X) * 4;
      Pixels[Offset] := 0;
      Pixels[Offset + 1] := 0;
      Pixels[Offset + 2] := 0;
      Pixels[Offset + 3] := 0;
    end;
  Result := EncodeMonochromeProof(Geometry, @Pixels[0], Length(Pixels));
end;

function MakeSubmissionRequest(const Profile: TPrinterProfile;
  const Geometry: TSlipGeometry; const Proof: TBytes; AttemptID: Int64;
  const Tag: string): TPrintSubmissionRequest;
begin
  Result := Default(TPrintSubmissionRequest);
  Result.LogicalJobID := 1000;
  Result.AttemptID := AttemptID;
  Result.DispatchID := 900;
  Result.LabelID := 9000 + AttemptID;
  Result.CopyNumber := 1;
  Result.CorrelationTag := Tag;
  Result.ProofSHA256 := SHA256Bytes(Proof);
  Result.ProofBytes := Copy(Proof);
  Result.Geometry := Geometry;
  Result.ProfileID := Profile.ProfileID;
  Result.ProfileRevision := Profile.Revision;
  Result.Backend := Profile.Backend;
  Result.QueueName := Profile.QueueName;
  Result.Media := Profile.Media;
  Result.ThermalMode := Profile.ThermalMode;
end;

function MakeBackendOptions(const Profile: TPrinterProfile;
  HardwareApisEnabled: Boolean): TWindowsPrintBackendOptions;
begin
  Result := Default(TWindowsPrintBackendOptions);
  Result.HardwareApisEnabled := HardwareApisEnabled;
  Result.ApprovedProfileID := Profile.ProfileID;
  Result.ApprovedRevision := Profile.Revision;
  Result.HostIdentity := Profile.Host;
end;

end.

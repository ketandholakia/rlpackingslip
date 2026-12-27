unit RL.WindowsPrinterTestFixtures;

interface

uses
  System.SysUtils,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend,
  RL.PrinterProfile,
  RL.PrinterPlatform,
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
function MakeNetworkBackendOptions(const Profile: TPrinterProfile;
  const ApprovedAddress: string): TWindowsPrintBackendOptions;
function MakeNetworkQueue(const Profile: TPrinterProfile;
  const PortName: string): TPrinterQueueInfo;
function MakeNetworkCapsFor(const Profile: TPrinterProfile;
  const Queue: TPrinterQueueInfo): TPrinterDeviceCaps;

const
  // RFC 5737 TEST-NET-3 documentation address. It stands in for the operator's
  // approved printer address in tests; the real approved address is bound only
  // to the operator-issued session file and is never stored in the repository.
  TestNetworkAddress = '203.0.113.10';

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

function MakeNetworkBackendOptions(const Profile: TPrinterProfile;
  const ApprovedAddress: string): TWindowsPrintBackendOptions;
begin
  Result := MakeBackendOptions(Profile, True);
  Result.ConnectionApproval.ConnectionType := pctDirectNetwork;
  Result.ConnectionApproval.ApprovedAddress := ApprovedAddress;
end;

function MakeNetworkQueue(const Profile: TPrinterProfile;
  const PortName: string): TPrinterQueueInfo;
begin
  Result := Default(TPrinterQueueInfo);
  Result.QueueName := Profile.QueueName;
  Result.PortName := PortName;
  Result.DriverName := 'TSC TTP-384MT Windows Driver';
  Result.Provider := 'WIN32_SPOOLER';
  Result.HostName := Profile.Host;
  Result.IsLocal := True;
  Result.IsUsbPort := False;
  Result.IsDefault := True;
  Result.StateFlags := [];
end;

function MakeNetworkCapsFor(const Profile: TPrinterProfile;
  const Queue: TPrinterQueueInfo): TPrinterDeviceCaps;
begin
  Result := Default(TPrinterDeviceCaps);
  Result.QueueName := Queue.QueueName;
  Result.HostName := Queue.HostName;
  Result.DriverName := Queue.DriverName;
  Result.PortName := Queue.PortName;
  Result.Provider := Queue.Provider;
  Result.DriverVersion := '1';
  Result.IsLocalUsb := False;
  Result.DpiX := Integer(Round(Profile.DotsPerMmX * 25.4));
  Result.DpiY := Integer(Round(Profile.DotsPerMmY * 25.4));
  Result.PhysicalWidthPx := RoundDots(Profile.WidthUm, Profile.DotsPerMmX);
  Result.PhysicalHeightPx := RoundDots(Profile.HeightUm, Profile.DotsPerMmY);
  Result.PrintableWidthPx := Result.PhysicalWidthPx;
  Result.PrintableHeightPx := Result.PhysicalHeightPx;
  Result.OffsetXPx := 0;
  Result.OffsetYPx := 0;
  Result.BitsPerPixel := 1;
  Result.ColorCount := 2;
  Result.MaxCopies := 1;
  Result.Monochrome := True;
  Result.SupportsScaling := True;
  Result.HasStretchDib := True;
end;

end.

unit RL.PrinterPlatformTests;

interface

uses
  System.SysUtils,
  DUnitX.TestFramework,
  RL.PrintBackend,
  RL.SlipGeometry,
  RL.PrinterProfile,
  RL.PrinterPlatform,
  RL.WindowsPrinterTestFixtures;

type
  [TestFixture]
  TPrinterPlatformTests = class
  public
    [Test] procedure UsbPortNameValidation;
    [Test] procedure QueueAvailabilityPrecedence;
    [Test] procedure QueueSelectionAcceptsApprovedLocalUsbQueue;
    [Test] procedure QueueSelectionRejectsNonLocalOrNonUsbQueue;
    [Test] procedure QueueSelectionRejectsHostAndDriverMismatch;
    [Test] procedure QueueSelectionRejectsQueueStateFlags;
    [Test] procedure CapabilitiesValidForNominalProfile;
    [Test] procedure CapabilitiesRejectIdentityMismatch;
    [Test] procedure CapabilitiesRejectResolutionMismatch;
    [Test] procedure CapabilitiesRejectNonMonochromeAndCopies;
    [Test] procedure CapabilitiesRejectPrintableAreaAndBitmapPath;
    [Test] procedure DevModeValidForNominalProfile;
    [Test] procedure DevModeRejectsUnbuiltOrUnvalidated;
    [Test] procedure DevModeRejectsPaperSizeAndOrientation;
    [Test] procedure DevModeRejectsCopiesAndScaling;
    [Test] procedure DevModeRejectsColorAndEffectiveDpi;
    [Test] procedure NativeResultHelpers;
    [Test] procedure IPv4AddressValidation;
    [Test] procedure ConnectionApprovalDefaultsAndReadiness;
    [Test] procedure NetworkQueueSelectionRejectsForeignConnections;
    [Test] procedure NetworkCapabilitiesRejectForeignPorts;
    [Test] procedure NetworkPortConfigRefusals;
  end;

implementation

function ValidCaps(const Profile: TPrinterProfile): TPrinterDeviceCaps;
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

function ValidDevMode(const Profile: TPrinterProfile;
  const Caps: TPrinterDeviceCaps): TPrinterDevMode;
begin
  Result := Default(TPrinterDevMode);
  Result.Built := True;
  Result.DriverValidated := True;
  SetLength(Result.Data, 220);
  Result.EffectiveWidthUm := Profile.WidthUm;
  Result.EffectiveHeightUm := Profile.HeightUm;
  Result.PaperSize := 0;
  Result.Orientation := Profile.Orientation;
  Result.Copies := 1;
  Result.Scale := 100;
  Result.DpiX := Caps.DpiX;
  Result.DpiY := Caps.DpiY;
  Result.Color := 1;
  Result.Detail := 'Synthetic driver-validated private DEVMODE.';
end;

procedure TPrinterPlatformTests.UsbPortNameValidation;
begin
  Assert.IsTrue(IsUsbPortName('USB001'));
  Assert.IsTrue(IsUsbPortName('usb012'));
  Assert.IsFalse(IsUsbPortName(''));
  Assert.IsFalse(IsUsbPortName('LPT1'));
  Assert.IsFalse(IsUsbPortName('COM3'));
  Assert.IsFalse(IsUsbPortName('PORTPROMPT:'));
  Assert.IsFalse(IsUsbPortName('\\SERVER\TSC'));
  Assert.IsFalse(IsUsbPortName('USB001\'));
end;

procedure TPrinterPlatformTests.QueueAvailabilityPrecedence;
begin
  Assert.AreEqual(Ord(paAvailable),
    Ord(QueueAvailabilityFromFlags([])));
  Assert.AreEqual(Ord(paSpoolerUnavailable),
    Ord(QueueAvailabilityFromFlags([wpsSpoolerUnavailable, wpsOffline, wpsPaused])));
  Assert.AreEqual(Ord(paDisconnected),
    Ord(QueueAvailabilityFromFlags([wpsDisconnected, wpsOffline])));
  Assert.AreEqual(Ord(paOffline),
    Ord(QueueAvailabilityFromFlags([wpsOffline, wpsPaused])));
  Assert.AreEqual(Ord(paQueuePaused),
    Ord(QueueAvailabilityFromFlags([wpsPaused, wpsPaperOut])));
  Assert.AreEqual(Ord(paPaperExhausted),
    Ord(QueueAvailabilityFromFlags([wpsPaperOut, wpsRibbonOut])));
  Assert.AreEqual(Ord(paRibbonExhausted),
    Ord(QueueAvailabilityFromFlags([wpsRibbonOut, wpsHeadOpen])));
  Assert.AreEqual(Ord(paHeadOpen),
    Ord(QueueAvailabilityFromFlags([wpsHeadOpen, wpsBusy])));
  Assert.AreEqual(Ord(paBusy),
    Ord(QueueAvailabilityFromFlags([wpsBusy, wpsError])));
  Assert.AreEqual(Ord(paDisconnected),
    Ord(QueueAvailabilityFromFlags([wpsError])));
  Assert.AreEqual(Ord(paDisconnected),
    Ord(QueueAvailabilityFromFlags([wpsNotAvailable])));
end;

function MakeQueue(const Profile: TPrinterProfile): TPrinterQueueInfo;
begin
  Result := Default(TPrinterQueueInfo);
  Result.QueueName := Profile.QueueName;
  Result.PortName := 'USB001';
  Result.DriverName := 'TSC TTP-384MT Windows Driver';
  Result.Provider := 'WIN32_SPOOLER';
  Result.HostName := Profile.Host;
  Result.IsLocal := True;
  Result.IsUsbPort := True;
  Result.IsDefault := True;
end;

procedure TPrinterPlatformTests.QueueSelectionAcceptsApprovedLocalUsbQueue;
var
  P: TPrinterProfile;
  Q: TPrinterQueueInfo;
begin
  P := MakeNominalProfile;
  Q := MakeQueue(P);
  Assert.AreEqual('', ValidateQueueSelection(Q, P));
  Q.IsDefault := False;
  Assert.AreEqual('', ValidateQueueSelection(Q, P));
end;

procedure TPrinterPlatformTests.QueueSelectionRejectsNonLocalOrNonUsbQueue;
var
  P: TPrinterProfile;
  Q: TPrinterQueueInfo;
begin
  P := MakeNominalProfile;
  Q := MakeQueue(P);
  Q.IsLocal := False;
  Assert.AreEqual('QUEUE_NOT_LOCAL', ValidateQueueSelection(Q, P));
  Q := MakeQueue(P);
  Q.PortName := 'LPT1:';
  Assert.AreEqual('QUEUE_NOT_USB', ValidateQueueSelection(Q, P));
  Q := MakeQueue(P);
  Q.IsUsbPort := False;
  Assert.AreEqual('QUEUE_NOT_USB', ValidateQueueSelection(Q, P));
end;

procedure TPrinterPlatformTests.QueueSelectionRejectsHostAndDriverMismatch;
var
  P: TPrinterProfile;
  Q: TPrinterQueueInfo;
begin
  P := MakeNominalProfile;
  Q := MakeQueue(P);
  Q.QueueName := 'OTHER-QUEUE';
  Assert.AreEqual('QUEUE_MISMATCH', ValidateQueueSelection(Q, P));
  Q := MakeQueue(P);
  Q.HostName := '';
  Assert.AreEqual('HOST_UNKNOWN', ValidateQueueSelection(Q, P));
  Q := MakeQueue(P);
  Q.HostName := 'OTHER-HOST';
  Assert.AreEqual('HOST_MISMATCH', ValidateQueueSelection(Q, P));
  Q := MakeQueue(P);
  Q.DriverName := '';
  Assert.AreEqual('DRIVER_IDENTITY_INCOMPLETE', ValidateQueueSelection(Q, P));
  Q := MakeQueue(P);
  Q.Provider := '';
  Assert.AreEqual('DRIVER_IDENTITY_INCOMPLETE', ValidateQueueSelection(Q, P));
end;

procedure TPrinterPlatformTests.QueueSelectionRejectsQueueStateFlags;
var
  P: TPrinterProfile;
  Q: TPrinterQueueInfo;
begin
  P := MakeNominalProfile;
  Q := MakeQueue(P);
  Q.StateFlags := [wpsPaused];
  Assert.AreEqual('QUEUE_PAUSED', ValidateQueueSelection(Q, P));
  Q.StateFlags := [wpsPaperOut];
  Assert.AreEqual('PAPER_EXHAUSTED', ValidateQueueSelection(Q, P));
  Q.StateFlags := [wpsRibbonOut];
  Assert.AreEqual('RIBBON_EXHAUSTED', ValidateQueueSelection(Q, P));
  Q.StateFlags := [wpsHeadOpen];
  Assert.AreEqual('HEAD_OPEN', ValidateQueueSelection(Q, P));
  Q.StateFlags := [wpsBusy];
  Assert.AreEqual('BUSY', ValidateQueueSelection(Q, P));
  Q.StateFlags := [wpsOffline];
  Assert.AreEqual('OFFLINE', ValidateQueueSelection(Q, P));
end;

procedure TPrinterPlatformTests.CapabilitiesValidForNominalProfile;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  Assert.AreEqual('', CapabilitiesMismatchReason(Caps, P));
end;

procedure TPrinterPlatformTests.CapabilitiesRejectIdentityMismatch;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  Caps.QueueName := 'OTHER';
  Assert.AreEqual('QUEUE_MISMATCH', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.HostName := 'OTHER-HOST';
  Assert.AreEqual('HOST_MISMATCH', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.IsLocalUsb := False;
  Assert.AreEqual('QUEUE_NOT_USB', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.DriverVersion := '';
  Assert.AreEqual('DRIVER_IDENTITY_INCOMPLETE', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.PortName := 'LPT1';
  Assert.AreEqual('PORT_NOT_USB', CapabilitiesMismatchReason(Caps, P));
end;

procedure TPrinterPlatformTests.CapabilitiesRejectResolutionMismatch;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  Caps.DpiX := 203;
  Assert.AreEqual('RESOLUTION_MISMATCH', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.DpiY := 300;
  P.DotsPerMmY := 12.0;
  Assert.AreEqual('RESOLUTION_MISMATCH', CapabilitiesMismatchReason(Caps, P));
end;

procedure TPrinterPlatformTests.CapabilitiesRejectNonMonochromeAndCopies;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  Caps.Monochrome := False;
  Assert.AreEqual('NOT_MONOCHROME', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.BitsPerPixel := 8;
  Assert.AreEqual('NOT_MONOCHROME', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.ColorCount := 0;
  Assert.AreEqual('NOT_MONOCHROME', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.MaxCopies := 0;
  Assert.AreEqual('COPIES_UNSUPPORTED', CapabilitiesMismatchReason(Caps, P));
end;

procedure TPrinterPlatformTests.CapabilitiesRejectPrintableAreaAndBitmapPath;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  Caps.PhysicalWidthPx := 0;
  Assert.AreEqual('PHYSICAL_EXTENTS_INVALID', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.OffsetXPx := 100;
  Caps.PrintableWidthPx := Caps.PhysicalWidthPx;
  Assert.AreEqual('PRINTABLE_AREA_INVALID', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.OffsetYPx := -1;
  Assert.AreEqual('PRINTABLE_AREA_INVALID', CapabilitiesMismatchReason(Caps, P));
  Caps := ValidCaps(P);
  Caps.HasStretchDib := False;
  Assert.AreEqual('BITMAP_PATH_UNSUPPORTED', CapabilitiesMismatchReason(Caps, P));
end;

procedure TPrinterPlatformTests.DevModeValidForNominalProfile;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  DevMode := ValidDevMode(P, Caps);
  Assert.AreEqual('', DevModeMismatchReason(DevMode, P, Caps));
end;

procedure TPrinterPlatformTests.DevModeRejectsUnbuiltOrUnvalidated;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  DevMode := ValidDevMode(P, Caps);
  DevMode.Built := False;
  Assert.AreEqual('NOT_BUILT', DevModeMismatchReason(DevMode, P, Caps));
  DevMode := ValidDevMode(P, Caps);
  DevMode.DriverValidated := False;
  Assert.AreEqual('NOT_DRIVER_VALIDATED', DevModeMismatchReason(DevMode, P, Caps));
  DevMode := ValidDevMode(P, Caps);
  SetLength(DevMode.Data, 100);
  Assert.AreEqual('DEVMODE_BUFFER_INVALID', DevModeMismatchReason(DevMode, P, Caps));
  DevMode := ValidDevMode(P, Caps);
  DevMode.ErrorCode := 13;
  Assert.AreEqual('DEVMODE_BUFFER_INVALID', DevModeMismatchReason(DevMode, P, Caps));
end;

procedure TPrinterPlatformTests.DevModeRejectsPaperSizeAndOrientation;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  DevMode := ValidDevMode(P, Caps);
  DevMode.EffectiveWidthUm := P.WidthUm + 1000;
  Assert.AreEqual('EFFECTIVE_PAPER_SIZE', DevModeMismatchReason(DevMode, P, Caps));
  P.Orientation := 180;
  DevMode := ValidDevMode(P, Caps);
  Assert.AreEqual('ORIENTATION_UNSUPPORTED', DevModeMismatchReason(DevMode, P, Caps));
  P := MakeNominalProfile;
  DevMode := ValidDevMode(P, Caps);
  DevMode.Orientation := 90;
  Assert.AreEqual('EFFECTIVE_ORIENTATION', DevModeMismatchReason(DevMode, P, Caps));
end;

procedure TPrinterPlatformTests.DevModeRejectsCopiesAndScaling;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  DevMode := ValidDevMode(P, Caps);
  DevMode.Copies := 2;
  Assert.AreEqual('COPIES_NOT_ONE', DevModeMismatchReason(DevMode, P, Caps));
  DevMode := ValidDevMode(P, Caps);
  DevMode.Scale := 95;
  Assert.AreEqual('DRIVER_SCALING_ACTIVE', DevModeMismatchReason(DevMode, P, Caps));
end;

procedure TPrinterPlatformTests.DevModeRejectsColorAndEffectiveDpi;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
  DevMode: TPrinterDevMode;
begin
  P := MakeNominalProfile;
  Caps := ValidCaps(P);
  DevMode := ValidDevMode(P, Caps);
  DevMode.Color := 2;
  Assert.AreEqual('NOT_MONOCHROME', DevModeMismatchReason(DevMode, P, Caps));
  DevMode := ValidDevMode(P, Caps);
  DevMode.DpiX := 203;
  Assert.AreEqual('EFFECTIVE_DPI_MISMATCH', DevModeMismatchReason(DevMode, P, Caps));
end;

procedure TPrinterPlatformTests.NativeResultHelpers;
var
  Ok: TPrinterNativeResult;
  Bad: TPrinterNativeResult;
begin
  Ok := NativeResultSuccess('ok');
  Assert.IsTrue(Ok.Success);
  Assert.AreEqual(Cardinal(0), Ok.ErrorCode);
  Assert.AreEqual('ok', Ok.Detail);
  Bad := NativeResultFailure(5, 'denied');
  Assert.IsFalse(Bad.Success);
  Assert.AreEqual(Cardinal(5), Bad.ErrorCode);
  Assert.AreEqual('denied', Bad.Detail);
end;

procedure TPrinterPlatformTests.IPv4AddressValidation;
begin
  Assert.IsTrue(IsValidIPv4Address(TestNetworkAddress));
  Assert.IsTrue(IsValidIPv4Address('0.0.0.0'));
  Assert.IsTrue(IsValidIPv4Address('255.255.255.255'));
  Assert.IsFalse(IsValidIPv4Address(''));
  Assert.IsFalse(IsValidIPv4Address('printer.lan'));
  Assert.IsFalse(IsValidIPv4Address('TSC-384MT'));
  Assert.IsFalse(IsValidIPv4Address('203.0.113'));
  Assert.IsFalse(IsValidIPv4Address('203.0.113.10.5'));
  Assert.IsFalse(IsValidIPv4Address('256.0.113.10'));
  Assert.IsFalse(IsValidIPv4Address('203.0.113.310'));
  Assert.IsFalse(IsValidIPv4Address('203.0.113.010'));
  Assert.IsFalse(IsValidIPv4Address('203.0.113.1a'));
  Assert.IsFalse(IsValidIPv4Address(' 203.0.113.10'));
  Assert.IsFalse(IsValidIPv4Address('203.0.113.10 '));
end;

procedure TPrinterPlatformTests.ConnectionApprovalDefaultsAndReadiness;
var
  Approval: TPrinterConnectionApproval;
begin
  Approval := DefaultConnectionApproval;
  Assert.AreEqual(Ord(pctUsb), Ord(Approval.ConnectionType));
  Assert.AreEqual('', Approval.ApprovedAddress);
  Assert.IsFalse(NetworkApprovalReady(Approval));
  Approval.ConnectionType := pctDirectNetwork;
  Assert.IsFalse(NetworkApprovalReady(Approval));
  Approval.ApprovedAddress := TestNetworkAddress;
  Assert.IsTrue(NetworkApprovalReady(Approval));
  Approval.ApprovedAddress := 'printer.lan';
  Assert.IsFalse(NetworkApprovalReady(Approval));
  Approval.ConnectionType := pctUsb;
  Assert.IsFalse(NetworkApprovalReady(Approval));
end;

procedure TPrinterPlatformTests.NetworkQueueSelectionRejectsForeignConnections;
var
  P: TPrinterProfile;
  Q: TPrinterQueueInfo;
  Approval: TPrinterConnectionApproval;
begin
  P := MakeNominalProfile;
  Approval := DefaultConnectionApproval;
  Approval.ConnectionType := pctDirectNetwork;
  Approval.ApprovedAddress := TestNetworkAddress;
  Q := MakeNetworkQueue(P, 'IP_203.0.113.10');
  Assert.AreEqual('', ValidateNetworkQueueSelection(Q, P, Approval));
  Q := MakeNetworkQueue(P, 'USB001');
  Assert.AreEqual('CONNECTION_TYPE_MISMATCH',
    ValidateNetworkQueueSelection(Q, P, Approval));
  Q := MakeNetworkQueue(P, 'IP_203.0.113.10,IP_203.0.113.11');
  Assert.AreEqual('PORT_POOLED', ValidateNetworkQueueSelection(Q, P, Approval));
  Q := MakeNetworkQueue(P, 'IP_203.0.113.10');
  Q.IsLocal := False;
  Assert.AreEqual('QUEUE_NOT_LOCAL', ValidateNetworkQueueSelection(Q, P, Approval));
  // A WSD port name passes queue-name selection on purpose: the port name is
  // never proof of the connection type, so refusal happens at the live port
  // configuration check (PORT_NOT_STANDARD_TCPIP), not by name matching.
  Q := MakeNetworkQueue(P, 'WSD-20301131');
  Assert.AreEqual('', ValidateNetworkQueueSelection(Q, P, Approval));
  Q := MakeNetworkQueue(P, 'IP_203.0.113.10');
  Q.HostName := 'OTHER-HOST';
  Assert.AreEqual('HOST_MISMATCH', ValidateNetworkQueueSelection(Q, P, Approval));
  Q := MakeNetworkQueue(P, 'IP_203.0.113.10');
  Q.DriverName := '';
  Assert.AreEqual('DRIVER_IDENTITY_INCOMPLETE',
    ValidateNetworkQueueSelection(Q, P, Approval));
  Q := MakeNetworkQueue(P, 'IP_203.0.113.10');
  Q.StateFlags := [wpsPaused];
  Assert.AreEqual('QUEUE_PAUSED', ValidateNetworkQueueSelection(Q, P, Approval));
end;

function MakeNetworkCaps(const Profile: TPrinterProfile;
  const PortName: string): TPrinterDeviceCaps;
begin
  Result := Default(TPrinterDeviceCaps);
  Result.QueueName := Profile.QueueName;
  Result.HostName := Profile.Host;
  Result.DriverName := 'TSC TTP-384MT Windows Driver';
  Result.PortName := PortName;
  Result.Provider := 'WIN32_SPOOLER';
  Result.DriverVersion := '1';
  Result.IsLocalUsb := False;
  Result.DpiX := 300;
  Result.DpiY := 300;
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

procedure TPrinterPlatformTests.NetworkCapabilitiesRejectForeignPorts;
var
  P: TPrinterProfile;
  Caps: TPrinterDeviceCaps;
begin
  P := MakeNominalProfile;
  Caps := MakeNetworkCaps(P, 'IP_203.0.113.10');
  Assert.AreEqual('', NetworkCapabilitiesMismatchReason(Caps, P));
  Caps := MakeNetworkCaps(P, 'USB001');
  Assert.AreEqual('CONNECTION_TYPE_MISMATCH',
    NetworkCapabilitiesMismatchReason(Caps, P));
  Caps := MakeNetworkCaps(P, 'WSD-20301131');
  Assert.AreEqual('', NetworkCapabilitiesMismatchReason(Caps, P));
  Caps := MakeNetworkCaps(P, 'IP_203.0.113.10');
  Caps.DpiX := 203;
  Assert.AreEqual('RESOLUTION_MISMATCH',
    NetworkCapabilitiesMismatchReason(Caps, P));
  Caps := MakeNetworkCaps(P, 'IP_203.0.113.10');
  Caps.Monochrome := False;
  Assert.AreEqual('NOT_MONOCHROME', NetworkCapabilitiesMismatchReason(Caps, P));
  Caps := MakeNetworkCaps(P, 'IP_203.0.113.10');
  Caps.Provider := '';
  Assert.AreEqual('DRIVER_IDENTITY_INCOMPLETE',
    NetworkCapabilitiesMismatchReason(Caps, P));
end;

procedure TPrinterPlatformTests.NetworkPortConfigRefusals;
var
  Approval: TPrinterConnectionApproval;
  Config: TPrinterTcpIpPortConfig;
begin
  Approval := DefaultConnectionApproval;
  Approval.ConnectionType := pctDirectNetwork;
  Approval.ApprovedAddress := TestNetworkAddress;

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.IPAddress := TestNetworkAddress;
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppRaw;
  Assert.AreEqual('', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.HostName := TestNetworkAddress;
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppRaw;
  Assert.AreEqual('', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.IPAddress := '203.0.113.20';
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppRaw;
  Assert.AreEqual('PORT_ADDRESS_MISMATCH', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.IPAddress := TestNetworkAddress;
  Config.HostName := 'printer.lan';
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppRaw;
  Assert.AreEqual('PORT_ADDRESS_NOT_IPV4', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.HostName := 'printer.lan';
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppRaw;
  Assert.AreEqual('PORT_ADDRESS_NOT_IPV4', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.IPAddress := TestNetworkAddress;
  Config.PortNumber := 9101;
  Config.Protocol := pppRaw;
  Assert.AreEqual('PORT_NUMBER_MISMATCH', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.IPAddress := TestNetworkAddress;
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppLpr;
  Assert.AreEqual('PORT_PROTOCOL_MISMATCH', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppRaw;
  Assert.AreEqual('PORT_CONFIG_UNAVAILABLE', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := False;
  Assert.AreEqual('PORT_CONFIG_UNAVAILABLE', NetworkPortConfigMismatch(Config, Approval, 'IP_' + TestNetworkAddress));

  Config := Default(TPrinterTcpIpPortConfig);
  Assert.AreEqual('PORT_NOT_STANDARD_TCPIP', NetworkPortConfigMismatch(Config, Approval, 'WSD-20301131'));

  Config := Default(TPrinterTcpIpPortConfig);
  Config.StandardTcpIp := True;
  Config.Readable := True;
  Config.IPAddress := TestNetworkAddress;
  Config.PortNumber := ApprovedNetworkPortNumber;
  Config.Protocol := pppRaw;
  Assert.AreEqual('PORT_POOLED', NetworkPortConfigMismatch(Config, Approval,
    'IP_' + TestNetworkAddress + ',IP_203.0.113.11'));
end;

end.

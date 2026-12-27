unit RL.PrinterPlatform;

interface

uses
  System.SysUtils,
  RL.PrintBackend,
  RL.PrinterProfile;

type
  TWindowsPrinterStateFlag = (
    wpsOffline,
    wpsPaused,
    wpsError,
    wpsPaperOut,
    wpsRibbonOut,
    wpsHeadOpen,
    wpsBusy,
    wpsNotAvailable,
    wpsDisconnected,
    wpsSpoolerUnavailable
  );
  TWindowsPrinterStateFlags = set of TWindowsPrinterStateFlag;

  TPrinterQueueInfo = record
    QueueName, PortName, DriverName, Provider, HostName: string;
    IsLocal, IsUsbPort, IsDefault: Boolean;
    StateFlags: TWindowsPrinterStateFlags;
    NativeStatus: Cardinal;
  end;

  TPrinterQueueListResult = record
    Success: Boolean;
    ErrorCode: Cardinal;
    Detail: string;
    Queues: TArray<TPrinterQueueInfo>;
  end;

  TPrinterQueueStatus = record
    QuerySucceeded: Boolean;
    Found: Boolean;
    ErrorCode: Cardinal;
    StateFlags: TWindowsPrinterStateFlags;
    NativeStatus: Cardinal;
    Detail: string;
  end;

  TPrinterDeviceCaps = record
    QueueName, HostName, DriverName, PortName, Provider, DriverVersion: string;
    IsLocalUsb: Boolean;
    DpiX, DpiY: Integer;
    PhysicalWidthPx, PhysicalHeightPx: Integer;
    PrintableWidthPx, PrintableHeightPx: Integer;
    OffsetXPx, OffsetYPx: Integer;
    BitsPerPixel, ColorCount, MaxCopies: Integer;
    Monochrome, SupportsScaling, HasStretchDib: Boolean;
  end;

  TPrinterDeviceDiscovery = record
    Success: Boolean;
    ErrorCode: Cardinal;
    Detail: string;
    Caps: TPrinterDeviceCaps;
  end;

  TPrinterDevMode = record
    Built, DriverValidated: Boolean;
    Data: TBytes;
    EffectiveWidthUm, EffectiveHeightUm: Integer;
    PaperSize, Orientation, Copies, Scale, DpiX, DpiY, Color: Integer;
    // Page extents of a device context opened with this private DEVMODE. The
    // queue's default page can differ, so planning uses these.
    PagePhysicalWidthPx, PagePhysicalHeightPx: Integer;
    PagePrintableWidthPx, PagePrintableHeightPx: Integer;
    PageOffsetXPx, PageOffsetYPx: Integer;
    ErrorCode: Cardinal;
    Detail: string;
  end;

  TPrinterNativeResult = record
    Success: Boolean;
    ErrorCode: Cardinal;
    Detail: string;
  end;

  IWindowsPrintJobSession = interface
    ['{33E77A8A-2E20-4B5D-B3F8-4D7CB90E25A1}']
    function StartDocument(const CorrelationTag: string): TPrinterNativeResult;
    function StartPage: TPrinterNativeResult;
    function DrawBitmap(DestX, DestY, SourceLeft, SourceTop, SourceWidth,
      SourceHeight: Integer; const ProofBytes: TBytes): TPrinterNativeResult;
    function EndPage: TPrinterNativeResult;
    function EndDocument: TPrinterNativeResult;
    procedure AbortDocument;
    function JobID: Int64;
    function HandleOpen: Boolean;
  end;

  TPrinterJobOpenResult = record
    Success: Boolean;
    ErrorCode: Cardinal;
    Detail: string;
    Session: IWindowsPrintJobSession;
  end;

  TPrinterSpoolJobStatusFlag = (
    sjsPaused,
    sjsError,
    sjsDeleting,
    sjsSpooling,
    sjsPrinting,
    sjsPrinted,
    sjsOffline,
    sjsPaperOut,
    sjsUserIntervention,
    sjsBlocked,
    sjsRestart
  );
  TPrinterSpoolJobStatusFlags = set of TPrinterSpoolJobStatusFlag;

  TSpoolJob = record
    Found: Boolean;
    JobID: Int64;
    QueueName, DocumentName, Detail: string;
    StatusFlags: TPrinterSpoolJobStatusFlags;
    NativeStatus: Cardinal;
    TotalPages, PagesPrinted, Position: Integer;
    BytesTotal, BytesPrinted: Int64;
    SubmittedUtc: TDateTime;
  end;

  TPrinterSpoolQueryResult = record
    Success: Boolean;
    ErrorCode: Cardinal;
    Detail: string;
    Jobs: TArray<TSpoolJob>;
  end;

  TPrinterCancelNativeResult = record
    Requested, Accepted: Boolean;
    ErrorCode: Cardinal;
    Detail: string;
  end;

const
  // Approved Standard TCP/IP port settings for the direct-network connection
  // type (ADR-031): RAW protocol on port 9100, the TSC default. Any other
  // protocol or port number is refused; the approved address itself is bound
  // to the physical test session, never inferred from the port name.
  ApprovedNetworkPortNumber = 9100;
  ApprovedNetworkPortProtocolRawValue = 1;
  ApprovedNetworkPortProtocolLprValue = 2;

type
  TPrinterConnectionType = (pctUsb, pctDirectNetwork);

  TPrinterConnectionApproval = record
    ConnectionType: TPrinterConnectionType;
    ApprovedAddress: string;
  end;

  TPrinterPortProtocol = (pppUnknown, pppRaw, pppLpr);

  TPrinterTcpIpPortConfig = record
    StandardTcpIp: Boolean;
    Readable: Boolean;
    ErrorCode: Cardinal;
    IPAddress, HostName: string;
    PortNumber: Integer;
    Protocol: TPrinterPortProtocol;
    Detail: string;
  end;

  IWindowsPrintApi = interface
    ['{5A5D7B5E-8FB3-4F3D-9E3A-0E8F0A9C6A41}']
    function BackendAvailable: Boolean;
    function EnumerateQueues: TPrinterQueueListResult;
    function QueryQueueStatus(const QueueName: string): TPrinterQueueStatus;
    function QueryCapabilities(const QueueName: string): TPrinterDeviceDiscovery;
    function QueryTcpIpPort(const PortName: string): TPrinterTcpIpPortConfig;
    function BuildDevMode(const Profile: TPrinterProfile): TPrinterDevMode;
    function OpenJob(const Profile: TPrinterProfile;
      const DevMode: TPrinterDevMode): TPrinterJobOpenResult;
    function QueryJobs(const QueueName, CorrelationTag: string;
      JobID: Int64): TPrinterSpoolQueryResult;
    function CancelJob(const QueueName: string; JobID: Int64;
      const CorrelationTag: string): TPrinterCancelNativeResult;
  end;

function IsUsbPortName(const PortName: string): Boolean;
function QueueAvailabilityFromFlags(Flags: TWindowsPrinterStateFlags):
  TPrinterAvailability;
function ValidateQueueSelection(const Queue: TPrinterQueueInfo;
  const Profile: TPrinterProfile): string;
function DpiMatchesDotsPerMm(Dpi: Integer; DotsPerMm: Double): Boolean;
function CapabilitiesMismatchReason(const Caps: TPrinterDeviceCaps;
  const Profile: TPrinterProfile): string;
function DevModeMismatchReason(const DevMode: TPrinterDevMode;
  const Profile: TPrinterProfile; const Caps: TPrinterDeviceCaps): string;
// Queue capabilities with the page extents of the private per-job DEVMODE.
function CapsForJobPage(const Caps: TPrinterDeviceCaps;
  const DevMode: TPrinterDevMode): TPrinterDeviceCaps;
function NativeResultSuccess(const Detail: string = ''): TPrinterNativeResult;
function NativeResultFailure(ErrorCode: Cardinal; const Detail: string):
  TPrinterNativeResult;

function DefaultConnectionApproval: TPrinterConnectionApproval;
function NetworkApprovalReady(const Approval: TPrinterConnectionApproval): Boolean;
function IsValidIPv4Address(const Value: string): Boolean;
function ValidateNetworkQueueSelection(const Queue: TPrinterQueueInfo;
  const Profile: TPrinterProfile;
  const Approval: TPrinterConnectionApproval): string;
function NetworkCapabilitiesMismatchReason(const Caps: TPrinterDeviceCaps;
  const Profile: TPrinterProfile): string;
function NetworkPortConfigMismatch(const Config: TPrinterTcpIpPortConfig;
  const Approval: TPrinterConnectionApproval;
  const QueuePortName: string): string;

implementation

uses
  System.Math,
  System.StrUtils;

function IsUsbPortName(const PortName: string): Boolean;
begin
  Result := (Length(PortName) >= 4) and StartsText('USB', PortName) and
    (Pos('\', PortName) = 0) and (Pos(':', PortName) = 0);
end;

function QueueAvailabilityFromFlags(Flags: TWindowsPrinterStateFlags):
  TPrinterAvailability;
begin
  if wpsSpoolerUnavailable in Flags then Result := paSpoolerUnavailable
  else if wpsDisconnected in Flags then Result := paDisconnected
  else if wpsOffline in Flags then Result := paOffline
  else if wpsPaused in Flags then Result := paQueuePaused
  else if wpsPaperOut in Flags then Result := paPaperExhausted
  else if wpsRibbonOut in Flags then Result := paRibbonExhausted
  else if wpsHeadOpen in Flags then Result := paHeadOpen
  else if wpsBusy in Flags then Result := paBusy
  else if (wpsError in Flags) or (wpsNotAvailable in Flags) then Result := paDisconnected
  else Result := paAvailable;
end;

function ValidateQueueSelection(const Queue: TPrinterQueueInfo;
  const Profile: TPrinterProfile): string;
begin
  Result := '';
  if not SameText(Queue.QueueName, Profile.QueueName) then
    Result := 'QUEUE_MISMATCH'
  else if not Queue.IsLocal then
    Result := 'QUEUE_NOT_LOCAL'
  else if (not Queue.IsUsbPort) or (not IsUsbPortName(Queue.PortName)) then
    Result := 'QUEUE_NOT_USB'
  else if Queue.HostName = '' then
    Result := 'HOST_UNKNOWN'
  else if not SameText(Queue.HostName, Profile.Host) then
    Result := 'HOST_MISMATCH'
  else if (Queue.DriverName = '') or (Queue.Provider = '') or
          (Queue.PortName = '') then
    Result := 'DRIVER_IDENTITY_INCOMPLETE'
  else if Queue.StateFlags <> [] then
    Result := PrinterAvailabilityCode(QueueAvailabilityFromFlags(Queue.StateFlags));
end;

function DpiMatchesDotsPerMm(Dpi: Integer; DotsPerMm: Double): Boolean;
begin
  Result := (Dpi > 0) and (not IsNan(DotsPerMm)) and
    (Abs(Dpi - DotsPerMm * 25.4) <= 0.05);
end;

function CapabilitiesMismatchReason(const Caps: TPrinterDeviceCaps;
  const Profile: TPrinterProfile): string;
begin
  Result := '';
  if not SameText(Caps.QueueName, Profile.QueueName) then
    Result := 'QUEUE_MISMATCH'
  else if not SameText(Caps.HostName, Profile.Host) then
    Result := 'HOST_MISMATCH'
  else if not Caps.IsLocalUsb then
    Result := 'QUEUE_NOT_USB'
  else if (Caps.DriverName = '') or (Caps.PortName = '') or
          (Caps.Provider = '') or (Caps.DriverVersion = '') then
    Result := 'DRIVER_IDENTITY_INCOMPLETE'
  else if not IsUsbPortName(Caps.PortName) then
    Result := 'PORT_NOT_USB'
  else if not DpiMatchesDotsPerMm(Caps.DpiX, Profile.DotsPerMmX) or
          not DpiMatchesDotsPerMm(Caps.DpiY, Profile.DotsPerMmY) then
    Result := 'RESOLUTION_MISMATCH'
  else if not Caps.Monochrome or (Caps.BitsPerPixel <> 1) or
          (Caps.ColorCount <> 2) then
    Result := 'NOT_MONOCHROME'
  else if Caps.MaxCopies < 1 then
    Result := 'COPIES_UNSUPPORTED'
  else if (Caps.PhysicalWidthPx < 1) or (Caps.PhysicalHeightPx < 1) or
          (Caps.PrintableWidthPx < 1) or (Caps.PrintableHeightPx < 1) then
    Result := 'PHYSICAL_EXTENTS_INVALID'
  else if (Caps.OffsetXPx < 0) or (Caps.OffsetYPx < 0) or
          (Int64(Caps.OffsetXPx) + Caps.PrintableWidthPx > Caps.PhysicalWidthPx) or
          (Int64(Caps.OffsetYPx) + Caps.PrintableHeightPx > Caps.PhysicalHeightPx) then
    Result := 'PRINTABLE_AREA_INVALID'
  else if not Caps.HasStretchDib then
    Result := 'BITMAP_PATH_UNSUPPORTED';
end;

function DevModeMismatchReason(const DevMode: TPrinterDevMode;
  const Profile: TPrinterProfile; const Caps: TPrinterDeviceCaps): string;
begin
  Result := '';
  if not DevMode.Built then Result := 'NOT_BUILT'
  else if not DevMode.DriverValidated then Result := 'NOT_DRIVER_VALIDATED'
  else if (Length(DevMode.Data) < 156) or (DevMode.ErrorCode <> 0) then
    Result := 'DEVMODE_BUFFER_INVALID'
  else if (DevMode.EffectiveWidthUm <> Profile.WidthUm) or
          (DevMode.EffectiveHeightUm <> Profile.HeightUm) then
    Result := 'EFFECTIVE_PAPER_SIZE'
  else if not IsWindowsDevModeOrientationSupported(Profile.Orientation) then
    Result := 'ORIENTATION_UNSUPPORTED'
  // The proof raster is already turned to the profile's direction, so the
  // driver page must stay portrait or the slip would be turned twice.
  else if DevMode.Orientation <> 0 then
    Result := 'EFFECTIVE_ORIENTATION'
  else if DevMode.Copies <> 1 then
    Result := 'COPIES_NOT_ONE'
  else if DevMode.Scale <> 100 then
    Result := 'DRIVER_SCALING_ACTIVE'
  else if DevMode.Color <> 1 then
    Result := 'NOT_MONOCHROME'
  else if (DevMode.DpiX <> Caps.DpiX) or (DevMode.DpiY <> Caps.DpiY) then
    Result := 'EFFECTIVE_DPI_MISMATCH';
end;

function CapsForJobPage(const Caps: TPrinterDeviceCaps;
  const DevMode: TPrinterDevMode): TPrinterDeviceCaps;
begin
  Result := Caps;
  Result.PhysicalWidthPx := DevMode.PagePhysicalWidthPx;
  Result.PhysicalHeightPx := DevMode.PagePhysicalHeightPx;
  Result.PrintableWidthPx := DevMode.PagePrintableWidthPx;
  Result.PrintableHeightPx := DevMode.PagePrintableHeightPx;
  Result.OffsetXPx := DevMode.PageOffsetXPx;
  Result.OffsetYPx := DevMode.PageOffsetYPx;
end;

function NativeResultSuccess(const Detail: string): TPrinterNativeResult;
begin
  Result := Default(TPrinterNativeResult);
  Result.Success := True;
  Result.Detail := Detail;
end;

function NativeResultFailure(ErrorCode: Cardinal;
  const Detail: string): TPrinterNativeResult;
begin
  Result := Default(TPrinterNativeResult);
  Result.Success := False;
  Result.ErrorCode := ErrorCode;
  Result.Detail := Detail;
end;

function DefaultConnectionApproval: TPrinterConnectionApproval;
begin
  Result := Default(TPrinterConnectionApproval);
  Result.ConnectionType := pctUsb;
  Result.ApprovedAddress := '';
end;

function IsValidIPv4Address(const Value: string): Boolean;
var
  Parts: TArray<string>;
  Part: string;
  C: Char;
  Octet: Integer;
begin
  Result := False;
  if (Length(Value) < 7) or (Length(Value) > 15) then Exit;
  Parts := Value.Split(['.']);
  if Length(Parts) <> 4 then Exit;
  for Part in Parts do
  begin
    if (Part = '') or (Length(Part) > 3) then Exit;
    for C in Part do
      if not CharInSet(C, ['0'..'9']) then Exit;
    if (Length(Part) > 1) and (Part[1] = '0') then Exit;
    if not TryStrToInt(Part, Octet) or (Octet < 0) or (Octet > 255) then Exit;
  end;
  Result := True;
end;

function NetworkApprovalReady(const Approval: TPrinterConnectionApproval): Boolean;
begin
  Result := (Approval.ConnectionType = pctDirectNetwork) and
    IsValidIPv4Address(Approval.ApprovedAddress);
end;

function ValidateNetworkQueueSelection(const Queue: TPrinterQueueInfo;
  const Profile: TPrinterProfile;
  const Approval: TPrinterConnectionApproval): string;
begin
  Result := '';
  // A shared \\server\printer connection or any non-local queue is foreign
  // regardless of its name; check this before the approved-name match so a
  // shared connection can never pass as the approved local queue.
  if (not Queue.IsLocal) or StartsText('\\', Queue.QueueName) then
    Result := 'QUEUE_NOT_LOCAL'
  else if not SameText(Queue.QueueName, Profile.QueueName) then
    Result := 'QUEUE_MISMATCH'
  else if Queue.HostName = '' then
    Result := 'HOST_UNKNOWN'
  else if not SameText(Queue.HostName, Profile.Host) then
    Result := 'HOST_MISMATCH'
  else if (Queue.DriverName = '') or (Queue.Provider = '') or
          (Queue.PortName = '') then
    Result := 'DRIVER_IDENTITY_INCOMPLETE'
  else if IsUsbPortName(Queue.PortName) then
    Result := 'CONNECTION_TYPE_MISMATCH'
  else if Pos(',', Queue.PortName) > 0 then
    Result := 'PORT_POOLED'
  else if Queue.StateFlags <> [] then
    Result := PrinterAvailabilityCode(QueueAvailabilityFromFlags(Queue.StateFlags));
end;

function NetworkCapabilitiesMismatchReason(const Caps: TPrinterDeviceCaps;
  const Profile: TPrinterProfile): string;
begin
  Result := '';
  if not SameText(Caps.QueueName, Profile.QueueName) then
    Result := 'QUEUE_MISMATCH'
  else if not SameText(Caps.HostName, Profile.Host) then
    Result := 'HOST_MISMATCH'
  else if Caps.IsLocalUsb then
    Result := 'CONNECTION_TYPE_MISMATCH'
  else if (Caps.DriverName = '') or (Caps.PortName = '') or
          (Caps.Provider = '') or (Caps.DriverVersion = '') then
    Result := 'DRIVER_IDENTITY_INCOMPLETE'
  else if IsUsbPortName(Caps.PortName) then
    Result := 'CONNECTION_TYPE_MISMATCH'
  else if not DpiMatchesDotsPerMm(Caps.DpiX, Profile.DotsPerMmX) or
          not DpiMatchesDotsPerMm(Caps.DpiY, Profile.DotsPerMmY) then
    Result := 'RESOLUTION_MISMATCH'
  else if not Caps.Monochrome or (Caps.BitsPerPixel <> 1) or
          (Caps.ColorCount <> 2) then
    Result := 'NOT_MONOCHROME'
  else if Caps.MaxCopies < 1 then
    Result := 'COPIES_UNSUPPORTED'
  else if (Caps.PhysicalWidthPx < 1) or (Caps.PhysicalHeightPx < 1) or
          (Caps.PrintableWidthPx < 1) or (Caps.PrintableHeightPx < 1) then
    Result := 'PHYSICAL_EXTENTS_INVALID'
  else if (Caps.OffsetXPx < 0) or (Caps.OffsetYPx < 0) or
          (Int64(Caps.OffsetXPx) + Caps.PrintableWidthPx > Caps.PhysicalWidthPx) or
          (Int64(Caps.OffsetYPx) + Caps.PrintableHeightPx > Caps.PhysicalHeightPx) then
    Result := 'PRINTABLE_AREA_INVALID'
  else if not Caps.HasStretchDib then
    Result := 'BITMAP_PATH_UNSUPPORTED';
end;

function NetworkPortConfigMismatch(const Config: TPrinterTcpIpPortConfig;
  const Approval: TPrinterConnectionApproval;
  const QueuePortName: string): string;
var
  AddressText: string;
begin
  Result := '';
  if Pos(',', QueuePortName) > 0 then
    Result := 'PORT_POOLED'
  else if not Config.StandardTcpIp then
    Result := 'PORT_NOT_STANDARD_TCPIP'
  else if not Config.Readable then
    Result := 'PORT_CONFIG_UNAVAILABLE'
  else if Config.Protocol <> pppRaw then
    Result := 'PORT_PROTOCOL_MISMATCH'
  else if Config.PortNumber <> ApprovedNetworkPortNumber then
    Result := 'PORT_NUMBER_MISMATCH'
  else if (Config.IPAddress = '') and (Config.HostName = '') then
    Result := 'PORT_CONFIG_UNAVAILABLE'
  else if (Config.IPAddress <> '') and (not IsValidIPv4Address(Config.IPAddress)) then
    Result := 'PORT_ADDRESS_NOT_IPV4'
  else if (Config.HostName <> '') and (not IsValidIPv4Address(Config.HostName)) then
    Result := 'PORT_ADDRESS_NOT_IPV4'
  else
  begin
    AddressText := Config.IPAddress;
    if AddressText = '' then AddressText := Config.HostName;
    if not SameText(AddressText, Approval.ApprovedAddress) then
      Result := 'PORT_ADDRESS_MISMATCH'
    else if (Config.HostName <> '') and
            (not SameText(Config.HostName, Approval.ApprovedAddress)) then
      Result := 'PORT_ADDRESS_MISMATCH';
  end;
end;

end.

unit RL.WindowsPrintApi;

interface

uses
  System.SysUtils,
  RL.PrinterProfile,
  RL.PrinterPlatform;

type
  TWin32PrintApi = class(TInterfacedObject, IWindowsPrintApi)
  public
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

implementation

uses
  System.Math,
  Winapi.Windows;

const
  PrinterEnumLocalConnections = 2 or 4;
  PrinterInfoLevel2 = 2;
  PrinterAttributeLocal = $00000040;
  PrinterStatusPaused = $00000001;
  PrinterStatusError = $00000002;
  PrinterStatusPaperOut = $00000010;
  PrinterStatusPaperProblem = $00000040;
  PrinterStatusOffline = $00000080;
  PrinterStatusBusy = $00000200;
  PrinterStatusPrinting = $00000400;
  PrinterStatusNotAvailable = $00001000;
  PrinterStatusProcessing = $00004000;
  PrinterStatusInitializing = $00008000;
  PrinterStatusWarmingUp = $00010000;
  PrinterStatusUserIntervention = $00100000;
  PrinterStatusDoorOpen = $00400000;
  PrinterStatusServerUnknown = $00800000;
  JobStatusPaused = $00000001;
  JobStatusError = $00000002;
  JobStatusDeleting = $00000004;
  JobStatusSpooling = $00000008;
  JobStatusPrinting = $00000010;
  JobStatusOffline = $00000020;
  JobStatusPaperOut = $00000040;
  JobStatusPrinted = $00000080;
  JobStatusDeleted = $00000100;
  JobStatusBlockedDevq = $00000200;
  JobStatusUserIntervention = $00000400;
  JobStatusRestart = $00000800;
  JobControlCancel = 4;
  CapDriverVersion = 0;
  CapHorzRes = 8;
  CapVertRes = 10;
  CapBitsPixel = 12;
  CapNumColors = 24;
  CapRasterCaps = 38;
  CapLogPixelsX = 88;
  CapLogPixelsY = 90;
  CapPhysicalWidth = 110;
  CapPhysicalHeight = 111;
  CapPhysicalOffsetX = 112;
  CapPhysicalOffsetY = 113;
  RcStretchBlt = $00000800;
  RcStretchDib = $00002000;
  DeviceCapCopies = 18;
  DmOrientation = $00000001;
  DmPaperSize = $00000002;
  DmPaperLength = $00000004;
  DmPaperWidth = $00000008;
  DmScale = $00000010;
  DmCopies = $00000100;
  DmColor = $00000800;
  DmDuplex = $00001000;
  DmInBuffer = $00000008;
  DmOutBuffer = $00000002;
  DmColorMonochrome = 1;
  DmDupSimplex = 1;
  ColorOnColor = 3;
  DibRgbColors = 0;
  SrcCopyRop = $00CC0020;
  ErrorInvalidPrinterName = 1801;
  MaxSpoolBufferBytes = 8 * 1024 * 1024;
  MaxJobsReturned = 64;

type
  PWinPrinterInfo2W = ^TWinPrinterInfo2W;
  TWinPrinterInfo2W = record
    pServerName, pPrinterName, pShareName, pPortName, pDriverName,
    pComment, pLocation: PWideChar;
    pDevMode: Pointer;
    pSepFile, pPrintProcessor, pDatatype, pParameters: PWideChar;
    pSecurityDescriptor: Pointer;
    Attributes, Priority, DefaultPriority, StartTime, UntilTime, Status,
    cJobs, AveragePpm: Cardinal;
  end;

  TWinSystemTime = record
    Year, Month, DayOfWeek, Day, Hour, Minute, Second, Milliseconds: Word;
  end;

  PWinJobInfo1W = ^TWinJobInfo1W;
  TWinJobInfo1W = record
    JobId: Cardinal;
    pPrinterName, pMachineName, pUserName, pDocument, pDatatype,
    pStatus: PWideChar;
    Status, Priority, Position, TotalPages, PagesPrinted: Cardinal;
    Submitted: TWinSystemTime;
  end;

  TWinPoint = record
    X, Y: LongInt;
  end;

  TWinDevModeFields = record
    case Integer of
      0: (Orientation, PaperSize, PaperLength, PaperWidth, Scale, Copies,
          DefaultSource, PrintQuality: SmallInt);
      1: (Position: TWinPoint; DisplayOrientation, DisplayFixedOutput: DWORD);
  end;

  TWinDevModeW = record
    DeviceName: array[0..31] of WideChar;
    SpecVersion, DriverVersion, Size, DriverExtra: Word;
    Fields: DWORD;
    ModeFields: TWinDevModeFields;
    Color, Duplex, YResolution, TTOption, Collate: SmallInt;
    FormName: array[0..31] of WideChar;
    LogPixels: Word;
    BitsPerPel, PelsWidth, PelsHeight: DWORD;
    DisplayFlagsOrNup: DWORD;
    DisplayFrequency, IcmMethod, IcmIntent, MediaType, DitherType,
    Reserved1, Reserved2, PanningWidth, PanningHeight: DWORD;
  end;
  PWinDevModeW = ^TWinDevModeW;

  TWinDocInfoW = record
    cbSize: Integer;
    lpszDocName, lpszOutput, lpszDatatype: PWideChar;
    fwType: DWORD;
  end;

  TWinQueueRead = record
    Success: Boolean;
    ErrorCode: Cardinal;
    Detail: string;
    DriverName, PortName, ServerName: string;
    Attributes, Status: Cardinal;
    Flags: TWindowsPrinterStateFlags;
    IsLocal: Boolean;
  end;

  TWinPrintJobSession = class(TInterfacedObject, IWindowsPrintJobSession)
  private
    FDC: HDC;
    FJobID: Int64;
    FDocumentStarted, FDocumentEnded, FAborted: Boolean;
  public
    constructor Create(DC: HDC);
    destructor Destroy; override;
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

function OpenPrinterW(pPrinterName: PWideChar; var hPrinter: THandle;
  pDefault: Pointer): BOOL; stdcall; external 'winspool.drv' name 'OpenPrinterW';
function ClosePrinter(hPrinter: THandle): BOOL; stdcall;
  external 'winspool.drv' name 'ClosePrinter';
function EnumPrintersW(Flags: DWORD; Name: PWideChar; Level: DWORD;
  pPrinterEnum: PByte; cbBuf: DWORD; var pcbNeeded, pcReturned: DWORD): BOOL;
  stdcall; external 'winspool.drv' name 'EnumPrintersW';
function GetPrinterW(hPrinter: THandle; Level: DWORD; pPrinterEnum: PByte;
  cbBuf: DWORD; var pcbNeeded: DWORD): BOOL; stdcall;
  external 'winspool.drv' name 'GetPrinterW';
function DocumentPropertiesW(hWnd: HWND; hPrinter: THandle;
  pDeviceName: PWideChar; pDevModeOutput, pDevModeInput: Pointer;
  fMode: DWORD): LongInt; stdcall;
  external 'winspool.drv' name 'DocumentPropertiesW';
function DeviceCapabilitiesW(pDevice, pPort: PWideChar;
  fwCapability: Word; pOutput: PWideChar; pDevMode: Pointer): Integer;
  stdcall; external 'winspool.drv' name 'DeviceCapabilitiesW';
function EnumJobsW(hPrinter: THandle; FirstJob, NoJobs, Level: DWORD;
  pJob: PByte; cbBuf: DWORD; var pcbNeeded, pcReturned: DWORD): BOOL;
  stdcall; external 'winspool.drv' name 'EnumJobsW';
function GetJobW(hPrinter: THandle; JobId, Level: DWORD; pJob: PByte;
  cbBuf: DWORD; var pcbNeeded: DWORD): BOOL; stdcall;
  external 'winspool.drv' name 'GetJobW';
function SetJobW(hPrinter: THandle; JobId, Level: DWORD; pJob: Pointer;
  Command: DWORD): BOOL; stdcall;
  external 'winspool.drv' name 'SetJobW';
function WinStartDocW(hdc: HDC; const lpdi: TWinDocInfoW): Integer; stdcall;
  external 'gdi32.dll' name 'StartDocW';
function WinCreateDCW(lpszDriver, lpszDevice, lpszOutput: PWideChar;
  pDevMode: Pointer): HDC; stdcall; external 'gdi32.dll' name 'CreateDCW';
function WinDeleteDC(hdc: HDC): BOOL; stdcall;
  external 'gdi32.dll' name 'DeleteDC';
function WinGetDeviceCaps(hdc: HDC; Index: Integer): Integer; stdcall;
  external 'gdi32.dll' name 'GetDeviceCaps';
function WinStartPage(hdc: HDC): Integer; stdcall;
  external 'gdi32.dll' name 'StartPage';
function WinEndPage(hdc: HDC): Integer; stdcall;
  external 'gdi32.dll' name 'EndPage';
function WinEndDoc(hdc: HDC): Integer; stdcall;
  external 'gdi32.dll' name 'EndDoc';
function WinAbortDoc(hdc: HDC): Integer; stdcall;
  external 'gdi32.dll' name 'AbortDoc';
function WinStretchDIBits(hdc: HDC; xDest, yDest, wDest, hDest,
  xSrc, ySrc, wSrc, hSrc: Integer; lpBits, lpbmi: Pointer;
  iUsage: UINT; dwRop: DWORD): Integer; stdcall;
  external 'gdi32.dll' name 'StretchDIBits';
function WinSetStretchBltMode(hdc: HDC; Mode: Integer): Integer; stdcall;
  external 'gdi32.dll' name 'SetStretchBltMode';

function SafeString(P: PWideChar): string;
var
  Len: Integer;
  Q: PWideChar;
begin
  if P = nil then Exit('');
  Q := P;
  Len := 0;
  while Q^ <> #0 do
  begin
    Inc(Q);
    Inc(Len);
  end;
  SetString(Result, P, Len);
end;

function LocalComputerName: string;
var
  Buffer: array[0..255] of WideChar;
  Size: DWORD;
begin
  Size := Length(Buffer);
  if GetComputerNameW(PWideChar(@Buffer[0]), Size) then
    Result := SafeString(@Buffer[0])
  else
    Result := '';
end;

function FlagsFromPrinterStatus(Status: Cardinal): TWindowsPrinterStateFlags;
begin
  Result := [];
  if (Status and PrinterStatusPaused) <> 0 then Include(Result, wpsPaused);
  if (Status and (PrinterStatusError or PrinterStatusPaperProblem)) <> 0 then
    Include(Result, wpsError);
  if (Status and PrinterStatusPaperOut) <> 0 then Include(Result, wpsPaperOut);
  if (Status and PrinterStatusOffline) <> 0 then Include(Result, wpsOffline);
  if (Status and (PrinterStatusBusy or PrinterStatusPrinting or
    PrinterStatusProcessing or PrinterStatusInitializing or
    PrinterStatusWarmingUp)) <> 0 then Include(Result, wpsBusy);
  if (Status and PrinterStatusNotAvailable) <> 0 then
    Include(Result, wpsNotAvailable);
  if (Status and PrinterStatusServerUnknown) <> 0 then
    Include(Result, wpsSpoolerUnavailable);
  if (Status and PrinterStatusDoorOpen) <> 0 then Include(Result, wpsHeadOpen);
  if (Status and PrinterStatusUserIntervention) <> 0 then Include(Result, wpsError);
end;

function FlagsFromJobStatus(Status: Cardinal): TPrinterSpoolJobStatusFlags;
begin
  Result := [];
  if (Status and JobStatusPaused) <> 0 then Include(Result, sjsPaused);
  if (Status and JobStatusError) <> 0 then Include(Result, sjsError);
  if (Status and (JobStatusDeleting or JobStatusDeleted)) <> 0 then
    Include(Result, sjsDeleting);
  if (Status and JobStatusSpooling) <> 0 then Include(Result, sjsSpooling);
  if (Status and JobStatusPrinting) <> 0 then Include(Result, sjsPrinting);
  if (Status and JobStatusPrinted) <> 0 then Include(Result, sjsPrinted);
  if (Status and JobStatusOffline) <> 0 then Include(Result, sjsOffline);
  if (Status and JobStatusPaperOut) <> 0 then Include(Result, sjsPaperOut);
  if (Status and JobStatusUserIntervention) <> 0 then
    Include(Result, sjsUserIntervention);
  if (Status and JobStatusBlockedDevq) <> 0 then Include(Result, sjsBlocked);
  if (Status and JobStatusRestart) <> 0 then Include(Result, sjsRestart);
end;

function ReadQueueDetails(PrinterHandle: THandle): TWinQueueRead;
var
  Needed, Capacity: Cardinal;
  Buffer: TBytes;
  Info: PWinPrinterInfo2W;
  Attempts: Integer;
begin
  Result := Default(TWinQueueRead);
  Needed := 0;
  if not GetPrinterW(PrinterHandle, PrinterInfoLevel2, nil, 0, Needed) then
  begin
    Result.ErrorCode := GetLastError;
    if (Result.ErrorCode <> 122) or (Needed = 0) or
       (Needed > DWORD(MaxSpoolBufferBytes)) then
    begin
      Result.Detail := 'GetPrinter failed for printer level 2 metadata.';
      Exit;
    end;
  end;
  if Needed = 0 then Needed := SizeOf(TWinPrinterInfo2W);
  for Attempts := 0 to 2 do
  begin
    Capacity := Needed;
    SetLength(Buffer, Integer(Capacity));
    if GetPrinterW(PrinterHandle, PrinterInfoLevel2, @Buffer[0], Capacity, Needed) then
    begin
      Info := PWinPrinterInfo2W(@Buffer[0]);
      Result.DriverName := SafeString(Info^.pDriverName);
      Result.PortName := SafeString(Info^.pPortName);
      Result.ServerName := SafeString(Info^.pServerName);
      Result.Attributes := Info^.Attributes;
      Result.Status := Info^.Status;
      Result.Flags := FlagsFromPrinterStatus(Info^.Status);
      Result.IsLocal := (Result.ServerName = '') or
        ((Result.Attributes and PrinterAttributeLocal) <> 0);
      Result.Success := True;
      Result.ErrorCode := 0;
      Exit;
    end;
    Result.ErrorCode := GetLastError;
    if (Result.ErrorCode = 122) and (Needed <= DWORD(MaxSpoolBufferBytes)) then
      Continue;
    Result.Detail := 'GetPrinter failed for printer level 2 metadata.';
    Exit;
  end;
  Result.Detail := 'GetPrinter buffer did not settle within the supported bound.';
end;

function OpenQueue(const QueueName: string; out Handle: THandle;
  out ErrorCode: Cardinal): Boolean;
begin
  Handle := 0;
  ErrorCode := 0;
  if not OpenPrinterW(PWideChar(QueueName), Handle, nil) then
  begin
    ErrorCode := GetLastError;
    Handle := 0;
    Exit(False);
  end;
  Result := Handle <> 0;
end;

function TWin32PrintApi.BackendAvailable: Boolean;
var
  Handle: THandle;
begin
  Handle := 0;
  Result := OpenPrinterW(nil, Handle, nil) and (Handle <> 0);
  if Handle <> 0 then ClosePrinter(Handle);
end;

function TWin32PrintApi.EnumerateQueues: TPrinterQueueListResult;
var
  Needed, Returned, Capacity: Cardinal;
  Buffer: TBytes;
  I: Integer;
  Info: PWinPrinterInfo2W;
  Queue: TPrinterQueueInfo;
  Host: string;
begin
  Result := Default(TPrinterQueueListResult);
  Host := LocalComputerName;
  Needed := 0;
  Returned := 0;
  if not EnumPrintersW(PrinterEnumLocalConnections, nil, PrinterInfoLevel2,
    nil, 0, Needed, Returned) then
  begin
    if (GetLastError <> 122) or (Needed = 0) then
    begin
      Result.ErrorCode := GetLastError;
      Result.Detail := 'EnumPrinters failed before allocating a bounded buffer.';
      Exit;
    end;
  end;
  if Needed = 0 then
  begin
    Result.Success := True;
    Exit;
  end;
  repeat
    if Needed > DWORD(MaxSpoolBufferBytes) then
    begin
      Result.ErrorCode := 122;
      Result.Detail := 'EnumPrinters buffer exceeded the supported bound.';
      Exit;
    end;
    Capacity := Needed;
    SetLength(Buffer, Integer(Capacity));
    if EnumPrintersW(PrinterEnumLocalConnections, nil, PrinterInfoLevel2,
      @Buffer[0], Capacity, Needed, Returned) then
    begin
      SetLength(Result.Queues, Integer(Returned));
      for I := 0 to Integer(Returned) - 1 do
      begin
        Info := PWinPrinterInfo2W(NativeUInt(@Buffer[0]) + NativeUInt(I) * SizeOf(TWinPrinterInfo2W));
        Queue := Default(TPrinterQueueInfo);
        Queue.QueueName := SafeString(Info^.pPrinterName);
        Queue.PortName := SafeString(Info^.pPortName);
        Queue.DriverName := SafeString(Info^.pDriverName);
        Queue.Provider := 'WIN32_SPOOLER';
        Queue.StateFlags := FlagsFromPrinterStatus(Info^.Status);
        Queue.NativeStatus := Info^.Status;
        Queue.IsLocal := (SafeString(Info^.pServerName) = '') or
          ((Info^.Attributes and PrinterAttributeLocal) <> 0);
        if Queue.IsLocal then Queue.HostName := Host
        else Queue.HostName := SafeString(Info^.pServerName);
        Queue.IsUsbPort := Queue.IsLocal and IsUsbPortName(Queue.PortName);
        Queue.IsDefault := (Info^.Attributes and $00000004) <> 0;
        Result.Queues[I] := Queue;
      end;
      Result.Success := True;
      Exit;
    end;
    if GetLastError <> 122 then
    begin
      Result.ErrorCode := GetLastError;
      Result.Detail := 'EnumPrinters failed while reading printer metadata.';
      Exit;
    end;
  until False;
end;

function TWin32PrintApi.QueryQueueStatus(const QueueName: string):
  TPrinterQueueStatus;
var
  Handle: THandle;
  ErrorCode: Cardinal;
  Read: TWinQueueRead;
begin
  Result := Default(TPrinterQueueStatus);
  if not OpenQueue(QueueName, Handle, ErrorCode) then
  begin
    Result.ErrorCode := ErrorCode;
    if ErrorCode = ErrorInvalidPrinterName then
    begin
      Result.QuerySucceeded := True;
      Result.Found := False;
      Result.Detail := 'The queue was not found on the spooler.';
    end
    else
    begin
      Result.QuerySucceeded := False;
      Result.Detail := 'OpenPrinter failed while querying queue status.';
    end;
    Exit;
  end;
  try
    Read := ReadQueueDetails(Handle);
    if not Read.Success then
    begin
      Result.QuerySucceeded := False;
      Result.ErrorCode := Read.ErrorCode;
      Result.Detail := Read.Detail;
      Exit;
    end;
    Result.QuerySucceeded := True;
    Result.Found := True;
    Result.NativeStatus := Read.Status;
    Result.StateFlags := Read.Flags;
    Result.Detail := 'Queue status read from the Windows spooler.';
  finally
    ClosePrinter(Handle);
  end;
end;

function TWin32PrintApi.QueryCapabilities(const QueueName: string):
  TPrinterDeviceDiscovery;
var
  Handle: THandle;
  ErrorCode: Cardinal;
  Read: TWinQueueRead;
  DC: HDC;
  Bits, Colors, RasterCaps: Integer;
  Driver, Port: string;
begin
  Result := Default(TPrinterDeviceDiscovery);
  if not OpenQueue(QueueName, Handle, ErrorCode) then
  begin
    Result.ErrorCode := ErrorCode;
    Result.Detail := 'OpenPrinter failed while discovering queue capabilities.';
    Exit;
  end;
  try
    Read := ReadQueueDetails(Handle);
    if not Read.Success then
    begin
      Result.ErrorCode := Read.ErrorCode;
      Result.Detail := Read.Detail;
      Exit;
    end;
    Driver := Read.DriverName;
    Port := Read.PortName;
    DC := WinCreateDCW(PWideChar(Driver), PWideChar(QueueName), PWideChar(Port), nil);
    if DC = 0 then
    begin
      Result.ErrorCode := GetLastError;
      Result.Detail := 'CreateDC failed for the approved queue.';
      Exit;
    end;
    try
      Result.Caps.QueueName := QueueName;
      if Read.IsLocal then Result.Caps.HostName := LocalComputerName
      else Result.Caps.HostName := Read.ServerName;
      Result.Caps.DriverName := Driver;
      Result.Caps.PortName := Port;
      Result.Caps.Provider := 'WIN32_SPOOLER';
      Result.Caps.DriverVersion := IntToStr(WinGetDeviceCaps(DC, CapDriverVersion));
      Result.Caps.IsLocalUsb := Read.IsLocal and IsUsbPortName(Port);
      Result.Caps.DpiX := WinGetDeviceCaps(DC, CapLogPixelsX);
      Result.Caps.DpiY := WinGetDeviceCaps(DC, CapLogPixelsY);
      Result.Caps.PhysicalWidthPx := WinGetDeviceCaps(DC, CapPhysicalWidth);
      Result.Caps.PhysicalHeightPx := WinGetDeviceCaps(DC, CapPhysicalHeight);
      Result.Caps.PrintableWidthPx := WinGetDeviceCaps(DC, CapHorzRes);
      Result.Caps.PrintableHeightPx := WinGetDeviceCaps(DC, CapVertRes);
      Result.Caps.OffsetXPx := WinGetDeviceCaps(DC, CapPhysicalOffsetX);
      Result.Caps.OffsetYPx := WinGetDeviceCaps(DC, CapPhysicalOffsetY);
      Bits := WinGetDeviceCaps(DC, CapBitsPixel);
      Colors := WinGetDeviceCaps(DC, CapNumColors);
      Result.Caps.BitsPerPixel := Bits;
      if Bits = 1 then Colors := 2;
      Result.Caps.ColorCount := Colors;
      Result.Caps.Monochrome := (Bits = 1) and (Colors = 2);
      Result.Caps.MaxCopies := DeviceCapabilitiesW(PWideChar(QueueName),
        PWideChar(Port), DeviceCapCopies, nil, nil);
      if Result.Caps.MaxCopies < 1 then Result.Caps.MaxCopies := 1;
      RasterCaps := WinGetDeviceCaps(DC, CapRasterCaps);
      Result.Caps.SupportsScaling := (RasterCaps and RcStretchBlt) <> 0;
      Result.Caps.HasStretchDib := (RasterCaps and RcStretchDib) <> 0;
      Result.Success := True;
      Result.Detail := 'Device capabilities read through an isolated queue DC.';
    finally
      WinDeleteDC(DC);
    end;
  finally
    ClosePrinter(Handle);
  end;
end;

function TWin32PrintApi.QueryTcpIpPort(
  const PortName: string): TPrinterTcpIpPortConfig;
const
  TcpIpPortsKey =
    'SYSTEM\CurrentControlSet\Control\Print\Monitors\Standard TCP/IP Port\Ports\';
var
  Key: HKEY;
  Status: LongInt;
  ValueType: DWORD;
  DataSize: DWORD;
  Number: DWORD;
  Text: array[0..255] of WideChar;
begin
  Result := Default(TPrinterTcpIpPortConfig);
  if Trim(PortName) = '' then
  begin
    Result.Detail := 'The queue port name is empty.';
    Exit;
  end;
  // Read-only inspection of the port's actual configuration. The port name is
  // never treated as proof; only these stored values are.
  Status := RegOpenKeyExW(HKEY_LOCAL_MACHINE,
    PWideChar(TcpIpPortsKey + PortName), 0, KEY_READ, Key);
  if Status <> ERROR_SUCCESS then
  begin
    Result.ErrorCode := Cardinal(Status);
    Result.Detail := 'The port is not registered under the Standard TCP/IP Port monitor.';
    Exit;
  end;
  Result.StandardTcpIp := True;
  try
    FillChar(Text, SizeOf(Text), 0);
    ValueType := 0;
    DataSize := SizeOf(Text);
    Status := RegQueryValueExW(Key, 'IPAddress', nil, @ValueType,
      PByte(@Text[0]), @DataSize);
    if (Status <> ERROR_SUCCESS) or (ValueType <> REG_SZ) or
       (DataSize > SizeOf(Text)) then
    begin
      Result.ErrorCode := Cardinal(Status);
      Result.Detail := 'The Standard TCP/IP port does not expose a readable IPAddress value.';
      Exit;
    end;
    Result.IPAddress := SafeString(@Text[0]);
    FillChar(Text, SizeOf(Text), 0);
    ValueType := 0;
    DataSize := SizeOf(Text);
    Status := RegQueryValueExW(Key, 'HostName', nil, @ValueType,
      PByte(@Text[0]), @DataSize);
    if (Status <> ERROR_SUCCESS) or (ValueType <> REG_SZ) or
       (DataSize > SizeOf(Text)) then
    begin
      Result.ErrorCode := Cardinal(Status);
      Result.Detail := 'The Standard TCP/IP port does not expose a readable HostName value.';
      Exit;
    end;
    Result.HostName := SafeString(@Text[0]);
    ValueType := 0;
    DataSize := SizeOf(Number);
    Number := 0;
    Status := RegQueryValueExW(Key, 'PortNumber', nil, @ValueType,
      PByte(@Number), @DataSize);
    if (Status <> ERROR_SUCCESS) or (ValueType <> REG_DWORD) or
       (DataSize <> SizeOf(Number)) then
    begin
      Result.ErrorCode := Cardinal(Status);
      Result.Detail := 'The Standard TCP/IP port does not expose a readable PortNumber value.';
      Exit;
    end;
    Result.PortNumber := Integer(Number);
    ValueType := 0;
    DataSize := SizeOf(Number);
    Number := 0;
    Status := RegQueryValueExW(Key, 'Protocol', nil, @ValueType,
      PByte(@Number), @DataSize);
    if (Status <> ERROR_SUCCESS) or (ValueType <> REG_DWORD) or
       (DataSize <> SizeOf(Number)) then
    begin
      Result.ErrorCode := Cardinal(Status);
      Result.Detail := 'The Standard TCP/IP port does not expose a readable Protocol value.';
      Exit;
    end;
    if Number = ApprovedNetworkPortProtocolRawValue then Result.Protocol := pppRaw
    else if Number = ApprovedNetworkPortProtocolLprValue then Result.Protocol := pppLpr
    else Result.Protocol := pppUnknown;
    Result.Readable := True;
    Result.ErrorCode := 0;
    Result.Detail := 'Read-only Standard TCP/IP port configuration.';
  finally
    RegCloseKey(Key);
  end;
end;

function TWin32PrintApi.BuildDevMode(const Profile: TPrinterProfile):
  TPrinterDevMode;
var
  Handle: THandle;
  ErrorCode: Cardinal;
  Read: TWinQueueRead;
  Size, Status: LongInt;
  InputBuffer, OutputBuffer: Pointer;
  Input, OutputMode: PWinDevModeW;
  Fields: DWORD;
  DC: HDC;
  EffectiveOrientation: Integer;
begin
  Result := Default(TPrinterDevMode);
  InputBuffer := nil;
  OutputBuffer := nil;
  DC := 0;
  if not IsWindowsDevModeOrientationSupported(Profile.Orientation) then
  begin
    Result.Detail := 'ORIENTATION_UNSUPPORTED';
    Exit;
  end;
  if not OpenQueue(Profile.QueueName, Handle, ErrorCode) then
  begin
    Result.ErrorCode := ErrorCode;
    Result.Detail := 'OpenPrinter failed while building private DEVMODE.';
    Exit;
  end;
  try
    Read := ReadQueueDetails(Handle);
    if not Read.Success then
    begin
      Result.ErrorCode := Read.ErrorCode;
      Result.Detail := Read.Detail;
      Exit;
    end;
    Size := DocumentPropertiesW(0, Handle, PWideChar(Profile.QueueName), nil,
      nil, 0);
    if (Size <= 0) or (Size > 65536) then
    begin
      Result.ErrorCode := Cardinal(Max(Size, 0));
      Result.Detail := 'DocumentProperties did not return a bounded private DEVMODE size.';
      Exit;
    end;
    GetMem(InputBuffer, Size);
    GetMem(OutputBuffer, Size);
    FillChar(InputBuffer^, Size, 0);
    FillChar(OutputBuffer^, Size, 0);
    Input := PWinDevModeW(InputBuffer);
    OutputMode := PWinDevModeW(OutputBuffer);
    Status := DocumentPropertiesW(0, Handle, PWideChar(Profile.QueueName),
      InputBuffer, nil, DmOutBuffer);
    if Status < 0 then
    begin
      Result.ErrorCode := Cardinal(Abs(Status));
      Result.Detail := 'DocumentProperties failed to produce the driver default DEVMODE.';
      Exit;
    end;
    Fields := DmOrientation or DmPaperSize or DmPaperLength or DmPaperWidth or
      DmScale or DmCopies or DmColor or DmDuplex;
    Input^.Fields := Input^.Fields or Fields;
    // Always portrait: the proof raster is already turned for the profile.
    Input^.ModeFields.Orientation := 1;
    Input^.ModeFields.PaperSize := 0;
    Input^.ModeFields.PaperLength := SmallInt(Max(1, Profile.HeightUm div 100));
    Input^.ModeFields.PaperWidth := SmallInt(Max(1, Profile.WidthUm div 100));
    Input^.ModeFields.Scale := 100;
    Input^.ModeFields.Copies := 1;
    Input^.Color := DmColorMonochrome;
    Input^.Duplex := DmDupSimplex;
    Status := DocumentPropertiesW(0, Handle, PWideChar(Profile.QueueName),
      OutputBuffer, InputBuffer, DmInBuffer or DmOutBuffer);
    if Status < 0 then
    begin
      Result.ErrorCode := Cardinal(Abs(Status));
      Result.Detail := 'DocumentProperties rejected the private per-job DEVMODE.';
      Exit;
    end;
    SetLength(Result.Data, Size);
    Move(OutputBuffer^, Result.Data[0], Size);
    DC := WinCreateDCW(PWideChar(Read.DriverName), PWideChar(Profile.QueueName),
      PWideChar(Read.PortName), OutputBuffer);
    if DC = 0 then
    begin
      Result.ErrorCode := GetLastError;
      Result.Detail := 'CreateDC failed while validating the private per-job DEVMODE.';
      Exit;
    end;
    if OutputMode^.ModeFields.Orientation = 1 then EffectiveOrientation := 0
    else if OutputMode^.ModeFields.Orientation = 2 then EffectiveOrientation := 90
    else EffectiveOrientation := -1;
    Result.PaperSize := OutputMode^.ModeFields.PaperSize;
    Result.EffectiveWidthUm := Integer(OutputMode^.ModeFields.PaperWidth) * 100;
    Result.EffectiveHeightUm := Integer(OutputMode^.ModeFields.PaperLength) * 100;
    Result.Orientation := EffectiveOrientation;
    Result.Copies := OutputMode^.ModeFields.Copies;
    Result.Scale := OutputMode^.ModeFields.Scale;
    Result.Color := OutputMode^.Color;
    Result.DpiX := WinGetDeviceCaps(DC, CapLogPixelsX);
    Result.DpiY := WinGetDeviceCaps(DC, CapLogPixelsY);
    Result.PagePhysicalWidthPx := WinGetDeviceCaps(DC, CapPhysicalWidth);
    Result.PagePhysicalHeightPx := WinGetDeviceCaps(DC, CapPhysicalHeight);
    Result.PagePrintableWidthPx := WinGetDeviceCaps(DC, CapHorzRes);
    Result.PagePrintableHeightPx := WinGetDeviceCaps(DC, CapVertRes);
    Result.PageOffsetXPx := WinGetDeviceCaps(DC, CapPhysicalOffsetX);
    Result.PageOffsetYPx := WinGetDeviceCaps(DC, CapPhysicalOffsetY);
    Result.Built := True;
    Result.DriverValidated := True;
    Result.ErrorCode := 0;
    Result.Detail := 'Driver-validated private per-job DEVMODE; no global printer state.';
  finally
    if DC <> 0 then WinDeleteDC(DC);
    if InputBuffer <> nil then FreeMem(InputBuffer);
    if OutputBuffer <> nil then FreeMem(OutputBuffer);
    ClosePrinter(Handle);
  end;
end;

function TWin32PrintApi.OpenJob(const Profile: TPrinterProfile;
  const DevMode: TPrinterDevMode): TPrinterJobOpenResult;
var
  Handle: THandle;
  ErrorCode: Cardinal;
  Read: TWinQueueRead;
  ModeBuffer: Pointer;
  DC: HDC;
begin
  Result := Default(TPrinterJobOpenResult);
  ModeBuffer := nil;
  if (not DevMode.Built) or (not DevMode.DriverValidated) or
     (Length(DevMode.Data) < 156) then
  begin
    Result.Detail := 'A driver-validated private DEVMODE is required before opening a job.';
    Exit;
  end;
  if not OpenQueue(Profile.QueueName, Handle, ErrorCode) then
  begin
    Result.ErrorCode := ErrorCode;
    Result.Detail := 'OpenPrinter failed while opening a print job.';
    Exit;
  end;
  try
    Read := ReadQueueDetails(Handle);
    if not Read.Success then
    begin
      Result.ErrorCode := Read.ErrorCode;
      Result.Detail := Read.Detail;
      Exit;
    end;
    GetMem(ModeBuffer, Length(DevMode.Data));
    Move(DevMode.Data[0], ModeBuffer^, Length(DevMode.Data));
    try
      DC := WinCreateDCW(PWideChar(Read.DriverName), PWideChar(Profile.QueueName),
        PWideChar(Read.PortName), ModeBuffer);
      if DC = 0 then
      begin
        Result.ErrorCode := GetLastError;
        Result.Detail := 'CreateDC failed for the private per-job DEVMODE.';
        Exit;
      end;
    finally
      FreeMem(ModeBuffer);
      ModeBuffer := nil;
    end;
    Result.Success := True;
    Result.Session := TWinPrintJobSession.Create(DC);
    Result.Detail := 'Isolated queue DC and private DEVMODE opened.';
  finally
    if ModeBuffer <> nil then FreeMem(ModeBuffer);
    ClosePrinter(Handle);
  end;
end;

constructor TWinPrintJobSession.Create(DC: HDC);
begin
  inherited Create;
  FDC := DC;
  FJobID := 0;
  FDocumentStarted := False;
  FDocumentEnded := False;
  FAborted := False;
end;

destructor TWinPrintJobSession.Destroy;
begin
  if (FDC <> 0) and FDocumentStarted and (not FDocumentEnded) and (not FAborted) then
    WinAbortDoc(FDC);
  if FDC <> 0 then WinDeleteDC(FDC);
  FDC := 0;
  inherited;
end;

function TWinPrintJobSession.StartDocument(const CorrelationTag: string):
  TPrinterNativeResult;
var
  Info: TWinDocInfoW;
  Job: Integer;
begin
  Result := Default(TPrinterNativeResult);
  if FDC = 0 then
  begin
    Result.Detail := 'Document start requires an open queue device context.';
    Exit;
  end;
  Info := Default(TWinDocInfoW);
  Info.cbSize := SizeOf(TWinDocInfoW);
  Info.lpszDocName := PWideChar(CorrelationTag);
  Job := WinStartDocW(FDC, Info);
  if Job <= 0 then
  begin
    Result.ErrorCode := GetLastError;
    Result.Detail := 'StartDocW failed; a spool side effect cannot be excluded.';
    Exit;
  end;
  FJobID := Job;
  FDocumentStarted := True;
  Result.Success := True;
  Result.Detail := 'StartDocW completed and returned a spool job identity.';
end;

function TWinPrintJobSession.StartPage: TPrinterNativeResult;
begin
  Result := Default(TPrinterNativeResult);
  if (not FDocumentStarted) or (FDC = 0) then
  begin
    Result.Detail := 'StartPage requires an active document.';
    Exit;
  end;
  if WinStartPage(FDC) <= 0 then
  begin
    Result.ErrorCode := GetLastError;
    Result.Detail := 'StartPage failed after the spool boundary was crossed.';
    Exit;
  end;
  Result.Success := True;
  Result.Detail := 'StartPage completed.';
end;

function ReadBmpInt32(const Bytes: TBytes; Offset: Integer): Integer;
begin
  Result := Integer(Cardinal(Bytes[Offset]) or
    (Cardinal(Bytes[Offset + 1]) shl 8) or
    (Cardinal(Bytes[Offset + 2]) shl 16) or
    (Cardinal(Bytes[Offset + 3]) shl 24));
end;

function TWinPrintJobSession.DrawBitmap(DestX, DestY, SourceLeft, SourceTop,
  SourceWidth, SourceHeight: Integer; const ProofBytes: TBytes):
  TPrinterNativeResult;
var
  Width, Height, YSource, ScanLines: Integer;
  Info, Bits: Pointer;
begin
  Result := Default(TPrinterNativeResult);
  if (not FDocumentStarted) or (FDC = 0) then
  begin
    Result.Detail := 'Bitmap drawing requires an active document.';
    Exit;
  end;
  if (Length(ProofBytes) < 62) or (SourceWidth < 1) or (SourceHeight < 1) or
     (SourceLeft < 0) or (SourceTop < 0) or (DestX < -32768) or (DestY < -32768) then
  begin
    Result.Detail := 'Bitmap drawing parameters are invalid.';
    Exit;
  end;
  Width := ReadBmpInt32(ProofBytes, 18);
  Height := ReadBmpInt32(ProofBytes, 22);
  if (Width < 1) or (Height < 1) or (SourceLeft + SourceWidth > Width) or
     (SourceTop + SourceHeight > Height) then
  begin
    Result.Detail := 'Bitmap source clip lies outside the canonical proof raster.';
    Exit;
  end;
  if WinSetStretchBltMode(FDC, ColorOnColor) = 0 then
  begin
    Result.ErrorCode := GetLastError;
    Result.Detail := 'SetStretchBltMode failed for the printer DC.';
    Exit;
  end;
  YSource := Height - (SourceTop + SourceHeight);
  Info := Pointer(NativeUInt(@ProofBytes[0]) + 14);
  Bits := Pointer(NativeUInt(@ProofBytes[0]) + 62);
  ScanLines := WinStretchDIBits(FDC, DestX, DestY, SourceWidth, SourceHeight,
    SourceLeft, YSource, SourceWidth, SourceHeight, Bits, Info, DibRgbColors,
    SrcCopyRop);
  if ScanLines <> SourceHeight then
  begin
    Result.ErrorCode := GetLastError;
    Result.Detail := 'StretchDIBits did not copy all scan lines one-for-one.';
    Exit;
  end;
  Result.Success := True;
  Result.Detail := 'Immutable monochrome bitmap copied one-for-one without scaling.';
end;

function TWinPrintJobSession.EndPage: TPrinterNativeResult;
begin
  Result := Default(TPrinterNativeResult);
  if FDC = 0 then
  begin
    Result.Detail := 'EndPage requires an open queue device context.';
    Exit;
  end;
  if WinEndPage(FDC) <= 0 then
  begin
    Result.ErrorCode := GetLastError;
    Result.Detail := 'EndPage failed after the spool boundary was crossed.';
    Exit;
  end;
  Result.Success := True;
  Result.Detail := 'EndPage completed.';
end;

function TWinPrintJobSession.EndDocument: TPrinterNativeResult;
begin
  Result := Default(TPrinterNativeResult);
  if (not FDocumentStarted) or (FDC = 0) then
  begin
    Result.Detail := 'EndDocument requires an active document.';
    Exit;
  end;
  if WinEndDoc(FDC) <= 0 then
  begin
    Result.ErrorCode := GetLastError;
    Result.Detail := 'EndDoc failed; spool acceptance is not established.';
    Exit;
  end;
  FDocumentEnded := True;
  Result.Success := True;
  Result.Detail := 'EndDoc completed; physical output remains separate.';
end;

procedure TWinPrintJobSession.AbortDocument;
begin
  if (FDC <> 0) and FDocumentStarted and (not FDocumentEnded) and (not FAborted) then
  begin
    WinAbortDoc(FDC);
    FAborted := True;
  end;
end;

function TWinPrintJobSession.JobID: Int64;
begin
  Result := FJobID;
end;

function TWinPrintJobSession.HandleOpen: Boolean;
begin
  Result := FDC <> 0;
end;

function TWin32PrintApi.QueryJobs(const QueueName, CorrelationTag: string;
  JobID: Int64): TPrinterSpoolQueryResult;
var
  Handle: THandle;
  ErrorCode, Needed, Returned, Capacity: Cardinal;
  Buffer: TBytes;
  I: Integer;
  Info: PWinJobInfo1W;
  DocumentName: string;
  Job: TSpoolJob;
begin
  Result := Default(TPrinterSpoolQueryResult);
  if not OpenQueue(QueueName, Handle, ErrorCode) then
  begin
    Result.ErrorCode := ErrorCode;
    Result.Detail := 'OpenPrinter failed while reading spool jobs.';
    Exit;
  end;
  try
    Needed := 0;
    Returned := 0;
    if not EnumJobsW(Handle, 0, $FFFFFFFF, 1, nil, 0, Needed, Returned) then
    begin
      if (GetLastError <> 122) or (Needed = 0) then
      begin
        Result.ErrorCode := GetLastError;
        Result.Detail := 'EnumJobs failed before allocating a bounded buffer.';
        Exit;
      end;
    end;
    if Needed = 0 then
    begin
      Result.Success := True;
      Result.Detail := 'No spool jobs are present for the queue.';
      Exit;
    end;
    if Needed > DWORD(MaxSpoolBufferBytes) then
    begin
      Result.ErrorCode := 122;
      Result.Detail := 'EnumJobs buffer exceeded the supported bound.';
      Exit;
    end;
    Capacity := Needed;
    SetLength(Buffer, Integer(Capacity));
    if not EnumJobsW(Handle, 0, $FFFFFFFF, 1, @Buffer[0], Capacity, Needed,
      Returned) then
    begin
      Result.ErrorCode := GetLastError;
      Result.Detail := 'EnumJobs failed while reading spool jobs.';
      Exit;
    end;
    for I := 0 to Integer(Returned) - 1 do
    begin
      Info := PWinJobInfo1W(NativeUInt(@Buffer[0]) + NativeUInt(I) * SizeOf(TWinJobInfo1W));
      DocumentName := SafeString(Info^.pDocument);
      if (JobID > 0) and (Info^.JobId <> Cardinal(JobID)) then Continue;
      if (CorrelationTag <> '') and (DocumentName <> CorrelationTag) then Continue;
      if Length(Result.Jobs) >= MaxJobsReturned then Break;
      Job := Default(TSpoolJob);
      Job.Found := True;
      Job.JobID := Int64(Info^.JobId);
      Job.QueueName := QueueName;
      Job.DocumentName := DocumentName;
      Job.StatusFlags := FlagsFromJobStatus(Info^.Status);
      Job.NativeStatus := Info^.Status;
      Job.TotalPages := Integer(Info^.TotalPages);
      Job.PagesPrinted := Integer(Info^.PagesPrinted);
      Job.Position := Integer(Info^.Position);
      Job.Detail := 'Read from EnumJobs level 1; spool status is not physical proof.';
      SetLength(Result.Jobs, Length(Result.Jobs) + 1);
      Result.Jobs[High(Result.Jobs)] := Job;
    end;
    Result.Success := True;
    Result.Detail := 'Spool jobs read without mutation.';
  finally
    ClosePrinter(Handle);
  end;
end;

function TWin32PrintApi.CancelJob(const QueueName: string; JobID: Int64;
  const CorrelationTag: string): TPrinterCancelNativeResult;
var
  Handle: THandle;
  ErrorCode, Needed, Capacity: Cardinal;
  Buffer: TBytes;
  Info: PWinJobInfo1W;
begin
  Result := Default(TPrinterCancelNativeResult);
  if (JobID <= 0) or (CorrelationTag = '') then
  begin
    Result.Detail := 'CANCEL_TARGET_NOT_VERIFIED';
    Exit;
  end;
  if not OpenQueue(QueueName, Handle, ErrorCode) then
  begin
    Result.ErrorCode := ErrorCode;
    Result.Detail := 'CANCEL_OPEN_FAILED';
    Exit;
  end;
  try
    Needed := 0;
    if not GetJobW(Handle, Cardinal(JobID), 1, nil, 0, Needed) then
    begin
      if (GetLastError <> 122) or (Needed = 0) or
         (Needed > DWORD(MaxSpoolBufferBytes)) then
      begin
        Result.ErrorCode := GetLastError;
        Result.Detail := 'CANCEL_TARGET_NOT_VERIFIED';
        Exit;
      end;
    end;
    Capacity := Needed;
    SetLength(Buffer, Integer(Capacity));
    if not GetJobW(Handle, Cardinal(JobID), 1, @Buffer[0], Capacity, Needed) then
    begin
      Result.ErrorCode := GetLastError;
      Result.Detail := 'CANCEL_TARGET_NOT_VERIFIED';
      Exit;
    end;
    Info := PWinJobInfo1W(@Buffer[0]);
    if (Info^.JobId <> Cardinal(JobID)) or
       (SafeString(Info^.pDocument) <> CorrelationTag) then
    begin
      Result.Detail := 'CANCEL_TARGET_NOT_VERIFIED';
      Exit;
    end;
    Result.Requested := True;
    if not SetJobW(Handle, Cardinal(JobID), 0, nil, JobControlCancel) then
    begin
      Result.ErrorCode := GetLastError;
      Result.Accepted := False;
      Result.Detail := 'SPOOL_CANCEL_REQUEST_FAILED';
      Exit;
    end;
    Result.Accepted := True;
    Result.Detail := 'SPOOL_CANCEL_REQUEST_ACCEPTED';
  finally
    ClosePrinter(Handle);
  end;
end;

end.



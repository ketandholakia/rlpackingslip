unit RL.FakeWindowsPrintApi;

interface

uses
  System.SysUtils,
  System.SyncObjs,
  System.Math,
  RL.SlipGeometry,
  RL.PrinterProfile,
  RL.PrinterPlatform;

type
  TWindowsFakeCallPoint = (
    wfcpNone,
    wfcpQueryCapabilities,
    wfcpQueryTcpIpPort,
    wfcpOpenJob,
    wfcpStartDocument,
    wfcpDrawBitmap
  );

  TFakeWindowsPrintApi = class;
  TFakeWindowsPrintSession = class(TInterfacedObject, IWindowsPrintJobSession)
  private
    FOwner: TFakeWindowsPrintApi;
    FQueueName: string;
    FJobID: Int64;
    FDocumentStarted, FDocumentEnded, FAborted: Boolean;
  public
    constructor Create(Owner: TFakeWindowsPrintApi; const QueueName: string);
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

  TFakeWindowsPrintApi = class(TInterfacedObject, IWindowsPrintApi)
  private
    FProfile: TPrinterProfile;
    FQueues: TArray<TPrinterQueueInfo>;
    FJobs: TArray<TSpoolJob>;
    FQueueStatusFlags: TWindowsPrinterStateFlags;
    FCaps: TPrinterDeviceCaps;
    FDevMode: TPrinterDevMode;
    FPortConfig: TPrinterTcpIpPortConfig;
    FStartDocResult, FStartPageResult, FDrawResult, FEndPageResult,
    FEndDocResult: TPrinterNativeResult;
    FCancelResult: TPrinterCancelNativeResult;
    FRawQueryResult: TPrinterSpoolQueryResult;
    FBlockPoint: TWindowsFakeCallPoint;
    FBlockOccurrence, FBlockSeen: Integer;
    FBlockReached, FBlockRelease: TEvent;
    function FilterJobs(const QueueName, CorrelationTag: string;
      JobID: Int64): TPrinterSpoolQueryResult;
    procedure RecordSpoolJob(JobID: Int64; const QueueName, Tag: string);
    procedure PassGate(Point: TWindowsFakeCallPoint);
  public
    SpoolerAvailable: Boolean;
    QueueListSuccess, QueueStatusSucceeds, QueueStatusFound,
    CapabilitiesSuccess, OpenJobSuccess, QueryJobsSuccess: Boolean;
    UseRawQueryResult, MarkPrintedOnEndDoc, ZeroJobIDOnStart: Boolean;
    RaiseOnEnumerate, RaiseOnQueueStatus, RaiseOnCapabilities,
    RaiseOnBuildDevMode, RaiseOnOpenJob, RaiseOnQueryJobs, RaiseOnCancel,
    RaiseOnStartDoc, RaiseOnStartPage, RaiseOnDraw, RaiseOnEndPage,
    RaiseOnEndDoc, RaiseOnAbort, RaiseOnQueryTcpIpPort: Boolean;
    NextJobIDValue: Int64;
    QueueListErrorCode, QueueStatusErrorCode, CapabilitiesErrorCode,
    DevModeErrorCode, OpenJobErrorCode, QueryJobsErrorCode: Cardinal;
    QueueListDetail, QueueStatusDetail, CapabilitiesDetail, DevModeDetail,
    OpenJobDetail, QueryJobsDetail: string;
    QueryJobsFailure: Boolean;
    BackendAvailableCalls, EnumerateQueuesCalls, QueueStatusCalls,
    CapabilitiesCalls, BuildDevModeCalls, OpenJobCalls, QueryJobsCalls,
    CancelJobCalls, StartDocCalls, StartPageCalls, DrawCalls, EndPageCalls,
    EndDocCalls, AbortCalls, ActiveSessionCount, DestroyedSessionCount,
    UnsafeSessionCloseCount, QueryTcpIpPortCalls: Integer;
    LastDocumentTag: string;
    LastStartedJobID: Int64;
    LastQueryTcpIpPortName: string;
    LastDrawDestX, LastDrawDestY, LastDrawSourceLeft, LastDrawSourceTop,
    LastDrawSourceWidth, LastDrawSourceHeight, LastDrawCount: Integer;
    LastDrawnProof: TBytes;
    LastOpenQueueName: string;
    LastOpenDevModeOrientation: Integer;
    constructor Create(const Profile: TPrinterProfile; OffsetX: Integer = 0;
      OffsetY: Integer = 0; PrintableWidth: Integer = 0;
      PrintableHeight: Integer = 0);
    destructor Destroy; override;
    procedure Configure(const Profile: TPrinterProfile; OffsetX: Integer = 0;
      OffsetY: Integer = 0; PrintableWidth: Integer = 0;
      PrintableHeight: Integer = 0);
    procedure SetQueue(const Queue: TPrinterQueueInfo);
    // The queue's own default page, as reported without a per-job DEVMODE.
    procedure SetDriverDefaultPage(Width, Height: Integer);
    // The page the driver gives the private per-job DEVMODE.
    procedure SetJobPage(Width, Height: Integer);
    procedure SetQueueStatusFlags(Flags: TWindowsPrinterStateFlags);
    procedure SetStandardTcpIpPort(const IPAddress, HostName: string;
      PortNumber: Integer; Protocol: TPrinterPortProtocol);
    procedure SetPortMissing;
    procedure SetPortUnreadable(const Detail: string);
    procedure AddSpoolJob(JobID: Int64; const QueueName, Tag: string;
      Flags: TPrinterSpoolJobStatusFlags = []);
    procedure ClearSpoolJobs;
    procedure SetSpoolJobFlags(JobID: Int64;
      Flags: TPrinterSpoolJobStatusFlags);
    procedure SetRawQueryResult(const Value: TPrinterSpoolQueryResult);
    procedure ResetPortConfig;
    procedure BlockAt(Point: TWindowsFakeCallPoint; Occurrence: Integer = 1);
    function WaitUntilBlocked(TimeoutMs: Integer): Boolean;
    procedure ReleaseBlock;
    function RawQueryResult: TPrinterSpoolQueryResult;
    property CapabilitiesValue: TPrinterDeviceCaps read FCaps write FCaps;
    property DevModeValue: TPrinterDevMode read FDevMode write FDevMode;
    property QueueStatusFlagsValue: TWindowsPrinterStateFlags read FQueueStatusFlags;
    property TcpIpPortConfig: TPrinterTcpIpPortConfig read FPortConfig write FPortConfig;
    property StartDocResult: TPrinterNativeResult read FStartDocResult write FStartDocResult;
    property StartPageResult: TPrinterNativeResult read FStartPageResult write FStartPageResult;
    property DrawResult: TPrinterNativeResult read FDrawResult write FDrawResult;
    property EndPageResult: TPrinterNativeResult read FEndPageResult write FEndPageResult;
    property EndDocResult: TPrinterNativeResult read FEndDocResult write FEndDocResult;
    property CancelResult: TPrinterCancelNativeResult read FCancelResult write FCancelResult;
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

constructor TFakeWindowsPrintSession.Create(Owner: TFakeWindowsPrintApi;
  const QueueName: string);
begin
  inherited Create;
  FOwner := Owner;
  FQueueName := QueueName;
  Inc(FOwner.ActiveSessionCount);
end;

destructor TFakeWindowsPrintSession.Destroy;
begin
  if FDocumentStarted and (not FDocumentEnded) and (not FAborted) then
    Inc(FOwner.UnsafeSessionCloseCount);
  Dec(FOwner.ActiveSessionCount);
  Inc(FOwner.DestroyedSessionCount);
  inherited;
end;

function TFakeWindowsPrintSession.StartDocument(
  const CorrelationTag: string): TPrinterNativeResult;
begin
  Inc(FOwner.StartDocCalls);
  FOwner.PassGate(wfcpStartDocument);
  if FOwner.RaiseOnStartDoc then
    raise Exception.Create('Simulated StartDocument exception.');
  Result := FOwner.StartDocResult;
  if Result.Success then
  begin
    FDocumentStarted := True;
    FOwner.LastDocumentTag := CorrelationTag;
    if not FOwner.ZeroJobIDOnStart then
    begin
      FJobID := FOwner.NextJobIDValue;
      Inc(FOwner.NextJobIDValue);
    end
    else
      FJobID := 0;
    if FJobID > 0 then
    begin
      FOwner.LastStartedJobID := FJobID;
      FOwner.RecordSpoolJob(FJobID, FQueueName, CorrelationTag);
    end;
  end;
end;

function TFakeWindowsPrintSession.StartPage: TPrinterNativeResult;
begin
  Inc(FOwner.StartPageCalls);
  if FOwner.RaiseOnStartPage then
    raise Exception.Create('Simulated StartPage exception.');
  Result := FOwner.StartPageResult;
end;

function TFakeWindowsPrintSession.DrawBitmap(DestX, DestY, SourceLeft,
  SourceTop, SourceWidth, SourceHeight: Integer;
  const ProofBytes: TBytes): TPrinterNativeResult;
begin
  Inc(FOwner.DrawCalls);
  FOwner.PassGate(wfcpDrawBitmap);
  if FOwner.RaiseOnDraw then
    raise Exception.Create('Simulated DrawBitmap exception.');
  Result := FOwner.DrawResult;
  if Result.Success then
  begin
    Inc(FOwner.LastDrawCount);
    FOwner.LastDrawDestX := DestX;
    FOwner.LastDrawDestY := DestY;
    FOwner.LastDrawSourceLeft := SourceLeft;
    FOwner.LastDrawSourceTop := SourceTop;
    FOwner.LastDrawSourceWidth := SourceWidth;
    FOwner.LastDrawSourceHeight := SourceHeight;
    FOwner.LastDrawnProof := Copy(ProofBytes);
  end;
end;

function TFakeWindowsPrintSession.EndPage: TPrinterNativeResult;
begin
  Inc(FOwner.EndPageCalls);
  if FOwner.RaiseOnEndPage then
    raise Exception.Create('Simulated EndPage exception.');
  Result := FOwner.EndPageResult;
end;

function TFakeWindowsPrintSession.EndDocument: TPrinterNativeResult;
begin
  Inc(FOwner.EndDocCalls);
  if FOwner.RaiseOnEndDoc then
    raise Exception.Create('Simulated EndDocument exception.');
  Result := FOwner.EndDocResult;
  if Result.Success then
  begin
    FDocumentEnded := True;
    if FOwner.MarkPrintedOnEndDoc and (FJobID > 0) then
      FOwner.SetSpoolJobFlags(FJobID, [sjsPrinted]);
  end;
end;

procedure TFakeWindowsPrintSession.AbortDocument;
begin
  Inc(FOwner.AbortCalls);
  if FOwner.RaiseOnAbort then
    raise Exception.Create('Simulated AbortDocument exception.');
  FAborted := True;
end;

function TFakeWindowsPrintSession.JobID: Int64;
begin
  Result := FJobID;
end;

function TFakeWindowsPrintSession.HandleOpen: Boolean;
begin
  Result := True;
end;

constructor TFakeWindowsPrintApi.Create(const Profile: TPrinterProfile;
  OffsetX, OffsetY, PrintableWidth, PrintableHeight: Integer);
begin
  inherited Create;
  SpoolerAvailable := True;
  QueueListSuccess := True;
  QueueStatusSucceeds := True;
  QueueStatusFound := True;
  CapabilitiesSuccess := True;
  OpenJobSuccess := True;
  QueryJobsSuccess := True;
  NextJobIDValue := 700001;
  StartDocResult := NativeResultSuccess('Simulated StartDocument completed.');
  StartPageResult := NativeResultSuccess('Simulated StartPage completed.');
  DrawResult := NativeResultSuccess('Simulated DrawBitmap completed.');
  EndPageResult := NativeResultSuccess('Simulated EndPage completed.');
  EndDocResult := NativeResultSuccess('Simulated EndDocument completed.');
  FCancelResult := Default(TPrinterCancelNativeResult);
  FCancelResult.Requested := True;
  FCancelResult.Accepted := True;
  FCancelResult.Detail := 'Simulated spool cancellation request accepted.';
  Configure(Profile, OffsetX, OffsetY, PrintableWidth, PrintableHeight);
end;

procedure TFakeWindowsPrintApi.Configure(const Profile: TPrinterProfile;
  OffsetX, OffsetY, PrintableWidth, PrintableHeight: Integer);
var
  Queue: TPrinterQueueInfo;
  PhysicalWidth, PhysicalHeight: Integer;
begin
  FProfile := Profile;
  PhysicalWidth := RoundDots(Profile.WidthUm, Profile.DotsPerMmX);
  PhysicalHeight := RoundDots(Profile.HeightUm, Profile.DotsPerMmY);
  if PrintableWidth = 0 then PrintableWidth := PhysicalWidth - OffsetX;
  if PrintableHeight = 0 then PrintableHeight := PhysicalHeight - OffsetY;

  Queue := Default(TPrinterQueueInfo);
  Queue.QueueName := Profile.QueueName;
  Queue.PortName := 'USB001';
  Queue.DriverName := 'TSC TTP-384MT Windows Driver';
  Queue.Provider := 'WIN32_SPOOLER';
  Queue.HostName := Profile.Host;
  Queue.IsLocal := True;
  Queue.IsUsbPort := True;
  Queue.IsDefault := True;
  Queue.StateFlags := [];
  SetLength(FQueues, 1);
  FQueues[0] := Queue;

  FQueueStatusFlags := [];
  FCaps := Default(TPrinterDeviceCaps);
  FCaps.QueueName := Profile.QueueName;
  FCaps.HostName := Profile.Host;
  FCaps.DriverName := Queue.DriverName;
  FCaps.PortName := Queue.PortName;
  FCaps.Provider := Queue.Provider;
  FCaps.DriverVersion := '1';
  FCaps.IsLocalUsb := True;
  FCaps.DpiX := Integer(Round(Profile.DotsPerMmX * 25.4));
  FCaps.DpiY := Integer(Round(Profile.DotsPerMmY * 25.4));
  FCaps.PhysicalWidthPx := PhysicalWidth;
  FCaps.PhysicalHeightPx := PhysicalHeight;
  FCaps.PrintableWidthPx := PrintableWidth;
  FCaps.PrintableHeightPx := PrintableHeight;
  FCaps.OffsetXPx := OffsetX;
  FCaps.OffsetYPx := OffsetY;
  FCaps.BitsPerPixel := 1;
  FCaps.ColorCount := 2;
  FCaps.MaxCopies := 1;
  FCaps.Monochrome := True;
  FCaps.SupportsScaling := True;
  FCaps.HasStretchDib := True;

  FDevMode := Default(TPrinterDevMode);
  FDevMode.Built := True;
  FDevMode.DriverValidated := True;
  SetLength(FDevMode.Data, 220);
  FDevMode.Data[0] := $41;
  FDevMode.EffectiveWidthUm := Profile.WidthUm;
  FDevMode.EffectiveHeightUm := Profile.HeightUm;
  FDevMode.PaperSize := 0;
  // The proof raster is already turned, so the driver page stays portrait.
  FDevMode.Orientation := 0;
  FDevMode.PagePhysicalWidthPx := PhysicalWidth;
  FDevMode.PagePhysicalHeightPx := PhysicalHeight;
  FDevMode.PagePrintableWidthPx := PrintableWidth;
  FDevMode.PagePrintableHeightPx := PrintableHeight;
  FDevMode.PageOffsetXPx := OffsetX;
  FDevMode.PageOffsetYPx := OffsetY;
  FDevMode.Copies := 1;
  FDevMode.Scale := 100;
  FDevMode.DpiX := FCaps.DpiX;
  FDevMode.DpiY := FCaps.DpiY;
  FDevMode.Color := 1;
  FDevMode.Detail := 'Fake driver-validated private DEVMODE.';
end;

procedure TFakeWindowsPrintApi.SetQueue(const Queue: TPrinterQueueInfo);
begin
  SetLength(FQueues, 1);
  FQueues[0] := Queue;
end;

procedure TFakeWindowsPrintApi.SetDriverDefaultPage(Width, Height: Integer);
begin
  FCaps.PhysicalWidthPx := Width;
  FCaps.PhysicalHeightPx := Height;
  FCaps.PrintableWidthPx := Width;
  FCaps.PrintableHeightPx := Height;
  FCaps.OffsetXPx := 0;
  FCaps.OffsetYPx := 0;
end;

procedure TFakeWindowsPrintApi.SetJobPage(Width, Height: Integer);
begin
  FDevMode.PagePhysicalWidthPx := Width;
  FDevMode.PagePhysicalHeightPx := Height;
  FDevMode.PagePrintableWidthPx := Width;
  FDevMode.PagePrintableHeightPx := Height;
  FDevMode.PageOffsetXPx := 0;
  FDevMode.PageOffsetYPx := 0;
end;

procedure TFakeWindowsPrintApi.SetQueueStatusFlags(
  Flags: TWindowsPrinterStateFlags);
begin
  FQueueStatusFlags := Flags;
end;

procedure TFakeWindowsPrintApi.SetStandardTcpIpPort(const IPAddress,
  HostName: string; PortNumber: Integer; Protocol: TPrinterPortProtocol);
begin
  FPortConfig := Default(TPrinterTcpIpPortConfig);
  FPortConfig.StandardTcpIp := True;
  FPortConfig.Readable := True;
  FPortConfig.ErrorCode := 0;
  FPortConfig.IPAddress := IPAddress;
  FPortConfig.HostName := HostName;
  FPortConfig.PortNumber := PortNumber;
  FPortConfig.Protocol := Protocol;
  FPortConfig.Detail := 'Fake Standard TCP/IP port configuration.';
end;

procedure TFakeWindowsPrintApi.SetPortMissing;
begin
  FPortConfig := Default(TPrinterTcpIpPortConfig);
  FPortConfig.Detail := 'Fake: the port is not a Standard TCP/IP port.';
end;

procedure TFakeWindowsPrintApi.SetPortUnreadable(const Detail: string);
begin
  FPortConfig := Default(TPrinterTcpIpPortConfig);
  FPortConfig.StandardTcpIp := True;
  FPortConfig.Readable := False;
  FPortConfig.ErrorCode := 2;
  FPortConfig.Detail := Detail;
end;

procedure TFakeWindowsPrintApi.ResetPortConfig;
begin
  FPortConfig := Default(TPrinterTcpIpPortConfig);
end;

procedure TFakeWindowsPrintApi.BlockAt(Point: TWindowsFakeCallPoint;
  Occurrence: Integer);
begin
  if FBlockReached = nil then
    FBlockReached := TEvent.Create(nil, True, False, '');
  if FBlockRelease = nil then
    FBlockRelease := TEvent.Create(nil, True, False, '');
  FBlockReached.ResetEvent;
  FBlockRelease.ResetEvent;
  FBlockPoint := Point;
  if Occurrence < 1 then Occurrence := 1;
  FBlockOccurrence := Occurrence;
  FBlockSeen := 0;
end;

function TFakeWindowsPrintApi.WaitUntilBlocked(TimeoutMs: Integer): Boolean;
begin
  Result := (FBlockReached <> nil) and
    (FBlockReached.WaitFor(TimeoutMs) = wrSignaled);
end;

procedure TFakeWindowsPrintApi.ReleaseBlock;
begin
  if FBlockRelease <> nil then FBlockRelease.SetEvent;
end;

procedure TFakeWindowsPrintApi.PassGate(Point: TWindowsFakeCallPoint);
begin
  if (FBlockPoint = wfcpNone) or (FBlockPoint <> Point) then Exit;
  Inc(FBlockSeen);
  if FBlockSeen <> FBlockOccurrence then Exit;
  FBlockReached.SetEvent;
  if FBlockRelease.WaitFor(10000) <> wrSignaled then
    raise Exception.Create('Fake Windows API block gate timed out.');
end;

destructor TFakeWindowsPrintApi.Destroy;
begin
  if FBlockReached <> nil then FBlockReached.Free;
  if FBlockRelease <> nil then FBlockRelease.Free;
  inherited;
end;

procedure TFakeWindowsPrintApi.RecordSpoolJob(JobID: Int64;
  const QueueName, Tag: string);
var
  Job: TSpoolJob;
begin
  Job := Default(TSpoolJob);
  Job.Found := True;
  Job.JobID := JobID;
  Job.QueueName := QueueName;
  Job.DocumentName := Tag;
  Job.StatusFlags := [];
  Job.Detail := 'Fake spool job recorded at StartDocument.';
  SetLength(FJobs, Length(FJobs) + 1);
  FJobs[High(FJobs)] := Job;
end;

procedure TFakeWindowsPrintApi.AddSpoolJob(JobID: Int64;
  const QueueName, Tag: string; Flags: TPrinterSpoolJobStatusFlags);
var
  Job: TSpoolJob;
begin
  Job := Default(TSpoolJob);
  Job.Found := True;
  Job.JobID := JobID;
  Job.QueueName := QueueName;
  Job.DocumentName := Tag;
  Job.StatusFlags := Flags;
  Job.Detail := 'Configured fake spool job.';
  SetLength(FJobs, Length(FJobs) + 1);
  FJobs[High(FJobs)] := Job;
end;

procedure TFakeWindowsPrintApi.ClearSpoolJobs;
begin
  SetLength(FJobs, 0);
end;

procedure TFakeWindowsPrintApi.SetSpoolJobFlags(JobID: Int64;
  Flags: TPrinterSpoolJobStatusFlags);
var
  I: Integer;
begin
  for I := 0 to High(FJobs) do
    if FJobs[I].JobID = JobID then
    begin
      FJobs[I].StatusFlags := Flags;
      Exit;
    end;
end;

procedure TFakeWindowsPrintApi.SetRawQueryResult(
  const Value: TPrinterSpoolQueryResult);
begin
  FRawQueryResult := Value;
  UseRawQueryResult := True;
end;

function TFakeWindowsPrintApi.RawQueryResult: TPrinterSpoolQueryResult;
begin
  Result := FRawQueryResult;
end;

function TFakeWindowsPrintApi.FilterJobs(const QueueName, CorrelationTag: string;
  JobID: Int64): TPrinterSpoolQueryResult;
var
  I: Integer;
  Job: TSpoolJob;
begin
  Result := Default(TPrinterSpoolQueryResult);
  Result.Success := True;
  Result.Detail := 'Fake spool query succeeded.';
  for I := 0 to High(FJobs) do
  begin
    Job := FJobs[I];
    if not SameText(Job.QueueName, QueueName) then Continue;
    if (CorrelationTag <> '') and (Job.DocumentName <> CorrelationTag) then Continue;
    if (JobID > 0) and (Job.JobID <> JobID) then Continue;
    SetLength(Result.Jobs, Length(Result.Jobs) + 1);
    Result.Jobs[High(Result.Jobs)] := Job;
  end;
end;

function TFakeWindowsPrintApi.BackendAvailable: Boolean;
begin
  Inc(BackendAvailableCalls);
  Result := SpoolerAvailable;
end;

function TFakeWindowsPrintApi.EnumerateQueues: TPrinterQueueListResult;
begin
  Inc(EnumerateQueuesCalls);
  if RaiseOnEnumerate then
    raise Exception.Create('Simulated EnumerateQueues exception.');
  Result := Default(TPrinterQueueListResult);
  Result.Success := QueueListSuccess;
  Result.ErrorCode := QueueListErrorCode;
  Result.Detail := QueueListDetail;
  if QueueListSuccess then Result.Queues := Copy(FQueues);
end;

function TFakeWindowsPrintApi.QueryQueueStatus(const QueueName: string):
  TPrinterQueueStatus;
begin
  Inc(QueueStatusCalls);
  if RaiseOnQueueStatus then
    raise Exception.Create('Simulated QueryQueueStatus exception.');
  Result := Default(TPrinterQueueStatus);
  Result.QuerySucceeded := QueueStatusSucceeds;
  Result.Found := QueueStatusFound;
  Result.ErrorCode := QueueStatusErrorCode;
  Result.StateFlags := FQueueStatusFlags;
  Result.Detail := QueueStatusDetail;
  Result.NativeStatus := 0;
end;

function TFakeWindowsPrintApi.QueryCapabilities(const QueueName: string):
  TPrinterDeviceDiscovery;
begin
  Inc(CapabilitiesCalls);
  PassGate(wfcpQueryCapabilities);
  if RaiseOnCapabilities then
    raise Exception.Create('Simulated QueryCapabilities exception.');
  Result := Default(TPrinterDeviceDiscovery);
  Result.Success := CapabilitiesSuccess;
  Result.ErrorCode := CapabilitiesErrorCode;
  Result.Detail := CapabilitiesDetail;
  Result.Caps := FCaps;
end;

function TFakeWindowsPrintApi.QueryTcpIpPort(
  const PortName: string): TPrinterTcpIpPortConfig;
begin
  Inc(QueryTcpIpPortCalls);
  LastQueryTcpIpPortName := PortName;
  PassGate(wfcpQueryTcpIpPort);
  if RaiseOnQueryTcpIpPort then
    raise Exception.Create('Simulated QueryTcpIpPort exception.');
  Result := FPortConfig;
end;

function TFakeWindowsPrintApi.BuildDevMode(const Profile: TPrinterProfile):
  TPrinterDevMode;
begin
  Inc(BuildDevModeCalls);
  if RaiseOnBuildDevMode then
    raise Exception.Create('Simulated BuildDevMode exception.');
  Result := FDevMode;
  if DevModeErrorCode <> 0 then
  begin
    Result.Built := False;
    Result.ErrorCode := DevModeErrorCode;
  end;
  if DevModeDetail <> '' then Result.Detail := DevModeDetail;
end;

function TFakeWindowsPrintApi.OpenJob(const Profile: TPrinterProfile;
  const DevMode: TPrinterDevMode): TPrinterJobOpenResult;
begin
  Inc(OpenJobCalls);
  LastOpenQueueName := Profile.QueueName;
  LastOpenDevModeOrientation := DevMode.Orientation;
  PassGate(wfcpOpenJob);
  if RaiseOnOpenJob then
    raise Exception.Create('Simulated OpenJob exception.');
  Result := Default(TPrinterJobOpenResult);
  if not OpenJobSuccess then
  begin
    Result.ErrorCode := OpenJobErrorCode;
    Result.Detail := OpenJobDetail;
    Exit;
  end;
  Result.Success := True;
  Result.Session := TFakeWindowsPrintSession.Create(Self, Profile.QueueName);
end;

function TFakeWindowsPrintApi.QueryJobs(const QueueName, CorrelationTag: string;
  JobID: Int64): TPrinterSpoolQueryResult;
begin
  Inc(QueryJobsCalls);
  if RaiseOnQueryJobs then
    raise Exception.Create('Simulated QueryJobs exception.');
  if QueryJobsFailure then
  begin
    Result := Default(TPrinterSpoolQueryResult);
    Result.Success := False;
    Result.ErrorCode := QueryJobsErrorCode;
    Result.Detail := QueryJobsDetail;
    Exit;
  end;
  if UseRawQueryResult then Exit(FRawQueryResult);
  Result := FilterJobs(QueueName, CorrelationTag, JobID);
end;

function TFakeWindowsPrintApi.CancelJob(const QueueName: string; JobID: Int64;
  const CorrelationTag: string): TPrinterCancelNativeResult;
begin
  Inc(CancelJobCalls);
  if RaiseOnCancel then
    raise Exception.Create('Simulated CancelJob exception.');
  Result := FCancelResult;
end;

end.

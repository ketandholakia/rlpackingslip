unit RL.MockPrinterBackend;

interface

uses
  System.SysUtils,
  System.Classes,
  System.SyncObjs,
  System.Generics.Collections,
  RL.PrintBackend,
  RL.PrintFailureInjection,
  RL.FixedSlipModel;

type
  TMockPrinterClock = class(TInterfacedObject, IPrinterClock)
  private
    FNowUtc: TDateTime;
  public
    constructor Create(const StartUtc: TDateTime);
    function NowUtc: TDateTime;
    procedure AdvanceMilliseconds(Milliseconds: Int64);
    procedure AdvanceSeconds(Seconds: Integer);
    procedure SetUtc(const Value: TDateTime);
  end;

  TMockFailureInjector = class(TInterfacedObject, IPrintFailureInjector)
  private
    FPoint: TPrintFailurePoint;
    FEnabled: Boolean;
    FTargetOccurrence: Integer;
    FDetail: string;
    FCounts: array[TPrintFailurePoint] of Integer;
    FLog: TArray<string>;
    procedure AppendLog(const Text: string);
  public
    constructor Create;
    procedure FailOnce(Point: TPrintFailurePoint; Occurrence: Integer = 1;
      const Detail: string = '');
    procedure Disable;
    procedure Checkpoint(Point: TPrintFailurePoint; const Detail: string = '');
    function Count(Point: TPrintFailurePoint): Integer;
    function LogText: string;
  end;

  TMockBarrierEntry = class
  public
    Arrived, Release: TEvent;
    WaitCount: Integer;
    constructor Create;
    destructor Destroy; override;
  end;

  TMockSynchronizationBarrier = class(TInterfacedObject, IPrintSynchronizationBarrier)
  private
    FLock: TCriticalSection;
    FEntries: TDictionary<string, TMockBarrierEntry>;
    FAutoRelease: Boolean;
    FLog: TArray<string>;
    function EntryFor(const Name: string): TMockBarrierEntry;
    procedure AppendLog(const Name: string);
  public
    constructor Create(AutoRelease: Boolean = False);
    destructor Destroy; override;
    procedure Wait(const Name: string);
    procedure Release(const Name: string);
    function WaitUntilArrived(const Name: string; TimeoutMs: Integer): Boolean;
    function ArrivalCount(const Name: string): Integer;
    function LogText: string;
  end;

  TMockSubmissionBehavior = (
    msbAccept,
    msbRejectBeforeAcceptance,
    msbPartialSubmission,
    msbTimeout,
    msbUnknown,
    msbAcceptThenLoseAcknowledgement,
    msbAcceptThenTimeout,
    msbAcceptThenDisconnect
  );

  TMockSubmissionRecord = record
    LogicalJobID, AttemptID, DispatchID, LabelID: Int64;
    CopyNumber: Integer;
    CorrelationTag, ProofSHA256, QueueName: string;
    ProfileID: Int64;
    ProfileRevision: Integer;
    SubmissionSequence: Integer;
    AcceptedExternally: Boolean;
    ResultReturned: TPrintSubmissionState;
    ExternalJobID, BytesAccepted: Int64;
    SubmittedUtc: TDateTime;
  end;

  TMockPrinterBackend = class(TInterfacedObject, IPrinterBackend)
  private
    FClock: IPrinterClock;
    FInjector: IPrintFailureInjector;
    FBarrier: IPrintSynchronizationBarrier;
    FAvailability: TPrinterAvailability;
    FBehavior: TMockSubmissionBehavior;
    FBehaviorSequence: TArray<TMockSubmissionBehavior>;
    FBehaviorIndex: Integer;
    FRecords: TArray<TMockSubmissionRecord>;
    FInvocationCount, FCounter, FCapabilityQueries: Integer;
    FCancellationCount: Integer;
    FExternalAcceptanceCount, FRejectedBeforeAcceptanceCount: Integer;
    FLastRestartSequence: Integer;
    FSpoolerRestartCount: Integer;
    FSpoolCancellationAccepted: Boolean;
    function NextBehavior: TMockSubmissionBehavior;
    procedure Checkpoint(Point: TPrintFailurePoint; const Detail: string = '');
    procedure AddRecord(const Request: TPrintSubmissionRequest;
      const Receipt: TPrintSubmissionReceipt; Accepted: Boolean;
      ExternalJobID: Int64; Sequence: Integer);
    function MakeReceipt(State: TPrintSubmissionState;
      AcceptedExternally, CallOccurred: Boolean; ExternalJobID, BytesAccepted: Int64;
      const Detail: string): TPrintSubmissionReceipt;
  public
    ProfileID: Int64;
    ProfileRevision: Integer;
    BackendName, QueueName, Model, Media, ThermalMode: string;
    WidthUm, HeightUm, GapUm: Integer;
    DotsPerMmX, DotsPerMmY: Double;
    Orientation: Integer;
    property Availability: TPrinterAvailability read FAvailability write FAvailability;
    property Behavior: TMockSubmissionBehavior read FBehavior write FBehavior;
    property DashboardCapabilityQueries: Integer read FCapabilityQueries;
    property InvocationCount: Integer read FInvocationCount;
    property ExternalAcceptanceCount: Integer read FExternalAcceptanceCount;
    property RejectedBeforeAcceptanceCount: Integer read FRejectedBeforeAcceptanceCount;
    property CancellationRequestCount: Integer read FCancellationCount;
    property SpoolerRestartCount: Integer read FSpoolerRestartCount;
    property SpoolCancellationAccepted: Boolean read FSpoolCancellationAccepted
      write FSpoolCancellationAccepted;
    property SubmissionCount: Integer read FCounter;
    function SubmissionAt(Index: Integer): TMockSubmissionRecord;
    constructor Create(const Clock: IPrinterClock;
      const Injector: IPrintFailureInjector = nil;
      const Barrier: IPrintSynchronizationBarrier = nil);
    procedure SetBehaviorSequence(const Values: TArray<TMockSubmissionBehavior>);
    procedure SimulateSpoolerRestart;
    procedure SimulatePrinterDisconnect;
    procedure ReconnectPrinter;
    function Capabilities(const Request: TPrintSubmissionRequest): TPrinterCapabilitySnapshot;
    function Submit(const Request: TPrintSubmissionRequest): TPrintSubmissionReceipt;
    function Observe(const CorrelationTag: string; ExternalJobID: Int64): TPrinterObservation;
    function Cancel(const Request: TPrintCancellationRequest): TPrintCancellationResult;
  end;

implementation

function JoinText(const Values: TArray<string>): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Values) do
  begin
    if I > 0 then Result := Result + ';';
    Result := Result + Values[I];
  end;
end;

constructor TMockPrinterClock.Create(const StartUtc: TDateTime);
begin
  inherited Create;
  FNowUtc := StartUtc;
end;

function TMockPrinterClock.NowUtc: TDateTime;
begin
  Result := FNowUtc;
end;

procedure TMockPrinterClock.AdvanceMilliseconds(Milliseconds: Int64);
begin
  FNowUtc := FNowUtc + Milliseconds / (24.0 * 60.0 * 60.0 * 1000.0);
end;

procedure TMockPrinterClock.AdvanceSeconds(Seconds: Integer);
begin
  AdvanceMilliseconds(Int64(Seconds) * 1000);
end;

procedure TMockPrinterClock.SetUtc(const Value: TDateTime);
begin
  FNowUtc := Value;
end;

constructor TMockFailureInjector.Create;
begin
  inherited Create;
  FEnabled := False;
  FillChar(FCounts, SizeOf(FCounts), 0);
end;

procedure TMockFailureInjector.AppendLog(const Text: string);
begin
  SetLength(FLog, Length(FLog) + 1);
  FLog[High(FLog)] := Text;
end;

procedure TMockFailureInjector.FailOnce(Point: TPrintFailurePoint;
  Occurrence: Integer; const Detail: string);
begin
  FPoint := Point;
  FTargetOccurrence := Occurrence;
  FDetail := Detail;
  FEnabled := True;
end;

procedure TMockFailureInjector.Disable;
begin
  FEnabled := False;
end;

procedure TMockFailureInjector.Checkpoint(Point: TPrintFailurePoint;
  const Detail: string);
var
  Text: string;
begin
  Inc(FCounts[Point]);
  Text := PrintFailurePointCode(Point);
  if Detail <> '' then Text := Text + ':' + Detail;
  AppendLog(Text);
  if FEnabled and (Point = FPoint) and (FCounts[Point] = FTargetOccurrence) then
  begin
    if FDetail <> '' then Text := FDetail
    else Text := Detail;
    raise EInjectedPrintFailure.Create(Point, Text);
  end;
end;

function TMockFailureInjector.Count(Point: TPrintFailurePoint): Integer;
begin
  Result := FCounts[Point];
end;

function TMockFailureInjector.LogText: string;
begin
  Result := JoinText(FLog);
end;

constructor TMockBarrierEntry.Create;
begin
  inherited Create;
  Arrived := TEvent.Create(nil, True, False, '');
  Release := TEvent.Create(nil, True, False, '');
end;

destructor TMockBarrierEntry.Destroy;
begin
  Arrived.Free;
  Release.Free;
  inherited;
end;

constructor TMockSynchronizationBarrier.Create(AutoRelease: Boolean);
begin
  inherited Create;
  FAutoRelease := AutoRelease;
  FLock := TCriticalSection.Create;
  FEntries := TDictionary<string, TMockBarrierEntry>.Create;
end;

destructor TMockSynchronizationBarrier.Destroy;
var
  Entry: TMockBarrierEntry;
begin
  if FEntries <> nil then
  begin
    for Entry in FEntries.Values do Entry.Free;
    FEntries.Free;
  end;
  FLock.Free;
  inherited;
end;

function TMockSynchronizationBarrier.EntryFor(const Name: string): TMockBarrierEntry;
var
  Existing: TMockBarrierEntry;
begin
  if FEntries.TryGetValue(Name, Existing) then
    Result := Existing
  else
  begin
    Result := TMockBarrierEntry.Create;
    FEntries.Add(Name, Result);
  end;
end;

procedure TMockSynchronizationBarrier.AppendLog(const Name: string);
begin
  SetLength(FLog, Length(FLog) + 1);
  FLog[High(FLog)] := Name;
end;

procedure TMockSynchronizationBarrier.Wait(const Name: string);
var
  Entry: TMockBarrierEntry;
  Signals: TWaitResult;
begin
  FLock.Enter;
  try
    Entry := EntryFor(Name);
    Inc(Entry.WaitCount);
    AppendLog(Name);
    Entry.Arrived.SetEvent;
    if FAutoRelease then Entry.Release.SetEvent;
  finally
    FLock.Leave;
  end;
  Signals := Entry.Release.WaitFor(10000);
  if Signals <> wrSignaled then
    raise EPrintBackendError.Create('Deterministic barrier timed out: ' + Name);
end;

procedure TMockSynchronizationBarrier.Release(const Name: string);
var
  Entry: TMockBarrierEntry;
begin
  FLock.Enter;
  try
    if FEntries.TryGetValue(Name, Entry) then Entry.Release.SetEvent;
  finally
    FLock.Leave;
  end;
end;

function TMockSynchronizationBarrier.WaitUntilArrived(const Name: string;
  TimeoutMs: Integer): Boolean;
var
  Entry: TMockBarrierEntry;
  Found: Boolean;
begin
  FLock.Enter;
  try
    Found := FEntries.TryGetValue(Name, Entry);
  finally
    FLock.Leave;
  end;
  Result := Found and (Entry.Arrived.WaitFor(TimeoutMs) = wrSignaled);
end;

function TMockSynchronizationBarrier.ArrivalCount(const Name: string): Integer;
var
  Entry: TMockBarrierEntry;
begin
  Result := 0;
  FLock.Enter;
  try
    if FEntries.TryGetValue(Name, Entry) then Result := Entry.WaitCount;
  finally
    FLock.Leave;
  end;
end;

function TMockSynchronizationBarrier.LogText: string;
begin
  Result := JoinText(FLog);
end;

constructor TMockPrinterBackend.Create(const Clock: IPrinterClock;
  const Injector: IPrintFailureInjector; const Barrier: IPrintSynchronizationBarrier);
begin
  inherited Create;
  if Clock = nil then raise EPrintBackendError.Create('A printer clock is required.');
  FClock := Clock;
  FInjector := Injector;
  FBarrier := Barrier;
  FAvailability := paAvailable;
  FBehavior := msbAccept;
  FBehaviorIndex := 0;
  FLastRestartSequence := 0;
  ProfileID := 1;
  ProfileRevision := 1;
  BackendName := 'WINDOWS';
  QueueName := 'MOCK';
  Model := 'Synthetic mock printer';
  Media := 'GAP';
  ThermalMode := 'TRANSFER';
  WidthUm := 150000;
  HeightUm := 100000;
  GapUm := 3000;
  DotsPerMmX := 12;
  DotsPerMmY := 12;
  Orientation := 0;
end;

procedure TMockPrinterBackend.SetBehaviorSequence(
  const Values: TArray<TMockSubmissionBehavior>);
begin
  FBehaviorSequence := Copy(Values);
  FBehaviorIndex := 0;
end;

function TMockPrinterBackend.NextBehavior: TMockSubmissionBehavior;
begin
  if Length(FBehaviorSequence) = 0 then Exit(FBehavior);
  if FBehaviorIndex < Length(FBehaviorSequence) then
  begin
    Result := FBehaviorSequence[FBehaviorIndex];
    Inc(FBehaviorIndex);
  end
  else
    Result := FBehaviorSequence[High(FBehaviorSequence)];
end;

procedure TMockPrinterBackend.Checkpoint(Point: TPrintFailurePoint; const Detail: string);
begin
  if FBarrier <> nil then FBarrier.Wait(PrintFailurePointCode(Point));
  if FInjector <> nil then FInjector.Checkpoint(Point, Detail);
end;

function TMockPrinterBackend.MakeReceipt(State: TPrintSubmissionState;
  AcceptedExternally, CallOccurred: Boolean; ExternalJobID, BytesAccepted: Int64;
  const Detail: string): TPrintSubmissionReceipt;
begin
  Result := Default(TPrintSubmissionReceipt);
  Result.State := State;
  Result.AcceptedExternally := AcceptedExternally;
  Result.CallOccurred := CallOccurred;
  Result.ExternalJobID := ExternalJobID;
  Result.BytesAccepted := BytesAccepted;
  Result.SubmittedUtc := FClock.NowUtc;
  Result.Detail := Detail;
end;

procedure TMockPrinterBackend.AddRecord(const Request: TPrintSubmissionRequest;
  const Receipt: TPrintSubmissionReceipt; Accepted: Boolean;
  ExternalJobID: Int64; Sequence: Integer);
var
  RecordValue: TMockSubmissionRecord;
begin
  RecordValue := Default(TMockSubmissionRecord);
  RecordValue.LogicalJobID := Request.LogicalJobID;
  RecordValue.AttemptID := Request.AttemptID;
  RecordValue.DispatchID := Request.DispatchID;
  RecordValue.LabelID := Request.LabelID;
  RecordValue.CopyNumber := Request.CopyNumber;
  RecordValue.CorrelationTag := Request.CorrelationTag;
  RecordValue.ProofSHA256 := Request.ProofSHA256;
  RecordValue.QueueName := Request.QueueName;
  RecordValue.ProfileID := Request.ProfileID;
  RecordValue.ProfileRevision := Request.ProfileRevision;
  RecordValue.SubmissionSequence := Sequence;
  RecordValue.AcceptedExternally := Accepted;
  RecordValue.ResultReturned := Receipt.State;
  RecordValue.ExternalJobID := ExternalJobID;
  RecordValue.BytesAccepted := Receipt.BytesAccepted;
  RecordValue.SubmittedUtc := Receipt.SubmittedUtc;
  SetLength(FRecords, Length(FRecords) + 1);
  FRecords[High(FRecords)] := RecordValue;
  Inc(FCounter);
end;

function TMockPrinterBackend.SubmissionAt(Index: Integer): TMockSubmissionRecord;
begin
  if (Index < 0) or (Index >= Length(FRecords)) then
    raise EPrintBackendError.Create('Mock submission record index is out of range.');
  Result := FRecords[Index];
end;

function TMockPrinterBackend.Capabilities(
  const Request: TPrintSubmissionRequest): TPrinterCapabilitySnapshot;
begin
  Inc(FCapabilityQueries);
  Result := Default(TPrinterCapabilitySnapshot);
  Result.ProfileID := ProfileID;
  Result.ProfileRevision := ProfileRevision;
  Result.Backend := BackendName;
  Result.QueueName := QueueName;
  Result.Model := Model;
  Result.Media := Media;
  Result.ThermalMode := ThermalMode;
  Result.WidthUm := WidthUm;
  Result.HeightUm := HeightUm;
  Result.GapUm := GapUm;
  Result.DotsPerMmX := DotsPerMmX;
  Result.DotsPerMmY := DotsPerMmY;
  Result.Orientation := Orientation;
  Result.Availability := FAvailability;
  Result.Available := FAvailability = paAvailable;
  Result.CapturedUtc := FClock.NowUtc;
  Result.Detail := PrinterAvailabilityCode(FAvailability);
end;

function TMockPrinterBackend.Submit(
  const Request: TPrintSubmissionRequest): TPrintSubmissionReceipt;
var
  Behavior: TMockSubmissionBehavior;
  Snapshot: TPrinterCapabilitySnapshot;
  Accepted, ReturnAccepted: Boolean;
  State: TPrintSubmissionState;
  Sequence, ExternalJobID: Integer;
  IntExternalJobID: Int64;
  Detail: string;
  BytesReturned: Int64;
  MatchReason: string;
begin
  ValidatePrintSubmissionRequest(Request);
  Inc(FInvocationCount);
  Snapshot := Capabilities(Request);
  MatchReason := CapabilityMismatchReason(Snapshot, Request);
  if MatchReason <> '' then
  begin
    Inc(FRejectedBeforeAcceptanceCount);
    Sequence := Length(FRecords) + 1;
    Result := MakeReceipt(pssRejectedBeforeAcceptance, False, True, 0, 0,
      'Preflight rejected: ' + MatchReason);
    Result.CorrelationTag := Request.CorrelationTag;
    Result.QueueName := Request.QueueName;
    AddRecord(Request, Result, False, 0, Sequence);
    Exit;
  end;

  Behavior := NextBehavior;
  if Behavior = msbRejectBeforeAcceptance then
  begin
    Inc(FRejectedBeforeAcceptanceCount);
    Sequence := Length(FRecords) + 1;
    Result := MakeReceipt(pssRejectedBeforeAcceptance, False, True, 0, 0,
      'Simulated rejection before external acceptance.');
    Result.CorrelationTag := Request.CorrelationTag;
    Result.QueueName := Request.QueueName;
    AddRecord(Request, Result, False, 0, Sequence);
    Exit;
  end;

  Checkpoint(fpDuringSimulatedTransmission, Request.CorrelationTag);

  Accepted := Behavior in [msbAccept, msbAcceptThenLoseAcknowledgement,
    msbAcceptThenTimeout, msbAcceptThenDisconnect];
  Sequence := Length(FRecords) + 1;
  ExternalJobID := 0;
  if Accepted then
  begin
    ExternalJobID := 900000 + Sequence;
    Inc(FExternalAcceptanceCount);
  end;

  ReturnAccepted := False;
  IntExternalJobID := 0;
  BytesReturned := 0;
  Detail := '';
  case Behavior of
    msbAccept:
      begin
        State := pssAccepted;
        ReturnAccepted := True;
        IntExternalJobID := ExternalJobID;
        BytesReturned := Length(Request.ProofBytes);
        Detail := 'Accepted by simulated spooler.';
      end;
    msbPartialSubmission:
      begin
        State := pssPartialSubmission;
        BytesReturned := Length(Request.ProofBytes) div 2;
        Detail := 'Simulated partial transmission; external effect is unconfirmed.';
      end;
    msbTimeout:
      begin
        State := pssTimeout;
        Detail := 'Simulated submission timeout; external effect is unknown.';
      end;
    msbUnknown:
      begin
        State := pssUnknown;
        Detail := 'Simulated unknown submission outcome.';
      end;
    msbAcceptThenLoseAcknowledgement:
      begin
        State := pssUnknown;
        Detail := 'Simulated external acceptance with lost acknowledgement.';
      end;
    msbAcceptThenTimeout:
      begin
        State := pssTimeout;
        Detail := 'Simulated external acceptance followed by timeout.';
      end;
    msbAcceptThenDisconnect:
      begin
        State := pssUnknown;
        Detail := 'Simulated external acceptance followed by disconnection.';
        FAvailability := paDisconnected;
      end;
  else
    begin
      State := pssUnknown;
      Detail := 'Unhandled simulated behavior.';
    end;
  end;

  Result := MakeReceipt(State, ReturnAccepted, True, IntExternalJobID,
    BytesReturned, Detail);
  Result.CorrelationTag := Request.CorrelationTag;
  Result.QueueName := Request.QueueName;
  AddRecord(Request, Result, Accepted, ExternalJobID, Sequence);
  if Accepted then Checkpoint(fpAfterSimulatedExternalAcceptance, Request.CorrelationTag);
  Checkpoint(fpBeforeReceiptDelivery, Request.CorrelationTag);
end;

function TMockPrinterBackend.Observe(const CorrelationTag: string;
  ExternalJobID: Int64): TPrinterObservation;
var
  I: Integer;
  Candidate: TMockSubmissionRecord;
  Found: Boolean;
begin
  Result := Default(TPrinterObservation);
  Result.CorrelationTag := CorrelationTag;
  Result.ExternalJobID := ExternalJobID;
  Result.ObservedUtc := FClock.NowUtc;
  Found := False;
  Candidate := Default(TMockSubmissionRecord);
  for I := High(FRecords) downto 0 do
    if FRecords[I].AcceptedExternally and (FRecords[I].CorrelationTag = CorrelationTag) and
       ((ExternalJobID = 0) or (FRecords[I].ExternalJobID = ExternalJobID)) then
    begin
      Candidate := FRecords[I];
      Found := True;
      Break;
    end;
  if not Found then
  begin
    Result.Kind := pokAbsent;
    Result.Detail := 'No matching simulated spool job; absence is inconclusive.';
    Exit;
  end;
  Result.ExternalJobID := Candidate.ExternalJobID;
  Result.QueueName := Candidate.QueueName;
  if Candidate.SubmissionSequence <= FLastRestartSequence then
  begin
    Result.Kind := pokUnknown;
    Result.Detail := 'Simulated spooler restarted; existing spool identity is inconclusive.';
  end
  else
  begin
    Result.Kind := pokPresent;
    Result.Detail := 'Accepted by simulated spooler; physical output is separate.';
  end;
end;

function TMockPrinterBackend.Cancel(
  const Request: TPrintCancellationRequest): TPrintCancellationResult;
begin
  Inc(FCancellationCount);
  Result := Default(TPrintCancellationResult);
  Result.Requested := True;
  Result.Accepted := FSpoolCancellationAccepted;
  Result.Detail := 'Best-effort simulated spool cancellation; external acceptance and physical outcome are unchanged.';
end;

procedure TMockPrinterBackend.SimulateSpoolerRestart;
begin
  Inc(FSpoolerRestartCount);
  FLastRestartSequence := Length(FRecords);
end;

procedure TMockPrinterBackend.SimulatePrinterDisconnect;
begin
  FAvailability := paDisconnected;
end;

procedure TMockPrinterBackend.ReconnectPrinter;
begin
  if FAvailability = paDisconnected then FAvailability := paAvailable;
end;

end.

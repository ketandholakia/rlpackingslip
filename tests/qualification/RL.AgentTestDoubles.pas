unit RL.AgentTestDoubles;

interface

uses
  System.SysUtils,
  System.SyncObjs,
  RL.PrintBackend,
  RL.PrintAgent,
  RL.PrintAgentConfig,
  RL.PrintAgentPorts,
  RL.PrintAgentQueueContract,
  RL.PhysicalTestMode,
  RL.PrintRecovery,
  RL.MockPrintQueue;

type
  TFakeAgentLease = class;

  TFakeAgentHostLock = class(TInterfacedObject, IPrintAgentHostLock)
  public
    Busy, LeaseHeld: Boolean;
    AcquireCount, ReleaseCount: Integer;
    Events: string;
    function TryAcquire: IPrintAgentLease;
  end;

  TFakeAgentLease = class(TInterfacedObject, IPrintAgentLease)
  private
    FHost: TFakeAgentHostLock;
  public
    constructor Create(Host: TFakeAgentHostLock);
    destructor Destroy; override;
  end;

  TFakePhysicalTestGate = class(TInterfacedObject, IPhysicalTestGate)
  public
    BeforeClaimCount, CandidateCount, ClaimedCount, BeginSendCount: Integer;
    // When set, the gate maintains a ledger like the real file guard: BeginSend
    // counts the send and marks it unresolved before the physical output, and
    // the Confirm calls resolve it. Status reports the modeled values.
    ModelLedger: Boolean;
    LedgerSentLabels, LedgerMaxLabels: Integer;
    LedgerUnresolved: Boolean;
    function Active: Boolean;
    function NoticeText: string;
    function SessionSnapshot: TPhysicalTestSession;
    procedure CheckSession;
    procedure CheckBinding(const QueueName, HostName: string;
      ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
    procedure CheckBeforeClaim;
    procedure CheckTarget(const QueueName: string; ProfileID: Int64;
      ProfileRevision: Integer; const BindingHash: string);
    procedure CheckSubmission(const QueueName, HostName: string;
      ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string;
      LabelCount: Integer; const RequestUUID: string = '');
    procedure ReserveSubmission(const Reservation: TPhysicalTestReservation);
    procedure BindSubmission(const RequestUUID, Fingerprint: string; JobID: Int64);
    procedure CheckCandidateAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure CheckClaimedAttempt(const Target: TPhysicalTestAttemptTarget);
    procedure BeginSend(const Target: TPhysicalTestAttemptTarget);
    procedure ConfirmAccepted(AttemptID: Int64);
    procedure ConfirmUnknown(AttemptID: Int64; const Detail: string);
    function Status: TPhysicalTestStatus;
  end;

  TFakeTestBackendProvider = class(TInterfacedObject, IPhysicalTestBackendProvider)
  public
    Refuse: Boolean;
    Backend: IPrinterBackend;
    ResolveCount: Integer;
    function ResolveBackend(const Claim: TQueueClaim;
      const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
      out Detail: string): Boolean;
  end;

  TFakeAgentQueueConnection = class(TInterfacedObject, IPrintAgentQueueConnection)
  private
    FQueue: TMockPrintQueue;
    FCapabilities: TAgentQueueCapabilities;
    FNextAttemptError, FClaimError, FArmError, FHeartbeatError: TQueueErrorKind;
    FHasNextAttemptError, FHasClaimError, FHasArmError, FHasHeartbeatError: Boolean;
    FInspectGeneration: Int64;
    FLastHeartbeatGeneration: Int64;
    FHeartbeatCount, FInspectCount, FNextAttemptCount, FClaimCount, FArmCount,
    FFinishCount, FReadCount: Integer;
  public
    Startup: TAgentStartupInspection;
    constructor Create(Queue: TMockPrintQueue);

    property Queue: TMockPrintQueue read FQueue;
    property Capabilities: TAgentQueueCapabilities read FCapabilities write FCapabilities;
    property HeartbeatCount: Integer read FHeartbeatCount;
    property InspectCount: Integer read FInspectCount;
    property NextAttemptCount: Integer read FNextAttemptCount;
    property ClaimCount: Integer read FClaimCount;
    property ArmCount: Integer read FArmCount;
    property FinishCount: Integer read FFinishCount;
    property ReadCount: Integer read FReadCount;
    property LastHeartbeatGeneration: Int64 read FLastHeartbeatGeneration;
    property InspectGeneration: Int64 read FInspectGeneration;
    procedure FailHeartbeat(Kind: TQueueErrorKind);
    procedure FailNextAttempt(Kind: TQueueErrorKind);
    procedure FailClaim(Kind: TQueueErrorKind);
    procedure FailArm(Kind: TQueueErrorKind);
    procedure PublishHeartbeat(Generation: Int64);
    function ProbeClaim(Generation: Int64): TClaimProbeResult;
    function InspectStartup(Generation: Int64): TAgentStartupInspection;
    function SupportedCapabilities: TAgentQueueCapabilities;
    function QueueContractDetail: string;
    function NextAttempt(Generation: Int64; out AttemptID: Int64): Boolean;
    function Claim(AttemptID: Int64; Generation: Int64; const Epoch: string): TQueueClaim;
    function ReadMaterial(const Claim: TQueueClaim; Generation: Int64): TQueuedPrintMaterial;
    function Arm(const Claim: TQueueClaim; Generation: Int64;
      const BindingHash: string): TQueueAuthorization;
    procedure Finish(const Claim: TQueueClaim; Generation: Int64;
      const Authorization: TQueueAuthorization; State: TQueueAttemptState;
      const QueueName, DocumentTag: string; ExternalJobID, BytesAccepted: Int64;
      const ErrorText: string);
    function TryStoredReceipt(const Claim: TQueueClaim; Generation: Int64): TQueueStoredReceipt;
    function AttemptState(AttemptID: Int64): TQueueAttemptState;
    function InspectAttempt(AttemptID: Int64): TQueueAttemptIdentity;
  end;

  TFakeAgentQueueFactory = class(TInterfacedObject, IPrintAgentQueueConnectionFactory)
  public
    Connection: IPrintAgentQueueConnection;
    OpenCount: Integer;
    FailOpen: Boolean;
    UseOpenError: Boolean;
    OpenErrorKind: TQueueErrorKind;
    OpenErrorDetail: string;
    Events: string;
    function Open: IPrintAgentQueueConnection;
  end;

  TDeterministicDelay = class(TInterfacedObject, IPrintAgentDelay)
  public
    Requested: TArray<Integer>;
    WaitCount: Integer;
    BlockOnCancellation: Boolean;
    Started: TEvent;
    constructor Create(Blocking: Boolean = False);
    destructor Destroy; override;
    function Wait(Milliseconds: Integer;
      const Cancellation: IPrintAgentCancellation): Boolean;
  end;

function ExampleAgentConfiguration(const Epoch: string = '10000000-0000-4000-8000-000000000001';
  Generation: Int64 = 7): TAgentConfiguration;

implementation

function ExampleAgentConfiguration(const Epoch: string;
  Generation: Int64): TAgentConfiguration;
begin
  Result := DefaultAgentConfiguration;
  Result.DatabaseProfile.Host := '127.0.0.1';
  Result.DatabaseProfile.Port := 3050;
  Result.DatabaseProfile.DatabaseAlias := 'RL_AGENT_TEST';
  Result.DatabaseProfile.ExpectedDatabaseIdentity := '{10000000-0000-4000-8000-0000000000AA}';
  Result.DatabaseProfile.VendorLibraryPath := 'C:\Firebird\fbclient.dll';
  Result.DatabaseProfile.CredentialKey := 'rl-agent-test';
  Result.DatabaseProfile.RoleName := 'RL_AGENT';
  Result.DatabaseProfile.RestoreEpoch := Epoch;
  Result.DatabaseProfile.ConnectTimeoutSeconds := 5;
  Result.DatabaseProfile.CommandTimeoutSeconds := 5;
  Result.AgentIdentity := 'agent-01';
  Result.HostIdentity := 'print-host-01';
  Result.Generation := Generation;
  Result.PrinterProfileID := 1;
  Result.PrinterProfileRevision := 1;
end;

function TFakeAgentHostLock.TryAcquire: IPrintAgentLease;
begin
  Inc(AcquireCount);
  Events := Events + 'lock;';
  Result := nil;
  if Busy or LeaseHeld then
  begin
    Events := Events + 'busy;';
    Exit;
  end;
  LeaseHeld := True;
  Result := TFakeAgentLease.Create(Self);
end;

constructor TFakeAgentLease.Create(Host: TFakeAgentHostLock);
begin
  inherited Create;
  FHost := Host;
end;

destructor TFakeAgentLease.Destroy;
begin
  Inc(FHost.ReleaseCount);
  FHost.LeaseHeld := False;
  FHost.Events := FHost.Events + 'unlock;';
  inherited;
end;

function TFakePhysicalTestGate.Active: Boolean;
begin
  Result := True;
end;

function TFakePhysicalTestGate.NoticeText: string;
begin
  Result := 'TEST PRINTING ACTIVE';
end;

function TFakePhysicalTestGate.SessionSnapshot: TPhysicalTestSession;
begin
  Result := Default(TPhysicalTestSession);
end;

procedure TFakePhysicalTestGate.CheckSession;
begin
end;

procedure TFakePhysicalTestGate.CheckBinding(const QueueName, HostName: string;
  ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
begin
end;

procedure TFakePhysicalTestGate.CheckBeforeClaim;
begin
  Inc(BeforeClaimCount);
end;

procedure TFakePhysicalTestGate.CheckTarget(const QueueName: string;
  ProfileID: Int64; ProfileRevision: Integer; const BindingHash: string);
begin
end;

procedure TFakePhysicalTestGate.CheckSubmission(const QueueName,
  HostName: string; ProfileID: Int64; ProfileRevision: Integer;
  const BindingHash: string; LabelCount: Integer; const RequestUUID: string);
begin
end;

procedure TFakePhysicalTestGate.ReserveSubmission(
  const Reservation: TPhysicalTestReservation);
begin
end;

procedure TFakePhysicalTestGate.BindSubmission(const RequestUUID,
  Fingerprint: string; JobID: Int64);
begin
end;

procedure TFakePhysicalTestGate.CheckCandidateAttempt(
  const Target: TPhysicalTestAttemptTarget);
begin
  Inc(CandidateCount);
end;

procedure TFakePhysicalTestGate.CheckClaimedAttempt(
  const Target: TPhysicalTestAttemptTarget);
begin
  Inc(ClaimedCount);
end;

procedure TFakePhysicalTestGate.BeginSend(
  const Target: TPhysicalTestAttemptTarget);
begin
  Inc(BeginSendCount);
  if ModelLedger then
  begin
    Inc(LedgerSentLabels);
    LedgerUnresolved := True;
  end;
end;

procedure TFakePhysicalTestGate.ConfirmAccepted(AttemptID: Int64);
begin
  if ModelLedger then LedgerUnresolved := False;
end;

procedure TFakePhysicalTestGate.ConfirmUnknown(AttemptID: Int64;
  const Detail: string);
begin
  if ModelLedger then LedgerUnresolved := False;
end;

function TFakePhysicalTestGate.Status: TPhysicalTestStatus;
begin
  Result := Default(TPhysicalTestStatus);
  Result.LedgerReady := True;
  if ModelLedger then
  begin
    Result.SentLabels := LedgerSentLabels;
    Result.MaxLabels := LedgerMaxLabels;
    Result.Unresolved := LedgerUnresolved;
  end;
end;

function TFakeTestBackendProvider.ResolveBackend(const Claim: TQueueClaim;
  const Material: TQueuedPrintMaterial; out Backend: IPrinterBackend;
  out Detail: string): Boolean;
begin
  Inc(ResolveCount);
  if Refuse then
  begin
    Backend := nil;
    Detail := 'The approved test printer is not connected for this attempt.';
    Result := False;
  end
  else
  begin
    Backend := Self.Backend;
    Detail := '';
    Result := True;
  end;
end;

constructor TFakeAgentQueueConnection.Create(Queue: TMockPrintQueue);
begin
  inherited Create;
  FQueue := Queue;
  FCapabilities := [aqcHeartbeat, aqcGateInspection, aqcAgentRegistration,
    aqcAttemptStatus, aqcOwnershipRelease, aqcSubmissionIdentity];
  Startup := Default(TAgentStartupInspection);
  Startup.Status := assClean;
  Startup.Detail := 'clean';
end;

procedure TFakeAgentQueueConnection.FailHeartbeat(Kind: TQueueErrorKind);
begin
  FHasHeartbeatError := True;
  FHeartbeatError := Kind;
end;

procedure TFakeAgentQueueConnection.FailNextAttempt(Kind: TQueueErrorKind);
begin
  FHasNextAttemptError := True;
  FNextAttemptError := Kind;
end;

procedure TFakeAgentQueueConnection.FailClaim(Kind: TQueueErrorKind);
begin
  FHasClaimError := True;
  FClaimError := Kind;
end;

procedure TFakeAgentQueueConnection.FailArm(Kind: TQueueErrorKind);
begin
  FHasArmError := True;
  FArmError := Kind;
end;

procedure TFakeAgentQueueConnection.PublishHeartbeat(Generation: Int64);
begin
  Inc(FHeartbeatCount);
  FLastHeartbeatGeneration := Generation;
  if FHasHeartbeatError then
  begin
    FHasHeartbeatError := False;
    raise EPrintQueueError.Create(FHeartbeatError, 'fixture heartbeat failure');
  end;
  if (Generation <= 0) or (Generation <> FQueue.CurrentGeneration) then
    raise EPrintQueueError.Create(qekStaleGeneration, 'fixture generation mismatch');
end;

function TFakeAgentQueueConnection.ProbeClaim(Generation: Int64): TClaimProbeResult;
begin
  Result := cpNoCandidate;
end;

function TFakeAgentQueueConnection.InspectStartup(Generation: Int64): TAgentStartupInspection;
begin
  Inc(FInspectCount);
  FInspectGeneration := Generation;
  Result := Startup;
end;

function TFakeAgentQueueConnection.SupportedCapabilities: TAgentQueueCapabilities;
begin
  Result := FCapabilities;
end;

function TFakeAgentQueueConnection.QueueContractDetail: string;
begin
  if (RequiredAgentCapabilities - FCapabilities) <> [] then
    Result := 'fixture missing capabilities'
  else
    Result := 'fixture complete capabilities';
end;

function TFakeAgentQueueConnection.NextAttempt(Generation: Int64;
  out AttemptID: Int64): Boolean;
begin
  Inc(FNextAttemptCount);
  if FHasNextAttemptError then
  begin
    FHasNextAttemptError := False;
    raise EPrintQueueError.Create(FNextAttemptError, 'fixture next-attempt failure');
  end;
  Result := FQueue.NextAttempt(Generation, AttemptID);
end;

function TFakeAgentQueueConnection.Claim(AttemptID: Int64; Generation: Int64;
  const Epoch: string): TQueueClaim;
begin
  Inc(FClaimCount);
  if FHasClaimError then
  begin
    FHasClaimError := False;
    raise EPrintQueueError.Create(FClaimError, 'fixture claim failure');
  end;
  Result := FQueue.Claim(AttemptID, Generation, Epoch);
end;

function TFakeAgentQueueConnection.ReadMaterial(const Claim: TQueueClaim;
  Generation: Int64): TQueuedPrintMaterial;
begin
  Inc(FReadCount);
  Result := FQueue.ReadMaterial(Claim, Generation);
end;

function TFakeAgentQueueConnection.Arm(const Claim: TQueueClaim;
  Generation: Int64; const BindingHash: string): TQueueAuthorization;
begin
  Inc(FArmCount);
  if FHasArmError then
  begin
    FHasArmError := False;
    raise EPrintQueueError.Create(FArmError, 'fixture arm failure');
  end;
  Result := FQueue.Arm(Claim, Generation, BindingHash);
end;

procedure TFakeAgentQueueConnection.Finish(const Claim: TQueueClaim;
  Generation: Int64; const Authorization: TQueueAuthorization;
  State: TQueueAttemptState; const QueueName, DocumentTag: string;
  ExternalJobID, BytesAccepted: Int64; const ErrorText: string);
begin
  Inc(FFinishCount);
  FQueue.Finish(Claim, Generation, Authorization, State, QueueName, DocumentTag,
    ExternalJobID, BytesAccepted, ErrorText);
end;

function TFakeAgentQueueConnection.TryStoredReceipt(const Claim: TQueueClaim;
  Generation: Int64): TQueueStoredReceipt;
begin
  Result := FQueue.TryStoredReceipt(Claim, Generation);
end;

function TFakeAgentQueueConnection.AttemptState(AttemptID: Int64): TQueueAttemptState;
begin
  Result := FQueue.AttemptState(AttemptID);
end;

function TFakeAgentQueueConnection.InspectAttempt(AttemptID: Int64): TQueueAttemptIdentity;
begin
  Result := FQueue.InspectAttempt(AttemptID);
end;

function TFakeAgentQueueFactory.Open: IPrintAgentQueueConnection;
begin
  Inc(OpenCount);
  Events := Events + 'open;';
  if UseOpenError then
    raise EPrintQueueError.Create(OpenErrorKind, OpenErrorDetail);
  if FailOpen then
    raise Exception.Create('fixture queue open failure');
  Result := Connection;
end;

constructor TDeterministicDelay.Create(Blocking: Boolean);
begin
  inherited Create;
  BlockOnCancellation := Blocking;
  if Blocking then Started := TEvent.Create(nil, True, False, '');
end;

destructor TDeterministicDelay.Destroy;
begin
  Started.Free;
  inherited;
end;

function TDeterministicDelay.Wait(Milliseconds: Integer;
  const Cancellation: IPrintAgentCancellation): Boolean;
var
  Count: Integer;
begin
  Count := Length(Requested);
  SetLength(Requested, Count + 1);
  Requested[Count] := Milliseconds;
  Inc(WaitCount);
  if (Cancellation <> nil) and Cancellation.IsRequested then Exit(False);
  if BlockOnCancellation and (Started <> nil) then Started.SetEvent;
  if (Cancellation <> nil) and BlockOnCancellation then
    Result := not Cancellation.WaitCancelled(5000)
  else
    Result := True;
end;

end.

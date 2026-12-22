unit RL.PrintStatusController;

interface

uses
  System.SysUtils,
  RL.PrintCenterModels,
  RL.PrintOperationalStatus,
  RL.PrintReadiness;

const
  OperationalStatusBasePollIntervalMs = 5000;
  OperationalStatusMaxPollIntervalMs = 60000;

type
  TPrintStatusController = class
  private
    FReader: IPrintOperationalStatusReader;
    FAuth: TPrintCenterAuthorization;
    FPolicy: TPrintCenterProductionPolicy;
    FExpectedEpoch: string;
    FGeneration: Int64;
    FRefreshing: Boolean;
    FLastOutcome: TPrintOperationalReadOutcome;
    FLastDetail: string;
    FLastSnapshot: TPrintOperationalSnapshot;
    FLastBinding: TPrintCenterApprovedBinding;
    FLastReadiness: TPrintReadiness;
    FHasLastSuccessfulRefresh: Boolean;
    FLastSuccessfulRefreshUTC: TDateTime;
    FConsecutiveFailures: Integer;
    FRequestBindingHash: string;
    FSessionInvalidated: Boolean;
    function GetIsSnapshotStale: Boolean;
  public
    constructor Create(const Reader: IPrintOperationalStatusReader;
      const Auth: TPrintCenterAuthorization;
      const Policy: TPrintCenterProductionPolicy; const ExpectedEpoch: string);
    procedure ApplyAuthorization(const Auth: TPrintCenterAuthorization);
    procedure InvalidateSession;
    procedure ApplyLocalBindingChange(const Binding: TPrintCenterApprovedBinding);
    function BeginRequest(const BindingHash: string): Int64;
    procedure CancelRequests;
    function IsCurrentRequest(Token: Int64): Boolean;
    function RefreshStatus(Token: Int64; const BindingHash: string;
      const SelectedBinding: TPrintCenterApprovedBinding;
      out Readiness: TPrintReadiness): TPrintOperationalReadOutcome;
    function SuggestedPollIntervalMs: Integer;
    property ExpectedEpoch: string read FExpectedEpoch;
    property LastOutcome: TPrintOperationalReadOutcome read FLastOutcome;
    property LastDetail: string read FLastDetail;
    property LastSnapshot: TPrintOperationalSnapshot read FLastSnapshot;
    property LastReadiness: TPrintReadiness read FLastReadiness;
    property HasLastSuccessfulRefresh: Boolean read FHasLastSuccessfulRefresh;
    property LastSuccessfulRefreshUTC: TDateTime read FLastSuccessfulRefreshUTC;
    property ConsecutiveFailures: Integer read FConsecutiveFailures;
    property Refreshing: Boolean read FRefreshing;
    property IsSnapshotStale: Boolean read GetIsSnapshotStale;
  end;

implementation

uses
  RL.PrintRequestTypes;

function SameAuthorization(const Left, Right: TPrintCenterAuthorization): Boolean;
begin
  Result :=
    (Left.RoleName = Right.RoleName) and
    (Left.IsSupervisor = Right.IsSupervisor) and
    (Left.CanSearch = Right.CanSearch) and
    (Left.CanSelect = Right.CanSelect) and
    (Left.CanPreview = Right.CanPreview) and
    (Left.CanPrepare = Right.CanPrepare) and
    (Left.CanSubmit = Right.CanSubmit) and
    (Left.CanCancel = Right.CanCancel) and
    (Left.CanReconcile = Right.CanReconcile) and
    (Left.CanReissue = Right.CanReissue) and
    (Left.CanResolveJournal = Right.CanResolveJournal) and
    (Left.CanObservePhysical = Right.CanObservePhysical);
end;

constructor TPrintStatusController.Create(const Reader: IPrintOperationalStatusReader;
  const Auth: TPrintCenterAuthorization; const Policy: TPrintCenterProductionPolicy;
  const ExpectedEpoch: string);
begin
  inherited Create;
  if Reader = nil then raise EPrintRequest.Create(poValidationFailed);
  FReader := Reader;
  FAuth := Auth;
  FPolicy := Policy;
  FExpectedEpoch := UpperCase(Trim(ExpectedEpoch));
  FGeneration := 0;
  FRefreshing := False;
  FLastOutcome := posoUnavailable;
  FLastDetail := 'Operational status has not been refreshed.';
  FLastSnapshot := EmptyOperationalSnapshotFor(posoUnavailable);
  FLastBinding := Default(TPrintCenterApprovedBinding);
  FLastReadiness := EmptyPrintReadiness;
  FHasLastSuccessfulRefresh := False;
  FLastSuccessfulRefreshUTC := 0;
  FConsecutiveFailures := 0;
  FRequestBindingHash := '';
  FSessionInvalidated := False;
end;

function TPrintStatusController.GetIsSnapshotStale: Boolean;
begin
  Result := FSessionInvalidated or (FLastOutcome <> posoSuccess) or
    (not FHasLastSuccessfulRefresh);
end;

procedure TPrintStatusController.ApplyAuthorization(
  const Auth: TPrintCenterAuthorization);
var
  Changed: Boolean;
begin
  Changed := not SameAuthorization(FAuth, Auth);
  FAuth := Auth;
  if Changed then InvalidateSession;
end;

procedure TPrintStatusController.InvalidateSession;
begin
  Inc(FGeneration);
  FSessionInvalidated := True;
  FLastOutcome := posoStaleResult;
  FLastDetail := 'Session or authorization state changed; operational status refresh is required.';
  if FHasLastSuccessfulRefresh then
    FLastReadiness := EvaluatePrintReadiness(FLastSnapshot, FPolicy, FLastBinding,
      FRequestBindingHash, True)
  else
    FLastReadiness := EmptyPrintReadiness;
end;

procedure TPrintStatusController.ApplyLocalBindingChange(
  const Binding: TPrintCenterApprovedBinding);
begin
  Inc(FGeneration);
  FSessionInvalidated := True;
  FRequestBindingHash := NormalizeBindingHash(Binding.BindingHash);
  FLastBinding := Binding;
  FLastOutcome := posoStaleResult;
  FLastDetail := 'Binding selection changed; operational status refresh is required.';
  if FHasLastSuccessfulRefresh then
    FLastReadiness := EvaluatePrintReadiness(FLastSnapshot, FPolicy, Binding,
      FRequestBindingHash, True)
  else
    FLastReadiness := EmptyPrintReadiness;
end;

function TPrintStatusController.BeginRequest(const BindingHash: string): Int64;
begin
  Inc(FGeneration);
  FRequestBindingHash := NormalizeBindingHash(BindingHash);
  Result := FGeneration;
end;

procedure TPrintStatusController.CancelRequests;
begin
  Inc(FGeneration);
end;

function TPrintStatusController.IsCurrentRequest(Token: Int64): Boolean;
begin
  Result := (Token > 0) and (Token = FGeneration);
end;

function TPrintStatusController.RefreshStatus(Token: Int64;
  const BindingHash: string; const SelectedBinding: TPrintCenterApprovedBinding;
  out Readiness: TPrintReadiness): TPrintOperationalReadOutcome;
var
  Snapshot: TPrintOperationalSnapshot;
  LocalBinding: TPrintCenterApprovedBinding;
  NormalizedHash: string;
begin
  Readiness := EmptyPrintReadiness;
  LocalBinding := SelectedBinding;
  NormalizedHash := NormalizeBindingHash(BindingHash);
  if not IsCurrentRequest(Token) then
  begin
    Result := posoStaleResult;
    Exit;
  end;
  if not (FAuth.CanSearch or FAuth.CanPreview) then
  begin
    Inc(FConsecutiveFailures);
    FLastOutcome := posoPermissionDenied;
    FLastDetail := 'Authorized operator or supervisor access is required for operational status.';
    FLastSnapshot := EmptyOperationalSnapshotFor(posoPermissionDenied);
    FLastBinding := LocalBinding;
    FLastReadiness := EvaluatePrintReadiness(FLastSnapshot, FPolicy, LocalBinding,
      NormalizedHash, False);
    Readiness := FLastReadiness;
    Exit(posoPermissionDenied);
  end;
  if FRefreshing then
  begin
    Result := posoBusy;
    Readiness := EmptyPrintReadiness;
    Exit;
  end;
  FRefreshing := True;
  try
    try
      Snapshot := FReader.ReadStatus(NormalizedHash, FExpectedEpoch);
    except
      on E: Exception do
        Snapshot := EmptyOperationalSnapshotFor(posoUnavailable);
    end;
  finally
    FRefreshing := False;
  end;
  if not IsCurrentRequest(Token) then
  begin
    Result := posoStaleResult;
    Readiness := EmptyPrintReadiness;
    Exit;
  end;
  FRequestBindingHash := NormalizedHash;
  FLastBinding := LocalBinding;
  if Snapshot.Outcome <> posoSuccess then
  begin
    Inc(FConsecutiveFailures);
    FLastOutcome := Snapshot.Outcome;
    if Trim(Snapshot.SafeDetail) <> '' then
      FLastDetail := SafeOperationalText(Snapshot.SafeDetail)
    else
      FLastDetail := 'Operational status refresh failed: ' +
        PrintOperationalReadOutcomeCode(Snapshot.Outcome) + '.';
    if FHasLastSuccessfulRefresh then
    begin
      FLastReadiness := EvaluatePrintReadiness(FLastSnapshot, FPolicy, LocalBinding,
        NormalizedHash, True);
      Readiness := FLastReadiness;
      FLastOutcome := posoStaleResult;
      Exit(posoStaleResult);
    end;
    FLastSnapshot := Snapshot;
    FLastReadiness := EvaluatePrintReadiness(Snapshot, FPolicy, LocalBinding,
      NormalizedHash, True);
    Readiness := FLastReadiness;
    Exit(Snapshot.Outcome);
  end;
  if not Snapshot.DatabaseServerObserved or (Snapshot.ObservedUTC <= 0) then
  begin
    Inc(FConsecutiveFailures);
    FLastOutcome := posoContractGap;
    FLastDetail := 'Operational status response omitted the database server observation time.';
    FLastSnapshot := Snapshot;
    FLastReadiness := EvaluatePrintReadiness(Snapshot, FPolicy, LocalBinding,
      NormalizedHash, False);
    Readiness := FLastReadiness;
    Exit(posoContractGap);
  end;
  FLastSnapshot := Snapshot;
  FLastOutcome := posoSuccess;
  FLastDetail := 'Operational status refreshed from protected database state.';
  FLastSuccessfulRefreshUTC := Snapshot.ObservedUTC;
  FHasLastSuccessfulRefresh := True;
  FConsecutiveFailures := 0;
  FSessionInvalidated := False;
  FLastReadiness := EvaluatePrintReadiness(Snapshot, FPolicy, LocalBinding,
    NormalizedHash, False);
  Readiness := FLastReadiness;
  Result := posoSuccess;
end;

function TPrintStatusController.SuggestedPollIntervalMs: Integer;
var
  Exponent: Integer;
  Interval: Integer;
begin
  Interval := OperationalStatusBasePollIntervalMs;
  if FConsecutiveFailures > 0 then
  begin
    Exponent := FConsecutiveFailures - 1;
    if Exponent > 5 then Exponent := 5;
    Interval := OperationalStatusBasePollIntervalMs * (1 shl Exponent);
    if Interval > OperationalStatusMaxPollIntervalMs then
      Interval := OperationalStatusMaxPollIntervalMs;
  end;
  if Interval < OperationalStatusBasePollIntervalMs then
    Interval := OperationalStatusBasePollIntervalMs;
  Result := Interval;
end;

end.

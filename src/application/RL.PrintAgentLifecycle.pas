unit RL.PrintAgentLifecycle;

interface

uses
  System.SysUtils;

type
  EPrintAgentLifecycle = class(Exception);

  TAgentLifecycleState = (
    alsStopped,
    alsStarting,
    alsInitializing,
    alsConnecting,
    alsAuthenticating,
    alsRegistering,
    alsReady,
    alsPolling,
    alsProcessing,
    alsPaused,
    alsRecoveryRequired,
    alsBackendUnavailable,
    alsContractGap,
    alsDisconnected,
    alsStopping,
    alsFaulted
  );

  TAgentLifecycleStateSet = set of TAgentLifecycleState;

  TPrintAgentLifecycle = class
  private
    FState: TAgentLifecycleState;
  public
    constructor Create;
    function CanTransition(ToState: TAgentLifecycleState): Boolean;
    procedure Transition(ToState: TAgentLifecycleState);
    function TryTransition(ToState: TAgentLifecycleState): Boolean;
    function CanProcess: Boolean;
    function IsTerminal: Boolean;
    property State: TAgentLifecycleState read FState;
  end;

function AgentLifecycleStateCode(State: TAgentLifecycleState): string;
function PermittedAgentTransitions(State: TAgentLifecycleState): TAgentLifecycleStateSet;

implementation

function AgentLifecycleStateCode(State: TAgentLifecycleState): string;
const
  Codes: array[TAgentLifecycleState] of string = (
    'STOPPED', 'STARTING', 'INITIALIZING', 'CONNECTING', 'AUTHENTICATING',
    'REGISTERING', 'READY', 'POLLING', 'PROCESSING', 'PAUSED',
    'RECOVERY_REQUIRED', 'BACKEND_UNAVAILABLE', 'CONTRACT_GAP', 'DISCONNECTED',
    'STOPPING', 'FAULTED'
  );
begin
  Result := Codes[State];
end;

function PermittedAgentTransitions(State: TAgentLifecycleState): TAgentLifecycleStateSet;
begin
  case State of
    alsStopped: Result := [alsStarting];
    alsStarting: Result := [alsInitializing, alsStopping, alsFaulted];
    alsInitializing: Result := [alsConnecting, alsBackendUnavailable, alsContractGap, alsStopping, alsFaulted];
    alsConnecting: Result := [alsAuthenticating, alsPaused, alsRecoveryRequired, alsBackendUnavailable, alsContractGap, alsDisconnected, alsStopping, alsFaulted];
    alsAuthenticating: Result := [alsRegistering, alsDisconnected, alsFaulted, alsStopping];
    alsRegistering: Result := [alsReady, alsPaused, alsRecoveryRequired, alsBackendUnavailable, alsContractGap, alsDisconnected, alsStopping, alsFaulted];
    alsReady: Result := [alsPolling, alsPaused, alsRecoveryRequired, alsBackendUnavailable, alsContractGap, alsDisconnected, alsStopping, alsFaulted];
    alsPolling: Result := [alsProcessing, alsReady, alsPaused, alsRecoveryRequired, alsBackendUnavailable, alsContractGap, alsDisconnected, alsStopping, alsFaulted];
    alsProcessing: Result := [alsPolling, alsReady, alsPaused, alsRecoveryRequired, alsBackendUnavailable, alsContractGap, alsDisconnected, alsStopping, alsFaulted];
    alsPaused: Result := [alsPolling, alsReady, alsRecoveryRequired, alsDisconnected, alsBackendUnavailable, alsContractGap, alsStopping, alsFaulted];
    alsRecoveryRequired: Result := [alsPaused, alsDisconnected, alsStopping, alsFaulted];
    alsBackendUnavailable: Result := [alsPaused, alsReady, alsDisconnected, alsContractGap, alsStopping, alsFaulted];
    alsContractGap: Result := [alsStopping, alsFaulted];
    alsDisconnected: Result := [alsConnecting, alsContractGap, alsStopping, alsFaulted];
    alsStopping: Result := [alsStopped, alsFaulted];
    alsFaulted: Result := [alsStopped];
  else
    Result := [];
  end;
end;

constructor TPrintAgentLifecycle.Create;
begin
  inherited Create;
  FState := alsStopped;
end;

function TPrintAgentLifecycle.CanTransition(ToState: TAgentLifecycleState): Boolean;
begin
  Result := ToState in PermittedAgentTransitions(FState);
end;

procedure TPrintAgentLifecycle.Transition(ToState: TAgentLifecycleState);
begin
  if not CanTransition(ToState) then
    raise EPrintAgentLifecycle.Create(Format('Invalid agent lifecycle transition %s -> %s.',
      [AgentLifecycleStateCode(FState), AgentLifecycleStateCode(ToState)]));
  FState := ToState;
end;

function TPrintAgentLifecycle.TryTransition(ToState: TAgentLifecycleState): Boolean;
begin
  Result := CanTransition(ToState);
  if Result then FState := ToState;
end;

function TPrintAgentLifecycle.CanProcess: Boolean;
begin
  Result := FState in [alsReady, alsPolling];
end;

function TPrintAgentLifecycle.IsTerminal: Boolean;
begin
  Result := FState in [alsStopped, alsStopping, alsFaulted, alsContractGap];
end;

end.

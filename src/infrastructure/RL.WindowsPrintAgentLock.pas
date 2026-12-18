unit RL.WindowsPrintAgentLock;

interface

uses
  RL.PrintAgent;

type
  TWindowsPrintAgentLock = class(TInterfacedObject, IPrintAgentHostLock)
  public
    function TryAcquire: IPrintAgentLease;
  end;

implementation

uses
  Winapi.Windows;

const
  HostMutexName = 'Global\RadheLabels.PrintAgent';

type
  TWindowsPrintAgentLease = class(TInterfacedObject, IPrintAgentLease)
  private
    FHandle: THandle;
  public
    constructor Create(Handle: THandle);
    destructor Destroy; override;
  end;

constructor TWindowsPrintAgentLease.Create(Handle: THandle);
begin
  inherited Create;
  FHandle := Handle;
end;

destructor TWindowsPrintAgentLease.Destroy;
begin
  ReleaseMutex(FHandle);
  CloseHandle(FHandle);
  inherited;
end;

function TWindowsPrintAgentLock.TryAcquire: IPrintAgentLease;
var
  Handle: THandle;
  Status: DWORD;
begin
  Result := nil;
  SetLastError(ERROR_SUCCESS);
  Handle := CreateMutex(nil, True, PChar(HostMutexName));
  Status := GetLastError;
  if Handle = 0 then
    raise EPrintAgentError.Create('The machine-wide print agent lock is unavailable.');
  if Status = ERROR_ALREADY_EXISTS then
  begin
    // Initial ownership is ignored for an existing object. Fail closed even
    // when an existing handle refers to a currently unowned mutex.
    CloseHandle(Handle);
    Exit;
  end;
  try
    Result := TWindowsPrintAgentLease.Create(Handle);
  except
    ReleaseMutex(Handle);
    CloseHandle(Handle);
    raise;
  end;
end;

end.

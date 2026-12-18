unit RL.DatabaseStartup;

interface

uses
  System.Classes,
  RL.DatabaseStartupStatus;

function ReadDatabaseCheckArgument(out ProfileFile: string): Boolean;
function CheckDatabaseStartup(const ProfileFile: string): TDatabaseStartupStatus;
function BeginDatabaseCheck(const ProfileFile: string; out Worker: TThread): IDatabaseStartupStatus;

implementation

uses
  System.SysUtils,
  System.SyncObjs,
  RL.DatabaseConnections,
  RL.DatabaseProfileFile,
  RL.FireDACConnector,
  RL.MigrationManifest,
  RL.WindowsCredentials;

type
  TDatabaseCheck = class(TInterfacedObject, IDatabaseStartupStatus)
  private
    FStatus: Integer;
  public
    function Status: TDatabaseStartupStatus;
    procedure Run(const ProfileFile: string);
  end;

function ReadDatabaseCheckArgument(out ProfileFile: string): Boolean;
begin
  ProfileFile := '';
  Result := (ParamCount = 2) and SameText(ParamStr(1), '--check-database') and
    (Trim(ParamStr(2)) <> '');
  if Result then
    ProfileFile := ParamStr(2);
end;

function CheckDatabaseStartup(const ProfileFile: string): TDatabaseStartupStatus;
var
  Profile: TDatabaseProfile;
  Factory: IDatabaseConnectionFactory;
  Credentials: IDatabaseCredentialProvider;
  Connector: IDatabaseConnector;
  Connection: IDatabaseConnection;
begin
  Result := dsFailed;
  try
    Profile := ReadDatabaseProfile(ProfileFile);
    if Profile.RoleName = '' then
      Exit;
    Credentials := TWindowsCredentialProvider.Create;
    Connector := TFireDACConnector.Create(Profile.VendorLibraryPath);
    Factory := TVerifiedDatabaseConnectionFactory.Create(Profile, FoundationMigrationManifest,
      Credentials, Connector);
    Connection := Factory.OpenConnection;
    if Connection <> nil then
      Result := dsVerified;
  except
    // Report only the outcome. Driver exceptions can include connection data.
    Result := dsFailed;
  end;
end;

function TDatabaseCheck.Status: TDatabaseStartupStatus;
begin
  Result := TDatabaseStartupStatus(TInterlocked.CompareExchange(FStatus, 0, 0));
end;

procedure TDatabaseCheck.Run(const ProfileFile: string);
begin
  TInterlocked.Exchange(FStatus, Ord(CheckDatabaseStartup(ProfileFile)));
end;

function BeginDatabaseCheck(const ProfileFile: string; out Worker: TThread): IDatabaseStartupStatus;
var
  Check: TDatabaseCheck;
  KeepAlive: IDatabaseStartupStatus;
  Path: string;
begin
  Check := TDatabaseCheck.Create;
  Result := Check;
  KeepAlive := Result;
  Check.FStatus := Ord(dsChecking);
  Path := ProfileFile;
  Worker := TThread.CreateAnonymousThread(
    procedure
    begin
      // Keep the status object alive even if the desktop closes mid-check.
      if KeepAlive <> nil then
        Check.Run(Path);
    end);
  Worker.FreeOnTerminate := False;
  Worker.Start;
end;

end.

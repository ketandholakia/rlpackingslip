unit RL.FireDACConnector;

interface

uses
  FireDAC.Comp.Client,
  FireDAC.Phys.FB,
  RL.DatabaseConnections,
  RL.SchemaCompatibility, RL.StagedMigrations;

type
  TFireDACConnector = class(TInterfacedObject, IDatabaseConnector)
  private
    FDriver: TFDPhysFBDriverLink;
    FLibraryPath: string;
  protected
    function OpenVerifiedTransport(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential; ReadOnly: Boolean): TFDConnection;
  public
    constructor Create(const VendorLibraryPath: string);
    destructor Destroy; override;
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection; virtual;
  end;

  TFireDACSession = class(TInterfacedObject, IDatabaseConnection)
  private
    FDriverOwner: IDatabaseConnector;
  protected
    FConnection: TFDConnection;
  public
    constructor Create(AConnection: TFDConnection; const DriverOwner: IDatabaseConnector);
    destructor Destroy; override;
    function ReadDatabaseIdentity: string;
    function ReadMigrationInventory: TArray<TMigrationStamp>;
  end;

// Raises when the commit cannot be confirmed. Callers must report the outcome as
// unknown and discard the session.
procedure CommitAndVerify(Connection: TFDConnection);
function ReadMigrationStage(Connection: TFDConnection; AppliedCount: Integer;
  AllowIncomplete: Boolean): TMigrationStage;
function ReadFireDACMigrationInventory(Connection: TFDConnection;
  AllowIncompleteStage: Boolean = False; ValidateStage: Boolean = True): TArray<TMigrationStamp>;

implementation

uses
  System.SysUtils,
  System.Hash, RL.MigrationManifest,
  System.Generics.Collections,
  Data.DB,
  FireDAC.Stan.Option;

const
  QualifiedClientSHA256 = '0b8b81b733820008a0287498912c0a308cfcc35370de8cc4d496538df7aa93a6';

procedure CommitAndVerify(Connection: TFDConnection);
var
  Alive: Boolean;
begin
  Connection.Commit;
  // FireDAC's Firebird Commit returns normally when the server is gone, and Ping
  // may raise instead of returning False.
  try
    Alive := Connection.Connected and Connection.Ping;
  except
    Alive := False;
  end;
  if not Alive then
    raise EDatabaseConnection.Create('The connection was lost during the commit.');
end;

constructor TFireDACConnector.Create(const VendorLibraryPath: string);
begin
  inherited Create;
  FLibraryPath := ExpandFileName(VendorLibraryPath);
  try
    if not SameText(THashSHA2.GetHashStringFromFile(FLibraryPath), QualifiedClientSHA256) then
      raise EDatabaseConnection.Create('Firebird client checksum mismatch.');
    FDriver := TFDPhysFBDriverLink.Create(nil);
    FDriver.VendorLib := FLibraryPath;
  except
    raise EDatabaseConnection.Create('The qualified Firebird client could not be loaded.');
  end;
end;

destructor TFireDACConnector.Destroy;
begin
  FDriver.Free;
  inherited;
end;

function TFireDACConnector.OpenVerifiedTransport(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential; ReadOnly: Boolean): TFDConnection;
var
  Connection: TFDConnection;
  Attachment: TFDQuery;
begin
  if not SameText(ExpandFileName(Profile.VendorLibraryPath), FLibraryPath) then
    raise EDatabaseConnection.Create('The Firebird client path changed.');
  if (Profile.ConnectTimeoutSeconds <= 0) or (Profile.CommandTimeoutSeconds <= 0) or
     (Profile.CommandTimeoutSeconds > MaxInt div 1000) then
    raise EDatabaseConnection.Create('Invalid database timeouts.');

  Connection := nil;
  try
    try
      Connection := TFDConnection.Create(nil);
      Connection.LoginPrompt := False;
      Connection.ResourceOptions.AutoReconnect := False;
      Connection.ResourceOptions.SilentMode := True;
      Connection.ResourceOptions.CmdExecTimeout := Cardinal(Profile.CommandTimeoutSeconds) * 1000;
      Connection.TxOptions.ReadOnly := ReadOnly;
      Connection.TxOptions.DisconnectAction := xdRollback;
      Connection.Params.Clear;
      Connection.Params.Values['DriverID'] := 'FB';
      Connection.Params.Values['Protocol'] := 'TCPIP';
      Connection.Params.Values['Server'] := Profile.Host;
      Connection.Params.Values['Port'] := IntToStr(Profile.Port);
      Connection.Params.Values['Database'] := Profile.DatabaseAlias;
      Connection.Params.Values['OpenMode'] := 'Open';
      Connection.Params.Values['DropDatabase'] := 'No';
      Connection.Params.Values['CharacterSet'] := 'UTF8';
      Connection.Params.Values['OSAuthent'] := 'No';
      Connection.Params.Values['Pooled'] := 'False';
      Connection.Params.Values['MonitorBy'] := 'None';
      Connection.Params.Values['IBAdvanced'] := 'Config=WireCrypt=Required;connect_timeout=' +
        IntToStr(Profile.ConnectTimeoutSeconds);
      Connection.Params.Values['User_Name'] := Credential.UserName;
      Connection.Params.Values['Password'] := Credential.Password;
      if Profile.RoleName <> '' then
        Connection.Params.Values['RoleName'] := Profile.RoleName;
      Connection.Open;

      Attachment := TFDQuery.Create(nil);
      try
        Attachment.Connection := Connection;
      Attachment.SQL.Text := 'select MON$WIRE_ENCRYPTED, MON$AUTH_METHOD, CURRENT_ROLE from MON$ATTACHMENTS ' +
          'where MON$ATTACHMENT_ID = CURRENT_CONNECTION';
        Attachment.Open;
        if Attachment.IsEmpty then
          raise EDatabaseConnection.Create('The Firebird attachment could not be verified.');
        if not Attachment.Fields[0].AsBoolean or
           not SameText(Trim(Attachment.Fields[1].AsString), 'Srp256') then
          raise EDatabaseConnection.Create('Firebird requires wire encryption and SRP256.');
        if (Profile.RoleName <> '') and (Trim(Attachment.Fields[2].AsString) <> Profile.RoleName) then
          raise EDatabaseConnection.Create('The requested application role was not activated.');
      finally
        Attachment.Free;
      end;
      Result := Connection;
      Connection := nil;
    finally
      Connection.Free;
    end;
  except
    raise EDatabaseConnection.Create('Could not open a verified Firebird session.');
  end;
end;

function TFireDACConnector.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
var
  Connection: TFDConnection;
begin
  Connection := OpenVerifiedTransport(Profile, Credential, True);
  try
    Result := TFireDACSession.Create(Connection, Self);
  except
    Connection.Free;
    raise;
  end;
end;

constructor TFireDACSession.Create(AConnection: TFDConnection; const DriverOwner: IDatabaseConnector);
begin
  inherited Create;
  FDriverOwner := DriverOwner;
  FConnection := AConnection;
end;

destructor TFireDACSession.Destroy;
begin
  try
    FConnection.Free;
  except
    // Closing must not replace a sanitized startup exception during cleanup.
  end;
  inherited;
end;

function TFireDACSession.ReadDatabaseIdentity: string;
var
  Query: TFDQuery;
begin
  try
    Query := TFDQuery.Create(nil);
    try
      Query.Connection := FConnection;
      Query.SQL.Text := 'select RDB$GET_CONTEXT(''SYSTEM'', ''DB_GUID'') from RDB$DATABASE';
      Query.Open;
      Result := UpperCase(Trim(Query.Fields[0].AsString));
    finally
      Query.Free;
    end;
  except
    raise EDatabaseConnection.Create('Could not read the Firebird database identity.');
  end;
end;

function ReadMigrationStage(Connection: TFDConnection; AppliedCount: Integer;
  AllowIncomplete: Boolean): TMigrationStage;
var
  Q: TFDQuery;
  Code: string;
begin
  Result := msAbsent;
  Q := TFDQuery.Create(nil);
  try
    Q.Connection := Connection;
    Q.SQL.Text := 'select 1 from RDB$RELATIONS where RDB$RELATION_NAME=''RL_MIGRATION_STAGE''';
    Q.Open;
    if not Q.Eof then
    begin
      Q.Close;
      Q.SQL.Text := 'select VERSION_NO, PACKAGE_HASH, BACKFILL_HASH, STAGE_CODE from RL_MIGRATION_STAGE';
      Q.Open;
      if Q.Eof then
      begin
        if (AppliedCount <> 4) or not AllowIncomplete then
          raise EStageMigration.Create('Incomplete migration provisioning.');
        Exit(msProvisioned);
      end;
      Code := Trim(Q.Fields[3].AsString);
      Result := DecodeMigrationStage(Q.Fields[0].AsInteger, Trim(Q.Fields[1].AsString),
        Trim(Q.Fields[2].AsString), Code);
      Q.Next;
      if not Q.Eof then raise EStageMigration.Create('Unexpected extra migration stage.');
    end;
    CheckMigrationStage(Result, AppliedCount, AllowIncomplete);
  finally
    Q.Free;
  end;
end;

function ReadFireDACMigrationInventory(Connection: TFDConnection;
  AllowIncompleteStage: Boolean; ValidateStage: Boolean): TArray<TMigrationStamp>;
var
  Query: TFDQuery;
  Inventory: TList<TMigrationStamp>;
  Stamp: TMigrationStamp;
begin
  try
    Inventory := TList<TMigrationStamp>.Create;
    try
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.SQL.Text := 'select VERSION_NO, CHECKSUM from SCHEMA_MIGRATION order by VERSION_NO';
        Query.Open;
        while not Query.Eof do
        begin
          Stamp.Version := Query.Fields[0].AsInteger;
          Stamp.Checksum := Query.Fields[1].AsString;
          Inventory.Add(Stamp);
          Query.Next;
        end;
        Result := Inventory.ToArray;
        Query.Close;
        if ValidateStage then
          ReadMigrationStage(Connection, Length(Result), AllowIncompleteStage);
      finally
        Query.Free;
      end;
    finally
      Inventory.Free;
    end;
  except
    raise EDatabaseConnection.Create('Could not read the Firebird migration inventory.');
  end;
end;

function TFireDACSession.ReadMigrationInventory: TArray<TMigrationStamp>;
begin
  Result := ReadFireDACMigrationInventory(FConnection);
end;

end.

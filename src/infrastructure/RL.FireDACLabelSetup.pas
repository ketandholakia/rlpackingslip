unit RL.FireDACLabelSetup;

interface

uses
  RL.DatabaseConnections, RL.LabelSetup;

function CreateFireDACLabelSetupStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): ILabelSetupStore;

implementation

uses
  System.SysUtils, System.Classes, Data.DB,
  FireDAC.Comp.Client, FireDAC.Stan.Option, FireDAC.Stan.Param,
  RL.Masters, RL.FixedSlipModel, RL.FireDACMasters, RL.MigrationManifest;

type
  TFireDACLabelSetupStore = class(TInterfacedObject, ILabelSetupStore)
  private
    FConnections: IDatabaseConnectionFactory;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function List: TArray<TPublishedLabelSetup>;
    function ReadLogo(ContextID: Int64): TBytes;
    function Publish(const OperationID: TGUID; const Setup: TLabelSetup;
      const Check: TLabelSetupCheck): TPublishedLabelSetup;
    procedure Close(ContextID: Int64);
  end;

function CreateFireDACLabelSetupStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): ILabelSetupStore;
begin
  // The database also refuses every other role.
  if Profile.RoleName <> 'RL_ADMIN' then
    raise EMastersAccessDenied.Create('Only an administrator can manage label setups.');
  Result := TFireDACLabelSetupStore.Create(CreateMastersConnections(Profile, Credentials, CurrentMigrationManifest));
end;

constructor TFireDACLabelSetupStore.Create(const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

function ReadSetups(Connection: TFDConnection; ContextID: Int64): TArray<TPublishedLabelSetup>;
var
  Query: TFDQuery;
  Row: TPublishedLabelSetup;
begin
  Result := nil;
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.SQL.Text := 'select * from RL_LIST_LABEL_SETUPS_V1 where CONTEXT_ID = :ID or cast(:EVERY as smallint) = 1';
    Query.ParamByName('ID').AsLargeInt := ContextID;
    Query.ParamByName('EVERY').AsSmallInt := Ord(ContextID = 0);
    Query.Open;
    while not Query.Eof do
    begin
      Row := Default(TPublishedLabelSetup);
      Row.TemplateJSON := Query.FieldByName('TEMPLATE_CONFIG').AsWideString;
      Row.StockJSON := Query.FieldByName('PROFILE_CONFIG').AsWideString;
      try
        Row.Setup := LabelSetupFromJSON(Row.TemplateJSON, Row.StockJSON);
      except
        on EFixedSlipError do raise EMastersError.Create('A stored label setup could not be read.');
      end;
      Row.ContextID := Query.FieldByName('CONTEXT_ID').AsLargeInt;
      Row.Version := Query.FieldByName('SETUP_VERSION').AsInteger;
      Row.Offered := Query.FieldByName('OFFERED').AsInteger = 1;
      Row.Setup.Name := Query.FieldByName('SETUP_NAME').AsWideString;
      Row.Setup.MeasuredBy := Query.FieldByName('MEASURED_BY').AsWideString;
      Row.Setup.MeasuredOn := Query.FieldByName('MEASURED_ON').AsDateTime;
      Row.Setup.MeasureNote := Query.FieldByName('MEASURE_NOTE').AsWideString;
      Row.PublishedBy := Trim(Query.FieldByName('PUBLISHED_LOGIN').AsWideString);
      Row.PublishedUTC := Query.FieldByName('PUBLISHED_UTC').AsDateTime;
      Result := Result + [Row];
      Query.Next;
    end;
  finally
    Query.Free;
  end;
end;

function ReadStoredLogo(Connection: TFDConnection; ContextID: Int64): TBytes;
var
  Query: TFDQuery;
begin
  Query := TFDQuery.Create(nil);
  try
    Query.Connection := Connection;
    Query.SQL.Text := 'select LOGO_BYTES from RL_READ_LABEL_LOGO_V1(:ID)';
    Query.ParamByName('ID').AsLargeInt := ContextID;
    Query.Open;
    if Query.Eof then raise EMastersError.Create('The logo of this setup was not found.');
    Result := Query.Fields[0].AsBytes;
  finally
    Query.Free;
  end;
end;

function TFireDACLabelSetupStore.List: TArray<TPublishedLabelSetup>;
var
  Found: TArray<TPublishedLabelSetup>;
begin
  RunMastersTransaction(FConnections,
    procedure(Connection: TFDConnection)
    begin
      Found := ReadSetups(Connection, 0);
    end, False);
  Result := Found;
end;

function TFireDACLabelSetupStore.ReadLogo(ContextID: Int64): TBytes;
var
  Found: TBytes;
begin
  RunMastersTransaction(FConnections,
    procedure(Connection: TFDConnection)
    begin
      Found := ReadStoredLogo(Connection, ContextID);
    end, False);
  Result := Found;
end;

function TFireDACLabelSetupStore.Publish(const OperationID: TGUID; const Setup: TLabelSetup;
  const Check: TLabelSetupCheck): TPublishedLabelSetup;
var
  Values: TLabelSetup;
  Operation: string;
  Stored: TPublishedLabelSetup;
begin
  Values := Setup;
  Operation := UpperCase(Copy(GUIDToString(OperationID), 2, 36));
  RunMastersTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Command: TFDStoredProc;
      Logo: TBytesStream;
      Rows: TArray<TPublishedLabelSetup>;
      ContextID: Int64;

      procedure Text(const Name, Value: string);
      begin
        Command.ParamByName(Name).AsWideString := Value;
      end;

      procedure Number(const Name: string; Value: Integer);
      begin
        Command.ParamByName(Name).AsInteger := Value;
      end;

    begin
      Logo := nil;
      Command := TFDStoredProc.Create(nil);
      try
        Command.Connection := Connection;
        Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
        Command.StoredProcName := 'RL_PUBLISH_LABEL_SETUP_V1';
        Command.Prepare;
        Text('P_OP_UUID', Operation);
        Text('P_NAME', Values.Name);
        Text('P_COMPANY', Values.CompanyName);
        Text('P_LOCATION', Values.LocationText);
        Logo := TBytesStream.Create(Values.LogoBytes);
        Command.ParamByName('P_LOGO').LoadFromStream(Logo, ftBlob);
        Text('P_FONT', Values.FontFamily);
        Number('P_FONT_CENTIPT', Values.FontCentiPt);
        Number('P_STROKE_UM', Values.StrokeUm);
        Text('P_HOST', Values.Host);
        Text('P_QUEUE', Values.QueueName);
        Text('P_MODEL', Values.Model);
        Number('P_WIDTH_UM', Values.WidthUm);
        Number('P_HEIGHT_UM', Values.HeightUm);
        Number('P_GAP_UM', Values.GapUm);
        Text('P_MEDIA', Values.Media);
        Text('P_THERMAL', Values.ThermalMode);
        Number('P_DPI_X', Values.DpiX);
        Number('P_DPI_Y', Values.DpiY);
        Number('P_OFFSET_X_UM', Values.OffsetXUm);
        Number('P_OFFSET_Y_UM', Values.OffsetYUm);
        Number('P_ORIENTATION', Values.Orientation);
        Text('P_MEASURED_BY', Values.MeasuredBy);
        Command.ParamByName('P_MEASURED_ON').AsDate := Values.MeasuredOn;
        Text('P_MEASURE_NOTE', Values.MeasureNote);
        Command.ExecProc;
        ContextID := Command.ParamByName('CONTEXT_ID').AsLargeInt;
        Rows := ReadSetups(Connection, ContextID);
        if (ContextID <= 0) or (Length(Rows) <> 1) then
          raise EMastersError.Create('The database did not return the published setup.');
        Check(Rows[0], ReadStoredLogo(Connection, ContextID));
        Stored := Rows[0];
      finally
        Command.Free;
        Logo.Free;
      end;
    end, True);
  Result := Stored;
end;

procedure TFireDACLabelSetupStore.Close(ContextID: Int64);
begin
  RunMastersTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Command: TFDQuery;
    begin
      Command := TFDQuery.Create(nil);
      try
        Command.Connection := Connection;
        Command.SQL.Text := 'execute procedure RL_CLOSE_LABEL_SETUP_V1(:ID)';
        Command.ParamByName('ID').AsLargeInt := ContextID;
        Command.ExecSQL;
      finally
        Command.Free;
      end;
    end, True);
end;

end.

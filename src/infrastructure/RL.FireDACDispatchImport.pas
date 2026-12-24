unit RL.FireDACDispatchImport;

interface

uses
  RL.DatabaseConnections, RL.DispatchDrafts, RL.DispatchImport;

function CreateFireDACDispatchImportStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Limits: TDispatchDraftLimits): IDispatchImportStore;

implementation

uses
  System.SysUtils, System.Classes, Data.DB,
  FireDAC.Comp.Client, FireDAC.Stan.Option, FireDAC.Stan.Param,
  RL.Masters, RL.PackingPlanner, RL.FireDACMasters, RL.FireDACDispatchDrafts, RL.MigrationManifest;

type
  TFireDACDispatchImportStore = class(TInterfacedObject, IDispatchImportStore)
  private
    FConnections: IDatabaseConnectionFactory;
    FLimits: TDispatchDraftLimits;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory; const Limits: TDispatchDraftLimits);
    function FindEarlier(const SourceHash: string): TArray<TEarlierImport>;
    function Commit(const Request: TImportRequest): TArray<string>;
  end;

function CreateFireDACDispatchImportStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Limits: TDispatchDraftLimits): IDispatchImportStore;
begin
  // The database also refuses every other role.
  if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
    raise EMastersAccessDenied.Create('Only an operator or supervisor can import dispatches.');
  Result := TFireDACDispatchImportStore.Create(
    CreateMastersConnections(Profile, Credentials, CurrentMigrationManifest), Limits);
end;

constructor TFireDACDispatchImportStore.Create(const Connections: IDatabaseConnectionFactory;
  const Limits: TDispatchDraftLimits);
begin
  inherited Create;
  FConnections := Connections;
  FLimits := Limits;
end;

function UUIDText(const Value: TGUID): string;
begin
  Result := UpperCase(Copy(GUIDToString(Value), 2, 36));
end;

function NewProcedure(Connection: TFDConnection; const Name: string): TFDStoredProc;
begin
  Result := TFDStoredProc.Create(nil);
  try
    Result.Connection := Connection;
    Result.FetchOptions.Items := Result.FetchOptions.Items + [fiMeta];
    Result.StoredProcName := Name;
    Result.Prepare;
  except
    Result.Free;
    raise;
  end;
end;

function TFireDACDispatchImportStore.FindEarlier(const SourceHash: string): TArray<TEarlierImport>;
var
  Found: TArray<TEarlierImport>;
  Hash: string;
begin
  Hash := SourceHash;
  RunMastersTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Query: TFDQuery;
      Item: TEarlierImport;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.SQL.Text := 'select * from RL_LIST_IMPORTS_V1(:HASH)';
        Query.ParamByName('HASH').AsString := Hash;
        Query.Open;
        while not Query.Eof do
        begin
          Item.SourceName := Query.FieldByName('SOURCE_NAME').AsWideString;
          Item.SheetName := Query.FieldByName('SHEET_NAME').AsWideString;
          Item.ImportedBy := Trim(Query.FieldByName('IMPORTED_LOGIN').AsWideString);
          Item.ImportedUTC := Query.FieldByName('IMPORTED_UTC').AsDateTime;
          Item.DispatchCount := Query.FieldByName('DISPATCH_COUNT').AsInteger;
          Item.RowCount := Query.FieldByName('ROW_COUNT_IMPORTED').AsInteger;
          Found := Found + [Item];
          Query.Next;
        end;
      finally
        Query.Free;
      end;
    end, False);
  Result := Found;
end;

// Keeps the type of the prepared parameter; changing it needs a new Prepare.
procedure BindOptional(Param: TFDParam; const Value: Variant; Present: Boolean);
begin
  if Present then
    Param.Value := Value
  else
  begin
    Param.Clear;
    Param.Bound := True;
  end;
end;

procedure SaveDrafts(Connection: TFDConnection; const Request: TImportRequest; const Limits: TDispatchDraftLimits;
  var Numbers: TArray<string>);
var
  Index, Revision: Integer;
begin
  try
    for Index := 0 to High(Request.Drafts) do
    begin
      if Request.Drafts[Index].Revision <> 0 then
        raise EMastersInvalidInput.Create('An import creates new drafts only.');
      ClearStagedDraft(Connection);
      WriteDispatchDraft(Connection, Request.Drafts[Index], Limits, Revision, Numbers[Index]);
    end;
  except
    on E: EDispatchDraftError do raise EMastersInvalidInput.Create(E.Message);
    on E: EPackingValidation do raise EMastersInvalidInput.Create(E.Message);
  end;
end;

procedure SaveRows(Connection: TFDConnection; BatchID: Int64; const Request: TImportRequest);
var
  Command: TFDStoredProc;
  Row: TImportRequestRow;
  Imported: Boolean;
  DispatchUUID, LineUUID: string;
begin
  Command := NewProcedure(Connection, 'RL_ADD_IMPORT_ROW_V1');
  try
    Command.ParamByName('P_BATCH_ID').AsLargeInt := BatchID;
    for Row in Request.Rows do
    begin
      Imported := Row.Status = rsImported;
      DispatchUUID := '';
      LineUUID := '';
      if Imported then
      begin
        DispatchUUID := UUIDText(Request.Drafts[Row.DraftIndex].DraftID);
        LineUUID := UUIDText(Request.Drafts[Row.DraftIndex].Lines[Row.LineIndex].LineID);
      end;
      Command.ParamByName('P_SOURCE_ROW').AsInteger := Row.SourceRow;
      Command.ParamByName('P_RAW_JSON').AsWideMemo := Row.RawJSON;
      Command.ParamByName('P_NORMALIZED_JSON').AsWideMemo := Row.NormalizedJSON;
      Command.ParamByName('P_STATUS').AsString := ImportRowStatusCodes[Row.Status];
      Command.ParamByName('P_ISSUE_TEXT').AsWideString := Row.IssueText;
      BindOptional(Command.ParamByName('P_DISPATCH_UUID'), DispatchUUID, Imported);
      BindOptional(Command.ParamByName('P_LINE_UUID'), LineUUID, Imported);
      BindOptional(Command.ParamByName('P_BOX_NO'), Row.BoxNo, Imported);
      Command.ExecProc;
    end;
  finally
    Command.Free;
  end;
end;

function TFireDACDispatchImportStore.Commit(const Request: TImportRequest): TArray<string>;
var
  Values: TImportRequest;
  Numbers: TArray<string>;
begin
  Values := Request;
  if (Length(Values.Drafts) = 0) or (Length(Values.Rows) = 0) then
    raise EMastersInvalidInput.Create('There is nothing to import.');
  RunMastersTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Command: TFDStoredProc;
      Query: TFDQuery;
      BatchID: Int64;
      Outcome, Index: Integer;
    begin
      Numbers := nil;
      SetLength(Numbers, Length(Values.Drafts));
      Command := NewProcedure(Connection, 'RL_BEGIN_IMPORT_V1');
      try
        Command.ParamByName('P_UUID').AsString := UUIDText(Values.BatchID);
        Command.ParamByName('P_REQUEST_HASH').AsString := Values.Hash;
        Command.ParamByName('P_SOURCE_HASH').AsString := Values.SourceHash;
        Command.ParamByName('P_SOURCE_NAME').AsWideString := Values.SourceName;
        Command.ParamByName('P_SHEET_NAME').AsWideString := Values.SheetName;
        Command.ParamByName('P_MAPPING_JSON').AsWideString := Values.MappingJSON;
        Command.ParamByName('P_ALLOW_REPEAT').AsSmallInt := Ord(Values.AllowRepeat);
        Command.ExecProc;
        Outcome := Command.ParamByName('OUTCOME').AsInteger;
        BatchID := Command.ParamByName('BATCH_ID').AsLargeInt;
      finally
        Command.Free;
      end;
      case Outcome of
        0:
          begin
            SaveDrafts(Connection, Values, FLimits, Numbers);
            SaveRows(Connection, BatchID, Values);
            Command := NewProcedure(Connection, 'RL_FINISH_IMPORT_V1');
            try
              Command.ParamByName('P_BATCH_ID').AsLargeInt := BatchID;
              Command.ParamByName('P_ROW_COUNT').AsInteger := Length(Values.Rows);
              Command.ParamByName('P_DISPATCH_COUNT').AsInteger := Length(Values.Drafts);
              Command.ExecProc;
            finally
              Command.Free;
            end;
          end;
        1:
          begin
            Query := TFDQuery.Create(nil);
            try
              Query.Connection := Connection;
              Query.SQL.Text := 'select * from RL_READ_IMPORT_RESULT_V1(:ID)';
              Query.ParamByName('ID').AsLargeInt := BatchID;
              Query.Open;
              while not Query.Eof do
              begin
                for Index := 0 to High(Values.Drafts) do
                  if UUIDText(Values.Drafts[Index].DraftID) = Query.FieldByName('DISPATCH_UUID').AsString then
                    Numbers[Index] := Query.FieldByName('DISPATCH_NUMBER').AsWideString;
                Query.Next;
              end;
            finally
              Query.Free;
            end;
          end;
        2: raise EMastersDuplicate.Create('This file was imported before.');
      else
        raise EMastersError.Create('The database returned an unknown import result.');
      end;
      for Index := 0 to High(Numbers) do
        if Trim(Numbers[Index]) = '' then
          raise EMastersError.Create('The database did not return every dispatch number.');
    end, True);
  Result := Numbers;
end;

end.

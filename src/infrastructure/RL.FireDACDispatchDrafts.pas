unit RL.FireDACDispatchDrafts;

interface

uses
  FireDAC.Comp.Client,
  RL.DatabaseConnections,
  RL.DispatchDrafts,
  RL.DispatchIssue,
  RL.DispatchIssueReview,
  RL.DispatchWorkflow;

function CreateFireDACDispatchDraftStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Limits: TDispatchDraftLimits): IDispatchDraftStore;
function CreateFireDACDispatchDraftService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): TDispatchDraftService;
function CreateFireDACDispatchIssueStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IDispatchIssueStore;
function CreateFireDACDispatchIssueReviewSource(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IDispatchIssueReviewSource;
function CreateFireDACDispatchWorkflowService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): TDispatchWorkflowService; overload;
function CreateFireDACDispatchWorkflowService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Journal: IDispatchTransitionJournal): TDispatchWorkflowService; overload;

function CreateFireDACIssuedSlipReader(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IIssuedSlipReader;

// Shared with the import, which saves several drafts in one transaction.
// Clear the staged draft between two drafts of the same transaction.
procedure WriteDispatchDraft(Connection: TFDConnection; const Draft: TDispatchDraft;
  const Limits: TDispatchDraftLimits; out Revision: Integer; out Number: string);
procedure ClearStagedDraft(Connection: TFDConnection);

implementation

uses
  System.SysUtils,
  System.Classes,
  Data.DB,
  FireDAC.Stan.Error,
  FireDAC.Stan.Option,
  FireDAC.Stan.Param,
  RL.FireDACConnector,
  RL.FireDACMasters,
  RL.DispatchTransitionJournalFile,
  RL.MigrationManifest,
  RL.PackingPlanner;

type
  IDispatchTransaction = interface
    ['{2EF1749D-5681-44A0-ABB7-2A35211EF719}']
    procedure Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
  end;

  TDispatchSession = class(TFireDACSession, IDispatchTransaction)
  public
    procedure Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
  end;

  TDispatchConnector = class(TFireDACConnector)
  public
    function Open(const Profile: TDatabaseProfile;
      const Credential: TDatabaseCredential): IDatabaseConnection; override;
  end;

  TFireDACDispatchDraftStore = class(TInterfacedObject, IDispatchDraftStore)
  private
    FConnections: IDatabaseConnectionFactory;
    FLimits: TDispatchDraftLimits;
    procedure Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
    procedure ReadDraft(Query: TFDQuery; const DraftID: TGUID; out Draft: TDispatchDraft);
  public
    constructor Create(const Connections: IDatabaseConnectionFactory; const Limits: TDispatchDraftLimits);
    function TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
    function TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
      out DispatchNumber: string): Boolean;
    function TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
      out Draft: TDispatchDraft): Boolean;
  end;

  TFireDACDispatchIssueStore = class(TInterfacedObject, IDispatchIssueStore, IDispatchIssueReviewSource)
  private
    FConnections: IDatabaseConnectionFactory;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function TryResolveIssue(const Request: TDispatchIssueRequest; out Receipt: TDispatchIssueReceipt): Boolean;
    function CommitIssue(const Request: TDispatchIssueRequest;
      const Validator: IDispatchIssueLayoutValidator): TDispatchIssueReceipt;
    function ListContexts: TArray<TDispatchIssueContext>;
    function ReadCandidates(const Request: TDispatchIssueRequest): TArray<TDispatchIssueCandidate>;
  end;

  TFireDACIssuedSlipReader = class(TInterfacedObject, IIssuedSlipReader)
  private
    FConnections: IDatabaseConnectionFactory;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function ListItems(const DispatchID: TGUID): TArray<TIssuedSlipItem>;
    function ReadBox(const DispatchID: TGUID; ItemID: Int64; BoxNumber: Integer): TIssuedSlipSnapshot;
  end;

  TFireDACDispatchWorkflowStore = class(TInterfacedObject, IDispatchWorkflowStore)
  private
    FConnections: IDatabaseConnectionFactory;
    function RunTransition(const Request: TDispatchTransitionRequest; ResolveOnly: Boolean): TDispatchTransitionResult;
  public
    constructor Create(const Connections: IDatabaseConnectionFactory);
    function Search(const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
    function ApplyTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
    function ResolveTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
  end;

function DispatchConnections(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IDatabaseConnectionFactory;
var
  Connector: IDatabaseConnector;
begin
  ValidateDatabaseProfile(Profile);
  if (Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR') then
    raise EDispatchDraftError.Create('A named operator or supervisor account is required.');
  Connector := TDispatchConnector.Create(Profile.VendorLibraryPath);
  Result := TVerifiedDatabaseConnectionFactory.Create(Profile, CurrentMigrationManifest, Credentials, Connector);
end;

function CreateFireDACDispatchDraftStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Limits: TDispatchDraftLimits): IDispatchDraftStore;
begin
  Result := TFireDACDispatchDraftStore.Create(DispatchConnections(Profile, Credentials), Limits);
end;

function CreateFireDACDispatchIssueStore(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IDispatchIssueStore;
begin
  Result := TFireDACDispatchIssueStore.Create(DispatchConnections(Profile, Credentials));
end;

function CreateFireDACDispatchIssueReviewSource(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IDispatchIssueReviewSource;
begin
  Result := TFireDACDispatchIssueStore.Create(DispatchConnections(Profile, Credentials));
end;

function CreateFireDACDispatchWorkflowService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): TDispatchWorkflowService;
var
  Journal: IDispatchTransitionJournal;
begin
  if Profile.RoleName = 'RL_SUPERVISOR' then Journal := TDispatchTransitionJournalFile.Create(Profile);
  Result := CreateFireDACDispatchWorkflowService(Profile, Credentials, Journal);
end;

function CreateFireDACDispatchWorkflowService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider; const Journal: IDispatchTransitionJournal): TDispatchWorkflowService;
begin
  Result := TDispatchWorkflowService.Create(TFireDACDispatchWorkflowStore.Create(DispatchConnections(Profile, Credentials)), Journal);
end;

function CreateFireDACDispatchDraftService(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): TDispatchDraftService;
var
  Connections: IDatabaseConnectionFactory;
  Connection: IDatabaseConnection;
  Transaction: IDispatchTransaction;
  Limits: TDispatchDraftLimits;
begin
  Connections := DispatchConnections(Profile, Credentials);
  Connection := Connections.OpenConnection;
  if not Supports(Connection, IDispatchTransaction, Transaction) then
    raise EDispatchDraftError.Create('The verified session cannot read dispatch limits.');
  try
    Transaction.Run(
      procedure(DB: TFDConnection)
      var
        Command: TFDStoredProc;
      begin
        Command := TFDStoredProc.Create(nil);
        try
          Command.Connection := DB;
          Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
          Command.StoredProcName := 'RL_READ_DISPATCH_LIMITS';
          Command.Prepare;
          Command.ExecProc;
          Limits.MaxLines := Command.ParamByName('MAX_LINES').AsInteger;
          Limits.Packing.MaxItemQuantity := Command.ParamByName('MAX_ITEM_QTY').AsLargeInt;
          Limits.Packing.MaxBoxesPerItem := Command.ParamByName('MAX_BOXES').AsInteger;
          Limits.Packing.MaxComponentsPerBox := Command.ParamByName('MAX_COMPONENTS').AsInteger;
        finally
          Command.Free;
        end;
      end, False);
  except
    raise EDispatchDraftError.Create('Could not read the configured dispatch limits.');
  end;
  Transaction := nil;
  Connection := nil;
  Result := TDispatchDraftService.Create(CreateFireDACMastersService(Profile, Credentials),
    TFireDACDispatchDraftStore.Create(Connections, Limits), Limits);
end;

function TDispatchConnector.Open(const Profile: TDatabaseProfile;
  const Credential: TDatabaseCredential): IDatabaseConnection;
var
  Connection: TFDConnection;
begin
  Connection := OpenVerifiedTransport(Profile, Credential, False);
  try
    Result := TDispatchSession.Create(Connection, Self);
  except
    Connection.Free;
    raise;
  end;
end;

procedure TDispatchSession.Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
begin
  if FConnection.InTransaction then
    raise EDispatchDraftError.Create('The dispatch session already has an active transaction.');
  FConnection.TxOptions.AutoCommit := False;
  FConnection.TxOptions.AutoStart := False;
  FConnection.TxOptions.AutoStop := False;
  FConnection.TxOptions.EnableNested := False;
  FConnection.TxOptions.Isolation := xiReadCommitted;
  FConnection.TxOptions.Params.Text := 'nowait';
  FConnection.StartTransaction;
  try
    Work(FConnection);
    if not FConnection.InTransaction then
    begin
      if WriteOperation then
        raise EDispatchDraftCommitUnknown.Create('The dispatch operation outcome is unknown. Reconcile its original identity.');
      raise EDispatchDraftError.Create('The draft read transaction ended unexpectedly.');
    end;
    if WriteOperation then
      try
        CommitAndVerify(FConnection);
      except
        raise EDispatchDraftCommitUnknown.Create('The dispatch operation outcome is unknown. Reconcile its original identity.');
      end
    else
      FConnection.Rollback;
  except
    try
      if FConnection.InTransaction then
        FConnection.Rollback;
    except
      // The connection is discarded after a failed transaction.
    end;
    raise;
  end;
end;

procedure RaiseDispatchDatabaseError(Error: EFDDBEngineException);
const
  NoPermission = 335544352;
  UserException = 335544517;
  LockConflict = 335544345;
  UpdateConflict = 335544451;
var
  Index: Integer;
  Marker: string;
begin
  if Error.Kind in [ekUKViolated, ekRecordLocked, ekFKViolated] then
    raise EDispatchDraftConflict.Create('The draft or a related record changed. Reload and reconcile.');
  for Index := 0 to Error.ErrorCount - 1 do
    case Error.Errors[Index].ErrorCode of
      NoPermission:
        raise EDispatchDraftError.Create('Your account cannot perform this dispatch operation.');
      LockConflict, UpdateConflict:
        raise EDispatchDraftConflict.Create('The draft or a related record is busy or changed.');
      UserException:
        begin
          Marker := UpperCase(Error.Errors[Index].Message);
          if Pos('RL_CONFLICT', Marker) <> 0 then
            raise EDispatchDraftConflict.Create('The draft or a related record changed.');
          if Pos('RL_INVALID_INPUT', Marker) <> 0 then
            raise EDispatchDraftInvalid.Create('The database rejected the draft values.');
          if Pos('RL_ACCESS_DENIED', Marker) <> 0 then
            raise EDispatchDraftError.Create('Your account cannot perform this dispatch operation.');
        end;
    end;
  raise EDispatchDraftError.Create('The database could not complete the dispatch operation.');
end;

constructor TFireDACDispatchDraftStore.Create(const Connections: IDatabaseConnectionFactory;
  const Limits: TDispatchDraftLimits);
begin
  inherited Create;
  if (Limits.MaxLines <= 0) or (Limits.Packing.MaxItemQuantity <= 0) or
     (Limits.Packing.MaxBoxesPerItem <= 0) or (Limits.Packing.MaxComponentsPerBox <= 0) then
    raise EDispatchDraftInvalid.Create('Dispatch and packing limits must be positive.');
  FConnections := Connections;
  FLimits := Limits;
end;

procedure RunVerifiedDispatchTransaction(const Connections: IDatabaseConnectionFactory;
  const Work: TProc<TFDConnection>; WriteOperation: Boolean);
var
  Connection: IDatabaseConnection;
  Transaction: IDispatchTransaction;
begin
  try
    Connection := Connections.OpenConnection;
    if not Supports(Connection, IDispatchTransaction, Transaction) then
      raise EDispatchDraftError.Create('The verified database session cannot perform dispatch operations.');
    Transaction.Run(Work, WriteOperation);
  except
    on E: EDispatchDraftError do
      raise;
    on E: EPackingValidation do
      raise;
    on Error: EFDDBEngineException do
      RaiseDispatchDatabaseError(Error);
    else
      raise EDispatchDraftError.Create('Could not open or use the verified dispatch session. ' +
        'Check the database connection and try again.');
  end;
end;

procedure TFireDACDispatchDraftStore.Run(const Work: TProc<TFDConnection>; WriteOperation: Boolean);
begin
  RunVerifiedDispatchTransaction(FConnections, Work, WriteOperation);
end;

function DatabaseUUID(const Value: TGUID): string;
begin
  Result := UpperCase(Copy(GUIDToString(Value), 2, 36));
end;

procedure BindDate(Param: TFDParam; Present: Boolean; Value: TDateTime);
begin
  Param.DataType := ftDate;
  if Present then
    Param.AsDate := Value
  else
  begin
    Param.Clear;
    Param.Bound := True;
  end;
end;

procedure StageDraft(Connection: TFDConnection; const Draft: TDispatchDraft; const Limits: TDispatchDraftLimits);
var
  Lines, Boxes, Components: TFDQuery;
  LineIndex, BoxIndex, ComponentIndex: Integer;
  Line: TDispatchDraftLine;
  Box: TPackingBox;
  Component: TPackingComponent;
  LineUUID: string;
begin
  if (Length(Draft.Lines) = 0) or (Length(Draft.Lines) > Limits.MaxLines) then
    raise EDispatchDraftInvalid.Create('The draft has an invalid number of lines.');
  Lines := nil;
  Boxes := nil;
  Components := nil;
  try
    Lines := TFDQuery.Create(nil);
    Boxes := TFDQuery.Create(nil);
    Components := TFDQuery.Create(nil);
    Lines.Connection := Connection;
    Boxes.Connection := Connection;
    Components.Connection := Connection;
    Lines.SQL.Text := 'insert into RL_STAGE_LINE (LINE_UUID, LINE_NO, PRODUCT_ID, ' +
      'PRODUCT_REVISION, TOTAL_QTY, PARTIAL_CONFIRMED) values (:UUID,:LINE_NO,:PRODUCT_ID,:REV,:QTY,:PARTIAL)';
    Boxes.SQL.Text := 'insert into RL_STAGE_BOX (LINE_UUID, BOX_NO, BOX_QTY) values (:UUID,:BOX_NO,:QTY)';
    Components.SQL.Text := 'insert into RL_STAGE_COMPONENT (LINE_UUID, BOX_NO, COMPONENT_NO, ' +
      'ROLL_COUNT, UNITS_PER_ROLL, DESCRIPTION_TEXT, IS_PARTIAL) ' +
      'values (:UUID,:BOX_NO,:COMPONENT_NO,:ROLL_COUNT,:UNITS,:DESCRIPTION,:PARTIAL)';
    for LineIndex := 0 to High(Draft.Lines) do
    begin
      Line := Draft.Lines[LineIndex];
      if (Line.Quantity <= 0) or (Line.Quantity > Limits.Packing.MaxItemQuantity) then
        raise EDispatchDraftInvalid.Create('Line quantity is outside the packing limit.');
      if Length(Line.Boxes) > 0 then
        ValidateItemPacking(Line.Quantity, Line.Boxes, Limits.Packing, Line.PartialRollConfirmed);
      LineUUID := DatabaseUUID(Line.LineID);
      Lines.ParamByName('UUID').AsString := LineUUID;
      Lines.ParamByName('LINE_NO').AsInteger := LineIndex + 1;
      Lines.ParamByName('PRODUCT_ID').AsLargeInt := Line.ProductID;
      Lines.ParamByName('REV').AsInteger := Line.ProductRevision;
      Lines.ParamByName('QTY').AsLargeInt := Line.Quantity;
      Lines.ParamByName('PARTIAL').AsSmallInt := Ord(Line.PartialRollConfirmed);
      Lines.ExecSQL;
      for BoxIndex := 0 to High(Line.Boxes) do
      begin
        Box := Line.Boxes[BoxIndex];
        Boxes.ParamByName('UUID').AsString := LineUUID;
        Boxes.ParamByName('BOX_NO').AsInteger := Box.Number;
        Boxes.ParamByName('QTY').AsLargeInt := Box.Quantity;
        Boxes.ExecSQL;
        for ComponentIndex := 0 to High(Box.Components) do
        begin
          Component := Box.Components[ComponentIndex];
          Components.ParamByName('UUID').AsString := LineUUID;
          Components.ParamByName('BOX_NO').AsInteger := Box.Number;
          Components.ParamByName('COMPONENT_NO').AsInteger := ComponentIndex + 1;
          Components.ParamByName('ROLL_COUNT').AsLargeInt := Component.RollCount;
          Components.ParamByName('UNITS').AsLargeInt := Component.UnitsPerRoll;
          Components.ParamByName('DESCRIPTION').AsWideString := Component.Description;
          Components.ParamByName('PARTIAL').AsSmallInt := Ord(Component.IsPartialRoll);
          Components.ExecSQL;
        end;
      end;
    end;
  finally
    Components.Free;
    Boxes.Free;
    Lines.Free;
  end;
end;

procedure WriteDispatchDraft(Connection: TFDConnection; const Draft: TDispatchDraft;
  const Limits: TDispatchDraftLimits; out Revision: Integer; out Number: string);
var
  Command: TFDStoredProc;
begin
  StageDraft(Connection, Draft, Limits);
  Command := TFDStoredProc.Create(nil);
  try
    Command.Connection := Connection;
    Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
    Command.StoredProcName := 'RL_SAVE_DISPATCH_DRAFT';
    Command.Prepare;
    Command.ParamByName('P_UUID').AsString := DatabaseUUID(Draft.DraftID);
    Command.ParamByName('P_REVISION').AsInteger := Draft.Revision;
    Command.ParamByName('P_EXPECTED_NUMBER').AsWideString := Draft.DispatchNumber;
    Command.ParamByName('P_CUSTOMER_ID').AsLargeInt := Draft.CustomerID;
    Command.ParamByName('P_ADDRESS_ID').AsLargeInt := Draft.AddressID;
    Command.ParamByName('P_PO_NO').AsWideString := Draft.PONumber;
    BindDate(Command.ParamByName('P_PO_DATE'), Draft.HasPODate, Draft.PODate);
    BindDate(Command.ParamByName('P_DISPATCH_DATE'), Draft.HasDispatchDate, Draft.DispatchDate);
    Command.ParamByName('P_REFERENCE').AsWideString := Draft.ReferenceText;
    Command.ParamByName('P_NOTES').AsWideString := Draft.Notes;
    if IsEqualGUID(Draft.SupersedesDraftID, TGUID.Empty) then
      Command.ParamByName('P_EXPECTED_SOURCE').AsString := ''
    else
      Command.ParamByName('P_EXPECTED_SOURCE').AsString := DatabaseUUID(Draft.SupersedesDraftID);
    Command.ParamByName('P_EXPECTED_REASON').AsWideString := Draft.CorrectionReason;
    Command.ExecProc;
    Revision := Command.ParamByName('NEW_REVISION').AsInteger;
    Number := Command.ParamByName('DISPATCH_NUMBER').AsWideString;
    if (Revision <> Int64(Draft.Revision) + 1) or (Trim(Number) = '') or
       ((Draft.Revision > 0) and (Number <> Draft.DispatchNumber)) then
      raise EDispatchDraftError.Create('The database returned an invalid draft revision or number.');
  finally
    Command.Free;
  end;
end;

procedure ClearStagedDraft(Connection: TFDConnection);
begin
  Connection.ExecSQL('delete from RL_STAGE_COMPONENT');
  Connection.ExecSQL('delete from RL_STAGE_BOX');
  Connection.ExecSQL('delete from RL_STAGE_LINE');
end;

function TFireDACDispatchDraftStore.TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
  out DispatchNumber: string): Boolean;
var
  Revision: Integer;
  Number: string;
  Prepared: TDispatchDraft;
begin
  CommittedRevision := 0;
  DispatchNumber := '';
  Prepared := Draft;
  try
    Run(
      procedure(Connection: TFDConnection)
      begin
        WriteDispatchDraft(Connection, Prepared, FLimits, Revision, Number);
      end, True);
  except
    on E: EDispatchDraftConflict do
      Exit(False);
  end;
  CommittedRevision := Revision;
  DispatchNumber := Number;
  Result := True;
end;

procedure TFireDACDispatchDraftStore.ReadDraft(Query: TFDQuery; const DraftID: TGUID;
  out Draft: TDispatchDraft);
var
  LineIndex, BoxIndex, ComponentIndex, LineNumber, BoxNumber, ComponentNumber: Integer;
  Line: TDispatchDraftLine;
  Box: TPackingBox;
  Component: TPackingComponent;
begin
  Draft := Default(TDispatchDraft);
  if Query.IsEmpty then
    Exit;
  Draft.DraftID := DraftID;
  Draft.DispatchNumber := Query.FieldByName('DISPATCH_NUMBER').AsWideString;
  Draft.Revision := Query.FieldByName('DRAFT_REVISION').AsInteger;
  Draft.CustomerID := Query.FieldByName('CUSTOMER_ID').AsLargeInt;
  Draft.AddressID := Query.FieldByName('ADDRESS_ID').AsLargeInt;
  Draft.PONumber := Query.FieldByName('PO_NO').AsWideString;
  Draft.HasPODate := not Query.FieldByName('PO_DATE').IsNull;
  if Draft.HasPODate then
    Draft.PODate := Query.FieldByName('PO_DATE').AsDateTime;
  Draft.HasDispatchDate := not Query.FieldByName('DISPATCH_DATE').IsNull;
  if Draft.HasDispatchDate then
    Draft.DispatchDate := Query.FieldByName('DISPATCH_DATE').AsDateTime;
  Draft.ReferenceText := Query.FieldByName('REFERENCE_TEXT').AsWideString;
  Draft.Notes := Query.FieldByName('NOTES_TEXT').AsWideString;
  if not Query.FieldByName('SOURCE_UUID').IsNull then
    Draft.SupersedesDraftID := StringToGUID('{' + Trim(Query.FieldByName('SOURCE_UUID').AsString) + '}');
  Draft.CorrectionReason := Query.FieldByName('CORRECTION_REASON').AsWideString;
  LineNumber := 0;
  BoxNumber := 0;
  ComponentNumber := 0;
  while not Query.Eof do
  begin
    if not Query.FieldByName('LINE_NO').IsNull then
    begin
      if Query.FieldByName('LINE_NO').AsInteger <> LineNumber then
      begin
        if (Length(Draft.Lines) >= FLimits.MaxLines) or
           (Query.FieldByName('LINE_NO').AsInteger <= LineNumber) then
          raise EDispatchDraftInvalid.Create('The stored draft exceeds line limits or order.');
        LineNumber := Query.FieldByName('LINE_NO').AsInteger;
        Line := Default(TDispatchDraftLine);
        Line.LineID := StringToGUID('{' + Trim(Query.FieldByName('LINE_UUID').AsString) + '}');
        Line.ProductID := Query.FieldByName('PRODUCT_ID').AsLargeInt;
        Line.ProductRevision := Query.FieldByName('PRODUCT_REVISION').AsInteger;
        Line.ProductCode := Query.FieldByName('PRODUCT_CODE').AsWideString;
        Line.LabelName := Query.FieldByName('LABEL_NAME').AsWideString;
        Line.UnitName := Query.FieldByName('UNIT_NAME').AsWideString;
        Line.Quantity := Query.FieldByName('TOTAL_QTY').AsLargeInt;
        Line.PartialRollConfirmed := Query.FieldByName('PARTIAL_CONFIRMED').AsInteger = 1;
        if (Line.Quantity <= 0) or (Line.Quantity > FLimits.Packing.MaxItemQuantity) then
          raise EDispatchDraftInvalid.Create('A stored line quantity is outside the packing limit.');
        SetLength(Draft.Lines, Length(Draft.Lines) + 1);
        Draft.Lines[High(Draft.Lines)] := Line;
        BoxNumber := 0;
      end;
      LineIndex := High(Draft.Lines);
      if not Query.FieldByName('BOX_NO').IsNull then
      begin
        if Query.FieldByName('BOX_NO').AsInteger <> BoxNumber then
        begin
          if (Length(Draft.Lines[LineIndex].Boxes) >= FLimits.Packing.MaxBoxesPerItem) or
             (Query.FieldByName('BOX_NO').AsInteger <= BoxNumber) then
            raise EDispatchDraftInvalid.Create('Stored boxes exceed packing limits or order.');
          BoxNumber := Query.FieldByName('BOX_NO').AsInteger;
          Box := Default(TPackingBox);
          Box.Number := BoxNumber;
          Box.Quantity := Query.FieldByName('BOX_QTY').AsLargeInt;
          SetLength(Draft.Lines[LineIndex].Boxes, Length(Draft.Lines[LineIndex].Boxes) + 1);
          Draft.Lines[LineIndex].Boxes[High(Draft.Lines[LineIndex].Boxes)] := Box;
          ComponentNumber := 0;
        end;
        BoxIndex := High(Draft.Lines[LineIndex].Boxes);
        if not Query.FieldByName('COMPONENT_NO').IsNull then
        begin
          if (Length(Draft.Lines[LineIndex].Boxes[BoxIndex].Components) >= FLimits.Packing.MaxComponentsPerBox) or
             (Query.FieldByName('COMPONENT_NO').AsInteger <= ComponentNumber) then
            raise EDispatchDraftInvalid.Create('Stored components exceed packing limits or order.');
          ComponentNumber := Query.FieldByName('COMPONENT_NO').AsInteger;
          Component := Default(TPackingComponent);
          Component.RollCount := Query.FieldByName('ROLL_COUNT').AsLargeInt;
          Component.UnitsPerRoll := Query.FieldByName('UNITS_PER_ROLL').AsLargeInt;
          Component.Description := Query.FieldByName('DESCRIPTION_TEXT').AsWideString;
          Component.IsPartialRoll := Query.FieldByName('IS_PARTIAL').AsInteger = 1;
          ComponentIndex := Length(Draft.Lines[LineIndex].Boxes[BoxIndex].Components);
          SetLength(Draft.Lines[LineIndex].Boxes[BoxIndex].Components, ComponentIndex + 1);
          Draft.Lines[LineIndex].Boxes[BoxIndex].Components[ComponentIndex] := Component;
        end;
      end;
    end;
    Query.Next;
  end;
end;

function TFireDACDispatchDraftStore.TryCreateCorrection(const SourceID, CorrectionID: TGUID;
  const Reason: string; out Draft: TDispatchDraft): Boolean;
var
  Original, Created: TGUID;
  CorrectionReason: string;
  Loaded: TDispatchDraft;
begin
  Draft := Default(TDispatchDraft);
  Original := SourceID;
  Created := CorrectionID;
  CorrectionReason := Reason;
  try
    Run(
      procedure(Connection: TFDConnection)
      var
        Command: TFDStoredProc;
        Query: TFDQuery;
      begin
        Command := TFDStoredProc.Create(nil);
        try
          Command.Connection := Connection;
          Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
          Command.StoredProcName := 'RL_CREATE_DISPATCH_CORRECTION';
          Command.Prepare;
          Command.ParamByName('P_SOURCE_UUID').AsString := DatabaseUUID(Original);
          Command.ParamByName('P_NEW_UUID').AsString := DatabaseUUID(Created);
          Command.ParamByName('P_REASON').AsWideString := CorrectionReason;
          Command.ExecProc;
        finally
          Command.Free;
        end;
        Query := TFDQuery.Create(nil);
        try
          Query.Connection := Connection;
          Query.FetchOptions.Mode := fmOnDemand;
          Query.SQL.Text := 'select * from RL_LOAD_DISPATCH_DRAFT(:P_UUID)';
          Query.ParamByName('P_UUID').AsString := DatabaseUUID(Created);
          Query.Open;
          ReadDraft(Query, Created, Loaded);
          if (Loaded.Revision <= 0) or not IsEqualGUID(Loaded.SupersedesDraftID, Original) or
             (Loaded.CorrectionReason <> CorrectionReason) then
            raise EDispatchDraftError.Create('The protected correction returned an inconsistent draft.');
        finally
          Query.Free;
        end;
      end, True);
  except
    on E: EDispatchDraftConflict do Exit(False);
  end;
  Draft := Loaded;
  Result := True;
end;

function TFireDACDispatchDraftStore.TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
var
  Loaded: TDispatchDraft;
  RequestedID: TGUID;
begin
  Draft := Default(TDispatchDraft);
  RequestedID := DraftID;
  Run(
    procedure(Connection: TFDConnection)
    var
      Query: TFDQuery;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.FetchOptions.Mode := fmOnDemand;
        Query.SQL.Text := 'select * from RL_LOAD_DISPATCH_DRAFT(:P_UUID)';
        Query.ParamByName('P_UUID').AsString := DatabaseUUID(RequestedID);
        Query.Open;
        ReadDraft(Query, RequestedID, Loaded);
      finally
        Query.Free;
      end;
    end, False);
  Result := Loaded.Revision > 0;
  if Result then
    Draft := Loaded;
end;

constructor TFireDACDispatchIssueStore.Create(const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

procedure BindIssueRequest(Command: TFDStoredProc; const Request: TDispatchIssueRequest);
begin
  Command.ParamByName('P_DRAFT_UUID').AsString := DatabaseUUID(Request.DraftID);
  Command.ParamByName('P_REVISION').AsInteger := Request.DraftRevision;
  Command.ParamByName('P_OP_UUID').AsString := DatabaseUUID(Request.OperationID);
  Command.ParamByName('P_CONTEXT_ID').AsLargeInt := Request.ApprovedContextID;
end;

function TFireDACDispatchIssueStore.TryResolveIssue(const Request: TDispatchIssueRequest;
  out Receipt: TDispatchIssueReceipt): Boolean;
var
  Prepared: TDispatchIssueRequest;
  Resolved: TDispatchIssueReceipt;
begin
  Prepared := Request;
  Resolved := Default(TDispatchIssueReceipt);
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Command: TFDStoredProc;
    begin
      Command := TFDStoredProc.Create(nil);
      try
        Command.Connection := Connection;
        Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
        Command.StoredProcName := 'RL_LOOKUP_ISSUE';
        Command.Prepare;
        BindIssueRequest(Command, Prepared);
        Command.ExecProc;
        if not Command.ParamByName('ISSUE_ID').IsNull then
        begin
          Resolved.IssueID := Command.ParamByName('ISSUE_ID').AsLargeInt;
          Resolved.LabelCount := Command.ParamByName('LABEL_COUNT').AsLargeInt;
        end;
      finally
        Command.Free;
      end;
    end, False);
  Receipt := Resolved;
  Result := Receipt.IssueID > 0;
end;

function ReadCandidate(Query: TFDQuery): TDispatchIssueCandidate;
var
  Stream: TBytesStream;
begin
  Result := Default(TDispatchIssueCandidate);
  Result.BoxID := Query.FieldByName('BOX_ID').AsLargeInt;
  Result.SnapshotFieldsJSON := Query.FieldByName('SNAPSHOT_FIELDS').AsWideString;
  Result.FieldsHash := Trim(Query.FieldByName('FIELDS_HASH').AsString);
  Result.TemplateVersionID := Query.FieldByName('TEMPLATE_VERSION_ID').AsLargeInt;
  Result.ProfileID := Query.FieldByName('PROFILE_ID').AsLargeInt;
  Result.ProfileRevision := Query.FieldByName('PROFILE_REVISION').AsInteger;
  Result.TemplateConfigJSON := Query.FieldByName('TEMPLATE_CONFIG').AsWideString;
  Result.ProfileConfigJSON := Query.FieldByName('PROFILE_CONFIG').AsWideString;
  Result.LogoHash := Trim(Query.FieldByName('LOGO_HASH').AsString);
  Result.MaxProofBytes := Query.FieldByName('MAX_PROOF_BYTES').AsLargeInt;
  if (Query.FieldByName('LOGO_SIZE').AsLargeInt <= 0) or
     (Query.FieldByName('LOGO_SIZE').AsLargeInt > High(Integer)) then
    raise EDispatchDraftInvalid.Create('The approved logo byte count is outside the supported range.');
  Stream := TBytesStream.Create(nil);
  try
    (Query.FieldByName('LOGO_BYTES') as TBlobField).SaveToStream(Stream);
    if Stream.Size <> Query.FieldByName('LOGO_SIZE').AsLargeInt then
      raise EDispatchDraftInvalid.Create('The approved logo byte count is outside the supported range.');
    Result.LogoBytes := Copy(Stream.Bytes, 0, Integer(Stream.Size));
  finally
    Stream.Free;
  end;
end;

procedure BindCandidates(Query: TFDQuery; const Request: TDispatchIssueRequest);
begin
  Query.SQL.Text := 'select * from RL_ISSUE_CANDIDATES(:P_DRAFT_UUID,:P_REVISION,:P_CONTEXT_ID)';
  Query.ParamByName('P_DRAFT_UUID').AsString := DatabaseUUID(Request.DraftID);
  Query.ParamByName('P_REVISION').AsInteger := Request.DraftRevision;
  Query.ParamByName('P_CONTEXT_ID').AsLargeInt := Request.ApprovedContextID;
end;

function TFireDACDispatchIssueStore.ListContexts: TArray<TDispatchIssueContext>;
var
  Found: TArray<TDispatchIssueContext>;
begin
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Query: TFDQuery;
      Context: TDispatchIssueContext;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.SQL.Text := 'select * from RL_LIST_ISSUE_CONTEXTS_V1';
        Query.Open;
        while not Query.Eof do
        begin
          Context.ContextID := Query.FieldByName('CONTEXT_ID').AsLargeInt;
          Context.TemplateVersionID := Query.FieldByName('TEMPLATE_VERSION_ID').AsLargeInt;
          Context.TemplateName := Query.FieldByName('TEMPLATE_NAME').AsString;
          Context.TemplateVersion := Query.FieldByName('TEMPLATE_VERSION').AsInteger;
          Context.ProfileID := Query.FieldByName('PROFILE_ID').AsLargeInt;
          Context.ProfileRevision := Query.FieldByName('PROFILE_REVISION').AsInteger;
          Context.ProfileName := Query.FieldByName('PROFILE_NAME').AsString;
          Context.CompanyName := Query.FieldByName('COMPANY_NAME').AsString;
          Context.LocationText := Query.FieldByName('LOCATION_TEXT').AsString;
          Found := Found + [Context];
          Query.Next;
        end;
      finally
        Query.Free;
      end;
    end, False);
  Result := Found;
end;

function TFireDACDispatchIssueStore.ReadCandidates(
  const Request: TDispatchIssueRequest): TArray<TDispatchIssueCandidate>;
var
  Prepared: TDispatchIssueRequest;
  Found: TArray<TDispatchIssueCandidate>;
begin
  Prepared := Request;
  // The row locks taken by the procedure end with this rolled-back transaction.
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Query: TFDQuery;
      Candidate: TDispatchIssueCandidate;
      Count: Integer;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.FetchOptions.Mode := fmOnDemand;
        BindCandidates(Query, Prepared);
        Query.Open;
        Count := 0;
        while not Query.Eof do
        begin
          Candidate := ReadCandidate(Query);
          if Count > 0 then
          begin
            // All rows share one context, so keep a single copy of its assets.
            Candidate.LogoBytes := Found[0].LogoBytes;
            Candidate.TemplateConfigJSON := Found[0].TemplateConfigJSON;
            Candidate.ProfileConfigJSON := Found[0].ProfileConfigJSON;
          end;
          if Count = Length(Found) then SetLength(Found, Count * 2 + 16);
          Found[Count] := Candidate;
          Inc(Count);
          Query.Next;
        end;
        SetLength(Found, Count);
      finally
        Query.Free;
      end;
    end, False);
  Result := Found;
end;

function TFireDACDispatchIssueStore.CommitIssue(const Request: TDispatchIssueRequest;
  const Validator: IDispatchIssueLayoutValidator): TDispatchIssueReceipt;
var
  Prepared: TDispatchIssueRequest;
  Layout: IDispatchIssueLayoutValidator;
  Committed: TDispatchIssueReceipt;
begin
  if Validator = nil then
    raise EDispatchDraftError.Create('Issue requires a qualified layout validator.');
  Prepared := Request;
  Layout := Validator;
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Query, Stage: TFDQuery;
      Command: TFDStoredProc;
      Candidate: TDispatchIssueCandidate;
      Proof: TBytes;
      Stream: TBytesStream;
      StagedCount: Int64;
    begin
      Query := nil;
      Stage := nil;
      Command := nil;
      StagedCount := 0;
      try
        Query := TFDQuery.Create(nil);
        Stage := TFDQuery.Create(nil);
        Query.Connection := Connection;
        Query.FetchOptions.Mode := fmOnDemand;
        BindCandidates(Query, Prepared);
        Stage.Connection := Connection;
        Stage.SQL.Text := 'insert into RL_STAGE_ISSUE_PROOF (BOX_ID,FIELDS_HASH,PROOF_BYTES) values (:ID,:HASH,:PROOF)';
        Query.Open;
        while not Query.Eof do
        begin
          Candidate := ReadCandidate(Query);
          Proof := Layout.ValidateAndRenderProof(Candidate);
          if (Length(Proof) = 0) or (Length(Proof) > Candidate.MaxProofBytes) then
            raise EDispatchDraftInvalid.Create('Layout proof is missing or exceeds its approved byte limit.');
          Stage.ParamByName('ID').AsLargeInt := Candidate.BoxID;
          Stage.ParamByName('HASH').AsString := Candidate.FieldsHash;
          Stream := TBytesStream.Create(Proof);
          try
            Stage.ParamByName('PROOF').LoadFromStream(Stream, ftBlob);
            Stage.ExecSQL;
          finally
            Stream.Free;
          end;
          Inc(StagedCount);
          Query.Next;
        end;
        Query.Close;
        if StagedCount = 0 then
          raise EDispatchDraftInvalid.Create('There are no validated boxes to issue.');
        Command := TFDStoredProc.Create(nil);
        Command.Connection := Connection;
        Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
        Command.StoredProcName := 'RL_ISSUE_DISPATCH';
        Command.Prepare;
        BindIssueRequest(Command, Prepared);
        Command.ExecProc;
        Committed.IssueID := Command.ParamByName('ISSUE_ID').AsLargeInt;
        Committed.LabelCount := Command.ParamByName('LABEL_COUNT').AsLargeInt;
        if (Committed.IssueID <= 0) or (Committed.LabelCount <> StagedCount) then
          raise EDispatchDraftError.Create('The database returned an inconsistent issue receipt.');
      finally
        Command.Free;
        Stage.Free;
        Query.Free;
      end;
    end, True);
  Result := Committed;
end;

function CreateFireDACIssuedSlipReader(const Profile: TDatabaseProfile;
  const Credentials: IDatabaseCredentialProvider): IIssuedSlipReader;
begin
  Result := TFireDACIssuedSlipReader.Create(DispatchConnections(Profile, Credentials));
end;

constructor TFireDACIssuedSlipReader.Create(const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

function TFireDACIssuedSlipReader.ListItems(const DispatchID: TGUID): TArray<TIssuedSlipItem>;
var
  UUID: string;
  Items: TArray<TIssuedSlipItem>;
  Count: Integer;
begin
  UUID := DatabaseUUID(DispatchID);
  Count := 0;
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Query: TFDQuery;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.SQL.Text := 'select * from RL_LIST_ISSUED_SLIP_ITEMS(:P_UUID)';
        Query.ParamByName('P_UUID').AsString := UUID;
        Query.Open;
        while not Query.Eof do
        begin
          if Count = 10000 then
            raise EDispatchDraftError.Create('Issued item list exceeds the preview limit.');
          if Count = Length(Items) then SetLength(Items, Count + 64);
          Items[Count].ItemID := Query.FieldByName('ITEM_ID').AsLargeInt;
          Items[Count].LineNumber := Query.FieldByName('LINE_NO').AsInteger;
          Items[Count].BoxCount := Query.FieldByName('BOX_COUNT').AsInteger;
          Inc(Count);
          Query.Next;
        end;
      finally
        Query.Free;
      end;
    end, False);
  SetLength(Items, Count);
  Result := Items;
end;

function TFireDACIssuedSlipReader.ReadBox(const DispatchID: TGUID; ItemID: Int64;
  BoxNumber: Integer): TIssuedSlipSnapshot;
var
  UUID: string;
  Snapshot: TIssuedSlipSnapshot;
begin
  UUID := DatabaseUUID(DispatchID);
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Query: TFDQuery;
      Stream: TBytesStream;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.SQL.Text := 'select * from RL_READ_ISSUED_SLIP(:P_UUID,:P_ITEM_ID,:P_BOX_NO)';
        Query.ParamByName('P_UUID').AsString := UUID;
        Query.ParamByName('P_ITEM_ID').AsLargeInt := ItemID;
        Query.ParamByName('P_BOX_NO').AsInteger := BoxNumber;
        Query.Open;
        if Query.Eof then
          raise EIssuedSlipMissingProof.Create('This box has no usable immutable issued proof.');
        Snapshot.LabelID := Query.FieldByName('LABEL_ID').AsLargeInt;
        Snapshot.TemplateVersionID := Query.FieldByName('TEMPLATE_VERSION_ID').AsLargeInt;
        Snapshot.ProfileID := Query.FieldByName('PROFILE_ID').AsLargeInt;
        Snapshot.ProfileRevision := Query.FieldByName('PROFILE_REVISION').AsInteger;
        Snapshot.FieldsJSON := Query.FieldByName('FIELDS_JSON').AsWideString;
        Snapshot.FieldsSHA256 := Trim(Query.FieldByName('FIELDS_HASH').AsString);
        Snapshot.TemplateJSON := Query.FieldByName('TEMPLATE_JSON').AsWideString;
        Snapshot.StockJSON := Query.FieldByName('PROFILE_JSON').AsWideString;
        Snapshot.ProofSHA256 := Trim(Query.FieldByName('PROOF_HASH').AsString);
        Stream := TBytesStream.Create(nil);
        try
          (Query.FieldByName('PROOF_BYTES') as TBlobField).SaveToStream(Stream);
          Snapshot.ProofBytes := Copy(Stream.Bytes, 0, Integer(Stream.Size));
        finally
          Stream.Free;
        end;
      finally
        Query.Free;
      end;
    end, False);
  Result := Snapshot;
end;

constructor TFireDACDispatchWorkflowStore.Create(const Connections: IDatabaseConnectionFactory);
begin
  inherited Create;
  FConnections := Connections;
end;

function TFireDACDispatchWorkflowStore.Search(const Criteria: TDispatchSearchCriteria): TArray<TDispatchListRow>;
var
  Prepared: TDispatchSearchCriteria;
  Rows: TArray<TDispatchListRow>;
begin
  Prepared := Criteria;
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Query: TFDQuery;
      Row: TDispatchListRow;
    begin
      Query := TFDQuery.Create(nil);
      try
        Query.Connection := Connection;
        Query.FetchOptions.Mode := fmOnDemand;
        Query.SQL.Text := 'select * from RL_SEARCH_DISPATCHES_V2(:P_FROM_DATE,:P_TO_DATE,:P_CUSTOMER,:P_PO,' +
          ':P_PRODUCT,:P_STATE,:P_BEFORE_ID,:P_UUID,:P_DISPATCH_NO)';
        BindDate(Query.ParamByName('P_FROM_DATE'), Prepared.HasFromDate, Prepared.FromDate);
        BindDate(Query.ParamByName('P_TO_DATE'), Prepared.HasToDate, Prepared.ToDate);
        Query.ParamByName('P_CUSTOMER').AsWideString := Prepared.Customer;
        Query.ParamByName('P_PO').AsWideString := Prepared.PONumber;
        Query.ParamByName('P_PRODUCT').AsWideString := Prepared.Product;
        Query.ParamByName('P_DISPATCH_NO').AsWideString := Prepared.DispatchNumber;
        Query.ParamByName('P_STATE').AsString := DispatchStateCode(Prepared.State);
        Query.ParamByName('P_BEFORE_ID').AsLargeInt := Prepared.BeforeID;
        if IsEqualGUID(Prepared.ExactUUID, TGUID.Empty) then Query.ParamByName('P_UUID').AsString := ''
        else Query.ParamByName('P_UUID').AsString := DatabaseUUID(Prepared.ExactUUID);
        Query.Open;
        while not Query.Eof do
        begin
          if Length(Rows) >= DispatchPageSize then
            raise EDispatchDraftError.Create('The dispatch list exceeds its page limit.');
          Row := Default(TDispatchListRow);
          Row.ID := Query.FieldByName('DISPATCH_ID').AsLargeInt;
          Row.DraftID := StringToGUID('{' + Trim(Query.FieldByName('DRAFT_UUID').AsString) + '}');
          Row.DispatchNumber := Query.FieldByName('DISPATCH_NUMBER').AsWideString;
          Row.Revision := Query.FieldByName('DRAFT_REVISION').AsInteger;
          Row.State := ParseDispatchState(Trim(Query.FieldByName('STATE_CODE').AsString));
          Row.DispatchDate := Query.FieldByName('DISPATCH_DATE').AsDateTime;
          Row.CustomerName := Query.FieldByName('CUSTOMER_NAME').AsWideString;
          Row.PONumber := Query.FieldByName('PO_NO').AsWideString;
          Row.HasPODate := not Query.FieldByName('PO_DATE').IsNull;
          if Row.HasPODate then Row.PODate := Query.FieldByName('PO_DATE').AsDateTime;
          Row.HasIssue := Query.FieldByName('HAS_ISSUE').AsInteger = 1;
          Row.CancellationReason := Query.FieldByName('CANCELLATION_REASON').AsWideString;
          SetLength(Rows, Length(Rows) + 1);
          Rows[High(Rows)] := Row;
          Query.Next;
        end;
      finally
        Query.Free;
      end;
    end, False);
  Result := Rows;
end;

function TFireDACDispatchWorkflowStore.RunTransition(const Request: TDispatchTransitionRequest;
  ResolveOnly: Boolean): TDispatchTransitionResult;
var
  Prepared: TDispatchTransitionRequest;
  Receipt: TDispatchTransitionResult;
begin
  Prepared := Request;
  Receipt := Default(TDispatchTransitionResult);
  RunVerifiedDispatchTransaction(FConnections,
    procedure(Connection: TFDConnection)
    var
      Command: TFDStoredProc;
    begin
      Command := TFDStoredProc.Create(nil);
      try
        Command.Connection := Connection;
        Command.FetchOptions.Items := Command.FetchOptions.Items + [fiMeta];
        if ResolveOnly then Command.StoredProcName := 'RL_RESOLVE_DISPATCH_TRANSITION'
        else Command.StoredProcName := 'RL_APPLY_DISPATCH_TRANSITION';
        Command.Prepare;
        Command.ParamByName('P_DRAFT_UUID').AsString := DatabaseUUID(Prepared.DraftID);
        Command.ParamByName('P_REVISION').AsInteger := Prepared.ExpectedRevision;
        Command.ParamByName('P_STATE').AsString := DispatchStateCode(Prepared.ExpectedState);
        Command.ParamByName('P_OP_UUID').AsString := DatabaseUUID(Prepared.OperationID);
        Command.ParamByName('P_ACTION').AsString := DispatchActionCode(Prepared.Action);
        Command.ParamByName('P_REASON').AsWideString := Trim(Prepared.Reason);
        Command.ExecProc;
        Receipt.Revision := Command.ParamByName('CURRENT_REVISION').AsInteger;
        Receipt.State := ParseDispatchState(Trim(Command.ParamByName('CURRENT_STATE').AsString));
        if ResolveOnly then Receipt.Committed := Command.ParamByName('WAS_COMMITTED').AsInteger = 1
        else Receipt.Committed := True;
      finally
        Command.Free;
      end;
    end, not ResolveOnly);
  Result := Receipt;
end;

function TFireDACDispatchWorkflowStore.ApplyTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Result := RunTransition(Request, False);
end;

function TFireDACDispatchWorkflowStore.ResolveTransition(const Request: TDispatchTransitionRequest): TDispatchTransitionResult;
begin
  Result := RunTransition(Request, True);
end;

end.

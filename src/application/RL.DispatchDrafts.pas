unit RL.DispatchDrafts;

interface

uses
  System.SysUtils,
  RL.Masters,
  RL.PackingPlanner;

type
  EDispatchDraftError = class(Exception);
  EDispatchDraftInvalid = class(EDispatchDraftError);
  EDispatchDraftConflict = class(EDispatchDraftError);
  EDispatchDraftCommitUnknown = class(EDispatchDraftError);

  TDispatchDraftLimits = record
    MaxLines: Integer;
    Packing: TPackingLimits;
  end;

  TDispatchDraftLine = record
    LineID: TGUID;
    ProductID: Int64;
    ProductRevision: Integer;
    ProductCode: string;
    LabelName: string;
    UnitName: string;
    Quantity: Int64;
    Boxes: TArray<TPackingBox>;
    PartialRollConfirmed: Boolean;
  end;

  TDispatchDraft = record
    DraftID: TGUID;
    Revision: Integer; // Zero is a create. A saved draft carries its last loaded revision.
    DispatchNumber: string;
    CustomerID: Int64;
    AddressID: Int64;
    PONumber: string;
    HasPODate: Boolean;
    PODate: TDateTime;
    HasDispatchDate: Boolean;
    DispatchDate: TDateTime;
    ReferenceText: string;
    Notes: string;
    SupersedesDraftID: TGUID;
    CorrectionReason: string;
    Lines: TArray<TDispatchDraftLine>; // Array order determines line order, not line identity.
  end;

  IDispatchDraftStore = interface
    // Return the whole committed DRAFT and its revision, or False if unavailable.
    function TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;

    // Atomically insert for revision zero, or replace the DRAFT at the expected revision.
    // Return False for an existing create ID, missing, stale or non-draft target.
    // Validate the actor, active master references (including product revisions),
    // unique dispatch number and line ownership inside the same transaction.
    // Keep line IDs on edits and restrict line removals to this draft. Audit the save
    // in that transaction and return the next revision only after acknowledged commit.
    // An ambiguous commit raises EDispatchDraftCommitUnknown and is never retried here.
    function TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
      out DispatchNumber: string): Boolean;
    function TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
      out Draft: TDispatchDraft): Boolean;
  end;

  TDispatchDraftService = class
  private
    FMasters: IMastersOperations;
    FStore: IDispatchDraftStore;
    FLimits: TDispatchDraftLimits;
    function RequireProduct(ProductID: Int64): TProductMaster;
    procedure RequireDelivery(CustomerID, AddressID: Int64);
    procedure ValidateDraft(const Draft: TDispatchDraft);
    procedure CaptureProductSnapshots(var Draft: TDispatchDraft);
  public
    constructor Create(const Masters: IMastersOperations; const Store: IDispatchDraftStore;
      const Limits: TDispatchDraftLimits);
    function NewDraft: TDispatchDraft;
    function NewLine(ProductID, Quantity: Int64): TDispatchDraftLine;
    function FindCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
    function FindAddresses(CustomerID: Int64; Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
    function FindProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
    // The product's preferred packing profile, when it has an active one.
    function TryFindPackingDefault(ProductID: Int64; out Profile: TPackingProfileMaster): Boolean;
    function TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
    function SaveDraft(const Draft: TDispatchDraft): TDispatchDraft;
    function CreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string): TDispatchDraft;
    procedure ValidatePacking(Quantity: Int64; const Boxes: TArray<TPackingBox>;
      PartialRollConfirmed: Boolean);
    procedure ValidatePackedDraft(const Draft: TDispatchDraft);
    property Limits: TDispatchDraftLimits read FLimits;
  end;

function CloneDispatchDraft(const Draft: TDispatchDraft): TDispatchDraft;
// The first thing still missing before the dispatch can be issued, or ''.
// Guidance only: saving and issuing do their own checks.
function DispatchNextStep(const Draft: TDispatchDraft): string;

implementation

uses
  System.Generics.Collections,
  System.Math;

function NewIdentity: TGUID;
begin
  if CreateGUID(Result) <> 0 then
    raise EDispatchDraftError.Create('Could not allocate a dispatch identity.');
end;

function CloneDispatchDraft(const Draft: TDispatchDraft): TDispatchDraft;
var
  LineIndex: Integer;
begin
  Result := Draft;
  Result.Lines := Copy(Draft.Lines);
  for LineIndex := 0 to High(Draft.Lines) do
    Result.Lines[LineIndex].Boxes := ClonePackingBoxes(Draft.Lines[LineIndex].Boxes);
end;

function DispatchNextStep(const Draft: TDispatchDraft): string;
var
  Index: Integer;
  Box: TPackingBox;
  NeedsPacking: Boolean;
begin
  if Draft.CustomerID <= 0 then Exit('Choose the customer.');
  if Draft.AddressID <= 0 then Exit('Choose the delivery address.');
  if not Draft.HasDispatchDate then Exit('Enter the dispatch date.');
  if Length(Draft.Lines) = 0 then Exit('Add a product.');
  for Index := 0 to High(Draft.Lines) do
  begin
    NeedsPacking := Length(Draft.Lines[Index].Boxes) = 0;
    for Box in Draft.Lines[Index].Boxes do NeedsPacking := NeedsPacking or (Length(Box.Components) = 0);
    if NeedsPacking then
      Exit(Format('Pack product %d (%s) into boxes.', [Index + 1, Draft.Lines[Index].ProductCode]));
  end;
  if Trim(Draft.PONumber) = '' then Exit('Enter the PO number.');
  if not Draft.HasPODate then Exit('Enter the PO date.');
  Result := '';
end;

function ExactSearch(ID: Int64): TMasterSearch;
begin
  if ID <= 0 then
    raise EDispatchDraftInvalid.Create('Select a valid master record.');
  Result := Default(TMasterSearch);
  Result.AfterID := ID - 1;
end;

procedure SetProductSnapshot(var Line: TDispatchDraftLine; const Product: TProductMaster);
begin
  Line.ProductID := Product.State.Key.ID;
  Line.ProductRevision := Product.State.Key.Revision;
  Line.ProductCode := Product.Code;
  Line.LabelName := Product.LabelName;
  Line.UnitName := Product.UnitName;
end;

procedure RequireDate(Value: TDateTime; const FieldName: string);
begin
  if IsNan(Value) or IsInfinite(Value) then
    raise EDispatchDraftInvalid.Create(FieldName + ' must be a calendar date.');
  if (Value < EncodeDate(1, 1, 1)) or (Value > EncodeDate(9999, 12, 31)) or (Frac(Value) <> 0) then
    raise EDispatchDraftInvalid.Create(FieldName + ' must be a calendar date.');
end;

procedure ValidateDraftText(const Value, FieldName: string; MaxCharacters: Integer; Required: Boolean);
begin
  try
    RL.Masters.ValidateText(Value, FieldName, MaxCharacters, Required);
  except
    on E: EMastersInvalidInput do
      raise EDispatchDraftInvalid.Create(E.Message);
  end;
end;

constructor TDispatchDraftService.Create(const Masters: IMastersOperations; const Store: IDispatchDraftStore;
  const Limits: TDispatchDraftLimits);
begin
  inherited Create;
  if (Masters = nil) or (Store = nil) then
    raise EDispatchDraftError.Create('Dispatch requires Masters and draft storage.');
  if (Limits.MaxLines <= 0) or (Limits.Packing.MaxItemQuantity <= 0) or
     (Limits.Packing.MaxBoxesPerItem <= 0) or (Limits.Packing.MaxComponentsPerBox <= 0) then
    raise EDispatchDraftInvalid.Create('Draft and packing limits must be positive.');
  FMasters := Masters;
  FStore := Store;
  FLimits := Limits;
end;

function TDispatchDraftService.NewDraft: TDispatchDraft;
begin
  Result := Default(TDispatchDraft);
  Result.DraftID := NewIdentity;
end;

function TDispatchDraftService.NewLine(ProductID, Quantity: Int64): TDispatchDraftLine;
begin
  if (Quantity <= 0) or (Quantity > FLimits.Packing.MaxItemQuantity) then
    raise EDispatchDraftInvalid.Create('Line quantity is outside the packing limit.');
  Result := Default(TDispatchDraftLine);
  SetProductSnapshot(Result, RequireProduct(ProductID));
  Result.LineID := NewIdentity;
  Result.Quantity := Quantity;
end;

function TDispatchDraftService.FindCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
begin
  Criteria.IncludeInactive := False;
  Result := FMasters.SearchCustomers(Criteria);
end;

function TDispatchDraftService.FindAddresses(CustomerID: Int64;
  Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
begin
  if CustomerID <= 0 then
    raise EDispatchDraftInvalid.Create('Select a customer before searching delivery addresses.');
  Criteria.IncludeInactive := False;
  Result := FMasters.SearchDeliveryAddresses(CustomerID, Criteria);
end;

function TDispatchDraftService.FindProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
begin
  Criteria.IncludeInactive := False;
  Result := FMasters.SearchProducts(Criteria);
end;

function TDispatchDraftService.TryFindPackingDefault(ProductID: Int64;
  out Profile: TPackingProfileMaster): Boolean;
var
  Products: TArray<TProductMaster>;
  Profiles: TArray<TPackingProfileMaster>;
begin
  Profile := Default(TPackingProfileMaster);
  Products := FindProducts(ExactSearch(ProductID));
  if (Length(Products) = 0) or (Products[0].State.Key.ID <> ProductID) or
     (Products[0].PackingProfileID <= 0) then Exit(False);
  Profiles := FMasters.SearchPackingProfiles(ExactSearch(Products[0].PackingProfileID));
  Result := (Length(Profiles) > 0) and Profiles[0].State.Active and
    (Profiles[0].State.Key.ID = Products[0].PackingProfileID);
  if Result then Profile := Profiles[0];
end;

function TDispatchDraftService.RequireProduct(ProductID: Int64): TProductMaster;
var
  Rows: TArray<TProductMaster>;
begin
  Rows := FindProducts(ExactSearch(ProductID));
  if Length(Rows) > 0 then
    if (Rows[0].State.Key.ID = ProductID) and Rows[0].State.Active then
      Exit(Rows[0]);
  raise EDispatchDraftInvalid.Create('The selected product is no longer active or available.');
end;

procedure TDispatchDraftService.RequireDelivery(CustomerID, AddressID: Int64);
var
  Customers: TArray<TCustomerMaster>;
  Addresses: TArray<TDeliveryAddressMaster>;
begin
  Customers := FindCustomers(ExactSearch(CustomerID));
  if (Length(Customers) = 0) or (Customers[0].State.Key.ID <> CustomerID) or
     not Customers[0].State.Active then
    raise EDispatchDraftInvalid.Create('The selected customer is no longer active or available.');
  Addresses := FindAddresses(CustomerID, ExactSearch(AddressID));
  if (Length(Addresses) = 0) or (Addresses[0].State.Key.ID <> AddressID) or
     (Addresses[0].CustomerID <> CustomerID) or not Addresses[0].State.Active then
    raise EDispatchDraftInvalid.Create('Select an active delivery address for this customer.');
end;

procedure TDispatchDraftService.ValidateDraft(const Draft: TDispatchDraft);
var
  Line: TDispatchDraftLine;
  Identities: TDictionary<TGUID, Byte>;
begin
  if IsEqualGUID(Draft.DraftID, TGUID.Empty) or (Draft.Revision < 0) or (Draft.Revision = High(Integer)) then
    raise EDispatchDraftInvalid.Create('The draft identity or revision is invalid.');
  ValidateDraftText(Draft.DispatchNumber, 'Dispatch number', 60, Draft.Revision > 0);
  if (Draft.Revision = 0) and (Draft.DispatchNumber <> '') then
    raise EDispatchDraftInvalid.Create('The dispatch number is assigned when the draft is saved.');
  ValidateDraftText(Draft.PONumber, 'PO number', 100, False);
  ValidateDraftText(Draft.ReferenceText, 'Reference', 500, False);
  ValidateDraftText(Draft.Notes, 'Notes', 2000, False);
  ValidateDraftText(Draft.CorrectionReason, 'Correction reason', 500, False);
  if (Draft.Revision = 0) and (not IsEqualGUID(Draft.SupersedesDraftID, TGUID.Empty) or
      (Draft.CorrectionReason <> '')) then
    raise EDispatchDraftInvalid.Create('Use the protected correction operation to create a correction.');
  if not Draft.HasDispatchDate then
    raise EDispatchDraftInvalid.Create('Enter the dispatch date.');
  RequireDate(Draft.DispatchDate, 'Dispatch date');
  if Draft.HasPODate then
    RequireDate(Draft.PODate, 'PO date');
  if (Draft.CustomerID <= 0) or (Draft.AddressID <= 0) then
    raise EDispatchDraftInvalid.Create('Select a customer and delivery address.');
  if (Length(Draft.Lines) = 0) or (Length(Draft.Lines) > FLimits.MaxLines) then
    raise EDispatchDraftInvalid.Create('The draft has an invalid number of lines.');

  Identities := TDictionary<TGUID, Byte>.Create;
  try
    for Line in Draft.Lines do
    begin
      if IsEqualGUID(Line.LineID, TGUID.Empty) or Identities.ContainsKey(Line.LineID) then
        raise EDispatchDraftInvalid.Create('Every draft line needs a distinct identity.');
      Identities.Add(Line.LineID, 0);
      if (Line.ProductID <= 0) or (Line.Quantity <= 0) or (Line.Quantity > FLimits.Packing.MaxItemQuantity) then
        raise EDispatchDraftInvalid.Create('Every line needs a product and a quantity within the packing limit.');
      if Length(Line.Boxes) > 0 then
        ValidatePacking(Line.Quantity, Line.Boxes, Line.PartialRollConfirmed);
    end;
  finally
    Identities.Free;
  end;
end;

function TDispatchDraftService.CreateCorrection(const SourceID, CorrectionID: TGUID;
  const Reason: string): TDispatchDraft;
var
  Loaded: TDispatchDraft;
  CleanReason: string;
begin
  if IsEqualGUID(SourceID, TGUID.Empty) or IsEqualGUID(CorrectionID, TGUID.Empty) or
     IsEqualGUID(SourceID, CorrectionID) then
    raise EDispatchDraftInvalid.Create('A correction requires distinct source and draft identities.');
  CleanReason := Trim(Reason);
  ValidateDraftText(CleanReason, 'Correction reason', 500, True);
  if not FStore.TryCreateCorrection(SourceID, CorrectionID, CleanReason, Loaded) then
    raise EDispatchDraftConflict.Create('The source dispatch or correction identity is unavailable.');
  if not IsEqualGUID(Loaded.DraftID, CorrectionID) or not IsEqualGUID(Loaded.SupersedesDraftID, SourceID) or
     (Loaded.CorrectionReason <> CleanReason) or (Loaded.Revision <= 0) or (Loaded.DispatchNumber = '') then
    raise EDispatchDraftCommitUnknown.Create('The correction outcome is uncertain. Reload its exact identity.');
  Result := CloneDispatchDraft(Loaded);
end;

procedure TDispatchDraftService.ValidatePacking(Quantity: Int64; const Boxes: TArray<TPackingBox>;
  PartialRollConfirmed: Boolean);
var
  Box: TPackingBox;
  Component: TPackingComponent;
begin
  ValidateItemPacking(Quantity, Boxes, FLimits.Packing, PartialRollConfirmed);
  for Box in Boxes do
  begin
    for Component in Box.Components do
      ValidateDraftText(Component.Description, 'Packing component description', 500, False);
    ValidateDraftText(FormatPackingText(Box), 'Packing text', 500, True);
  end;
end;

procedure TDispatchDraftService.CaptureProductSnapshots(var Draft: TDispatchDraft);
var
  Index: Integer;
  ProductID: Int64;
  Product: TProductMaster;
  Products: TDictionary<Int64, TProductMaster>;
begin
  Products := TDictionary<Int64, TProductMaster>.Create;
  try
    for Index := 0 to High(Draft.Lines) do
    begin
      ProductID := Draft.Lines[Index].ProductID;
      if not Products.TryGetValue(ProductID, Product) then
      begin
        Product := RequireProduct(ProductID);
        Products.Add(ProductID, Product);
      end;
      SetProductSnapshot(Draft.Lines[Index], Product);
    end;
  finally
    Products.Free;
  end;
end;

function TDispatchDraftService.TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
var
  Loaded: TDispatchDraft;
begin
  Draft := Default(TDispatchDraft);
  if IsEqualGUID(DraftID, TGUID.Empty) then
    raise EDispatchDraftInvalid.Create('The draft identity is invalid.');
  Result := FStore.TryLoadDraft(DraftID, Loaded);
  if Result then
  begin
    if not IsEqualGUID(Loaded.DraftID, DraftID) or (Loaded.Revision <= 0) then
      raise EDispatchDraftError.Create('Draft storage returned an invalid identity or revision.');
    Draft := CloneDispatchDraft(Loaded);
  end;
end;

function TDispatchDraftService.SaveDraft(const Draft: TDispatchDraft): TDispatchDraft;
var
  SavedRevision: Integer;
  SavedNumber: string;
  Prepared: TDispatchDraft;
begin
  ValidateDraft(Draft);
  RequireDelivery(Draft.CustomerID, Draft.AddressID);
  Prepared := CloneDispatchDraft(Draft);
  if not Prepared.HasPODate then
    Prepared.PODate := 0;
  CaptureProductSnapshots(Prepared);
  Result := CloneDispatchDraft(Prepared);

  if not FStore.TrySaveDraft(Prepared, SavedRevision, SavedNumber) then
    raise EDispatchDraftConflict.Create('The draft already exists, changed, or is no longer editable. Reload it.');
  if (SavedRevision <> Draft.Revision + 1) or (Trim(SavedNumber) = '') or
     ((Draft.Revision > 0) and (SavedNumber <> Draft.DispatchNumber)) then
    raise EDispatchDraftCommitUnknown.Create('Draft storage could not confirm the saved revision. Reload and reconcile.');
  Result.Revision := SavedRevision;
  Result.DispatchNumber := SavedNumber;
end;

procedure TDispatchDraftService.ValidatePackedDraft(const Draft: TDispatchDraft);
var
  Line: TDispatchDraftLine;
begin
  ValidateDraft(Draft);
  if Draft.Revision <= 0 then
    raise EDispatchDraftInvalid.Create('Save the draft before preparing it for issue.');
  ValidateDraftText(Draft.PONumber, 'PO number', 100, True);
  if not Draft.HasPODate then
    raise EDispatchDraftInvalid.Create('Enter the PO date before issue.');
  for Line in Draft.Lines do
    if Length(Line.Boxes) = 0 then
      raise EDispatchDraftInvalid.Create('Every line needs a complete packing plan before issue.');
end;

end.

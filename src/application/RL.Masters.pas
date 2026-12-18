unit RL.Masters;

interface

uses
  System.SysUtils;

type
  EMastersError = class(Exception);
  EMastersInvalidInput = class(EMastersError);
  EMastersAccessDenied = class(EMastersError);
  EMastersConflict = class(EMastersError);
  EMastersDuplicate = class(EMastersError);
  EMastersCommitUnknown = class(EMastersError);

  TMasterKey = record
    // Both fields are zero for a create. An update uses the last loaded key.
    ID: Int64;
    Revision: Integer;
  end;

  TMasterState = record
    Key: TMasterKey;
    Active: Boolean;
  end;

  TMasterSearch = record
    Term: string;
    AfterID: Int64;
    IncludeInactive: Boolean;
  end;

  TCompanyMaster = record
    State: TMasterState;
    Name: string;
    Location: string;
  end;

  TCustomerMaster = record
    State: TMasterState;
    Code: string;
    Name: string;
  end;

  TDeliveryAddressMaster = record
    State: TMasterState;
    CustomerID: Int64;
    AddressText: string;
  end;

  TPackingProfileMaster = record
    State: TMasterState;
    Name: string;
    UnitsPerRoll: Int64;
    RollsPerBox: Int64;
  end;

  TProductMaster = record
    State: TMasterState;
    Code: string;
    LabelName: string;
    UnitName: string;
    PackingProfileID: Int64; // Zero means no preferred profile.
    PackingProfileActive: Boolean; // Lookup only. Saves use the server's state.
  end;

  IMastersOperations = interface
    function SaveCompany(Value: TCompanyMaster): TMasterKey;
    function SaveCustomer(Value: TCustomerMaster): TMasterKey;
    function SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
    function SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
    function SaveProduct(Value: TProductMaster): TMasterKey;
    // Search returns up to 100 rows in ID order. Continue after the last ID.
    function SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
    function SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
    function SearchDeliveryAddresses(CustomerID: Int64;
      Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
    function SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
    function SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
  end;

function CreateMastersService(const Repository: IMastersOperations): IMastersOperations;
procedure ValidateText(const Value, FieldName: string; MaxCharacters: Integer; Required: Boolean);

implementation

type
  TMastersService = class(TInterfacedObject, IMastersOperations)
  private
    FRepository: IMastersOperations;
  public
    constructor Create(const Repository: IMastersOperations);
    function SaveCompany(Value: TCompanyMaster): TMasterKey;
    function SaveCustomer(Value: TCustomerMaster): TMasterKey;
    function SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
    function SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
    function SaveProduct(Value: TProductMaster): TMasterKey;
    function SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
    function SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
    function SearchDeliveryAddresses(CustomerID: Int64;
      Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
    function SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
    function SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
  end;

procedure ValidateKey(const Key: TMasterKey);
begin
  if (Key.ID < 0) or (Key.Revision < 0) or ((Key.ID = 0) <> (Key.Revision = 0)) then
    raise EMastersInvalidInput.Create('Use a new record or supply its loaded ID and revision.');
end;

procedure ValidateText(const Value, FieldName: string; MaxCharacters: Integer; Required: Boolean);
var
  Index, Characters: Integer;
  CodeUnit: Word;
begin
  if Required and (Trim(Value) = '') then
    raise EMastersInvalidInput.Create(FieldName + ' is required.');

  Index := 1;
  Characters := 0;
  while Index <= Length(Value) do
  begin
    CodeUnit := Ord(Value[Index]);
    if (CodeUnit >= $D800) and (CodeUnit <= $DBFF) then
    begin
      Inc(Index);
      if Index > Length(Value) then
        raise EMastersInvalidInput.Create(FieldName + ' contains invalid Unicode.');
      CodeUnit := Ord(Value[Index]);
      if (CodeUnit < $DC00) or (CodeUnit > $DFFF) then
        raise EMastersInvalidInput.Create(FieldName + ' contains invalid Unicode.');
    end
    else if (CodeUnit = 0) or ((CodeUnit >= $DC00) and (CodeUnit <= $DFFF)) then
      raise EMastersInvalidInput.Create(FieldName + ' contains invalid Unicode.');

    Inc(Characters);
    if Characters > MaxCharacters then
      raise EMastersInvalidInput.Create(FieldName + ' exceeds its character limit.');
    Inc(Index);
  end;
end;

procedure ValidateSearch(Criteria: TMasterSearch; MaxCharacters: Integer);
begin
  if Criteria.AfterID < 0 then
    raise EMastersInvalidInput.Create('The search cursor is invalid.');
  ValidateText(Criteria.Term, 'Search term', MaxCharacters, False);
end;

function CreateMastersService(const Repository: IMastersOperations): IMastersOperations;
begin
  Result := TMastersService.Create(Repository);
end;

constructor TMastersService.Create(const Repository: IMastersOperations);
begin
  inherited Create;
  if Repository = nil then
    raise EMastersError.Create('A Masters repository is required.');
  FRepository := Repository;
end;

function TMastersService.SaveCompany(Value: TCompanyMaster): TMasterKey;
begin
  ValidateKey(Value.State.Key);
  ValidateText(Value.Name, 'Company name', 200, True);
  ValidateText(Value.Location, 'Location', 200, False);
  Result := FRepository.SaveCompany(Value);
end;

function TMastersService.SaveCustomer(Value: TCustomerMaster): TMasterKey;
begin
  ValidateKey(Value.State.Key);
  ValidateText(Value.Code, 'Customer code', 60, True);
  ValidateText(Value.Name, 'Customer name', 250, True);
  Result := FRepository.SaveCustomer(Value);
end;

function TMastersService.SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
begin
  ValidateKey(Value.State.Key);
  if Value.CustomerID <= 0 then
    raise EMastersInvalidInput.Create('Select a customer for the delivery address.');
  ValidateText(Value.AddressText, 'Delivery address', 1000, True);
  Result := FRepository.SaveDeliveryAddress(Value);
end;

function TMastersService.SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
begin
  ValidateKey(Value.State.Key);
  ValidateText(Value.Name, 'Packing profile name', 100, True);
  if (Value.UnitsPerRoll <= 0) or (Value.RollsPerBox <= 0) then
    raise EMastersInvalidInput.Create('Units per roll and rolls per box must be positive.');
  if Value.UnitsPerRoll > High(Int64) div Value.RollsPerBox then
    raise EMastersInvalidInput.Create('Packing capacity exceeds the supported range.');
  Result := FRepository.SavePackingProfile(Value);
end;

function TMastersService.SaveProduct(Value: TProductMaster): TMasterKey;
begin
  ValidateKey(Value.State.Key);
  ValidateText(Value.Code, 'Product code', 80, True);
  ValidateText(Value.LabelName, 'Label name', 250, True);
  ValidateText(Value.UnitName, 'Unit', 20, False);
  if Value.PackingProfileID < 0 then
    raise EMastersInvalidInput.Create('The packing profile ID is invalid.');
  Result := FRepository.SaveProduct(Value);
end;

function TMastersService.SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
begin
  ValidateSearch(Criteria, 200);
  Result := FRepository.SearchCompanies(Criteria);
end;

function TMastersService.SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
begin
  ValidateSearch(Criteria, 250);
  Result := FRepository.SearchCustomers(Criteria);
end;

function TMastersService.SearchDeliveryAddresses(CustomerID: Int64;
  Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
begin
  if CustomerID <= 0 then
    raise EMastersInvalidInput.Create('Select a customer for the delivery address lookup.');
  ValidateSearch(Criteria, 250);
  Result := FRepository.SearchDeliveryAddresses(CustomerID, Criteria);
end;

function TMastersService.SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
begin
  ValidateSearch(Criteria, 100);
  Result := FRepository.SearchPackingProfiles(Criteria);
end;

function TMastersService.SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
begin
  ValidateSearch(Criteria, 250);
  Result := FRepository.SearchProducts(Criteria);
end;

end.

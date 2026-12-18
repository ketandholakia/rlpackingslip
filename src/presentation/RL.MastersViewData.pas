unit RL.MastersViewData;

interface

uses
  RL.Masters;

type
  TMasterView = (mvCompanies, mvCustomers, mvAddresses, mvProducts, mvPackingProfiles);

  TMasterViewRow = record
    State: TMasterState;
    PrimaryText: string;
    SecondaryText: string;
    UnitName: string;
    UnitsPerRoll: string;
    RollsPerBox: string;
    ProfileID: Int64;
    ProfileActive: Boolean;
  end;

function SearchMasterView(const Service: IMastersOperations; View: TMasterView;
  CustomerID: Int64; const Criteria: TMasterSearch): TArray<TMasterViewRow>;
function SaveMasterView(const Service: IMastersOperations; View: TMasterView;
  CustomerID: Int64; const Row: TMasterViewRow): TMasterKey;
function FindMasterViewRow(const Service: IMastersOperations; View: TMasterView;
  CustomerID, RecordID: Int64; IncludeInactive: Boolean; out Row: TMasterViewRow): Boolean;

implementation

uses
  System.SysUtils,
  System.Generics.Collections;

function SearchMasterView(const Service: IMastersOperations; View: TMasterView;
  CustomerID: Int64; const Criteria: TMasterSearch): TArray<TMasterViewRow>;
var
  Rows: TList<TMasterViewRow>;
  Row: TMasterViewRow;
  Company: TCompanyMaster;
  Customer: TCustomerMaster;
  Address: TDeliveryAddressMaster;
  Product: TProductMaster;
  Profile: TPackingProfileMaster;
begin
  Rows := TList<TMasterViewRow>.Create;
  try
    case View of
      mvCompanies:
        for Company in Service.SearchCompanies(Criteria) do
        begin
          Row := Default(TMasterViewRow);
          Row.State := Company.State;
          Row.PrimaryText := Company.Name;
          Row.SecondaryText := Company.Location;
          Rows.Add(Row);
        end;
      mvCustomers:
        for Customer in Service.SearchCustomers(Criteria) do
        begin
          Row := Default(TMasterViewRow);
          Row.State := Customer.State;
          Row.PrimaryText := Customer.Code;
          Row.SecondaryText := Customer.Name;
          Rows.Add(Row);
        end;
      mvAddresses:
        for Address in Service.SearchDeliveryAddresses(CustomerID, Criteria) do
        begin
          Row := Default(TMasterViewRow);
          Row.State := Address.State;
          Row.PrimaryText := Address.AddressText;
          Rows.Add(Row);
        end;
      mvProducts:
        for Product in Service.SearchProducts(Criteria) do
        begin
          Row := Default(TMasterViewRow);
          Row.State := Product.State;
          Row.PrimaryText := Product.Code;
          Row.SecondaryText := Product.LabelName;
          Row.UnitName := Product.UnitName;
          Row.ProfileID := Product.PackingProfileID;
          Row.ProfileActive := Product.PackingProfileActive;
          Rows.Add(Row);
        end;
      mvPackingProfiles:
        for Profile in Service.SearchPackingProfiles(Criteria) do
        begin
          Row := Default(TMasterViewRow);
          Row.State := Profile.State;
          Row.PrimaryText := Profile.Name;
          Row.UnitsPerRoll := IntToStr(Profile.UnitsPerRoll);
          Row.RollsPerBox := IntToStr(Profile.RollsPerBox);
          Rows.Add(Row);
        end;
    end;
    Result := Rows.ToArray;
  finally
    Rows.Free;
  end;
end;

function SaveMasterView(const Service: IMastersOperations; View: TMasterView;
  CustomerID: Int64; const Row: TMasterViewRow): TMasterKey;
var
  Company: TCompanyMaster;
  Customer: TCustomerMaster;
  Address: TDeliveryAddressMaster;
  Product: TProductMaster;
  Profile: TPackingProfileMaster;
begin
  case View of
    mvCompanies:
      begin
        Company.State := Row.State;
        Company.Name := Row.PrimaryText;
        Company.Location := Row.SecondaryText;
        Result := Service.SaveCompany(Company);
      end;
    mvCustomers:
      begin
        Customer.State := Row.State;
        Customer.Code := Row.PrimaryText;
        Customer.Name := Row.SecondaryText;
        Result := Service.SaveCustomer(Customer);
      end;
    mvAddresses:
      begin
        Address.State := Row.State;
        Address.CustomerID := CustomerID;
        Address.AddressText := Row.PrimaryText;
        Result := Service.SaveDeliveryAddress(Address);
      end;
    mvProducts:
      begin
        Product := Default(TProductMaster);
        Product.State := Row.State;
        Product.Code := Row.PrimaryText;
        Product.LabelName := Row.SecondaryText;
        Product.UnitName := Row.UnitName;
        Product.PackingProfileID := Row.ProfileID;
        Result := Service.SaveProduct(Product);
      end;
    mvPackingProfiles:
      begin
        Profile.State := Row.State;
        Profile.Name := Row.PrimaryText;
        if not TryStrToInt64(Trim(Row.UnitsPerRoll), Profile.UnitsPerRoll)
          or not TryStrToInt64(Trim(Row.RollsPerBox), Profile.RollsPerBox) then
          raise EMastersInvalidInput.Create('Enter whole numbers for units per roll and rolls per box.');
        Result := Service.SavePackingProfile(Profile);
      end;
  else
    raise EMastersInvalidInput.Create('Select a Masters view.');
  end;
end;

function FindMasterViewRow(const Service: IMastersOperations; View: TMasterView;
  CustomerID, RecordID: Int64; IncludeInactive: Boolean; out Row: TMasterViewRow): Boolean;
var
  Criteria: TMasterSearch;
  Rows: TArray<TMasterViewRow>;
begin
  Row := Default(TMasterViewRow);
  if RecordID <= 0 then
    Exit(False);
  Criteria := Default(TMasterSearch);
  Criteria.AfterID := RecordID - 1;
  Criteria.IncludeInactive := IncludeInactive;
  Rows := SearchMasterView(Service, View, CustomerID, Criteria);
  Result := (Length(Rows) > 0) and (Rows[0].State.Key.ID = RecordID);
  if Result then
    Row := Rows[0];
end;

end.

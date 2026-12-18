unit RL.MastersTests;

interface

uses
  DUnitX.TestFramework,
  RL.Masters;

type
  [TestFixture]
  TMastersTests = class
  public
    [Test] procedure RejectsOverflowBeforeSavingAndAcceptsExactInt64Limit;
    [Test] procedure PreservesProductCodeAndExpectedRevision;
    [Test] procedure RejectsIncompleteIdentityAndAddressOwnershipInput;
    [Test] procedure CountsSupplementaryCharactersAsSingleCharacters;
    [Test] procedure ReloadChecksExactAddressIDAndCustomerScope;
  end;

implementation

uses
  System.SysUtils,
  RL.MastersViewData;

type
  TRecordingMasters = class(TInterfacedObject, IMastersOperations)
  public
    Saves: Integer;
    LastProduct: TProductMaster;
    LastAddressSearch: TMasterSearch;
    SearchedCustomerID: Int64;
    ReturnedAddress: TDeliveryAddressMaster;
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

function TRecordingMasters.SaveCompany(Value: TCompanyMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected repository call.');
end;

function TRecordingMasters.SaveCustomer(Value: TCustomerMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected repository call.');
end;

function TRecordingMasters.SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
begin
  raise Exception.Create('Unexpected repository call.');
end;

function TRecordingMasters.SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
begin
  raise Exception.Create('Unexpected repository call.');
end;

function TRecordingMasters.SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
begin
  raise Exception.Create('Unexpected repository call.');
end;

function TRecordingMasters.SearchDeliveryAddresses(CustomerID: Int64;
  Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
begin
  SearchedCustomerID := CustomerID;
  LastAddressSearch := Criteria;
  Result := [ReturnedAddress];
end;

function TRecordingMasters.SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
begin
  raise Exception.Create('Unexpected repository call.');
end;

function TRecordingMasters.SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
begin
  raise Exception.Create('Unexpected repository call.');
end;

function TRecordingMasters.SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
begin
  Inc(Saves);
  Result.ID := 42;
  Result.Revision := Value.State.Key.Revision + 1;
end;

function TRecordingMasters.SaveProduct(Value: TProductMaster): TMasterKey;
begin
  Inc(Saves);
  LastProduct := Value;
  Result.ID := Value.State.Key.ID;
  Result.Revision := Value.State.Key.Revision + 1;
end;

procedure TMastersTests.RejectsOverflowBeforeSavingAndAcceptsExactInt64Limit;
var
  Repository: TRecordingMasters;
  Service: IMastersOperations;
  Profile: TPackingProfileMaster;
  Saved: TMasterKey;
begin
  Repository := TRecordingMasters.Create;
  Service := CreateMastersService(Repository);
  Profile := Default(TPackingProfileMaster);
  Profile.Name := 'Large pack';
  Profile.UnitsPerRoll := High(Int64);
  Profile.RollsPerBox := 2;
  Assert.WillRaise(
    procedure
    begin
      Service.SavePackingProfile(Profile);
    end, EMastersInvalidInput);
  Assert.AreEqual(0, Repository.Saves);
  Profile.RollsPerBox := 1;
  Saved := Service.SavePackingProfile(Profile);
  Assert.AreEqual(1, Repository.Saves);
  Assert.AreEqual<Int64>(42, Saved.ID);
  Assert.AreEqual(1, Saved.Revision);
end;

procedure TMastersTests.PreservesProductCodeAndExpectedRevision;
var
  Repository: TRecordingMasters;
  Service: IMastersOperations;
  Product: TProductMaster;
  Saved: TMasterKey;
begin
  Repository := TRecordingMasters.Create;
  Service := CreateMastersService(Repository);
  Product := Default(TProductMaster);
  Product.Code := '00001234';
  Product.LabelName := 'Packing item';
  Product.State.Key.ID := 123;
  Product.State.Key.Revision := 7;

  Saved := Service.SaveProduct(Product);
  Assert.AreEqual('00001234', Repository.LastProduct.Code);
  Assert.AreEqual(7, Repository.LastProduct.State.Key.Revision);
  Assert.AreEqual<Int64>(0, Repository.LastProduct.PackingProfileID);
  Assert.AreEqual<Int64>(123, Saved.ID);
  Assert.AreEqual(8, Saved.Revision);
end;

procedure TMastersTests.RejectsIncompleteIdentityAndAddressOwnershipInput;
var
  Service: IMastersOperations;
  Customer: TCustomerMaster;
  Address: TDeliveryAddressMaster;
begin
  Service := CreateMastersService(TRecordingMasters.Create);
  Customer := Default(TCustomerMaster);
  Customer.Code := 'C-01';
  Customer.Name := 'Customer';
  Customer.State.Key.ID := 1;
  Assert.WillRaise(
    procedure
    begin
      Service.SaveCustomer(Customer);
    end, EMastersInvalidInput);

  Address := Default(TDeliveryAddressMaster);
  Address.AddressText := 'Address';
  Assert.WillRaise(
    procedure
    begin
      Service.SaveDeliveryAddress(Address);
    end, EMastersInvalidInput);
end;

procedure TMastersTests.CountsSupplementaryCharactersAsSingleCharacters;
var
  Repository: TRecordingMasters;
  Service: IMastersOperations;
  Product: TProductMaster;
begin
  Repository := TRecordingMasters.Create;
  Service := CreateMastersService(Repository);
  Product := Default(TProductMaster);
  Product.Code := 'P-01';
  Product.LabelName := StringOfChar('A', 249) + #$D83D#$DE00;
  Service.SaveProduct(Product);
  Assert.AreEqual(Product.LabelName, Repository.LastProduct.LabelName);

  Product.LabelName := Product.LabelName + 'A';
  Assert.WillRaise(
    procedure
    begin
      Service.SaveProduct(Product);
    end, EMastersInvalidInput);
  Product.LabelName := 'Invalid ' + #$D83D;
  Assert.WillRaise(
    procedure
    begin
      Service.SaveProduct(Product);
    end, EMastersInvalidInput);
  Assert.AreEqual(1, Repository.Saves);
end;

procedure TMastersTests.ReloadChecksExactAddressIDAndCustomerScope;
var
  Repository: TRecordingMasters;
  Service: IMastersOperations;
  Row: TMasterViewRow;
begin
  Repository := TRecordingMasters.Create;
  Service := CreateMastersService(Repository);
  Repository.ReturnedAddress.State.Key.ID := 80;
  Repository.ReturnedAddress.State.Key.Revision := 4;
  Repository.ReturnedAddress.AddressText := 'Latest address';

  Assert.IsFalse(FindMasterViewRow(Service, mvAddresses, 23, 79, True, Row));
  Assert.AreEqual<Int64>(0, Row.State.Key.ID);
  Assert.IsTrue(FindMasterViewRow(Service, mvAddresses, 23, 80, True, Row));
  Assert.AreEqual<Int64>(23, Repository.SearchedCustomerID);
  Assert.AreEqual<Int64>(79, Repository.LastAddressSearch.AfterID);
  Assert.AreEqual('', Repository.LastAddressSearch.Term);
  Assert.IsTrue(Repository.LastAddressSearch.IncludeInactive);
  Assert.AreEqual(4, Row.State.Key.Revision);
  Assert.AreEqual('Latest address', Row.PrimaryText);
end;

end.

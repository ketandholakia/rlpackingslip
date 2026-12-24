unit RL.DispatchImportTests;

interface

uses
  System.SysUtils, DUnitX.TestFramework, RL.ImportTable, RL.DispatchImport, RL.ImportFixtures;

type
  [TestFixture]
  TImportReaderTests = class
  private
    procedure Refused(const Bytes: TBytes; const Expected: string = 'damaged');
    procedure RefusedSheet(const SheetXml: string; const Expected: string = 'damaged');
  public
    [Test] procedure TextIsReadFromEveryStorageForm;
    [Test] procedure OnlyFilledRowsAreRead;
    [Test] procedure DatesFollowTheWorkbookDateSystem;
    [Test] procedure FormulasKeepOnlyTheirSavedResult;
    [Test] procedure HiddenSheetsAndRowsAreReported;
    [Test] procedure PasswordAndOldFormatsAreExplained;
    [Test] procedure HostileXmlIsRefused;
    [Test] procedure HostileArchivesAreRefused;
    [Test] procedure ExpandingArchivesAreRefused;
    [Test] procedure DamagedArchivesNeverCrash;
    [Test] procedure SizeLimitsHold;
    [Test] procedure CsvFollowsTheQuotingRules;
    [Test] procedure CsvDamageIsRefused;
    [Test] procedure ReportFieldsCannotBecomeFormulas;
  end;

  [TestFixture]
  TDispatchImportTests = class
  private
    FPlan: TImportPlan;
    procedure Load(const Table: TImportTable; DayFirst: Boolean = False; SavedResults: Boolean = False);
    procedure LoadSource(Matched: Boolean = True);
    procedure LoadCsv(const Lines: array of string; DayFirst: Boolean = False);
    procedure AssignNames;
    procedure HasError(Group: Integer; const Expected: string);
    procedure HasNotice(Group: Integer; const Expected: string);
    function Request(AllowRepeat: Boolean = False): TImportRequest;
    procedure Blocked(const Expected: string);
  public
    [TearDown] procedure TearDown;
    [Test] procedure SourceWorkbookGivesFiveGroups;
    [Test] procedure ConflictingRowsAreNeverFixedSilently;
    [Test] procedure RenumberingIsAnExplicitChoice;
    [Test] procedure SkippedRowsStayInTheRecord;
    [Test] procedure OneDispatchHoldsItsProducts;
    [Test] procedure PartialRollsNeedADecision;
    [Test] procedure PackingTextIsReadStrictly;
    [Test] procedure PackingMustEqualTheQuantity;
    [Test] procedure HeadingsAreFoundByName;
    [Test] procedure MissingOrRepeatedHeadingsNeedTheOperator;
    [Test] procedure TextDatesAreNeverGuessed;
    [Test] procedure OrderNumbersAreExact;
    [Test] procedure QuantitiesMustBeWholeNumbers;
    [Test] procedure FormulaResultsNeedConsent;
    [Test] procedure MissingBoxesAndRangesAreReported;
    [Test] procedure DifferentBoxTotalsNeedReview;
    [Test] procedure RowsCanBeSplitAndJoined;
    [Test] procedure OnlyIdenticalNamesMatchByThemselves;
    [Test] procedure ManyNamesAreLookedUpTogether;
    [Test] procedure ChangedMastersAreFoundByRefresh;
    [Test] procedure RequestIdentityCoversItsContent;
    [Test] procedure ReportListsEveryRow;
    [Test] procedure TenThousandRowsAreCheckedInTime;
  end;

implementation

uses
  System.Classes, System.Diagnostics, System.StrUtils, System.Math,
  RL.ImportXml, RL.ImportXlsx, RL.PackingPlanner, RL.DispatchDrafts, RL.Masters;

const
  Heading = 'Label Name,Quantity,Packing,Box No,Box Total,Customer Name,Delivery Address,Dispatch Date,PO No,PO Date';

type
  // Holds a few records and answers the way the database does.
  TListMasters = class(TInterfacedObject, IMastersOperations)
  public
    Customers: TArray<TCustomerMaster>;
    Addresses: TArray<TDeliveryAddressMaster>;
    Products: TArray<TProductMaster>;
    Calls: Integer;
    function SaveCompany(Value: TCompanyMaster): TMasterKey;
    function SaveCustomer(Value: TCustomerMaster): TMasterKey;
    function SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
    function SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
    function SaveProduct(Value: TProductMaster): TMasterKey;
    function SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
    function SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
    function SearchDeliveryAddresses(CustomerID: Int64; Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
    function SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
    function SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
  end;

  TNoDraftStore = class(TInterfacedObject, IDispatchDraftStore)
  public
    function TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
    function TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
      out DispatchNumber: string): Boolean;
    function TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
      out Draft: TDispatchDraft): Boolean;
  end;

function TNoDraftStore.TryLoadDraft(const DraftID: TGUID; out Draft: TDispatchDraft): Boolean;
begin
  Result := False;
end;

function TNoDraftStore.TrySaveDraft(const Draft: TDispatchDraft; out CommittedRevision: Integer;
  out DispatchNumber: string): Boolean;
begin
  Result := False;
end;

function TNoDraftStore.TryCreateCorrection(const SourceID, CorrectionID: TGUID; const Reason: string;
  out Draft: TDispatchDraft): Boolean;
begin
  Result := False;
end;

function TestLimits: TDispatchDraftLimits;
begin
  Result.MaxLines := 200;
  Result.Packing.MaxItemQuantity := 1000000000;
  Result.Packing.MaxBoxesPerItem := 10000;
  Result.Packing.MaxComponentsPerBox := 20;
end;

function StateOf(ID: Int64; Revision: Integer = 1; Active: Boolean = True): TMasterState;
begin
  Result.Key.ID := ID;
  Result.Key.Revision := Revision;
  Result.Active := Active;
end;

function Wanted(const State: TMasterState; const Text: string; const Criteria: TMasterSearch; Count: Integer): Boolean;
begin
  Result := (Count < 100) and (State.Key.ID > Criteria.AfterID) and (State.Active or Criteria.IncludeInactive) and
    ((Criteria.Term = '') or ContainsText(Text, Criteria.Term));
end;

function TListMasters.SaveCompany(Value: TCompanyMaster): TMasterKey;
begin
  Result := Value.State.Key;
end;

function TListMasters.SaveCustomer(Value: TCustomerMaster): TMasterKey;
begin
  Result := Value.State.Key;
end;

function TListMasters.SaveDeliveryAddress(Value: TDeliveryAddressMaster): TMasterKey;
begin
  Result := Value.State.Key;
end;

function TListMasters.SavePackingProfile(Value: TPackingProfileMaster): TMasterKey;
begin
  Result := Value.State.Key;
end;

function TListMasters.SaveProduct(Value: TProductMaster): TMasterKey;
begin
  Result := Value.State.Key;
end;

function TListMasters.SearchCompanies(Criteria: TMasterSearch): TArray<TCompanyMaster>;
begin
  Result := nil;
end;

function TListMasters.SearchPackingProfiles(Criteria: TMasterSearch): TArray<TPackingProfileMaster>;
begin
  Result := nil;
end;

function TListMasters.SearchCustomers(Criteria: TMasterSearch): TArray<TCustomerMaster>;
var
  Item: TCustomerMaster;
begin
  Result := nil;
  for Item in Customers do
    if Wanted(Item.State, Item.Code + #1 + Item.Name, Criteria, Length(Result)) then Result := Result + [Item];
end;

function TListMasters.SearchDeliveryAddresses(CustomerID: Int64; Criteria: TMasterSearch): TArray<TDeliveryAddressMaster>;
var
  Item: TDeliveryAddressMaster;
begin
  Result := nil;
  for Item in Addresses do
    if (Item.CustomerID = CustomerID) and Wanted(Item.State, Item.AddressText, Criteria, Length(Result)) then
      Result := Result + [Item];
end;

function TListMasters.SearchProducts(Criteria: TMasterSearch): TArray<TProductMaster>;
var
  Item: TProductMaster;
begin
  Inc(Calls);
  Result := nil;
  for Item in Products do
    if Wanted(Item.State, Item.Code + #1 + Item.LabelName, Criteria, Length(Result)) then Result := Result + [Item];
end;

{ TImportReaderTests }

procedure TImportReaderTests.Refused(const Bytes: TBytes; const Expected: string);
var
  Book: IImportFile;
begin
  try
    Book := OpenXlsx(Bytes);
    Book.ReadSheet(0);
  except
    on E: EImportFile do
    begin
      Assert.Contains(E.Message, Expected);
      Exit;
    end;
  end;
  Assert.Fail('The file was accepted.');
end;

procedure TImportReaderTests.RefusedSheet(const SheetXml, Expected: string);
begin
  Refused(WorkbookBytes('', [Part(SheetPart, SheetXml)]), Expected);
end;

procedure TImportReaderTests.TextIsReadFromEveryStorageForm;
var
  Row: TImportRow;
begin
  Row := ReadFirst('<row r="3"><c r="A3" t="s"><v>0</v></c><c r="B3" t="s"><v>1</v></c><c r="C3" t="s"><v>2</v></c>' +
    '<c r="D3" t="inlineStr"><is><t>In</t></is></c><c r="E3" t="str"><v>&lt;x&gt;</v></c>' +
    '<c r="F3"><v>5400094336</v></c><c r="AA3" t="b"><v>1</v></c><c r="AB3" t="e"><v>#N/A</v></c>' +
    '<c r="AC3" t="s"/></row>').Rows[0];
  Assert.AreEqual(3, Row.SourceRow);
  Assert.AreEqual('Plain', Row.Cell(0).Text);
  Assert.AreEqual('Two runs', Row.Cell(1).Text);
  Assert.AreEqual('A & B ' + #$0930 + #13, Row.Cell(2).Text);
  Assert.AreEqual('In', Row.Cell(3).Text);
  Assert.AreEqual('<x>', Row.Cell(4).Text);
  Assert.AreEqual('5400094336', Row.Cell(5).Text);
  Assert.AreEqual(Ord(ckNumber), Ord(Row.Cell(5).Kind));
  Assert.AreEqual(Ord(ckBlank), Ord(Row.Cell(6).Kind));
  Assert.AreEqual(Ord(ckOther), Ord(Row.Cell(26).Kind));
  Assert.AreEqual(Ord(ckOther), Ord(Row.Cell(27).Kind));
  Assert.AreEqual(Ord(ckBlank), Ord(Row.Cell(28).Kind));
  Assert.AreEqual(Ord(ckBlank), Ord(Row.Cell(500).Kind));
end;

procedure TImportReaderTests.OnlyFilledRowsAreRead;
var
  Table: TImportTable;
begin
  Table := OpenXlsx(SourceWorkbook).ReadSheet(0);
  Assert.AreEqual(27, Integer(Length(Table.Rows)));
  Assert.AreEqual(27, Table.Rows[26].SourceRow);
  Assert.AreEqual(1048576, ReadFirst('<row r="1048576"><c r="A1048576"><v>1</v></c></row>').Rows[0].SourceRow);
  Assert.AreEqual(0, Integer(Length(ReadFirst('<row r="5"><c r="A5" t="inlineStr"><is><t>  </t></is></c></row>').Rows)));
end;

procedure TImportReaderTests.DatesFollowTheWorkbookDateSystem;
const
  Row = '<row r="1"><c r="A1" s="1"><v>46331</v></c><c r="B1" s="2"><v>46331.5</v></c><c r="C1" s="4"><v>46331</v></c>' +
    '<c r="D1" s="1"><v>60</v></c><c r="E1" s="1"><v>59</v></c><c r="F1" s="1"><v>-1</v></c>' +
    '<c r="G1" s="3"><v>42</v></c><c r="H1" s="1"><v>9999999</v></c></row>';
var
  Cells: TArray<TImportCell>;
begin
  Cells := ReadFirst(Row).Rows[0].Cells;
  Assert.AreEqual(Ord(ckDate), Ord(Cells[0].Kind));
  Assert.IsTrue(Cells[0].Date = EncodeDate(2026, 11, 5));
  Assert.IsTrue(Cells[1].Date = EncodeDate(2026, 11, 5) + 0.5);
  Assert.AreEqual(Ord(ckNumber), Ord(Cells[2].Kind));
  Assert.AreEqual(Ord(ckOther), Ord(Cells[3].Kind));
  Assert.IsTrue(Cells[4].Date = EncodeDate(1900, 2, 28));
  Assert.AreEqual(Ord(ckOther), Ord(Cells[5].Kind));
  Assert.IsTrue(Cells[6].PaddedByFormat);
  Assert.AreEqual(Ord(ckOther), Ord(Cells[7].Kind));
  Cells := OpenXlsx(WorkbookBytes(Row, [Part('xl/workbook.xml',
    '<workbook xmlns:r="r"><workbookPr date1904="1"/><sheets><sheet name="A" r:id="rId1"/></sheets></workbook>')]))
    .ReadSheet(0).Rows[0].Cells;
  Assert.IsTrue(Cells[0].Date = EncodeDate(2026, 11, 5) + 1462);
  Assert.IsTrue(Cells[3].Date = EncodeDate(1904, 3, 1));
end;

procedure TImportReaderTests.FormulasKeepOnlyTheirSavedResult;
var
  Cells: TArray<TImportCell>;
begin
  Cells := ReadFirst('<row r="1"><c r="A1"><f>WEBSERVICE("http://127.0.0.1:1/")</f><v>12</v></c>' +
    '<c r="B1"><f>1+1</f></c><c r="C1" t="str"><f>"a"</f><v>a</v></c></row>').Rows[0].Cells;
  Assert.AreEqual('12', Cells[0].Text);
  Assert.IsTrue(Cells[0].IsFormula);
  Assert.AreEqual(Ord(ckOther), Ord(Cells[1].Kind));
  Assert.AreEqual('a', Cells[2].Text);
  Assert.IsTrue(Cells[2].IsFormula);
end;

procedure TImportReaderTests.HiddenSheetsAndRowsAreReported;
var
  Book: IImportFile;
begin
  Book := OpenXlsx(WorkbookBytes('<row r="1" hidden="1"><c r="A1"><v>1</v></c></row>', [Part('xl/workbook.xml',
    '<workbook xmlns:r="r"><sheets><sheet name="A" state="veryHidden" r:id="rId1"/>' +
    '<sheet name="B &amp; C" r:id="rId1"/></sheets></workbook>')]));
  Assert.AreEqual(2, Integer(Length(Book.Sheets)));
  Assert.IsTrue(Book.Sheets[0].Hidden);
  Assert.IsFalse(Book.Sheets[1].Hidden);
  Assert.AreEqual('B & C', Book.Sheets[1].Name);
  Assert.IsTrue(Book.ReadSheet(1).Rows[0].Hidden);
end;

procedure TImportReaderTests.PasswordAndOldFormatsAreExplained;
var
  Bytes: TBytes;
  Index: Integer;
begin
  Refused(TBytes.Create($D0, $CF, $11, $E0, $A1, $B1, $1A, $E1), 'password');
  Refused(TEncoding.UTF8.GetBytes('Label Name,Quantity'), 'not an Excel');
  Refused(nil, 'not an Excel');
  // Mark every directory entry as encrypted.
  Bytes := SourceWorkbook;
  for Index := 0 to High(Bytes) - 9 do
    if (Bytes[Index] = $50) and (Bytes[Index + 1] = $4B) and (Bytes[Index + 2] = 1) and (Bytes[Index + 3] = 2) then
      Bytes[Index + 8] := Bytes[Index + 8] or 1;
  Refused(Bytes, 'password');
end;

procedure TImportReaderTests.HostileXmlIsRefused;
const
  Open = '<worksheet><sheetData>';
  Close = '</sheetData></worksheet>';
begin
  RefusedSheet('<!DOCTYPE x [<!ENTITY a SYSTEM "file:///c:/windows/win.ini">]>' + Open + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1" t="str"><v>&a;</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1" t="str"><v>&#0;</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1" t="str"><v>&#xD800;</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1">' + Close);
  RefusedSheet(Open);
  RefusedSheet(Open + '<row r="1"></sheetData></row></worksheet>');
  RefusedSheet(DupeString('<a>', 100000));
  RefusedSheet(Open + '<row r="2"><c r="A2"><v>1</v></c></row><row r="1"/>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="B1"><v>1</v></c><c r="A1"><v>1</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A2"><v>1</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="ZZZZ1"><v>1</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1048577"><c><v>1</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1" t="s"><v>99</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1" t="s"><v>-1</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1"><v>NAN</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1"><v>twelve</v></c></row>' + Close);
  RefusedSheet(Open + '<row r="1"><c r="A1" t="zz"><v>1</v></c></row>' + Close);
end;

procedure TImportReaderTests.HostileArchivesAreRefused;
const
  Rel = '<Relationships><Relationship Id="rId1" Type="x/worksheet" Target="%s"/></Relationships>';
begin
  Refused(ZipOf([Part('a.txt', 'x')]));
  Refused(WorkbookBytes('', [Part('../evil.xml', 'x')]));
  Refused(WorkbookBytes('', [Part('XL/WORKSHEETS/SHEET1.XML', 'x')]));
  Refused(WorkbookBytes('', [Part('xl/_rels/workbook.xml.rels', Format(Rel, ['../../../secret.xml']))]));
  Refused(WorkbookBytes('', [Part('xl/_rels/workbook.xml.rels', Format(Rel, ['file:///c:/windows/win.ini']))]));
  Refused(WorkbookBytes('', [Part('xl/_rels/workbook.xml.rels', Format(Rel, ['worksheets/none.xml']))]));
  Refused(WorkbookBytes('', [Part('xl/_rels/workbook.xml.rels', StringReplace(Format(Rel, ['http://127.0.0.1:1/a']),
    'Id=', 'TargetMode="External" Id=', []))]));
  Refused(WorkbookBytes('', [Part('xl/workbook.xml', '<workbook><sheets/></workbook>')]), 'no worksheet');
end;

procedure TImportReaderTests.ExpandingArchivesAreRefused;
begin
  Refused(WorkbookBytes('', [Part(SheetPart, StringOfChar(' ', 65 * 1024 * 1024))]), 'unpacks to far more');
end;

procedure TImportReaderTests.DamagedArchivesNeverCrash;
var
  Good, Bad: TBytes;
  Index, RefusedCount: Integer;
begin
  Good := SourceWorkbook;
  RefusedCount := 0;
  RandSeed := 20261224;
  for Index := 1 to 400 do
  begin
    Bad := Copy(Good);
    if Index mod 4 = 0 then
      SetLength(Bad, Random(Length(Bad)))
    else
      Bad[Random(Length(Bad))] := Random(256);
    try
      OpenXlsx(Bad).ReadSheet(0);
    except
      on E: EImportFile do Inc(RefusedCount);
    end;
  end;
  Assert.IsTrue(RefusedCount > 100, IntToStr(RefusedCount));
end;

procedure TImportReaderTests.SizeLimitsHold;
var
  Builder: TStringBuilder;
  Index: Integer;
  Bytes: TBytes;
  Watch: TStopwatch;
begin
  Builder := TStringBuilder.Create;
  try
    for Index := 1 to MaxImportRows + 1 do Builder.AppendFormat('<row r="%d"><c r="A%d"><v>1</v></c></row>', [Index, Index]);
    Watch := TStopwatch.StartNew;
    Assert.AreEqual(MaxImportRows + 1, Integer(Length(ReadFirst(Builder.ToString).Rows)));
    Assert.IsTrue(Watch.ElapsedMilliseconds < 2000, IntToStr(Watch.ElapsedMilliseconds) + ' ms');
    Builder.Append('<row r="20000"><c r="A20000"><v>1</v></c></row>');
    Refused(WorkbookBytes(Builder.ToString, []), 'more than 10000');
  finally
    Builder.Free;
  end;
  Refused(WorkbookBytes('<row r="1"><c r="IW1"><v>1</v></c></row>', []), 'beyond column 256');
  Refused(WorkbookBytes('<row r="1"><c r="A1" t="str"><v>' + StringOfChar('a', 4001) + '</v></c></row>', []), 'more text');
  SetLength(Bytes, MaxImportFileBytes + 1);
  Refused(Bytes, '20 MB');
end;

procedure TImportReaderTests.CsvFollowsTheQuotingRules;
var
  Table: TImportTable;
begin
  Table := ReadCsvTable(TBytes.Create($EF, $BB, $BF) + TEncoding.UTF8.GetBytes(
    'a;"b;""c"""' + #13#10 + ';;' + #13#10 + '"two' + #13#10 + 'lines";' + #$0930 + ';'), ';');
  Assert.AreEqual(2, Integer(Length(Table.Rows)));
  Assert.AreEqual('b;"c"', Table.Rows[0].Cell(1).Text);
  Assert.AreEqual(3, Table.Rows[1].SourceRow);
  Assert.AreEqual('two' + #13#10 + 'lines', Table.Rows[1].Cell(0).Text);
  Assert.AreEqual(string(#$0930), Table.Rows[1].Cell(1).Text);
  Assert.AreEqual('0012', ReadCsvTable(TEncoding.UTF8.GetBytes('0012'), ',').Rows[0].Cell(0).Text);
end;

procedure TImportReaderTests.CsvDamageIsRefused;

  procedure Bad(const Bytes: TBytes; const Expected: string);
  begin
    try
      ReadCsvTable(Bytes, ',');
    except
      on E: EImportFile do
      begin
        Assert.Contains(E.Message, Expected);
        Exit;
      end;
    end;
    Assert.Fail('Accepted: ' + Expected);
  end;

begin
  Bad(TEncoding.UTF8.GetBytes('a,"b'), 'not closed');
  Bad(TEncoding.UTF8.GetBytes('"a"b,c'), 'closing quotation');
  Bad(TEncoding.UTF8.GetBytes('a"b,c'), 'unquoted');
  Bad(TBytes.Create(Ord('a'), $E9, Ord(',')), 'UTF-8');
  Bad(TBytes.Create($FF, $FE, Ord('a'), 0), 'UTF-8');
  Bad(TBytes.Create(Ord('a'), 0, Ord('b')), 'not a text file');
  Bad(TEncoding.UTF8.GetBytes(StringOfChar(',', 300)), 'too many columns');
  Bad(TEncoding.UTF8.GetBytes(StringOfChar('a', 4001)), 'too long');
  Bad(TEncoding.UTF8.GetBytes(DupeString('a'#10, MaxImportRows + 2)), 'more than 10000');
end;

procedure TImportReaderTests.ReportFieldsCannotBecomeFormulas;
begin
  Assert.AreEqual('"''=1+1"', SafeCsvField('=1+1'));
  Assert.AreEqual('"''@a"', SafeCsvField('@a'));
  Assert.AreEqual('"''-1"', SafeCsvField('-1'));
  Assert.AreEqual('"''+1"', SafeCsvField('+1'));
  Assert.AreEqual('"a ""b"""', SafeCsvField('a "b"'));
end;

{ TDispatchImportTests }

procedure TDispatchImportTests.TearDown;
begin
  FreeAndNil(FPlan);
end;

procedure TDispatchImportTests.Load(const Table: TImportTable; DayFirst, SavedResults: Boolean);
var
  Options: TImportOptions;
begin
  FreeAndNil(FPlan);
  Options := SuggestImportOptions(Table);
  Options.DayFirst := DayFirst;
  Options.UseSavedResults := SavedResults;
  FPlan := TImportPlan.Create(Table, Options, TestLimits);
end;

procedure TDispatchImportTests.AssignNames;
var
  Name: TImportName;
  Next: Integer;
begin
  Next := 0;
  for Name in FPlan.Names do
  begin
    var Matched := Name;
    Inc(Next);
    Matched.ID := Next;
    Matched.Revision := 1;
    Matched.Display := 'M' + IntToStr(Next);
    FPlan.SetName(Matched);
  end;
  FPlan.Check;
end;

procedure TDispatchImportTests.LoadSource(Matched: Boolean);
begin
  Load(OpenXlsx(SourceWorkbook).ReadSheet(0));
  if Matched then AssignNames;
end;

procedure TDispatchImportTests.LoadCsv(const Lines: array of string; DayFirst: Boolean);
var
  Text, Line: string;
begin
  Text := Heading;
  for Line in Lines do Text := Text + #10 + Line;
  Load(ReadCsvTable(TEncoding.UTF8.GetBytes(Text), ','), DayFirst);
  AssignNames;
end;

function Csv(const Product, Quantity, Packing: string; BoxNo, BoxTotal: Integer; const Date: string = '2026-11-05';
  const PO: string = 'PO1'): string;
begin
  Result := Format('%s,%s,%s,%d,%d,Customer,Address,%s,%s,2026-10-27',
    [Product, Quantity, Packing, BoxNo, BoxTotal, Date, PO]);
end;

procedure TDispatchImportTests.HasError(Group: Integer; const Expected: string);
begin
  Assert.Contains(string.Join(#10, FPlan.Groups[Group].Errors), Expected);
  Assert.IsFalse(FPlan.Groups[Group].Ready);
end;

procedure TDispatchImportTests.HasNotice(Group: Integer; const Expected: string);
begin
  Assert.Contains(string.Join(#10, FPlan.Groups[Group].Notices), Expected);
end;

function TDispatchImportTests.Request(AllowRepeat: Boolean): TImportRequest;
begin
  Result := FPlan.BuildRequest(StringOfChar('a', 64), 'Marks.xlsx', 'Sheet1', AllowRepeat);
end;

procedure TDispatchImportTests.Blocked(const Expected: string);
begin
  Assert.WillRaiseWithMessageRegex(procedure begin Request; end, EImportNotReady, Expected);
end;

procedure TDispatchImportTests.SourceWorkbookGivesFiveGroups;
var
  Index, Ready: Integer;
  Item: TImportRecord;
begin
  LoadSource;
  Assert.AreEqual(26, Integer(Length(FPlan.Records)));
  Assert.AreEqual(5, Integer(FPlan.Groups.Count));
  for Item in FPlan.Records do
  begin
    Assert.AreEqual(0, Integer(Length(Item.Errors)));
    Assert.AreEqual('5400094336', Item.PONumber);
    Assert.IsTrue(Item.DispatchDate = EncodeDate(2026, 11, 5));
    Assert.IsTrue(Item.PODate = EncodeDate(2026, 10, 27));
  end;
  Assert.AreEqual(2, FPlan.Records[0].SourceRow);
  Assert.AreEqual('Plot 1, Example Estate' + sLineBreak + 'Example Town', FPlan.Records[0].AddressText);
  FPlan.DecidePartial(FPlan.Groups[3], pdPartialRolls);
  Ready := 0;
  for Index := 0 to 3 do
  begin
    Assert.IsTrue(FPlan.Groups[Index].Ready, string.Join(' ', FPlan.Groups[Index].Errors));
    Inc(Ready, FPlan.Groups[Index].ActiveRows);
  end;
  Assert.AreEqual(21, Ready);
  Assert.AreEqual(5, FPlan.Groups[4].ActiveRows);
  HasError(4, 'Rows 23-27 are all box 1 of 2.');
  HasError(4, 'Box 2 of 2 is missing.');
end;

procedure TDispatchImportTests.ConflictingRowsAreNeverFixedSilently;
var
  Saved: TImportRequest;
  Line: TDispatchDraftLine;
  Total: Int64;
  Box: TPackingBox;
begin
  LoadSource;
  FPlan.DecidePartial(FPlan.Groups[3], pdPartialRolls);
  Blocked('Item 5 still has problems');
  FPlan.Groups[4].Selected := False;
  Saved := Request;
  Assert.AreEqual(21, Saved.Count(rsImported));
  Assert.AreEqual(5, Saved.Count(rsNotSelected));
  Assert.AreEqual(26, Integer(Length(Saved.Rows)));
  Assert.Contains(Saved.Rows[25].IssueText, 'all box 1 of 2');
  Assert.AreEqual(1, Integer(Length(Saved.Drafts)));
  Assert.AreEqual(4, Integer(Length(Saved.Drafts[0].Lines)));
  Line := Saved.Drafts[0].Lines[0];
  Total := 0;
  for Box in Line.Boxes do Inc(Total, Box.Quantity);
  Assert.AreEqual<Int64>(100500, Line.Quantity);
  Assert.AreEqual<Int64>(100500, Total);
  Assert.AreEqual(17, Integer(Length(Line.Boxes)));
end;

procedure TDispatchImportTests.RenumberingIsAnExplicitChoice;
var
  Saved: TImportRequest;
begin
  LoadSource;
  FPlan.DecidePartial(FPlan.Groups[3], pdPartialRolls);
  FPlan.Renumber(FPlan.Groups[4]);
  Assert.IsTrue(FPlan.Groups[4].Ready);
  HasNotice(4, 'renumbered 1 to 5');
  Assert.AreEqual(5, FPlan.BoxNumber(FPlan.Groups[4], 25));
  Saved := Request;
  Assert.AreEqual(26, Saved.Count(rsImported));
  Assert.AreEqual(5, Saved.Rows[25].BoxNo);
  Assert.Contains(Saved.Rows[25].IssueText, 'renumbered');
  Assert.Contains(Saved.Rows[25].NormalizedJSON, '"boxNo":1');
end;

procedure TDispatchImportTests.SkippedRowsStayInTheRecord;
var
  Saved: TImportRequest;
begin
  LoadSource;
  FPlan.DecidePartial(FPlan.Groups[3], pdFullRolls);
  FPlan.SetSkipped([22, 23, 24, 25], True);
  HasError(4, 'Box 2 of 2 is missing.');
  FPlan.SetSkipped([21], True);
  Assert.AreEqual(0, FPlan.Groups[4].ActiveRows);
  Saved := Request;
  Assert.AreEqual(5, Saved.Count(rsSkipped));
  Assert.AreEqual(-1, Saved.Rows[25].DraftIndex);
  FPlan.SetSkipped([21, 22], False);
  HasError(4, 'Rows 23-24 are all box 1 of 2.');
  Assert.WillRaise(procedure begin FPlan.SetSkipped([0, 25], True); end, EImportNotReady);
end;

procedure TDispatchImportTests.OneDispatchHoldsItsProducts;
var
  Saved: TImportRequest;
begin
  LoadCsv([Csv('A', '1500', '1 x 1500', 1, 1), Csv('B', '3000', '2 x 1500', 1, 1),
    Csv('A', '1500', '1 x 1500', 1, 1, '2026-11-06'), Csv('A', '1500', '1 x 1500', 1, 1, '2026-11-05', 'PO2')]);
  Saved := Request(True);
  Assert.AreEqual(3, Integer(Length(Saved.Drafts)));
  Assert.AreEqual(2, Integer(Length(Saved.Drafts[0].Lines)));
  Assert.IsTrue(Saved.Drafts[1].DispatchDate = EncodeDate(2026, 11, 6));
  Assert.AreEqual('PO2', Saved.Drafts[2].PONumber);
  Assert.IsTrue(Saved.AllowRepeat);
  Assert.AreEqual(0, Saved.Drafts[0].Revision);
end;

procedure TDispatchImportTests.PartialRollsNeedADecision;
var
  Saved: TImportRequest;
begin
  LoadSource;
  HasError(3, 'Say whether it is a partial roll');
  FPlan.DecidePartial(FPlan.Groups[3], pdPartialRolls);
  FPlan.Groups[4].Selected := False;
  Saved := Request;
  Assert.IsTrue(Saved.Drafts[0].Lines[3].PartialRollConfirmed);
  Assert.IsTrue(Saved.Drafts[0].Lines[3].Boxes[0].Components[2].IsPartialRoll);
  Assert.IsFalse(Saved.Drafts[0].Lines[3].Boxes[0].Components[0].IsPartialRoll);
  FPlan.DecidePartial(FPlan.Groups[3], pdFullRolls);
  Saved := Request;
  Assert.IsFalse(Saved.Drafts[0].Lines[3].PartialRollConfirmed);
  Assert.IsFalse(Saved.Drafts[0].Lines[3].Boxes[0].Components[2].IsPartialRoll);
end;

procedure TDispatchImportTests.PackingTextIsReadStrictly;

  procedure Good(const Text, Expected: string);
  var
    Parts: TArray<TPackingComponent>;
    Item: TPackingComponent;
    Found: string;
  begin
    Assert.IsTrue(TryParsePacking(Text, Parts), Text);
    Found := '';
    for Item in Parts do Found := Found + Format('%dx%d ', [Item.RollCount, Item.UnitsPerRoll]);
    Assert.AreEqual(Expected, Trim(Found), Text);
  end;

var
  Bad: string;
  Parts: TArray<TPackingComponent>;
begin
  Good('4 Roll x 1500', '4x1500');
  Good('9RL x 1500 + 1RL x 1000 + 1RL x 500', '9x1500 1x1000 1x500');
  Good('9RLX1500+1RL.X1000 NOS.', '9x1500 1x1000');
  Good('9 RLS ' + #$00D7 + ' 1500' + #10 + '1 roll * 500 labels', '9x1500 1x500');
  Good('5x1500', '5x1500');
  Good(' 5 ROLLS X 1500 PCS & 1 x 20 ', '5x1500 1x20');
  for Bad in TArray<string>.Create('', '5 rolls', '5 x', 'x 1500', '5 x 1,500', '5 x 1500 +', '5 x 15.5', '-5 x 1500',
    '0 x 1500', '5 boxes x 1500', '5 x 1500 approx', '5 x 1500 1 x 500', '5 x x 1500', '99999999999999 x 1') do
    Assert.IsFalse(TryParsePacking(Bad, Parts), Bad);
end;

procedure TDispatchImportTests.PackingMustEqualTheQuantity;
begin
  LoadCsv([Csv('A', '7500', '4 x 1500', 1, 2), Csv('A', '7500', 'five rolls', 2, 2)]);
  HasError(0, 'Row 2: the packing does not add up');
  HasError(0, 'Row 3: the packing text is not understood');
  FPlan.SetPacking([0], '3 x 1500');
  HasError(0, 'Row 2: the packing does not add up');
  Assert.WillRaise(procedure begin FPlan.SetPacking([1], 'five'); end, EImportNotReady);
  FPlan.SetPacking([0, 1], '5 x 1500');
  Assert.IsTrue(FPlan.Groups[0].Ready, string.Join(' ', FPlan.Groups[0].Errors));
  HasNotice(0, 'Row 3: the packing was entered by hand');
  Assert.Contains(Request.Rows[1].NormalizedJSON, 'five rolls');
end;

procedure TDispatchImportTests.HeadingsAreFoundByName;
begin
  Load(ReadCsvTable(TEncoding.UTF8.GetBytes('Packing list,,' + #10 +
    'PO  DATE ,po no, Dispatch Date,Extra,DELIVERY ADDRESS,Customer Name,Box Total,Box No,Packing,Quantity,label name' + #10 +
    '2026-10-27,007,2026-11-05,x,Address,Customer,1,1,1 x 5,5,Product'), ','));
  Assert.AreEqual(1, Integer(Length(FPlan.Records)));
  Assert.AreEqual('Product', FPlan.Records[0].LabelName);
  Assert.AreEqual('007', FPlan.Records[0].PONumber);
  Assert.AreEqual<Int64>(5, FPlan.Records[0].Quantity);
  Assert.AreEqual(0, Integer(Length(FPlan.Records[0].Errors)));
  Assert.Contains(FPlan.Records[0].RawJSON, '"D":"x"');
end;

procedure TDispatchImportTests.MissingOrRepeatedHeadingsNeedTheOperator;
var
  Table: TImportTable;
  Options: TImportOptions;
begin
  Table := ReadCsvTable(TEncoding.UTF8.GetBytes(StringReplace(Heading, 'PO Date', 'Box No', []) + #10 +
    Csv('A', '5', '1 x 5', 1, 1)), ',');
  Options := SuggestImportOptions(Table);
  Assert.AreEqual(-1, Options.Mapping[ifPODate]);
  Assert.AreEqual(-1, Options.Mapping[ifBoxNo]);
  Assert.AreEqual(8, Options.Mapping[ifPONumber]);
  Assert.WillRaiseWithMessageRegex(procedure begin TImportPlan.Create(Table, Options, TestLimits); end,
    EImportNotReady, 'Box No');
  Options.Mapping[ifBoxNo] := 3;
  Options.Mapping[ifPODate] := 3;
  Assert.WillRaiseWithMessageRegex(procedure begin TImportPlan.Create(Table, Options, TestLimits); end,
    EImportNotReady, 'Column D is used for both');
  Options.Mapping[ifPODate] := 9;
  FPlan := TImportPlan.Create(Table, Options, TestLimits);
  Assert.AreEqual(0, Integer(Length(FPlan.Records[0].Errors)));
  SetLength(Table.Rows, 1);
  Assert.WillRaiseWithMessageRegex(procedure begin TImportPlan.Create(Table, Options, TestLimits); end,
    EImportNotReady, 'no filled rows');
end;

procedure TDispatchImportTests.TextDatesAreNeverGuessed;
var
  Bad: string;
begin
  LoadCsv([Csv('A', '5', '1 x 5', 1, 1, '05/11/2026')]);
  HasError(0, 'tick "Text dates are day/month/year"');
  LoadCsv([Csv('A', '5', '1 x 5', 1, 1, '05/11/2026')], True);
  Assert.IsTrue(FPlan.Records[0].DispatchDate = EncodeDate(2026, 11, 5));
  LoadCsv([Csv('A', '5', '1 x 5', 1, 1, '5.11.2026')], True);
  Assert.IsTrue(FPlan.Records[0].DispatchDate = EncodeDate(2026, 11, 5));
  for Bad in TArray<string>.Create('11/25/2026', '05/11/26', '31/02/2026', '2026/11/05', '5 Nov 2026', '46331',
    '2026-02-30', '05/11/1926', '2026-11-05 10:00') do
  begin
    LoadCsv([Csv('A', '5', '1 x 5', 1, 1, Bad)], True);
    Assert.AreEqual(1, Integer(Length(FPlan.Records[0].Errors)), Bad);
  end;
  Load(ReadFirst(StringReplace(SourceSheetData, 's="1"><v>46331<', 's="0"><v>46331<', [])));
  Assert.Contains(FPlan.Records[0].Errors[0], 'plain number, not a date');
  LoadCsv([Csv('A', '5', '1 x 5', 1, 1, '2026-10-01')]);
  HasNotice(0, 'before the PO date');
end;

procedure TDispatchImportTests.OrderNumbersAreExact;

  function Order(const Cell: string): TImportRecord;
  begin
    Load(ReadFirst(StringReplace(SourceSheetData, '<c r="I2" s="0"><v>5400094336</v></c>', Cell, [])));
    Result := FPlan.Records[0];
  end;

begin
  Assert.AreEqual('5400094336', Order('<c r="I2"><v>5.400094336E9</v></c>').PONumber);
  Assert.AreEqual('5400094336', Order('<c r="I2"><v>5400094336.0</v></c>').PONumber);
  Assert.AreEqual('0005400094336', Order('<c r="I2" t="str"><v> 0005400094336 </v></c>').PONumber);
  Assert.AreEqual('1.5E3', Order('<c r="I2" t="str"><v>1.5E3</v></c>').PONumber);
  Assert.AreEqual('42', Order('<c r="I2" s="3"><v>42</v></c>').PONumber);
  Assert.Contains(FPlan.Records[0].Notices[0], 'leading zeros');
  Assert.Contains(Order('<c r="I2"><v>1234567890123456</v></c>').Errors[0], 'Enter it as text');
  Assert.Contains(Order('<c r="I2"><v>1.23E+20</v></c>').Errors[0], 'Enter it as text');
  Assert.Contains(Order('<c r="I2"><v>4500.5</v></c>').Errors[0], 'Enter it as text');
  Assert.Contains(Order('<c r="I2" s="1"><v>46331</v></c>').Errors[0], 'formatted as a date');
  Assert.Contains(Order('').Errors[0], 'PO No is empty');
  Assert.Contains(Order('<c r="I2" t="str"><v>' + StringOfChar('9', 101) + '</v></c>').Errors[0], 'limit');
  Assert.Contains(Order('<c r="I2" t="str"><v>a&#7;b</v></c>').Errors[0], 'cannot be printed');
end;

procedure TDispatchImportTests.QuantitiesMustBeWholeNumbers;
var
  Bad: string;
begin
  for Bad in TArray<string>.Create('0', '-5', '1.5', '"1,500"', '5 NOS', '', '$10', '1E3', '9999999999999999999') do
  begin
    LoadCsv([Csv('A', Bad, '1 x 5', 1, 1)]);
    Assert.AreEqual(1, Integer(Length(FPlan.Records[0].Errors)), Bad);
    Assert.IsFalse(FPlan.Groups[0].Ready);
  end;
  LoadCsv([Csv('A', '2000000000', '1 x 2000000000', 1, 1)]);
  HasError(0, 'outside the packing limit');
  LoadCsv([Csv('A', '5', '999999999999 x 999999999999', 1, 1)]);
  HasError(0, 'does not add up');
end;

procedure TDispatchImportTests.FormulaResultsNeedConsent;
var
  Table: TImportTable;
begin
  Table := ReadFirst(StringReplace(SourceSheetData, '<c r="B2" s="0"><v>', '<c r="B2" s="0"><f>4*1500</f><v>', []));
  Load(Table);
  AssignNames;
  HasError(0, 'Row 2: Quantity is a formula');
  Load(Table, False, True);
  AssignNames;
  Assert.IsTrue(FPlan.Groups[0].Ready);
  HasNotice(0, 'Row 2: Quantity is the result Excel last saved');
  Assert.Contains(FPlan.Records[0].RawJSON, '"formulas":["B"]');
end;

procedure TDispatchImportTests.MissingBoxesAndRangesAreReported;
begin
  LoadCsv([Csv('A', '5', '1 x 5', 2, 9), Csv('A', '5', '1 x 5', 3, 9), Csv('A', '5', '1 x 5', 12, 9)]);
  HasError(0, 'Row 4 is box 12, but there are only 9 boxes.');
  HasError(0, 'Boxes 1, 4-9 of 9 are missing.');
  // A huge claimed total must not cost time or memory.
  LoadCsv([Csv('A', '5', '1 x 5', 1, 1000000)]);
  HasError(0, 'are missing');
  LoadCsv([Csv('A', '5', '1 x 5', 1, 1000001)]);
  HasError(0, 'Box Total must be a whole number');
end;

procedure TDispatchImportTests.DifferentBoxTotalsNeedReview;
var
  Saved: TImportRequest;
begin
  LoadCsv([Csv('A', '5', '1 x 5', 1, 2), Csv('A', '5', '1 x 5', 1, 1), Csv('A', '5', '1 x 5', 2, 2)]);
  Assert.AreEqual(2, Integer(FPlan.Groups.Count));
  HasError(0, 'in another item of this dispatch');
  HasError(1, 'in another item of this dispatch');
  FPlan.KeepSeparate(FPlan.Groups[1]);
  Assert.IsTrue(FPlan.Groups[0].Ready);
  Assert.IsTrue(FPlan.Groups[1].Ready);
  Saved := Request;
  Assert.AreEqual(1, Integer(Length(Saved.Drafts)));
  Assert.AreEqual(2, Integer(Length(Saved.Drafts[0].Lines)));
end;

procedure TDispatchImportTests.RowsCanBeSplitAndJoined;
begin
  LoadSource;
  FPlan.Split([23, 24, 25]);
  Assert.AreEqual(6, Integer(FPlan.Groups.Count));
  Assert.AreEqual(2, FPlan.Groups[4].ActiveRows);
  Assert.AreEqual(3, FPlan.Groups[5].ActiveRows);
  HasError(4, 'Rows 23-24 are all box 1 of 2.');
  HasError(5, 'Rows 25-27 are all box 1 of 2.');
  HasNotice(4, 'separate item');
  Assert.WillRaise(procedure begin FPlan.Split([21, 22]); end, EImportNotReady);
  FPlan.Merge(FPlan.Groups[5]);
  Assert.AreEqual(5, Integer(FPlan.Groups.Count));
  Assert.AreEqual(5, FPlan.Groups[4].ActiveRows);
  Assert.AreEqual(21, FPlan.Groups[4].Rows[0]);
  Assert.WillRaise(procedure begin FPlan.Merge(FPlan.Groups[0]); end, EImportNotReady);

  LoadCsv([Csv('A', '5', '1 x 5', 1, 1), Csv('A', '5', '1 x 5', 1, 2)]);
  FPlan.Merge(FPlan.Groups[0]);
  HasError(0, 'different box totals');
  FPlan.Renumber(FPlan.Groups[0]);
  Assert.IsTrue(FPlan.Groups[0].Ready);
end;

function SampleMasters: TListMasters;
var
  Customer: TCustomerMaster;
  Address: TDeliveryAddressMaster;
  Product: TProductMaster;

  procedure AddCustomer(const State: TMasterState; const Code, Name: string);
  begin
    Customer.State := State;
    Customer.Code := Code;
    Customer.Name := Name;
    Result.Customers := Result.Customers + [Customer];
  end;

  procedure AddAddress(ID, Owner: Int64; const Text: string);
  begin
    Address.State := StateOf(ID);
    Address.CustomerID := Owner;
    Address.AddressText := Text;
    Result.Addresses := Result.Addresses + [Address];
  end;

  procedure AddProduct(const State: TMasterState; const Code, Name: string);
  begin
    Product := Default(TProductMaster);
    Product.State := State;
    Product.Code := Code;
    Product.LabelName := Name;
    Product.UnitName := 'NOS';
    Result.Products := Result.Products + [Product];
  end;

begin
  Result := TListMasters.Create;
  AddCustomer(StateOf(1), 'EX', 'Example  Customer Ltd');
  AddCustomer(StateOf(2), 'EX2', 'Example Customer Ltd 2');
  AddAddress(10, 2, 'Plot 1, Example Estate Example Town');
  AddAddress(11, 1, 'PLOT 1, EXAMPLE ESTATE' + #13#10 + 'EXAMPLE TOWN');
  AddProduct(StateOf(20, 3), '203270', 'SAMPLE 250ML');
  AddProduct(StateOf(21), 'X', '205901 SAMPLE GRANDE BOX');
  AddProduct(StateOf(22), 'Y', '206367 SAMPLE BOX LABEL');
  AddProduct(StateOf(23), '206367', 'SAMPLE BOX LABEL');
  AddProduct(StateOf(24, 1, False), '205703', 'SAMPLE 505 - 100ML');
  AddProduct(StateOf(25), '203074', 'SAMPLE BOX LABELS');
end;

function ServiceFor(const Masters: IMastersOperations): TDispatchImportService;
begin
  Result := TDispatchImportService.Create(TDispatchDraftService.Create(Masters, TNoDraftStore.Create, TestLimits), nil);
end;

procedure TDispatchImportTests.OnlyIdenticalNamesMatchByThemselves;
var
  Service: TDispatchImportService;
  Names: TArray<TImportName>;
  Name: TImportName;
begin
  LoadSource(False);
  Service := ServiceFor(SampleMasters);
  try
    Names := Service.Match(FPlan.Names);
    Service.Cancelled := True;
    Assert.WillRaise(procedure begin Service.Match(FPlan.Names); end, EImportNotReady);
  finally
    Service.Free;
  end;
  Assert.AreEqual(7, Integer(Length(Names)));
  for Name in Names do FPlan.SetName(Name);
  for Name in Names do if Name.Kind <> mkCustomer then FPlan.SetName(Name);
  FPlan.Check;
  Assert.AreEqual<Int64>(1, Names[0].ID);
  Assert.AreEqual<Int64>(11, Names[1].ID);
  Assert.AreEqual<Int64>(20, Names[2].ID);
  Assert.AreEqual(3, Names[2].Revision);
  Assert.AreEqual<Int64>(21, Names[3].ID);
  Assert.IsTrue(FPlan.Groups[0].Ready, string.Join(' ', FPlan.Groups[0].Errors));
  HasError(2, 'More than one record');
  HasError(3, 'No product in Masters is exactly');
  HasError(4, 'No product in Masters is exactly');
end;

procedure TDispatchImportTests.ManyNamesAreLookedUpTogether;
var
  Masters: TListMasters;
  Kept: IMastersOperations;
  Service: TDispatchImportService;
  Names: TArray<TImportName>;
  Product: TProductMaster;
  Index: Integer;
begin
  Masters := SampleMasters;
  Kept := Masters;
  Product := Default(TProductMaster);
  for Index := 1 to 1900 do
  begin
    Product.State := StateOf(1000 + Index);
    Product.Code := 'C' + IntToStr(Index);
    Product.LabelName := 'Product ' + IntToStr(Index);
    // Two records with one name, far apart in the list.
    if Index = 1899 then Product.LabelName := 'Product 7';
    Masters.Products := Masters.Products + [Product];
  end;
  SetLength(Names, 500);
  for Index := 0 to High(Names) do
  begin
    Names[Index] := Default(TImportName);
    Names[Index].Kind := mkProduct;
    Names[Index].Text := 'Product ' + IntToStr(Index + 1);
    Names[Index].Key := UpperCase(Names[Index].Text);
  end;
  Service := ServiceFor(Kept);
  try
    Names := Service.Match(Names);
    Assert.IsTrue(Masters.Calls <= 21, IntToStr(Masters.Calls));
    Assert.AreEqual<Int64>(1500, Names[499].ID);
    Assert.AreEqual<Int64>(0, Names[6].ID);
    Assert.Contains(Names[6].Note, 'More than one record');
    // A list too long to read whole gives the same answers name by name.
    SetLength(Names, 8);
    Names := Service.Match(Service.Refresh(Names));
    Assert.AreEqual<Int64>(1008, Names[7].ID);
    Assert.AreEqual<Int64>(0, Names[6].ID);
  finally
    Service.Free;
  end;
end;

procedure TDispatchImportTests.ChangedMastersAreFoundByRefresh;
var
  Masters: TListMasters;
  Kept: IMastersOperations;
  Service: TDispatchImportService;
  Names: TArray<TImportName>;
begin
  LoadSource(False);
  Masters := SampleMasters;
  Kept := Masters;
  Service := ServiceFor(Kept);
  try
    Names := Service.Match(FPlan.Names);
    Names[4].ID := 23;
    Names[4].Chosen := True;
    Names[6].ID := 25;
    Names[6].Chosen := True;
    Masters.Products[0].State.Key.Revision := 4;
    Masters.Products[1].LabelName := 'Renamed';
    Masters.Products[3].State.Key.Revision := 9;
    Masters.Products[5].State.Active := False;
    Names := Service.Match(Service.Refresh(Names));
  finally
    Service.Free;
  end;
  Assert.AreEqual(4, Names[2].Revision);
  Assert.AreEqual<Int64>(0, Names[3].ID);
  Assert.AreEqual<Int64>(23, Names[4].ID);
  Assert.AreEqual(9, Names[4].Revision);
  Assert.IsTrue(Names[4].Chosen);
  Assert.AreEqual<Int64>(0, Names[6].ID);
end;

procedure TDispatchImportTests.RequestIdentityCoversItsContent;
var
  First, Copied: TImportRequest;
  Hash: string;
begin
  LoadCsv([Csv('A', '5', '1 x 5', 1, 1)]);
  First := Request;
  Hash := First.Hash;
  Assert.AreEqual(64, Length(Hash));
  Assert.AreEqual(Hash, First.Hash);
  Assert.AreNotEqual(Hash, Request.Hash);
  Copied := First;
  Copied.AllowRepeat := True;
  Assert.AreNotEqual(Hash, Copied.Hash);
  Copied := First;
  Copied.Drafts := Copy(First.Drafts);
  Copied.Drafts[0].PONumber := 'PO2';
  Assert.AreNotEqual(Hash, Copied.Hash);
  Copied := First;
  Copied.Rows := Copy(First.Rows);
  Copied.Rows[0].RawJSON := '{}';
  Assert.AreNotEqual(Hash, Copied.Hash);
end;

procedure TDispatchImportTests.ReportListsEveryRow;
var
  Table: TImportTable;
  Lines: TArray<string>;
begin
  LoadSource;
  FPlan.DecidePartial(FPlan.Groups[3], pdPartialRolls);
  FPlan.Groups[4].Selected := False;
  FPlan.SetSkipped([19], True);
  Lines := ImportReport(Request, ['D-7']).Split([#13#10]);
  Assert.AreEqual(5 + 26 + 1, Integer(Length(Lines)));
  Table := ReadCsvTable(TEncoding.UTF8.GetBytes(string.Join(#13#10, Lines)), ',');
  Assert.AreEqual(31, Integer(Length(Table.Rows)));
  Assert.AreEqual('18', Table.Rows[21].Cell(0).Text);
  Assert.AreEqual('Imported', Table.Rows[21].Cell(1).Text);
  Assert.AreEqual('D-7', Table.Rows[21].Cell(2).Text);
  Assert.AreEqual('17', Table.Rows[21].Cell(5).Text);
  Assert.AreEqual('4500', Table.Rows[21].Cell(7).Text);
  Assert.AreEqual('Skipped', Table.Rows[24].Cell(1).Text);
  Assert.AreEqual('Not selected', Table.Rows[30].Cell(1).Text);
  Assert.Contains(Table.Rows[30].Cell(8).Text, 'all box 1 of 2');
end;

procedure TDispatchImportTests.TenThousandRowsAreCheckedInTime;
var
  Watch: TStopwatch;
  Builder: TStringBuilder;
  Index: Integer;
  Bytes: TBytes;
  Saved: TImportRequest;
begin
  Builder := TStringBuilder.Create(Heading);
  try
    for Index := 0 to MaxImportRows - 1 do
      Builder.Append(#10).Append(Csv('Product ' + IntToStr(Index div 10), '6000', '4 Roll x 1500', Index mod 10 + 1, 10,
        '2026-11-05', 'PO' + IntToStr(Index div 500)));
    Bytes := TEncoding.UTF8.GetBytes(Builder.ToString);
  finally
    Builder.Free;
  end;
  Watch := TStopwatch.StartNew;
  Load(ReadCsvTable(Bytes, ','));
  AssignNames;
  Saved := Request;
  Assert.AreEqual(64, Length(Saved.Hash));
  Assert.AreEqual(MaxImportRows, Saved.Count(rsImported));
  Assert.AreEqual(20, Integer(Length(Saved.Drafts)));
  Assert.IsTrue(Watch.ElapsedMilliseconds < 15000, IntToStr(Watch.ElapsedMilliseconds));
  TDUnitX.CurrentRunner.Log('10,000 rows: ' + IntToStr(Watch.ElapsedMilliseconds) + ' ms');
end;

end.

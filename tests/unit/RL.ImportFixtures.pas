unit RL.ImportFixtures;

interface

uses
  System.SysUtils, RL.ImportTable;

type
  TPart = record
    Name, Text: string;
  end;

const
  SheetPart = 'xl/worksheets/sheet1.xml';

function Part(const Name, Text: string): TPart;
function ZipOf(const Parts: array of TPart): TBytes;
// A complete workbook with one visible sheet; later parts replace earlier ones.
function WorkbookBytes(const SheetData: string; const Changes: array of TPart): TBytes;
function ReadFirst(const SheetData: string): TImportTable;
// Made-up rows with the structure of the audited source workbook: 26 rows in
// five groups, one of which repeats box 1 of 2 five times.
function SourceSheetData: string;
function SourceWorkbook: TBytes;

implementation

uses
  System.Classes, System.Zip, RL.ImportXlsx;

const
  XmlHead = '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>';
  MainSpace = ' xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"' +
    ' xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"';
  RelationType = 'http://schemas.openxmlformats.org/officeDocument/2006/relationships/';

function Part(const Name, Text: string): TPart;
begin
  Result.Name := Name;
  Result.Text := Text;
end;

function ZipOf(const Parts: array of TPart): TBytes;
var
  Zip: TZipFile;
  Stream: TBytesStream;
  Item: TPart;
begin
  Stream := TBytesStream.Create;
  Zip := TZipFile.Create;
  try
    Zip.Open(Stream, zmWrite);
    for Item in Parts do Zip.Add(TEncoding.UTF8.GetBytes(Item.Text), Item.Name);
    Zip.Close;
    Result := Copy(Stream.Bytes, 0, Stream.Size);
  finally
    Zip.Free;
    Stream.Free;
  end;
end;

function WorkbookBytes(const SheetData: string; const Changes: array of TPart): TBytes;
var
  Parts: TArray<TPart>;
  Change: TPart;
  Index: Integer;
  Found: Boolean;
begin
  Parts := [
    Part('[Content_Types].xml', XmlHead + '<Types/>'),
    Part('_rels/.rels', XmlHead + '<Relationships><Relationship Id="rId1" Type="' + RelationType +
      'officeDocument" Target="xl/workbook.xml"/></Relationships>'),
    Part('xl/workbook.xml', XmlHead + '<workbook' + MainSpace + '><sheets><sheet name="Sheet1" sheetId="1" r:id="rId1"/>' +
      '</sheets></workbook>'),
    Part('xl/_rels/workbook.xml.rels', XmlHead + '<Relationships><Relationship Id="rId1" Type="' + RelationType +
      'worksheet" Target="worksheets/sheet1.xml"/><Relationship Id="rId2" Type="' + RelationType +
      'styles" Target="styles.xml"/><Relationship Id="rId3" Type="' + RelationType +
      'sharedStrings" Target="/xl/sharedStrings.xml"/><Relationship Id="rId4" Type="' + RelationType +
      'externalLink" Target="http://127.0.0.1:1/never" TargetMode="External"/></Relationships>'),
    // Styles: 0 general, 1 date, 2 custom date, 3 leading zeros, 4 text that only looks like a date.
    Part('xl/styles.xml', XmlHead + '<styleSheet' + MainSpace + '><numFmts count="3">' +
      '<numFmt numFmtId="164" formatCode="[$-409]dd\-mmm\-yy;@"/><numFmt numFmtId="165" formatCode="0000000000"/>' +
      '<numFmt numFmtId="166" formatCode="0 &quot;days&quot;"/></numFmts><cellStyleXfs><xf numFmtId="14"/></cellStyleXfs>' +
      '<cellXfs><xf numFmtId="0"/><xf numFmtId="14"/><xf numFmtId="164"/><xf numFmtId="165"/><xf numFmtId="166"/></cellXfs>' +
      '</styleSheet>'),
    Part('xl/sharedStrings.xml', XmlHead + '<sst' + MainSpace + '><si><t>Plain</t></si><si><r><rPr><b/></rPr>' +
      '<t xml:space="preserve">Two </t></r><r><t>runs</t></r><rPh sb="0" eb="1"><t>hint</t></rPh></si>' +
      '<si><t>A &amp; B &#x930;_x000D_</t></si></sst>'),
    Part(SheetPart, XmlHead + '<worksheet' + MainSpace + '><dimension ref="A1:J1048558"/><sheetData>' + SheetData +
      '</sheetData></worksheet>')];
  for Change in Changes do
  begin
    Found := False;
    for Index := 0 to High(Parts) do
      if Parts[Index].Name = Change.Name then
      begin
        Parts[Index] := Change;
        Found := True;
      end;
    if not Found then Parts := Parts + [Change];
  end;
  Result := ZipOf(Parts);
end;

function ReadFirst(const SheetData: string): TImportTable;
begin
  Result := OpenXlsx(WorkbookBytes(SheetData, [])).ReadSheet(0);
end;

function SourceSheetData: string;
const
  Headings: array[0..9] of string = ('Label Name ', 'Quantity', 'Packing ', 'Box No', 'Box Total', 'Customer Name ',
    'Delivery Address ', 'Dispatch Date ', 'PO No', 'PO Date ');
var
  Builder: TStringBuilder;
  Row, Box: Integer;

  procedure Text(Column: Char; const Value: string);
  begin
    Builder.AppendFormat('<c r="%s%d" t="inlineStr"><is><t xml:space="preserve">%s</t></is></c>', [Column, Row, Value]);
  end;

  procedure Number(Column: Char; Value: Int64; Style: Integer);
  begin
    Builder.AppendFormat('<c r="%s%d" s="%d"><v>%d</v></c>', [Column, Row, Style, Value]);
  end;

  procedure Add(const Product: string; Quantity: Integer; const Packing: string; BoxNo, BoxTotal: Integer);
  begin
    Inc(Row);
    Builder.AppendFormat('<row r="%d">', [Row]);
    Text('A', Product);
    Number('B', Quantity, 0);
    Text('C', Packing);
    Number('D', BoxNo, 0);
    Number('E', BoxTotal, 0);
    Text('F', 'EXAMPLE CUSTOMER LTD');
    Text('G', 'Plot 1, Example Estate' + #10 + 'Example Town');
    Number('H', Trunc(EncodeDate(2026, 11, 5)), 1);
    Number('I', 5400094336, 0);
    Number('J', Trunc(EncodeDate(2026, 10, 27)), 1);
    Builder.Append('</row>');
  end;

begin
  Builder := TStringBuilder.Create;
  try
    Row := 1;
    Builder.Append('<row r="1">');
    for Box := 0 to 9 do Text(Char(Ord('A') + Box), Headings[Box]);
    Builder.Append('</row>');
    for Box := 1 to 16 do Add('203270 SAMPLE 250ML', 6000, '4 Roll x 1500', Box, 17);
    Add('203270 SAMPLE 250ML', 4500, '3 Roll x 1500', 17, 17);
    Add('205901 SAMPLE GRANDE BOX', 7500, '5 Roll x 1500', 1, 2);
    Add('205901 SAMPLE GRANDE BOX', 7500, '5 Roll x 1500', 2, 2);
    Add('206367 SAMPLE BOX LABEL', 3000, '2 Roll x 1500', 1, 1);
    Add('205703 SAMPLE 505 - 100ML', 15000, '9RL x 1500 + 1RL x 1000 + 1RL x 500', 1, 1);
    for Box := 1 to 5 do Add('203074 SAMPLE BOX LABEL', 7500, '5 Roll x 1500', 1, 2);
    // Formatted but empty rows, as in the source.
    for Box := 28 to 80 do Builder.AppendFormat('<row r="%d" s="1"><c r="A%d" s="1"/><c r="H%d" s="1"/></row>', [Box, Box, Box]);
    Result := Builder.ToString;
  finally
    Builder.Free;
  end;
end;

function SourceWorkbook: TBytes;
begin
  Result := WorkbookBytes(SourceSheetData, []);
end;

end.

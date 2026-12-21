unit RL.PrintTestFixtures;

interface

uses
  System.SysUtils,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.SlipBitmap,
  RL.SlipPreviewData,
  RL.PrintBackend,
  RL.PrintRecovery;

type
  TBatchFixture = record
    DispatchID: Int64;
    Labels: TArray<Int64>;
    Copies: TArray<Integer>;
    ProductIDs: TArray<Int64>;
    BoxNumbers: TArray<Integer>;
    Quantities: TArray<Int64>;
    PackingTexts: TArray<string>;
  end;

function MakeGeometry: TSlipGeometry;
function MakeProof(const Geometry: TSlipGeometry): TBytes;
function MakeMaterial(const Geometry: TSlipGeometry; const Proof: TBytes;
  const QueueName: string = 'MOCK'; const ProfileID: Int64 = 1;
  const ProfileRevision: Integer = 1): TQueuedPrintMaterial;
function MakeEnqueueRequest(const UUID, Fingerprint: string;
  const Fixture: TBatchFixture; const Material: TQueuedPrintMaterial;
  const Purpose: string = 'ORIGINAL'; PriorAttemptID: Int64 = 0;
  Supervisor: Boolean = False; const Reason: string = ''): TQueueEnqueueRequest;
function BatchA: TBatchFixture;
function BatchB: TBatchFixture;
function BatchC: TBatchFixture;
function BatchE: TBatchFixture;
function FixtureTotalQuantity(const Fixture: TBatchFixture): Int64;

implementation

function MakeGeometry: TSlipGeometry;
var
  Data: TSlipPreviewData;
  Template: TSlipTemplate;
  Stock: TSlipStock;
begin
  Data := SyntheticPreviewData;
  Template := ReadSlipTemplate(Data.TemplateJSON);
  Stock := ReadSlipStock(Data.StockJSON);
  Result := MakeSlipGeometry(Template, Stock);
end;

function MakeProof(const Geometry: TSlipGeometry): TBytes;
var
  Pixels: TBytes;
begin
  SetLength(Pixels, Geometry.LogicalWidthDots * Geometry.LogicalHeightDots * 4);
  if Length(Pixels) > 0 then FillChar(Pixels[0], Length(Pixels), $FF);
  Result := EncodeMonochromeProof(Geometry, @Pixels[0], Length(Pixels));
end;

function MakeMaterial(const Geometry: TSlipGeometry; const Proof: TBytes;
  const QueueName: string; const ProfileID: Int64;
  const ProfileRevision: Integer): TQueuedPrintMaterial;
begin
  Result := Default(TQueuedPrintMaterial);
  Result.ProofBytes := Copy(Proof);
  Result.ProofSHA256 := SHA256Bytes(Proof);
  Result.Geometry := Geometry;
  Result.ProfileID := ProfileID;
  Result.ProfileRevision := ProfileRevision;
  Result.Backend := 'WINDOWS';
  Result.QueueName := QueueName;
  Result.Media := 'GAP';
  Result.ThermalMode := 'TRANSFER';
end;

function MakeEnqueueRequest(const UUID, Fingerprint: string;
  const Fixture: TBatchFixture; const Material: TQueuedPrintMaterial;
  const Purpose: string; PriorAttemptID: Int64; Supervisor: Boolean;
  const Reason: string): TQueueEnqueueRequest;
begin
  Result := Default(TQueueEnqueueRequest);
  Result.RequestUUID := UUID;
  Result.Fingerprint := Fingerprint;
  Result.DispatchID := Fixture.DispatchID;
  Result.Labels := Copy(Fixture.Labels);
  Result.Copies := Copy(Fixture.Copies);
  Result.Confirmed := True;
  Result.Purpose := Purpose;
  Result.PriorAttemptID := PriorAttemptID;
  Result.Reason := Reason;
  Result.Supervisor := Supervisor;
  Result.Material := Material;
end;

function BatchA: TBatchFixture;
var
  I: Integer;
begin
  Result := Default(TBatchFixture);
  Result.DispatchID := 900;
  SetLength(Result.Labels, 17);
  SetLength(Result.Copies, 17);
  SetLength(Result.ProductIDs, 17);
  SetLength(Result.BoxNumbers, 17);
  SetLength(Result.Quantities, 17);
  SetLength(Result.PackingTexts, 17);
  for I := 0 to 16 do
  begin
    Result.Labels[I] := 9001 + I;
    Result.Copies[I] := 1;
    Result.ProductIDs[I] := 501;
    Result.BoxNumbers[I] := I + 1;
    if I = 16 then
    begin
      Result.Quantities[I] := 4500;
      Result.PackingTexts[I] := '3 ROLL X 1500';
    end
    else
    begin
      Result.Quantities[I] := 6000;
      Result.PackingTexts[I] := '4 ROLL X 1500';
    end;
  end;
end;

function BatchB: TBatchFixture;
const
  Labels: array[0..5] of Int64 = (9101, 9102, 9103, 9104, 9105, 9106);
  Products: array[0..5] of Int64 = (601, 601, 601, 602, 602, 602);
  Boxes: array[0..5] of Integer = (1, 2, 3, 1, 2, 3);
var
  I: Integer;
begin
  Result := Default(TBatchFixture);
  Result.DispatchID := 901;
  SetLength(Result.Labels, 6);
  SetLength(Result.Copies, 6);
  SetLength(Result.ProductIDs, 6);
  SetLength(Result.BoxNumbers, 6);
  SetLength(Result.Quantities, 6);
  SetLength(Result.PackingTexts, 6);
  for I := 0 to 5 do
  begin
    Result.Labels[I] := Labels[I];
    Result.Copies[I] := 1;
    Result.ProductIDs[I] := Products[I];
    Result.BoxNumbers[I] := Boxes[I];
    Result.Quantities[I] := 6000;
    Result.PackingTexts[I] := '4 ROLL X 1500';
  end;
end;

function BatchC: TBatchFixture;
const
  Labels: array[0..2] of Int64 = (9201, 9202, 9203);
  Copies: array[0..2] of Integer = (2, 2, 1);
  Quantities: array[0..2] of Int64 = (6000, 4500, 3000);
var
  I: Integer;
begin
  Result := Default(TBatchFixture);
  Result.DispatchID := 902;
  SetLength(Result.Labels, 3);
  SetLength(Result.Copies, 3);
  SetLength(Result.ProductIDs, 3);
  SetLength(Result.BoxNumbers, 3);
  SetLength(Result.Quantities, 3);
  SetLength(Result.PackingTexts, 3);
  for I := 0 to 2 do
  begin
    Result.Labels[I] := Labels[I];
    Result.Copies[I] := Copies[I];
    Result.ProductIDs[I] := 701 + I;
    Result.BoxNumbers[I] := 1;
    Result.Quantities[I] := Quantities[I];
    Result.PackingTexts[I] := '2 ROLL X 1500';
  end;
end;

function BatchE: TBatchFixture;
const
  Labels: array[0..2] of Int64 = (9301, 9302, 9303);
  Products: array[0..2] of Int64 = (801, 801, 802);
  Boxes: array[0..2] of Integer = (1, 2, 1);
  Quantities: array[0..2] of Int64 = (100500, 9000, 4500);
begin
  Result := Default(TBatchFixture);
  Result.DispatchID := 903;
  SetLength(Result.Labels, 3);
  SetLength(Result.Copies, 3);
  SetLength(Result.ProductIDs, 3);
  SetLength(Result.BoxNumbers, 3);
  SetLength(Result.Quantities, 3);
  SetLength(Result.PackingTexts, 3);
  Result.Labels[0] := Labels[0]; Result.Copies[0] := 1; Result.ProductIDs[0] := Products[0];
  Result.BoxNumbers[0] := Boxes[0]; Result.Quantities[0] := Quantities[0];
  Result.PackingTexts[0] := '9 ROLL X 1500 + 1 ROLL X 1000 (PARTIAL)';
  Result.Labels[1] := Labels[1]; Result.Copies[1] := 1; Result.ProductIDs[1] := Products[1];
  Result.BoxNumbers[1] := Boxes[1]; Result.Quantities[1] := Quantities[1];
  Result.PackingTexts[1] := '6 ROLL X 1500';
  Result.Labels[2] := Labels[2]; Result.Copies[2] := 1; Result.ProductIDs[2] := Products[2];
  Result.BoxNumbers[2] := Boxes[2]; Result.Quantities[2] := Quantities[2];
  Result.PackingTexts[2] := '3 ROLL X 1500';
end;

function FixtureTotalQuantity(const Fixture: TBatchFixture): Int64;
var
  I: Integer;
begin
  Result := 0;
  for I := 0 to High(Fixture.Quantities) do Result := Result + Fixture.Quantities[I];
end;

end.

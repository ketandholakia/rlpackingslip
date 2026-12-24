unit RL.SlipPreviewData;

interface

uses
  System.SysUtils, RL.FixedSlipModel, RL.SlipRender, RL.DispatchDrafts, RL.DispatchWorkflow,
  RL.DispatchIssueReview;

type
  TSlipPreviewData = record
    TemplateJSON, StockJSON, Description: string;
    LogoBytes: TBytes;
    Fields: TArray<TSlipFields>;
  end;

  TSlipPreviewSession = class
  private
    FData: TSlipPreviewData;
    FRenderer: TSlipRenderService;
    FReader: IIssuedSlipReader;
    FDispatchID: TGUID;
    FItem: TIssuedSlipItem;
    FLabels: TArray<TReviewedIssueLabel>;
  public
    constructor Create(const Data: TSlipPreviewData; const Factory: ISlipProofDeviceFactory);
    constructor CreateIssued(const Reader: IIssuedSlipReader; const DispatchID: TGUID;
      const Item: TIssuedSlipItem);
    // The exact labels an issue would store, from every item in the dispatch.
    constructor CreateForIssue(const Review: TDispatchIssueReview; const Factory: ISlipProofDeviceFactory;
      const Description: string);
    destructor Destroy; override;
    function Count: Integer;
    function FieldsAt(Index: Integer): TSlipFields;
    function RenderAt(Index: Integer): TSlipProof;
    property Description: string read FData.Description;
  end;

function SyntheticPreviewData: TSlipPreviewData;
function SyntheticDraftPreview(const Draft: TDispatchDraft; const LineID: TGUID; const CustomerName, DeliveryAddress: string): TSlipPreviewData;

implementation

uses
  System.NetEncoding, RL.PackingPlanner, RL.DispatchIssue;

const
  MaxPreviewEntries = 100000;
  MaxPreviewProofBytes = MaxSlipPixels div 8 + MaxSlipAxisDots*4 + 62;
  // Original 16x16 synthetic monochrome mark, embedded as PNG for deterministic
  // fixture previews. It is not customer artwork or a production logo.
  SyntheticLogoBase64 = 'iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAAAAAA6mKC9AAAALklEQVR4nGP4jwYYsAgwgABcCsoiIICphQHJeAZkXYQMRTEK1aUMcIDD6aQKAAD2FtMt2p3VOAAAAABJRU5ErkJggg==';

function BaseData: TSlipPreviewData;
begin
  Result := Default(TSlipPreviewData);
  Result.LogoBytes := TNetEncoding.Base64.DecodeStringToBytes(SyntheticLogoBase64);
  Result.TemplateJSON := '{"schemaVersion":1,"layout":"radhe-packing-slip","version":1,' +
    '"companyName":"RADHE LABELS","location":"Sample location","logoSha256":"' + SHA256Bytes(Result.LogoBytes) +
    '","widthUm":150000,"heightUm":100000,"fontFamily":"Arial","minimumFontCentiPt":900,' +
    '"strokeUm":500,"dateFormat":"dd/MM/yyyy","boxMinDigits":2}';
  Result.StockJSON := '{"schemaVersion":1,"profileId":1,"revision":1,"host":"TEST-HOST","queueName":"MOCK",' +
    '"model":"Synthetic unmeasured stock","backend":"WINDOWS","widthUm":150000,"heightUm":100000,' +
    '"gapUm":3000,"media":"GAP","thermalMode":"TRANSFER","dotsPerMmX":12,"dotsPerMmY":12,' +
    '"offsetXUm":0,"offsetYUm":0,"orientation":0,"qualified":false}';
  Result.Description := 'Synthetic template and unqualified stock';
end;

function BaseFields(const Data: TSlipPreviewData): TSlipFields;
begin
  Result := Default(TSlipFields);
  Result.TemplateVersionID := 1;
  Result.TemplateHash := SHA256UTF8(Data.TemplateJSON);
  Result.CompanyName := 'RADHE LABELS';
  Result.Location := 'Sample location';
end;

function SyntheticPreviewData: TSlipPreviewData;
var
  Fields: TSlipFields;
  Index: Integer;
begin
  Result := BaseData;
  Fields := BaseFields(Result);
  Fields.CustomerName := 'Example Customer';
  Fields.DeliveryAddress := 'Example Address' + #13#10 + 'Unit 5, Dispatch Building';
  Fields.LabelName := 'TEST PRODUCT';
  Fields.Quantity := 6000;
  Fields.PackingText := '4 ROLL X 1500';
  Fields.BoxTotal := 17;
  Fields.PONumber := '5400094336';
  Fields.HasPODate := True;
  Fields.PODate := EncodeDate(2026,10,27);
  Fields.DispatchDate := EncodeDate(2026,11,5);
  SetLength(Result.Fields,17);
  for Index := 0 to 16 do
  begin
    Fields.BoxNumber := Index+1;
    if Index = 16 then
    begin
      Fields.Quantity := 4500;
      Fields.PackingText := '3 ROLL X 1500';
    end;
    Result.Fields[Index] := Fields;
  end;
end;

function SyntheticDraftPreview(const Draft: TDispatchDraft; const LineID: TGUID; const CustomerName, DeliveryAddress: string): TSlipPreviewData;
var
  Fields: TSlipFields;
  Line: TDispatchDraftLine;
  Box: TPackingBox;
  Index: Integer;
begin
  if not Draft.HasDispatchDate then raise EFixedSlipError.Create('Enter the dispatch date before preview.');
  Result := BaseData;
  Result.Description := 'Draft preview. Placeholder logo and location. Unmeasured, unqualified stock.';
  if (Trim(Draft.PONumber) = '') or not Draft.HasPODate then
    Result.Description := Result.Description + ' Issue requires both PO fields.';
  Fields := BaseFields(Result);
  Fields.CustomerName := CustomerName;
  Fields.DeliveryAddress := DeliveryAddress;
  Fields.PONumber := Draft.PONumber;
  Fields.PODate := Draft.PODate;
  Fields.HasPODate := Draft.HasPODate;
  Fields.DispatchDate := Draft.DispatchDate;
  for Line in Draft.Lines do
    if IsEqualGUID(Line.LineID, LineID) then
    begin
      if (Length(Line.Boxes) = 0) or (Length(Line.Boxes) > MaxPreviewEntries) then
        raise EFixedSlipError.Create('Generate or verify packing for the selected item before preview.');
      Fields.LabelName := Line.LabelName;
      Fields.BoxTotal := Length(Line.Boxes);
      SetLength(Result.Fields, Fields.BoxTotal);
      for Index := 0 to High(Line.Boxes) do
      begin
        Box := Line.Boxes[Index];
        if Box.Number <> Index + 1 then
          raise EFixedSlipError.Create('The selected item has an invalid box sequence.');
        Fields.BoxNumber := Box.Number;
        Fields.Quantity := Box.Quantity;
        Fields.PackingText := FormatPackingText(Box);
        ValidateSlipFields(Fields, False);
        Result.Fields[Index] := Fields;
      end;
      Exit;
    end;
  raise EFixedSlipError.Create('Select a dispatch item before preview.');
end;

constructor TSlipPreviewSession.Create(const Data: TSlipPreviewData; const Factory: ISlipProofDeviceFactory);
begin
  inherited Create;
  if (Length(Data.Fields) = 0) or (Length(Data.Fields) > MaxPreviewEntries) then
    raise EFixedSlipError.Create('Invalid preview entry count.');
  FData := Data;
  FData.Fields := Copy(Data.Fields);
  FData.LogoBytes := Copy(Data.LogoBytes);
  FRenderer := TSlipRenderService.Create(Factory);
end;

constructor TSlipPreviewSession.CreateIssued(const Reader: IIssuedSlipReader; const DispatchID: TGUID;
  const Item: TIssuedSlipItem);
begin
  inherited Create;
  if (Reader = nil) or IsEqualGUID(DispatchID, TGUID.Empty) or (Item.ItemID <= 0) or
     (Item.BoxCount <= 0) or (Item.BoxCount > MaxPreviewEntries) then
    raise EFixedSlipError.Create('The issued preview selection is invalid.');
  FReader := Reader;
  FDispatchID := DispatchID;
  FItem := Item;
  FData.Description := 'Read-only issued bitmap from the original snapshot.';
end;

constructor TSlipPreviewSession.CreateForIssue(const Review: TDispatchIssueReview;
  const Factory: ISlipProofDeviceFactory; const Description: string);
begin
  inherited Create;
  if (Length(Review.Labels) = 0) or (Length(Review.Labels) > MaxPreviewEntries) then
    raise EFixedSlipError.Create('Invalid preview entry count.');
  FLabels := Copy(Review.Labels);
  FData.Description := Description;
  FRenderer := TSlipRenderService.Create(Factory);
end;

destructor TSlipPreviewSession.Destroy;
begin
  FRenderer.Free;
  inherited;
end;

function TSlipPreviewSession.Count: Integer;
begin
  if FReader <> nil then Exit(FItem.BoxCount);
  if Length(FLabels) > 0 then Exit(Length(FLabels));
  Result := Length(FData.Fields);
end;

function TSlipPreviewSession.FieldsAt(Index: Integer): TSlipFields;
begin
  if (Index < 0) or (Index >= Count) then raise EFixedSlipError.Create('Preview selection is outside the available boxes.');
  if FReader <> nil then raise EFixedSlipError.Create('Issued fields are loaded with their proof.');
  if Length(FLabels) > 0 then Exit(ReadSlipFields(FLabels[Index].Candidate.SnapshotFieldsJSON, False));
  Result := FData.Fields[Index];
end;

function TSlipPreviewSession.RenderAt(Index: Integer): TSlipProof;
var
  Snapshot: TIssuedSlipSnapshot;
  Candidate: TDispatchIssueCandidate;
  Fields: TSlipFields;
begin
  if (Index < 0) or (Index >= Count) then
    raise EFixedSlipError.Create('Preview selection is outside the available boxes.');
  if FReader <> nil then
  begin
    Snapshot := FReader.ReadBox(FDispatchID, FItem.ItemID, Index + 1);
    if (Length(Snapshot.FieldsJSON) > MaxSlipJSONChars) or
       (SHA256UTF8(Snapshot.FieldsJSON) <> Snapshot.FieldsSHA256) then
      raise EFixedSlipError.Create('The stored issued fields failed integrity verification.');
    Fields := ReadSlipFields(Snapshot.FieldsJSON, True);
    if (Fields.LabelID <> Snapshot.LabelID) or (Fields.TemplateVersionID <> Snapshot.TemplateVersionID) or
       (Fields.BoxNumber <> Index + 1) or (Fields.BoxTotal <> Count) then
      raise EFixedSlipError.Create('The stored snapshot does not match the selected label.');
    Result := ReadHistoricalSlipProof(Snapshot.TemplateJSON, Snapshot.StockJSON, Fields,
      Snapshot.ProofBytes, Snapshot.ProofSHA256);
    if (Result.Stock.ProfileID <> Snapshot.ProfileID) or (Result.Stock.Revision <> Snapshot.ProfileRevision) then
      raise EFixedSlipError.Create('The stored profile does not match the issued context.');
    Exit;
  end;
  if Length(FLabels) > 0 then
  begin
    Candidate := FLabels[Index].Candidate;
    Result := FRenderer.Render(Candidate.TemplateConfigJSON, Candidate.ProfileConfigJSON, FieldsAt(Index),
      Candidate.LogoBytes, True, Candidate.MaxProofBytes);
    if Result.SHA256 <> FLabels[Index].ProofSHA256 then
      raise EFixedSlipError.Create('This label was drawn differently when it was checked. Close and review again.');
    Exit;
  end;
  Result := FRenderer.Render(FData.TemplateJSON,FData.StockJSON,FieldsAt(Index),FData.LogoBytes,False,MaxPreviewProofBytes);
end;

end.

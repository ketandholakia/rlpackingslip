unit RL.IssuedLabelCatalog;

interface

uses System.SysUtils, RL.DispatchWorkflow;

type
  EIssuedCatalog = class(Exception);
  TIssuedLabelRow = record
    DispatchUUID: TGUID;
    DispatchID, ItemID, ProductID, BoxID, LabelID, IssueID: Int64;
    TemplateVersionID, ProfileID: Int64;
    Revision, LineNumber, BoxNumber, BoxTotal, ProfileRevision: Integer;
    DispatchNumber, State: string;
    ProductCodeSnapshot, LabelNameSnapshot, UnitNameSnapshot: string;
    HasHistoricalProduct: Boolean;
    PrintEligible, HasPrintHistory: Boolean;
  end;

  TPrintBinding = record
    OnHold, Approved: Boolean;
    BitmapHeader: string;
    BitmapSize: Integer;
  end;

  IIssuedLabelCatalog = interface
    ['{63310F2F-2BDA-4433-AF3F-4E74A1FC45E8}']
    function ReadCatalog(const Dispatch: TGUID): TArray<TIssuedLabelRow>;
    function ReadProof(const Dispatch: TGUID; const Row: TIssuedLabelRow): TIssuedSlipSnapshot;
    function ReadBinding(const Dispatch: TGUID; const Binding: string): TPrintBinding;
  end;

procedure ValidateIssuedCatalog(const Dispatch: TGUID; const Rows: array of TIssuedLabelRow);

implementation

uses System.Generics.Collections;

procedure ValidateIssuedCatalog(const Dispatch: TGUID; const Rows: array of TIssuedLabelRow);
var
  Labels, Boxes: TDictionary<Int64,Boolean>;
  Items: TDictionary<Int64,string>;
  R: TIssuedLabelRow;
  I: Integer;
  Identity, Previous: string;
begin
  if IsEqualGUID(Dispatch,TGUID.Empty) or (Length(Rows)>10000) then
    raise EIssuedCatalog.Create('Invalid or excessive issued catalog.');
  Labels := TDictionary<Int64,Boolean>.Create;
  Boxes := nil;
  Items := nil;
  try
    Boxes := TDictionary<Int64,Boolean>.Create;
    Items := TDictionary<Int64,string>.Create;
    for I := 0 to High(Rows) do
    begin
      R := Rows[I];
      if not IsEqualGUID(R.DispatchUUID,Dispatch) or (R.DispatchID<=0) or (R.ItemID<=0) or
         (R.ProductID<=0) or (R.BoxID<=0) or (R.LabelID<=0) or (R.IssueID<=0) or
         (R.TemplateVersionID<=0) or (R.ProfileID<=0) or (R.ProfileRevision<=0) or
         (R.Revision<=0) or (R.LineNumber<=0) or (R.BoxNumber<=0) or (R.BoxNumber>R.BoxTotal) or
         (Trim(R.DispatchNumber)='') or
         ((R.State<>'ISSUED') and (R.State<>'CLOSED') and (R.State<>'CANCELLED')) then
        raise EIssuedCatalog.Create('The issued relationship is incomplete or inconsistent.');
      if R.PrintEligible and (R.State<>'ISSUED') then
        raise EIssuedCatalog.Create('Historical state cannot authorize printing.');
      if Labels.ContainsKey(R.LabelID) or Boxes.ContainsKey(R.BoxID) then
        raise EIssuedCatalog.Create('Duplicate issued label or box identity.');
      Labels.Add(R.LabelID,True);
      Boxes.Add(R.BoxID,True);
      Identity := IntToStr(R.ProductID)+'|'+IntToStr(R.LineNumber)+'|'+IntToStr(R.BoxTotal);
      if Items.TryGetValue(R.ItemID,Previous) then
      begin
        if Previous<>Identity then raise EIssuedCatalog.Create('Issued item identity changed within a catalog.');
      end
      else Items.Add(R.ItemID,Identity);
      if I=0 then
      begin
        if R.BoxNumber<>1 then raise EIssuedCatalog.Create('Issued catalog starts inside an item.');
      end;
      if I>0 then
      begin
        if R.ItemID=Rows[I-1].ItemID then
        begin
          if R.BoxNumber<>Rows[I-1].BoxNumber+1 then
            raise EIssuedCatalog.Create('Issued catalog is missing a box.');
        end
        else if (R.BoxNumber<>1) or (Rows[I-1].BoxNumber<>Rows[I-1].BoxTotal) then
          raise EIssuedCatalog.Create('Issued item catalog is incomplete.');
        if (R.DispatchID<>Rows[0].DispatchID) or (R.Revision<>Rows[0].Revision) or
           (R.State<>Rows[0].State) or (R.IssueID<>Rows[0].IssueID) or
           (R.TemplateVersionID<>Rows[0].TemplateVersionID) or
           (R.ProfileID<>Rows[0].ProfileID) or (R.ProfileRevision<>Rows[0].ProfileRevision) or
           (R.LineNumber<Rows[I-1].LineNumber) or
           ((R.LineNumber=Rows[I-1].LineNumber) and
             ((R.ItemID<>Rows[I-1].ItemID) or (R.BoxNumber<=Rows[I-1].BoxNumber))) then
          raise EIssuedCatalog.Create('Issued catalog order or snapshot binding changed.');
      end;
    end;
    if (Length(Rows)>0) and (Rows[High(Rows)].BoxNumber<>Rows[High(Rows)].BoxTotal) then
      raise EIssuedCatalog.Create('Issued catalog ended inside an item.');
  finally
    Items.Free;
    Boxes.Free;
    Labels.Free;
  end;
end;

end.

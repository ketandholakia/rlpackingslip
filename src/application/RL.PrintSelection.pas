unit RL.PrintSelection;
interface
uses RL.PrintRequestTypes, RL.PrintQueue, RL.IssuedLabelCatalog;
function ResolvePrintSelection(const Catalog:TArray<TIssuedLabelRow>;
 const Spec:TPrintSelectionSpec):TArray<TPrintSelection>;
implementation
uses System.SysUtils, System.Generics.Collections;
function ResolvePrintSelection(const Catalog:TArray<TIssuedLabelRow>;
 const Spec:TPrintSelectionSpec):TArray<TPrintSelection>;
var R:TIssuedLabelRow; I,J,N,Matches:Integer; Total,Expected:Int64;
 Selected:TDictionary<Int64,Boolean>; IDs:TDictionary<Int64,Boolean>;
 procedure Add(const Row:TIssuedLabelRow);
 begin
  PrintRequire(not Selected.ContainsKey(Row.LabelID),poValidationFailed);
  PrintRequire(Row.State<>'CANCELLED',poDispatchCancelled);
  if not Row.PrintEligible then
   if Row.State='ISSUED' then PrintRequire(False,poDispatchSuperseded)
   else PrintRequire(False,poValidationFailed);
  Selected.Add(Row.LabelID,True);
 end;
begin
 PrintRequire((Spec.Copies>=1) and (Spec.Copies<=100),poInvalidCopyCount);
 PrintRequire((Spec.Copies=1) or Spec.Confirmed,poInvalidCopyCount);
 PrintRequire(Length(Catalog)>0,poEmptySelection);
 PrintRequire((Length(Spec.IDs)<=10000) and (Length(Spec.Boxes)<=10000),poValidationFailed);
 ValidateIssuedCatalog(Catalog[0].DispatchUUID,Catalog);
 Selected:=TDictionary<Int64,Boolean>.Create; IDs:=nil;
 try
  IDs:=TDictionary<Int64,Boolean>.Create;
  case Spec.Mode of
   psDispatch:for R in Catalog do Add(R);
   psItems,psProducts:begin
    PrintRequire(Length(Spec.IDs)>0,poEmptySelection);
    for I:=0 to High(Spec.IDs) do begin
     PrintRequire((Spec.IDs[I]>0) and not IDs.ContainsKey(Spec.IDs[I]),poValidationFailed);
     IDs.Add(Spec.IDs[I],True); Matches:=0;
     for R in Catalog do
      if ((Spec.Mode=psItems) and (R.ItemID=Spec.IDs[I])) or
         ((Spec.Mode=psProducts) and (R.ProductID=Spec.IDs[I])) then begin Add(R); Inc(Matches); end;
     PrintRequire(Matches>0,poValidationFailed);
    end;
   end;
   psBoxes:begin
    PrintRequire(Length(Spec.Boxes)>0,poEmptySelection);
    for I:=0 to High(Spec.Boxes) do begin
     PrintRequire((Spec.Boxes[I].ItemID>0) and (Spec.Boxes[I].BoxID>0),poValidationFailed);
     Matches:=0;
     for R in Catalog do if (R.ItemID=Spec.Boxes[I].ItemID) and (R.BoxID=Spec.Boxes[I].BoxID) then begin Add(R); Inc(Matches); end;
     PrintRequire(Matches=1,poValidationFailed);
    end;
   end;
   psRange:begin
    PrintRequire((Spec.RangeItem>0) and (Spec.FirstBox>0) and
     (Spec.LastBox>=Spec.FirstBox) and (Int64(Spec.LastBox)-Spec.FirstBox<10000),poInvalidRange);
    Expected:=Spec.FirstBox;
    for R in Catalog do if (R.ItemID=Spec.RangeItem) and
     (R.BoxNumber>=Spec.FirstBox) and (R.BoxNumber<=Spec.LastBox) then begin
      PrintRequire(R.BoxNumber=Expected,poInvalidRange); Add(R); Inc(Expected);
     end;
    PrintRequire(Int64(Expected)=Int64(Spec.LastBox)+1,poInvalidRange);
   end;
  end;
  N:=Selected.Count; PrintRequire(N>0,poEmptySelection);
  // Validate before multiplication/allocation. Copies is Int64 and bounded above.
  PrintRequire(Int64(N)<=10000 div Spec.Copies,poInvalidCopyCount);
  Total:=Int64(N)*Spec.Copies; PrintRequire(Total<=10000,poInvalidCopyCount);
  SetLength(Result,N); J:=0;
  for R in Catalog do if Selected.ContainsKey(R.LabelID) then begin
   Result[J]:=TPrintSelection.Original(R.LabelID,Integer(Spec.Copies)); Inc(J);
  end;
 finally IDs.Free; Selected.Free; end;
end;
end.

unit RL.PrintRequestFingerprint;
interface
uses RL.PrintRequestTypes;
function PrintRequestFingerprint(const Command:TPrintCommand):string;
implementation
uses System.SysUtils, System.Generics.Collections, System.Generics.Defaults,
 RL.FixedSlipModel, RL.PrintQueue;
function PrintRequestFingerprint(const Command:TPrintCommand):string;
var Rows:TArray<TPrintSelection>; R:TPrintSelection; Canonical:string;
begin
 Canonical:='';
 PrintRequire((Command.DispatchID>0) and (Command.Revision>0) and
  (Command.ProfileID>0) and (Command.ProfileRevision>0) and IsSHA256(Command.Binding),poValidationFailed);
 PrintRequire((Command.Purpose='ORIGINAL') or (Command.Purpose='REPRINT'),poValidationFailed);
 PrintRequire(Length(Command.Epoch)=36,poValidationFailed);
 try
  Canonical:=UpperCase(Copy(GUIDToString(StringToGUID('{'+Command.Epoch+'}')),2,36));
 except
  on E:Exception do PrintRequire(False,poValidationFailed);
 end;
 PrintRequire(Canonical=Command.Epoch,poValidationFailed);
 ValidatePrintSelection(Command.Rows,Command.Confirmed,Command.Purpose='REPRINT',Command.Reason);
 Rows:=Copy(Command.Rows);
 TArray.Sort<TPrintSelection>(Rows,TComparer<TPrintSelection>.Construct(
  function(const L,R:TPrintSelection):Integer
  begin if L.LabelID<R.LabelID then Result:=-1 else if L.LabelID>R.LabelID then Result:=1 else Result:=0; end));
 Result:=SHA256UTF8('Q1|'+Command.Epoch+'|'+IntToStr(Command.DispatchID)+'|'+
  IntToStr(Command.Revision)+'|'+IntToStr(Command.ProfileID)+'|'+IntToStr(Command.ProfileRevision)+'|'+
  Command.Binding+'|'+SQLSpaceTrim(Command.Purpose)+'|'+IntToStr(Ord(Command.Confirmed))+'|'+SQLSpaceTrim(Command.Reason));
 for R in Rows do Result:=SHA256UTF8(Result+'|'+IntToStr(R.LabelID)+'|'+IntToStr(R.Copies)+'|'+IntToStr(R.PriorID));
end;
end.

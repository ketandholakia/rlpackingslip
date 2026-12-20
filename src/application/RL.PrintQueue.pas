unit RL.PrintQueue;

interface

uses
  System.SysUtils;

type
  EPrintSelection = class(Exception);

  TPrintSelection = record
    LabelID, PriorID: Int64;
    Copies: Integer;
    class function Original(ID: Int64; Count: Integer = 1): TPrintSelection; static;
  end;

function ValidatePrintSelection(const Rows: array of TPrintSelection;
  Confirmed, Replacement: Boolean; const Reason: string): Integer;

implementation

uses
  System.Generics.Collections;

class function TPrintSelection.Original(ID: Int64; Count: Integer): TPrintSelection;
begin
  Result.LabelID := ID;
  Result.PriorID := 0;
  Result.Copies := Count;
end;

function ValidatePrintSelection(const Rows: array of TPrintSelection;
  Confirmed, Replacement: Boolean; const Reason: string): Integer;
var
  Seen: TDictionary<Int64, Boolean>;
  Row: TPrintSelection;
begin
  if (Length(Rows) = 0) or (Length(Rows) > 10000) or (Length(Reason) > 500) then
    raise EPrintSelection.Create('Invalid selection or reason length.');
  if Replacement and (not Confirmed or (Trim(Reason) = '') or
     (Pos(#9, Reason) > 0) or (Pos(#10, Reason) > 0) or (Pos(#13, Reason) > 0)) then
    raise EPrintSelection.Create('A replacement requires confirmation and a reason.');
  Result := 0;
  Seen := TDictionary<Int64, Boolean>.Create;
  try
    for Row in Rows do
    begin
      if (Row.LabelID <= 0) or Seen.ContainsKey(Row.LabelID) then
        raise EPrintSelection.Create('Select each issued label once.');
      Seen.Add(Row.LabelID, True);
      if (Row.Copies < 1) or (Row.Copies > 100) or
         ((Row.Copies > 1) and not Confirmed) then
        raise EPrintSelection.Create('Check copy count and confirmation.');
      if (Replacement and ((Row.PriorID <= 0) or (Row.Copies <> 1))) or
         (not Replacement and (Row.PriorID <> 0)) then
        raise EPrintSelection.Create('Check the prior attempt for this copy.');
      Inc(Result, Row.Copies);
      if Result > 10000 then
        raise EPrintSelection.Create('More than 10000 expanded copies.');
    end;
  finally
    Seen.Free;
  end;
end;

end.

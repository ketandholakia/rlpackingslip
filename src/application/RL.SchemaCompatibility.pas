unit RL.SchemaCompatibility;

interface

type
  TMigrationStamp = record
    Version: Integer;
    Checksum: string;
  end;

  TSchemaCompatibility = (scCompatible, scUpgradeRequired, scIncompatible);

// Supply the compiled manifest and the database inventory in ascending version
// order. Startup may proceed only when the result is scCompatible.
function CheckSchemaCompatibility(const Expected, Applied: array of TMigrationStamp):
  TSchemaCompatibility;

implementation

uses
  System.SysUtils;

function CheckSchemaCompatibility(const Expected, Applied: array of TMigrationStamp):
  TSchemaCompatibility;
var
  Index: Integer;
  PreviousVersion: Integer;
  Digit: Char;
begin
  Result := scIncompatible;
  if (Length(Expected) = 0) or (Length(Applied) > Length(Expected)) then
    Exit;

  PreviousVersion := 0;
  for Index := 0 to High(Expected) do
  begin
    if (Expected[Index].Version <= PreviousVersion) or
       (Length(Expected[Index].Checksum) <> 64) then
      Exit;
    for Digit in Expected[Index].Checksum do
      if not CharInSet(Digit, ['0'..'9', 'a'..'f', 'A'..'F']) then
        Exit;
    PreviousVersion := Expected[Index].Version;

    if Index < Length(Applied) then
      if (Applied[Index].Version <> Expected[Index].Version) or
         not SameText(Applied[Index].Checksum, Expected[Index].Checksum) then
        Exit;
  end;

  if Length(Applied) = Length(Expected) then
    Result := scCompatible
  else
    Result := scUpgradeRequired;
end;

end.

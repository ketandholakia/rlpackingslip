unit RL.DatabaseProfileFile;

interface

uses
  RL.DatabaseConnections;

function ReadDatabaseProfile(const FileName: string): TDatabaseProfile;
function IsFixedDrivePath(const Path: string): Boolean;

implementation

uses
  System.SysUtils,
  System.IniFiles,
  Winapi.Windows;

function IsFixedDrivePath(const Path: string): Boolean;
begin
  Result := (Length(Path) >= 4) and (Copy(Path, 2, 2) = ':\') and
    (GetDriveType(PChar(Copy(Path, 1, 3))) = DRIVE_FIXED);
end;

function ReadDatabaseProfile(const FileName: string): TDatabaseProfile;
const
  Section = 'Database';
var
  Settings: TMemIniFile;
  HostChar: Char;
  Port: Integer;
  Identity: TGUID;
begin
  if not IsFixedDrivePath(FileName) or not FileExists(FileName) then
    raise EDatabaseConnection.Create('An existing local database profile is required.');
  Settings := TMemIniFile.Create(FileName, TEncoding.UTF8);
  try
    Result.Host := Trim(Settings.ReadString(Section, 'Host', ''));
    for HostChar in Result.Host do
      if not CharInSet(HostChar, ['0'..'9', 'a'..'z', 'A'..'Z', '.', '-']) then
        raise EDatabaseConnection.Create('The database host must be a DNS name or IPv4 address.');
    Port := Settings.ReadInteger(Section, 'Port', 0);
    if (Port < 1) or (Port > High(Word)) then
      raise EDatabaseConnection.Create('The database port is invalid.');
    Result.Port := Port;
    Result.DatabaseAlias := Trim(Settings.ReadString(Section, 'Alias', ''));
    try
      Identity := StringToGUID(Trim(Settings.ReadString(Section, 'DatabaseGuid', '')));
    except
      on EConvertError do
        raise EDatabaseConnection.Create('The expected database GUID is invalid.');
    end;
    Result.ExpectedDatabaseIdentity := UpperCase(GUIDToString(Identity));
    Result.VendorLibraryPath := Trim(Settings.ReadString(Section, 'VendorLib', ''));
    if not IsFixedDrivePath(Result.VendorLibraryPath) or
       not SameText(ExtractFileName(Result.VendorLibraryPath), 'fbclient.dll') then
      raise EDatabaseConnection.Create('VendorLib must refer to a local Firebird client.');
    Result.CredentialKey := Trim(Settings.ReadString(Section, 'CredentialKey', ''));
    Result.RoleName := UpperCase(Trim(Settings.ReadString(Section, 'RoleName', '')));
    Result.RestoreEpoch := UpperCase(Trim(Settings.ReadString(Section, 'RestoreEpoch', '')));
    Result.ConnectTimeoutSeconds := Settings.ReadInteger(Section, 'ConnectTimeoutSeconds', 0);
    Result.CommandTimeoutSeconds := Settings.ReadInteger(Section, 'CommandTimeoutSeconds', 0);
  finally
    Settings.Free;
  end;
  ValidateDatabaseProfile(Result);
end;

end.

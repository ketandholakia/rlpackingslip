unit RL.WindowsCredentials;

interface

uses
  RL.DatabaseConnections;

type
  TWindowsCredentialProvider = class(TInterfacedObject, IDatabaseCredentialProvider)
  public
    function ReadCredential(const Key: string): TDatabaseCredential;
  end;

implementation

uses
  Winapi.Windows,
  System.SysUtils;

type
  PWinCredential = ^TWinCredential;
  TWinCredential = record
    Flags: DWORD;
    CredentialType: DWORD;
    TargetName: PWideChar;
    Comment: PWideChar;
    LastWritten: TFileTime;
    BlobSize: DWORD;
    Blob: PByte;
    Persist: DWORD;
    AttributeCount: DWORD;
    Attributes: Pointer;
    TargetAlias: PWideChar;
    UserName: PWideChar;
  end;

const
  GenericCredential = 1;

function ReadWinCredential(TargetName: PWideChar; CredentialType, Flags: DWORD;
  out Credential: PWinCredential): BOOL; stdcall;
  external 'advapi32.dll' name 'CredReadW';

procedure FreeWinCredential(Buffer: Pointer); stdcall;
  external 'advapi32.dll' name 'CredFree';

function TWindowsCredentialProvider.ReadCredential(const Key: string): TDatabaseCredential;
var
  Credential: PWinCredential;
begin
  Credential := nil;
  if not ReadWinCredential(PWideChar(Key), GenericCredential, 0, Credential) or
     (Credential = nil) then
    raise EDatabaseConnection.Create('The Windows credential could not be read.');
  try
    if (Credential^.UserName = nil) or (Credential^.Blob = nil) or
       (Credential^.BlobSize = 0) or (Credential^.BlobSize mod SizeOf(WideChar) <> 0) then
      raise EDatabaseConnection.Create('The Windows credential format is invalid.');
    Result.UserName := Credential^.UserName;
    SetString(Result.Password, PWideChar(Credential^.Blob), Credential^.BlobSize div SizeOf(WideChar));
    if Pos(#0, Result.Password) <> 0 then
      raise EDatabaseConnection.Create('The Windows credential format is invalid.');
  finally
    if (Credential^.Blob <> nil) and (Credential^.BlobSize <> 0) then
      FillChar(Credential^.Blob^, Credential^.BlobSize, 0);
    FreeWinCredential(Credential);
  end;
end;

end.

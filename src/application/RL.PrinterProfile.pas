unit RL.PrinterProfile;

interface

uses
  System.SysUtils,
  System.Generics.Collections,
  RL.FixedSlipModel,
  RL.SlipGeometry,
  RL.PrintBackend;

const
  PrinterProfileSchemaVersion = 1;
  MaxPrinterProfileJSONChars = 65536;
  PrinterBackendWindows = 'WINDOWS';
  PrinterBackendTspl = 'TSPL';
  NominalTtp384mtDpi = 300;
  MaxPrinterProfileText = 500;
  MaxPrinterDotsPerMm = 100.0;

type
  EPrinterProfileError = class(Exception);

  TPrinterProfile = record
    SchemaVersion: Integer;
    ProfileID: Int64;
    Revision: Integer;
    Host, QueueName, Model, Backend, Media, ThermalMode: string;
    WidthUm, HeightUm, GapUm, OffsetXUm, OffsetYUm, Orientation: Integer;
    DotsPerMmX, DotsPerMmY: Double;
    Qualified: Boolean;
  end;

  TPrinterQualificationState = (
    pqsUnqualified,
    pqsQualificationRequired,
    pqsBackendUnavailable,
    pqsReady
  );

  TPrinterQualificationDecision = record
    State: TPrinterQualificationState;
    Code, Detail: string;
  end;

function NominalTtp384mtDotsPerMm: Double;
function ReadPrinterProfile(const JSON: string): TPrinterProfile;
function DefaultPrinterProfile: TPrinterProfile;
function NominalTtp384mtProfile(const ProfileID: Int64; const Revision: Integer;
  const QueueName: string = 'TSC-TTP-384MT'): TPrinterProfile;
function PrinterQualificationStateCode(State: TPrinterQualificationState): string;
procedure ValidatePrinterProfile(const Profile: TPrinterProfile);
function PrinterProfileStock(const Profile: TPrinterProfile): TSlipStock;
function PrinterProfileGeometry(const Profile: TPrinterProfile;
  const Template: TSlipTemplate): TSlipGeometry;
function IsNominalTtp384mtResolution(const Profile: TPrinterProfile): Boolean;
function IsWindowsDevModeOrientationSupported(Orientation: Integer): Boolean;
function ProfileBackendSupported(const Profile: TPrinterProfile): Boolean;
function ProfileRequestMismatch(const Profile: TPrinterProfile;
  const Request: TPrintSubmissionRequest): string;
function DecidePrinterQualification(const Profile: TPrinterProfile;
  const HostIdentity: string; const ApprovedProfileID: Int64;
  const ApprovedRevision: Integer; BackendPresent, HardwareApisEnabled: Boolean):
  TPrinterQualificationDecision;

implementation

uses
  System.Math, System.JSON;

function NominalTtp384mtDotsPerMm: Double;
begin
  Result := NominalTtp384mtDpi / 25.4;
end;

// The frozen printer profile JSON from the protected queue carries the same
// flat schema as the slip stock JSON. This reader is strict: only a flat JSON
// object with exactly the supported fields is accepted, every value must have
// its declared type, and the record is validated before it is returned.
type
  TProfileJSONReader = record
    Obj: TJSONObject;
    function ValueOf(const Name: string): TJSONValue;
    function TextField(const Name: string): string;
    function IntField(const Name: string; Minimum, Maximum: Int64): Int64;
    function FloatField(const Name: string): Double;
    function BoolField(const Name: string): Boolean;
  end;

function ProfileJSONValueIsScalar(Value: TJSONValue): Boolean;
begin
  Result := (Value is TJSONString) or (Value is TJSONNumber) or (Value is TJSONBool);
end;

procedure RequireFlatProfileJSON(const JSON: string);
var
  C: Char;
  InString, Escaped, Opened, Closed: Boolean;
begin
  if (Length(JSON) = 0) or (Length(JSON) > MaxPrinterProfileJSONChars) then
    raise EPrinterProfileError.Create('Printer profile JSON size is outside supported bounds.');
  InString := False;
  Escaped := False;
  Opened := False;
  Closed := False;
  for C in JSON do
    if InString then
    begin
      if Escaped then Escaped := False
      else if C = '\' then Escaped := True
      else if C = '"' then InString := False;
    end
    else if not CharInSet(C, [#9, #10, #13, ' ']) then
    begin
      if Closed then
        raise EPrinterProfileError.Create('Unexpected content after the printer profile JSON object.');
      if not Opened then
      begin
        if C <> '{' then
          raise EPrinterProfileError.Create('A flat printer profile JSON object is required.');
        Opened := True;
      end
      else
      begin
        if CharInSet(C, ['{', '[', ']']) then
          raise EPrinterProfileError.Create('Nested printer profile JSON is not allowed.');
        if C = '}' then Closed := True
        else if C = '"' then InString := True;
      end;
    end;
  if not (Opened and Closed and (not InString) and (not Escaped)) then
    raise EPrinterProfileError.Create('The printer profile JSON object is incomplete.');
end;

function TProfileJSONReader.ValueOf(const Name: string): TJSONValue;
begin
  Result := Obj.GetValue(Name);
  if Result = nil then
    raise EPrinterProfileError.Create('Printer profile field missing: ' + Name);
  if not ProfileJSONValueIsScalar(Result) then
    raise EPrinterProfileError.Create('Printer profile field ' + Name + ' must be scalar.');
end;

function TProfileJSONReader.TextField(const Name: string): string;
var
  Value: TJSONValue;
begin
  Value := ValueOf(Name);
  if not (Value is TJSONString) then
    raise EPrinterProfileError.Create('Printer profile field ' + Name + ' must be text.');
  Result := Value.Value;
end;

function TProfileJSONReader.IntField(const Name: string; Minimum,
  Maximum: Int64): Int64;
var
  Value: TJSONValue;
begin
  Value := ValueOf(Name);
  if not (Value is TJSONNumber) then
    raise EPrinterProfileError.Create('Printer profile field ' + Name + ' must be an integer.');
  if not TryStrToInt64(Value.Value, Result) or (Result < Minimum) or (Result > Maximum) then
    raise EPrinterProfileError.Create('Printer profile field ' + Name +
      ' is outside its integer bounds.');
end;

function TProfileJSONReader.FloatField(const Name: string): Double;
var
  Value: TJSONValue;
  Settings: TFormatSettings;
begin
  Value := ValueOf(Name);
  if not (Value is TJSONNumber) then
    raise EPrinterProfileError.Create('Printer profile field ' + Name + ' must be numeric.');
  Settings := TFormatSettings.Invariant;
  if not TryStrToFloat(Value.Value, Result, Settings) or IsNan(Result) or IsInfinite(Result) then
    raise EPrinterProfileError.Create('Printer profile field ' + Name + ' must be finite.');
end;

function TProfileJSONReader.BoolField(const Name: string): Boolean;
var
  Value: TJSONValue;
begin
  Value := ValueOf(Name);
  if not (Value is TJSONBool) then
    raise EPrinterProfileError.Create('Printer profile field ' + Name + ' must be boolean.');
  Result := TJSONBool(Value).AsBoolean;
end;

function ReadPrinterProfile(const JSON: string): TPrinterProfile;
const
  ProfileFieldNames: array[0..17] of string = (
    'schemaVersion', 'profileId', 'revision', 'host', 'queueName', 'model',
    'backend', 'widthUm', 'heightUm', 'gapUm', 'media', 'thermalMode',
    'dotsPerMmX', 'dotsPerMmY', 'offsetXUm', 'offsetYUm', 'orientation',
    'qualified');
var
  Parsed: TJSONValue;
  Reader: TProfileJSONReader;
  Allowed: string;
  Index, Other: Integer;
  Name: string;
  Found: Boolean;
begin
  RequireFlatProfileJSON(JSON);
  Parsed := TJSONObject.ParseJSONValue(JSON, True, False);
  try
    if not (Parsed is TJSONObject) then
      raise EPrinterProfileError.Create('Printer profile JSON is invalid.');
    Reader.Obj := TJSONObject(Parsed);
    for Index := 0 to Reader.Obj.Count - 1 do
    begin
      Name := Reader.Obj.Pairs[Index].JsonString.Value;
      Found := False;
      for Allowed in ProfileFieldNames do
        if Name = Allowed then Found := True;
      if not Found then
        raise EPrinterProfileError.Create('Unknown printer profile field.');
      for Other := 0 to Index - 1 do
        if Reader.Obj.Pairs[Other].JsonString.Value = Name then
          raise EPrinterProfileError.Create('Duplicate printer profile field.');
    end;
    Result := Default(TPrinterProfile);
    Result.SchemaVersion := Integer(Reader.IntField('schemaVersion', 1, 1));
    Result.ProfileID := Reader.IntField('profileId', 1, High(Int64));
    Result.Revision := Integer(Reader.IntField('revision', 1, High(Integer)));
    Result.Host := Reader.TextField('host');
    Result.QueueName := Reader.TextField('queueName');
    Result.Model := Reader.TextField('model');
    Result.Backend := Reader.TextField('backend');
    Result.Media := Reader.TextField('media');
    Result.ThermalMode := Reader.TextField('thermalMode');
    Result.WidthUm := Integer(Reader.IntField('widthUm', 1, MaxSlipUm));
    Result.HeightUm := Integer(Reader.IntField('heightUm', 1, MaxSlipUm));
    Result.GapUm := Integer(Reader.IntField('gapUm', 0, MaxSlipUm));
    Result.OffsetXUm := Integer(Reader.IntField('offsetXUm', -MaxSlipUm, MaxSlipUm));
    Result.OffsetYUm := Integer(Reader.IntField('offsetYUm', -MaxSlipUm, MaxSlipUm));
    Result.DotsPerMmX := Reader.FloatField('dotsPerMmX');
    Result.DotsPerMmY := Reader.FloatField('dotsPerMmY');
    Result.Orientation := Integer(Reader.IntField('orientation', 0, 270));
    Result.Qualified := Reader.BoolField('qualified');
    ValidatePrinterProfile(Result);
  finally
    Parsed.Free;
  end;
end;

function DefaultPrinterProfile: TPrinterProfile;
begin
  Result := Default(TPrinterProfile);
  Result.SchemaVersion := PrinterProfileSchemaVersion;
  Result.Backend := PrinterBackendWindows;
  Result.Media := 'GAP';
  Result.ThermalMode := 'TRANSFER';
  Result.DotsPerMmX := NominalTtp384mtDotsPerMm;
  Result.DotsPerMmY := NominalTtp384mtDotsPerMm;
end;

function NominalTtp384mtProfile(const ProfileID: Int64; const Revision: Integer;
  const QueueName: string): TPrinterProfile;
begin
  Result := DefaultPrinterProfile;
  Result.ProfileID := ProfileID;
  Result.Revision := Revision;
  Result.Host := 'RL1';
  Result.QueueName := QueueName;
  Result.Model := 'TSC TTP-384MT (nominal 300 DPI, unverified)';
  Result.WidthUm := 150000;
  Result.HeightUm := 100000;
  Result.GapUm := 3000;
  Result.OffsetXUm := 0;
  Result.OffsetYUm := 0;
  Result.Orientation := 0;
  Result.Qualified := False;
end;

function PrinterQualificationStateCode(State: TPrinterQualificationState): string;
const
  Codes: array[TPrinterQualificationState] of string = (
    'UNQUALIFIED', 'QUALIFICATION_REQUIRED', 'BACKEND_UNAVAILABLE', 'READY'
  );
begin
  Result := Codes[State];
end;

procedure RequireProfile(Condition: Boolean; const MessageText: string);
begin
  if not Condition then raise EPrinterProfileError.Create(MessageText);
end;

procedure ValidateProfileText(const Value, Name: string);
var
  C: Char;
begin
  RequireProfile((Value <> '') and (Length(Value) <= MaxPrinterProfileText) and
    (Trim(Value) = Value), Name + ' is invalid or exceeds its supported bounds.');
  for C in Value do
    if Ord(C) < 32 then
      raise EPrinterProfileError.Create(Name + ' contains control characters.');
end;

procedure ValidatePrinterProfile(const Profile: TPrinterProfile);
begin
  RequireProfile(Profile.SchemaVersion = PrinterProfileSchemaVersion,
    'Printer profile schema version is unsupported.');
  RequireProfile(Profile.ProfileID > 0, 'Printer profile identity must be positive.');
  RequireProfile(Profile.Revision > 0, 'Printer profile revision must be positive.');
  ValidateProfileText(Profile.Host, 'Printer profile host');
  ValidateProfileText(Profile.QueueName, 'Printer profile queue');
  ValidateProfileText(Profile.Model, 'Printer profile model');
  RequireProfile((Profile.Backend = PrinterBackendWindows) or
    (Profile.Backend = PrinterBackendTspl), 'Printer profile backend is unsupported.');
  RequireProfile((Profile.Media = 'GAP') or (Profile.Media = 'BLACK_MARK') or
    (Profile.Media = 'CONTINUOUS'), 'Printer profile media is unsupported.');
  RequireProfile((Profile.ThermalMode = 'TRANSFER') or
    (Profile.ThermalMode = 'DIRECT'), 'Printer profile thermal mode is unsupported.');
  RequireProfile((Profile.WidthUm >= 1) and (Profile.WidthUm <= MaxSlipUm) and
    (Profile.HeightUm >= 1) and (Profile.HeightUm <= MaxSlipUm),
    'Printer profile stock dimensions are outside supported bounds.');
  RequireProfile((Profile.GapUm >= 0) and (Profile.GapUm <= MaxSlipUm),
    'Printer profile gap is outside supported bounds.');
  RequireProfile(not IsNan(Profile.DotsPerMmX) and not IsInfinite(Profile.DotsPerMmX) and
    not IsNan(Profile.DotsPerMmY) and not IsInfinite(Profile.DotsPerMmY) and
    (Profile.DotsPerMmX > 0) and (Profile.DotsPerMmY > 0) and
    (Profile.DotsPerMmX <= MaxPrinterDotsPerMm) and
    (Profile.DotsPerMmY <= MaxPrinterDotsPerMm),
    'Printer profile dot density must be finite and positive.');
  RequireProfile(Abs(Int64(Profile.OffsetXUm)) < Profile.WidthUm,
    'Printer profile horizontal offset moves the slip outside the stock.');
  RequireProfile(Abs(Int64(Profile.OffsetYUm)) < Profile.HeightUm,
    'Printer profile vertical offset moves the slip outside the stock.');
  RequireProfile((Profile.Orientation = 0) or (Profile.Orientation = 90) or
    (Profile.Orientation = 180) or (Profile.Orientation = 270),
    'Printer profile orientation is invalid.');
end;

function PrinterProfileStock(const Profile: TPrinterProfile): TSlipStock;
begin
  ValidatePrinterProfile(Profile);
  Result := Default(TSlipStock);
  Result.ProfileID := Profile.ProfileID;
  Result.Revision := Profile.Revision;
  Result.Host := Profile.Host;
  Result.QueueName := Profile.QueueName;
  Result.Model := Profile.Model;
  Result.Backend := Profile.Backend;
  Result.WidthUm := Profile.WidthUm;
  Result.HeightUm := Profile.HeightUm;
  Result.GapUm := Profile.GapUm;
  Result.Media := Profile.Media;
  Result.ThermalMode := Profile.ThermalMode;
  Result.DotsPerMmX := Profile.DotsPerMmX;
  Result.DotsPerMmY := Profile.DotsPerMmY;
  Result.OffsetXUm := Profile.OffsetXUm;
  Result.OffsetYUm := Profile.OffsetYUm;
  Result.Orientation := Profile.Orientation;
  Result.Qualified := Profile.Qualified;
  try
    ValidateSlipStock(Result);
  except
    on E: Exception do
      raise EPrinterProfileError.Create('Printer profile cannot form a slip stock: ' + E.Message);
  end;
end;

function PrinterProfileGeometry(const Profile: TPrinterProfile;
  const Template: TSlipTemplate): TSlipGeometry;
begin
  try
    Result := MakeSlipGeometry(Template, PrinterProfileStock(Profile));
  except
    on E: EPrinterProfileError do raise;
    on E: Exception do
      raise EPrinterProfileError.Create('Printer profile geometry is invalid: ' + E.Message);
  end;
end;

function IsNominalTtp384mtResolution(const Profile: TPrinterProfile): Boolean;
const
  Tolerance = 0.001;
var
  Nominal: Double;
begin
  Nominal := NominalTtp384mtDotsPerMm;
  Result := (not IsNan(Profile.DotsPerMmX)) and (not IsNan(Profile.DotsPerMmY)) and
    (Abs(Profile.DotsPerMmX - Nominal) <= Tolerance) and
    (Abs(Profile.DotsPerMmY - Nominal) <= Tolerance);
end;

function IsWindowsDevModeOrientationSupported(Orientation: Integer): Boolean;
begin
  Result := (Orientation = 0) or (Orientation = 90);
end;

function ProfileBackendSupported(const Profile: TPrinterProfile): Boolean;
begin
  Result := Profile.Backend = PrinterBackendWindows;
end;

function ProfileRequestMismatch(const Profile: TPrinterProfile;
  const Request: TPrintSubmissionRequest): string;
var
  StockWidthUm, StockHeightUm: Integer;
begin
  Result := '';
  StockSizeUm(Request.Geometry, StockWidthUm, StockHeightUm);
  if (Profile.ProfileID <> Request.ProfileID) or
     (Profile.Revision <> Request.ProfileRevision) then
    Result := 'PROFILE_ID_OR_REVISION'
  else if Profile.Backend <> Request.Backend then
    Result := 'BACKEND'
  else if Profile.QueueName <> Request.QueueName then
    Result := 'QUEUE'
  else if Profile.Media <> Request.Media then
    Result := 'MEDIA'
  else if Profile.ThermalMode <> Request.ThermalMode then
    Result := 'THERMAL_MODE'
  else if Profile.Orientation <> Request.Geometry.Orientation then
    Result := 'ORIENTATION'
  else if (Profile.WidthUm <> StockWidthUm) or
          (Profile.HeightUm <> StockHeightUm) then
    Result := 'STOCK_GEOMETRY'
  else if (Abs(Profile.DotsPerMmX - Request.Geometry.PhysicalDotsPerMmX) > 0.000001) or
          (Abs(Profile.DotsPerMmY - Request.Geometry.PhysicalDotsPerMmY) > 0.000001) then
    Result := 'RESOLUTION';
end;

function DecidePrinterQualification(const Profile: TPrinterProfile;
  const HostIdentity: string; const ApprovedProfileID: Int64;
  const ApprovedRevision: Integer; BackendPresent, HardwareApisEnabled: Boolean):
  TPrinterQualificationDecision;
begin
  Result := Default(TPrinterQualificationDecision);
  if not BackendPresent then
  begin
    Result.State := pqsBackendUnavailable;
    Result.Code := 'BACKEND_UNAVAILABLE';
    Result.Detail := 'No qualified production printer backend is available; submission is disabled.';
    Exit;
  end;
  if not HardwareApisEnabled then
  begin
    Result.State := pqsQualificationRequired;
    Result.Code := 'QUALIFICATION_REQUIRED';
    Result.Detail := 'Windows hardware APIs remain disabled until separate runtime and physical qualification.';
    Exit;
  end;
  try
    ValidatePrinterProfile(Profile);
  except
    on E: Exception do
    begin
      Result.State := pqsQualificationRequired;
      Result.Code := 'INVALID_PROFILE';
      Result.Detail := E.Message;
      Exit;
    end;
  end;
  if not Profile.Qualified then
  begin
    Result.State := pqsQualificationRequired;
    Result.Code := 'PROFILE_NOT_QUALIFIED';
    Result.Detail := 'The printer profile has not been approved and physically qualified.';
  end
  else if not SameText(Profile.Host, HostIdentity) then
  begin
    Result.State := pqsQualificationRequired;
    Result.Code := 'HOST_MISMATCH';
    Result.Detail := 'The printer profile is bound to a different designated host.';
  end
  else if (Profile.ProfileID <> ApprovedProfileID) or
          (Profile.Revision <> ApprovedRevision) then
  begin
    Result.State := pqsQualificationRequired;
    Result.Code := 'PROFILE_NOT_APPROVED';
    Result.Detail := 'The printer profile identity or revision does not match the approved binding.';
  end
  else if not ProfileBackendSupported(Profile) then
  begin
    Result.State := pqsQualificationRequired;
    Result.Code := 'BACKEND_DEFERRED';
    Result.Detail := 'Only the Windows driver path is approved; direct TSPL remains deferred.';
  end
  else if not IsNominalTtp384mtResolution(Profile) then
  begin
    Result.State := pqsQualificationRequired;
    Result.Code := 'RESOLUTION_NOT_QUALIFIED';
    Result.Detail := 'The profile resolution does not match the nominal 300 DPI TSC TTP-384MT target.';
  end
  else
  begin
    Result.State := pqsReady;
    Result.Code := 'READY';
    Result.Detail := 'Profile, host and qualification binding match; runtime qualification evidence is still required.';
  end;
end;

end.

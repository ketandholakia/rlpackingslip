unit RL.SlipRender;

interface

uses
  System.SysUtils, RL.FixedSlipModel, RL.SlipGeometry, RL.FixedSlipLayout, RL.DispatchIssue;

type
  ISlipProofDevice = interface(ISlipTextMetrics)
    function Render(const Scene: TSlipScene; const Logo: TSlipLogo): TBytes;
  end;

  ISlipProofDeviceFactory = interface
    function OpenDevice(const Geometry: TSlipGeometry): ISlipProofDevice;
  end;

  TSlipProof = record
    Stock: TSlipStock;
    Scene: TSlipScene;
    BitmapBytes: TBytes;
    SHA256, LabelName: string;
    Historical: Boolean;
  end;

  TSlipRenderService = class
  private
    FFactory: ISlipProofDeviceFactory;
  public
    constructor Create(const Factory: ISlipProofDeviceFactory);
    function Render(const TemplateJSON, StockJSON: string; const Fields: TSlipFields;
      const LogoBytes: TBytes; ForIssue: Boolean; MaxProofBytes: Int64): TSlipProof;
  end;

  ISlipIssueApproval = interface
    function IsApproved(const Candidate: TDispatchIssueCandidate; const Scene: TSlipScene): Boolean;
  end;

  TCanonicalIssueLayoutValidator = class(TInterfacedObject, IDispatchIssueLayoutValidator)
  private
    FRenderer: TSlipRenderService;
    FApproval: ISlipIssueApproval;
  public
    constructor Create(const Factory: ISlipProofDeviceFactory; const Approval: ISlipIssueApproval = nil);
    destructor Destroy; override;
    function ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
  end;

function ReadHistoricalSlipProof(const TemplateJSON, StockJSON: string; const Fields: TSlipFields;
  const BitmapBytes: TBytes; const ExpectedSHA256: string): TSlipProof;

implementation

uses
  RL.SlipBitmap, RL.DispatchDrafts;

constructor TSlipRenderService.Create(const Factory: ISlipProofDeviceFactory);
begin
  inherited Create;
  if Factory = nil then raise EFixedSlipError.Create('A canonical proof device factory is required.');
  FFactory := Factory;
end;

procedure RequireTemplateBinding(const TemplateJSON: string; const Template: TSlipTemplate; const Fields: TSlipFields);
begin
  if SHA256UTF8(TemplateJSON) <> Fields.TemplateHash then
    raise EFixedSlipError.Create('Template version content hash does not match the snapshot.');
  if (Template.CompanyName <> Fields.CompanyName) or (Template.Location <> Fields.Location) then
    raise EFixedSlipError.Create('Snapshot company fields do not match the template version.');
end;

function TSlipRenderService.Render(const TemplateJSON, StockJSON: string; const Fields: TSlipFields;
  const LogoBytes: TBytes; ForIssue: Boolean; MaxProofBytes: Int64): TSlipProof;
var
  Template: TSlipTemplate;
  Logo: TSlipLogo;
  Geometry: TSlipGeometry;
  Device: ISlipProofDevice;
begin
  Result := Default(TSlipProof);
  Template := ReadSlipTemplate(TemplateJSON);
  Result.Stock := ReadSlipStock(StockJSON);
  ValidateSlipFields(Fields,ForIssue);
  RequireTemplateBinding(TemplateJSON,Template,Fields);
  if ForIssue and not Result.Stock.Qualified then
    raise EFixedSlipError.Create('Issue requires approved qualified stock.');
  Geometry := MakeSlipGeometry(Template,Result.Stock);
  if (MaxProofBytes <= 0) or (MonochromeProofByteCount(Geometry) > MaxProofBytes) then
    raise EFixedSlipError.Create('Canonical proof exceeds the approved byte limit.');
  Logo := ReadSlipLogo(LogoBytes,Template.LogoSHA256);
  Device := FFactory.OpenDevice(Geometry);
  if Device = nil then raise EFixedSlipError.Create('The proof device is unavailable.');
  Result.Scene := BuildFixedSlipScene(Template,Result.Stock,Fields,Logo,Device,ForIssue);
  Result.BitmapBytes := Device.Render(Result.Scene,Logo);
  ValidateMonochromeProof(Geometry,Result.BitmapBytes);
  Result.SHA256 := SHA256Bytes(Result.BitmapBytes);
  Result.LabelName := Fields.LabelName;
end;

function ReadHistoricalSlipProof(const TemplateJSON, StockJSON: string; const Fields: TSlipFields;
  const BitmapBytes: TBytes; const ExpectedSHA256: string): TSlipProof;
var
  Template: TSlipTemplate;
begin
  Result := Default(TSlipProof);
  Template := ReadSlipTemplate(TemplateJSON);
  Result.Stock := ReadSlipStock(StockJSON);
  ValidateSlipFields(Fields,True);
  if Fields.LabelID <= 0 then raise EFixedSlipError.Create('A historical proof requires an issued label identity.');
  RequireTemplateBinding(TemplateJSON,Template,Fields);
  Result.Scene.Geometry := MakeSlipGeometry(Template,Result.Stock);
  ValidateMonochromeProof(Result.Scene.Geometry,BitmapBytes);
  Result.SHA256 := SHA256Bytes(BitmapBytes);
  if not IsSHA256(ExpectedSHA256) or (Result.SHA256 <> ExpectedSHA256) then
    raise EFixedSlipError.Create('The stored proof hash does not match the historical bitmap.');
  Result.BitmapBytes := Copy(BitmapBytes);
  Result.Scene.TemplateVersionID := Fields.TemplateVersionID;
  Result.Scene.TemplateVersion := Template.Version;
  Result.Scene.TemplateHash := Fields.TemplateHash;
  Result.Scene.LogoHash := Template.LogoSHA256;
  Result.Scene.ProfileID := Result.Stock.ProfileID;
  Result.Scene.ProfileRevision := Result.Stock.Revision;
  Result.LabelName := Fields.LabelName;
  Result.Historical := True;
end;

constructor TCanonicalIssueLayoutValidator.Create(const Factory: ISlipProofDeviceFactory;
  const Approval: ISlipIssueApproval);
begin
  inherited Create;
  FRenderer := TSlipRenderService.Create(Factory);
  FApproval := Approval;
end;

destructor TCanonicalIssueLayoutValidator.Destroy;
begin
  FRenderer.Free;
  inherited;
end;

function TCanonicalIssueLayoutValidator.ValidateAndRenderProof(const Candidate: TDispatchIssueCandidate): TBytes;
var
  Fields: TSlipFields;
  Template: TSlipTemplate;
  Stock: TSlipStock;
  Proof: TSlipProof;
begin
  try
    if FApproval = nil then
      raise EFixedSlipError.Create('Production issue requires an independently approved renderer and profile.');
    if (Candidate.BoxID <= 0) or not IsSHA256(Candidate.FieldsHash) then
      raise EFixedSlipError.Create('Issue candidate identity or fields hash is invalid.');
    Fields := ReadSlipFields(Candidate.SnapshotFieldsJSON,False);
    Template := ReadSlipTemplate(Candidate.TemplateConfigJSON);
    Stock := ReadSlipStock(Candidate.ProfileConfigJSON);
    if (Fields.LabelID <> 0) or (Fields.TemplateVersionID <> Candidate.TemplateVersionID) or
       (Stock.ProfileID <> Candidate.ProfileID) or (Stock.Revision <> Candidate.ProfileRevision) or
       (Template.LogoSHA256 <> Candidate.LogoHash) then
      raise EFixedSlipError.Create('Issue candidate version or asset binding is inconsistent.');
    Proof := FRenderer.Render(Candidate.TemplateConfigJSON,Candidate.ProfileConfigJSON,Fields,Candidate.LogoBytes,
      True,Candidate.MaxProofBytes);
    if not FApproval.IsApproved(Candidate, Proof.Scene) then
      raise EFixedSlipError.Create('The renderer, font, asset or stock binding is unapproved.');
    Result := Proof.BitmapBytes;
  except
    on E: EFixedSlipError do raise EDispatchDraftInvalid.Create(E.Message);
  end;
end;

end.

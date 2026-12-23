unit RL.DispatchEditor;

interface

uses
  System.SysUtils,
  RL.DispatchDrafts,
  RL.PackingPlanner;

type
  EDispatchEditConfirmationRequired = class(EDispatchDraftError);

  TDispatchEditState = (deNoDraft, deEditing, deConflict, deCommitUnknown);

  // Owned by the view or its controller. The injected service must outlive the editor.
  TDispatchEditor = class
  private
    FService: TDispatchDraftService;
    FDraft: TDispatchDraft;
    FDirty: Boolean;
    FState: TDispatchEditState;
    procedure RequireEditing;
    procedure RequireDiscardConfirmation(Confirmed: Boolean);
    function FindLine(const LineID: TGUID): Integer;
    procedure RequirePackingReplacement(Index: Integer; Confirmed: Boolean);
    procedure AcceptDraft(const Draft: TDispatchDraft; Dirty: Boolean);
    function GetDraft: TDispatchDraft;
  public
    constructor Create(Service: TDispatchDraftService);
    procedure StartNew(DiscardConfirmed: Boolean);
    function TryOpen(const DraftID: TGUID; DiscardConfirmed: Boolean): Boolean;
    function TryReload(DiscardConfirmed: Boolean): Boolean;
    procedure CreateCorrection(const SourceID: TGUID; const Reason: string; DiscardConfirmed: Boolean);
    procedure UpdateHeader(const Value: TDispatchDraft);
    function AddLine(ProductID, Quantity: Int64): TGUID;
    procedure ChangeLine(const LineID: TGUID; ProductID, Quantity: Int64;
      ReplacePackingConfirmed: Boolean);
    procedure RemoveLine(const LineID: TGUID; Confirmed: Boolean);
    procedure MoveLine(const LineID: TGUID; NewIndex: Integer);
    procedure GeneratePacking(const LineID: TGUID; UnitsPerRoll, RollsPerBox: Int64;
      ReplacePackingConfirmed, PartialRollConfirmed: Boolean);
    procedure SetManualPacking(const LineID: TGUID; const Boxes: TArray<TPackingBox>;
      ReplacePackingConfirmed, PartialRollConfirmed: Boolean);
    procedure ClearPacking(const LineID: TGUID; Confirmed: Boolean);
    procedure Save;
    procedure ReconcileLifecycle(const DraftID: TGUID; Revision: Integer; IsDraft: Boolean);
    // Checks the saved draft's business packing only. Issue also needs locked
    // database revalidation and the approved template/stock and snapshot checks.
    function PackedDraftForIssue: TDispatchDraft;
    property Draft: TDispatchDraft read GetDraft;
    property Dirty: Boolean read FDirty;
    // False for a new draft the operator has not filled in, although it is unsaved.
    function HasWorkToLose: Boolean;
    property State: TDispatchEditState read FState;
  end;

implementation

constructor TDispatchEditor.Create(Service: TDispatchDraftService);
begin
  inherited Create;
  if Service = nil then
    raise EDispatchDraftError.Create('The dispatch editor requires a draft service.');
  FService := Service;
end;

procedure TDispatchEditor.RequireEditing;
begin
  if FState = deNoDraft then
    raise EDispatchDraftInvalid.Create('Open or create a draft first.');
  if FState in [deConflict, deCommitUnknown] then
    raise EDispatchDraftError.Create('Reload and reconcile the current draft before editing or saving.');
end;

procedure TDispatchEditor.RequireDiscardConfirmation(Confirmed: Boolean);
begin
  if (FDirty or (FState in [deConflict, deCommitUnknown])) and not Confirmed then
    raise EDispatchEditConfirmationRequired.Create('Confirm discarding the current draft changes.');
end;

procedure TDispatchEditor.AcceptDraft(const Draft: TDispatchDraft; Dirty: Boolean);
begin
  FDraft := CloneDispatchDraft(Draft);
  FDirty := Dirty;
  FState := deEditing;
end;

function TDispatchEditor.HasWorkToLose: Boolean;
begin
  if FState in [deConflict, deCommitUnknown] then Exit(True);
  Result := FDirty and ((FDraft.Revision <> 0) or (FDraft.CustomerID <> 0) or
    (FDraft.AddressID <> 0) or (Length(FDraft.Lines) <> 0) or
    FDraft.HasPODate or FDraft.HasDispatchDate or
    (FDraft.PONumber + FDraft.ReferenceText + FDraft.Notes <> '') or
    not IsEqualGUID(FDraft.SupersedesDraftID, TGUID.Empty));
end;

function TDispatchEditor.GetDraft: TDispatchDraft;
begin
  Result := CloneDispatchDraft(FDraft);
end;

procedure TDispatchEditor.StartNew(DiscardConfirmed: Boolean);
begin
  RequireDiscardConfirmation(DiscardConfirmed);
  AcceptDraft(FService.NewDraft, True);
end;

function TDispatchEditor.TryOpen(const DraftID: TGUID; DiscardConfirmed: Boolean): Boolean;
var
  Loaded: TDispatchDraft;
begin
  RequireDiscardConfirmation(DiscardConfirmed);
  Result := FService.TryLoadDraft(DraftID, Loaded);
  if Result then
    AcceptDraft(Loaded, False);
end;

function TDispatchEditor.TryReload(DiscardConfirmed: Boolean): Boolean;
begin
  if FState = deNoDraft then
    raise EDispatchDraftInvalid.Create('Open or create a draft first.');
  Result := TryOpen(FDraft.DraftID, DiscardConfirmed);
end;

procedure TDispatchEditor.UpdateHeader(const Value: TDispatchDraft);
var
  Updated: TDispatchDraft;
begin
  RequireEditing;
  if not IsEqualGUID(Value.DraftID, FDraft.DraftID) or (Value.Revision <> FDraft.Revision) then
    raise EDispatchDraftConflict.Create('The header belongs to a different draft or revision.');
  Updated := Value;
  Updated.DispatchNumber := FDraft.DispatchNumber;
  Updated.SupersedesDraftID := FDraft.SupersedesDraftID;
  Updated.CorrectionReason := FDraft.CorrectionReason;
  Updated.Lines := FDraft.Lines;
  if Updated.CustomerID <> FDraft.CustomerID then
    if Updated.AddressID = FDraft.AddressID then
      Updated.AddressID := 0;
  FDraft := Updated;
  FDirty := True;
end;

procedure TDispatchEditor.CreateCorrection(const SourceID: TGUID; const Reason: string;
  DiscardConfirmed: Boolean);
var
  Correction, Pending: TDispatchDraft;
begin
  RequireDiscardConfirmation(DiscardConfirmed);
  Pending := FService.NewDraft;
  Pending.SupersedesDraftID := SourceID;
  Pending.CorrectionReason := Trim(Reason);
  try
    Correction := FService.CreateCorrection(SourceID, Pending.DraftID, Reason);
  except
    on E: EDispatchDraftCommitUnknown do
    begin
      AcceptDraft(Pending, True);
      FState := deCommitUnknown;
      raise;
    end;
  end;
  AcceptDraft(Correction, False);
end;

function TDispatchEditor.FindLine(const LineID: TGUID): Integer;
var
  Index: Integer;
begin
  for Index := 0 to High(FDraft.Lines) do
    if IsEqualGUID(FDraft.Lines[Index].LineID, LineID) then
      Exit(Index);
  raise EDispatchDraftInvalid.Create('The selected line is no longer in the draft.');
end;

procedure TDispatchEditor.RequirePackingReplacement(Index: Integer; Confirmed: Boolean);
begin
  if (Length(FDraft.Lines[Index].Boxes) > 0) and not Confirmed then
    raise EDispatchEditConfirmationRequired.Create('Confirm replacing the existing packing for this line.');
end;

function TDispatchEditor.AddLine(ProductID, Quantity: Int64): TGUID;
var
  Line: TDispatchDraftLine;
  Limits: TDispatchDraftLimits;
begin
  RequireEditing;
  Limits := FService.Limits;
  if Length(FDraft.Lines) >= Limits.MaxLines then
    raise EDispatchDraftInvalid.Create('The draft has reached its maximum number of lines.');
  Line := FService.NewLine(ProductID, Quantity);
  SetLength(FDraft.Lines, Length(FDraft.Lines) + 1);
  FDraft.Lines[High(FDraft.Lines)] := Line;
  Result := Line.LineID;
  FDirty := True;
end;

procedure TDispatchEditor.ChangeLine(const LineID: TGUID; ProductID, Quantity: Int64;
  ReplacePackingConfirmed: Boolean);
var
  Index: Integer;
  Line: TDispatchDraftLine;
begin
  RequireEditing;
  Index := FindLine(LineID);
  if (FDraft.Lines[Index].ProductID = ProductID) and (FDraft.Lines[Index].Quantity = Quantity) then
    Exit;
  RequirePackingReplacement(Index, ReplacePackingConfirmed);
  Line := FService.NewLine(ProductID, Quantity);
  Line.LineID := LineID;
  FDraft.Lines[Index] := Line;
  FDirty := True;
end;

procedure TDispatchEditor.RemoveLine(const LineID: TGUID; Confirmed: Boolean);
var
  Index: Integer;
begin
  RequireEditing;
  Index := FindLine(LineID);
  if not Confirmed then
    raise EDispatchEditConfirmationRequired.Create('Confirm removing the selected draft line.');
  Delete(FDraft.Lines, Index, 1);
  FDirty := True;
end;

procedure TDispatchEditor.MoveLine(const LineID: TGUID; NewIndex: Integer);
var
  Index, Position: Integer;
  Line: TDispatchDraftLine;
begin
  RequireEditing;
  Index := FindLine(LineID);
  if (NewIndex < 0) or (NewIndex >= Length(FDraft.Lines)) then
    raise EDispatchDraftInvalid.Create('The new line position is outside the draft.');
  if NewIndex = Index then
    Exit;
  Line := FDraft.Lines[Index];
  if NewIndex > Index then
    for Position := Index to NewIndex - 1 do
      FDraft.Lines[Position] := FDraft.Lines[Position + 1]
  else
    for Position := Index downto NewIndex + 1 do
      FDraft.Lines[Position] := FDraft.Lines[Position - 1];
  FDraft.Lines[NewIndex] := Line;
  FDirty := True;
end;

procedure TDispatchEditor.GeneratePacking(const LineID: TGUID; UnitsPerRoll, RollsPerBox: Int64;
  ReplacePackingConfirmed, PartialRollConfirmed: Boolean);
var
  Index: Integer;
  Limits: TDispatchDraftLimits;
begin
  RequireEditing;
  Index := FindLine(LineID);
  RequirePackingReplacement(Index, ReplacePackingConfirmed);
  Limits := FService.Limits;
  FDraft.Lines[Index].Boxes := PlanUniformPacking(FDraft.Lines[Index].Quantity,
    UnitsPerRoll, RollsPerBox, Limits.Packing, PartialRollConfirmed);
  FDraft.Lines[Index].PartialRollConfirmed := PartialRollConfirmed;
  FDirty := True;
end;

procedure TDispatchEditor.SetManualPacking(const LineID: TGUID; const Boxes: TArray<TPackingBox>;
  ReplacePackingConfirmed, PartialRollConfirmed: Boolean);
var
  Index: Integer;
begin
  RequireEditing;
  Index := FindLine(LineID);
  RequirePackingReplacement(Index, ReplacePackingConfirmed);
  FService.ValidatePacking(FDraft.Lines[Index].Quantity, Boxes, PartialRollConfirmed);
  FDraft.Lines[Index].Boxes := ClonePackingBoxes(Boxes);
  FDraft.Lines[Index].PartialRollConfirmed := PartialRollConfirmed;
  FDirty := True;
end;

procedure TDispatchEditor.ClearPacking(const LineID: TGUID; Confirmed: Boolean);
var
  Index: Integer;
begin
  RequireEditing;
  Index := FindLine(LineID);
  if Length(FDraft.Lines[Index].Boxes) = 0 then
    Exit;
  RequirePackingReplacement(Index, Confirmed);
  FDraft.Lines[Index].Boxes := nil;
  FDraft.Lines[Index].PartialRollConfirmed := False;
  FDirty := True;
end;

procedure TDispatchEditor.Save;
var
  Saved: TDispatchDraft;
begin
  RequireEditing;
  if not FDirty then
    Exit;
  try
    Saved := FService.SaveDraft(FDraft);
  except
    on E: EDispatchDraftConflict do
    begin
      FState := deConflict;
      raise;
    end;
    on E: EDispatchDraftCommitUnknown do
    begin
      FState := deCommitUnknown;
      raise;
    end;
  end;
  // The service has already returned an independent copy of the committed data.
  FDraft := Saved;
  FDirty := False;
end;

function TDispatchEditor.PackedDraftForIssue: TDispatchDraft;
begin
  RequireEditing;
  if FDirty then
    raise EDispatchDraftInvalid.Create('Save the current changes before preparing issue.');
  FService.ValidatePackedDraft(FDraft);
  Result := CloneDispatchDraft(FDraft);
end;

procedure TDispatchEditor.ReconcileLifecycle(const DraftID: TGUID; Revision: Integer; IsDraft: Boolean);
begin
  if (FState = deNoDraft) or not IsEqualGUID(FDraft.DraftID, DraftID) then Exit;
  if not IsDraft then
  begin
    FDraft := Default(TDispatchDraft);
    FDirty := False;
    FState := deNoDraft;
  end
  else if FDraft.Revision <> Revision then
    FState := deConflict;
end;

end.

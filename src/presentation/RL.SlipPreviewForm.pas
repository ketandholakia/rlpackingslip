unit RL.SlipPreviewForm;

interface

uses
  System.Classes, System.Types, Vcl.Controls, Vcl.Forms, Vcl.StdCtrls,
  Vcl.ExtCtrls, Vcl.Graphics, RL.SlipPreviewData, RL.SlipRender;

type
  TSlipApproval = (saIssue, saSetup);

  TSlipPreviewForm = class(TForm)
  private
    FSession: TSlipPreviewSession;
    FViewer: TScrollBox;
    FImage: TImage;
    FStatus, FPosition: TLabel;
    FBox: TEdit;
    FNavigation: TArray<TButton>;
    FAccept: TButton;
    FNoun, FTitle, FStockText: string;
    FTimer: TTimer;
    FWorker: TThread;
    FProof: TSlipProof;
    FFailure: string;
    FIndex, FZoom: Integer;
    FAspect: Double;
    procedure UpdateImage;
    procedure StartBox(Index: Integer);
    procedure Poll(Sender: TObject);
    procedure Navigate(Sender: TObject);
    procedure Zoom(Sender: TObject);
    procedure ResizePreview(Sender: TObject);
    procedure FirstShow(Sender: TObject);
    procedure CheckClose(Sender: TObject; var CanClose: Boolean);
    procedure ApplyProof;
    function Px(Value: Integer): Integer;
  public
    constructor CreateForSession(const Session: TSlipPreviewSession; InitialBox: Integer);
    // Shows the final labels of a dispatch, or samples of a new label setup.
    // mrOk means the reviewer accepted them.
    constructor CreateForApproval(const Session: TSlipPreviewSession; Approval: TSlipApproval);
    destructor Destroy; override;
  end;

implementation

uses
  Winapi.Windows, System.SysUtils, System.Math, RL.FixedSlipModel, RL.DispatchDrafts;

function TSlipPreviewForm.Px(Value: Integer): Integer;
begin
  Result := MulDiv(Value, CurrentPPI, 96);
end;

constructor TSlipPreviewForm.CreateForSession(const Session: TSlipPreviewSession; InitialBox: Integer);
var
  Toolbar: TPanel;
  BoxLabel: TLabel;
  CloseButton: TButton;
  WorkArea: TRect;

  function Button(const Caption: string; X, Y, W, Tag: Integer; Handler: TNotifyEvent): TButton;
  begin
    Result := TButton.Create(Self);
    Result.Parent := Toolbar;
    Result.Caption := Caption;
    Result.Tag := Tag;
    Result.SetBounds(Px(X), Px(Y), Px(W), Px(30));
    Result.OnClick := Handler;
  end;

begin
  inherited CreateNew(nil);
  FNoun := 'Box';
  FTitle := 'Packing slip preview';
  FSession := Session;
  FIndex := EnsureRange(InitialBox, 0, FSession.Count - 1);
  Caption := FTitle;
  Scaled := True;
  Position := poMainFormCenter;
  WorkArea := Screen.MonitorFromPoint(Mouse.CursorPos).WorkareaRect;
  Width := Min(Px(880), WorkArea.Width);
  Height := Min(Px(680), WorkArea.Height);
  Constraints.MinWidth := Min(Px(500), WorkArea.Width);
  Constraints.MinHeight := Min(Px(350), WorkArea.Height);

  Toolbar := TPanel.Create(Self);
  Toolbar.Parent := Self;
  Toolbar.Align := alTop;
  Toolbar.Height := Px(82);
  Toolbar.BevelOuter := bvNone;
  BoxLabel := TLabel.Create(Self);
  BoxLabel.Parent := Toolbar;
  BoxLabel.Caption := '&No.';
  BoxLabel.SetBounds(Px(264), Px(13), Px(28), Px(20));
  FBox := TEdit.Create(Self);
  FBox.Parent := Toolbar;
  FBox.MaxLength := 6;
  FBox.SetBounds(Px(298), Px(8), Px(57), Px(27));
  BoxLabel.FocusControl := FBox;
  FNavigation := [Button('&First', 8, 6, 55, 0, Navigate),
    Button('&Previous', 69, 6, 74, 1, Navigate),
    Button('&Next', 149, 6, 52, 2, Navigate),
    Button('&Last', 207, 6, 49, 3, Navigate),
    Button('&Go', 361, 6, 44, 4, Navigate)];
  FNavigation[4].Default := True;

  Button('Fit', 8, 44, 52, 0, Zoom);
  Button('Zoom out', 66, 44, 76, -1, Zoom);
  Button('Zoom in', 148, 44, 76, 1, Zoom);
  CloseButton := Button('Close', 230, 44, 64, 0, nil);
  CloseButton.Cancel := True;
  CloseButton.ModalResult := mrCancel;
  FPosition := TLabel.Create(Self);
  FPosition.Parent := Toolbar;
  FPosition.SetBounds(Px(307), Px(51), Px(140), Px(22));

  FStatus := TLabel.Create(Self);
  FStatus.Parent := Self;
  FStatus.Align := alBottom;
  FStatus.AutoSize := False;
  FStatus.ShowAccelChar := False;
  FStatus.WordWrap := True;
  FStatus.Height := Px(80);
  FViewer := TScrollBox.Create(Self);
  FViewer.Parent := Self;
  FViewer.Align := alClient;
  FViewer.Color := clBtnFace;
  FViewer.OnResize := ResizePreview;
  FImage := TImage.Create(Self);
  FImage.Parent := FViewer;
  FImage.Stretch := True;
  FImage.Visible := False;
  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 60;
  FTimer.OnTimer := Poll;
  OnShow := FirstShow;
  OnCloseQuery := CheckClose;
end;

constructor TSlipPreviewForm.CreateForApproval(const Session: TSlipPreviewSession; Approval: TSlipApproval);
const
  Titles: array[TSlipApproval] of string = ('Final labels - check before issuing',
    'Sample labels - check before publishing');
  Buttons: array[TSlipApproval] of string = ('Issue these labels...', 'Publish this setup...');
  Stocks: array[TSlipApproval] of string = ('Approved stock', 'Measured label');
begin
  CreateForSession(Session, 0);
  FNoun := 'Label';
  FTitle := Titles[Approval];
  FStockText := Stocks[Approval];
  FAccept := TButton.Create(Self);
  FAccept.Parent := FBox.Parent;
  FAccept.Caption := Buttons[Approval];
  FAccept.SetBounds(Px(470), Px(6), Px(150), Px(30));
  FAccept.ModalResult := mrOk;
  FAccept.Enabled := False;
  Constraints.MinWidth := Max(Constraints.MinWidth, Px(650));
end;

destructor TSlipPreviewForm.Destroy;
begin
  if FTimer <> nil then FTimer.Enabled := False;
  if FWorker <> nil then
  begin
    FWorker.WaitFor;
    FreeAndNil(FWorker);
  end;
  inherited;
end;

procedure TSlipPreviewForm.CheckClose(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := FWorker = nil;
end;

procedure TSlipPreviewForm.FirstShow(Sender: TObject);
begin
  StartBox(FIndex);
end;

procedure TSlipPreviewForm.StartBox(Index: Integer);
var
  Button: TButton;
begin
  if FWorker <> nil then Exit;
  FIndex := Index;
  Caption := FTitle;
  if FAccept <> nil then FAccept.Enabled := False;
  FBox.Text := IntToStr(Index + 1);
  FPosition.Caption := Format(FNoun + ' %.2d of %.2d', [Index + 1, FSession.Count]);
  for Button in FNavigation do Button.Enabled := False;
  FBox.Enabled := False;
  FImage.Visible := False;
  FImage.Picture.Assign(nil);
  FFailure := '';
  FStatus.Caption := FSession.Description + ' Loading...';
  FWorker := TThread.CreateAnonymousThread(
    procedure
    begin
      try
        FProof := FSession.RenderAt(Index);
      except
        on E: EFixedSlipError do FFailure := E.Message;
        on E: EDispatchDraftError do FFailure := E.Message;
        else FFailure := 'The packing slip proof could not be loaded.';
      end;
    end);
  FWorker.FreeOnTerminate := False;
  FTimer.Enabled := True;
  FWorker.Start;
end;

procedure TSlipPreviewForm.Poll(Sender: TObject);
begin
  if (FWorker = nil) or not FWorker.Finished then Exit;
  FTimer.Enabled := False;
  FreeAndNil(FWorker);
  FNavigation[0].Enabled := FIndex > 0;
  FNavigation[1].Enabled := FIndex > 0;
  FNavigation[2].Enabled := FIndex + 1 < FSession.Count;
  FNavigation[3].Enabled := FIndex + 1 < FSession.Count;
  FNavigation[4].Enabled := True;
  FBox.Enabled := True;
  if FAccept <> nil then FAccept.Enabled := FFailure = '';
  try
    if FFailure <> '' then
      FStatus.Caption := FSession.Description + sLineBreak + FFailure
    else
      ApplyProof;
  finally
    FProof := Default(TSlipProof);
  end;
end;

procedure TSlipPreviewForm.ApplyProof;
var
  Stream: TBytesStream;
  StockText: string;
begin
  Stream := nil;
  try
    try
      Stream := TBytesStream.Create(FProof.BitmapBytes);
      FImage.Picture.Bitmap.LoadFromStream(Stream);
      FAspect := FProof.Stock.WidthUm / FProof.Stock.HeightUm;
      UpdateImage;
      FImage.Visible := True;
      StockText := 'Provisional stock';
      if FAccept <> nil then StockText := FStockText;
      if FProof.Historical then StockText := 'Recorded stock';
      if not FProof.Stock.Qualified then StockText := StockText + ' (unqualified)';
      FStatus.Caption := FSession.Description + sLineBreak +
        Format('%s %.3f x %.3f mm | %d x %d dots', [StockText,
          FProof.Stock.WidthUm / 1000.0, FProof.Stock.HeightUm / 1000.0,
          FProof.Scene.Geometry.PhysicalWidthDots, FProof.Scene.Geometry.PhysicalHeightDots]);
      Caption := FTitle + ' - ' + FProof.LabelName;
    except
      FImage.Visible := False;
      FStatus.Caption := FSession.Description + sLineBreak + 'The bitmap could not be displayed.';
    end;
  finally
    Stream.Free;
  end;
end;

procedure TSlipPreviewForm.Navigate(Sender: TObject);
var
  Index: Integer;
begin
  case TButton(Sender).Tag of
    0: Index := 0;
    1: Index := FIndex - 1;
    2: Index := FIndex + 1;
    3: Index := FSession.Count - 1;
  else
    if not TryStrToInt(Trim(FBox.Text), Index) or (Index < 1) or (Index > FSession.Count) then
    begin
      FStatus.Caption := FSession.Description + sLineBreak + Format('Enter a number from 1 to %d.', [FSession.Count]);
      FBox.SetFocus;
      Exit;
    end;
    Dec(Index);
  end;
  StartBox(Index);
end;

procedure TSlipPreviewForm.Zoom(Sender: TObject);
begin
  if TButton(Sender).Tag = 0 then FZoom := 0
  else FZoom := EnsureRange(FZoom + TButton(Sender).Tag, -3, 5);
  UpdateImage;
end;

procedure TSlipPreviewForm.ResizePreview(Sender: TObject);
begin
  if FZoom = 0 then UpdateImage;
end;

procedure TSlipPreviewForm.UpdateImage;
var
  AvailableWidth, AvailableHeight, W, H: Integer;
  Factor: Double;
begin
  if (FImage = nil) or (FAspect <= 0) then Exit;
  AvailableWidth := Max(1, FViewer.Width - Px(24) - GetSystemMetrics(SM_CXVSCROLL));
  AvailableHeight := Max(1, FViewer.Height - Px(24) - GetSystemMetrics(SM_CYHSCROLL));
  Factor := Power(1.25, FZoom);
  W := Max(1, Round(Min(AvailableWidth * 1.0, AvailableHeight * FAspect) * Factor));
  H := Max(1, Round(W / FAspect));
  FImage.SetBounds(Max(Px(8), (AvailableWidth - W) div 2),
    Max(Px(8), (AvailableHeight - H) div 2), W, H);
end;

end.

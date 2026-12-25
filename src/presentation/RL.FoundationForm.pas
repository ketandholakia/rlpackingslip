unit RL.FoundationForm;

interface

uses
  System.Classes,
  Vcl.ExtCtrls,
  Vcl.Forms,
  Vcl.StdCtrls,
  RL.DatabaseStartupStatus;

type
  TFoundationForm = class(TForm)
  private
    FStatusLabel: TLabel;
    FTimer: TTimer;
    FCheck: IDatabaseStartupStatus;
    procedure RefreshDatabaseStatus(Sender: TObject);
    procedure CloseQueryHandler(Sender: TObject; var CanClose: Boolean);
  public
    constructor Create(AOwner: TComponent); override;
    procedure ShowDatabaseStatus(Status: TDatabaseStartupStatus);
    procedure WatchDatabaseCheck(const Check: IDatabaseStartupStatus);
  end;

implementation

constructor TFoundationForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  // CreateNew, unlike Create, does not give the main window its taskbar button.
  ShowInTaskBar := True;
  Caption := 'Radhe Labels';
  ClientWidth := 540;
  ClientHeight := 180;
  Position := poScreenCenter;

  FStatusLabel := TLabel.Create(Self);
  FStatusLabel.Parent := Self;
  FStatusLabel.SetBounds(24, 24, 492, 80);
  FStatusLabel.AutoSize := False;
  FStatusLabel.WordWrap := True;
  ShowDatabaseStatus(dsNotRequested);

  FTimer := TTimer.Create(Self);
  FTimer.Enabled := False;
  FTimer.Interval := 250;
  FTimer.OnTimer := RefreshDatabaseStatus;
  OnCloseQuery := CloseQueryHandler;
end;

procedure TFoundationForm.ShowDatabaseStatus(Status: TDatabaseStartupStatus);
begin
  case Status of
    dsNotRequested: FStatusLabel.Caption := 'Database setup is pending.';
    dsChecking: FStatusLabel.Caption := 'Checking the database connection...';
    dsVerified: FStatusLabel.Caption := 'Database identity and schema verified.';
    dsFailed: FStatusLabel.Caption := 'Database verification failed. Check the approved profile and credentials.';
  end;
end;

procedure TFoundationForm.WatchDatabaseCheck(const Check: IDatabaseStartupStatus);
begin
  FCheck := Check;
  ShowDatabaseStatus(dsChecking);
  FTimer.Enabled := True;
end;

procedure TFoundationForm.CloseQueryHandler(Sender: TObject; var CanClose: Boolean);
begin
  CanClose := (FCheck = nil) or (FCheck.Status <> dsChecking);
  if not CanClose then
    FStatusLabel.Caption :=
      'Database verification is still running; the window will close when it settles safely.';
end;

procedure TFoundationForm.RefreshDatabaseStatus(Sender: TObject);
var
  CurrentStatus: TDatabaseStartupStatus;
begin
  CurrentStatus := FCheck.Status;
  if CurrentStatus = dsChecking then
    Exit;
  FTimer.Enabled := False;
  FCheck := nil;
  ShowDatabaseStatus(CurrentStatus);
end;

end.

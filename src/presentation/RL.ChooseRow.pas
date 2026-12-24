unit RL.ChooseRow;

interface

// Shows a list and returns the chosen index, or -1.
function ChooseRow(const Title: string; const Rows: TArray<string>): Integer;

implementation

uses
  Winapi.Windows, System.SysUtils, System.UITypes, Vcl.Controls, Vcl.Dialogs, Vcl.ExtCtrls, Vcl.Forms, Vcl.StdCtrls;

function ChooseRow(const Title: string; const Rows: TArray<string>): Integer;
var
  Dialog: TForm;
  List: TListBox;
  Buttons: TPanel;
  Accept, Cancel: TButton;
  Row: string;

  function Px(Value: Integer): Integer;
  begin
    Result := MulDiv(Value, Dialog.CurrentPPI, 96);
  end;

begin
  Result := -1;
  if Length(Rows) = 0 then
  begin
    MessageDlg('No matching active records. Refine the search.', mtInformation, [mbOK], 0);
    Exit;
  end;
  Dialog := TForm.CreateNew(nil);
  try
    Dialog.Caption := Title;
    Dialog.Position := poMainFormCenter;
    Dialog.Width := Px(640);
    Dialog.Height := Px(420);
    Dialog.BorderStyle := bsSizeable;
    List := TListBox.Create(Dialog);
    List.Parent := Dialog;
    List.Align := alClient;
    for Row in Rows do
      List.Items.Add(StringReplace(AdjustLineBreaks(Row), sLineBreak, ', ', [rfReplaceAll]));
    List.ItemIndex := 0;
    Buttons := TPanel.Create(Dialog);
    Buttons.Parent := Dialog;
    Buttons.Align := alBottom;
    Buttons.Height := Px(44);
    Accept := TButton.Create(Dialog);
    Accept.Parent := Buttons;
    Accept.SetBounds(Px(12), Px(8), Px(100), Px(28));
    Accept.Caption := 'Choose';
    Accept.ModalResult := mrOk;
    Accept.Default := True;
    Cancel := TButton.Create(Dialog);
    Cancel.Parent := Buttons;
    Cancel.SetBounds(Px(122), Px(8), Px(100), Px(28));
    Cancel.Caption := 'Cancel';
    Cancel.ModalResult := mrCancel;
    Cancel.Cancel := True;
    if Dialog.ShowModal = mrOk then
      Result := List.ItemIndex;
  finally
    Dialog.Free;
  end;
end;

end.

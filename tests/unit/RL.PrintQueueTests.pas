unit RL.PrintQueueTests;

interface

uses
  DUnitX.TestFramework, RL.PrintQueue;

type
  [TestFixture]
  TPrintQueueTests = class
  private
    R: TPrintSelection;
    procedure Reject(const Rows: array of TPrintSelection; Confirmed, Replacement: Boolean; const Reason: string);
  public
    [Setup] procedure Init;
    [Test] procedure OneByDefault;
    [Test] procedure ExplicitCopies;
    [Test] procedure Empty;
    [Test] procedure Duplicate;
    [Test] procedure ZeroID;
    [Test] procedure NegativeCopies;
    [Test] procedure ExcessCopies;
    [Test] procedure Unconfirmed;
    [Test] procedure MissingLink;
    [Test] procedure UnexpectedLink;
    [Test] procedure BlankReason;
    [Test] procedure Replacement;
    [Test] procedure ExpandedLimit;
  end;

implementation

procedure TPrintQueueTests.Init;
begin
  R := TPrintSelection.Original(1);
end;

procedure TPrintQueueTests.Reject(const Rows: array of TPrintSelection;
  Confirmed, Replacement: Boolean; const Reason: string);
begin
  try
    ValidatePrintSelection(Rows,Confirmed,Replacement,Reason);
  except
    on E: EPrintSelection do
    begin
      Assert.IsTrue(E.Message <> '');
      Exit;
    end;
  end;
  Assert.Fail('Unexpectedly accepted selection.');
end;

procedure TPrintQueueTests.OneByDefault;
begin
  Assert.AreEqual(1, ValidatePrintSelection([R],False,False,''));
end;

procedure TPrintQueueTests.ExplicitCopies;
begin
  Assert.AreEqual(101, ValidatePrintSelection([R,TPrintSelection.Original(2,100)],True,False,''));
end;

procedure TPrintQueueTests.Empty;
begin
  Reject([],False,False,'');
end;

procedure TPrintQueueTests.Duplicate;
begin
  Reject([R,R],False,False,'');
end;

procedure TPrintQueueTests.ZeroID;
begin
  R.LabelID := 0;
  Reject([R],False,False,'');
end;

procedure TPrintQueueTests.NegativeCopies;
begin
  R.Copies := -1;
  Reject([R],True,False,'');
end;

procedure TPrintQueueTests.ExcessCopies;
begin
  R.Copies := High(Integer);
  Reject([R],True,False,'');
end;

procedure TPrintQueueTests.Unconfirmed;
begin
  R.Copies := 2;
  Reject([R],False,False,'');
end;

procedure TPrintQueueTests.MissingLink;
begin
  Reject([R],True,True,'waste');
end;

procedure TPrintQueueTests.UnexpectedLink;
begin
  R.PriorID := 7;
  Reject([R],True,False,'');
end;

procedure TPrintQueueTests.BlankReason;
begin
  R.PriorID := 7;
  Reject([R],True,True,'   ');
end;

procedure TPrintQueueTests.Replacement;
begin
  R.PriorID := 7;
  Assert.AreEqual(1,ValidatePrintSelection([R],True,True,'waste'));
end;

procedure TPrintQueueTests.ExpandedLimit;
var
  Rows: array[0..100] of TPrintSelection;
  I: Integer;
begin
  for I := 0 to High(Rows) do Rows[I] := TPrintSelection.Original(I+1,100);
  Assert.AreEqual(10000,ValidatePrintSelection(Slice(Rows,100),True,False,''));
  Reject(Rows,True,False,'');
end;

end.

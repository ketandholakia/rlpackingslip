unit RL.IssuedLabelCatalogTests;
interface
uses System.SysUtils, DUnitX.TestFramework, RL.IssuedLabelCatalog;
type
 [TestFixture] TIssuedLabelCatalogTests = class
 private
   U: TGUID;
   Rows: TArray<TIssuedLabelRow>;
   procedure Reject;
 public
   [Setup] procedure Setup;
   [Test] procedure ValidIssuedCatalog;
   [Test] procedure OriginalProduct;
   [Test] procedure ItemAssociation;
   [Test] procedure SameProductDistinctItems;
   [Test] procedure SameDisplayedNumber;
   [Test] procedure DifferentProductIdentities;
   [Test] procedure HistoricalClosed;
   [Test] procedure HistoricalCancelled;
   [Test] procedure MissingProduct;
   [Test] procedure MissingBox;
   [Test] procedure MissingIssue;
   [Test] procedure MissingLabel;
   [Test] procedure ForeignDispatch;
   [Test] procedure DuplicateLabel;
   [Test] procedure DuplicateBox;
   [Test] procedure DraftExcluded;
   [Test] procedure CancelledNotPrintable;
   [Test] procedure EmptyCatalog;
   [Test] procedure DeterministicOrder;
   [Test] procedure DuplicateLineDifferentItem;
   [Test] procedure ChangedRevision;
   [Test] procedure ChangedTemplate;
   [Test] procedure ChangedProfile;
   [Test] procedure InvalidBoxTotal;
   [Test] procedure EmptyDispatchUUID;
 end;
implementation
procedure TIssuedLabelCatalogTests.Setup;
var I: Integer;
begin
 U:=StringToGUID('{12345678-1234-4234-8234-123456789012}');
 SetLength(Rows,2);
 for I:=0 to 1 do begin
  Rows[I]:=Default(TIssuedLabelRow);
  Rows[I].DispatchUUID:=U; Rows[I].DispatchID:=10; Rows[I].ItemID:=20+I;
  Rows[I].ProductID:=30+I; Rows[I].BoxID:=40+I; Rows[I].LabelID:=50+I;
  Rows[I].IssueID:=60; Rows[I].TemplateVersionID:=1; Rows[I].ProfileID:=1;
  Rows[I].Revision:=1; Rows[I].ProfileRevision:=1; Rows[I].LineNumber:=I+1;
  Rows[I].BoxNumber:=1; Rows[I].BoxTotal:=1; Rows[I].DispatchNumber:='D1';
  Rows[I].State:='ISSUED';
 end;
end;
procedure TIssuedLabelCatalogTests.Reject;
begin
 Assert.WillRaise(procedure begin ValidateIssuedCatalog(U,Rows); end,EIssuedCatalog);
end;
procedure TIssuedLabelCatalogTests.ValidIssuedCatalog;
begin
 ValidateIssuedCatalog(U,Rows); Assert.AreEqual(2,Integer(Length(Rows)));
end;
procedure TIssuedLabelCatalogTests.OriginalProduct;
begin
 Rows[0].BoxTotal:=2; Rows[1].ItemID:=Rows[0].ItemID; Rows[1].LineNumber:=1; Rows[1].BoxNumber:=2; Rows[1].BoxTotal:=2; Reject;
end;
procedure TIssuedLabelCatalogTests.ItemAssociation;
begin
 Rows[0].BoxTotal:=2; Rows[1].ItemID:=Rows[0].ItemID; Rows[1].ProductID:=Rows[0].ProductID; Rows[1].LineNumber:=1; Rows[1].BoxNumber:=2; Rows[1].BoxTotal:=2; ValidateIssuedCatalog(U,Rows); Assert.AreEqual(Int64(20),Rows[1].ItemID);
end;
procedure TIssuedLabelCatalogTests.SameProductDistinctItems;
begin
 Rows[1].ProductID:=Rows[0].ProductID; ValidateIssuedCatalog(U,Rows); Assert.AreNotEqual(Rows[0].ItemID,Rows[1].ItemID);
end;
procedure TIssuedLabelCatalogTests.SameDisplayedNumber;
begin
 ValidateIssuedCatalog(U,Rows); Assert.AreEqual(1,Rows[1].BoxNumber);
end;
procedure TIssuedLabelCatalogTests.DifferentProductIdentities;
begin
 ValidateIssuedCatalog(U,Rows); Assert.AreNotEqual(Rows[0].ProductID,Rows[1].ProductID);
end;
procedure TIssuedLabelCatalogTests.HistoricalClosed;
begin
 Rows[0].State:='CLOSED'; Rows[1].State:='CLOSED'; Rows[0].PrintEligible:=False; Rows[1].PrintEligible:=False; ValidateIssuedCatalog(U,Rows); Assert.IsFalse(Rows[0].PrintEligible);
end;
procedure TIssuedLabelCatalogTests.HistoricalCancelled;
begin
 Rows[0].State:='CANCELLED'; Rows[1].State:='CANCELLED'; ValidateIssuedCatalog(U,Rows); Assert.IsFalse(Rows[0].PrintEligible);
end;
procedure TIssuedLabelCatalogTests.MissingProduct;
begin
 Rows[0].ProductID:=0; Reject;
end;
procedure TIssuedLabelCatalogTests.MissingBox;
begin
 Rows[0].BoxID:=0; Reject;
end;
procedure TIssuedLabelCatalogTests.MissingIssue;
begin
 Rows[0].IssueID:=0; Reject;
end;
procedure TIssuedLabelCatalogTests.MissingLabel;
begin
 Rows[0].LabelID:=0; Reject;
end;
procedure TIssuedLabelCatalogTests.ForeignDispatch;
begin
 Rows[1].DispatchUUID:=TGUID.Empty; Reject;
end;
procedure TIssuedLabelCatalogTests.DuplicateLabel;
begin
 Rows[1].LabelID:=Rows[0].LabelID; Reject;
end;
procedure TIssuedLabelCatalogTests.DuplicateBox;
begin
 Rows[1].BoxID:=Rows[0].BoxID; Reject;
end;
procedure TIssuedLabelCatalogTests.DraftExcluded;
begin
 Rows[0].State:='DRAFT'; Reject;
end;
procedure TIssuedLabelCatalogTests.CancelledNotPrintable;
begin
 Rows[0].State:='CANCELLED'; Rows[0].PrintEligible:=True; Reject;
end;
procedure TIssuedLabelCatalogTests.EmptyCatalog;
begin
 SetLength(Rows,0); ValidateIssuedCatalog(U,Rows); Assert.AreEqual(0,Integer(Length(Rows)));
end;
procedure TIssuedLabelCatalogTests.DeterministicOrder;
begin
 Rows[0].LineNumber:=2; Rows[1].LineNumber:=1; Reject;
end;
procedure TIssuedLabelCatalogTests.DuplicateLineDifferentItem;
begin
 Rows[1].LineNumber:=1; Reject;
end;
procedure TIssuedLabelCatalogTests.ChangedRevision;
begin
 Rows[1].Revision:=2; Reject;
end;
procedure TIssuedLabelCatalogTests.ChangedTemplate;
begin
 Rows[1].TemplateVersionID:=2; Reject;
end;
procedure TIssuedLabelCatalogTests.ChangedProfile;
begin
 Rows[1].ProfileRevision:=2; Reject;
end;
procedure TIssuedLabelCatalogTests.InvalidBoxTotal;
begin
 Rows[0].BoxTotal:=0; Reject;
end;
procedure TIssuedLabelCatalogTests.EmptyDispatchUUID;
begin
 U:=TGUID.Empty; Reject;
end;
end.

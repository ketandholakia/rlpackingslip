unit RL.PrintProofValidation;
interface
uses RL.PrintRequestTypes, RL.IssuedLabelCatalog, RL.DispatchWorkflow;
type
 TStoredPrintProofValidator=class(TInterfacedObject,IPrintProofValidator)
 public
  procedure Validate(const Row:TIssuedLabelRow; const Proof:TIssuedSlipSnapshot;
   const Binding:TPrintBinding; var Summary:TPrintSummary; Index:Integer);
 end;
implementation
uses System.SysUtils, RL.FixedSlipModel, RL.SlipRender;
procedure TStoredPrintProofValidator.Validate(const Row:TIssuedLabelRow;
 const Proof:TIssuedSlipSnapshot; const Binding:TPrintBinding; var Summary:TPrintSummary; Index:Integer);
var Fields:TSlipFields; Stock:TSlipStock; Historical:TSlipProof; Header:string; I:Integer;
begin
 PrintRequire((Index>=0) and (Index<Length(Summary.Labels)),poValidationFailed);
 PrintRequire((Length(Proof.ProofBytes)>0) and (Proof.FieldsJSON<>''),poMissingImmutableProof);
 PrintRequire((Proof.LabelID=Row.LabelID) and (Proof.TemplateVersionID=Row.TemplateVersionID) and
  (Proof.ProfileID=Row.ProfileID) and (Proof.ProfileRevision=Row.ProfileRevision),poValidationFailed);
 PrintRequire(SHA256UTF8(Proof.FieldsJSON)=Proof.FieldsSHA256,poValidationFailed);
 PrintRequire(IsSHA256(Proof.ProofSHA256) and (SHA256Bytes(Proof.ProofBytes)=Proof.ProofSHA256),poInvalidBitmap);
 try Fields:=ReadSlipFields(Proof.FieldsJSON,True); Stock:=ReadSlipStock(Proof.StockJSON);
 except on E:Exception do raise EPrintRequest.Create(poIncompatibleStock); end;
 PrintRequire((Fields.LabelID=Row.LabelID) and (Fields.TemplateVersionID=Row.TemplateVersionID) and
  (Fields.BoxNumber=Row.BoxNumber) and (Fields.BoxTotal=Row.BoxTotal),poValidationFailed);
 PrintRequire((Stock.ProfileID=Row.ProfileID) and (Stock.Revision=Row.ProfileRevision),poIncompatibleStock);
 PrintRequire(Binding.Approved and Stock.Qualified,poUnqualifiedPrinterProfile);
 PrintRequire(Length(Proof.ProofBytes)=Binding.BitmapSize,poInvalidBitmap);
 PrintRequire(Length(Proof.ProofBytes)>=62,poInvalidBitmap);
 Header:=''; for I:=0 to 61 do Header:=Header+IntToHex(Proof.ProofBytes[I],2);
 PrintRequire(Header=Binding.BitmapHeader,poInvalidBitmap);
 try Historical:=ReadHistoricalSlipProof(Proof.TemplateJSON,Proof.StockJSON,Fields,Proof.ProofBytes,Proof.ProofSHA256);
 except on E:Exception do raise EPrintRequest.Create(poInvalidBitmap); end;
 if Index=0 then begin Summary.CustomerName:=Fields.CustomerName; Summary.PONumber:=Fields.PONumber;
  Summary.WidthUm:=Historical.Stock.WidthUm; Summary.HeightUm:=Historical.Stock.HeightUm; end
 else PrintRequire((Summary.CustomerName=Fields.CustomerName) and (Summary.PONumber=Fields.PONumber) and
  (Summary.WidthUm=Historical.Stock.WidthUm) and (Summary.HeightUm=Historical.Stock.HeightUm),poValidationFailed);
 Summary.Labels[Index].ProductName:=Fields.LabelName;
end;
end.

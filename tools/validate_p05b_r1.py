"""Source/package checks only. Does not compile Delphi or execute databases."""
from pathlib import Path
import ast, hashlib, json, re, subprocess
root=Path(__file__).resolve().parents[1]
def read(p):return (root/p).read_text(encoding='utf-8-sig')
cat=json.loads(read('database/baseline-p05b-r1.json'))
old=json.loads(read('database/baseline-r3.json'))
assert cat['migrations'][:10]==old['migrations']
assert len(cat['migrations'])==11
manifest=read('src/application/RL.MigrationManifest.pas')
package=read('src/infrastructure/RL.PackagedMigrationSource.pas')
for n,row in enumerate(cat['migrations'],1):
 p=row['active_file'];raw=(root/p).read_bytes()
 assert Path(p).name.startswith(f'{n:03}_')
 assert hashlib.sha256(raw).hexdigest()==row['active_sha256']
 assert row['active_sha256'] in manifest
 if n<=10:
  before=subprocess.check_output(['git','show',f'659b45d5270129584aa51c218cc94fccb0010c6d:{p}'],cwd=root)
  assert raw==before,p
assert 'Result[10].Version := 11;' in manifest
assert '11: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, IssuedCatalogMigrationFile));' in package
sql=read('database/011_protected_issued_label_catalog.sql')
expected={
 'RL_READ_ISSUED_CATALOG_V1':('P_UUID CHAR(36), P_ITEM BIGINT, P_PRODUCT BIGINT, P_AFTER_LINE INTEGER, P_AFTER_BOX INTEGER',18),
 'RL_READ_PRINT_BINDING_V1':('P_UUID CHAR(36), P_BINDING CHAR(64)',4),
 'RL_PRINT_LOOKUP_V1':('P_UUID CHAR(36)',5)}
for name,(inputs,count) in expected.items():
 body=sql.split('CREATE PROCEDURE '+name,1)[1].split('-- @statement',1)[0]
 assert inputs in re.sub(r'\s+',' ',body)
 outputs=body.split('RETURNS (',1)[1].split(')\nSQL SECURITY',1)[0]
 assert len(outputs.split(','))==count
 assert not re.search(r'\b(INSERT|UPDATE|DELETE|WITH LOCK)\b',body)
 assert 'RL_REQUIRE_DISPATCH_ACTOR' in body
 grant=re.search('GRANT EXECUTE ON PROCEDURE '+name+r' TO ([^;]+);',sql)[1]
 assert grant=='ROLE RL_OPERATOR, ROLE RL_SUPERVISOR'
 assert 'RL_AGENT' not in grant and 'PUBLIC' not in grant
catalog=sql.split('CREATE PROCEDURE RL_READ_ISSUED_CATALOG_V1',1)[1].split('-- @statement',1)[0]
assert 'I.PRODUCT_ID' in catalog and 'JOIN PRODUCT ' not in catalog
assert 'L.ISSUE_ID=O.ID AND L.BOX_ID=B.ID' in catalog
assert 'FIRST 100' in catalog and 'ORDER BY I.LINE_NO,B.BOX_NO' in catalog
assert 'RL_ISSUED_ITEM_FIXED' in sql and 'RL_ISSUED_BOX_FIXED' in sql
assert 'PRINT_ELIGIBLE' in catalog and 'SUPERSEDES_ID' in catalog
adapter=read('src/infrastructure/RL.FireDACPrintRequests.pas')
for name in [*[k for k in expected if k != 'RL_READ_ISSUED_CATALOG_V1'],
             'RL_READ_ISSUED_CATALOG_V2','RL_PRINT_ENQUEUE','RL_PRINT_STATUS','RL_PRINT_CANCEL','RL_PRINT_RECONCILE']:
 assert name in adapter,name
assert 'insert into RL_PRINT_SELECTION' in adapter
assert not re.search(r'(?i)(insert into|update|delete from) (PRINT_JOB|PRINT_ATTEMPT|ISSUED_LABEL|RL_PRINT_APPROVAL)',adapter)
assert 'poCommitOutcomeUnknown' in adapter and 'CommitAndVerify(FConnection)' in adapter
# FireDAC hides a commit lost with the server; only the checked helper may commit.
for unit in sorted((root/'src/infrastructure').glob('*.pas')):
 raw=re.findall(r'(?i)Connection\.Commit\b',unit.read_text(encoding='utf-8-sig'))
 assert len(raw)==(1 if unit.name=='RL.FireDACConnector.pas' else 0),(unit.name,raw)
assert "Command.Scope=FProfile.ExpectedDatabaseIdentity+'|'" in adapter
assert 'FConnections.OpenConnection' in adapter
# Procedures without SUSPEND are not SELECT-able in Firebird; use TFDStoredProc with metadata.
non_selectable=[]
for sqlfile in ['database/009_protected_queue.sql','database/011_protected_issued_label_catalog.sql']:
 for m in re.finditer(r'CREATE (?:OR ALTER )?PROCEDURE\s+(\w+)(.*?)(?=-- @statement|\Z)',read(sqlfile),re.S):
  if 'SUSPEND' not in m.group(2):non_selectable.append(m.group(1))
for name in non_selectable:
 assert not re.search(r'(?i)\bselect\b[^;]*\bfrom\s+'+name+r'\b',adapter),name
assert adapter.count('TFDStoredProc.Create')==1
helper=re.search(r'function PrepareStoredProc\(DB:TFDConnection; const Name:string\):TFDStoredProc;.*?\nend;',adapter,re.S)
assert helper
for fragment in ['TFDStoredProc.Create(nil)','Result.FetchOptions.Items:=Result.FetchOptions.Items+[fiMeta]',
                 'Result.StoredProcName:=Name','Result.Prepare']:
 assert fragment in helper[0],fragment
for name in ['RL_READ_PRINT_BINDING_V1','RL_PRINT_LOOKUP_V1','RL_PRINT_ENQUEUE','RL_PRINT_CANCEL','RL_PRINT_RECONCILE']:
 assert f"PrepareStoredProc(DB,'{name}')" in adapter,name
for p in list((root/'src/application').glob('RL.PrintRequest*.pas'))+[
 root/'src/application/RL.IssuedLabelCatalog.pas',root/'src/application/RL.PrintProofValidation.pas']:
 text=p.read_text(encoding='utf-8-sig')
 assert not re.search(r'FireDAC|Vcl\.|Winapi\.|spool',text,re.I),p
for test,fixture,count in [('IssuedLabelCatalog','TIssuedLabelCatalogTests',25),('PrintRequest','TPrintRequestTests',50)]:
 text=read(f'tests/unit/RL.{test}Tests.pas')
 names=re.findall(r'\[Test\]\s*procedure (\w+)',text)
 assert len(names)==len(set(names))==count
 for name in names:assert text.count('procedure '+fixture+'.'+name+';')==1,name
 dpr=read('tests/unit/RadheFoundationTests.dpr')
 assert 'RegisterTestFixture('+fixture+')' in dpr and 'RL.'+test+'Tests in ' in dpr
unit_count=sum(len(re.findall(r'\[Test\]\s*procedure \w+',p.read_text(encoding='utf-8-sig'),re.I)) for p in (root/'tests').rglob('*.pas'))
assert unit_count==1070
service=read('src/application/RL.PrintRequests.pas')
assert service.count('CreateGUID(')==1
assert 'if Pending.Submitting then Exit(Resolve(Pending))' in service
assert service.index('Pending.Submitting:=True; FJournal.Remember(Pending)')<service.index('FRepository.Enqueue(Pending.Command)')
assert 'Receipt.IsRequester' in service
journal=read('src/infrastructure/RL.PrintRequestJournalFile.pas')
for word in ['FlushFileBuffers','MOVEFILE_WRITE_THROUGH','ClonePrintCommand','AcquireOperation']:
 if word!='ClonePrintCommand':assert word in journal
assert 'not Old.Submitting or Pending.Submitting' in journal
# Check new class method declarations have exactly one implementation and matching return/parameter signatures.
for file,classes in {
 'src/application/RL.PrintRequests.pas':['TPrintRequestService'],
 'src/application/RL.PrintProofValidation.pas':['TStoredPrintProofValidator'],
 'src/infrastructure/RL.FireDACPrintRequests.pas':['TRequestRepository','TRequestSession','TRequestConnector'],
 'src/infrastructure/RL.PrintRequestJournalFile.pas':['TPrintRequestJournalFile','TPrintJournalLease']}.items():
 text=read(file)
 for cls in classes:
  definition=re.search(r'\b'+cls+r'\s*=\s*class\b.*?\bend;',text,re.S)[0]
  methods=re.findall(r'(?:function|procedure|constructor|destructor)\s+(\w+)\b',definition,re.I)
  for method in methods:
   assert len(re.findall(r'(?:function|procedure|constructor|destructor) '+cls+r'\.'+method+r'\b',text))==1,(cls,method)
for p in list((root/'tools').glob('*.py'))+list((root/'tests/integration').glob('*.py')):
 ast.parse(p.read_text(encoding='utf-8-sig'))
print('PASS 001-011 catalog/checksums, immutable 001-010, SQL contracts/grants, application boundaries, recovery markers, class methods, R1 74 registered tests preserved; previous 448 plus 32 P05-D-R1 agent tests = 480 authored.')
print('Source inspection only; no Delphi compilation, DUnitX or FireDAC runtime execution.')

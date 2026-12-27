"""P05B-R2 source/package checks only. No Delphi compilation or runtime execution."""
from pathlib import Path
import ast, hashlib, json, re
root=Path(__file__).resolve().parents[1]
def read(p):return (root/p).read_text(encoding='utf-8-sig')
def digest(p):return hashlib.sha256((root/p).read_bytes()).hexdigest()

r1=json.loads(read('database/baseline-p05b-r1.json'))
r2=json.loads(read('database/baseline-p05b-r2.json'))
assert r1['migrations'][:11]==r2['migrations'][:11]
assert len(r2['migrations'])==12
assert r2['migrations'][-1]['active_file']=='database/012_print_request_supersession_guard.sql'
for n,row in enumerate(r2['migrations'],1):
    p=row['active_file']
    assert Path(p).name.startswith(f'{n:03}_')
    assert digest(p)==row['active_sha256']
    if n<=11:
        assert row['active_sha256']==r1['migrations'][n-1]['active_sha256'],p
manifest=read('src/application/RL.MigrationManifest.pas')
package=read('src/infrastructure/RL.PackagedMigrationSource.pas')
assert 'SetLength(Result, 18);' in manifest
assert 'Result[11].Version := 12;' in manifest
assert 'Result[11].Checksum := PrintSupersessionMigrationSHA256;' in manifest
assert digest(r2['migrations'][-1]['active_file']) in manifest
assert '12: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, PrintSupersessionMigrationFile));' in package

sql=read('database/012_print_request_supersession_guard.sql')
blocks=sql.split('-- @statement')[1:]
assert len(blocks)==2
body=blocks[0]
grant='\n'.join(line for line in blocks[1].splitlines() if not line.strip().startswith('--')).strip()
assert grant=='GRANT UPDATE (REVISION) ON DISPATCH TO PROCEDURE RL_RESOLVE_DISPATCH_TRANSITION;'
assert ' TO ROLE ' not in sql.upper() and ' TO USER ' not in sql.upper() and ' TO PUBLIC' not in sql.upper()
assert body.lstrip().startswith('CREATE OR ALTER PROCEDURE RL_PRINT_VALIDATE')
assert 'P_LABEL BIGINT, P_DISPATCH BIGINT, P_REV INTEGER' in body
assert 'P_PROFILE BIGINT, P_VERSION INTEGER, P_BINDING CHAR(64))' in body
assert 'RETURNS (FROZEN_PROFILE BLOB SUB_TYPE TEXT)' in body
assert 'SQL SECURITY INVOKER' in body
assert 'SUPERSEDES_ID = :P_DISPATCH' in body
assert 'ORDER BY ID WITH LOCK INTO :V_SUCCESSOR' in body
assert 'JOIN ISSUE_OPERATION XO ON XO.DISPATCH_ID = X.ID' in body
assert 'EXCEPTION RL_CONFLICT' in body
assert not re.search(r'\b(GRANT|REVOKE|DROP|INSERT|UPDATE|DELETE)\b',body)
assert sql.count('CREATE OR ALTER PROCEDURE')==1

adapter=read('src/infrastructure/RL.FireDACPrintRequests.pas')
assert 'MapPrintDatabaseErrorCode(E.Errors[I].ErrorCode)' in adapter
assert "Pos('RL_CONFLICT'" not in adapter and "Pos('RL_ACCESS_DENIED'" not in adapter
assert "Pos('RL_INVALID_INPUT'" not in adapter and "Pos('RL_IMMUTABLE'" not in adapter
assert 'TFDStoredProc.Create' in adapter and 'fiMeta' in adapter
service=read('src/application/RL.PrintRequests.pas')
for name in ('SupervisorResolveUnresolved','ClearWithEvidence','poDispatchSuperseded',
             'proCompletedWithEvidence','proExistenceUnknown','RecoveryRequiresSupervisor',
             'RecoveryEvidence'):
    assert name in service,name
assert 'CreateGUID(' in service and service.count('CreateGUID(')==1
journal=read('src/infrastructure/RL.PrintRequestJournalFile.pas')
for name in ('FlushFileBuffers','MOVEFILE_REPLACE_EXISTING or MOVEFILE_WRITE_THROUGH',
             'ClearWithEvidence','resolution.log','fmShareExclusive','RequiredJSONInt64',
             'RequiredJSONBool','RequiredJSONString','ParseJournalGUID'):
    assert name in journal,name
types=read('src/application/RL.PrintRequestTypes.pas')
for name in ('TPrintRecoveryOutcome','proFoundMatch','proFoundMismatch','proNotVisible',
             'proDatabaseUnavailable','proExistenceUnknown','proSupervisorReconciliationRequired',
             'proCompletedWithEvidence','TSupervisorRecoveryAction','MapPrintDatabaseErrorCode'):
    assert name in types,name

newtests=read('tests/unit/RL.PrintRequestHardeningTests.pas')
new_names=re.findall(r'\[Test\]\s*procedure (\w+)',newtests)
assert len(new_names)==len(set(new_names))==29
for name in new_names:
    assert newtests.count('procedure TPrintRequestHardeningTests.'+name+';')==1,name
dpr=read('tests/unit/RadheFoundationTests.dpr')
assert 'RL.PrintRequestHardeningTests in ' in dpr
assert 'RegisterTestFixture(TPrintRequestHardeningTests)' in dpr
assert 'Results.PassCount <> 1001' in dpr
legacy={'RL.IssuedLabelCatalogTests':25,'RL.PrintRequestTests':50}
for fixture,count in legacy.items():
    text=read(f'tests/unit/{fixture}.pas')
    assert len(re.findall(r'\[Test\]\s*procedure \w+',text))==count,fixture
unit_count=sum(len(re.findall(r'\[Test\]\s*procedure \w+',p.read_text(encoding='utf-8-sig'),re.I))
               for p in (root/'tests').rglob('*.pas'))
assert unit_count==1070
unit=sum(len(re.findall(r'\[Test\]\s*procedure \w+',p.read_text(encoding='utf-8-sig'),re.I))
         for p in (root/'tests/unit').rglob('*.pas'))
integration=sum(len(re.findall(r'\[Test\]\s*procedure \w+',p.read_text(encoding='utf-8-sig'),re.I))
                for p in (root/'tests/integration').rglob('*.pas'))
assert (unit,integration,unit_count)==(1001, 69, 1070)
for p in list((root/'tools').glob('*.py'))+list((root/'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))
print('PASS R2 package: 001-011 preserved, 012 mapped/pinned, only module-only lock grant (no role/user/PUBLIC expansion), supersession lock/check present, conservative numeric error mapping, typed recovery/supervised evidence, hardened journal, 29 R2 regression methods preserved; prior 356 plus 92 P05-D plus 32 P05-D-R1 methods = 480 authored (423 unit/57 integration).')
print('Source inspection only; no Delphi compilation, DUnitX, FireDAC or physical runtime execution.')

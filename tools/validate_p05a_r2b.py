"""Static activation, adapter wiring and test inventory. Does not compile Delphi."""
from pathlib import Path
import ast
import hashlib
import json
import re
import subprocess

catalog=json.loads(Path('database/baseline-active.json').read_text())
manifest=Path('src/application/RL.MigrationManifest.pas').read_text()
for row in catalog['migrations']:
    p=Path(row['active_file'])
    assert hashlib.sha256(p.read_bytes()).hexdigest()==row['active_sha256']
    assert row['active_sha256'] in manifest
    if row['correction_authorized']:
        assert p.read_bytes()==Path(row['candidate_file']).read_bytes()
    elif p.name[:3] in ('001','004','006','007','008'):
        assert p.read_bytes()==subprocess.check_output(['git','show',catalog['baseline_commit']+':'+p.as_posix()])
for name,h in catalog['stage_sources'].items():
    assert hashlib.sha256(Path(name).read_bytes()).hexdigest()==h
    assert h in manifest
stage=Path('src/application/RL.StagedMigrations.pas').read_text()
runner=Path('src/application/RL.MigrationRunner.pas').read_text()
adapter=Path('src/infrastructure/RL.FireDACMigrationTarget.pas').read_text()
connector=Path('src/infrastructure/RL.FireDACConnector.pas').read_text()
assert 'CommitBoundary' in stage and 'VerifyBackfill' in stage
assert stage.index('Session.VerifyBackfill;')<stage.index('Session.RecordVersion(')
assert 'EStageCommitUncertain' in runner and 'HashBytes(Backfill)' in runner
assert "MON$SHUTDOWN_MODE" in adapter and 'FBackupHold = nil' in adapter
assert 'not FCreatedObjects.Contains(\'TABLE:RL_MIGRATION_STAGE\')' in adapter
assert 'ReadMigrationStage(Connection, Length(Result), AllowIncompleteStage)' in connector
assert 'DecodeMigrationStage(' in connector and 'CheckMigrationStage(' in connector
assert 'RowsAffected <> 1' in adapter and 'VerifyCreatedObjects;' in adapter
assert "Entry.Sql <> 'UPDATE DISPATCH_ITEM SET LINE_UUID = UPPER(UUID_TO_CHAR(GEN_UUID())) WHERE LINE_UUID IS NULL'" in Path('src/application/RL.PackagedMigrationSql.pas').read_text()
unit=Path('tests/unit/RL.StagedMigrationTests.pas').read_text()
names=re.findall(r'\[Test\] procedure (\w+);',unit)
assert len(names)==16
for name in names:
    assert unit.count('procedure TStagedMigrationTests.'+name+';')==1
test_runner=Path('tests/unit/RadheFoundationTests.dpr').read_text()
assert 'RegisterTestFixture(TStagedMigrationTests)' in test_runner
for p in list(Path('src').rglob('*.dpr'))+list(Path('tests').rglob('*.dpr')):
    text=p.read_text()
    for ref in re.findall(r" in '([^']+\.pas)'",text):
        assert (p.parent/ref.replace('\\','/')).is_file(),(p,ref)
    if 'RL.MigrationManifest in' in text:
        assert 'RL.StagedMigrations in' in text,p
native=Path('tests/integration/qualify_p05a_r2b.py').read_text()
ast.parse(native)
assert 'database/candidate-r2/' not in native and 'DIAGNOSTIC_ONLY' not in native
assert "row['active_file']" in native and 'inspect_stage' in native
print('Promoted hashes, protected bytes, stage source pins, adapter wiring and 16 registered stage tests verified.')
print('P05-A inventory 49 retained + 16 stage tests + 2 parser regressions = 67 authored, unexecuted.')
print('Native and Delphi contracts reviewed structurally. Runtime equivalence is unexecuted.')

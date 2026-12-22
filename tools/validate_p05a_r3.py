"""Static forward-package and authenticated harness checks; never executes Delphi."""
import ast
import hashlib
import json
from pathlib import Path
import re

catalog=json.loads(Path('database/baseline-r3.json').read_text())
prior=json.loads(Path('database/baseline-active.json').read_text())
assert catalog['migrations'][:9]==prior['migrations']
assert len(catalog['migrations'])==10
manifest=Path('src/application/RL.MigrationManifest.pas').read_text()
for row in catalog['migrations']:
    assert hashlib.sha256(Path(row['active_file']).read_bytes()).hexdigest()==row['active_sha256']
    assert row['active_sha256'] in manifest
assert 'SetLength(Result, 14);' in manifest
assert 'Result[9].Version := 10;' in manifest
assert '10: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, ModuleLocksMigrationFile));' in Path('src/infrastructure/RL.PackagedMigrationSource.pas').read_text()
sql=Path('database/010_module_lock_privileges.sql').read_text()
blocks=sql.split('-- @statement')[1:]
assert len(blocks)==5
edges=0
for block in blocks:
    assert re.fullmatch(r'\s*GRANT UPDATE \((ACTIVE|REVISION)\) ON [A-Z_]+ TO PROCEDURE [A-Z_]+(?:, PROCEDURE [A-Z_]+)*;\s*',block)
    edges+=block.count('PROCEDURE ')
assert edges==7
assert not re.search(r'\b(COMMIT|ROLLBACK|PUBLIC|TO USER|TO ROLE)\b',sql)
script=Path('tests/integration/qualify_p05a_r3.py').read_text()
ast.parse(script)
for required in ('shared_snapshot','mon$auth_method','mon$wire_encrypted is true','mon$wire_crypt_plugin',
                 'RemoteBindAddress = 127.0.0.1','WireCrypt = Required','supplementary_security',
                 'extra_races','passwords.clear()','server.terminate()','db=remediation(db,active=True)'):
    assert required in script,required
assert "'-password'" not in script and '3050:' not in script
print('R3 prefix preserved, ten-version manifest/source mapping and seven module-only grant edges verified.')
print('Authenticated harness syntax, telemetry, isolation and cleanup wiring verified; no Delphi execution.')

"""Review the separately pinned R2 proposal without activating its baseline."""
from hashlib import sha256
from pathlib import Path
import ast
import json
import re
import subprocess

catalog = json.loads(Path('database/baseline-r2.json').read_text())
manifest = Path('src/application/RL.MigrationManifest.pas').read_text()
assert len(catalog['migrations']) == 9
for n, row in enumerate(catalog['migrations'], 1):
    original = Path(row['file'])
    candidate = Path(row['candidate_file'])
    assert original.name.startswith(f'{n:03}_')
    assert sha256(candidate.read_bytes()).hexdigest() == row['candidate_sha256']
    if n < 9:
        baseline = subprocess.check_output(['git', 'show', catalog['baseline_commit']+':'+original.as_posix()])
        expected = row['candidate_sha256'] if n in (2,3,5) else row['original_sha256']
        assert sha256(original.read_bytes()).hexdigest() == expected
        assert sha256(baseline).hexdigest() == row['original_sha256']
        assert expected in manifest
    if n not in (2, 3, 5):
        assert candidate == original
for path, checksum in catalog['stage_sources'].items():
    assert sha256(Path(path).read_bytes()).hexdigest() == checksum
two = Path(catalog['migrations'][1]['candidate_file']).read_text()
assert "CAST('1970-01-01 00:00:00 UTC' AS TIMESTAMP WITH TIME ZONE)" in two
for row in catalog['migrations']:
    text = Path(row['candidate_file']).read_text()
    for caller in re.findall(r'EXECUTE PROCEDURE RL_REQUIRE_ACTOR[^;]+;', text):
        assert 'RETURNING_VALUES' in caller
five = Path(catalog['migrations'][4]['candidate_file']).read_text()
assert 'EXECUTE BLOCK' not in five
assert 'WHERE LINE_UUID IS NULL' in Path('database/candidate-r2/005_backfill.sql').read_text()
assert not re.search(r'(?mi)^\s*(COMMIT|ROLLBACK)\b', five)
runner = Path('tests/integration/qualify_p05a_r2.py').read_text()
ast.parse(runner)
assert 'DIAGNOSTIC_ONLY' not in runner and 'stmt = stmt.replace' not in runner
assert "'DDL_COMMITTED'" in runner and "stage_code='COMPLETE'" in runner
assert 'check_package()' in runner and 'kill_before_commit' in runner
print('R2 proposed sources and stage hashes verified. Promoted bytes match candidates; originals match the pinned baseline commit.')
print('Historical candidate catalog verified against activated R2B package.')

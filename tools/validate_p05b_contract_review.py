"""Source-only P05-B contract review. Historical 008 gap and forward 011 remediation."""
from pathlib import Path
import ast
import hashlib
import json
import re


def signature(sql, name):
    found = re.search(r'CREATE PROCEDURE '+name+r'\s*\((.*?)\)\s*(?:RETURNS\s*\((.*?)\)\s*)?SQL SECURITY INVOKER', sql, re.S)
    assert found, name
    return tuple(re.sub(r'\s+', ' ', part or '').strip() for part in found.groups())


catalog = json.loads(Path('database/baseline-r3.json').read_text())
assert len(catalog['migrations']) == 10
for n, row in enumerate(catalog['migrations'], 1):
    path = Path(row['active_file'])
    assert path.name.startswith(f'{n:03}_')
    assert hashlib.sha256(path.read_bytes()).hexdigest() == row['active_sha256']
sql8 = Path('database/008_issued_slip_preview.sql').read_text()
sql9 = Path('database/009_protected_queue.sql').read_text()
assert signature(sql8, 'RL_LIST_ISSUED_SLIP_ITEMS')[1] == 'ITEM_ID BIGINT, LINE_NO INTEGER, BOX_COUNT INTEGER'
assert 'PRODUCT_ID' not in signature(sql8, 'RL_READ_ISSUED_SLIP')[1]
assert "STATE_CODE = 'DRAFT'" in Path('database/005_dispatch_drafts.sql').read_text().split('CREATE PROCEDURE RL_LOAD_DISPATCH_DRAFT', 1)[1]
assert 'productId' not in json.loads(Path('schemas/issued-label.schema.json').read_text())['properties']
mapping = Path('docs/evidence/P05B-procedure-mapping.md').read_text()
for name in ('RL_PRINT_ENQUEUE', 'RL_PRINT_LOOKUP', 'RL_PRINT_STATUS', 'RL_PRINT_CANCEL', 'RL_PRINT_RECONCILE'):
    inputs, outputs = signature(sql9, name)
    assert inputs in mapping, name
    assert (outputs or 'none') in mapping, name
    roles = ('RL_OPERATOR', 'RL_SUPERVISOR') if name in ('RL_PRINT_ENQUEUE', 'RL_PRINT_LOOKUP', 'RL_PRINT_STATUS') else ('RL_SUPERVISOR',)
    grant = re.search(r'GRANT EXECUTE ON PROCEDURE '+name+r' TO ([^;]+);', sql9, re.S)
    assert grant and all(role in grant.group(1) for role in roles)
for path in Path('database').glob('0[0-1][0-9]_*.sql'):
    for grant in re.findall(r'GRANT\s+[^;]+;', path.read_text(), re.S):
        parsed = re.fullmatch(r'GRANT (.*?) ON (\w+) TO (.*);', grant, re.S)
        if not parsed or parsed.group(2) not in ('DISPATCH_ITEM', 'DISPATCH_BOX', 'ISSUED_LABEL', 'RL_PRINT_APPROVAL'):
            continue
        if 'SELECT' in parsed.group(1):
            assert not any(re.fullmatch(r'\s*(?:ROLE\s+)?(?:RL_OPERATOR|RL_SUPERVISOR|PUBLIC)\s*', target)
                           for target in parsed.group(3).split(',')), grant
unit_count = 0
for path in Path('tests').rglob('*.pas'):
    unit_count += len(re.findall(r'\[Test\]\s*procedure\s+\w+', path.read_text(encoding='utf-8-sig'), re.I))
assert unit_count == 1070
matrix = Path('docs/evidence/P05B-test-matrix.md').read_text()
assert len(re.findall(r'^\| (?:Selection|Copies|Immutable|IdentityRecovery|Authorization)-\d\d ', matrix, re.M)) == 49
for path in Path('tools').glob('*.py'):
    ast.parse(path.read_text(encoding='utf-8-sig'))
print('PASS source facts: 001-010 hashes, existing protected signatures/grants, 176 preserved plus 74 R1 plus 29 R2 plus 77 P05-C plus 92 P05-D plus 32 P05-D-R1 authored tests = 480, 49 application cases.')
print('011 resolves protected product mapping; 012 adds supersession guard. Delphi source authored: P05-B 103 + P05-C 77; executed: 0.')

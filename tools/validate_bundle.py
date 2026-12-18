from pathlib import Path
import csv,json
from jsonschema import Draft202012Validator, FormatChecker
p=Path(__file__).resolve().parents[1]
for s in sorted((p/'schemas').glob('*.schema.json')):
    schema=json.loads(s.read_text())
    Draft202012Validator.check_schema(schema)
    fixture=p/'fixtures'/(s.name.replace('.schema.json','.synthetic.json'))
    data=json.loads(fixture.read_text())
    Draft202012Validator(schema,format_checker=FormatChecker()).validate(data)
    print('PASS',s.name,fixture.name)
cases=json.loads((p/'fixtures/packing-cases.json').read_text())
for c in cases:
    if 'expected' in c:
        capacity=c['unitsPerRoll']*c['rollsPerBox']
        q,rem=divmod(c['qty'],capacity)
        assert [capacity]*q+([rem] if rem else [])==c['expected']
    elif 'components' in c:
        assert sum(x*y for x,y in c['components'])==c['expectedTotal']
    elif 'boxNumbers' in c:
        nums=c['boxNumbers']; assert len(set(nums))<len(nums) and set(range(1,c['declaredTotal']+1))-set(nums)
    else: assert c['qty']<=0
    print('PASS packing fixture',c['id'])
rows=list(csv.DictReader((p/'backlog.csv').open()))
assert len(rows)==39 and len({x['ID'] for x in rows})==39
for row in rows:
    assert len(list((p/'prompts').glob(row['Phase']+'-*.md')))==1
assert len(list((p/'specs').glob('*.md')))==16
print('PASS backlog, prompt and spec coverage')
print('Static bundle validation only; no Firebird/Delphi/hardware tests executed.')

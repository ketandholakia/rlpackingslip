from copy import deepcopy
from pathlib import Path
import csv,json
from jsonschema import Draft202012Validator, FormatChecker
from jsonschema.exceptions import ValidationError
p=Path(__file__).resolve().parents[1]
loaded={}
for s in sorted((p/'schemas').glob('*.schema.json')):
    schema=json.loads(s.read_text())
    Draft202012Validator.check_schema(schema)
    fixture=p/'fixtures'/(s.name.replace('.schema.json','.synthetic.json'))
    data=json.loads(fixture.read_text())
    Draft202012Validator(schema,format_checker=FormatChecker()).validate(data)
    loaded[s.name]=(schema,data)
    print('PASS',s.name,fixture.name)

# Explicit negative controls prove constraints are enforced, not merely that
# the positive fixtures happen to parse. Each mutation must fail validation.
negative=[
    ('fixed-template.schema.json','wrong layout const',lambda d:d.update(layout='other')),
    ('fixed-template.schema.json','invalid logoSha256 pattern',lambda d:d.update(logoSha256='0'*63)),
    ('fixed-template.schema.json','additional property rejected',lambda d:d.update(extra=True)),
    ('import-row.schema.json','invalid dispatchDate format',lambda d:d.update(dispatchDate='05/11/2026')),
    ('import-row.schema.json','zero quantity below minimum',lambda d:d.update(quantity=0)),
    ('import-row.schema.json','missing required customerName',lambda d:d.pop('customerName')),
    ('issued-label.schema.json','invalid date format',lambda d:d.update(poDate='not-a-date')),
    ('issued-label.schema.json','negative boxNo below minimum',lambda d:d.update(boxNo=0)),
    ('issued-label.schema.json','invalid templateHash pattern',lambda d:d.update(templateHash='Z'*64)),
    ('print-request.schema.json','copies above maximum',lambda d:d['labels'][0].update(copies=101)),
    ('print-request.schema.json','empty labels violates minItems',lambda d:d.update(labels=[])),
    ('print-request.schema.json','invalid requestUuid format',lambda d:d.update(requestUuid='not-a-uuid')),
    ('printer-profile.schema.json','invalid orientation enum',lambda d:d.update(orientation=45)),
    ('printer-profile.schema.json','zero dotsPerMmX violates exclusiveMinimum',lambda d:d.update(dotsPerMmX=0)),
    ('printer-profile.schema.json','invalid backend enum',lambda d:d.update(backend='OTHER')),
]
for schema_name,label,mutate in negative:
    schema,data=loaded[schema_name]
    candidate=deepcopy(data)
    mutate(candidate)
    try:
        Draft202012Validator(schema,format_checker=FormatChecker()).validate(candidate)
    except ValidationError:
        print('PASS negative',schema_name,label)
    else:
        raise AssertionError(f'negative case unexpectedly passed: {schema_name}: {label}')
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
assert len(rows)==41 and len({x['ID'] for x in rows})==41
for row in rows:
    assert len(list((p/'prompts').glob(row['Phase']+'-*.md')))==1
assert len(list((p/'specs').glob('*.md')))==16
print('PASS backlog, prompt and spec coverage')
print('Static bundle validation only; no Firebird/Delphi/hardware tests executed.')

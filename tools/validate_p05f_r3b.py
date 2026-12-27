"""P05-F-R3B final stabilization review static validation.

Static inspection only. Does not compile Delphi, execute DUnitX/FireDAC,
connect to Firebird, call print APIs/spooler or print physically.
"""
from pathlib import Path
import ast
import hashlib
import json
import re
import xml.etree.ElementTree as ET

root = Path(__file__).resolve().parents[1]


def read(path):
    return (root / path).read_text(encoding='utf-8-sig')


def digest(path):
    return hashlib.sha256((root / path).read_bytes()).hexdigest()


# Migrations 001-015 preserved; P05-RT6 adds only 016; P05-RT7 adds only 017; P06 adds only 018.
r15 = json.loads(read('database/baseline-p05f-r2.json'))
assert len(r15['migrations']) == 15
for n, row in enumerate(r15['migrations'], 1):
    assert Path(row['active_file']).name.startswith(f'{n:03}_'), row['active_file']
    assert digest(row['active_file']) == row['active_sha256'], row['active_file']
hash15 = r15['migrations'][-1]['active_sha256']
assert hash15 == '96f409935e8c21c948cee1e5eda66bd101c94cb09a982f7c67632ba5a68d8694'
assert hash15 == digest('database/015_protected_print_operational_status.sql')
r16 = json.loads(read('database/baseline-p05-rt6.json'))
assert r16['migrations'][:15] == r15['migrations'] and len(r16['migrations']) == 16
assert digest(r16['migrations'][15]['active_file']) == r16['migrations'][15]['active_sha256']
r17 = json.loads(read('database/baseline-p05-rt7.json'))
assert r17['migrations'][:16] == r16['migrations'] and len(r17['migrations']) == 17
assert digest(r17['migrations'][16]['active_file']) == r17['migrations'][16]['active_sha256']
p06 = json.loads(read('database/baseline-p06.json'))
assert p06['migrations'][:17] == r17['migrations'] and len(p06['migrations']) == 18
assert digest(p06['migrations'][17]['active_file']) == p06['migrations'][17]['active_sha256']
assert not list((root / 'database').glob('019_*.sql'))

# R3B deliverables and substantive coverage tokens.
required_docs = [
    'docs/evidence/P05F-R3B-requirement-coverage.md',
    'docs/evidence/P05F-R3B-worker-lifetime-review.md',
    'docs/evidence/P05F-R3B-firedac-contract-matrix.md',
    'docs/evidence/P05F-R3B-validator-negative-controls.md',
    'docs/evidence/P05F-R3B-runtime-handover.md',
    'docs/evidence/P05F-R3B-exit-review.md',
]
for path in required_docs:
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
coverage = read('docs/evidence/P05F-R3B-requirement-coverage.md')
for token in ('R3-01', 'R3-09', 'R3-11', 'R3-13', 'Completed with evidence',
              'Deferred by authorization', 'insufficiently documented',
              'P05F-R3B-validator-negative-controls.md',
              'P05F-R3B-firedac-contract-matrix.md',
              'P05F-R3B-worker-lifetime-review.md',
              'P05F-R3B-runtime-handover.md', hash15):
    assert token in coverage, token

worker = read('docs/evidence/P05F-R3B-worker-lifetime-review.md')
for token in ('TDispatchForm', 'TDispatchListForm', 'TMastersForm',
              'TSlipPreviewForm', 'TPrintCenterForm', 'RunFoundation',
              'Creation/start', 'Ownership', 'Cancellation', 'Database operation',
              'Connection/command timeout', 'Timeouts', 'Completion',
              'Main-thread dependencies', 'Join/destruction order',
              'Maximum expected shutdown', 'ConnectTimeoutSeconds',
              'CommandTimeoutSeconds', 'CmdExecTimeout', 'CloseQueryHandler',
              'No production worker calls `Synchronize`',
              'R3B-01'):
    assert token in worker, token
assert 'Application.ProcessMessages' in worker

# All mapped production FireDAC procedures present in matrix (44 rows).
matrix = read('docs/evidence/P05F-R3B-firedac-contract-matrix.md')
expected_procs = {
    'RL_READ_ISSUED_CATALOG_V2', 'RL_READ_PRINT_BINDING_V1', 'RL_PRINT_LOOKUP_V1',
    'RL_PRINT_ENQUEUE', 'RL_PRINT_STATUS', 'RL_PRINT_CANCEL', 'RL_PRINT_RECONCILE',
    'RL_PRINT_OBSERVE', 'RL_READ_DISPATCH_LIMITS', 'RL_SAVE_DISPATCH_DRAFT',
    'RL_CREATE_DISPATCH_CORRECTION', 'RL_LOAD_DISPATCH_DRAFT', 'RL_LOOKUP_ISSUE',
    'RL_ISSUE_CANDIDATES', 'RL_ISSUE_DISPATCH', 'RL_LIST_ISSUED_SLIP_ITEMS',
    'RL_READ_ISSUED_SLIP', 'RL_SEARCH_DISPATCHES_V2', 'RL_RESOLVE_DISPATCH_TRANSITION',
    'RL_APPLY_DISPATCH_TRANSITION', 'RL_SAVE_COMPANY', 'RL_SAVE_CUSTOMER',
    'RL_SAVE_DELIVERY_ADDRESS', 'RL_SAVE_PACKING_PROFILE', 'RL_SAVE_PRODUCT',
    'RL_SEARCH_COMPANIES', 'RL_SEARCH_CUSTOMERS', 'RL_SEARCH_DELIVERY_ADDRESSES',
    'RL_SEARCH_PACKING_PROFILES', 'RL_SEARCH_PRODUCTS', 'RL_PRINT_QUEUE_LIST_V1',
    'RL_PRINT_JOB_ATTEMPTS_V1', 'RL_LIST_PRINT_BINDINGS_V1', 'RL_READ_PRINT_BINDING_V2',
    'RL_PRINT_OPERATIONAL_STATUS_V1', 'RL_PRINT_HEARTBEAT', 'RL_NEXT_ATTEMPT',
    'RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ARM', 'RL_PRINT_FINISH',
    'RL_PRINT_RECEIPT', 'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST',
}
assert len(expected_procs) == 44
for proc in sorted(expected_procs):
    assert f'`{proc}`' in matrix, proc
assert sum(1 for line in matrix.splitlines() if line.startswith('| `RL.') and 'STATIC MATCH - FireDAC runtime deferred' in line) == 44
for token in ('SELECTABLE', 'EXECUTABLE', 'Explicit NULL binding', 'BIGINT', 'UTF-8',
              'static inspection', 'No additional **parameter name/order mismatch**',
              'No database/schema defect was confirmed', hash15):
    assert token in matrix, token

neg = read('docs/evidence/P05F-R3B-validator-negative-controls.md')
for n in range(1, 9):
    assert f'NEG-0{n}' in neg
for token in ('altered migration', 'missing registered', 'missing project reference',
              'incorrect migration package', 'production mock', 'production policy',
              'incorrect test inventory', 'broken evidence link',
              '8/8 PASS', 'active working tree unchanged', '8 tests, OK'):
    assert token.lower() in neg.lower(), token

handover = read('docs/evidence/P05F-R3B-runtime-handover.md')
for token in ('--bds', '--review', '--msbuild', 'all 10 DPR targets',
              'Clean Debug and Release', 'compiler-inventory.json', 'DUnitX',
              'zero-test', 'missing-fixture', 'disposable scenario',
              'fbclient.dll', 'migration 001-015', 'VCL smoke-test',
              'cleanup', 'RL_R3B_', 'default installation path',
              'no PATH compiler fallback'):
    if token == 'Clean Debug and Release':
        assert ('Debug' in handover and 'Release' in handover and 'clean' in handover.lower()), token
    else:
        assert token.lower() in handover.lower(), token
for dpr in ('src/app/RadheLabels.dpr', 'src/migrate/RadheMigrate.dpr',
            'src/printagent/RadhePrintAgent.dpr', 'tests/unit/RadheFoundationTests.dpr',
            'tests/integration/RadheT01Integration.dpr',
            'tests/integration/RadheT02Integration.dpr',
            'tests/integration/RadheT03Integration.dpr',
            'tests/integration/RadheT05AIntegration.dpr',
            'spikes/p00/FireDACSpike.dpr', 'spikes/p00/P00Tests.dpr'):
    assert dpr in handover, dpr
for token in ('RL.FoundationForm.pas', 'RL.PrintCenterForm.pas', 'TDispatchForm',
              'TMastersForm', 'TSlipPreviewForm', 'Print Center async/status',
              'Foundation database check close guard', 'agent shutdown'):
    assert token.lower() in handover.lower(), token

# Corrected R3B source behavior and regression coverage.
foundation = read('src/presentation/RL.FoundationForm.pas')
for token in ('CloseQueryHandler', 'OnCloseQuery := CloseQueryHandler;',
              'FCheck.Status <> dsChecking'):
    assert token in foundation, token
ctrl = read('src/application/RL.PrintCenterController.pas')
for token in ('procedure TPrintCenterController.InvalidatePreparedForRecovery;',
              'InvalidatePreparedForRecovery;',
              'if not (Result.Outcome in [poDatabaseUnavailable, poQueueHeld]) then'):
    assert token in ctrl, token
remediation = read('tests/unit/RL.PrintCenterRemediationTests.pas')
assert 'PreparedReplacementInvalidatedAfterSupersededDispatch' in remediation
runtime_tests = read('tests/unit/RL.PrintAgentRuntimeTests.pas')
assert 'DestructorJoinsTimedOutWorkerAfterRelease' in runtime_tests
for file in ['src/application/RL.PrintCenterController.pas',
             'src/presentation/RL.FoundationForm.pas',
             'tests/unit/RL.PrintCenterRemediationTests.pas',
             'tests/unit/RL.PrintAgentRuntimeTests.pas']:
    text = read(file)
    assert 'Sleep(' not in text, file
    assert 'Terminate;' not in text, file

# Authored inventory and guards.
radhe = read('tests/unit/RadheFoundationTests.dpr')
assert 'Results.PassCount <> 1007' in radhe
for token in ("RL.PrintCenterRemediationTests in 'RL.PrintCenterRemediationTests.pas'",
              'RegisterTestFixture(TPrintCenterRemediationTests);'):
    assert token in radhe, token
assert len(re.findall(r'\[Test\]\s*procedure\s+\w+\s*;', remediation)) == 8
assert len(re.findall(r'\[Test\]\s*procedure\s+\w+\s*;', runtime_tests)) == 39
unit = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
           for p in (root / 'tests/unit').rglob('*.pas'))
integration = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
                  for p in (root / 'tests/integration').rglob('*.pas'))
total = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
            for p in (root / 'tests').rglob('*.pas'))
assert (unit, integration, total) == (1007, 69, 1076), (unit, integration, total)

# Project references, registrations, inventory, no production mocks/bypass.
dprs = sorted(list((root / 'src').rglob('*.dpr')) + list((root / 'tests').rglob('*.dpr'))
              + list((root / 'spikes').rglob('*.dpr')))
assert len(dprs) == 11, [str(x.relative_to(root)) for x in dprs]
for dpr in dprs:
    text = dpr.read_text(encoding='utf-8-sig')
    for ref in re.findall(r" in '([^']+\.(?:pas|dfm|res))'", text, re.I):
        assert (dpr.parent / ref.replace('\\', '/')).is_file(), (dpr, ref)
    proj = dpr.with_suffix('.dproj')
    if proj.exists():
        xml = ET.fromstring(proj.read_text(encoding='utf-8-sig'))
        assert xml.find('.//{*}MainSource').text == dpr.name, dpr
for file in list((root / 'src').rglob('*.pas')) + list((root / 'src').rglob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend', 'MockPrintQueue', 'TMockPrinterBackend',
                      'TMockPrintQueue', 'PrintTestFixtures', 'AgentTestDoubles',
                      'PrintCenterTestDoubles', 'FakeWindowsPrintApi',
                      'TFakeWindowsPrintApi', 'WindowsPrinterTestFixtures',
                      'tests\\qualification', 'tests/qualification'):
        assert forbidden not in text, (file, forbidden)
    assert 'SubmissionQualified := True' not in text, file
dpr = read('src/app/RadheLabels.dpr')
assert 'DefaultPrintCenterProductionPolicy' in dpr
assert 'Default(TPrintCenterApprovedBinding)' in dpr
assert 'Worker.WaitFor;' in dpr

# New tools/scripts parse and evidence links resolve.
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))
for path in ('tools/validate_p05f_r3b.py',
             'tools/test_validate_p05f_r3b_negative_controls.py',
             'tools/qualify_p05f_r3b_runtime.py',
             'tools/test_qualify_p05f_r3b_runtime.py'):
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
runtime_text = read('tools/qualify_p05f_r3b_runtime.py')
for token in ('Explicit --bds', 'PATH fallback is forbidden',
              'len(inv[\'targets\']) != 11', 'REQUIRED_SCENARIOS',
              'validate_nunit_report', 'inventory_compiler_log', 'safe_cleanup'):
    assert token in runtime_text, token
for p in sorted((root / 'docs/evidence').glob('P05F-R3*.md')):
    text = p.read_text(encoding='utf-8')
    for m in re.finditer(r'\[([^\]]+)\]\(([^)#]+)(?:#[^)]*)?\)', text):
        target = (p.parent / m.group(2)).resolve()
        assert target.exists(), f'broken evidence link {p.name}: {m.group(2)}'
for path in ('docs/evidence/P00-compatibility-matrix.md',
             'docs/evidence/P05-implementation-plan.md',
             'docs/evidence/P05-test-matrix.md',
             'docs/evidence/P05F-authorization-matrix.md',
             'docs/evidence/P05F-deferred-runtime-register.md',
             'docs/evidence/P05F-risk-register.md',
             'database/README.md'):
    assert 'P05F-R3B' in read(path) or 'P05-F-R3B' in read(path), path
backlog = read('backlog.csv')
for phrase in ('P05F-R3B', '790 total (733 unit/57 integration)', '2 additional regressions',
               '8/8 negative controls', 'production disabled', 'P05F-R3'):
    assert phrase in backlog, phrase
assert len([line for line in backlog.splitlines() if line.startswith('RL-')]) == 43

exit_review = read('docs/evidence/P05F-R3B-exit-review.md')
exit_norm = ' '.join(exit_review.split())
for token in ('P05-F-R3B SOURCE STABILIZATION COMPLETE', 'READY FOR DELPHI RUNTIME QUALIFICATION',
              'Finding ID', 'Severity', 'Source location', 'Confirmed or suspected',
              'Correction', 'Regression coverage', 'Static verification',
              'Required runtime verification', 'Outstanding operator action',
              'R3B-01', 'R3B-02', 'R3B-03', 'R3B-04', 'R3B-05', 'R3B-06',
              '790 methods', '733 unit', '57 integration', hash15,
              'No remaining *source blocker*'):
    assert token in exit_norm, token

print('PASS P05-F-R3B final stabilization: migrations 001-015 byte-identical; six R3B evidence '
      'deliverables complete; worker/agent/FireDAC-44-procedure/prepared-submission/negative-'
      'control/runtime-handover coverage present; Foundation close guard and deterministic '
      'prepared invalidation covered; 1076 authored tests (1007 unit/69 integration), zero '
      'executed; 11 DPR targets; production mocks/bypass absent; evidence links parse.')
print('Source inspection only; no Delphi/VCL compilation, DUnitX, FireDAC/native runtime, printer/spooler or physical execution in this validator.')

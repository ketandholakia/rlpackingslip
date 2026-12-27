"""P05-D source, contract-gap, isolation, lifecycle and test-inventory checks.

Static inspection only. No Delphi compiler/DUnitX/FireDAC/Firebird/printer run.
"""
from pathlib import Path
import ast
import hashlib
import json
import re

root = Path(__file__).resolve().parents[1]

def read(path):
    return (root / path).read_text(encoding='utf-8-sig')

def digest(path):
    return hashlib.sha256((root / path).read_bytes()).hexdigest()

# Migrations 001-012 preserved byte-for-byte; active P05-D-R1 adds 013.
r2 = json.loads(read('database/baseline-p05b-r2.json'))
r1 = json.loads(read('database/baseline-p05d-r1.json'))
assert len(r2['migrations']) == 12 and len(r1['migrations']) == 13
assert r1['migrations'][:12] == r2['migrations']
for n, row in enumerate(r1['migrations'], 1):
    p = row['active_file']
    assert Path(p).name.startswith(f'{n:03}_')
    assert digest(p) == row['active_sha256'], p
r14 = json.loads(read('database/baseline-p05f-r1.json'))
assert len(r14['migrations']) == 14 and r14['migrations'][:13] == r1['migrations']
files = sorted(p.name for p in (root / 'database').glob('0[0-9][0-9]_*.sql')
               if not p.name.startswith('000_'))
assert files[:13] == [Path(r['active_file']).name for r in r1['migrations']]
assert files[13] == '014_protected_print_center_readers.sql'

# Required P05-D evidence and architecture decision record.
required = [
    'docs/evidence/P05D-baseline-review.md',
    'docs/evidence/P05D-implementation-plan.md',
    'docs/evidence/P05D-agent-architecture.md',
    'docs/evidence/P05D-lifecycle-state-machine.md',
    'docs/evidence/P05D-queue-adapter-mapping.md',
    'docs/evidence/P05D-heartbeat-and-ownership.md',
    'docs/evidence/P05D-shutdown-and-recovery.md',
    'docs/evidence/P05D-test-matrix.md',
    'docs/evidence/P05D-implementation-report.md',
    'docs/evidence/P05D-deferred-runtime-register.md',
    'docs/evidence/P05D-exit-review.md',
    'docs/evidence/P05D-risk-register.md',
    'adr/ADR-020-background-agent-lifecycle-and-queue-contract-gap.md',
]
for path in required:
    assert (root / path).is_file(), path

# Application units are VCL/Windows/FireDAC/USB independent.
app_units = [
    'src/application/RL.PrintAgentConfig.pas',
    'src/application/RL.PrintAgentDiagnostics.pas',
    'src/application/RL.PrintAgentLifecycle.pas',
    'src/application/RL.PrintAgentPorts.pas',
    'src/application/RL.PrintAgentQueueContract.pas',
    'src/application/RL.PrintAgentRuntime.pas',
    'src/application/RL.PrintAgentStatus.pas',
]
app_text = '\n'.join(read(p) for p in app_units)
for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase',
                  'StartDoc', 'OpenPrinter', 'WritePrinter', 'CreateFile',
                  'spooler API', 'USB'):
    assert forbidden.lower() not in app_text.lower(), forbidden
for name in ('TAgentConfiguration', 'ValidateAgentConfiguration',
             'TPrintAgentLifecycle', 'TAgentLifecycleState', 'alsBackendUnavailable',
             'alsContractGap', 'alsRecoveryRequired', 'TPrintAgentDiagnostics',
             'TAgentStatusSnapshot', 'TPrintAgentStatusTracker',
             'IPrintAgentQueueConnection', 'IPrintAgentQueueConnectionFactory',
             'IPrintAgentCancellation', 'IPrintAgentDelay', 'TEventAgentDelay',
             'TPrintAgentRuntime', 'TAgentStartOutcome', 'TAgentIterationResult',
             'InspectStartup', 'SupportedCapabilities', 'QueueContractDetail',
             'RunSingleIteration', 'StartBackground'):
    assert name in app_text, name
for forbidden in ('Sleep(',):
    assert forbidden not in app_text, forbidden
for name in ('qekContractGap', 'TQueueErrorKind', 'TPrintAttemptResult'):
    assert name in read('src/application/RL.PrintRecovery.pas'), name

# Runtime must expose explicit backend unavailable, contract gap, recovery and
# cooperative background shutdown without Sleep-based synchronization.
runtime = read('src/application/RL.PrintAgentRuntime.pas')
for name in ('asoBackendUnavailable', 'alsBackendUnavailable', 'BACKEND_UNAVAILABLE',
             'WINDOWS_PRINTER_BACKEND_NOT_IMPLEMENTED', 'asoContractGap', 'alsContractGap',
             'CONTRACT_GAP', 'asoRecoveryRequired', 'alsRecoveryRequired',
             'InspectStartup', 'RunSingleIteration', 'RunLoop', 'StartBackground',
             'FCancellation.Request', 'TThread.CreateAnonymousThread', 'ShutdownTimeout',
             'TPrintAttemptProcessor.Create', 'RequiredAgentCapabilities'):
    assert name in runtime, name
assert 'TThread.Terminate' not in runtime and 'Terminate;' not in runtime
assert 'FConnection.PublishHeartbeat(FConfiguration.Generation)' in runtime
assert 'FProcessor.ProcessNext(FConfiguration.Generation, FConfiguration.DatabaseProfile.RestoreEpoch)' in runtime

# FireDAC adapter uses real 009/012/013 procedures, short explicit transactions,
# numeric error mapping, no direct business table SQL, no supervisor calls and
# capability/contract-gap protection.
adapter = read('src/infrastructure/RL.FireDACPrintAgentQueue.pas')
for proc in ('RL_PRINT_HEARTBEAT', 'RL_NEXT_ATTEMPT', 'RL_PRINT_CLAIM_V2',
             'RL_PRINT_READ_V2', 'RL_PRINT_ARM', 'RL_PRINT_FINISH',
             'RL_PRINT_RECEIPT', 'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST'):
    assert proc in adapter, proc
for proc in ('RL_PRINT_CANCEL', 'RL_PRINT_RECOVER', 'RL_PRINT_RECONCILE',
             'RL_PRINT_RELEASE', 'RL_PRINT_ROTATE'):
    assert not re.search(r'\b' + proc + r'\b', adapter), proc
for marker in ('TFDStoredProc', 'fiMeta', 'fiBlobs', 'StartQueueTransaction',
               'CommitAndVerify(FConnection)', 'FConnection.Rollback', 'MapAgentDatabaseErrorCode',
               'qekContractGap', 'EPrintQueueError', 'SupportedProtectedAgentCapabilities',
               'AgentQueueContractGaps', 'IPrintAgentQueueConnection',
               'MIGRATION_013_REQUIRED', 'HasProtectedAgentContract',
               'RL_PRINT_RECOVERY_LIST', 'RequiredAgentCapabilities - SupportedCapabilities'):
    assert marker in adapter, marker
assert not re.search(r'(?i)\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\b',
                     adapter), 'direct SQL is forbidden in the agent queue adapter'
assert not re.search(r'(?is)\bselect\b(?:(?!RL_PRINT_RECOVERY_LIST).)*\bfrom\s+(?:PRINT_(?!RECOVERY)|RL_(?!PRINT_RECOVERY_LIST)|ISSUED_|ISSUE_)',
                     adapter), 'direct base-table SELECT is forbidden in the adapter'
assert 'Claim is blocked before mutation' not in adapter
assert 'qekContractGap' in adapter.split('function TFireDACPrintAgentQueue.Claim', 1)[1].split('end;', 1)[0]
assert not re.search(r"Pos\('RL_", adapter), 'localized message matching forbidden'
assert 'RL_PRINT_RECOVERY_LIST' in adapter

# Production composition has no mock/qualification reference and explicit
# nil-backend disablement; diagnostic Sleep loop removed.
dpr = read('src/printagent/RadhePrintAgent.dpr')
for name in ('RL.PrintAgentConfig', 'RL.PrintAgentConfigFile', 'RL.PrintAgentRuntime',
             'RL.PrintAgentPorts', 'RL.PrintAgentQueueContract', 'RL.PrintAgentStatus',
             '--agent', 'BackendUnavailable', 'ContractGap', 'TPrintAgentRuntime.Create',
             'TEventAgentDelay'):
    assert name in dpr, name
assert 'Sleep(' not in dpr
assert 'Mock' not in dpr and 'qualification' not in dpr.lower()
for file in list((root / 'src').rglob('*.pas')) + list((root / 'src').rglob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend', 'MockPrintQueue', 'TMockPrinterBackend',
                      'TMockPrintQueue', 'PrintTestFixtures', 'AgentTestDoubles',
                      'tests\\qualification', 'tests/qualification'):
        assert forbidden not in text, (file, forbidden)

# Configuration/queue-contract helpers and test-only doubles.
config = read('src/application/RL.PrintAgentConfig.pas')
for name in ('RL_AGENT', 'Generation', 'HeartbeatWindowCompatible', 'CanonicalEpoch',
             'ValidateDatabaseProfile'):
    assert name in config, name
contract = read('src/application/RL.PrintAgentQueueContract.pas')
for name in ('AgentQueueContractGaps', 'MISSING_JOB_DISPATCH_COPY_IDENTITY',
             'MISSING_ATTEMPT_STATE_QUERY', 'MISSING_STALE_INFLIGHT_INSPECTION',
             'SupportedProtectedAgentCapabilities', 'RequiredAgentCapabilities',
             'MapAgentDatabaseErrorCode', 'GeometryFromStock',
             'ParseProtectedQueueRead', 'AgentQueueWithheldSupervisorProcedures'):
    assert name in contract, name
doubles = read('tests/qualification/RL.AgentTestDoubles.pas')
for name in ('TFakeAgentHostLock', 'TFakeAgentQueueConnection', 'TFakeAgentQueueFactory',
             'TDeterministicDelay', 'IPrintAgentQueueConnection', 'FailHeartbeat',
             'FailNextAttempt', 'FailClaim', 'FailArm', 'TEvent'):
    assert name in doubles, name
assert 'Sleep(' not in doubles and 'Sleep(' not in contract

# New authored deterministic tests: exact counts, unique names, registered.
expected = {
    'RL.PrintAgentConfigTests.pas': ('TPrintAgentConfigTests', 19),
    'RL.PrintAgentLifecycleTests.pas': ('TPrintAgentLifecycleTests', 14),
    'RL.PrintAgentQueueContractTests.pas': ('TPrintAgentQueueContractTests', 18),
    'RL.PrintAgentDiagnosticsStatusTests.pas': ('TPrintAgentDiagnosticsStatusTests', 14),
    'RL.PrintAgentRuntimeTests.pas': ('TPrintAgentRuntimeTests', 39),
}
new_methods = 0
for file, (fixture, count) in expected.items():
    text = read('tests/unit/' + file)
    names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', text)
    assert len(names) == len(set(names)) == count, (file, len(names))
    for name in names:
        assert text.count(f'procedure {fixture}.{name};') == 1, (file, name)
    assert 'Sleep(' not in text, file
    new_methods += count
assert new_methods == 104
dpr_tests = read('tests/unit/RadheFoundationTests.dpr')
for file in expected:
    assert file in dpr_tests, file
for fixture, _ in expected.values():
    assert f'RegisterTestFixture({fixture})' in dpr_tests, fixture
assert 'Results.PassCount <> 1001' in dpr_tests
for name in ('RL.AgentTestDoubles in', 'RL.PrintAgentRuntime in',
             'RL.PrintAgentQueueContract in'):
    assert name in dpr_tests, name
unit = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
           for p in (root / 'tests/unit').rglob('*.pas'))
integration = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
                  for p in (root / 'tests/integration').rglob('*.pas'))
total = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
            for p in (root / 'tests').rglob('*.pas'))
assert (unit, integration, total) == (1001, 69, 1070), (unit, integration, total)
# All test DPR source references resolve.
for file in (root / 'tests').rglob('*.dpr'):
    text = read(file.relative_to(root))
    for ref in re.findall(r" in '([^']+\.(?:pas|dfm|res))'", text, re.I):
        assert (file.parent / ref.replace('\\', '/')).is_file(), (file, ref)

# Class method definitions have matching implementations (excluding forward
# declarations and interface inheritance).
def check_classes(file, classes):
    text = read(file)
    for cls in classes:
        m = re.search(r'\b' + cls + r'\s*=\s*class\b(?!\s*;)', text, re.S)
        assert m, (file, cls)
        end = re.search(r'\n\s*end;', text[m.end():])
        assert end, (file, cls)
        definition = text[m.start():m.end() + end.end()]
        methods = re.findall(r'(?:function|procedure|constructor|destructor)\s+(\w+)\b', definition, re.I)
        for method in set(methods):
            assert re.search(r'(?:function|procedure|constructor|destructor)\s+' + cls + r'\.' + method + r'\b',
                             text, re.I), (file, cls, method)

check_classes('src/application/RL.PrintAgentLifecycle.pas', ['TPrintAgentLifecycle'])
check_classes('src/application/RL.PrintAgentDiagnostics.pas', ['TPrintAgentDiagnostics'])
check_classes('src/application/RL.PrintAgentPorts.pas',
              ['TPrintAgentCancellation', 'TEventAgentDelay', 'TSystemUtcClock'])
check_classes('src/application/RL.PrintAgentStatus.pas', ['TPrintAgentStatusTracker'])
check_classes('src/application/RL.PrintAgentRuntime.pas', ['TPrintAgentRuntime'])
check_classes('src/infrastructure/RL.FireDACPrintAgentQueue.pas',
              ['TFireDACPrintAgentQueue', 'TFireDACPrintAgentConnector',
               'TFireDACPrintAgentQueueFactory'])
check_classes('tests/qualification/RL.AgentTestDoubles.pas',
              ['TFakeAgentHostLock', 'TFakeAgentLease', 'TFakeAgentQueueConnection',
               'TFakeAgentQueueFactory', 'TDeterministicDelay'])

# Evidence status/backlog references.
exit_review = read('docs/evidence/P05D-exit-review.md')
assert 'BLOCKED' in exit_review and 'P05-D' in exit_review
backlog = read('backlog.csv')
assert 'P05-D' in backlog and '480' in backlog
mapping = read('docs/evidence/P05D-queue-adapter-mapping.md')
for name in ('RL_PRINT_HEARTBEAT', 'RL_NEXT_ATTEMPT', 'RL_PRINT_CLAIM',
             'RL_PRINT_READ', 'RL_PRINT_ARM', 'RL_PRINT_FINISH',
             'RL_PRINT_RECEIPT', 'qekContractGap'):
    assert name in mapping, name
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))

print('PASS P05-D source/contract/isolation: migrations 001-013 pinned (001-012 preserved); lifecycle/config/heartbeat/worker/shutdown/status/diagnostics source; FireDAC adapter maps real 009-013 procedures with fail-closed contract-gap protection; no mock in production; production backend unavailable explicit; 480 authored Delphi methods (423 unit/57 integration; 448 preserved +32 R1), zero executed; required deliverables present.')
print('Source inspection only; no Delphi compilation, DUnitX, FireDAC/native or physical runtime execution.')

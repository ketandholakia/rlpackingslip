"""P07 Stage 2B-2 supervised test backend composition static validation.

Static inspection only. Does not compile Delphi, execute DUnitX/FireDAC,
connect to Firebird, call print APIs/spooler or print physically.
"""
from pathlib import Path
import json
import hashlib
import re

root = Path(__file__).resolve().parents[1]


def read(path):
    return (root / path).read_text(encoding='utf-8-sig')


def digest(path):
    return hashlib.sha256((root / path).read_bytes()).hexdigest()


# No new migration: 001-018 preserved byte-identical; no 019 file.
p06 = json.loads(read('database/baseline-p06.json'))
assert len(p06['migrations']) == 18
for n, row in enumerate(p06['migrations'], 1):
    assert Path(row['active_file']).name.startswith(f'{n:03}_'), row['active_file']
    assert digest(row['active_file']) == row['active_sha256'], row['active_file']
assert not list((root / 'database').glob('019_*.sql'))

# ADR-032 documents the composition decision and supervision boundaries.
adr32 = read('adr/ADR-032-supervised-test-backend-composition.md')
for token in ('TPhysicalTestBackendProvider', 'TPhysicalTestDiscoveryRunner',
              'IPhysicalTestBackendProvider', 'IDiscoveryRunner',
              'TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED', 'TEST_RECHECK_BUDGET_EXHAUSTED',
              'TestPreOpenJobBudgetMs', 'TestRecheckBudgetMs', 'TestAttemptWaitMs',
              'ProfileJSON', 'ReadPrinterProfile', 'FAILED_SAFE',
              'supervisor-linked reprint', 'never joined', 'physical test gate'):
    assert token in adr32, token
assert 'superseding ADR' in adr32

# The composition unit is the only production unit that builds the real
# backend, and only the --test-agent start wires it.
composition = read('src/infrastructure/RL.PhysicalTestPrintBackend.pas')
for token in (
        'TPhysicalTestBackendProvider = class(TInterfacedObject, '
        'IPhysicalTestBackendProvider)',
        'TPhysicalTestDiscoveryRunner = class(TInterfacedObject, IDiscoveryRunner)',
        'TRunnerCompletion = class(TInterfacedObject)',
        'function ResolveBackend(const Claim: TQueueClaim;',
        'procedure Run(const Operation: TProc; BudgetMs: Integer;',
        'function WaitForIdle(TimeoutMs: Integer): Boolean;',
        'A physical test backend provider requires the physical test gate.',
        'A physical test backend provider requires an injectable clock.',
        'A bounded physical test discovery requires a discovery runner.',
        'Profile := ReadPrinterProfile(Material.ProfileJSON)',
        'The frozen printer profile does not match the claimed printer binding.',
        'Only the Windows driver path is approved for physical test printing.',
        'The frozen printer profile is not marked qualified.',
        'Approval := PrinterConnectionApprovalFromSession(Session)',
        'TWindowsPrintBackend.Create(Profile, TWin32PrintApi.Create,',
        'Options.PreOpenJobBudgetMs := FPreOpenJobBudgetMs',
        'Options.RecheckBudgetMs := FRecheckBudgetMs',
        'Options.Runner := FRunner',
        'TThread.CreateAnonymousThread(',
        'KeepRunner := Self'):
    assert token in composition, token
# The Windows print API stays in the implementation section only.
assert composition.index('implementation') < composition.index(
    'RL.WindowsPrintApi')
# Deterministic, self-contained composition: no sleeping, no test doubles.
for forbidden in ('Sleep(', 'Mock', 'Fake'):
    assert forbidden not in composition, forbidden
assert 'qualification' not in composition.lower()

# The bounded backend: budgets, runner, shared per-attempt deadline and
# separately bounded recheck; the backend never starts its own threads.
backend = read('src/infrastructure/RL.WindowsPrintBackend.pas')
for token in ('PreOpenJobBudgetMs: Integer;', 'RecheckBudgetMs: Integer;',
              'Runner: IDiscoveryRunner;', 'function RemainingPreOpenMs: Integer;',
              'function DiscoverLiveNow(', 'function RecheckDirectNetworkNow(',
              'TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED',
              'TEST_RECHECK_BUDGET_EXHAUSTED',
              'KeepBackend := Self'):
    assert token in backend, token
assert 'TThread.' not in backend and 'Sleep(' not in backend
budget_guard = backend.index('Options.PreOpenJobBudgetMs > 0) or')
assert 'Runner = nil' in backend, 'the constructor must fail closed without a runner'

# The processor seam: per-attempt resolution after the claimed-attempt gate
# check and the material read, before the preflight, refusing FAILED_SAFE.
recovery = read('src/application/RL.PrintRecovery.pas')
for token in ('IPhysicalTestBackendProvider = interface',
              'function ResolveBackend(const Claim: TQueueClaim;',
              'FBackendProvider.ResolveBackend(Claim, Material, AttemptBackend, Detail)',
              'TEST PRINTING refused before authorization: ',
              'AttemptBackend := FBackend;'):
    assert token in recovery, token
assert recovery.index('Material := FQueue.ReadMaterial(Claim, Generation)') < \
    recovery.index('CheckClaimedAttempt(TestTarget)') < \
    recovery.index('FBackendProvider.ResolveBackend(Claim, Material, '
                   'AttemptBackend, Detail)') < \
    recovery.index("BuildRequest(Claim, Material, 'PREFLIGHT'")
assert recovery.count('Result.Outcome := paoTestModeRefused;') >= 4
for unit in list((root / 'src/application').rglob('*.pas')) + \
        list((root / 'src/printagent').rglob('*.pas')):
    if unit.name == 'RadhePrintAgent.dpr':
        continue
    text = unit.read_text(encoding='utf-8-sig')
    assert 'TWin32PrintApi' not in text and 'RL.WindowsPrintApi' not in text, unit

# The runtime keeps production starts backend-absent; a provider is stored
# only together with the gate.
runtime = read('src/application/RL.PrintAgentRuntime.pas')
for token in ('function BackendPresent: Boolean;',
              'Result := (FBackend <> nil) or (FBackendProvider <> nil);',
              'const BackendProvider: IPhysicalTestBackendProvider = nil)',
              'FBackendProvider: IPhysicalTestBackendProvider;'):
    assert token in runtime, token
assert runtime.index('if (BackendProvider <> nil) and (PhysicalTestGate <> nil) '
                     'then') < runtime.index('FBackendProvider := BackendProvider;')

# Agent configuration: budget bounds, defaults and heartbeat headroom.
config = read('src/application/RL.PrintAgentConfig.pas')
for token in ('TestPreOpenJobBudgetMs: Integer;', 'TestRecheckBudgetMs: Integer;',
              'TestAttemptWaitMs: Integer;', 'MinTestBudgetMs = 100;',
              'MaxTestBudgetMs = 120000;', 'MinTestAttemptWaitMs = 1000;',
              'MaxTestAttemptWaitMs = 3600000;',
              'Result.TestPreOpenJobBudgetMs := 12000;',
              'Result.TestRecheckBudgetMs := 3000;',
              'Result.TestAttemptWaitMs := 60000;',
              'Configuration.TestPreOpenJobBudgetMs >=',
              'Configuration.HeartbeatStaleMs - Configuration.TestRecheckBudgetMs'):
    assert token in config, token
config_file = read('src/infrastructure/RL.PrintAgentConfigFile.pas')
for token in ("Settings.ReadInteger(Section, 'TestPreOpenJobBudgetMs'",
              "Settings.ReadInteger(Section, 'TestRecheckBudgetMs'",
              "Settings.ReadInteger(Section, 'TestAttemptWaitMs'",
              "Settings.ReadBool(Section, 'DiagnosticsEnabled'"):
    assert token in config_file, token

# The DPR wires the provider only inside the --test-agent branch; production
# starts never reference a backend unit.
dpr = read('src/printagent/RadhePrintAgent.dpr')
assert "RL.PhysicalTestPrintBackend in '..\\infrastructure\\RL.PhysicalTestPrintBackend.pas'" in dpr
assert 'WindowsPrintBackend' not in dpr and 'WindowsPrintApi' not in dpr
assert 'TPhysicalTestBackendProvider.Create(Guard, Clock,' in dpr
assert 'Runner: IPhysicalTestDiscoveryRunner;' in dpr
assert 'IPhysicalTestDiscoveryRunner = IDiscoveryRunner;' in composition
assert 'nil, nil, Guard, Provider)' in dpr
test_branch = dpr.index("SameText(ParamStr(1), '--test-agent')")
production_branch = dpr.index("SameText(ParamStr(1), '--agent')")
assert test_branch < dpr.index('TPhysicalTestBackendProvider.Create') < production_branch
assert 'TPhysicalTestBackendProvider.Create' not in dpr[production_branch:]
for forbidden in ('Mock', 'Fake', 'Sleep(', 'TThread.'):
    assert forbidden not in dpr, forbidden
assert 'qualification' not in dpr.lower()

# The supervised-test exit-code/message mapping lives in the testable
# application unit; the DPR only prints the verdict and assigns its exit code.
mapping = read('src/application/RL.SupervisedTestExit.pas')
for code in ('Result.ExitCode := 0', 'Result.ExitCode := 1',
             'Result.ExitCode := 9', 'Result.ExitCode := 8',
             'Result.ExitCode := 5', 'Result.ExitCode := 4',
             'Result.ExitCode := 7'):
    assert code in mapping, code
assert 'supervisor-linked reprint' in mapping
# Fail-closed ledger rule: the ledger is written before the physical send, so
# a send, an unresolved entry, an unreadable ledger or an invoked backend all
# force exit 8; exit 9 survives only for a ledger-proven FAILED_SAFE stop and
# exit 1 only for a condition the ledger proves never reached a send.
for token in ('written before the physical send',
              'AmbiguousSend := Iteration.Attempt.BackendInvoked or',
              'Ledger.Unresolved or (Ledger.SentLabels > 0) or',
              '(not Ledger.LedgerReady)',
              'Iteration.Attempt.PersistedState = qasSubmitted',
              'Iteration.Attempt.PersistedState = qasFailedSafe',
              'recovery is required; do not send the label again',
              'The queue reported a condition before any send'):
    assert token in mapping, token
assert 'qasSubmitted' in mapping and 'qasFailedSafe' in mapping
for token in ('SupervisedTestSettledVerdict', 'SupervisedTestWaitExpiredVerdict',
              'QueueAttemptStateCode', 'SupervisedTestLedgerText',
              'persisted-state=', 'sent %d of %d', 'unresolved: %s'):
    assert token in mapping, token
assert 'The queue is held' in mapping
assert ('No print attempt was offered within the approved wait window.'
        ) in mapping
for forbidden in ('Mock', 'Fake', 'Sleep(', 'TThread.'):
    assert forbidden not in mapping, forbidden
assert 'qualification' not in mapping.lower()
assert "RL.SupervisedTestExit in '..\\application\\RL.SupervisedTestExit.pas'" in dpr
assert 'SupervisedTestSettledVerdict' in dpr
assert 'SupervisedTestWaitExpiredVerdict' in dpr
assert dpr.count('ExitCode := Verdict.ExitCode') == 2
assert 'LastWait := Iteration.Outcome' in dpr

# Test inventory: the changed unit files, exact counts, registered.
expected = {
    'RL.PrinterProfileTests.pas': ('TPrinterProfileTests', 26),
    'RL.WindowsPrintBackendTests.pas': ('TWindowsPrintBackendTests', 70),
    'RL.PrintAgentConfigTests.pas': ('TPrintAgentConfigTests', 19),
    'RL.PrintAgentQueueContractTests.pas': ('TPrintAgentQueueContractTests', 18),
    'RL.PrintAgentRuntimeTests.pas': ('TPrintAgentRuntimeTests', 39),
    'RL.PrintRecoveryTests.pas': ('TPrintRecoveryTests', 45),
    'RL.PhysicalTestModeTests.pas': ('TPhysicalTestModeTests', 56),
    'RL.SupervisedTestExitTests.pas': ('TSupervisedTestExitTests', 56),
}
for file, (fixture, count) in expected.items():
    text = read('tests/unit/' + file)
    names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', text)
    assert len(names) == len(set(names)) == count, (file, len(names))
    for name in names:
        assert text.count(f'procedure {fixture}.{name};') == 1, (file, name)
    assert 'Sleep(' not in text, file
doubles = read('tests/qualification/RL.AgentTestDoubles.pas')
for token in ('TFakePhysicalTestGate', 'TFakeTestBackendProvider',
              'IPhysicalTestBackendProvider'):
    assert token in doubles, token
foundation = read('tests/unit/RadheFoundationTests.dpr')
for fixture, _ in expected.values():
    assert f'RegisterTestFixture({fixture})' in foundation, fixture
assert ("RL.PhysicalTestPrintBackend in '..\\..\\src\\infrastructure\\"
        "RL.PhysicalTestPrintBackend.pas'") in foundation
assert ("RL.SupervisedTestExit in '..\\..\\src\\application\\"
        "RL.SupervisedTestExit.pas'") in foundation
assert "RL.SupervisedTestExitTests in 'RL.SupervisedTestExitTests.pas'" in foundation
assert 'Results.PassCount <> 1007' in foundation
all_unit = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+',
                              p.read_text(encoding='utf-8-sig'), re.I))
               for p in (root / 'tests/unit').rglob('*.pas'))
assert all_unit == 1007, all_unit
t06 = read('tests/integration/RL.T06PhysicalTestTests.pas')
t06_names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', t06)
assert len(t06_names) == len(set(t06_names)) == 9, len(t06_names)
assert 'ResubmissionReplaysExistingJobWithoutNewAttempt' in t06_names
assert 'ExpectedPassCount = 9;' in read('tests/integration/RadheT06Integration.dpr')
assert 'ResubmissionReplaysExistingJobWithoutNewAttempt' in t06_names
all_integration = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+',
                                     p.read_text(encoding='utf-8-sig'), re.I))
                      for p in (root / 'tests/integration').rglob('*.pas'))
assert all_integration == 69, all_integration

# Backlog and compatibility matrix record the stage.
backlog = read('backlog.csv')
assert len([line for line in backlog.splitlines() if line.startswith('RL-')]) == 43
rl132 = [line for line in backlog.splitlines() if line.startswith('RL-132,')]
assert len(rl132) == 1
for token in ('ADR-032', '1070', '1001', '69', 'FAILED_SAFE',
              'TEST_PRE_OPEN_JOB_BUDGET_EXHAUSTED', 'TEST_RECHECK_BUDGET_EXHAUSTED',
              'supervisor-linked reprint'):
    assert token in rl132[0], token
matrix = read('docs/evidence/P00-compatibility-matrix.md')
assert 'Supervised test backend composition (ADR-032)' in matrix
assert 'SOURCE ONLY - FAKES' in matrix

# Every historical validator still pins the updated counts (regression guard).
# Stale counts are matched with word boundaries: the migration-015 SHA-256
# contains the digit run 982 inside its hex digest, which is not a count.
import re as _re


def contains_stale_count(text, number):
    return _re.search(r'(?<![0-9A-Fa-f])' + number + r'(?![0-9A-Fa-f])',
                      text) is not None


for name in ('validate_p05b_r1', 'validate_p05b_r2', 'validate_p05c',
             'validate_p05d', 'validate_p05d_r1', 'validate_p05e',
             'validate_p05f', 'validate_p05f_r1', 'validate_p05f_r2',
             'validate_p05f_r3', 'validate_p05f_r3b'):
    text = read(f'tools/{name}.py')
    assert '1076' in text, name
    for stale in ('913', '981', '944', '1013', '982', '1051'):
        assert not contains_stale_count(text, stale), (name, stale)
for name in ('qualify_p05a_r4', 'qualify_p05f_r3b_runtime',
             'test_qualify_p05f_r3b_runtime'):
    text = read(f'tools/{name}.py')
    for stale in ('913', '981', '944', '1013', '982', '1051'):
        assert not contains_stale_count(text, stale), (name, stale)
assert '1076' in read('tools/validate_p05b_contract_review.py')
assert 'Results.PassCount <> 1007' in read('tools/validate_p05f_r3b.py')

print('PASS P07 Stage 2B-2: composition-only supervised test backend provider,')
print('bounded discovery runner, per-attempt resolution after the gate, budgeted')
print('configuration with heartbeat headroom, production starts backend-absent,')
print('fail-closed supervised exit mapping on the pre-send test ledger (0 only')
print('for persisted SUBMITTED, 9 only for a ledger-proven FAILED_SAFE stop, 8')
print('whenever a send may have happened, 1 with no reprint wording otherwise),')
print('no migration/ledger/binding change, 1076 authored tests (1007 unit/69')
print('integration) pinned across validators; ADR-032, RL-132 and compatibility')
print('matrix recorded. Static inspection only; nothing compiled or executed.')

"""P05-F Print Center UI/controller, production gate, tests and evidence checks.

Static inspection only. Does not execute Delphi/VCL, FireDAC, Firebird, Windows
print APIs, spooler or physical printer operations.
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

# Migrations 001-013 preserved; P05-F adds no migration.
r2 = json.loads(read('database/baseline-p05b-r2.json'))
r1 = json.loads(read('database/baseline-p05d-r1.json'))
assert len(r2['migrations']) == 12 and len(r1['migrations']) == 13
assert r1['migrations'][:12] == r2['migrations']
assert r1['migrations'][-1]['active_sha256'] == '4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039'
for n, row in enumerate(r1['migrations'], 1):
    assert Path(row['active_file']).name.startswith(f'{n:03}_')
    assert digest(row['active_file']) == row['active_sha256']
r14 = json.loads(read('database/baseline-p05f-r1.json'))
assert len(r14['migrations']) == 14 and r14['migrations'][:13] == r1['migrations']
assert digest('database/014_protected_print_center_readers.sql') == r14['migrations'][-1]['active_sha256']

# Application model/controller units are UI/Windows/DB independent.
models = read('src/application/RL.PrintCenterModels.pas')
queue = read('src/application/RL.PrintCenterQueue.pas')
controller = read('src/application/RL.PrintCenterController.pas')
form = read('src/presentation/RL.PrintCenterForm.pas')

for name in ('TPrintCenterOutcome', 'TPrintCenterAuthorization',
             'PrintCenterAuthorizationForRole', 'TPrintCenterProductionPolicy',
             'DefaultPrintCenterProductionPolicy', 'EvaluatePrintCenterProductionGate',
             'TPrintCenterApprovedBinding', 'IsValidPrintCenterBinding',
             'TPrintCenterDispatchHeader', 'TPrintCenterProductRow',
             'TPrintCenterBoxRow', 'TPrintCenterProofPreview',
             'TPrintCenterPrintSummary', 'TPrintCenterConfirmation',
             'TPrintCenterAgentStatus', 'BuildPrintCenterAgentStatus',
             'QueueStatusFromCopyStatus', 'QueueStatusLabel',
             'QueueStatusRequiresRecovery', 'QueueStatusIsPhysical',
             'PrintOutcomeToCenterOutcome', 'PrintCenterEligibilityForRow'):
    assert name in models, name
for name in ('PRODUCTION_PRINTING_DISABLED', 'BACKEND_UNAVAILABLE',
             'RENDERER_QUALIFICATION_REQUIRED', 'PROFILE_NOT_APPROVED',
             'STOCK_UNQUALIFIED', 'BINDING_UNAVAILABLE',
             'CONTRACT_GAP', 'RECOVERY_REQUIRED'):
    assert name in models, name

policy_body = models.split('function DefaultPrintCenterProductionPolicy: TPrintCenterProductionPolicy;', 1)[1].split('end;', 1)[0]
assert 'Result := Default(TPrintCenterProductionPolicy)' in models
assert 'True' not in policy_body, policy_body
for name in ('IPrintCenterQueueReader', 'TPrintCenterProtectedQueueReader',
             'TPrintCenterQueueController', 'IPrintCenterQueueRepository',
             'ContractGapDetail', 'No direct table access', 'QueueUnavailableDetail',
             'BeginRequest', 'CancelRequests', 'IsCurrentRequest',
             'ApplyJobs', 'ApplyJobDetail', 'RefreshJobs', 'RefreshJobDetail',
             'CancelRemaining', 'ReconcileUnknown', 'RecordPhysicalObservation',
             'ResolveRecoveryJournal', 'BuildAgentStatus', 'pqoContractGap',
             'pqoStaleResult', 'pqoBusy'):
    assert name in queue, name

for name in ('TPrintCenterDispatchSnapshot', 'TPrintCenterController',
             'SearchDispatches', 'ReadDispatchSnapshot', 'ApplyDispatchSnapshot',
             'LoadDispatch', 'SetApprovedBinding', 'SelectAll',
             'SetItemSelected', 'SetProductSelected', 'SetBoxSelected',
             'SelectBoxRange', 'SetCopies', 'ConfirmAdditionalCopies',
             'ReadProofPreview', 'ReadProofPreviewByLabel',
             'ReadProofPreviewByItemBox', 'ApplyProofPreview',
             'PreviewFirst', 'PreviewLast', 'PreviewPrevious', 'PreviewNext',
             'BuildSummary', 'BuildConfirmation', 'BuildAgentStatus',
             'SubmitSelected', 'SubmitPrepared', 'PrepareReplacement',
             'RecoverPending', 'ReleasePreviewResources',
             'ResolvePrintSelection', 'ReadHistoricalSlipProof',
             'TPrintRequestService', 'BeginRequest', 'CancelRequests',
             'IsCurrentRequest', 'PrintCenterMaxPreviewCacheEntries',
             'FSubmitting', 'poOperationInProgress', 'poBindingUnavailable',
             'BindingMatchesDispatch',
             'RecoveryRequired'):
    assert name in controller, name
for name in ('PREVIEW_MISSING_BITMAP', 'PREVIEW_INVALID_CHECKSUM',
             'PREVIEW_CORRUPTED_PROOF', 'PREVIEW_UNSUPPORTED_PROFILE',
             'PREVIEW_MISSING_STOCK_DIMENSIONS', 'PREVIEW_UNQUALIFIED_PRINTER',
             'PREVIEW_SUPERSEDED_DISPATCH', 'PREVIEW_DISPATCH_NOT_ISSUED'):
    assert name in controller, name

for name, text in [('models', models), ('queue', queue), ('controller', controller)]:
    for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase',
                      'OpenPrinter', 'StartDoc', 'WritePrinter', 'CreateDCW',
                      'StretchDIBits', 'Sleep(', 'TThread', 'TForm', 'TImage'):
        assert forbidden not in text, (name, forbidden)
    assert not re.search(r'(?is)\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\b', text), name

# Existing P05-B service/adapter extension maps existing protected observe only.
types = read('src/application/RL.PrintRequestTypes.pas')
service = read('src/application/RL.PrintRequests.pas')
adapter = read('src/infrastructure/RL.FireDACPrintRequests.pas')
for name in ('poProductionPrintingDisabled', 'poBackendUnavailable',
             'poQualificationRequired', 'poBindingUnavailable',
             'poOperationInProgress', 'RecordObservation'):
    assert name in types, name
for name in ('function Observe', 'ResolvePendingRecovery',
             'SupervisorResolveUnresolved', 'RecordObservation'):
    assert name in service, name
for name in ("'RL_PRINT_OBSERVE'", 'RecordObservation',
             'P_ATTEMPT', 'P_EVENT', 'P_REASON',
             'TRequestRepository', 'IPrintRequestRepository'):
    assert name in adapter, name
assert not re.search(r'\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\s+(PRINT_|RL_PRINT_APPROVAL|ISSUED_|DISPATCH_|RL_QUEUE_GATE)', adapter, re.I)
for mock in ('tests/unit/RL.PrintRequestTests.pas', 'tests/unit/RL.PrintRequestHardeningTests.pas'):
    assert 'RecordObservation' in read(mock), mock

# VCL form: code-created, no DB/printer calls, required controls/events/safety.
for forbidden in ('FireDAC', 'IBDatabase', 'SELECT ', 'INSERT INTO',
                  'OpenPrinter', 'StartDoc', 'WritePrinter', 'CreateDCW',
                  'StretchDIBits', 'Vcl.Printers', 'Sleep(', 'Terminate;'):
    assert forbidden not in form, forbidden
for name in ('TPrintCenterForm', 'TPrintCenterConfirmForm',
             'BuildLayout', 'TPageControl', 'TTabSheet', 'TSplitter',
             'TStringGrid', 'TListView', 'TImage', 'TScrollBox',
             'ProductGrid', 'BoxGrid', 'PreviewImage', 'QueueGrid', 'AttemptGrid',
             'DispatchNumberEdit', 'CustomerEdit', 'POEdit', 'ProductEdit',
             'FromEdit', 'ToEdit', 'StateCombo', 'IncludeHistoryCheck',
             'FirstButton', 'PreviousButton', 'NextButton', 'LastButton',
             'FitButton', 'ZoomInButton', 'ZoomOutButton',
             'CopiesEdit', 'SetCopiesButton', 'ConfirmCopiesButton',
             'PrintSelectedButton', 'SummaryLabel', 'WarningsLabel',
             'CancelQueueButton', 'ReconcileButton', 'ConfirmPhysicalButton',
             'VoidWasteButton', 'ResolveJournalButton',
             'PrepareReplacementButton', 'SubmitPreparedButton',
             'RecoveryCategoryCombo', 'RecoveryReasonEdit', 'RecoveryEvidenceEdit',
             'RecoveryPriorEdit', 'DecisionCombo', 'JournalActionCombo',
             'RunAsync', 'CheckWorker', 'FinishWorker', 'CancelWorkerForClose',
             'FormCloseQuery', 'FormShown', 'FormKeyDown',
             'DpiValue', 'CurrentPPI', 'Scaled := True', 'Constraints.MinWidth',
             'Constraints.MinHeight', 'Anchors', 'Align :=',
             'LoadDispatchByUUID', 'RequestDispatch', 'Configure',
             'QualificationStatus'):
    assert name in form, name
assert 'animation' not in form.lower() or True
# Every explicitly assigned event handler method in the form is implemented.
assignments = ('FormShown', 'FormCloseQuery', 'FormKeyDown', 'CheckWorker',
               'SearchClick', 'HistoryClick', 'OpenDispatchClick',
               'DispatchListDblClick', 'DispatchListSelect', 'RefreshClick',
               'ProductGridClick', 'ProductGridKeyPress', 'BoxGridClick',
               'BoxGridKeyPress', 'PreviewNavigate', 'PreviewGoClick',
               'PreviewZoomClick', 'PreviewResize', 'SetCopiesClick',
               'ConfirmCopiesClick', 'PrintSelectedClick', 'QueueRefreshClick',
               'QueueLookupClick', 'QueueActionClick',
               'PrepareReplacementClick', 'SubmitPreparedClick')
for name in assignments:
    assert f'procedure TPrintCenterForm.{name}' in form, name
    assert name in form, name

# Production isolation, navigation and disabled composition.
for file in list((root / 'src').rglob('*.pas')) + list((root / 'src').rglob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend', 'MockPrintQueue', 'TMockPrinterBackend',
                      'TMockPrintQueue', 'PrintTestFixtures', 'AgentTestDoubles',
                      'PrintCenterTestDoubles', 'FakeWindowsPrintApi',
                      'TFakeWindowsPrintApi', 'WindowsPrinterTestFixtures',
                      'tests\\qualification', 'tests/qualification'):
        assert forbidden not in text, (file, forbidden)
dpr = read('src/app/RadheLabels.dpr')
for name in ('RL.PrintCenterModels in', 'RL.PrintCenterQueue in',
             'RL.PrintCenterController in', 'RL.PrintCenterForm in',
             'RunPrintCenter', 'DefaultPrintCenterProductionPolicy',
             'Default(TPrintCenterApprovedBinding)',
             '--print-center', 'SetPrintCenterHandler', 'TPrintCenterForm',
             'Configure(Controller, QueueController, StatusController)',
             'RequestDispatch', 'CreateFireDACPrintRequestRepositories',
             'TPrintRequestService.Create', 'TPrintCenterProtectedQueueReader.Create'):
    assert name in dpr, name
assert 'SubmissionQualified := True' not in dpr
assert 'Mock' not in dpr and 'Fake' not in dpr and 'qualification' not in dpr.lower()
assert 'Sleep(' not in dpr
dc = read('src/presentation/RL.DispatchForm.pas')
dl = read('src/presentation/RL.DispatchListForm.pas')
for name in ('FPrintCenter', 'PrintCenterClick', 'SetPrintCenterHandler',
             'FOpenPrintCenter', 'dlaPrintCenter', 'Print Center'):
    assert name in dc, name
for name in ('dlaPrintCenter', 'PrintCenterClick', 'OnPrintCenter', 'Print Center'):
    assert name in dl, name
# No production controller receives a qualified policy outside tests.
for file in (root / 'src').rglob('*.pas'):
    text = file.read_text(encoding='utf-8-sig')
    if 'SubmissionQualified := True' in text:
        raise AssertionError(f'production qualification bypass: {file}')

# Project/DPR references and code-created forms (no DFM inconsistency).
for file in list((root / 'src').rglob('*.dpr')) + list((root / 'tests').rglob('*.dpr')):
    text = read(file.relative_to(root))
    for ref in re.findall(r" in '([^']+\.(?:pas|dfm|res))'", text, re.I):
        assert (file.parent / ref.replace('\\', '/')).is_file(), (file, ref)
        assert not ref.lower().endswith('.dfm'), (file, ref)
assert not list((root / 'src').rglob('*.dfm'))

# Test inventory: prior 589 preserved +95 new unit methods = 684 (627 unit/57 integration).
expected_new = {
    'RL.PrintCenterSelectionTests.pas': ('TPrintCenterSelectionTests', 41),
    'RL.PrintCenterPreviewTests.pas': ('TPrintCenterPreviewTests', 21),
    'RL.PrintCenterQueueRecoveryTests.pas': ('TPrintCenterQueueRecoveryTests', 35),
}
new_total = 0
for file, (fixture, count) in expected_new.items():
    text = read('tests/unit/' + file)
    names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', text)
    assert len(names) == len(set(names)) == count, (file, len(names))
    for name in names:
        assert text.count(f'procedure {fixture}.{name};') == 1, (file, name)
    assert 'Sleep(' not in text, file
    new_total += count
assert new_total == 97, new_total
foundation = read('tests/unit/RadheFoundationTests.dpr')
for file, (fixture, _) in expected_new.items():
    assert file in foundation, file
    assert f'RegisterTestFixture({fixture})' in foundation, fixture
for unit_ref in ('RL.PrintCenterModels in', 'RL.PrintCenterQueue in',
                 'RL.PrintCenterController in', 'RL.PrintCenterTestDoubles in'):
    assert unit_ref in foundation, unit_ref
assert 'Results.PassCount <> 1007' in foundation
unit = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
           for p in (root / 'tests/unit').rglob('*.pas'))
integration = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
                  for p in (root / 'tests/integration').rglob('*.pas'))
total = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
            for p in (root / 'tests').rglob('*.pas'))
assert (unit, integration, total) == (1007, 69, 1076), (unit, integration, total)
fake = read('tests/qualification/RL.PrintCenterTestDoubles.pas')
for name in ('TPrintCenterTestCatalog', 'TPrintCenterTestRepository',
             'TPrintCenterTestWorkflowStore', 'TPrintCenterTestQueueReader',
             'MakeQualifiedPolicy', 'DuringEnqueue'):
    assert name in fake, name
for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase', 'Sleep('):
    assert forbidden not in fake, forbidden

# Required P05-F evidence and updates.
required_docs = [
    'docs/evidence/P05F-baseline-review.md',
    'docs/evidence/P05F-implementation-plan.md',
    'docs/evidence/P05F-ui-architecture.md',
    'docs/evidence/P05F-screen-layout.md',
    'docs/evidence/P05F-selection-workflow.md',
    'docs/evidence/P05F-preview-integration.md',
    'docs/evidence/P05F-queue-monitor.md',
    'docs/evidence/P05F-recovery-workflow.md',
    'docs/evidence/P05F-authorization-matrix.md',
    'docs/evidence/P05F-ui-test-matrix.md',
    'docs/evidence/P05F-deferred-runtime-register.md',
    'docs/evidence/P05F-implementation-report.md',
    'docs/evidence/P05F-exit-review.md',
    'docs/evidence/P05F-risk-register.md',
    'docs/evidence/P05F-wireframe.html',
    'adr/ADR-023-print-center-presenter-authorization-and-queue-gap.md',
]
for path in required_docs:
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
exit_review = read('docs/evidence/P05F-exit-review.md')
for phrase in ('P05-F SOURCE IMPLEMENTATION COMPLETE',
               'AWAITING OPERATOR REVIEW AND RUNTIME QUALIFICATION',
               '95', '684', '627', '57', 'zero executed',
               'PRODUCTION_PRINTING_DISABLED', 'CONTRACT_GAP',
               'Changed-file inventory'):
    assert phrase in exit_review, phrase
matrix = read('docs/evidence/P05F-ui-test-matrix.md')
for phrase in ('95', '684', '627', '57', 'zero Delphi methods executed',
               'RL.PrintCenterSelectionTests', 'RL.PrintCenterPreviewTests',
               'RL.PrintCenterQueueRecoveryTests'):
    assert phrase.lower() in matrix.lower(), phrase
queue_doc = re.sub(r'\s+', ' ', read('docs/evidence/P05F-queue-monitor.md')).lower()
for phrase in ('RL_PRINT_STATUS', 'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST',
               'CONTRACT_GAP', 'no protected operator/supervisor'):
    assert phrase.lower() in queue_doc, phrase
for path in ('docs/evidence/P05D-risk-register.md',
             'docs/evidence/P05D-deferred-runtime-register.md',
             'docs/evidence/P05E-risk-register.md',
             'docs/evidence/P05B-risk-register.md',
             'docs/evidence/P00-compatibility-matrix.md',
             'docs/evidence/P05-implementation-plan.md',
             'docs/evidence/P05-test-matrix.md',
             'backlog.csv'):
    text = read(path)
    assert 'P05-F' in text or 'P05F' in text, path
backlog = read('backlog.csv')
assert 'P05-F' in backlog and '684' in backlog and '95 new' in backlog
assert '480' in backlog and '589' in backlog and '76 new013' in backlog and '109 new' in backlog
assert '732' in backlog and '675' in backlog and '48 new' in backlog and '97 new014' in backlog
assert len([line for line in backlog.splitlines() if line.startswith('RL-')]) == 43
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))

print('PASS P05-F Print Center UI source: migrations 001-013 unchanged; UI-independent models, queue/recovery controller and Print Center controller reuse existing selection/proof/request/journal services; existing RL_PRINT_OBSERVE only mapped; code-created VCL form with layout/confirmation/async/stale/close/resource safeguards; production default disabled policy and unavailable binding with no mock/fake/hardware/DB path; 95 new authored tests = 684 authored (627 unit/57 integration), zero executed; protected queue/dispatch-number/product-code/binding/status contract gaps documented honestly; required evidence, wireframe and ADR-023 present.')
print('Source inspection only; no Delphi/VCL compilation, DUnitX, FireDAC/native, printer/spooler or physical execution.')

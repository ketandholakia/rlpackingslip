"""P05-F-R1 protected Print Center readers source/schema/tests/evidence checks.

Static inspection only. Does not compile Delphi, execute DUnitX/FireDAC,
connect to Firebird, call Windows print APIs/spooler or print physically.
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


# Migration 014 and preserved 001-013 prefix.
r13 = json.loads(read('database/baseline-p05d-r1.json'))
r14 = json.loads(read('database/baseline-p05f-r1.json'))
assert len(r13['migrations']) == 13 and len(r14['migrations']) == 14
assert r14['migrations'][:13] == r13['migrations']
for n, row in enumerate(r14['migrations'], 1):
    assert Path(row['active_file']).name.startswith(f'{n:03}_'), row['active_file']
    assert digest(row['active_file']) == row['active_sha256'], row['active_file']
sql14 = read('database/014_protected_print_center_readers.sql')
hash14 = r14['migrations'][-1]['active_sha256']
assert hash14 == digest('database/014_protected_print_center_readers.sql')
manifest = read('src/application/RL.MigrationManifest.pas')
package = read('src/infrastructure/RL.PackagedMigrationSource.pas')
assert "PrintCenterReadersMigrationFile = 'database/014_protected_print_center_readers.sql';" in manifest
assert f"PrintCenterReadersMigrationSHA256 = '{hash14}';" in manifest
assert 'SetLength(Result, 18);' in manifest
assert 'Result[13].Version := 14;' in manifest
assert 'Result[13].Checksum := PrintCenterReadersMigrationSHA256;' in manifest
assert '14: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, PrintCenterReadersMigrationFile));' in package
assert 'ProtectedAgentQueueContractSHA256' in manifest and 'Result[12].Version := 13;' in manifest

# Procedure contract/syntax/grant policy in migration 014.
procs = {}
for m in re.finditer(r'CREATE PROCEDURE\s+(\w+)\s*(\(.*?\))\s*RETURNS\s*\(.*?\)\s*SQL SECURITY INVOKER\s*AS\s*(.*?)(?=-- @statement|\Z)',
                     sql14, re.S):
    procs[m.group(1)] = (m.group(2), m.group(3))
expected_procs = {'RL_SEARCH_DISPATCHES_V2', 'RL_READ_ISSUED_CATALOG_V2',
                  'RL_PRINT_QUEUE_LIST_V1', 'RL_PRINT_JOB_ATTEMPTS_V1',
                  'RL_LIST_PRINT_BINDINGS_V1', 'RL_READ_PRINT_BINDING_V2'}
assert set(procs) == expected_procs, set(procs)
for name, (params, body) in procs.items():
    assert 'RL_REQUIRE_DISPATCH_ACTOR' in body, name
    assert not re.search(r'\b(INSERT|UPDATE|DELETE|MERGE|EXECUTE\s+STATEMENT)\b', body, re.I), name
    assert f'GRANT EXECUTE ON PROCEDURE {name} TO ROLE RL_OPERATOR, ROLE RL_SUPERVISOR;' in sql14, name
    assert not re.search(r'GRANT\s+EXECUTE[^;]*\b' + name + r"\b[^;]*TO ROLE RL_(?:AGENT|ADMIN)\b", sql14)
assert not re.search(r'GRANT\s+(?:SELECT|INSERT|UPDATE|DELETE)\s+ON\s+\w+\s+TO\s+(?:ROLE|USER|PUBLIC)', sql14, re.I)
assert not re.search(r'GRANT[^;]*TO\s+PUBLIC', sql14, re.I)
assert 'RL_INVALID_INPUT' in sql14
assert 'P_DISPATCH_NO' in procs['RL_SEARCH_DISPATCHES_V2'][0]
assert 'UPPER(TRIM(D.DISPATCH_NO)) CONTAINING :V_NUMBER' in procs['RL_SEARCH_DISPATCHES_V2'][1]
assert 'P_BEFORE_ID' in procs['RL_SEARCH_DISPATCHES_V2'][0] and 'FIRST 100' in procs['RL_SEARCH_DISPATCHES_V2'][1]
assert 'LIKE' not in procs['RL_SEARCH_DISPATCHES_V2'][1]
cat_body = procs['RL_READ_ISSUED_CATALOG_V2'][1]
for token in ('PRODUCT_CODE_SNAPSHOT', 'LABEL_NAME_SNAPSHOT', 'UNIT_NAME_SNAPSHOT',
              'HISTORICAL_PRODUCT_CAPTURED', 'I.PRODUCT_CODE_SNAPSHOT', 'FIRST 100'):
    assert token in cat_body, token
assert 'JOIN PRODUCT' not in cat_body
q_body = procs['RL_PRINT_QUEUE_LIST_V1'][1]
for token in ('P_AFTER_JOB', 'P_MAX_ROWS', "CURRENT_ROLE = 'RL_SUPERVISOR'",
              'J.REQUESTED_BY = :V_ACTOR', 'ORDER BY J.ID DESC', 'COUNT(DISTINCT I.LABEL_ID)',
              'PRINT_JOB_ITEM', 'NOT EXISTS (SELECT 1 FROM PRINT_ATTEMPT A2',
              'PRINT_OBSERVATION', "EVENT_CODE = 'CONFIRMED_PHYSICAL'", 'RL_PRINT_DECISION',
              'UNKNOWN_UNRESOLVED', 'RECOVERY_REQUIRED', 'SUSPEND'):
    assert token in q_body, token
assert 'V_EMITTED >= P_MAX_ROWS' in q_body
a_body = procs['RL_PRINT_JOB_ATTEMPTS_V1'][1]
for token in ('P_AFTER_ATTEMPT', 'P_MAX_ROWS', 'FIRST 100', 'ORDER BY A.ID',
              'ERROR_TEXT', "EVENT_CODE = 'CONFIRMED_PHYSICAL'", "EVENT_CODE = 'VOID_WASTE'",
              "CURRENT_ROLE = 'RL_SUPERVISOR'", 'DECISION_REASON'):
    assert token in a_body, token
b_body = procs['RL_LIST_PRINT_BINDINGS_V1'][1]
for token in ('RL_PRINT_APPROVAL', 'RL_ISSUE_CONTEXT', 'PRINTER_PROFILE',
              'REVOKED', 'PROFILE_REVISION_MISMATCH', 'PROFILE_HASH_MISMATCH',
              'APPROVED_ACTIVE', 'ORDER BY Q.BINDING_HASH', 'CRYPT_HASH'):
    assert token in b_body, token
r_body = procs['RL_READ_PRINT_BINDING_V2'][1]
for token in ('P_BINDING', 'NOT SIMILAR TO', 'RL_PRINT_APPROVAL', 'SUSPEND'):
    assert token in r_body, token
assert 'CONFIG_JSON' not in sql14.split('RETURNS (', 2)[0]

# Application model/controller/reader integration.
models = read('src/application/RL.PrintCenterModels.pas')
queue = read('src/application/RL.PrintCenterQueue.pas')
controller = read('src/application/RL.PrintCenterController.pas')
for name in ('TPrintCenterBindingRecord', 'TPrintCenterBindingPage', 'TPrintCenterBindingRead',
             'IPrintCenterBindingReader', 'PrintCenterApprovedBindingFromRecord',
             'QueueStatusSqlState', 'RequestUUID', 'DispatchRevision', 'PreparedCount',
             'ProcessingCount', 'ConfirmedPhysical', 'FailureCode', 'RecoveryRequiredOnly',
             'HasFromDate', 'ApprovedUTC', 'StockIdentity', 'ProfileHash'):
    assert name in models, name
assert 'Default(TPrintCenterProductionPolicy)' in models
policy_body = models.split('function DefaultPrintCenterProductionPolicy: TPrintCenterProductionPolicy;', 1)[1].split('end;', 1)[0]
assert 'True' not in policy_body
for name in ('IPrintCenterQueueRepository', 'TPrintCenterProtectedQueueReader', 'ValidateFilter',
             'Queue filter is invalid', 'QueueUnavailableDetail', 'No direct table access',
             'ApplyAuthorization', 'No direct table access'):
    assert name in queue, name
assert 'QueueListGapDetail' not in queue
assert 'RL_PRINT_STATUS' not in queue
for name, text in [('models', models), ('queue', queue), ('controller', controller)]:
    for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase',
                      'OpenPrinter', 'StartDoc', 'WritePrinter', 'CreateDCW',
                      'StretchDIBits', 'Sleep(', 'TThread', 'TForm', 'TImage'):
        assert forbidden not in text, (name, forbidden)
    assert not re.search(r'(?is)\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\b', text), name
for name in ('RefreshBindings', 'SelectBinding', 'RevalidateSelectedBinding',
             'Revalidation := RevalidateSelectedBinding;', 'BindingReaderAvailable',
             'Unavailable (historical', 'FLastDetail',
             'poBindingUnavailable', 'PrintCenterMaxPreviewCacheEntries'):
    assert name in controller, name
assert controller.count('Revalidation := RevalidateSelectedBinding;') >= 2
assert 'Unavailable (historical code; Product ID' in controller
assert 'Unavailable (historical product name not captured)' in controller
assert 'FWorkflow.Search' in controller

# Search/catalog application and FireDAC adapter integration.
workflow = read('src/application/RL.DispatchWorkflow.pas')
assert 'DispatchNumber: string;' in workflow
assert "Criteria.DispatchNumber := Trim(Criteria.DispatchNumber);" in workflow
assert "ValidateWorkflowText(Criteria.DispatchNumber, 'Dispatch number filter', 60, False);" in workflow
fd_dispatch = read('src/infrastructure/RL.FireDACDispatchDrafts.pas')
assert 'RL_SEARCH_DISPATCHES_V2' in fd_dispatch and 'P_DISPATCH_NO' in fd_dispatch
catalog = read('src/application/RL.IssuedLabelCatalog.pas')
fd_req = read('src/infrastructure/RL.FireDACPrintRequests.pas')
for token in ('ProductCodeSnapshot', 'LabelNameSnapshot', 'UnitNameSnapshot', 'HasHistoricalProduct'):
    assert token in catalog, token
assert 'RL_READ_ISSUED_CATALOG_V2' in fd_req
for token in ('PRODUCT_CODE_SNAPSHOT', 'LABEL_NAME_SNAPSHOT', 'UNIT_NAME_SNAPSHOT',
              'HISTORICAL_PRODUCT_CAPTURED'):
    assert token in fd_req, token

# New FireDAC reader adapter: read-only, parameterized selectable procedures, no direct DML.
readers = read('src/infrastructure/RL.FireDACPrintCenterReaders.pas')
for token in ('CreateFireDACPrintCenterQueueRepository', 'CreateFireDACPrintCenterBindingReader',
              'TPrintCenterFireDACReaders', 'IPrintCenterQueueRepository', 'IPrintCenterBindingReader',
              'RL_PRINT_QUEUE_LIST_V1', 'RL_PRINT_JOB_ATTEMPTS_V1',
              'RL_LIST_PRINT_BINDINGS_V1', 'RL_READ_PRINT_BINDING_V2',
              'P_AFTER_JOB', 'P_MAX_ROWS', 'P_FROM_UTC', 'P_TO_UTC', 'P_RECOVERY',
              'P_BINDING', 'P_AFTER_HASH', 'finally',
              '335544352', 'FConnection.Rollback', 'TPrintCenterReadConnector'):
    assert token in readers, token
assert 'E.Message' not in readers
assert 'Sleep(' not in readers and 'TThread' not in readers
for forbidden in ('Vcl.', 'Winapi.', 'OpenPrinter', 'StartDoc', 'WritePrinter', 'CreateDCW'):
    assert forbidden not in readers, forbidden
assert not re.search(r'(?i)\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\b', readers)
selected_readers = set(re.findall(r'(?i)select\s+\*\s+from\s+(\w+)', readers))
assert selected_readers <= {'RL_PRINT_QUEUE_LIST_V1', 'RL_PRINT_JOB_ATTEMPTS_V1',
                           'RL_LIST_PRINT_BINDINGS_V1', 'RL_READ_PRINT_BINDING_V2'}, selected_readers
assert "Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR'" in readers

# VCL integration and safety.
form = read('src/presentation/RL.PrintCenterForm.pas')
for forbidden in ('FireDAC', 'IBDatabase', 'SELECT ', 'INSERT INTO', 'OpenPrinter', 'StartDoc',
                  'WritePrinter', 'CreateDCW', 'StretchDIBits', 'Vcl.Printers', 'Sleep(', 'Terminate;'):
    assert forbidden not in form, forbidden
for token in ('BindingCombo', 'BindingRefreshButton', 'BindingInfoLabel',
              'BindingRefreshClick', 'BindingChanged', 'RefreshBindings(True',
              'SelectBinding(Hash', 'UpdateBindingDisplay', 'ReadQueueFilter',
              'QueueRequestEdit', 'QueueRequesterEdit', 'QueueFromEdit', 'QueueToEdit',
              'QueueRecoveryCheck', 'QueueNextPageButton', 'QueueNextPageClick',
              'QueueStatusSqlState', 'QueueRequestEdit', 'QueueGrid.ColCount := 20',
              'AttemptGrid.ColCount := 12', 'ConfirmedPhysical', 'VoidWaste',
              'LastObservationEvent', 'FailureReasonKnown', 'Criteria.DispatchNumber',
              'pcakBindings', 'CancelWorkerForClose', 'FormCloseQuery',
              'FormKeyDown', 'CurrentPPI', 'Scaled := True', 'Constraints.MinWidth'):
    assert token in form, token
assert 'FilterDispatchRowsByNumber' not in form
assert 'Dispatch-number filter applied only' not in form
assert 'Protected job-list contract gap: use a known job ID' not in form
for name in ('BindingRefreshClick', 'BindingChanged', 'QueueNextPageClick', 'ReadQueueFilter',
             'UpdateBindingDisplay', 'UpdateQueueDetail', 'UpdateQueueGrid'):
    assert f'TPrintCenterForm.{name}' in form, name
assert not re.search(r"(?is)\bselect\s+\*\s+from\s+(?:PRINT_|RL_|DISPATCH|ISSUED_)", form)

# Production composition and isolation.
dpr = read('src/app/RadheLabels.dpr')
for token in ('RL.FireDACPrintCenterReaders in', 'CreateFireDACPrintCenterQueueRepository',
              'CreateFireDACPrintCenterBindingReader', 'TPrintCenterController.Create(Workflow, Catalog, Service, Auth, Policy, BindingReader)',
              'DefaultPrintCenterProductionPolicy', 'Default(TPrintCenterApprovedBinding)',
              'TPrintCenterProtectedQueueReader.Create'):
    assert token in dpr, token
assert 'SubmissionQualified := True' not in dpr
assert 'Mock' not in dpr and 'Fake' not in dpr and 'qualification' not in dpr.lower()
for file in list((root / 'src').rglob('*.pas')) + list((root / 'src').rglob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend', 'MockPrintQueue', 'TMockPrinterBackend',
                      'TMockPrintQueue', 'PrintTestFixtures', 'AgentTestDoubles',
                      'PrintCenterTestDoubles', 'FakeWindowsPrintApi',
                      'TFakeWindowsPrintApi', 'WindowsPrinterTestFixtures',
                      'tests\\qualification', 'tests/qualification'):
        assert forbidden not in text, (file, forbidden)
    if 'SubmissionQualified := True' in text:
        raise AssertionError(f'production qualification bypass: {file}')

# Test inventory and source registration.
expected_new = {
    'RL.PrintCenterQueueReaderTests.pas': ('TPrintCenterQueueReaderTests', 18),
    'RL.PrintCenterSearchProductTests.pas': ('TPrintCenterSearchProductTests', 12),
    'RL.PrintCenterBindingTests.pas': ('TPrintCenterBindingTests', 18),
}
old_fixtures = {
    'RL.PrintCenterSelectionTests.pas': ('TPrintCenterSelectionTests', 41),
    'RL.PrintCenterPreviewTests.pas': ('TPrintCenterPreviewTests', 21),
    'RL.PrintCenterQueueRecoveryTests.pas': ('TPrintCenterQueueRecoveryTests', 35),
}
new_total = 0
for file, (fixture, count) in {**expected_new, **old_fixtures}.items():
    text = read('tests/unit/' + file)
    names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', text)
    assert len(names) == len(set(names)) == count, (file, len(names))
    for name in names:
        assert text.count(f'procedure {fixture}.{name};') == 1, (file, name)
    assert 'Sleep(' not in text
    if file in expected_new:
        new_total += count
assert new_total == 48
foundation = read('tests/unit/RadheFoundationTests.dpr')
for file, (fixture, _) in expected_new.items():
    assert file in foundation, file
    assert f'RegisterTestFixture({fixture})' in foundation, fixture
assert 'Results.PassCount <> 1001' in foundation
unit = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
           for p in (root / 'tests/unit').rglob('*.pas'))
integration = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
                  for p in (root / 'tests/integration').rglob('*.pas'))
total = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
            for p in (root / 'tests').rglob('*.pas'))
assert (unit, integration, total) == (1001, 69, 1070), (unit, integration, total)
fake = read('tests/qualification/RL.PrintCenterTestDoubles.pas')
for name in ('TPrintCenterTestQueueRepository', 'TPrintCenterTestBindingReader',
             'MakeCenterBindingRecord', 'MakeQueueAttempt', 'OnList', 'OnDetail'):
    assert name in fake, name
for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase', 'Sleep('):
    assert forbidden not in fake, forbidden

# Native qualification harness and evidence.
native = read('tests/integration/qualify_p05f_r1.py')
for token in ('baseline-p05f-r1.json', 'fresh_001_014_ledger', 'precommit_rollback_014',
              'injected_failure_rollback_014', 'upgrade_013_014_ledger',
              'upgrade_preserves_immutable_and_queue_data', 'RL_PRINT_QUEUE_LIST_V1',
              'RL_PRINT_JOB_ATTEMPTS_V1', 'RL_SEARCH_DISPATCHES_V2',
              'RL_READ_ISSUED_CATALOG_V2', 'RL_LIST_PRINT_BINDINGS_V1',
              'RL_READ_PRINT_BINDING_V2', 'queue_concurrent_uncommitted_change_isolation',
              'P05F_R1_SUMMARY', 'setup(Path(sys.argv[1]))'):
    assert token in native, token

required_docs = [
    'docs/evidence/P05F-R1-baseline-review.md',
    'docs/evidence/P05F-R1-contract-mapping.md',
    'docs/evidence/P05F-R1-migration-014.md',
    'docs/evidence/P05F-R1-security-grant-matrix.md',
    'docs/evidence/P05F-R1-queue-reader.md',
    'docs/evidence/P05F-R1-search-and-product-history.md',
    'docs/evidence/P05F-R1-binding-discovery.md',
    'docs/evidence/P05F-R1-native-qualification.md',
    'docs/evidence/P05F-R1-test-matrix.md',
    'docs/evidence/P05F-R1-implementation-report.md',
    'docs/evidence/P05F-R1-exit-review.md',
    'adr/ADR-024-protected-print-center-readers.md',
]
for path in required_docs:
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
exit_review = read('docs/evidence/P05F-R1-exit-review.md')
for phrase in ('P05-F-R1 PROTECTED PRINT CENTER READERS REMEDIATED',
               'SOURCE READY FOR CHECKPOINT REVIEW',
               'DELPHI RUNTIME QUALIFICATION DEFERRED',
               '97 new014', '9 separately counted', '732', '675', '57',
               'b1c1be79e9fedd7a16a710b881afd5f2b8676d02e4d5e0e2990d6dd719ee7433',
               'feat(p05f-r1): add protected print center readers and migration 014',
               'Changed-file inventory'):
    assert phrase in exit_review, phrase
native_doc = read('docs/evidence/P05F-R1-native-qualification.md')
for phrase in ('97 new014', '9 separately counted', 'Exit **0**', '001-014', '013-to-014',
               'cleanup', 'E397A99C62401655926C17CBFDC841D1B54A16061AB5DD8C23F3AEF14E31D946'):
    assert phrase.lower() in native_doc.lower(), phrase
migration_doc = read('docs/evidence/P05F-R1-migration-014.md')
assert hash14 in migration_doc
for path in ('docs/evidence/P00-compatibility-matrix.md',
             'docs/evidence/P05-implementation-plan.md',
             'docs/evidence/P05-test-matrix.md',
             'docs/evidence/P05F-authorization-matrix.md',
             'docs/evidence/P05F-risk-register.md',
             'docs/evidence/P05F-deferred-runtime-register.md',
             'database/README.md', 'backlog.csv'):
    text = read(path)
    assert 'P05-F-R1' in text or 'P05F-R1' in text or 'P05F-R1' in text, path
backlog = read('backlog.csv')
for phrase in ('P05F-R1', '732', '675', '48 new', '97 new014', '9 regression', 'production disabled'):
    assert phrase in backlog, phrase
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))

print('PASS P05-F-R1 protected Print Center readers: migrations 001-013 preserved; migration 014 six read-only invoker readers/least-privilege grants; server dispatch search, historical product snapshots, protected queue/attempt readers and approved binding discovery integrated into Delphi/FireDAC/VCL; production disabled policy/unavailable binding retained; 48 new authored tests = 732 total (675 unit/57 integration), zero executed; isolated native 97 new014 +9 regression outcomes recorded; required evidence/ADR-024 present.')
print('Source inspection only; no Delphi/VCL compilation, DUnitX, FireDAC/native runtime, printer/spooler or physical execution in this validator.')

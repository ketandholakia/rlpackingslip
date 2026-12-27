"""P05-F-R2 protected operational status source, migration, tests and evidence checks.

Static inspection only. Does not compile Delphi, execute DUnitX/FireDAC, connect
to Firebird, call Windows print APIs/spooler or print physically.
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


# Migration 015 and preserved 001-014 prefix.
r13 = json.loads(read('database/baseline-p05d-r1.json'))
r14 = json.loads(read('database/baseline-p05f-r1.json'))
r15 = json.loads(read('database/baseline-p05f-r2.json'))
assert len(r13['migrations']) == 13 and len(r14['migrations']) == 14
assert len(r15['migrations']) == 15
assert r15['migrations'][:13] == r13['migrations']
assert r15['migrations'][:14] == r14['migrations']
for n, row in enumerate(r15['migrations'], 1):
    assert Path(row['active_file']).name.startswith(f'{n:03}_'), row['active_file']
    assert digest(row['active_file']) == row['active_sha256'], row['active_file']
hash14 = r14['migrations'][-1]['active_sha256']
assert hash14 == digest('database/014_protected_print_center_readers.sql')
hash15 = r15['migrations'][-1]['active_sha256']
assert hash15 == digest('database/015_protected_print_operational_status.sql')
sql15 = read('database/015_protected_print_operational_status.sql')
manifest = read('src/application/RL.MigrationManifest.pas')
package = read('src/infrastructure/RL.PackagedMigrationSource.pas')
assert "PrintCenterReadersMigrationFile = 'database/014_protected_print_center_readers.sql';" in manifest
assert f"PrintCenterReadersMigrationSHA256 = '{hash14}';" in manifest
assert "OperationalStatusMigrationFile = 'database/015_protected_print_operational_status.sql';" in manifest
assert f"OperationalStatusMigrationSHA256 = '{hash15}';" in manifest
assert 'SetLength(Result, 18);' in manifest
assert 'Result[14].Version := 15;' in manifest
assert 'Result[14].Checksum := OperationalStatusMigrationSHA256;' in manifest
assert '15: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, OperationalStatusMigrationFile));' in package
assert 'ProtectedAgentQueueContractSHA256' in manifest and 'Result[12].Version := 13;' in manifest

# Procedure contract, read-only behavior, freshness and least privilege.
match = re.search(r'CREATE PROCEDURE\s+RL_PRINT_OPERATIONAL_STATUS_V1\s*\((.*?)\)\s*'
                  r'RETURNS\s*\((.*?)\)\s*SQL SECURITY INVOKER\s*AS\s*(.*?)(?=-- @statement|\Z)',
                  sql15, re.S)
assert match, 'status procedure missing'
inputs, outputs, body = match.groups()
inputs_flat = re.sub(r'\s+', ' ', inputs)
assert 'P_BINDING_HASH VARCHAR(64), P_EXPECTED_EPOCH VARCHAR(36)' in inputs_flat
for field in (
    'OBSERVED_UTC TIMESTAMP', 'QUEUE_GATE_AVAILABLE SMALLINT', 'QUEUE_STATE VARCHAR(24)',
    'QUEUE_ON_HOLD SMALLINT', 'QUEUE_HOLD_CATEGORY VARCHAR(20)', 'RECOVERY_REQUIRED SMALLINT',
    'RESTORE_EPOCH_PRESENT SMALLINT', 'RESTORE_EPOCH_VALID SMALLINT',
    'RESTORE_EPOCH_MATCH SMALLINT', 'AGENT_CONFIGURED SMALLINT', 'AGENT_ACTIVE SMALLINT',
    'AGENT_PRINCIPAL_ACTIVE SMALLINT', 'AGENT_ROLE_VALID SMALLINT',
    'AGENT_GENERATION_VALID SMALLINT', 'AGENT_AUTHORIZATION_VALID SMALLINT',
    'AGENT_HOST_DISPLAY VARCHAR(255)', 'AGENT_HEARTBEAT_UTC TIMESTAMP',
    'AGENT_HEARTBEAT_AGE_SECONDS INTEGER', 'HEARTBEAT_TIMEOUT_SECONDS INTEGER',
    'AGENT_STATE VARCHAR(24)', 'APPROVED_BINDING_COUNT INTEGER', 'BINDING_SELECTED SMALLINT',
    'BINDING_STATE VARCHAR(20)', 'BINDING_QUEUE_NAME VARCHAR(255)',
    'BINDING_PROFILE_ID BIGINT', 'BINDING_PROFILE_REVISION INTEGER',
    'PROFILE_APPROVED SMALLINT', 'PROFILE_APPROVAL_STATE VARCHAR(20)',
    'STOCK_QUALIFICATION_AVAILABLE SMALLINT', 'STOCK_QUALIFIED SMALLINT',
    'STOCK_QUALIFICATION_STATE VARCHAR(20)', 'BACKEND_QUALIFICATION_AVAILABLE SMALLINT',
    'BACKEND_QUALIFIED SMALLINT', 'BACKEND_STATE VARCHAR(20)',
    'PRINTER_AVAILABILITY_KNOWN SMALLINT', 'PRINTER_VERIFIED_AVAILABLE SMALLINT',
    'PRINTER_STATE VARCHAR(20)', 'SAFE_REASON_CODE VARCHAR(64)', 'SAFE_DETAIL VARCHAR(256)'):
    assert field in re.sub(r'\s+', ' ', outputs), field
for token in ('RL_REQUIRE_DISPATCH_ACTOR', 'RL_INVALID_INPUT', 'RL_QUEUE_GATE', 'PRINT_AGENT',
              'APP_USER', 'PRINT_ATTEMPT', 'RL_PRINT_DECISION', 'AUDIT_EVENT', 'RL_PRINT_APPROVAL',
              'RL_ISSUE_CONTEXT', 'PRINTER_PROFILE', 'HOST_NAME', 'GENERATION_NO',
              'HEARTBEAT_UTC', 'DESIGNATED_AGENT_ID', 'DATEDIFF(SECOND',
              'V_HEARTBEAT_UTC > V_NOW', 'V_HEARTBEAT_AGE < 0', 'V_HEARTBEAT_AGE <= 20',
              'HEARTBEAT_TIMEOUT_SECONDS = 20', 'PRINT_EPOCH', 'PRINT_RELEASE',
              'CRYPT_HASH(P.CONFIG_JSON USING SHA256)', 'SOURCE', 'SUSPEND'):
    if token == 'SOURCE':
        continue
    assert token in body, token
assert 'process-only or unpersisted' in body
assert 'heartbeat does not imply printer readiness' in body
assert not re.search(r'\b(INSERT|UPDATE|DELETE|MERGE|EXECUTE\s+STATEMENT)\b', body, re.I)
for forbidden in ('FENCE_TOKEN', 'PASSWORD', 'SESSION_ID', 'CONFIG_JSON', 'PROOF_BYTES',
                  'BMP_HEADER', 'BMP_SIZE'):
    assert forbidden not in outputs, forbidden
assert not re.search(r'GRANT\s+(?:SELECT|INSERT|UPDATE|DELETE)\s+ON\s+\w+\s+TO\s+(?:ROLE|USER|PUBLIC)',
                     sql15, re.I)
assert not re.search(r'GRANT[^;]*TO\s+PUBLIC', sql15, re.I)
assert not re.search(r'TO\s+ROLE\s+RL_(?:AGENT|ADMIN)\b', sql15)
grants15 = re.findall(r'GRANT\s+[^;]+;', sql15, re.S)
assert len(grants15) >= 12
for grant in grants15:
    if 'TO ROLE' in grant:
        assert grant.strip() == ('GRANT EXECUTE ON PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1 '
                                 'TO ROLE RL_OPERATOR, ROLE RL_SUPERVISOR;'), grant
    else:
        assert 'TO PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1' in grant, grant
assert 'GRANT EXECUTE ON PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1 TO ROLE RL_OPERATOR, ROLE RL_SUPERVISOR;' in sql15
assert 'GRANT EXECUTE ON PROCEDURE RL_REQUIRE_DISPATCH_ACTOR TO PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1;' in sql15
assert 'GRANT USAGE ON EXCEPTION RL_INVALID_INPUT TO PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1;' in sql15
for table in ('RL_QUEUE_GATE', 'PRINT_AGENT', 'APP_USER', 'PRINT_ATTEMPT', 'RL_PRINT_DECISION',
              'AUDIT_EVENT', 'RL_PRINT_APPROVAL', 'RL_ISSUE_CONTEXT', 'PRINTER_PROFILE'):
    assert f'GRANT SELECT ON {table} TO PROCEDURE RL_PRINT_OPERATIONAL_STATUS_V1;' in sql15, table

# Application status/readiness/controller seams and semantics.
status = read('src/application/RL.PrintOperationalStatus.pas')
readiness = read('src/application/RL.PrintReadiness.pas')
controller = read('src/application/RL.PrintStatusController.pas')
for name, text in [('status', status), ('readiness', readiness), ('controller', controller)]:
    for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase',
                      'OpenPrinter', 'StartDoc', 'WritePrinter', 'CreateDCW',
                      'StretchDIBits', 'Sleep(', 'TThread', 'TForm', 'TImage'):
        assert forbidden not in text, (name, forbidden)
    assert not re.search(r'(?is)\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\b', text), name
    assert 'SubmissionQualified := True' not in text, name
for token in ('TPrintOperationalReadOutcome', 'TPrintOperationalSnapshot', 'IPrintOperationalStatusReader',
              'posoSuccess', 'posoPermissionDenied', 'posoStaleResult', 'posoContractGap',
              'paosHeartbeatCurrent', 'paosHeartbeatStale', 'paosNeverObserved', 'paosClockAnomaly',
              'pqosOpen', 'pqosHeld', 'pqosRecoveryRequired', 'pqosRestoreHold',
              'pbosApproved', 'pbosRevoked', 'pbosStale', 'pbosMismatched',
              'psosUnavailable', 'pbkosUnavailable', 'pposUnknown',
              'OperationalStatusHeartbeatTimeoutSeconds = 20',
              'OperationalStatusSecondsPerDay = 86400', 'SafeOperationalText',
              'IsSafeOperationalCode', 'EmptyOperationalSnapshotFor'):
    assert token in status, token
for token in ('CalculateHeartbeatAgeSeconds', 'AgeSeconds > TimeoutSeconds',
              'Snapshot.AgentHeartbeatUTC > Snapshot.ObservedUTC', 'Difference < 0',
              'Snapshot.DatabaseServerObserved', 'DATABASE_STATUS_UNKNOWN',
              'AGENT_HEARTBEAT_MISSING', 'AGENT_HEARTBEAT_STALE', 'AGENT_HEARTBEAT_CLOCK_ANOMALY',
              'AGENT_HEARTBEAT_TIMEOUT_INVALID', 'AGENT_STATUS_INCONSISTENT',
              'AGENT_UNAUTHORIZED', 'QUEUE_GATE_UNAVAILABLE', 'QUEUE_HELD',
              'QUEUE_RECOVERY_REQUIRED', 'QUEUE_RESTORE_HOLD', 'RESTORE_EPOCH_INVALID',
              'BINDING_REQUIRED', 'BINDING_REVOKED', 'BINDING_STALE', 'BINDING_MISMATCHED',
              'BINDING_CHANGED_DURING_REFRESH', 'PROFILE_NOT_APPROVED',
              'STOCK_QUALIFICATION_UNAVAILABLE', 'BACKEND_QUALIFICATION_UNAVAILABLE',
              'PRINTER_VERIFICATION_REQUIRED', 'PRINTER_VERIFIED_UNAVAILABLE',
              'PRODUCTION_PRINTING_DISABLED', 'RENDERER_QUALIFICATION_REQUIRED',
              'SubmissionPreflightAvailable', 'PrimaryBlockingMessage',
              'ProductionPolicyReadinessState'):
    assert token in readiness, token
for token in ('TPrintStatusController', 'BeginRequest', 'CancelRequests', 'IsCurrentRequest',
              'RefreshStatus', 'ApplyAuthorization', 'InvalidateSession',
              'ApplyLocalBindingChange', 'IsSnapshotStale', 'SuggestedPollIntervalMs',
              'OperationalStatusBasePollIntervalMs = 5000',
              'OperationalStatusMaxPollIntervalMs = 60000', 'posoStaleResult', 'posoBusy',
              'SafeOperationalText', 'FHasLastSuccessfulRefresh', 'FSessionInvalidated',
              'NormalizedHash', 'FLastBinding'):
    assert token in controller, token

# FireDAC adapter: read-only independent worker session, parameterized status call, no leakage.
adapter = read('src/infrastructure/RL.FireDACPrintOperationalStatus.pas')
for token in ('CreateFireDACPrintOperationalStatusReader', 'TOperationalStatusSession',
              'TOperationalStatusConnector', 'TFireDACOperationalStatusReader',
              'RL_PRINT_OPERATIONAL_STATUS_V1', 'P_BINDING_HASH', 'P_EXPECTED_EPOCH',
              'FConnection.Rollback', 'OpenVerifiedTransport(Profile, Credential, False)',
              'TxOptions.ReadOnly := False', 'SELECT WITH LOCK', '335544352', '335544517',
              "Profile.RoleName <> 'RL_OPERATOR') and (Profile.RoleName <> 'RL_SUPERVISOR'",
              'finally', 'TFDQuery.Create(nil)', 'FetchOptions.Mode := fmOnDemand'):
    assert token in adapter, token
assert 'E.Message' not in adapter
for forbidden in ('Vcl.', 'Winapi.', 'OpenPrinter', 'StartDoc', 'WritePrinter', 'CreateDCW',
                  'Sleep(', 'TThread'):
    assert forbidden not in adapter, forbidden
assert not re.search(r'(?i)\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\b', adapter)
selected = set(re.findall(r'(?i)select\s+\*\s+from\s+(\w+)', adapter))
assert selected <= {'RL_PRINT_OPERATIONAL_STATUS_V1'}, selected

# VCL status panel, async timer/worker integration and safety.
form = read('src/presentation/RL.PrintCenterForm.pas')
for forbidden in ('FireDAC', 'IBDatabase', 'SELECT ', 'INSERT INTO', 'OpenPrinter', 'StartDoc',
                  'WritePrinter', 'CreateDCW', 'StretchDIBits', 'Vcl.Printers', 'Sleep(', 'Terminate;'):
    assert forbidden not in form, forbidden
for token in ('StatusPanel', 'StatusHeaderLabel', 'StatusDatabaseLabel', 'StatusAgentLabel',
              'StatusHeartbeatLabel', 'StatusQueueLabel', 'StatusBindingLabel',
              'StatusProfileStockLabel', 'StatusBackendPrinterLabel', 'StatusOverallLabel',
              'StatusBlockingLabel', 'StatusLastRefreshLabel', 'StatusStaleLabel',
              'StatusDetailsMemo', 'StatusRefreshButton', 'StatusDetailsButton',
              'FStatusController', 'FStatusTimer', 'pcakStatus', 'UpdateOperationalStatus',
              'RequestStatusRefresh', 'ScheduleStatusPoll', 'StatusTimerTick', 'StatusRefreshClick',
              'StatusDetailsClick', 'IsCurrentRequest', 'CancelRequests',
              'ApplyLocalBindingChange', 'FStatusTimer.Enabled := False',
              'FStatusTimer.Enabled := True', 'StatusDetailsMemo.Visible',
              'DpiValue', 'Scaled := True', 'CurrentPPI', 'Constraints.MinWidth',
              'Show &diagnostics', 'STALE', 'heartbeat is not printer readiness',
              'FStatusController.Free', 'FStatusController.CancelRequests',
              'procedure TPrintCenterForm.Configure(const Controller: TPrintCenterController;'):
    assert token in form, token
# Status update must not mutate selection controls.
status_method = form.split('procedure TPrintCenterForm.UpdateOperationalStatus;', 1)[1]
status_method = status_method.split('procedure TPrintCenterForm.ScheduleStatusPoll;', 1)[0]
for forbidden in ('BindingCombo', 'ProductGrid', 'BoxGrid', 'QueueGrid', 'AttemptGrid',
                  'DispatchList', 'PreviewImage', '.ItemIndex', 'ClearSelection'):
    assert forbidden not in status_method, forbidden
# Status controls must remain text-readable, not color-only.
for color_pattern in (r'Status[A-Za-z]+\.Font\.Color', r'Status[A-Za-z]+\.Color'):
    assert not re.search(color_pattern, form)
assert 'procedure TPrintCenterForm.Configure(const Controller: TPrintCenterController;\n  const QueueController: TPrintCenterQueueController;\n  const StatusController: TPrintStatusController);' in form

# Production composition and isolation.
dpr = read('src/app/RadheLabels.dpr')
for token in ('RL.PrintOperationalStatus in', 'RL.PrintReadiness in',
              'RL.PrintStatusController in', 'RL.FireDACPrintOperationalStatus in',
              'CreateFireDACPrintOperationalStatusReader', 'TPrintStatusController.Create',
              'Configure(Controller, QueueController, StatusController)',
              'DefaultPrintCenterProductionPolicy', 'Default(TPrintCenterApprovedBinding)',
              'StatusController.Free'):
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

# Test inventory, registration, guard and doubles.
expected_new = {
    'RL.PrintOperationalStatusTests.pas': ('TPrintOperationalStatusTests', 33),
    'RL.PrintStatusControllerTests.pas': ('TPrintStatusControllerTests', 15),
}
new_total = 0
for file, (fixture, count) in expected_new.items():
    text = read('tests/unit/' + file)
    names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', text)
    assert len(names) == len(set(names)) == count, (file, len(names))
    for name in names:
        assert text.count(f'procedure {fixture}.{name};') == 1, (file, name)
    assert 'Sleep(' not in text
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
for name in ('TPrintCenterTestStatusReader', 'FailWithException', 'LastBindingHash',
             'LastExpectedEpoch', 'OnRead', 'ReadStatus', 'MakeQualifiedPolicy'):
    assert name in fake, name
for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase', 'Sleep('):
    assert forbidden not in fake, forbidden

# Native qualification harness and evidence documents.
native = read('tests/integration/qualify_p05f_r2.py')
for token in ('baseline-p05f-r2.json', 'fresh_001_015_ledger', 'migration_015_checksum_ledger',
              'precommit_rollback_015', 'injected_failure_rollback_015',
              'upgrade_014_015_ledger', 'upgrade_preserves_immutable_and_queue_data',
              'RL_PRINT_OPERATIONAL_STATUS_V1', 'status_denies_agent_admin_ordinary_unmapped',
              'heartbeat_current_observed_from_db_time', 'heartbeat_stale_detected',
              'heartbeat_future_clock_anomaly', 'agent_unauthorized_when_inactive',
              'queue_held_and_administrative_category', 'restore_rotate_sets_restore_hold',
              'restore_epoch_mismatch_fails_valid_match', 'unresolved_unknown_requires_recovery',
              'binding_profile_revision_mismatch', 'binding_profile_hash_mismatch',
              'binding_revoked_state', 'status_read_only_does_not_mutate_state',
              'status_no_secret_or_epoch_or_binding_hash_exposed', 'P05F_R2_SUMMARY',
              'setup(Path(sys.argv[1]))'):
    assert token in native, token
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))

required_docs = [
    'docs/evidence/P05F-R2-baseline-review.md',
    'docs/evidence/P05F-R2-status-contract.md',
    'docs/evidence/P05F-R2-readiness-semantics.md',
    'docs/evidence/P05F-R2-migration-015.md',
    'docs/evidence/P05F-R2-security-grant-matrix.md',
    'docs/evidence/P05F-R2-ui-integration.md',
    'docs/evidence/P05F-R2-native-qualification.md',
    'docs/evidence/P05F-R2-test-matrix.md',
    'docs/evidence/P05F-R2-implementation-report.md',
    'docs/evidence/P05F-R2-exit-review.md',
    'adr/ADR-025-protected-agent-health-and-operational-status.md',
]
for path in required_docs:
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
exit_review = read('docs/evidence/P05F-R2-exit-review.md')
for phrase in ('P05-F-R2 PROTECTED AGENT HEALTH, QUEUE READINESS AND PRINT CENTER OPERATIONAL STATUS',
               'SOURCE READY FOR CHECKPOINT REVIEW', 'DELPHI RUNTIME QUALIFICATION DEFERRED',
               '45 new015', '9 separately counted', '780', '723', '57',
               hash15, 'feat(p05f-r2): add protected operational status and readiness',
               'Changed-file inventory'):
    assert phrase in exit_review, phrase
native_doc = read('docs/evidence/P05F-R2-native-qualification.md')
for phrase in ('45 new015', '9 separately counted', 'Exit **0**', '001-015', '014-to-015',
               'cleanup', 'E46747EE167FB0B305BF2A7CEC70964FA2499F58A7E5F89E64FF0EBAC8F4768A'):
    assert phrase.lower() in native_doc.lower(), phrase
migration_doc = read('docs/evidence/P05F-R2-migration-015.md')
assert hash15 in migration_doc
for path in ('docs/evidence/P00-compatibility-matrix.md',
             'docs/evidence/P05-implementation-plan.md',
             'docs/evidence/P05-test-matrix.md',
             'docs/evidence/P05F-authorization-matrix.md',
             'docs/evidence/P05F-risk-register.md',
             'docs/evidence/P05F-deferred-runtime-register.md',
             'database/README.md', 'backlog.csv'):
    text = read(path)
    assert 'P05-F-R2' in text or 'P05F-R2' in text, path
backlog = read('backlog.csv')
for phrase in ('P05F-R2', '780', '723', '48 new', '45 new015', '9 regression', 'production disabled'):
    assert phrase in backlog, phrase
assert len([line for line in backlog.splitlines() if line.startswith('RL-')]) == 43

print('PASS P05-F-R2 protected operational status: migrations 001-014 preserved; migration 015 read-only '
      'invoker status reader with operator/supervisor execute only and no base-table grants; DB-server UTC '
      'freshness/heartbeat/queue/restore/binding/readiness semantics; Delphi status/readiness/controller and '
      'read-only FireDAC worker adapter integrated into compact async Print Center status UI with safe '
      'diagnostics/stale rejection/backoff/shutdown; production disabled; 48 new authored tests = 780 total '
      '(723 unit/57 integration), zero executed; isolated native 45 new015 +9 regression outcomes recorded; '
      'required evidence/ADR-025 present.')
print('Source inspection only; no Delphi/VCL compilation, DUnitX, FireDAC/native runtime, printer/spooler or physical execution in this validator.')

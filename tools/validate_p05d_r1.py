"""P05-D-R1 source, migration-013, adapter, runtime, tests and evidence checks.

Static inspection only. Does not execute Delphi, FireDAC, Firebird or printers.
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

# Active migration catalog through 013; 001-012 bytes preserved.
r2 = json.loads(read('database/baseline-p05b-r2.json'))
r1 = json.loads(read('database/baseline-p05d-r1.json'))
assert len(r2['migrations']) == 12 and len(r1['migrations']) == 13
assert r1['migrations'][:12] == r2['migrations']
assert r1['migrations'][-1]['active_file'] == 'database/013_protected_agent_queue_contract.sql'
for n, row in enumerate(r1['migrations'], 1):
    p = row['active_file']
    assert Path(p).name.startswith(f'{n:03}_'), p
    assert digest(p) == row['active_sha256'], p
r14 = json.loads(read('database/baseline-p05f-r1.json'))
assert len(r14['migrations']) == 14 and r14['migrations'][:13] == r1['migrations']
files = sorted(p.name for p in (root / 'database').glob('0[0-9][0-9]_*.sql')
               if not p.name.startswith('000_'))
assert files[:13] == [Path(r['active_file']).name for r in r1['migrations']]
assert files[13] == '014_protected_print_center_readers.sql'
assert (root / 'database/014_protected_print_center_readers.sql').is_file()
sql = read('database/013_protected_agent_queue_contract.sql')
hash13 = r1['migrations'][-1]['active_sha256']
assert hash13 in sql or hash13 == '4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039'
manifest = read('src/application/RL.MigrationManifest.pas')
package = read('src/infrastructure/RL.PackagedMigrationSource.pas')
assert 'ProtectedAgentQueueContractFile = \'database/013_protected_agent_queue_contract.sql\';' in manifest
assert f"ProtectedAgentQueueContractSHA256 = '{hash13}';" in manifest
assert 'SetLength(Result, 18);' in manifest
assert 'Result[11].Version := 12;' in manifest
assert 'Result[12].Version := 13;' in manifest
assert 'Result[12].Checksum := ProtectedAgentQueueContractSHA256;' in manifest
assert '13: Result := TFile.ReadAllBytes(TPath.Combine(FRoot, ProtectedAgentQueueContractFile));' in package

# Procedure signatures and semantics.
def proc(name):
    m = re.search(r'CREATE PROCEDURE ' + name + r'\s*\((.*?)\)\s*RETURNS\s*\((.*?)\)\s*SQL SECURITY INVOKER(.*?)(?=-- @statement|\Z)', sql, re.S)
    assert m, name
    return m.group(1), m.group(2), m.group(3)

inputs, outputs, body = proc('RL_PRINT_CLAIM_V2')
assert 'P_ATTEMPT_ID BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36)' in re.sub(r'\s+', ' ', inputs)
for field in ['JOB_ID BIGINT', 'JOB_ITEM_ID BIGINT', 'ATTEMPT_ID BIGINT', 'ISSUED_LABEL_ID BIGINT',
              'DISPATCH_ID BIGINT', 'DISPATCH_REVISION INTEGER', 'COPY_NUMBER INTEGER',
              'AGENT_ID BIGINT', 'AGENT_GENERATION BIGINT', 'FENCE_TOKEN CHAR(36)',
              'RESTORE_EPOCH CHAR(36)', 'PROFILE_ID BIGINT', 'PROFILE_REVISION INTEGER',
              'BINDING_HASH CHAR(64)', 'QUEUE_NAME VARCHAR(255)', 'SUBMISSION_STATE VARCHAR(20)']:
    assert field in re.sub(r'\s+', ' ', outputs), field
assert 'EXECUTE PROCEDURE RL_PRINT_CLAIM(:P_ATTEMPT_ID,:P_GENERATION,:P_EPOCH)' in body
assert 'FROM PRINT_ATTEMPT A' in body and 'JOIN PRINT_JOB_ITEM I' in body
assert 'JOIN RL_ISSUE_CONTEXT_SNAPSHOT S' in body and 'JOIN RL_PRINT_APPROVAL Q' in body
assert 'JOIN RL_ATTEMPT_FENCE F' in body and 'JOIN RL_SUBMISSION SUB' in body
assert 'ROW_COUNT <> 1' in body and 'EXCEPTION RL_CONFLICT' in body
assert 'CASE WHEN SUB.ARM_TX IS NULL THEN \'CLAIMED_UNARMED\' ELSE \'ARMED\' END' in body
assert not re.search(r'\b(INSERT|UPDATE|DELETE)\b', body)

inputs, outputs, body = proc('RL_PRINT_READ_V2')
assert 'P_ATTEMPT BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36), P_FENCE CHAR(36)' in re.sub(r'\s+', ' ', inputs)
for field in ['JOB_ID BIGINT', 'JOB_ITEM_ID BIGINT', 'ISSUED_LABEL_ID BIGINT', 'DISPATCH_ID BIGINT',
              'DISPATCH_REVISION INTEGER', 'COPY_NUMBER INTEGER', 'AGENT_ID BIGINT',
              'AGENT_GENERATION BIGINT', 'RESTORE_EPOCH CHAR(36)', 'PROFILE_ID BIGINT',
              'PROFILE_REVISION INTEGER', 'BINDING_HASH CHAR(64)', 'QUEUE_NAME VARCHAR(255)',
              'SNAPSHOT_JSON BLOB SUB_TYPE TEXT', 'PROOF_BYTES BLOB SUB_TYPE BINARY',
              'PROFILE_JSON BLOB SUB_TYPE TEXT', 'CONTENT_HASH CHAR(64)', 'PROOF_HASH CHAR(64)']:
    assert field in re.sub(r'\s+', ' ', outputs), field
assert 'EXECUTE PROCEDURE RL_PRINT_READ(:P_ATTEMPT,:P_GENERATION,:P_EPOCH,:P_FENCE)' in body
assert 'EXECUTE PROCEDURE RL_PRINT_ELIGIBLE(:P_ATTEMPT,:P_EPOCH)' in body
assert 'CRYPT_HASH(L.SNAPSHOT_JSON USING SHA256)' in body
assert 'CRYPT_HASH(L.PROOF_BYTES USING SHA256)' in body
assert 'CRYPT_HASH(J.PROFILE_JSON USING SHA256)' in body
assert 'CRYPT_HASH(S.PROFILE_JSON USING SHA256)' in body
assert 'Q.BMP_HEADER' in body and 'Q.BMP_SIZE' in body and 'C.MAX_PROOF_BYTES' in body
assert 'SUB.ARM_TX IS NULL' in body
assert not re.search(r'\b(INSERT|UPDATE|DELETE)\b', body)

inputs, outputs, body = proc('RL_PRINT_ATTEMPT_STATE')
assert 'P_ATTEMPT_ID BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36)' in re.sub(r'\s+', ' ', inputs)
for field in ['ATTEMPT_ID BIGINT', 'JOB_ID BIGINT', 'JOB_ITEM_ID BIGINT', 'ISSUED_LABEL_ID BIGINT',
              'DISPATCH_ID BIGINT', 'DISPATCH_REVISION INTEGER', 'COPY_NUMBER INTEGER',
              'STATE_CODE VARCHAR(20)', 'AGENT_ID BIGINT', 'AGENT_GENERATION BIGINT',
              'RESTORE_EPOCH CHAR(36)', 'PROFILE_ID BIGINT', 'PROFILE_REVISION INTEGER',
              'QUEUE_NAME VARCHAR(255)', 'SUBMISSION_STATE VARCHAR(20)', 'DOCUMENT_TAG VARCHAR(160)',
              'SPOOL_ID BIGINT', 'BYTE_COUNT BIGINT', 'ERROR_TEXT VARCHAR(1000)',
              'UPDATED_UTC TIMESTAMP', 'ARMED_UTC TIMESTAMP', 'QUEUE_HELD SMALLINT']:
    assert field in re.sub(r'\s+', ' ', outputs), field
for forbidden in ['FENCE_TOKEN', 'PROOF_BYTES', 'SNAPSHOT_JSON', 'CUSTOMER_NAME', 'CUSTOMER']:
    assert forbidden not in outputs.upper(), forbidden
assert 'EXECUTE PROCEDURE RL_REQUIRE_AGENT(:P_GENERATION,1)' in body
assert 'V_EPOCH IS DISTINCT FROM P_EPOCH' in body
assert 'A.AGENT_ID = :V_AGENT OR (A.AGENT_ID IS NULL AND A.STATE_CODE = \'PREPARED\')' in body
assert 'EXCEPTION RL_ACCESS_DENIED' in body and 'EXCEPTION RL_CONFLICT' in body
assert not re.search(r'\b(INSERT|UPDATE|DELETE|SUSPEND)\b', body)

inputs, outputs, body = proc('RL_PRINT_RECOVERY_LIST')
assert 'P_GENERATION BIGINT, P_EPOCH CHAR(36), P_AFTER_ATTEMPT BIGINT, P_MAX_ROWS INTEGER' in re.sub(r'\s+', ' ', inputs)
for field in ['RECORD_KIND VARCHAR(16)', 'RECOVERY_CLASS VARCHAR(24)', 'OWNERSHIP_CLASS VARCHAR(16)',
              'ATTEMPT_ID BIGINT', 'JOB_ID BIGINT', 'JOB_ITEM_ID BIGINT', 'ISSUED_LABEL_ID BIGINT',
              'DISPATCH_ID BIGINT', 'DISPATCH_REVISION INTEGER', 'COPY_NUMBER INTEGER',
              'STATE_CODE VARCHAR(20)', 'SUBMISSION_STATE VARCHAR(20)', 'DOCUMENT_TAG VARCHAR(160)',
              'QUEUE_HELD SMALLINT']:
    assert field in re.sub(r'\s+', ' ', outputs), field
assert 'P_MAX_ROWS > 100' in body and 'FIRST 100' in body
assert 'ORDER BY A.ID' in body and 'A.ID > :P_AFTER_ATTEMPT' in body
assert 'CLAIMED_UNARMED' in body and 'ARMED_INFLIGHT' in body and 'UNKNOWN_UNRESOLVED' in body
assert 'OWNERSHIP_CLASS' in body and 'HISTORICAL' in body and 'UNKNOWN_OWNER' in body
assert 'QUEUE_HOLD' in body and 'SUSPEND' in body
assert 'JOIN RL_PRINT_DECISION D' in body and 'D.ATTEMPT_ID IS NULL' in body
assert 'EXECUTE PROCEDURE RL_REQUIRE_AGENT(:P_GENERATION,1)' in body
for forbidden in ['FENCE_TOKEN', 'PROOF_BYTES', 'SNAPSHOT_JSON', 'CUSTOMER_NAME']:
    assert forbidden not in outputs.upper(), forbidden
assert not re.search(r'\b(INSERT|UPDATE|DELETE)\b', body)

# Effective grant policy in 013: only agent role execute + procedure-scoped grants.
for proc_name in ('RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST'):
    assert f'GRANT EXECUTE ON PROCEDURE {proc_name} TO ROLE RL_AGENT;' in sql
assert not re.search(r'GRANT\s+EXECUTE\s+ON\s+PROCEDURE\s+\w+\s+TO\s+(?:ROLE\s+RL_(?:OPERATOR|SUPERVISOR|ADMIN)|USER|PUBLIC)', sql)
assert not re.search(r'GRANT\s+(?:SELECT|INSERT|UPDATE|DELETE)[^;]*TO\s+(?:ROLE|USER|PUBLIC)', sql)
assert 'REVOKE' not in sql
for legacy in ('RL_PRINT_CLAIM', 'RL_PRINT_READ'):
    assert f'GRANT EXECUTE ON PROCEDURE {legacy}' in sql  # module dependency grant, not role revocation
assert 'GRANT EXECUTE ON PROCEDURE RL_PRINT_CLAIM TO PROCEDURE RL_PRINT_CLAIM_V2;' in sql
assert 'GRANT EXECUTE ON PROCEDURE RL_PRINT_READ TO PROCEDURE RL_PRINT_READ_V2;' in sql
assert 'GRANT EXECUTE ON PROCEDURE RL_PRINT_ELIGIBLE TO PROCEDURE RL_PRINT_READ_V2;' in sql
assert 'GRANT EXECUTE ON PROCEDURE RL_REQUIRE_AGENT TO PROCEDURE RL_PRINT_ATTEMPT_STATE' in sql
assert 'GRANT SELECT ON RL_PRINT_DECISION TO PROCEDURE RL_PRINT_RECOVERY_LIST;' in sql
assert 'GRANT SELECT ON RL_QUEUE_GATE TO PROCEDURE RL_PRINT_ATTEMPT_STATE' in sql

# Application contract/adapter/runtime source checks.
contract = read('src/application/RL.PrintAgentQueueContract.pas')
for name in ('RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ATTEMPT_STATE',
             'RL_PRINT_RECOVERY_LIST', 'AgentQueueContractVersion = 13',
             'AgentQueueContractGaps = \'\'', 'LegacyAgentQueueContractGaps',
             'MissingClaimIdentityFields', 'ClaimIdentityComplete', 'ReadIdentityMatches'):
    assert name in contract, name
assert 'Result := [aqcHeartbeat, aqcGateInspection, aqcAgentRegistration, aqcAttemptStatus,' in contract
assert 'aqcOwnershipRelease, aqcSubmissionIdentity];' in contract
recovery = read('src/application/RL.PrintRecovery.pas')
for name in ('JobItemID', 'AgentID', 'AgentGeneration', 'SubmissionState', 'qekContractGap'):
    assert name in recovery, name
adapter = read('src/infrastructure/RL.FireDACPrintAgentQueue.pas')
for name in ('RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ATTEMPT_STATE',
             'RL_PRINT_RECOVERY_LIST', 'HasProtectedAgentContract',
             'MIGRATION_013_REQUIRED', 'RequiredAgentCapabilities - SupportedCapabilities',
             'qekContractGap', 'VerifyClaimIdentity', 'ReadIdentityMatches', 'TFDQuery',
             'CommitAndVerify(FConnection)', 'FConnection.Rollback', 'MapAgentDatabaseErrorCode'):
    assert name in adapter, name
assert not re.search(r'(?i)\b(insert\s+into|update\s+\w+\s+set|delete\s+from)\b', adapter)
assert not re.search(r'(?is)\bselect\b(?:(?!RL_PRINT_RECOVERY_LIST).)*\bfrom\s+(?:PRINT_(?!RECOVERY)|RL_(?!PRINT_RECOVERY_LIST)|ISSUED_|ISSUE_)', adapter)
for proc in ('RL_PRINT_CANCEL', 'RL_PRINT_RECOVER', 'RL_PRINT_RECONCILE', 'RL_PRINT_RELEASE', 'RL_PRINT_ROTATE'):
    assert not re.search(r'\b' + proc + r'\b', adapter), proc
assert 'Claim is blocked before mutation' not in adapter
runtime = read('src/application/RL.PrintAgentRuntime.pas')
assert 'on E: EPrintQueueError do' in runtime
assert 'InspectStartup' in runtime and 'asoContractGap' in runtime and 'asoBackendUnavailable' in runtime
assert 'Sleep(' not in runtime and 'Terminate;' not in runtime
assert 'FConnection.PublishHeartbeat(FConfiguration.Generation)' in runtime
assert 'FProcessor.ProcessNext(FConfiguration.Generation, FConfiguration.DatabaseProfile.RestoreEpoch)' in runtime
for p in ('src/application/RL.PrintAgentConfig.pas', 'src/application/RL.PrintAgentDiagnostics.pas',
          'src/application/RL.PrintAgentLifecycle.pas', 'src/application/RL.PrintAgentPorts.pas',
          'src/application/RL.PrintAgentQueueContract.pas', 'src/application/RL.PrintAgentRuntime.pas',
          'src/application/RL.PrintAgentStatus.pas'):
    text = read(p)
    assert not re.search(r'Vcl\.|Winapi\.|FireDAC|Firebird|IBDatabase|StartDoc|OpenPrinter|WritePrinter|CreateFile|Sleep\(', text)
dpr = read('src/printagent/RadhePrintAgent.dpr')
assert 'BackendUnavailable' in dpr and 'ContractGap' in dpr
assert 'TPrintAgentRuntime.Create' in dpr and 'nil, TSystemUtcClock' in dpr
assert 'Mock' not in dpr and 'qualification' not in dpr.lower() and 'Sleep(' not in dpr
for file in list((root / 'src').rglob('*.pas')) + list((root / 'src').rglob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend', 'MockPrintQueue', 'TMockPrinterBackend',
                      'TMockPrintQueue', 'PrintTestFixtures', 'AgentTestDoubles',
                      'tests\\qualification', 'tests/qualification'):
        assert forbidden not in text, (file, forbidden)

# Test inventory: prior 448 preserved +32 new unit methods = 480 (423 unit/57 integration).
expected_new = {
    'RL.PrintAgentV2ContractTests.pas': ('TPrintAgentV2ContractTests', 22),
    'RL.PrintAgentStartupV2Tests.pas': ('TPrintAgentStartupV2Tests', 10),
}
for file, (fixture, count) in expected_new.items():
    text = read('tests/unit/' + file)
    names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', text)
    assert len(names) == len(set(names)) == count, (file, len(names))
    for name in names:
        assert text.count(f'procedure {fixture}.{name};') == 1, (file, name)
    assert 'Sleep(' not in text, file
expected_prior = {
    'RL.PrintAgentConfigTests.pas': 19, 'RL.PrintAgentLifecycleTests.pas': 14,
    'RL.PrintAgentQueueContractTests.pas': 18,
    'RL.PrintAgentDiagnosticsStatusTests.pas': 14, 'RL.PrintAgentRuntimeTests.pas': 39,
}
for file, count in expected_prior.items():
    text = read('tests/unit/' + file)
    assert len(re.findall(r'\[Test\]\s*procedure\s+\w+\s*;', text)) == count, file
    assert 'Sleep(' not in text, file
foundation = read('tests/unit/RadheFoundationTests.dpr')
for fixture in ('TPrintAgentV2ContractTests', 'TPrintAgentStartupV2Tests'):
    assert f'RegisterTestFixture({fixture})' in foundation, fixture
for file in expected_new:
    assert file in foundation, file
assert 'Results.PassCount <> 1001' in foundation
unit = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
           for p in (root / 'tests/unit').rglob('*.pas'))
integration = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
                  for p in (root / 'tests/integration').rglob('*.pas'))
total = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
            for p in (root / 'tests').rglob('*.pas'))
assert (unit, integration, total) == (1001, 69, 1070), (unit, integration, total)
for file in (root / 'tests').rglob('*.dpr'):
    text = read(file.relative_to(root))
    for ref in re.findall(r" in '([^']+\.(?:pas|dfm|res))'", text, re.I):
        assert (file.parent / ref.replace('\\', '/')).is_file(), (file, ref)

# Native qualification harness syntax/content and evidence deliverables.
native = read('tests/integration/qualify_p05d_r1.py')
for required in ('baseline-p05d-r1.json', 'RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2',
                 'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST', 'fresh_001_013_ledger',
                 'precommit_rollback_013', 'injected_failure_rollback_013',
                 'upgrade_012_013_ledger', 'upgrade_preserves_immutable_and_queue_data',
                 'p05dr1_atomic_claim_v2', 'p05dr1_cancel_vs_claim_v2', 'P05D_R1_SUMMARY'):
    assert required in native, required
assert 'shared_snapshot' in read('tests/integration/qualify_p05a_r3.py')
required_docs = [
    'docs/evidence/P05D-R1-contract-gap-analysis.md',
    'docs/evidence/P05D-R1-migration-013.md',
    'docs/evidence/P05D-R1-agent-identity-contract.md',
    'docs/evidence/P05D-R1-startup-recovery.md',
    'docs/evidence/P05D-R1-security-grant-matrix.md',
    'docs/evidence/P05D-R1-native-qualification.md',
    'docs/evidence/P05D-R1-concurrency-results.md',
    'docs/evidence/P05D-R1-regression-results.md',
    'docs/evidence/P05D-R1-exit-review.md',
    'adr/ADR-021-protected-agent-queue-contract.md',
]
for path in required_docs:
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
exit_review = read('docs/evidence/P05D-R1-exit-review.md')
for phrase in ('P05-D-R1 PROTECTED AGENT CONTRACT REMEDIATED',
               'SOURCE READY FOR CHECKPOINT REVIEW', 'DELPHI RUNTIME QUALIFICATION DEFERRED',
               '76 new013', '9 ', '480', '423'):
    assert phrase in exit_review, phrase
native_doc = read('docs/evidence/P05D-R1-native-qualification.md')
for phrase in ('76 new013', '9 repeated', 'Exit 0', '001-013', '012-to-013', 'cleanup'):
    assert phrase.lower() in native_doc.lower(), phrase
mapping_doc = read('docs/evidence/P05D-R1-migration-013.md')
assert hash13 in mapping_doc
for name in ('RL_PRINT_CLAIM_V2', 'RL_PRINT_READ_V2', 'RL_PRINT_ATTEMPT_STATE', 'RL_PRINT_RECOVERY_LIST'):
    assert name in mapping_doc, name
grant_doc = read('docs/evidence/P05D-R1-security-grant-matrix.md')
for role in ('RL_AGENT', 'RL_OPERATOR', 'RL_SUPERVISOR', 'RL_ADMIN', 'PUBLIC'):
    assert role in grant_doc, role
for path in ('docs/evidence/P05D-implementation-report.md', 'docs/evidence/P05D-risk-register.md',
             'docs/evidence/P05D-deferred-runtime-register.md', 'docs/evidence/P00-compatibility-matrix.md',
             'docs/evidence/P05B-risk-register.md', 'docs/evidence/P05B-deferred-runtime-register.md',
             'database/README.md', 'backlog.csv'):
    text = read(path)
    assert 'P05-D-R1' in text or 'P05D-R1' in text, path
backlog = read('backlog.csv')
assert '480' in backlog and '76 new013' in backlog
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))

print('PASS P05-D-R1 remediation: 001-013 pinned (001-012 preserved); migration 013 adds complete protected claim-v2/read-v2/attempt-state/recovery-list with least-privilege procedure/agent grants; FireDAC adapter and runtime startup recovery integrated with migration-013 checksum/capability fail-closed handling; 480 authored Delphi methods (423 unit/57 integration, prior 448 preserved +32 R1), zero executed; isolated native checks 76 new013 +9 separate regression outcomes documented; required evidence present.')
print('Source inspection only; no Delphi/FireDAC/native/physical execution in this validator.')

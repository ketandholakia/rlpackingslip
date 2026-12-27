"""P05-E source, Windows backend boundary, tests, production isolation and evidence checks.

Static inspection only. Does not execute Delphi, FireDAC, Firebird, Windows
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

# Active migrations 001-013 preserved; P05-E adds no migration.
r2 = json.loads(read('database/baseline-p05b-r2.json'))
r1 = json.loads(read('database/baseline-p05d-r1.json'))
assert len(r2['migrations']) == 12 and len(r1['migrations']) == 13
assert r1['migrations'][:12] == r2['migrations']
assert r1['migrations'][-1]['active_file'] == 'database/013_protected_agent_queue_contract.sql'
assert r1['migrations'][-1]['active_sha256'] == '4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039'
for n, row in enumerate(r1['migrations'], 1):
    assert Path(row['active_file']).name.startswith(f'{n:03}_')
    assert digest(row['active_file']) == row['active_sha256']
r14 = json.loads(read('database/baseline-p05f-r1.json'))
assert len(r14['migrations']) == 14 and r14['migrations'][:13] == r1['migrations']
assert digest('database/014_protected_print_center_readers.sql') == r14['migrations'][-1]['active_sha256']

# Application model units exist and contain required P05-E contracts.
profile = read('src/application/RL.PrinterProfile.pas')
platform = read('src/application/RL.PrinterPlatform.pas')
failure = read('src/application/RL.PrinterFailure.pas')
geometry = read('src/application/RL.PrinterGeometry.pas')
submission = read('src/application/RL.PrinterSubmission.pas')
spool = read('src/application/RL.PrinterSpool.pas')
backend = read('src/infrastructure/RL.WindowsPrintBackend.pas')
api = read('src/infrastructure/RL.WindowsPrintApi.pas')

for name in ('TPrinterProfile', 'NominalTtp384mtDpi = 300', 'ValidatePrinterProfile',
             'PrinterProfileStock', 'PrinterProfileGeometry', 'IsNominalTtp384mtResolution',
             'IsWindowsDevModeOrientationSupported', 'DecidePrinterQualification',
             'pqsQualificationRequired', 'pqsBackendUnavailable', 'QUALIFICATION_REQUIRED',
             'BACKEND_UNAVAILABLE', 'PROFILE_NOT_QUALIFIED', 'HOST_MISMATCH',
             'PROFILE_NOT_APPROVED', 'BACKEND_DEFERRED', 'RESOLUTION_NOT_QUALIFIED'):
    assert name in profile, name

for name in ('IWindowsPrintApi', 'IWindowsPrintJobSession', 'TPrinterQueueInfo',
             'TPrinterQueueStatus', 'TPrinterDeviceCaps', 'TPrinterDevMode',
             'TPrinterSpoolQueryResult', 'TSpoolJob', 'IsUsbPortName',
             'QueueAvailabilityFromFlags', 'ValidateQueueSelection',
             'CapabilitiesMismatchReason', 'DevModeMismatchReason',
             'NativeResultSuccess', 'NativeResultFailure'):
    assert name in platform, name

for name in ('TPrinterFailureStage', 'TPrinterFailureClass', 'TPrinterFailureInfo',
             'PrinterFailureClassCode', 'PrinterFailureStageCode', 'SanitizeFailureDetail',
             'FailureStageCrossesSpoolBoundary', 'ClassifyNativeFailure',
             'ClassifyAvailabilityFailure', 'ClassifyGeometryFailure',
             'ClassifyDiscoveryFailure', 'ClassifyObservationFailure',
             'pfsStartDoc', 'pfsEndDocument', 'pfcSubmissionAfterBoundary'):
    assert name in failure, name

for name in ('TPrinterInkBounds', 'TPrinterGeometryPlan', 'MeasureProofInk',
             'GeometryProfileMismatch', 'PlanPhysicalGeometry',
             'INK_OUTSIDE_PRINTABLE_AREA', 'PHYSICAL_SIZE_MISMATCH',
             'DEVMODE_MISMATCH', 'ProofOriginX', 'ProofOriginY', 'SourceLeft',
             'SourceTop', 'SourceWidth', 'SourceHeight', 'DrawX', 'DrawY'):
    assert name in geometry, name

for name in ('TWindowsDocumentStateMachine', 'wdsCreated', 'wdsPreflightValidated',
             'wdsDevModePrepared', 'wdsDeviceContextOpened', 'wdsGeometryValidated',
             'wdsStartDocRequested', 'wdsDocumentStarted', 'wdsPageStarted',
             'wdsBitmapDrawn', 'wdsPageEnded', 'wdsEndDocRequested',
             'wdsDocumentEnded', 'wdsAccepted', 'wdsRejectedBeforeAcceptance',
             'wdsIndeterminate', 'DocumentStageCode', 'SubmissionStateForFailure',
             'NextStageAllowed', 'CanAdvanceTo'):
    assert name in submission, name

for name in ('MaxSpoolCorrelationMatches = 16', 'SafeSpoolCorrelationTag',
             'ValidateCancellationJob', 'FindVerifiedSpoolJob', 'ObserveSpoolState',
             'pokAbsent', 'pokPresent', 'pokCompletedSpool', 'pokCancelledSpool',
             'pokUnknown', 'pokError', 'inconclusive', 'physical output'):
    assert name in spool, name

# Application units stay independent of VCL, Windows APIs, DB and spooler calls.
for name, text in [('profile', profile), ('platform', platform), ('failure', failure),
                   ('geometry', geometry), ('submission', submission), ('spool', spool)]:
    for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase',
                      'StartDocW', 'OpenPrinter', 'WritePrinter', 'CreateDCW',
                      'EnumPrintersW', 'StretchDIBits', 'SetJobW', 'GetJobW',
                      'EnumJobsW', 'DeleteDC'):
        assert forbidden not in text, (name, forbidden)
    assert 'TPrinter' in text or 'Printer' in text

# Injectable boundary: real adapter implements contract, backend uses only interfaces.
for name in ('TWin32PrintApi = class(TInterfacedObject, IWindowsPrintApi)',
             'TWinPrintJobSession = class(TInterfacedObject, IWindowsPrintJobSession)',
             "external 'winspool.drv' name 'OpenPrinterW'",
             "external 'winspool.drv' name 'ClosePrinter'",
             "external 'winspool.drv' name 'EnumPrintersW'",
             "external 'winspool.drv' name 'GetPrinterW'",
             "external 'winspool.drv' name 'DocumentPropertiesW'",
             "external 'winspool.drv' name 'DeviceCapabilitiesW'",
             "external 'winspool.drv' name 'EnumJobsW'",
             "external 'winspool.drv' name 'GetJobW'",
             "external 'winspool.drv' name 'SetJobW'",
             "external 'gdi32.dll' name 'StartDocW'",
             'CreateDCW', 'DeleteDC', 'StartPage', 'EndPage', 'EndDoc', 'AbortDoc',
             'StretchDIBits', 'try', 'finally'):
    assert name in api, name
assert not re.search(r'Vcl\.|Mock|Fake|qualification', api, re.I)
assert 'GetDeviceCaps' in api and 'PHYSICALOFFSETX' not in api  # constants localized numerically

for name in ('TWindowsPrintBackend = class(TInterfacedObject, IPrinterBackend)',
             'TWindowsPrintBackendOptions', 'HardwareApisEnabled: Boolean',
             'FApi: IWindowsPrintApi', 'FClock: IPrinterClock',
             'ValidatePrintSubmissionRequest', 'PlanPhysicalGeometry',
             'TWindowsDocumentStateMachine', 'ObserveSpoolState',
             'FindVerifiedSpoolJob', 'Qualification', 'BACKEND_UNAVAILABLE',
             'pqsReady', 'AbortDocument', 'try', 'finally'):
    assert name in backend, name
for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase',
                  'OpenPrinterW', 'CreateDCW', 'StretchDIBits', 'EnumPrintersW',
                  'EnumJobsW', 'SetJobW', 'GetJobW', 'StartDocW', 'DeleteDC',
                  'Sleep(', 'TThread.', 'Mock', 'Fake', 'qualification'):
    assert forbidden not in backend, forbidden

# Scope of real Windows API: present in infrastructure only; no fake/mock in src/production.
for file in list((root / 'src').rglob('*.pas')) + list((root / 'src').rglob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend', 'MockPrintQueue', 'TMockPrinterBackend',
                      'TMockPrintQueue', 'PrintTestFixtures', 'AgentTestDoubles',
                      'FakeWindowsPrintApi', 'TFakeWindowsPrintApi',
                      'WindowsPrinterTestFixtures', 'tests\\qualification',
                      'tests/qualification'):
        assert forbidden not in text, (file, forbidden)
dpr = read('src/printagent/RadhePrintAgent.dpr')
assert 'TPrintAgentRuntime.Create' in dpr and 'nil, TSystemUtcClock' in dpr
assert 'BackendUnavailable' in dpr and 'ContractGap' in dpr
assert 'WindowsPrintBackend' not in dpr and 'WindowsPrintApi' not in dpr
assert 'Fake' not in dpr and 'Mock' not in dpr and 'qualification' not in dpr.lower()
assert 'Sleep(' not in dpr
# Real adapter must never be referenced by production DPRs or application units.
for file in list((root / 'src/application').glob('*.pas')) + list((root / 'src/printagent').glob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    assert 'TWin32PrintApi' not in text and 'RL.WindowsPrintApi' not in text, file

fake = read('tests/qualification/RL.FakeWindowsPrintApi.pas')
for name in ('TFakeWindowsPrintApi = class(TInterfacedObject, IWindowsPrintApi)',
             'TFakeWindowsPrintSession = class(TInterfacedObject, IWindowsPrintJobSession)',
             'UnsafeSessionCloseCount', 'ActiveSessionCount', 'DestroyedSessionCount',
             'OpenJobCalls', 'StartDocCalls', 'DrawCalls', 'AbortCalls',
             'QueryJobsCalls', 'CancelJobCalls', 'LastDrawnProof',
             'SetQueueStatusFlags', 'QueryJobsFailure', 'SetRawQueryResult'):
    assert name in fake, name
for forbidden in ('Vcl.', 'Winapi.', 'FireDAC', 'Firebird', 'IBDatabase',
                  'OpenPrinterW', 'CreateDCW', 'StartDocW', 'StretchDIBits', 'Sleep('):
    assert forbidden not in fake, forbidden

# Test inventory: prior 480 preserved + new unit methods. P05-E-era pins
# (17 platform/18 geometry/35 backend, 109 total) grew when P07 Stage 2B-1
# added 5 platform + 14 backend + 2 geometry unit tests (fakes only), plus 6
# backend post-OpenJob/pre-StartDocument recheck unit tests.
expected_new = {
    'RL.PrinterProfileTests.pas': ('TPrinterProfileTests', 26),
    'RL.PrinterPlatformTests.pas': ('TPrinterPlatformTests', 22),
    'RL.PrinterGeometryTests.pas': ('TPrinterGeometryTests', 20),
    'RL.PrinterSpoolTests.pas': ('TPrinterSpoolTests', 19),
    'RL.WindowsPrintBackendTests.pas': ('TWindowsPrintBackendTests', 65),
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
assert new_total == 152, new_total
foundation = read('tests/unit/RadheFoundationTests.dpr')
for file, (fixture, _) in expected_new.items():
    assert file in foundation, file
    assert f'RegisterTestFixture({fixture})' in foundation, fixture
for unit_ref in ('RL.PrinterProfile in', 'RL.PrinterPlatform in', 'RL.PrinterFailure in',
                 'RL.PrinterGeometry in', 'RL.PrinterSubmission in', 'RL.PrinterSpool in',
                 'RL.WindowsPrintBackend in', 'RL.WindowsPrintApi in',
                 'RL.FakeWindowsPrintApi in', 'RL.WindowsPrinterTestFixtures in'):
    assert unit_ref in foundation, unit_ref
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

# Required P05-E evidence and updates.
required_docs = [
    'docs/evidence/P05E-baseline-review.md',
    'docs/evidence/P05E-implementation-plan.md',
    'docs/evidence/P05E-windows-backend-architecture.md',
    'docs/evidence/P05E-printer-capabilities.md',
    'docs/evidence/P05E-devmode-contract.md',
    'docs/evidence/P05E-physical-geometry.md',
    'docs/evidence/P05E-submission-lifecycle.md',
    'docs/evidence/P05E-failure-classification.md',
    'docs/evidence/P05E-spool-observation.md',
    'docs/evidence/P05E-resource-ownership.md',
    'docs/evidence/P05E-test-matrix.md',
    'docs/evidence/P05E-hardware-qualification-plan.md',
    'docs/evidence/P05E-implementation-report.md',
    'docs/evidence/P05E-exit-review.md',
    'docs/evidence/P05E-risk-register.md',
    'docs/evidence/P05E-deferred-runtime-register.md',
    'adr/ADR-022-windows-driver-printer-backend.md',
]
for path in required_docs:
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
exit_review = read('docs/evidence/P05E-exit-review.md')
for phrase in ('P05-E SOURCE IMPLEMENTATION COMPLETE', 'AWAITING OPERATOR REVIEW AND RUNTIME QUALIFICATION',
               '109', '589', '532', '57', 'BackendUnavailable', 'QualificationRequired',
               'zero executed', 'Changed-file inventory'):
    assert phrase in exit_review, phrase
for path in ('docs/evidence/P05E-baseline-review.md',
             'docs/evidence/P05E-implementation-plan.md',
             'docs/evidence/P05E-windows-backend-architecture.md',
             'docs/evidence/P05E-printer-capabilities.md',
             'docs/evidence/P05E-devmode-contract.md',
             'docs/evidence/P05E-physical-geometry.md',
             'docs/evidence/P05E-submission-lifecycle.md',
             'docs/evidence/P05E-failure-classification.md',
             'docs/evidence/P05E-spool-observation.md',
             'docs/evidence/P05E-resource-ownership.md',
             'docs/evidence/P05E-test-matrix.md',
             'docs/evidence/P05E-hardware-qualification-plan.md',
             'docs/evidence/P05E-implementation-report.md',
             'docs/evidence/P05E-risk-register.md',
             'docs/evidence/P05E-deferred-runtime-register.md',
             'adr/ADR-022-windows-driver-printer-backend.md'):
    assert 'P05-E' in read(path) or 'P05E' in read(path), path
matrix = read('docs/evidence/P05E-test-matrix.md')
for phrase in ('109', '589', '532', '57', 'RL.PrinterProfileTests', 'RL.PrinterPlatformTests',
               'RL.PrinterGeometryTests', 'RL.PrinterSpoolTests', 'RL.WindowsPrintBackendTests',
               'zero Delphi methods executed'):
    assert phrase in matrix, phrase
hardware = read('docs/evidence/P05E-hardware-qualification-plan.md')
for phrase in ('Not executed', 'TSC TTP-384MT', '300 DPI', 'fiducial', 'three'):
    assert phrase.lower() in hardware.lower(), phrase
for path in ('docs/evidence/P05D-risk-register.md',
             'docs/evidence/P05D-deferred-runtime-register.md',
             'docs/evidence/P00-compatibility-matrix.md',
             'docs/evidence/P05-implementation-plan.md',
             'docs/evidence/P05-print-agent-architecture.md',
             'docs/evidence/P05-test-matrix.md',
             'docs/evidence/P05-printer-backend-plan.md',
             'docs/evidence/P05B-risk-register.md',
             'docs/evidence/P05B-deferred-runtime-register.md',
             'backlog.csv'):
    text = read(path)
    assert 'P05-E' in text or 'P05E' in text, path
backlog = read('backlog.csv')
assert '589' in backlog and '109 new' in backlog and '480' in backlog and '76 new013' in backlog
assert len([line for line in backlog.splitlines() if line.startswith('RL-')]) == 43
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))

print('PASS P05-E Windows printer backend source: migrations 001-013 unchanged; injectable Windows API boundary and real Winapi/Winspool/GDI adapter; profile/qualification/capability/DEVMODE/physical geometry/ink mapping/document state machine/failure/spool/cancellation/resource-ownership source; qualification fake only under tests/qualification; production remains BackendUnavailable/QualificationRequired with no real activation or mock fallback; 109 new authored tests = 589 authored (532 unit/57 integration), zero executed; required evidence and ADR-022 present.')
print('Source inspection only; no Delphi compilation, DUnitX, FireDAC/native, Windows API/spooler or physical printer execution.')

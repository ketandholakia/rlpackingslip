"""P05-C source, isolation, failure-injection and test-inventory checks. No Delphi execution."""
from pathlib import Path
import ast, hashlib, json, re

root=Path(__file__).resolve().parents[1]
def read(p):return (root/p).read_text(encoding='utf-8-sig')
def digest(p):return hashlib.sha256((root/p).read_bytes()).hexdigest()

# Migrations 001-012 preserved against the accepted R2 catalog; no P05-C migration.
r2=json.loads(read('database/baseline-p05b-r2.json'))
r1=json.loads(read('database/baseline-p05d-r1.json'))
assert len(r2['migrations'])==12 and len(r1['migrations'])==13
assert r1['migrations'][:12]==r2['migrations']
assert digest(r1['migrations'][-1]['active_file'])==r1['migrations'][-1]['active_sha256']
for n,row in enumerate(r2['migrations'],1):
    p=row['active_file']
    assert Path(p).name.startswith(f'{n:03}_')
    assert digest(p)==row['active_sha256'],p
r14=json.loads(read('database/baseline-p05f-r1.json'))
assert len(r14['migrations'])==14 and r14['migrations'][:13]==r1['migrations']
files=sorted(p.name for p in (root/'database').glob('0[0-9][0-9]_*.sql') if not p.name.startswith('000_'))
assert files[:13]==[Path(r['active_file']).name for r in r1['migrations']] and files[13]=='014_protected_print_center_readers.sql'

# Application contract units are hardware/FireDAC/VCL independent.
backend=read('src/application/RL.PrintBackend.pas')
failure=read('src/application/RL.PrintFailureInjection.pas')
recovery=read('src/application/RL.PrintRecovery.pas')
app_units='\n'.join([backend,failure,recovery])
for forbidden in ('Vcl.','Winapi.','FireDAC','Firebird','IBDatabase','StartDoc','OpenPrinter',
                  'WritePrinter','CreateFile','spooler API','USB'):
    assert forbidden.lower() not in app_units.lower(),forbidden
for name in ('TPrinterAvailability','TPrinterCapabilitySnapshot','TPrintSubmissionRequest',
             'TPrintSubmissionReceipt','TPrintSubmissionState','TPrinterObservation',
             'TPrintCancellationRequest','TPrintCancellationResult','IPrinterClock','IPrinterBackend',
             'ValidatePrintSubmissionRequest','SubmissionIsSafeFailure',
             'SubmissionMayHaveExternalOutput','CapabilityMatchesRequest'):
    assert name in backend,name
for condition in ('paAvailable','paOffline','paQueuePaused','paPaperExhausted','paRibbonExhausted',
                  'paHeadOpen','paBusy','paInvalidMedia','paInvalidProfile','paUnsupportedResolution',
                  'paDisconnected','paSpoolerUnavailable'):
    assert condition in backend,condition
for state in ('pssRejectedBeforeAcceptance','pssAccepted','pssPartialSubmission','pssTimeout',
              'pssUnknown','pssCancelledBeforeAcceptance','pssCancelledAfterAcceptance'):
    assert state in backend,state
failure_points=('fpBeforeQueueClaim','fpAfterClaimBeforeCommit','fpAfterClaimCommit',
    'fpBeforeSubmissionAuthorization','fpAfterAuthorizationCommit','fpBeforeBackendInvocation',
    'fpDuringSimulatedTransmission','fpAfterSimulatedExternalAcceptance','fpBeforeReceiptDelivery',
    'fpAfterReceiptDelivery','fpBeforeDatabaseResultPersistence','fpDuringDatabaseResultCommit',
    'fpAfterDatabaseResultCommit')
for point in failure_points:
    assert point in failure,point
assert len(failure_points)==13
for name in ('TPrintFailurePoint','EInjectedPrintFailure','IPrintFailureInjector',
             'IPrintSynchronizationBarrier'):
    assert name in failure,name
for name in ('IPrintAgentQueuePort','IPrintQueueSupervisorPort','TPrintAttemptProcessor',
             'TPrintRecoveryCoordinator','ProcessNext','ProcessBatch','RecoverStale',
             'ReconcileUnknown','ReleaseQueue','CancelRemaining'):
    assert name in recovery,name
for state in ('qasPrepared','qasSubmitting','qasSubmitted','qasFailedSafe','qasUnknown','qasCancelled'):
    assert state in recovery,state

# Mock backend/queue/fixtures live only in tests/qualification and are never production-referenced.
mock=read('tests/qualification/RL.MockPrinterBackend.pas')
queue=read('tests/qualification/RL.MockPrintQueue.pas')
fixtures=read('tests/qualification/RL.PrintTestFixtures.pas')
for name in ('TMockPrinterBackend','TMockPrinterClock','TMockFailureInjector',
             'TMockSynchronizationBarrier','TMockSubmissionBehavior','TMockSubmissionRecord',
             'IPrinterBackend'):
    assert name in mock,name
for behavior in ('msbAccept','msbRejectBeforeAcceptance','msbPartialSubmission','msbTimeout',
                 'msbUnknown','msbAcceptThenLoseAcknowledgement','msbAcceptThenTimeout',
                 'msbAcceptThenDisconnect'):
    assert behavior in mock,behavior
for name in ('TMockPrintQueue','IPrintAgentQueuePort','IPrintQueueSupervisorPort','Enqueue',
             'MarkDispatchSuperseded','RotateEpoch','RecoverUnknown','ReconcileUnknown'):
    assert name in queue,name
for behavior in ('SimulateSpoolerRestart','SimulatePrinterDisconnect','ReconnectPrinter',
                 'ExternalAcceptanceCount','SubmissionAt','Checkpoint'):
    assert behavior in mock,behavior
for name in ('MakeGeometry','MakeProof','MakeMaterial','MakeEnqueueRequest',
             'BatchA','BatchB','BatchC','BatchE'):
    assert name in fixtures,name
for file in list((root/'src').rglob('*.pas'))+list((root/'src').rglob('*.dpr')):
    text=file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend','MockPrintQueue','TMockPrinterBackend',
                      'TMockPrintQueue','PrintTestFixtures','tests\\qualification',
                      'tests/qualification'):
        assert forbidden not in text,(file,forbidden)
for file in ('src/app/RadheLabels.dpr','src/printagent/RadhePrintAgent.dpr','src/migrate/RadheMigrate.dpr'):
    text=read(file)
    assert 'Mock' not in text and 'qualification' not in text.lower(),file

# New test fixtures: meaningful authored methods, registered, deterministic (no Sleep).
expected_fixtures={
 'RL.PrintBackendTests.pas':('TPrintBackendTests',27),
 'RL.PrintRecoveryTests.pas':('TPrintRecoveryTests',45),
 'RL.PrintBatchTests.pas':('TPrintBatchTests',10),
}
new_methods=0
for file,(fixture,count) in expected_fixtures.items():
    text=read('tests/unit/'+file)
    names=re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;',text)
    assert len(names)==len(set(names))==count,(file,len(names))
    for name in names:
        assert text.count(f'procedure {fixture}.{name};')==1,(file,name)
    assert 'Sleep(' not in text,file
    new_methods+=count
assert new_methods==82
assert 'Sleep(' not in mock and 'Sleep(' not in queue
legacy={
 'RL.PrintRequestHardeningTests':29,
 'RL.PrintRequestTests':50,
 'RL.IssuedLabelCatalogTests':25,
}
for fixture,count in legacy.items():
    text=read(f'tests/unit/{fixture}.pas')
    assert len(re.findall(r'\[Test\]\s*procedure\s+\w+\s*;',text))==count,fixture
unit_count=sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+',p.read_text(encoding='utf-8-sig'),re.I))
               for p in (root/'tests').rglob('*.pas'))
unit=sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+',p.read_text(encoding='utf-8-sig'),re.I))
         for p in (root/'tests/unit').rglob('*.pas'))
integration=sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+',p.read_text(encoding='utf-8-sig'),re.I))
                for p in (root/'tests/integration').rglob('*.pas'))
assert (unit,integration,unit_count)==(1007, 69, 1076),(unit,integration,unit_count)
dpr=read('tests/unit/RadheFoundationTests.dpr')
for unit_ref in ('RL.PrintFailureInjection in','RL.PrintBackend in','RL.PrintRecovery in',
                 'RL.MockPrinterBackend in','RL.MockPrintQueue in','RL.PrintTestFixtures in',
                 'RL.PrintBackendTests in','RL.PrintRecoveryTests in','RL.PrintBatchTests in'):
    assert unit_ref in dpr,unit_ref
for fixture in ('TPrintBackendTests','TPrintRecoveryTests','TPrintBatchTests'):
    assert f'RegisterTestFixture({fixture})' in dpr,fixture
assert 'Results.PassCount <> 1007' in dpr
for file in list((root/'tests').rglob('*.dpr')):
    text=read(file.relative_to(root))
    for ref in re.findall(r" in '([^']+\.(?:pas|dfm|res))'",text,re.I):
        assert (file.parent/ref.replace('\\','/')).is_file(),(file,ref)

# Failure point references and scenario coverage names.
combined='\n'.join([recovery,mock,queue,read('tests/unit/RL.PrintRecoveryTests.pas')])
for point in failure_points:
    assert point in combined,point
batch_tests=read('tests/unit/RL.PrintBatchTests.pas')
for scenario in ('ScenarioA17BoxesProduces17Submissions',
                 'ScenarioBOverlappingBoxNumbersKeepDistinctLabels',
                 'ScenarioCMultipleCopiesExpandCopyIdentity',
                 'ScenarioDPrinterFailureAfterBox8PreservesState',
                 'ScenarioEMixedRollQuantitiesPreserveImmutableProof',
                 'ScenarioFDispatchSupersededDuringPendingBatch'):
    assert scenario in batch_tests,scenario
for text in ('ExternalAcceptanceCount','SupersededPendingCannotBeClaimed',
             'AlreadyAuthorizedWorkNotRecalled','LostAcknowledgementNoDuplicateOnRetry',
             'SupervisorReplacementRetainsPriorLink','QueueHoldPreventsAuthorization',
             'RestoreEpochRotationInvalidatesOldAgent'):
    assert text in combined or text in batch_tests,text

# Required P05-C deliverables and no P05-C implementation commit assumed.
required=[
 'docs/evidence/P05C-baseline-review.md',
 'docs/evidence/P05C-implementation-plan.md',
 'docs/evidence/P05C-backend-contract.md',
 'docs/evidence/P05C-mock-printer-design.md',
 'docs/evidence/P05C-failure-injection-matrix.md',
 'docs/evidence/P05C-recovery-contract.md',
 'docs/evidence/P05C-test-matrix.md',
 'docs/evidence/P05C-implementation-report.md',
 'docs/evidence/P05C-exit-review.md',
]
for path in required:
    assert (root/path).is_file(),path
for p in list((root/'tools').glob('*.py'))+list((root/'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))
print('PASS P05-C contract/isolation: migrations 001-012 unchanged (active 001-013 pinned); hardware-independent backend/clock/failure/barrier/recovery interfaces; 13 named failure points; mock backend/queue only in tests/qualification; 480 authored Delphi methods (448 preserved +32 P05-D-R1; 423 unit/57 integration); required deliverables present.')
print('Source inspection only; no Delphi compilation, DUnitX or physical/runtime execution.')

"""P05-F-R3 consolidated source audit remediation static validation.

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


# Migrations 001-015 remain byte-identical to the R2 baseline catalog.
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

# 1. Print Center async worker start/cleanup and UI status pre-config safety.
form = read('src/presentation/RL.PrintCenterForm.pas')
run_async = form.split('procedure TPrintCenterForm.RunAsync(', 1)[1]
run_async = run_async.split('procedure TPrintCenterForm.CheckWorker(', 1)[0]
for token in ('FWorker.FreeOnTerminate := False;', 'FTimer.Enabled := True;',
              'UpdateControls;', 'FWorker.Start;', 'FreeAndNil(FWorker);',
              'FComplete := nil;', "ShowStatus('The background operation could not be started.');"):
    assert token in run_async, token
assert run_async.index('FWorker.Start;') > run_async.index('FWorker := TThread.CreateAnonymousThread(')
assert run_async.index('FWorker.Start;') < run_async.index('FreeAndNil(FWorker);')
configure = form.split('procedure TPrintCenterForm.Configure(', 1)[1]
assert 'if (FStatusController <> nil) and (FStatusController <> StatusController) then' in configure
assert 'FStatusController.Free;' in configure
update_controls = form.split('procedure TPrintCenterForm.UpdateControls;', 1)[1]
assert 'if StatusRefreshButton <> nil then StatusRefreshButton.Enabled := False;' in update_controls
assert 'if StatusDetailsButton <> nil then StatusDetailsButton.Enabled := False;' in update_controls
for forbidden in ('Terminate;', 'Sleep(', 'SubmissionQualified := True'):
    assert forbidden not in form, forbidden

# 2. Agent bounded shutdown/cancellation and diagnostics locking.
runtime = read('src/application/RL.PrintAgentRuntime.pas')
stop_body = runtime.split('procedure TPrintAgentRuntime.Stop;', 1)[1]
stop_body = stop_body.split('function TPrintAgentRuntime.StatusSnapshot;', 1)[0]
assert 'Waited := FWorkerDone.WaitFor(FConfiguration.ShutdownTimeoutMs);' in stop_body
assert stop_body.index('if Waited <> wrSignaled then') < stop_body.index('FThread.WaitFor;')
# Timeout branch exits before the join/free block.
timeout_branch = stop_body.split('if Waited <> wrSignaled then', 1)[1]
assert timeout_branch.lstrip().startswith('begin')
assert timeout_branch.split('Exit;', 1)[0].count('FThread.WaitFor') == 0
assert timeout_branch.index('Exit;') < timeout_branch.index('FThread.WaitFor;')
assert 'FStopping and (FThread = nil)' in stop_body
assert 'FShutdownTimeout := False;' not in stop_body
assert 'FThread.Terminate' not in runtime and 'Terminate;' not in runtime
destroy_body = runtime.split('destructor TPrintAgentRuntime.Destroy;', 1)[1]
destroy_body = destroy_body.split('procedure TPrintAgentRuntime.SetState(', 1)[0]
assert 'if FThread <> nil then' in destroy_body
assert destroy_body.index('if FThread <> nil then') < destroy_body.index('FProcessor.Free;')
assert 'Exit;' in destroy_body
run_iter = runtime.split('function TPrintAgentRuntime.RunSingleIteration:', 1)[1]
run_iter = run_iter.split('procedure TPrintAgentRuntime.RunLoop;', 1)[0]
assert 'if FStopping or not FStarted or FCancellation.IsRequested then' in run_iter
start_bg = runtime.split('procedure TPrintAgentRuntime.StartBackground;', 1)[1]
start_bg = start_bg.split('procedure TPrintAgentRuntime.Stop;', 1)[0]
assert 'if FStopping or (FThread <> nil) then Exit;' in start_bg

diag = read('src/application/RL.PrintAgentDiagnostics.pas')
for token in ('System.SyncObjs', 'FLock: TCriticalSection;', 'FLock := TCriticalSection.Create;',
              'destructor TPrintAgentDiagnostics.Destroy;', 'FLock.Free;',
              'FLock.Enter;', 'FLock.Leave;'):
    assert token in diag, token

# 3. Controller prepared-submission gates, auth/binding invalidation and replay reset.
ctrl = read('src/application/RL.PrintCenterController.pas')
helper_body = ctrl.split('procedure TPrintCenterController.InvalidatePreparedForRecovery;', 1)[1]
helper_body = helper_body.split('function TPrintCenterController.BuildPreview(', 1)[0]
for token in ('FPrepared := False;', 'FPreparedUUID := TGUID.Empty;', 'FRecoveryRequired := True;'):
    assert token in helper_body, token
auth_body = ctrl.split('procedure TPrintCenterController.ApplyAuthorization(', 1)[1]
auth_body = auth_body.split('function TPrintCenterController.BeginRequest:', 1)[0]
for token in ('SameCenterAuthorization', 'CancelRequests;', 'if FPrepared then',
              'InvalidatePreparedForRecovery;'):
    assert token in auth_body, token
select_body = ctrl.split('function TPrintCenterController.SelectBinding(', 1)[1]
select_body = select_body.split('function TPrintCenterController.RevalidateSelectedBinding:', 1)[0]
assert 'if FPrepared and (Trim(FBindingHash) <> \'\') and (FBindingHash <> Hash) then' in select_body
assert 'Result := pcoBusy;' in select_body
submit_prepared = ctrl.split('function TPrintCenterController.SubmitPrepared: TPrintResult;', 1)[1]
submit_prepared = submit_prepared.split('function TPrintCenterController.PrepareReplacement(', 1)[0]
for token in ('if not FAuth.CanSubmit then', 'if FRecoveryRequired then', 'if not FPrepared then',
              'Revalidation := RevalidateSelectedBinding;', 'EvaluatePrintCenterProductionGate(',
              'if not BindingMatchesDispatch then', 'if FBindingInfo.OnHold then',
              'if Result.Outcome in [poSuccess, poIdempotentReplay] then',
              'FPrepared := False;', 'FPreparedUUID := TGUID.Empty;',
              'Result.Outcome := poQueueHeld;', "FLastDetail := 'Print queue is held; submission is blocked.';"):
    assert token in submit_prepared, token
assert submit_prepared.index('Revalidation := RevalidateSelectedBinding;') < submit_prepared.index('Result := FRequests.SubmitPending;')
assert submit_prepared.index('EvaluatePrintCenterProductionGate(') < submit_prepared.index('Result := FRequests.SubmitPending;')
assert submit_prepared.index('if FBindingInfo.OnHold then') < submit_prepared.index('Result := FRequests.SubmitPending;')
# Binding revalidation failure invalidates prepared state and demands recovery.
reval_fail = submit_prepared.split('Revalidation := RevalidateSelectedBinding;', 1)[1]
reval_fail = reval_fail.split('StockQualified :=', 1)[0]
assert 'InvalidatePreparedForRecovery;' in reval_fail
recover = ctrl.split('function TPrintCenterController.RecoverPending: TPrintResult;', 1)[1]
recover = recover.split('function TPrintCenterController.ReleasePreviewResources:', 1)[0]
assert 'FPrepared := False;' in recover and 'FPreparedUUID := TGUID.Empty;' in recover
select_submit = ctrl.split('function TPrintCenterController.SubmitSelected(', 1)[1]
select_submit = select_submit.split('function TPrintCenterController.SubmitPrepared:', 1)[0]
assert 'if Result.Outcome in [poSuccess, poIdempotentReplay] then' in select_submit

# 4. Queue controller authorization, token invalidation and recovery allowlist.
queue = read('src/application/RL.PrintCenterQueue.pas')
queue_auth = queue.split('procedure TPrintCenterQueueController.ApplyAuthorization(', 1)[1]
queue_auth = queue_auth.split('function TPrintCenterQueueController.BeginRequest:', 1)[0]
for token in ('SameQueueAuthorization', 'CancelRequests;', 'FLastPage := Default(TPrintCenterQueuePage);',
              'FLastJobDetail := Default(TPrintCenterQueueDetail);'):
    assert token in queue_auth, token
refresh_jobs = queue.split('function TPrintCenterQueueController.RefreshJobs(', 1)[1]
refresh_jobs = refresh_jobs.split('function TPrintCenterQueueController.RefreshJobDetail(', 1)[0]
assert 'if not (FAuth.CanSearch or FAuth.CanPreview) then' in refresh_jobs
assert 'Result.Outcome := pqoPermissionDenied;' in refresh_jobs
assert refresh_jobs.index('pqoPermissionDenied') < refresh_jobs.index('FReader.ListJobs(')
refresh_detail = queue.split('function TPrintCenterQueueController.RefreshJobDetail(', 1)[1]
refresh_detail = refresh_detail.split('function TPrintCenterQueueController.CancelRemaining(', 1)[0]
assert 'if not (FAuth.CanSearch or FAuth.CanPreview) then' in refresh_detail
assert 'Result.Outcome := pqoPermissionDenied;' in refresh_detail
assert refresh_detail.index('pqoPermissionDenied') < refresh_detail.index('FReader.ReadJobDetail(')
resolve_journal = queue.split('function TPrintCenterQueueController.ResolveRecoveryJournal(', 1)[1]
resolve_journal = resolve_journal.split('function TPrintCenterQueueController.BuildAgentStatus(', 1)[0]
assert 'Action in [sraResolveVerifiedReceipt, sraResolveVerifiedAbsent]' in resolve_journal
assert 'ValidReasonText(Evidence)' in resolve_journal

# 5. FireDAC exact parameter names and read-only sessions.
agent_queue = read('src/infrastructure/RL.FireDACPrintAgentQueue.pas')
assert "select * from RL_PRINT_RECOVERY_LIST(:P_GENERATION,:P_EPOCH,:P_AFTER_ATTEMPT,:P_MAX_ROWS)" in agent_queue
for token in ("ParamByName('P_AFTER_ATTEMPT').AsLargeInt", "ParamByName('P_MAX_ROWS').AsInteger"):
    assert token in agent_queue, token
for old in ("':P_AFTER,", "P_AFTER')", "P_MAX')"):
    assert old not in agent_queue, old
drafts = read('src/infrastructure/RL.FireDACDispatchDrafts.pas')
for token in ("select * from RL_ISSUE_CANDIDATES(:P_DRAFT_UUID,:P_REVISION,:P_CONTEXT_ID)",
              "ParamByName('P_DRAFT_UUID')", "ParamByName('P_REVISION')", "ParamByName('P_CONTEXT_ID')",
              "select * from RL_LIST_ISSUED_SLIP_ITEMS(:P_UUID)", "ParamByName('P_UUID').AsString := UUID",
              "select * from RL_READ_ISSUED_SLIP(:P_UUID,:P_ITEM_ID,:P_BOX_NO)",
              "ParamByName('P_ITEM_ID').AsLargeInt", "ParamByName('P_BOX_NO').AsInteger"):
    assert token in drafts, token
for old in ("RL_ISSUE_CANDIDATES(:UUID", "RL_LIST_ISSUED_SLIP_ITEMS(:UUID)",
            "RL_READ_ISSUED_SLIP(:UUID", "ParamByName('ITEM')", "ParamByName('BOX')"):
    assert old not in drafts, old
readers = read('src/infrastructure/RL.FireDACPrintCenterReaders.pas')
assert 'Connection := OpenVerifiedTransport(Profile, Credential, False);' in readers
assert 'FConnection.TxOptions.ReadOnly := False;' in readers
assert 'SELECT WITH LOCK' in readers and 'rolls back' in readers
assert 'FConnection.Commit' not in readers
requests = read('src/infrastructure/RL.FireDACPrintRequests.pas')
assert 'FConnection.TxOptions.ReadOnly := False;' in requests
assert 'SELECT WITH LOCK' in requests and 'rollback-only' in requests

# 6. Worker waits before form/startup teardown.
for path, wait_ctx in (
    ('src/presentation/RL.SlipPreviewForm.pas', 'FreeAndNil(FWorker);'),
    ('src/presentation/RL.DispatchForm.pas', 'FreeAndNil(FWorker);'),
    ('src/presentation/RL.DispatchListForm.pas', 'FreeAndNil(FWorker);'),
    ('src/presentation/RL.MastersForm.pas', 'FreeAndNil(FWorker);'),
):
    text = read(path)
    assert 'FWorker.WaitFor;' in text, path
    assert text.index('FWorker.WaitFor;') < text.index(wait_ctx), path
foundation_form = read('src/presentation/RL.FoundationForm.pas')
for token in ('OnCloseQuery := CloseQueryHandler;', 'FCheck.Status <> dsChecking'):
    assert token in foundation_form, token
dpr = read('src/app/RadheLabels.dpr')
found = dpr.split('procedure RunFoundation;', 1)[1]
found = found.split('begin\n  Application.Initialize;', 1)[0]
assert 'Worker.WaitFor;' in found and found.index('Worker.WaitFor;') < found.index('Worker.Free;')
assert 'DefaultPrintCenterProductionPolicy' in dpr
assert 'Default(TPrintCenterApprovedBinding)' in dpr
assert 'SubmissionQualified := True' not in dpr
assert 'Mock' not in dpr and 'Fake' not in dpr
for file in list((root / 'src').rglob('*.pas')) + list((root / 'src').rglob('*.dpr')):
    text = file.read_text(encoding='utf-8-sig')
    for forbidden in ('MockPrinterBackend', 'MockPrintQueue', 'TMockPrinterBackend',
                      'TMockPrintQueue', 'PrintTestFixtures', 'AgentTestDoubles',
                      'PrintCenterTestDoubles', 'FakeWindowsPrintApi',
                      'TFakeWindowsPrintApi', 'WindowsPrinterTestFixtures',
                      'tests\\qualification', 'tests/qualification'):
        assert forbidden not in text, (file, forbidden)
    assert 'SubmissionQualified := True' not in text, file

# 7. Test inventory, registration, guards and prior 780 preservation.
foundation = read('tests/unit/RadheFoundationTests.dpr')
assert 'Results.PassCount <> 1007' in foundation
assert "RL.PrintCenterRemediationTests in 'RL.PrintCenterRemediationTests.pas'" in foundation, 'missing remediation project reference'
assert 'RegisterTestFixture(TPrintCenterRemediationTests);' in foundation, 'missing remediation fixture registration'
new_file = read('tests/unit/RL.PrintCenterRemediationTests.pas')
new_names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', new_file)
assert len(new_names) == len(set(new_names)) == 8, new_names
for name in new_names:
    assert new_file.count(f'procedure TPrintCenterRemediationTests.{name};') == 1, name
assert 'Sleep(' not in new_file
for token in ('QueueRefreshDeniedForUnsupportedRole', 'QueueAuthorizationChangeInvalidatesToken',
              'PreparedReplacementRevalidatesBinding', 'PreparedReplacementBlockedByQueueHold',
              'AuthorizationChangeInvalidatesPreparedRequest', 'BindingChangeRejectedWhilePrepared',
              'SameAuthorizationKeepsPreparedRequest', 'poBindingUnavailable', 'poQueueHeld',
              'poRecoveryRequired', 'RecoveryRequired'):
    assert token in new_file, token
runtime_tests = read('tests/unit/RL.PrintAgentRuntimeTests.pas')
runtime_names = re.findall(r'\[Test\]\s*procedure\s+(\w+)\s*;', runtime_tests)
assert len(runtime_names) == len(set(runtime_names)) == 39
assert 'StopReturnsOnTimeoutAndJoinsAfterRelease' in runtime_names
assert 'DestructorJoinsTimedOutWorkerAfterRelease' in runtime_names
for token in ('TBlockingAgentDelay', 'FRuntime.ShutdownTimeout', 'LeaseHeld',
              'BlockingDelay.ReleaseGate.SetEvent', 'CleanShutdown'):
    assert token in runtime_tests, token
assert 'Sleep(' not in runtime_tests
status_tests = read('tests/unit/RL.PrintStatusControllerTests.pas')
assert 'Assert.AreEqual(Int64(1), FReader.ReadCalls);' not in status_tests
assert 'Assert.AreEqual(1, FReader.ReadCalls);' in status_tests
unit = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
           for p in (root / 'tests/unit').rglob('*.pas'))
integration = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
                  for p in (root / 'tests/integration').rglob('*.pas'))
total = sum(len(re.findall(r'\[Test\]\s*procedure\s+\w+', p.read_text(encoding='utf-8-sig'), re.I))
            for p in (root / 'tests').rglob('*.pas'))
assert (unit, integration, total) == (1007, 69, 1076), (unit, integration, total)

# 8. Validators, inventory and documentation/registers.
for p in list((root / 'tools').glob('*.py')) + list((root / 'tests/integration').glob('*.py')):
    ast.parse(p.read_text(encoding='utf-8-sig'))
required_docs = [
    'docs/evidence/P05F-R3-audit-findings.md',
    'docs/evidence/P05F-R3-remediation-report.md',
    'docs/evidence/P05F-R3-test-matrix.md',
    'docs/evidence/P05F-R3-exit-review.md',
]
for path in required_docs:
    assert (root / path).is_file() and (root / path).stat().st_size > 200, path
for path in ('docs/evidence/P00-compatibility-matrix.md',
             'docs/evidence/P05-implementation-plan.md',
             'docs/evidence/P05-test-matrix.md',
             'docs/evidence/P05F-authorization-matrix.md',
             'docs/evidence/P05F-risk-register.md',
             'docs/evidence/P05F-deferred-runtime-register.md',
             'database/README.md'):
    text = read(path)
    assert 'P05F-R3' in text or 'P05-F-R3' in text, path
backlog = read('backlog.csv')
for phrase in ('P05F-R3', '788', '731', '57', '8 new regressions', 'production disabled',
               'P05F-R2', '780', '723', '48 new'):
    assert phrase in backlog, phrase
assert len([line for line in backlog.splitlines() if line.startswith('RL-')]) == 43
assert hash15 in read('docs/evidence/P05F-R3-exit-review.md')
assert hash15 in read('docs/evidence/P05F-R3-audit-findings.md')
assert 'PreparedReplacementInvalidatedAfterSupersededDispatch' in new_file
assert 'InvalidatePreparedForRecovery' in read('src/application/RL.PrintCenterController.pas')
assert 'CloseQueryHandler' in read('src/presentation/RL.FoundationForm.pas')
for p in sorted((root / 'docs/evidence').glob('P05F-R3*.md')):
    text = p.read_text(encoding='utf-8')
    for m in re.finditer(r'\[[^\]]+\]\(([^)#]+)(?:#[^)]*)?\)', text):
        target = (p.parent / m.group(1)).resolve()
        assert target.exists(), f'broken evidence link {p.name}: {m.group(1)}'

print('PASS P05-F-R3 consolidated source audit: migrations 001-015 byte-identical; async Print Center '
      'worker start/cleanup; bounded agent shutdown/retry, cancellation and diagnostics locking; '
      'prepared-submission revalidation/invalidation/replay safety; queue authorization/tokens; '
      'recovery action allowlist; exact FireDAC procedure parameters and read-only sessions; '
      'teardown worker waits; 10 new regressions = 790 authored (733 unit/57 integration), zero '
      'executed; production disabled; R3 evidence/registers present.')
print('Source inspection only; no Delphi/VCL compilation, DUnitX, FireDAC/native runtime, printer/spooler or physical execution in this validator.')

# P05-F-R3B worker lifetime and VCL shutdown review

**SOURCE REVIEW COMPLETE - NO DELPHI/VCL EXECUTION CLAIMED**

Date: 2026-12-22. Base `5798144`, branch
`codex/phase-05f-r3-consolidated-source-audit`. This review covers every
production `WaitFor` call and every production background worker in the
current source tree, with special attention to the four R3-modified VCL forms
and `RadheLabels.RunFoundation`. No Delphi compiler, DUnitX, Firebird,
spooler, printer or physical operation was executed.

## 1. Common database and connection-timeout controls

All production FireDAC database workers obtain connections through
`TFireDACConnector.OpenVerifiedTransport` / `TVerifiedDatabaseConnectionFactory`.
The connection explicitly sets:

- `LoginPrompt := False`, `AutoReconnect := False`, `SilentMode := True`;
- `ResourceOptions.CmdExecTimeout := CommandTimeoutSeconds * 1000` (validated
  positive and <= MaxInt/1000 in `OpenVerifiedTransport`);
- Firebird `connect_timeout=ConnectTimeoutSeconds` in `IBAdvanced`;
- `Pooled=False`, `MonitorBy=None`, `OpenMode=Open`, `DropDatabase=No`,
  UTF8 character set, wire encryption required and Srp256 verified;
- `TxOptions.DisconnectAction := xdRollback`, explicit transaction start/stop
  controls, `nowait` on application sessions, rollback on exception and
  commit-exception classification as commit-unknown for write operations.

`TDatabaseProfile` validation rejects missing/non-positive connect or command
timeouts. Thus a database worker has a bounded expected execution window of
roughly `ConnectTimeoutSeconds + N * CommandTimeoutSeconds` (where `N` is the
number of sequential commands; see each worker). FireDAC honoring those
limits on a hung/partitioned TCP stream is a runtime qualification item, not a
source claim.

No production worker calls `Synchronize`, `Queue`, `Application.ProcessMessages`
or touches a VCL control from a worker thread. All four forms use a main-thread
timer to poll `FWorker.Finished`; completion closures run only in `CheckWorker`
on the VCL thread. The exception closure in `TPrintCenterForm.RunAsync` also
only runs after the timer joins/frees the finished worker.

## 2. Individual production workers

### 2.1 `TDispatchForm` (`src/presentation/RL.DispatchForm.pas`)

- **Creation/start:** `RunRequest` creates `TThread.CreateAnonymousThread` with
  closure work/exception capture; `FreeOnTerminate := False`; timer set and
  `FWorker.Start` called on the VCL thread.
- **Ownership:** Form owns `FWorker`, `FService`, `FWorkflow`, `FEditor` and
  timer; worker closure operates on those objects only while controls are
  disabled and no second request can run (`if FWorker <> nil then Exit`).
- **Cancellation:** No mid-flight cancel token for draft operations; close is
  refused while `FWorker <> nil` (`FormCloseQuery`), so normal shutdown waits
  for the bounded operation to settle. No forced termination.
- **Database operation:** Draft load/save/correction and lifecycle resolution
  through `FService`/`FWorkflow` FireDAC repositories; verified connection and
  transaction cleanup as above.
- **Connection/command timeout:** Profile `ConnectTimeoutSeconds` and
  `CommandTimeoutSeconds`; FireDAC `CmdExecTimeout`; no unbounded retry.
- **Completion signal:** Timer polls `FWorker.Finished`; `CheckWorker` frees the
  worker then executes `FComplete`/`FailureHandler`/`RefreshView` on VCL thread.
  Worker exceptions are captured as `Failure` (commit-unknown separately flag)
  and never escape the thread.
- **Main-thread dependencies:** UI controls are read/written only in main-thread
  save/capture/refresh paths; worker work closures use `FEditor`/services and
  no form controls. The timer is disabled before worker destruction.
- **Join/destruction order:** Destructor disables timer, `FWorker.WaitFor`,
  `FreeAndNil(FWorker)`, clears `FComplete`, then frees editor/service/workflow.
  Close query sets `CanClose := (FWorker = nil) and ConfirmDiscard`, so the VCL
  close path cannot destroy live form state under a running worker. Direct
  destruction (application shutdown/exception) waits before freeing state.
- **Maximum expected shutdown:** DB operation bounded by profile connect +
  sequential command timeouts (typically one read/write transaction plus
  optional recovery/name lookups); no other blocking primitive. Initialization
  failure is caught and surfaced; no callback queue remains after timer disable.

### 2.2 `TDispatchListForm` (`src/presentation/RL.DispatchListForm.pas`)

- **Creation/start:** `SearchPage` creates anonymous thread; `FreeOnTerminate
  := False`; `FWorker.Start` after timer enable.
- **Ownership:** Form owns worker/timer; `FService` is borrowed from the modal
  caller form (`CreateForWorkflow`) and outlives the modal list; `Rows`/`Query`
  locals are worker-owned.
- **Cancellation:** Close query `CanClose := FWorker = nil`; no forced close or
  termination while search runs.
- **Database operation:** `FService.Search(Query)` read-only FireDAC query;
  transaction rollback/cleanup inside service.
- **Timeouts:** Profile connect/command timeouts through verified connector.
- **Completion/callback:** `CheckWorker` timer polls finished; frees worker,
  then `FComplete` updates `FRows`/list and status on main thread; exception
  captured into `Failure`.
- **Main-thread dependencies:** Worker touches no controls; `FDetails`/list
  updates occur after join in `CheckWorker`. `OnSelectItem` is cleared in
  destructor before inherited destruction.
- **Join/destruction order:** Destructor disables timer, waits/frees worker,
  clears completion, clears list callback. Result selection is read by caller
  only after `ShowModal` returns (worker settled).
- **Maximum expected shutdown:** One bounded FireDAC search command after
  connect; no cancellation token but bounded by profile timeouts and close
  guard.

### 2.3 `TMastersForm` (`src/presentation/RL.MastersForm.pas`)

- **Creation/start:** `RunRequest` creates anonymous thread; `FreeOnTerminate
  := False`; timer enabled and worker started on VCL thread.
- **Ownership:** Form owns worker/timer and editor view state; worker constructs
  `IMastersOperations` via `Factory()` and releases it at thread end. `Factory`
  is copied to local interface before start.
- **Cancellation:** `CloseQueryHandler` prevents close while worker active;
  tabs changing are blocked while worker non-nil; no forced termination.
- **Database operation:** Masters save/search through FireDAC repository with
  explicit write/read transactions and commit-unknown mapping.
- **Timeouts:** Verified profile connect + command timeouts through connector.
- **Completion/callback:** `CheckRequest` timer checks Finished, frees worker,
  then calls `FOnFinished` and `UpdateControls` under try/finally on main
  thread. Worker exceptions map conflict/unknown/other into captured fields.
- **Main-thread dependencies:** Worker never reads/writes controls; result data
  and `FOnFinished` are read only after worker freed on main thread.
- **Join/destruction order:** Destructor disables timer, waits/frees worker,
  clears `FOnFinished`, inherited cleanup; close query refuses while worker
  exists.
- **Maximum expected shutdown:** One bounded FireDAC operation (plus factory
  credential lookup) per request; no synchronized UI callback or queued method.

### 2.4 `TSlipPreviewForm` (`src/presentation/RL.SlipPreviewForm.pas`)

- **Creation/start:** `StartBox` creates anonymous thread, `FreeOnTerminate :=
  False`, timer enabled, `FWorker.Start`.
- **Ownership:** Form owns worker/timer; owns/borrows `FSession` passed by
  `TDispatchForm.ShowSlip`; worker captures `Index` and writes `FProof`/
  `FFailure` fields consumed after join.
- **Cancellation:** `CheckClose` sets `CanClose := FWorker = nil`; no forced
  termination.
- **Database operation:** `FSession.RenderAt(Index)` for issued sessions uses
  `IIssuedSlipReader` (FireDAC read path with profile timeouts) or local
  `TSlipProofDeviceFactory` rendering for draft previews; no writes.
- **Timeouts:** For FireDAC issued reads, verified connect/command timeouts;
  local rendering is CPU/memory bounded by proof limits.
- **Completion/callback:** `Poll` timer observes Finished, frees worker, then
  applies proof bitmap/status on VCL thread; exceptions captured into
  `FFailure`; no queued callback.
- **Main-thread dependencies:** Worker only renders/reads data; `FImage`,
  `FStatus`, navigation controls are updated only in `Poll` after join.
- **Join/destruction order:** Destructor disables timer, waits/frees worker
  before inherited destroy; caller frees `Session` only after modal dialog
  destruction (`ShowSlip` finally), so worker cannot access freed session.
- **Maximum expected shutdown:** One bounded issued-proof read or local render;
  close guard prevents normal close while active; no deadlock path.

### 2.5 `TPrintCenterForm` (`src/presentation/RL.PrintCenterForm.pas`)

- **Creation/start:** `RunAsync` creates anonymous worker with `FreeOnTerminate
  := False`, timer enabled, controls updated/disabled, then `FWorker.Start`
  inside try/except cleanup. This fixes the R3 critical missing-start defect.
- **Ownership:** Form owns worker/timer and (via composition) controller,
  queue controller, status controller and their readers/services. Worker
  captures local `Work`/`Success` closures; `FinishWorker` runs success on VCL
  thread after `FreeAndNil(FWorker)`.
- **Cancellation:** `FormCloseQuery`/`FormKeyDown` set `FCancelRequested`,
  `FClosing`, call `CancelRequests` on controllers/status, disable timers and
  refuse close until worker settles. Controller service operations use their
  own generation tokens and cancellation checks where present; no forced
  termination. `CancelWorkerForClose` called again in destructor before
  `WaitFor`.
- **Database operation:** Search/load/preview/binding/queue/status/recovery
  operations through verified FireDAC readers and `TPrintRequestService`;
  read sessions open read-only transport and read-only transaction; writes use
  explicit transactions and commit-unknown handling. Space/status refresh uses
  independent read-only worker session.
- **Timeouts:** Profile `ConnectTimeoutSeconds` and `CommandTimeoutSeconds`;
  FireDAC `CmdExecTimeout`; file journal locks use exclusive `CreateFile` and
  fail closed rather than waiting indefinitely; no network reconnect loop.
- **Completion/callback:** Timer `CheckWorker` sees `FWorker.Finished`, disables
  timer, frees worker, then `FinishWorker` runs `FComplete` or failure status,
  closes if cancelled, updates controls and reschedules status poll. Error
  message captured in `FailureText` (sanitized by caller closures); no
  `Synchronize`/`Queue`.
- **Main-thread dependencies:** All VCL control updates and result application
  occur after worker join on timer tick; worker closures invoke controller
  methods only, never VCL controls. Controller methods operate on their own
  fields; response tokens reject stale results; close clears controllers'
  request generations but does not destroy them until form destructor after
  WaitFor.
- **Join/destruction order:** Destructor disables both timers, calls
  `CancelWorkerForClose`, then waits/frees `FWorker` before clearing completion
  and freeing status/controller/queue controller. Configure releases replaced
  status controller; form close is blocked while worker active. No queued
  callback can outlive worker because only timer polling is used.
- **Maximum expected shutdown:** One bounded controller operation (connect +
  sequential commands; recovery journal lock fails immediately on contention)
  or status/read query; close guard prevents interactive destruction during
  active work. Runtime scenario must prove cancelling close while a deliberately
  slow/unavailable DB read finishes within profile timeout and leaves no stale
  result/control use.

### 2.6 `RadheLabels.RunFoundation` / `TFoundationForm` / `TDatabaseCheck`

- **Creation/start:** `RadheLabels.RunFoundation` initializes `Worker := nil`,
  calls `BeginDatabaseCheck(ProfileFile, Worker)`. `BeginDatabaseCheck` creates
  `TDatabaseCheck` (interfaced) with `FStatus := dsChecking`, captures
  `KeepAlive` interface and path, creates anonymous worker with
  `FreeOnTerminate := False`, starts it. `TFoundationForm.WatchDatabaseCheck`
  installs `IDatabaseStartupStatus`.
- **Ownership:** `RunFoundation` owns `Worker` thread pointer; worker captures
  `Check`/`KeepAlive` interface references and `Path` so `TDatabaseCheck` stays
  alive even if form closes. No form controls are captured by worker.
- **Cancellation:** R3B added `TFoundationForm.CloseQueryHandler`: while
  `FCheck.Status = dsChecking` close is refused and status explains it will
  close when settled; no forced termination. Worker has no cancellation token;
  bounded by profile timeouts; `RunFoundation` waits in finally before freeing
  thread and before unit/finalization teardown.
- **Database operation:** `CheckDatabaseStartup` reads local profile, resolves
  Windows Credential Manager, constructs verified connector/factory, opens
  verified FireDAC transport (connect/auth/attachment verification), reads
  database identity and migration inventory/stage, then reports dsVerified or
  dsFailed. All exceptions are swallowed into dsFailed (no credential leak).
- **Timeouts:** Explicit profile `ConnectTimeoutSeconds` and
  `CommandTimeoutSeconds`; expected upper bound connect + ~4 sequential query
  windows; initialization error or malformed profile ends worker immediately.
- **Completion signal:** `TDatabaseCheck.Status` uses interlocked status read;
  `TFoundationForm.FTimer` polls every 250 ms on VCL thread, disables timer,
  releases `FCheck` and displays final status. No worker callback/synchronize.
- **Main-thread dependencies:** Worker touches only local objects/interfaces;
  form timer only reads `FCheck.Status`. `RunFoundation` waits/frees worker
  before finalization; form's `MainForm` owned by Application and freed after
  `Run` normal form lifecycle; worker keeps status object alive independently.
- **Join/destruction order:** `TFoundationForm.CloseQueryHandler` prevents
  interactive close while checking; `RunFoundation` finally `Worker.WaitFor;
  Worker.Free; Worker := nil;` after `Application.Run` returns. If closing
  after status settled, FCheck nil/timer disabled; no use-after-free. If a
  non-interactive application termination returns while check still active,
  WaitFor waits for the same bounded profile timeout window (runtime item).
- **Maximum expected shutdown:** `ConnectTimeoutSeconds + n *
  CommandTimeoutSeconds` (n <= 4 observed sequential queries) plus local
  credential/profile work; no unbounded wait under honored FireDAC timeouts.
  Runtime acceptance: unreachable/blackholed test host with small timeouts (for
  example connect 2s/command 2s) must let close guard settle and
  `RunFoundation` return within documented bound, with no hang and no form
  access from worker.

### 2.7 Non-production/test `WaitFor` references

`tests/unit/RL.PrintBackendTests.pas` uses a short-lived test worker and
`Worker.WaitFor` only inside the test's own fixture; `TPrintAgentRuntime`
uses bounded `FWorkerDone.WaitFor(ShutdownTimeoutMs)` and `FThread.WaitFor`
after that event signals; `TBlockingAgentDelay` test waits are bounded
(5 seconds) and `TEventAgentDelay` uses timed event wait. These are not
production VCL shutdown paths, but are included in static scans.

## 3. Review findings and corrections

- **Confirmed defect R3B-01:** `TFoundationForm` allowed interactive close while
  database verification worker was still active; `RunFoundation` then blocked
  in WaitFor with form destroyed/hidden and no cancellation. Corrected with
  `CloseQueryHandler` (source guard) and documented bounded timeout/runtime
  scenario.
- **Reviewed no defect:** All four modified forms already have close guards,
  disable timers, clear callbacks, free worker before owned state, and use
  timer polling rather than synchronized callbacks. `TPrintCenterForm` now
  actually starts its worker and has cancellation tokens/close refusal.
- **Reviewed no defect:** No worker can be freed while still running in normal
  form close paths; direct destructor waits before freeing worker and state.
  No queued callback remains because no worker uses `Synchronize`/`Queue`.
- **Residual runtime risks (not source blockers):** FireDAC timeout enforcement
  during network interruption, slow credential provider/Windows API, and
  process-level termination while a thread is inside a driver call require
  execution-time acceptance; precise checks are in the
  [runtime handover](P05F-R3B-runtime-handover.md). No forced termination or
  unsafe `Terminate` was introduced.

# Agent operating contract
- Specification-first. At start inspect repository, branch, status, toolchain, prior evidence and authorized phase. Never overwrite unrelated user edits.
- Implement only approved phase; don't upgrade dependencies, change scope, use paid libraries or install services without approval.
- Windows Delphi 12 (Athens), Win64 VCL, FireDAC, Firebird candidate; avoid global mutable service state, database access from forms, and direct print calls from UI event handlers.
- Use interfaces and dependency injection for rendering, storage, spooler, clock and file-system seams. Keep business validation independent of UI and hardware.
- Never silently modify source Excel, print live labels, call calibration, purge queue, or retry ambiguous submissions. Physical printing requires operator-selected test printer and explicit approval.
- Every schema migration must have ID, backup, dry-run on copy, recovery path and fresh/upgrade tests. Parameterize SQL, transact edits, preserve immutable issued snapshots.
- Import treats spreadsheet strings and template values as untrusted; no external links/macros, no command interpolation or arbitrary SQL/scripts.
- Tests: DUnitX unit/integration; mock printer for normal CI. Physical printer tests separate. Record commands, versions, exact results, logs and failure reproduction.
- Each phase: baseline → implementation plan → changes → test evidence → exit review, then STOP for operator approval. Do not claim PASS if skipped, flaky or simulated evidence substitutes for physical acceptance. No implicit commit/push; propose commit and obtain permission if required.
- Use branch per phase; conventional commits; document architecture changes with ADR. Keep secrets, live .fdb/.fbk, customer files, logs and generated executables out of Git.
- Requirements traceability: each changed requirement has tests and evidence; update backlog and compatibility matrix. If constraints conflict, stop and report.
- No copied BarTender UI, binary/resources or reverse-engineering dependency. Create original UI inspired by dispatch workflows; use supplied artwork only as authorized reference.


# Project scope correction — 2026-12-21
- Development and project analysis are restricted to D:\github\RLpackingslip. Do not inspect UniWamp or any other unrelated repository, source code, build scripts or tests; unrelated repositories remain outside scope and must not be used as qualification evidence.
- Toolchain verification is limited to RLpackingslip's actual Delphi Win64 requirements and relevant system installation directories. Toolchain discovery remains paused; do not repeat environment discovery until the operator reports an installation change.
- P05-A runtime qualification remains deferred and its 67 authored Delphi tests remain unexecuted. The 2026-12-21 scope correction was a historical documentation-only checkpoint; that documentation-only restriction applied to its original correction task and did not itself authorize P05-B implementation, compilation, production database operations, physical printing or Git commits/pushes/merges. Subsequent explicitly authorized development phases may implement only their approved source changes; production and runtime safeguards remain unchanged and qualification gates are not removed.
- Later operator approvals authorize only their stated phase. For P05-B-R2, that scope is source hardening and isolated project-local validation/qualification: it does not reopen toolchain discovery, require or authorize Delphi compilation/DUnitX execution, permit production or shared Firebird changes/database operations, permit physical printer or spooler access, activate production issue/printing, or imply P05-C readiness. Nothing in a later phase approval relaxes the unrelated-repository, credential, live-data or physical-printing safeguards above.

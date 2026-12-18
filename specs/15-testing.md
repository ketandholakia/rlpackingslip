# 15 Testing strategy
Add two-client simultaneous editing/issuing/enqueue, unique request id, role privilege negative checks, agent double claim, network disconnect before/after submit, stale lease and restore queue hold. DUnitX unit tests domain/planner/layout/import/schema/state transitions, integration against disposable real Firebird (not fake substitute), mock spooler with failure injection, golden rendering with pinned fonts/profile, UI smoke on Windows actual driver without physical print, physical tests requiring approval. Each test ID maps to backlog and requirements. Store test data synthetic plus source-derived cases with no real customer names by default in public repo. Reproducibility: record Delphi update/build, Win64, Firebird server/client, driver/model/firmware, dependencies, Windows build, exact commands and reports.
| ID | Check | Gate |
|---|---|---|
| T00 | Win64 build, FireDAC connect/CRUD/rollback, nominal and measured stock settings | P00 |
| T01 | migration fresh and upgrade, uniqueness/FK, transactional rollback, UTF8 | P01 |
| T02 | master active/inactive, lookup, address ownership, optimistic conflict | P02 |
| T03 | full/remainder/mixed packing; duplicates; overflow; issue freeze; corrections | P03 |
| T04 | layout dimensions, rotation, wrap/fitting/missing font, asset hash, invalid shape | P04 |
| T05 | Windows spool mock & real approved fiducials, repeated copies, crash uncertainty, cancel | P05 |
| T06 | workbook 26 rows, 5 groups, duplicate missing group, dates/PO, malformed zip/CSV | P06 |
| T07 | fixed template settings, stock binding, proof and publication | P07 |
| T08 | history filters, reprint exact snapshot, role checks, audit, unknown list | P08 |
| T09 | verified backup restore; interruption, upgrade, install/uninstall; actual end-to-end | P09 |
Performance targets provisional on operator's workstation: UI remains responsive during import/render (worker with cancel), 10k valid rows import dry-run under 15s excluding disk/AV variance, 100-label job preparation under 5s excluding hardware, history paginated. Benchmark and revise explicitly. No live data or printer testing in default CI; no claim of coverage absent test output.

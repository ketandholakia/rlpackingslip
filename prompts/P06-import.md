# P06 — Import
Copy this prompt into OpenCode/Codex in the project root.

Read AGENTS.md, README.md, all approved ADRs, specifications 02,11, backlog.csv and previous evidence. Verify branch/status, baseline and explicit authorization. Stop if previous gate not approved.

## Work
Implement XLSX/CSV bounded import, mapping, staging, conflict review and draft commit.

## Acceptance
26 records/5 groups; 21 valid rows; 5 conflict rows not silently fixed; dates/PO exact, hostile file tests.
Record test T06 and exact commands/results. Add test cases for all changed business invariants and failure boundaries. No manual physical print or service install without permission. No design or product/barcode scope expansion.

## Deliverables
Implementation (P00 spike/evidence only), tests, updated backlog and docs/evidence/P06-exit-review.md using evidence/exit-review-template.md; include changed file inventory, scope exclusions, open issues and proposed next-phase plan. Do not mark PASS if actual evidence missing. Stop for operator approval; no next-phase work or implicit commit/push.

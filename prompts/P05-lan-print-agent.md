# P05 — Lan Print Agent
Copy this prompt into OpenCode/Codex in the project root.

Read AGENTS.md, README.md, all approved ADRs, specifications 03,10,12, backlog.csv and previous evidence. Verify branch/status, baseline and explicit authorization. Stop if previous gate not approved.

## Work
Implement central queue, designated USB agent, Windows driver backend, snapshots and state/ownership fencing. Optional TSPL only after approval.

## Acceptance
Race claim, network failure pre/post send, cancellation, stale token, physical fiducials/3 labels, unknown recovery.
Record test T05 and exact commands/results. Add test cases for all changed business invariants and failure boundaries. No manual physical print or service install without permission. No design or product/barcode scope expansion.

## Deliverables
Implementation (P00 spike/evidence only), tests, updated backlog and docs/evidence/P05-exit-review.md using evidence/exit-review-template.md; include changed file inventory, scope exclusions, open issues and proposed next-phase plan. Do not mark PASS if actual evidence missing. Stop for operator approval; no next-phase work or implicit commit/push.

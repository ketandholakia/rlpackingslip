# P07 supervised physical test — result record template

Fill one copy of this template for every supervised physical test run
(`RadhePrintAgent.exe --test-agent`) and keep it with the stage evidence.
Every field is required; write `N/A` only where the runbook step says a field
does not apply. An unclear or missing entry is itself an unclear result and
stops all testing (review §6).

## 1. Run identity

- Record created (UTC): `____-__-__ __:__:__`
- Operator (name, role): ``
- Supervising supervisor (name, role): ``
- Approved stage/scope reference (e.g. P07 supervised physical test approval dated `____-__-__`): ``

## 2. Test database and host

- Test database GUID/alias: ``
- Private Firebird port (must not be 3050): ``
- Created by `RadheMigrate.exe --apply` on (UTC date): ``
- Host computer name of the run: ``
- Session file path: ``
- Session expiry (from the session file): `____-__-__ __:__:__`

## 3. Users and credentials

- `RL_ADMIN` Credential Manager target: ``
- `RL_SUPERVISOR` Credential Manager target: ``
- `RL_OPERATOR` Credential Manager target: ``
- `RL_AGENT` Credential Manager target: ``
- (Never record passwords here or anywhere in the evidence.)

## 4. Printer and connection checks (runbook step 9)

- Queue name (must be `TSC TTP-384MT`): ``
- Connection type (USB / DIRECT_NETWORK): ``
- DIRECT_NETWORK only — printer's displayed address: ``, approved address in session: ``, match confirmed (yes/no): ``
- USB only — queue shared/available on the bound host confirmed (yes/no): ``
- Queue had no waiting jobs before the test (yes/no): ``
- Label setup published (148 × 100 mm, 2.75 mm gap) on (UTC date/time): ``
- Frozen profile id/revision from the issued slip: ``
- Binding hash from the issued slip (verbatim): ``

## 5. Queue submission (runbook step 10)

- `RadheLabels.exe --test-print-center` started at (UTC): ``
- Submitted by (supervisor name): ``
- Submission accepted / refused: ``
- If refused — refusal text and why the runbook says stop or continue: ``

## 6. Supervised agent run (runbook step 11)

- Command line exactly as run: `RadhePrintAgent.exe --test-agent <agent-config.ini> <local-test-session.json>`
- Started (UTC): ``, finished (UTC): ``
- Exit code: ``
- Agent iteration outcome line: ``
- Test attempt outcome line: ``
- Attempt id from the summary line: ``
- Persisted attempt state from the summary line: ``
- Test ledger figures from the summary line (sent / max / unresolved): `` / `` / ``
- Full console output attached as (file name + SHA-256): ``

## 7. Classification and follow-up

- Documented exit code matches the observed code and message (yes/no): ``
- Classification: accepted (0) / safe refusal (9) / unknown (8) / wait window expired (7) / queue condition, backend or contract (1/4/5)
- If 9 — supervisor-linked reconciliation (RL-130) performed in a new test session: yes/no/planned, reference: ``
- If 8 — queue recovery performed and its outcome: ``
- If anything else — operator reconciliation notes: ``
- Further testing stopped (yes/no — must be yes for 8/9/7 or any undocumented result): ``

## 8. Sign-off

- Operator signature/date: ``
- Supervisor signature/date: ``
- Result recorded in the stage evidence on (UTC date): ``

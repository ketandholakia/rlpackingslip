# P07 supervised physical tests - results, 2026-12-27 and 2026-12-28

Consolidated record of every `RadhePrintAgent.exe --test-agent` run so far.
It follows the fields of `P07-supervised-test-result-record-template.md`, but it
was written after the runs from the run-time notes, session files, ledgers,
console outputs and test database. Fields that were not captured say so.

**Status: supervised test printing observed working for one label and for three
labels. This is not full physical print acceptance, and normal printing remains
off.**

## 1. Environment

- Printer: TSC TTP-384MT, queue `TSC TTP-384MT`, direct network 192.168.1.122 (RAW 9100), 300 dpi.
- Stock: 100 mm across x 150 mm feed, 3 mm gap, turned 90 degrees (ADR-033). The template's "148 x 100 mm, 2.75 mm gap" no longer describes the loaded stock.
- Host `RL1`; private Firebird 5 test database on port 43200, GUID `{96439C1D-AFF5-4A4A-8472-9A6950C8AD71}`.
- Label setup 1 revision 1; binding hash `4def08397e52f39b3b14c85021bd1b6a87c63f128e72cb468fcb84dc7475f42e`.
- Run 1 used executables built before ADR-033. Runs 2 and 3 used Release builds of the ADR-033 source (merged in pull request 6).
- Credentials: Windows Credential Manager; no passwords are recorded.
- Named operator/supervisor identities and signatures: **not recorded**. One person, the operator, approved and checked every run; the assistant drove the screens and started the agent at the operator's request.

## 2. Operator approvals

| Run | Approval as given | Scope |
| --- | --- | --- |
| 1 | "Approve one label" (2026-12-27) | One label, D-1 |
| 2 | "Approve one label" (2026-12-28) | One replacement of failed attempt 1 |
| 3 | "Approve three labels" (2026-12-28) | D-2 boxes 1-3, one at a time |

## 3. Runs

| Run | Session expiry (UTC) | Output written (UTC) | Attempt | Label | Exit | Persisted result | Spool id / bytes | Test ledger (sent/max, unresolved) |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| 1 | 2026-12-27 14:42:40 | 2026-12-27 12:44:35 | 1 | D-1 box 1 | 9 | FAILED_SAFE, `STOCK_GEOMETRY` | 0 / 0 | 0/1, no |
| 2 | 2026-12-28 07:33:00 | 2026-12-28 05:42:05 | 2 | D-1 box 1 (replacement) | 0 | SUBMITTED | 2 / 262318 | 1/1, no |
| 3a | 2026-12-28 07:59:10 | 2026-12-28 06:03:09 | 3 | D-2 box 1 | 0 | SUBMITTED | 3 / 262318 | 1/3, no |
| 3b | same session | 2026-12-28 06:04:48 | 4 | D-2 box 2 | 0 | SUBMITTED | 4 / 262318 | 2/3, no |
| 3c | same session | 2026-12-28 06:05:24 | 5 | D-2 box 3 | 0 | SUBMITTED | 5 / 262318 | 3/3, no |

Console outputs are kept outside Git in the operator's test folder
(`setup-records`). SHA-256:

| File | SHA-256 |
| --- | --- |
| `test-agent-output.txt` | `97394fc3ac7624518955870529a9c054c9f4e719c88b3e6bc979135417ccb0f0` |
| `test-agent-output-2.txt` | `a452d1e473b2232139efdae57b229cc6691d631c02025a43ec622e597445aa53` |
| `test-agent-output-3a.txt` | `78d0a0ed86a774915103d04529bbfd1dd5396929302898fd7ca1521157a734e9` |
| `test-agent-output-3b.txt` | `2659f5cb2705683698107c4aa1a44803d6de92ba1b4b7c8a656426850eb3aea0` |
| `test-agent-output-3c.txt` | `16534c8acc125fa71bee06fa1ec6044a40d981b6e2e710f1b5794067b9ac9c52` |

## 4. Failure in run 1 and follow-up

The label setup is turned 90 degrees. The queue contract swapped width and
height for turned labels while the printer snapshot kept the unswapped stock
size, so the backend refused before sending. Testing stopped. The fix and its
related turned-label faults are described in `adr/ADR-033-turned-label-geometry.md`.
The failed label was replaced through the supervisor replacement action, linked
to attempt 1, under a new approval and a new session.

## 5. Physical observations

All are the operator's answers after looking at the paper.

| Run | Operator answer |
| --- | --- |
| 2 | "Looks right"; later "the size is fine" |
| 3a | "Yes, send next" |
| 3b | "Yes, send last" |
| 3c and the set | "All three good" |

- No photographs were kept.
- No ruler figures were recorded. The 0.5 mm tolerance has **not** been verified.

## 6. Deviations from the runbook and template

- Run 3 was queued from the test Print Center signed in with the operator profile, not the supervisor profile the template expects. Run 2 used the supervisor profile.
- Before-run checks (queue empty, printer idle and reachable) were made before runs 2 and 3; the printer's own displayed address was not re-read by the assistant.
- Physical results were recorded as short chat answers, not signed forms.

## 7. Not tested

- Measured position, size and drift against the 0.5 mm tolerance.
- Fiducial/ruler pattern, logo quality, barcode or scan checks.
- Paper-out, ribbon-out, pause, printer off, network loss and recovery from an unclear (exit 8) result.
- Copies greater than one, runs longer than three labels, USB connection, any other printer or stock.
- Normal (non-test) printing.

## 8. Open items

- The D-2 label heading read "RALLIS, DAHEJ" (from the label setup) while the customer field read TEST CUSTOMER. How the heading is chosen must be checked before real use with other customers.
- Turning on normal printing needs its own review and operator approval.

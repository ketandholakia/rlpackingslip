# P06 Excel and CSV import exit review

**IMPORT BUILT AND TESTED ON A PRIVATE SERVER WITH MADE-UP FILES - READY FOR OPERATOR REVIEW**

Date: 2026-12-24. Branch: `codex/phase-06-excel-import`. Baseline: `5d6e1a6`
(RT7, pull request open; 788 unit and 59 integration tests recorded as passing).

Backlog: RL-006, RL-119, RL-120, RL-121. Requirement: REQ-03, `specs/11-import.md`.

## What was built

The Dispatch window has a new button, Import from Excel. It opens an XLSX or CSV
file, groups its rows into items, shows every problem, and creates dispatch
drafts from the ticked items. It never issues, prints or changes the file.
Decisions and limits are in `adr/ADR-029-bounded-spreadsheet-import.md`.

- Migration `018_dispatch_import.sql`, SHA-256
  `6559d52976f1eb31fcd3f3977d2fbb6664b3d3eddb939acaf308559f796f1bac`.
  Migrations 001-017 are unchanged.
- **The application now opens only a database at version 18.**
- Reading uses no added library and does not need Excel.

## The audited workbook

The real workbook is not in the repository. A made-up file with the same
structure gives the expected result:

| Expectation | Result |
|---|---|
| 26 rows in 5 groups | Passed |
| 21 valid rows in 4 groups, 100,500 labels in 17 boxes in the first | Passed |
| Five rows "box 1 of 2" | Reported as a problem; not imported unless the operator renumbers, splits or skips them |
| PO number 5400094336, both dates | Exact |
| 9 x 1500 + 1 x 1000 + 1 x 500 | Read; the operator must say whether the smaller roll is a partial roll |

## Found and corrected during the phase

| ID | Finding | Correction |
|---|---|---|
| P06-F01 | Every column was reported as used twice, so no file could be read. Found by the first unit tests. | Loop corrected. |
| P06-F02 | Reading a large sheet became slow because each text searched the rest of the document. | The search stops at the end of the text; timed test added. |
| P06-F03 | Saving failed because an optional database parameter changed its type. Found by T03. | The prepared type is kept. |
| P06-F04 | Looking up 1,000 products opened 1,000 connections and took 119 seconds. Found on screen. | Records are read in pages; 5 seconds. Test added. |
| P06-F05 | After a lost connection the window said "Reload before saving", which makes no sense there. | It says the database is busy and to try again. Not seen on screen after the change. |
| P06-F06 | The message about remaining problems did not name the item. | It names the item number. |

## Migration rehearsal

Release `RadheMigrate` with recovery evidence, private Firebird 5.0.4, port 43055,
40 of 40 checks:

- Fresh 001-018 and upgrade 017-018 with existing data: passed, with the same
  number of privileges.
- A failure at the last procedure: ledger stayed at 17; the new table and columns
  were gone.
- Operator and supervisor: allowed the five new operations, refused direct table
  access. Administrator and agent: refused all of them.

Forty separate SQL checks covered repeated requests, other people's
drafts, wrong boxes and counts, and changing finished records.

## On-screen checks

The real Release application ran on a separate Windows desktop at 100% scaling
on a private Firebird 5.0.4 server (port 43054).

| Check | Result |
|---|---|
| Import with open problems | Refused |
| Choose product, partial roll, leave one item out, confirm | One draft, 21 rows imported, 5 listed as not selected |
| Report | Saved; 26 rows, reasons included |
| Same file again | Warning with date, person and size; default answer No |
| Renumber, skip and use again, split; windows for packing and columns | Passed; packing entry and joining were completed in unit tests only |
| Damaged file | Refused |
| 10,000 rows, 1,000 products | Read and checked in 5 seconds (target 15); 100 drafts saved in 31 seconds |
| Server stopped while saving | Nothing saved |
| Answer to the final commit lost | "Not confirmed"; Finish import found the one saved import |
| Open the imported draft | Items, boxes, PO and dates correct |

These checks ran on successive builds. The file was byte-for-byte unchanged.

## Tests

Thirty-seven unit tests and one integration test were added: 825 unit + 60
integration = 885. They include 400 randomly damaged workbooks, hostile XML,
escaping part names, encryption marks and expanding archives. Count and version
checks in the validators and qualification scripts were updated to match. The
import window has no automated test.

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit Debug | 825/825 | `ead63e7f63ee39c55b6ede9681a80008e4eed41ed6476d285c2e19b420c04c8b` |
| Unit Release | 825/825 | `11c041caf0456ba44b52990976eb213a7eb63d4017724fed1145a2b753e2aa00` |
| T01 Debug | 6/6 | `8e7616897ae43b3f32f9257ce8e92ae9f82c365bcc6eb9f41124922f1e6a120b` |
| T02 Debug | 6/6 | `a8333eef3d6ff819bc44b4f4717bcaba7586d24d1e17fc78f3fd13bacfce8947` |
| T03 Debug | 12/12 | `53be9902364c01f3f65ca844836ae81961d1a945f927fe29d13f2a4f1fcc8f16` |
| T05A Debug | 36/36 | `bb16501a04d4c6fa87f59b636c22c9c4ae4af3ff1fab2dcdc582a287bdb48fe3` |
| T01 Release | 6/6 | `b59df9729fad3d22eed06abc025eb5aac6616650ac6c1d8b78f23a43ddb1a9f1` |
| T02 Release | 6/6 | `d65aad47b4202d2b53ef1835dc5b472953a1a317782048c36440853c6185dee2` |
| T03 Release | 12/12 | `98f1eedaab1ffe267441187961fd35759327d64bae12e5f661005d42618c9772` |
| T05A Release | 36/36 | `ece471a65fcc738d6e52fc8dddfdb54db9270093210a10a3e4997310c9efcec5` |

The first Release start of T03 did not run, because the harness refuses to
overwrite an earlier report. It passed in a new folder with the same program.

All projects build in Debug and Release without warnings. All 20 validator and
validator-test scripts pass. The private servers, databases and credentials were
removed, and the shared Firebird snapshot was unchanged. The integration runs
used a copy of the existing test harness with its version numbers raised to 18
and the T03 count raised to 12.

## Not done

- **Importing the real workbook, or any file written by Excel itself.** All test
  files were made by scripts. The real file must stay out of Git.
- Migrating any real database to 018.
- Display scaling other than 100%, a LAN connection, use by a person.
- Printer and spooler. Production printing stays disabled.

## After the review: findings from the operator's first trial (2026-12-24)

| ID | Finding | Correction |
|---|---|---|
| P06-T01 | The main windows had no taskbar button, so a window behind others could not be found. `CreateNew` does not set `ShowInTaskBar`. | Set for the first window only: start window, Dispatch, Masters and Print Center. Windows opened from another window stay attached to it. |
| P06-T02 | Masters could not be reached from Dispatch. | New Masters button in Dispatch. It is a lookup for operators and supervisors: no New, Save or label setups. Changes still need an administrator profile. |

Checked on screen with a private trial database and made-up data: taskbar state of
every main window and of the windows opened from them; Masters from Dispatch as
operator and as supervisor (customers and products listed, no editing buttons,
unsaved draft text kept on return). There is no automated test for these two.

## Window test of the whole application (2026-12-24)

The operator asked for a test of the windows and for improvements. Masters,
Dispatch, the dispatch list, the slip preview and Print Center were worked through
on a private server with made-up data. Nothing was printed.

| ID | Finding | Correction |
|---|---|---|
| P06-W01 | The Masters list went blank after every save. | The list is read again and the saved record is selected. A failed refresh is reported as a refresh problem, not as a failed save. |
| P06-W02 | Dispatch used about half of a large screen. | Lists, notes and reference grow with the window. Below the design size it scrolls as before. |
| P06-W03 | Quantity, Remove, Up, Down and both packing buttons did nothing, without a message, when no item was selected. | They are off until they can act. |
| P06-W04 | Generate packing ignored the product's preferred packing profile. | Units per roll and rolls per box are filled in from the active profile; the operator confirms or changes them. |
| P06-W05 | Typed dates such as 24/12/2026 were refused although the slip prints that order. | Dispatch, the list and Print Center also take day/month/year. Dates are still shown and stored as yyyy-mm-dd. Stored labels are read with the strict rule only. |
| P06-W06 | Double-click did nothing in the pickers or on an issued dispatch. | It chooses the row; on an issued dispatch it opens the preview. |
| P06-W07 | Keyboard focus was lost after each search or save. | It returns to where it was. |
| P06-W08 | Unclear messages: partial roll, discard, nothing found, "1 matching records". | Reworded; the partial-roll question states the numbers. |
| P06-W09 | Long names were cut off in the Masters list; the customer column in the dispatch list did not use the free width. | Both widened. |

Automated tests cover W04 (exact active profile only) and W05 (accepted and refused
forms). The others were checked on screen, including a server stopped during a
Masters save (nothing lost, one record after the retry).

Unit tests: 826 of 826 passed in Debug and Release (one new; pinned counts updated).
Integration suites T01, T02, T03 and T05A: passed in Debug and Release on fresh
builds and private servers. Project validators: 20 of 20 passed.

Print Center and Dispatch are covered in the next sections. Not tested: window scaling other than 100%, a real workbook, printing.

## Print Center made readable (2026-12-24)

The operator approved simplifying Print Center. The checks that decide whether
something may be printed were not changed; printing remains switched off.

| ID | Before | Now |
|---|---|---|
| P06-C01 | Four rows of status codes and three more in the header. | One sentence says whether printing is possible and why not, with the time of the check. After a failed check it says STALE. The codes are under Show diagnostics. |
| P06-C02 | Filters, printer choice, status and copies were mixed. | Three steps: find the dispatch, tick the boxes, choose the printer and print. The lists and the slip got the freed space. |
| P06-C03 | Terms such as binding, preflight, stock in um, proof. | Plain words; label size in mm. Codes are left out of messages and stay in diagnostics. |
| P06-C04 | Two refresh buttons; a history checkbox and a history button. | One Refresh; one checkbox, which searches at once. |
| P06-C05 | Print Selected was active with nothing ticked. | It is off until a box is ticked. |
| P06-C06 | A typed number of copies was ignored unless Set copies was pressed. | Print Selected applies it first and asks for confirmation above 1. If refused, nothing goes on. |
| P06-C07 | Without a printer, four warnings said the same; a bad slip was listed once per box. | One warning each, with the number of bad slips and the first one. |
| P06-C08 | A job had to be opened by typing its number. | A double-click on the job opens it. The recovery buttons and choices are in plain words; the stored values are the same. |
| P06-C09 | Opened from a draft, the dispatch list stayed empty; from an unsaved draft it also showed an error. | The dispatches that have slips are listed. |
| P06-C10 | Captions could blink out while a panel was repainted. | Panels are drawn in one step. A single capture of 25 still missed one row of captions; the next was complete. |

Checked on screen on a private server with made-up data, as operator and supervisor:
search, a dispatch issued in the application, ticking, stored slip, printer choice,
copies refused, the print window (its print button stayed off), jobs, a declined
recovery question, a stopped and restarted database server, and the smallest window
size. The number of print jobs in the database did not change.

Unit tests: 826 of 826 passed in Debug and Release. Two tests expect the new wording
(status check message, missing-printer warning). Integration suites T01, T02, T03 and
T05A: 60 of 60 passed in Debug and in Release on fresh builds and private servers.
Validators: 20 of 20 passed. A first integration run was discarded: it used old
builds, and Debug and Release ran together on the same private ports.

Not tested: a print that is allowed and goes through on screen (printing is switched
off), recovery actions carried through on screen, scaling other than 100%.

## Dispatch made simpler (2026-12-24)

The operator approved simplifying Dispatch. The rules for saving, packing and issuing
were not changed, and there is no database change.

| ID | Before | Now |
|---|---|---|
| P06-D01 | The screen started with a draft UUID to type or read. | It shows the dispatch number and whether it is saved. The UUID is only in the dispatch list, as a reference code for support. |
| P06-D02 | Nothing told the operator what was still missing. | One line names the next step, for example "Next: Pack product 1 (ROLL50) into boxes." It is guidance; saving and issuing keep their own checks. |
| P06-D03 | Finding a customer, address or product took a search window and then a list window; a product also a quantity window. | One window searches while typing; for a product it also asks the quantity. Rows can only be chosen when they belong to the typed text. |
| P06-D04 | The address was always searched for separately. | The only address of a customer is filled in and the status line says so; with several, the list opens. |
| P06-D05 | Automatic packing asked two questions and up to two confirmations. | One window shows the resulting boxes before anything changes. A partial last roll must still be ticked. |
| P06-D06 | Hand packing asked box by box; one mistake meant starting again. | One table with the current boxes filled in, a running total, and the row number of a mistake. Partial rolls must still be ticked. |
| P06-D07 | The dispatch date had to be typed. | A new dispatch suggests today; it can be changed. |
| P06-D08 | The list could not be searched by dispatch number. | It can. Correct, cancel and close are only in the list; operators no longer see the buttons they may not use. |
| P06-D09 | Messages with tokens, revisions and "lifecycle action". | Plain words. The button for an unconfirmed action is shown only when there is one. |

Checked on screen on a private server with made-up data, as operator and supervisor:
a new dispatch from customer to save, both packing windows, issuing with a published
label setup, opening the issued dispatch in Print Center, a correction, a cancelled
draft, two people changing the same draft, a stopped and restarted database server
(typed values were kept and saved afterwards), and the smallest and a large window.

Unit tests: 831 of 831 passed in Debug and Release (five new: three for the typed
packing table, two for the next step; pinned counts updated). Integration suites T01,
T02, T03 and T05A: 60 of 60 passed in Debug and in Release on fresh builds and private
servers. Validators: 20 of 20 passed.

Not tested: the button for an unconfirmed cancel, close or issue on screen in its new
place, scaling other than 100%, a real workbook, printing.

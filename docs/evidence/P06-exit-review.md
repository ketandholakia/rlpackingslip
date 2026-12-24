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

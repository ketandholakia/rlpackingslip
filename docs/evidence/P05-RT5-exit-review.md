# P05-RT5 visible application exit review

**VISIBLE APPLICATION WALKTHROUGH, UNIT AND INTEGRATION TESTS DONE - READY FOR OPERATOR REVIEW**

Date: 2026-12-24. Branch: `codex/phase-05-rt5-visible-app`. Baseline: `ca19823`
(RT4; 752 unit and 57 integration tests recorded as passing).

## Method

The real Win64 Release `RadheLabels.exe` ran on a separate Windows desktop. A
script sent it mouse and keyboard messages and took screenshots. It used a
private Firebird 5.0.4 server on port 43050, migrated to 015, with made-up data.
No printer or spooler was used, and nothing was submitted for printing.

The full walkthrough ran on successive builds while defects were being fixed.
The final build was checked for start-up errors, Print Center search, load and
preview, server loss and recovery, minimum size and wrong numbers in manual
packing. The other screens were not walked through again on that build; the unit
and integration tests below ran on the final source.

## Defects and corrections

All were present in the baseline. Number 12 is not used.

| ID | Defect | Correction |
|---|---|---|
| RT5-F01 | The program had no application manifest: old-style controls and no DPI awareness. | The project resource is linked. |
| RT5-F02 | Masters tabs and search bar overlapped. | Search bar placed below the tabs. |
| RT5-F03 | The Dispatch window clipped its Print Center button; the chooser ignored DPI. | Wider window; chooser scales. |
| RT5-F04 | Leaving an untouched new draft asked to discard changes. | Asks only when there is work to lose. |
| RT5-F05 | "&" in names vanished and underlined the next letter. | Data labels show text literally. |
| RT5-F06 | A two-line delivery address covered the fields below. | Line breaks shown as commas, in a bounded label. |
| RT5-F07 | Masters showed a packing profile as a number. | Shows its name on load and after saving. |
| RT5-F08 | Print Center text and columns were clipped or overlapped. | Status rows, columns and list heights laid out again. |
| RT5-F09 | The automatic status refresh overwrote messages and took the keyboard focus. | Only a manual refresh writes the message; focus is restored. |
| RT5-F10 | "Queue is held" was shown while the queue was open, because no printer binding was selected. | The missing binding is named instead. |
| RT5-F11 | A dash appeared as garbled characters. | Plain hyphen. |
| RT5-F13 | Arrow keys, header clicks and empty space changed which boxes were selected for printing. | Only a click on a row, or Space, changes the selection. |
| RT5-F14 | Columns could be dragged, after which values and attempt IDs no longer matched their headings. | Columns are fixed. |
| RT5-F15 | The first attempt in a job could never be chosen for recovery. | The attempt is read from the loaded detail by row. |
| RT5-F16 | Old rows stayed on screen when a result was empty. | Rows are cleared. |
| RT5-F17 | Refresh reloaded the dispatch highlighted in the list, not the open one, and failed when Print Center was opened from Dispatch. | Refresh reloads the open dispatch. |
| RT5-F18 | The preview area described a box before any was previewed. | Says that no box is previewed and how to view one. |
| RT5-F19 | Print Selected was out of reach in a narrow window. | Minimum window size. |
| RT5-F20 | The print confirmation showed "@ \| profile 0 rev 0" as the printer. | Shows "none selected". |
| RT5-F21 | "Database: CONNECTED" stayed on screen after the server was lost. | Shows "NOT CONFIRMED" with the last time, and marks agent, queue and printer as stale. |
| RT5-F22 | A lost connection was reported as an unsupported profile or as a vague failure. | The messages name the database connection. |
| RT5-F23 | One mistyped number discarded a half-entered packing plan. | Asks for the number again. |
| RT5-F24 | Marking an attempt as printed, reconciled or void had no confirmation. | Each asks first, naming the attempt, label and copy. |
| RT5-F25 | A preview that failed because the server was down stayed failed after it returned. Found by a new unit test. | A failed read is not reused. |
| RT5-F26 | When Dispatch could not open its database, it did not say what to do. | Says what to check and to start again. |

F13, F14 and F15 matter most: they could have led to printing the wrong boxes or
recording a decision against the wrong attempt.

## Walkthrough results

| Area | Result |
|---|---|
| Start screen, `--check-database` | Passed |
| Masters: create, duplicate, validation, Unicode, search, discard, stale edit, deactivate, paging, read-only operator | Passed |
| Dispatch: search, draft, generated and manual packing, save, reload, issued preview, correct, cancel, close | Passed |
| Print Center as operator and supervisor: search, load, selection, preview, zoom, copies, print confirmation, queue lookup, recovery confirmation | Passed; production printing stayed disabled |
| Server lost: Print Center reads, dispatch save, Masters save | Reported; edits kept; saved after the server returned |
| Missing or invalid profile, wrong database identity, missing credential | A message in each case; no crash |

Issuing is deliberately not in the user interface (ADR-013), so issued dispatches
were seeded directly in the private database.

## Tests

Twelve unit tests were added: 764 unit + 57 integration = 821. The count checks
in the validators and qualification scripts were updated to match. Seven of the
new tests drive the real `TPrintCenterForm` without showing it. F01-F03, F05-F08,
F11, F18-F20, F23, F24 and F26 have no automated test; they were checked in the
running application only. So was keeping the keyboard focus (part of F09).

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit Debug | 764/764 | `7745bec486c15ab0e4d5133cbfd2d89a6a875ed2be42a90189fea9cf2d4549b1` |
| Unit Release | 764/764 | `793df2c8a4dd0d756b44d4f5088d035a81f50348d459875ccb3eb0764ad4f733` |
| T01 Debug | 6/6 | `9e07f6a6fa6e3863a524927c815c728973b9d9d5548540af559ac4532bede18b` |
| T02 Debug | 6/6 | `0987d9e558990474b7b60b071493b1462f23f63e94ce27b91858f7a7d17db5ca` |
| T03 Debug | 9/9 | `832c7555ef7f71d79996bfbd7170251db3856e35764e17f20b67af9af1d08aa6` |
| T05A Debug | 36/36 | `acd61b1970a773976040ab6e87c0dd6a938604525d146dbbc176e425e8f50341` |
| T01 Release | 6/6 | `3d4a07aa9a972010456ebf0d13cd7096c0942b2c3138fa2f2e73bb356c77a81e` |
| T02 Release | 6/6 | `103209d427c9a5257d1b20cc487d84ee8c0c05328ac1bec947e7324c0387c732` |
| T03 Release | 9/9 | `ecdb078d9d09c3a384b1ff89926cb223695049cbe77d775398841b93e792f777` |
| T05A Release | 36/36 | `85c8fde4cecc4eb6993f99cfb7ff03861d27b62afbf6f04066b252718efedb58` |

All ten projects build in Debug and Release without warnings or hints. The
first T02 Debug build failed because both configurations were built at once and
shared a temporary resource file; built alone, it passed. All 20 validator and
validator-test scripts pass. The private servers, databases and credentials were
removed, and the shared Firebird snapshot was unchanged.

## Left for the operator to decide

- Customer codes are case-sensitive, so `CUST01` and `cust01` are two customers.
  Changing this needs a migration.
- The Masters list is cleared after a save.
- The preview window ignores Close while it is drawing.
- After a failed preview read, the box row says "Proof error" and the area below
  the preview says "Stock qualification unavailable or proof invalid" until the
  box is viewed again. The message line names the database.

## Not tested

- Display scaling other than 100%, or moving between monitors with different scaling.
- The Debug application on screen, a LAN connection, and use by a person.
- Printer and spooler.

Migrations 001-015 are unchanged and production printing stays disabled.

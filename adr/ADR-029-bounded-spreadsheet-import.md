# ADR-029: Bounded spreadsheet import into dispatch drafts

- Date: 2026-12-24
- Status: Proposed; implemented on the P06 branch, awaiting operator review
- Extends: ADR-007 (bounded import), ADR-010 (dispatch persistence)

## Context

Dispatches are prepared in a workbook with one row per box. The audited source
has 26 rows in five groups, and one group repeats "box 1 of 2" five times. The
file is untrusted input, and its content may be wrong.

## Decision

1. The application reads XLSX and CSV with its own small reader, without Excel or
   a library. It reads only the parts it needs: sheet list, text table, date
   formats and one sheet. Document type declarations, external targets,
   duplicate or escaping part names, encrypted files and `.xls` are refused.
2. Fixed limits: 20 MB file, 10,000 filled rows, 256 columns, 4,000 characters a
   cell, 2,000 archive entries, 64 MB unpacked per part and 128 MB in total,
   200,000 shared texts, 200 sheets, XML depth 64.
3. Nothing doubtful is guessed. Text dates need year-month-day or a ticked
   day/month/year option. A saved formula result needs a ticked option and gives
   a note. Numeric PO numbers over 15 digits are refused; a format that shows
   leading zeros gives a note.
4. Rows are grouped by customer, address, PO number, PO date, dispatch date,
   product and box total. The operator resolves problems explicitly: choose a
   record, renumber boxes, enter packing, decide about a smaller roll, skip rows,
   split, join or keep separate. The application does not edit cells.
5. Masters records match by themselves only when exactly one active record is
   identical, ignoring letter case and repeated spaces.
6. A ticked item with a problem blocks the import. Leaving items out needs an
   unticked box and a confirmation that states the number of rows.
7. The import creates drafts through the existing draft procedure, in one
   transaction with its batch and all rows. It never issues or prints.
8. Every request has an identity and a content hash. Repeating it returns the
   first result. The same file (SHA-256) in a new request is refused unless the
   operator accepted the repetition after seeing the earlier import.
9. A row stores its dispatch, line and box number instead of the existing
   `TARGET_BOX_ID`. That foreign key would stop an operator from later removing
   a box from the imported draft. The old column stays unused.

## Consequences

- Finished batches and their rows cannot be changed or deleted.
- The history shows what was imported, not later edits of the draft.
- The database limits for lines, boxes and quantities also apply to imports.
- Operators and supervisors can import; administrators and agents cannot.
- Rows with a wrong quantity or date must be corrected in Excel, or skipped.

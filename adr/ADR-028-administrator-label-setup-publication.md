# ADR-028: Administrator publication of label setups

- Date: 2026-12-24
- Status: Proposed; implemented on the P05-RT7 branch, awaiting operator review
- Extends: ADR-013 (fixed slip preview), ADR-027 (supervisor issue)

## Context

ADR-027 lets a supervisor issue with an approved label setup, but nothing could
create one. A setup joins a logo, the company texts, the measured label and one
printer. Issued labels are tied to it for good, and printing compares its
resolution with the Windows driver.

## Decision

1. Migration 017 adds procedures to publish, list and close setups, granted to
   `RL_ADMIN` only. Nobody receives direct access to the tables.
2. A published setup is never edited. Publishing under a used name adds the next
   version and closes the earlier ones. Another name adds a separate setup.
3. A closed setup is marked in `RL_LABEL_SETUP`; its `RL_ISSUE_CONTEXT` row stays
   active. Switching that row off would make labels already issued with it
   unprintable. The database refuses a new issue with a closed setup. A closed
   setup cannot be offered again; it can be copied into a new version.
4. Each setup has its own printer profile, for the same reason: changing a shared
   profile would change the binding of issued labels.
5. Width, length, gap, who measured, when and how are required and have no
   default values. Computer, printer name, model and resolution are typed; the
   application does not read the Windows printer list.
6. The administrator must look at sample labels drawn with the final values. An
   ordinary sample that does not fit stops publication. Before the commit, the
   application reads back what the database stored and compares it with what was
   previewed.
7. Each publication has an identity. If the answer is lost, Finish publishing
   repeats the same identity, so the database cannot publish it twice.

## Consequences

- This build opens only a database at version 17.
- A wrong size or resolution cannot be corrected on labels already issued with
  it. Correcting it needs a new version and new issues.
- Publishing records that a label was measured. It does not prove that a print
  fits the real label; that is a separate acceptance.
- The unconfirmed identity is not kept after the window closes. The window warns,
  and the administrator must then look at the list first.

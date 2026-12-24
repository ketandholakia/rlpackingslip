# P05-RT6 issue step exit review

**ISSUE STEP BUILT AND TESTED ON A PRIVATE SERVER - READY FOR OPERATOR REVIEW**

Date: 2026-12-24. Branch: `codex/phase-05-rt6-issue-step`. Baseline: `0528817`
(RT5; 764 unit and 57 integration tests recorded as passing).

## What was built

A supervisor can issue a saved dispatch from the Dispatch window: choose the
approved label setup if there is more than one, look through the final labels,
confirm, and the dispatch is locked with its labels. Nothing is printed. The
button is not shown to other roles, and the database refuses them as well.
Decisions are in `adr/ADR-027-supervisor-issue-of-reviewed-labels.md`.

- Migration `016_protected_dispatch_issue.sql`, SHA-256
  `36333e87ecd04e34e17405bf688b3e7e0876787cd97d077b5b83e0780a27ea50`.
  Migrations 001-015 are unchanged.
- **The application now opens only a database at version 16.**
- **No label setup is installed.** Until an approved logo, template and measured
  label stock are published, the application says that no setup has been
  approved, and nothing can be issued.

## Found and corrected during the phase

| ID | Finding | Correction |
|---|---|---|
| RT6-F01 | Drawing one label took more than a second, because the whole font file was hashed again for each text size tried. A 100-box dispatch would have taken minutes. Present since phase 4. | Hashed once per label; other sizes compare the font size and header checksum. Seven sample labels are byte-for-byte the same as before. 100 boxes: about 16 s to prepare and 12 s to issue on this computer. |
| RT6-F02 | After a lost connection, Resolve action could say "not issued" while the first commit was still running on the server. | It says so only after it has locked and read the same draft revision. |
| RT6-F03 | `.gitattributes` forced LF on 014 and 015, whose pinned checksums are of CRLF files. A fresh clone would have failed the checksum check. | Both files are now checked out with CRLF. The stored content is unchanged. |

## Migration rehearsal

Release `RadheMigrate` with recovery evidence, private Firebird 5.0.4, port 43055:

- Fresh 001-016 and upgrade 015-016 with existing data: passed. Both databases
  have the same privileges.
- A failure in one of the last statements: ledger stayed at 15, no new object or
  privilege remained.
- Operator, admin and agent: refused for all five issue operations and for four
  direct table operations. Supervisor: allowed the five operations, refused the
  four table operations.

## On-screen checks

The real Release application ran on a separate Windows desktop with made-up data
on a private Firebird 5.0.4 server (port 43054). Label setups were test rows with
a made-up logo and stock marked as qualified only for this test.

| Check | Result |
|---|---|
| Unsaved draft, no approved setup, unqualified stock | Refused with the reason |
| One setup, and a choice between two | Passed |
| Closing the review, or answering No | Not issued |
| Customer renamed, or draft changed by someone else, during the review | Refused; nothing issued |
| Issue with 5, 3 and 100 labels | Issued; the 100-label dispatch loads and previews in Print Center |
| Connection lost before the commit | Error; still a draft |
| Connection lost during the commit, commit undone by the server | Resolve action: not issued |
| Answer lost, commit still running, then completed | Resolve action: busy, then issued; one issue recorded |
| Operator | No Issue button |

These checks ran on successive builds. The final Release build was checked for
issue, busy and resolve; the other checks were not repeated on it. The unit and
integration tests below ran on the final source.

## Tests

Ten unit tests and one integration test were added: 774 unit + 58 integration =
832. Count and version checks in the validators and qualification scripts were
updated to match. The Issue button and its messages have no automated test; they
were checked in the running application only.

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit Debug | 774/774 | `5ccb8e79c3298acaa2b4c150943e611f8d0f70c76549ac2c94fd50483ab6f7e4` |
| Unit Release | 774/774 | `3ccc9c062c70ff5012381849ed14899509cfabf78e62f823ee43567b0e711fcc` |
| T01 Debug | 6/6 | `38b266d47bc1f23476cebcdca4a5d363b46a4fce9c5424ac8d605d4678b2104a` |
| T02 Debug | 6/6 | `67c4c6522ae4918ba8a70a5c1e64763570db18e8d82e4bac94784700535db2c5` |
| T03 Debug | 10/10 | `8f46085516277a681098154737e58e81ef7c9720ffffd0e8c1e3f1d5eaf2a09a` |
| T05A Debug | 36/36 | `42df8a7bf242ded47cffb1827a72f25a57a4972e6baff1e3099db3afa0be2064` |
| T01 Release | 6/6 | `454bbc3ed80a29ec315f7d79551b3233caf7e17c0e142e16e543ca124f3cb3d3` |
| T02 Release | 6/6 | `af604b3406cfc8a7800a766e1159d1752a3d03ba5409a422c40ec8c528ee58a9` |
| T03 Release | 10/10 | `7d81fbc068eabaa0ac1622338a38d8b86227a377c46cf5d825a9337c943ebcbd` |
| T05A Release | 36/36 | `144c0cc81897831a67c6c8b4822dde7c2adab4bfe2f50ebc5466ee98ff64c2a6` |

All ten projects build in Debug and Release without warnings or hints. All 20
validator and validator-test scripts pass. The private servers, databases and
credentials were removed, and the shared Firebird snapshot was unchanged.

The integration runs used a copy of the existing test harness with its version
numbers raised to 16.

## Not done

- Publishing the approved logo, template and label stock. Issuing for real
  depends on it.
- Migrating any real database to 016.
- Display scaling other than 100%, a LAN connection, use by a person, printer and
  spooler. Production printing stays disabled.

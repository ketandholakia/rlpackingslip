# P05-RT7 label setup exit review

**LABEL SETUP PUBLICATION BUILT AND TESTED ON A PRIVATE SERVER WITH MADE-UP DATA - READY FOR OPERATOR REVIEW**

Date: 2026-12-24. Branch: `codex/phase-05-rt7-label-setup`. Baseline: `13ea589`
(`main` with RT6; 774 unit and 58 integration tests recorded as passing).

This is backlog work RL-007 / RL-122, planned for P07. It was built earlier
because the operator asked for it: without a label setup no dispatch can be issued.

## What was built

Masters has a new button, Label setups, shown only to an administrator. The
window publishes the logo, company texts, measured label and printer, after
showing sample labels drawn with those values. A supervisor can then issue with
it. Publishing again under the same name replaces the earlier version for new
issues. A setup can also be stopped. Decisions are in
`adr/ADR-028-administrator-label-setup-publication.md`.

- Migration `017_label_setup_publication.sql`, SHA-256
  `0fa8f5af14958ad37867ecf45107a9aca57ced328ce2f098a0f908e847cb382a`.
  Migrations 001-016 are unchanged.
- **The application now opens only a database at version 17.**
- **No label setup is installed**, and measurements have no suggested values.

## Found and corrected during the phase

| ID | Finding | Correction |
|---|---|---|
| RT7-F01 | The first text of migration 017 used `ALTER PROCEDURE`, which `RadheMigrate` refuses. It could not have been installed. Found by T05A. | Uses `CREATE OR ALTER PROCEDURE`, as earlier migrations do. |
| RT7-F02 | While a first publication was still running on the server, Finish publishing said "Reload before saving", which makes no sense there. | It now says to wait and choose Finish publishing again. |
| RT7-F03 | A wrong logo file was reported as "Only embedded PNG logos are supported". | "The file is not a usable PNG picture." |

## Migration rehearsal

Release `RadheMigrate` with recovery evidence, private Firebird 5.0.4, port 43055,
41 of 41 checks:

- Fresh 001-017 and upgrade 016-017 with existing data: passed. Both databases
  have the same number of privileges.
- A failure after the new table, triggers and list procedure: ledger stayed at 16,
  the new table was gone and the earlier list procedure was back.
- Admin: allowed the four new operations, refused direct table access. Operator,
  supervisor and agent: refused all of them. Supervisor keeps the list of offered setups.

## On-screen checks

The real Release application ran on a separate Windows desktop at 100% scaling
with a made-up logo and made-up sizes on a private Firebird 5.0.4 server (port 43054).

| Check | Result |
|---|---|
| Missing logo or width, file that is not a picture, too many decimals, label too small | Refused with the reason |
| Preview of short and long sample text, answer No | Nothing published |
| Publish, publish again under the same name, second name | v1, then v2 with v1 no longer offered, then a separate setup |
| Copy a published setup into the form, stop offering, close with unsaved entries | Passed |
| Supervisor issues with the published setup | Issued with 5 labels |
| Setup stopped while the supervisor was reviewing with it | Refused; still a draft |
| Answer lost while the server was still committing | Not confirmed; Finish publishing: busy, then published; one setup recorded |
| Supervisor opens Masters | No Label setups button |

These checks ran on successive builds. The corrected text of RT7-F02 was not seen
on screen. The slip turned by 90 degrees was checked in the database and unit
tests, not on screen.

## Tests

Fourteen unit tests and one integration test were added: 788 unit + 59
integration = 847. Count and version checks in the validators and qualification
scripts were updated to match. The window and its messages have no automated
test; they were checked in the running application only.

| Run | Result | Report SHA-256 |
|---|---|---|
| Unit Debug | 788/788 | `f4bbae2e882e6ead5b51de5c1fb41a92de87e792430c11fee33fedd99f63334f` |
| Unit Release | 788/788 | `d06f1ce216e7a81e3079b614c772a52cb756ca32d4cdfa532edddfd6fe7c4729` |
| T01 Debug | 6/6 | `f5e65841eeaf7366a78a946a424584c71c19c4f677831cbc61ab6e617b3130f6` |
| T02 Debug | 6/6 | `3cddbedbad907c38631f0dfb28c08693ff96ec8731de91838a5ac41f3992bd21` |
| T03 Debug | 11/11 | `5cb3a278b6c58718508d6625b5b837bd538ac522c9410ff8ca13861adf00ac91` |
| T05A Debug | 36/36 | `f51152723ae60788376214a217962df53f9a650734f8f949e9181161f8bc4fcc` |
| T01 Release | 6/6 | `f6709f2e807dc0497007fa9f0050d9f57fc03ec1c4c0c65a76dc89eb35ddbbc2` |
| T02 Release | 6/6 | `c7403e2a85454258f3ca5589b1c30017bef11230c7e7b2a543a75d36c5f318a4` |
| T03 Release | 11/11 | `39e280ab8fc5f0ff1ce98ff34436826e5705a77d9a72df770cbb2adaf0f9402b` |
| T05A Release | 36/36 | `75b941a84fcb84e0944d4382724638ecbd6cb1abeec4d03c945c58bf7cf8f688` |

After the other runs, one check was added to the T03 test (stopping a setup leaves
the data that printing needs unchanged), and T03 was rebuilt and repeated in both
builds. No application source changed after the full runs.

All ten projects build in Debug and Release without warnings. All 20 validator
and validator-test scripts pass. The private servers, databases and credentials
were removed, and the shared Firebird snapshot was unchanged.

The integration runs used a copy of the existing test harness with its version
numbers raised to 17 and the T03 count raised to 11.

## Not done

- Publishing the real logo and label. That needs the logo as a PNG file and the
  measured width, length and gap, and the printer's name, model and resolution.
- Comparing a print with a real label (RL-123).
- Migrating any real database to 017.
- Display scaling other than 100%, a LAN connection, use by a person, printer and
  spooler. Production printing stays disabled.

# Phase 2 Masters exit review

## Baseline and authorization

Branch `phase-02-masters` starts at local baseline `d7cf32a`. The operator explicitly approved source-only Phase 2 while Phase 1 qualification remains open. The staged Delphi installation was observed by path only. The prior entitlement and integrity status still applies. Delphi builds, DUnitX and live qualification remain pending.

## Implemented source

| Backlog | Source | Evidence pending |
|---|---|---|
| RL-002 / RL-106 | Migration 003 adds protected customer and delivery-address creation, revisioned updates, deactivation, audit and bounded lookup. | T02 UTF8 round-trip, inactive retention, role denials, address ownership and audit rollback. |
| RL-002 / RL-107 | Migration 004 adds protected company, product and packing-profile creation, revisioned updates, deactivation, audit and bounded lookup. Products keep text codes and default units to `NOS`. Packing capacities are checked against the positive Int64 range. | T02 role denials, exact-capacity limits, existing-record defaults, optional profile assignment, inactive links, concurrency and audit rollback. |
| RL-108 | Updates compare the caller's revision. Address edits also match the original parent, and active address writes lock the parent before editing. The Masters editor preserves the draft on conflicts and reloads the exact record after confirmation. | Two attachments racing with the same revision, an address write racing with parent deactivation, and operator reconciliation through the editor. |
| RL-002 / RL-106 / RL-107 / RL-108 | Typed Masters services and a FireDAC adapter connect the five save and five lookup operations to their protected procedures. The adapter uses the verified connection factory, bound values, explicit transactions, sanitized errors and a distinct unconfirmed-commit outcome. | DUnitX application test source covers capacity boundaries, text codes and revisions, ID and address inputs, and supplementary Unicode. FireDAC metadata and type binding, native error mapping and transaction outcomes await T02. |

Changed files cover migrations 003 and 004, the package loader and manifests, desktop/agent/migration entry points, column metadata verification, the Masters service, adapter, editor and view mapping, unit test source, the T02 Win64 integration project and fixtures, the backlog, the compatibility matrix, ADR-009, and implementation and recovery documentation. The T01 manifest remains 001–002 for the Phase 1 qualification baseline.

## Static verification

| Command or check | Result |
|---|---|
| `python -B tools/validate_bundle.py` | Exit 0. Bundle fixtures and backlog coverage passed. |
| Inline Python source checks | Exit 0. Verified all four SQL hashes against the manifests, loader and documented inventory. Confirmed 001–003 were byte-for-byte unchanged and T01 still uses its foundation manifest. Checked the 28 catalog statement blocks, two added columns, six protected procedures, revision and role predicates, and the rollback-only catalog fixture. |
| Inline Masters adapter contract checks | Exit 0. Matched all ten FireDAC bindings to migration inputs and outputs, checked typed NULLs, explicit transaction boundaries and ordered lookup pages, and resolved project unit paths and four Masters unit test declarations. |
| Inline Masters view source checks | Exit 0. Checked all five view mappings, event wiring, exact-ID and customer-scoped reload, conflict and unconfirmed-save guards, worker ownership, desktop entry and DPI project settings. Resolved project unit paths and verified the pinned SQL bytes. |
| Inline T02 source checks | Exit 0. Matched six test declarations to their implementations and the runner's pass count, checked the Win64 project and references, matched all seven profiles to the guarded fixture roster, and checked the denial, rollback and overlapping-transaction paths. Reverified the four migration hashes and untouched T01 integration sources. |
| `git -c core.whitespace=cr-at-eol -c core.safecrlf=false diff --check` | Exit 0. |

The pre-commit review reran the static bundle and source checks. It checked all ten protected procedure contracts, role grants, save transaction ordering, T02 fixture roles and isolation, and the pinned migration bytes. The review also fixed the packing-profile picker so an empty next page retains the current choices, and added observer cleanup if T02 fixture setup fails. The staged patch passed Git's whitespace and file-scope checks.

## T02 qualification

After authorization, rehearse 001–004 on a fresh disposable database, 003–004 on a verified restore of a 002 database, and 004 on a matching 003 copy. Seed prior-version companies, customers, addresses, products and packing profiles with dispatch references. Confirm the new company and profile flags default to active, then compare IDs, revisions and references. Capture the ledger, preserved records, successful pre-upgrade restore and named recovery owner. No rehearsal, restore or migration has been run.

Run the [T02 smoke fixture](../../tests/integration/fixtures/t02-customer-masters-smoke.sql) as an active `RL_ADMIN` on each disposable database using the verified Firebird `isql.exe -bail -charset UTF8 -user <fixture-admin> -role RL_ADMIN -fetch_password <restricted-password-file> -input <fixture.sql> <disposable-endpoint>`. Expect customer revision 2, address revision 1, one UTF8 match, zero addresses in the active-only search after customer deactivation and one retained address in the administrator search. From an independent owner attachment verify that rollback preserved the original row and audit counts.

Run the [T02 catalog smoke fixture](../../tests/integration/fixtures/t02-catalog-masters-smoke.sql) using the same command and disposable credentials. Expect all three revisions to be 2, one UTF8 company match, one result at maximum Int64 capacity, zero active matches for the deactivated profile and one product with its original profile ID and `PROFILE_ACTIVE = 0`. Verify rollback of all three rows and their audit records from a separate owner attachment.

The separate [Win64 T02 project](../../tests/integration/RadheT02Integration.dproj) uses the production Masters services and FireDAC adapter. A named owner attachment observes audit rows, and native probes exercise the database grant boundary. The [runner and fixture instructions](../../tests/integration/README.md#phase-2-t02-masters-integration-tests) specify the isolated alias, seven named profiles, commands and evidence. The suite has **six authored cases and zero executed cases**.

| Authored case | Assertions |
|---|---|
| Customer and address CRUD | Unicode round-trip, revision increments, stale address denial, deactivation, retained IDs and audit counts. |
| Company, product and packing profile CRUD | Leading-zero product code, default unit, maximum Int64 capacity, overflow and duplicate denials, updates, inactive retention and named actor audit. |
| Role denials and active lookup | Operator and supervisor positive lookups, denied writes across the five master types, inactive search and disabled-admin denials, native admin table DML and agent access denials. |
| Address ownership and inactive customer | Scoped lookup, no reparenting, no new active address for an inactive customer, preserved address revision and no audit on denial. |
| Inactive profile references | Retained links, denied creates and reassignments with unavailable profiles, denied reactivation with a retired profile, explicit link clearing and no audit on denials. |
| Overlapping revision conflicts | Rollback of an accepted update leaves the row and audit unchanged. A second administrator loses while the winner holds the row, a stale retry fails after commit, and only the winning revision and audit event persist. |

Additional qualification still includes separate customer/profile deactivation races against attempted new links, existing dispatch reference preservation on upgrade, second-page ordering, supplementary Unicode at a field boundary, a lost commit acknowledgement without automatic replay, and the remaining metadata and negative cases outside the six authored tests. Record native codes, SQLSTATE, revisions and audit observations where applicable. There are no console logs or NUnit results for T02 yet.

Exercise all five views through `RadheLabels.exe --masters "<approved-local-profile.ini>"` with named disposable profiles. Verify role-specific controls, customer-scoped addresses, profile picking and retained inactive links, Enter and Ctrl+S behavior, and layout at 100%, 150%, and 200% Windows scaling. Use two administrator sessions on one record to trigger a stale revision. Verify that canceling reload preserves the draft and original revision, confirming reload displays the later saved revision, and a failed reload cannot open the next ID or replace the draft. Verify that an unconfirmed commit disables another save and that reconciling a new record uses search. The view-mapping test source covers exact-ID reload and parent scope. No UI or DPI qualification has run.

## Decision

**In progress.** The Masters implementation, conflict-reload flow and six T02 integration cases are in source. Delphi build, DUnitX execution, disposable Firebird, and UI qualification remain open. Phase 3 remains outside the current approval.

# ADR-011 Issue validation and immutable snapshot transaction

Status: Phase 3 source implementation authorized. P04 layout and stock qualification and T03 disposable execution remain pending.

## Decision

Migration 006 introduces the protected issue candidate, issue commit and token lookup procedures. An owner-controlled issue context binds a published template version, current printer-profile revision, approved company/location values and approval hash, and positive asset/configuration/proof limits. Issue revalidates the locked saved revision, mandatory PO number/date, active master revisions, each box's components, independent per-item sequence and totals, template and stock context, and logo content hash.

The database emits canonical resolved JSON fields per box and hashes those fields together with the context and profile revision. The application supplies an injected layout validator that receives the fields, version and stock configuration, and embedded logo. It must validate field fit and approved stock and return bounded proof bytes. The issue commit verifies each proof's exact candidate hash, calculates content and proof hashes, inserts one immutable snapshot per box, stores the profile context snapshot and transitions the draft in one transaction. Repeating the identical token returns the original issue receipt. Different draft, revision or context parameters conflict. A lost acknowledgement is resolved by the original token.

Migration 006 creates no issue context rows and grants no application role access to the issue/preflight procedures or proof staging. The P04 qualified layout publisher and stock approval implementation must establish the trusted issue context and application access before the production issue action is enabled. T03 uses a separate explicitly disposable fixture that grants the protected operations to named synthetic operators and supplies synthetic proofs. No synthetic proof is evidence of actual field fit, stock qualification or physical printing.

## Verification

Use migrations 005 and 006 only after verified backup and fresh/upgrade rehearsal. Test native denial, failed late proof submission with no partial issue, two overlapping attachments, exact token replay, mismatched-token denial, JSON escaping and unchanged snapshots after master edits. Record actual T03 commands, native results and rollback observations. The label ID sequence skips existing IDs to accommodate legacy data. Protected issue uses that sequence as its only source of new label identities.

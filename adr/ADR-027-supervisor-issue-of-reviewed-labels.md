# ADR-027: Supervisor issue of reviewed labels

- Date: 2026-12-24
- Status: Proposed; implemented on the P05-RT6 branch, awaiting operator review
- Extends: ADR-011 (issue validation boundary), ADR-013 (fixed slip preview)

## Context

Migration 006 can issue a dispatch atomically, but no role was allowed to call
it, and the renderer refused every issue because nothing supplied an approval.
The application had no way to issue. The role policy makes issuing a supervisor
action that the database must enforce, not only the screen.

## Decision

1. Migration 016 grants the issue, candidate, lookup and new label-setup list
   procedures, and insert on the session-private proof staging table, to
   `RL_SUPERVISOR` only. The lock privileges the candidate procedure needs are
   granted to that procedure, never to a user or role.
2. Migration 016 creates no label setup (`RL_ISSUE_CONTEXT` row). Until an
   approved logo, template and measured stock are published, the application
   says that no setup has been approved, and nothing can be issued.
3. The approval that ADR-013 left open is the supervisor's review. The
   application reads what the database would freeze, draws every label with the
   approved stock, and shows them. It keeps the fields hash and proof hash of
   each label. At commit the labels are read and drawn again inside the issue
   transaction; any difference rejects the whole issue.
4. Reading for review is rolled back and keeps no lock.
5. If the answer to a commit is lost, the application keeps the original
   request and offers Resolve action. It never repeats the issue by itself. It
   says "not issued" only after it has also read the same draft revision with a
   lock, which proves that the first commit is no longer running.
6. The unconfirmed request is not written to disk. The database permits one
   issue per dispatch, so a new attempt after a restart cannot create a second
   one. The application warns before closing in this state.
7. Issuing does not print. The production printing policy is unchanged.

## Consequences

- This build opens only a database at version 16. An existing database needs a
  backup, a rehearsal on a copy and migration 016 first.
- The review does not force the supervisor to look at every label. The
  confirmation states how many there are.
- The same Windows font file must be present when the labels are reviewed and
  issued. This holds because both happen in one session on one computer.
- Publishing label setups remains separate work.

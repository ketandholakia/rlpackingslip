# ADR-018: Forward supersession fence and recovery hardening

- Date: 2026-12-21
- Status: Accepted source change (P05-B-R2), runtime qualification deferred
- Scope: migrations 001-011 remain byte-identical; forward migration 012 and application/infrastructure source hardening.

## Context

Migration 011 exposed committed successor issuance as `PRINT_ELIGIBLE=0`, but the
protected 009 `RL_PRINT_VALIDATE` did not recheck supersession. A prepared old
request could therefore enqueue or become claimable after a committed successor.
The authenticated supervisor lifecycle path also failed because the existing 007
`RL_RESOLVE_DISPATCH_TRANSITION` `SELECT ... WITH LOCK` lacked the same
module-only `UPDATE(REVISION)` lock grant added by 010 for other procedures.
Journal corruption/durability classification and absent-receipt recovery needed
explicit typed and supervised handling without automatic reprint or replay.

## Decision

1. Forward migration 012 replaces only `RL_PRINT_VALIDATE` and adds one
   module-only lock grant to `RL_RESOLVE_DISPATCH_TRANSITION`. It preserves
   001-011, adds no role/user/PUBLIC privilege, and uses lock order:
   source dispatch -> existing successor dispatch rows ascending -> approval ->
   context -> profile.
2. `RL_CREATE_DISPATCH_CORRECTION` already locks the source dispatch row;
   successor issuance locks its own dispatch row. Holding source plus successor
   row locks serializes new successor insertion and issuance against enqueue and
   later claim/ARM eligibility checks. A committed successor issue makes an old
   request unenqueueable and unclaimable; already-armed external operations
   cannot be recalled.
3. The application adds typed recovery outcomes, preserves UUID/fingerprint,
   never treats inaccessible receipt as failure proof, and offers only an
   explicit supervisor action with fresh lookup and durable evidence audit.
4. The journal uses exclusive locks, strict typed JSON validation, unique
   temporary files with flush/atomic replace, cleanup, and append-only audited
   resolution. Adapter database classification uses numeric Firebird codes
   only; ambiguous user exceptions remain conservative conflicts.

## Consequences

Existing queued requests remain pending/historical after supersession and can be
cancelled by a supervisor; they cannot be newly claimed/armed. A correction
draft alone does not supersede until successor issuance, matching the approved
011 eligibility contract. Delphi compilation, DUnitX, FireDAC and Windows file
durability remain deferred runtime gates.

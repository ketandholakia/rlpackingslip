# ADR-013 Fixed slip preview and immutable proof reads

Status: Phase 4 source implementation. Runtime and physical qualification pending.

## Decision

Use one fixed micrometre scene and a per-render offscreen proof device. Draft preview captures the selected item's current editor fields and packing, uses an unqualified stock fixture, and generates one bitmap per request. The user can adjust zoom without re-rendering or changing the stock profile.

For issued dispatches, migration 008 supplies protected item enumeration and one-box retrieval. Under the existing dispatch actor policy, operators and supervisors can read the frozen fields, template, profile and stored bitmap via procedures. The application verifies identity, fields and bitmap hashes, and geometry before display. It does not look up editable master values or resolve installed fonts for an issued bitmap.

The Phase 3 issue adapter additionally requires an explicit approval provider for the candidate and rendered scene. The current composition does not supply one or expose issue operations. Asset and stock publication remain outside this checkpoint.

## Verification

T04 covers geometry, preview isolation, proof integrity, file and font checks and offscreen cleanup. The disposable Firebird suite exercises the protected reader and its role boundaries after fresh and upgrade rehearsals. See the Phase 4 runtime qualification checklist.

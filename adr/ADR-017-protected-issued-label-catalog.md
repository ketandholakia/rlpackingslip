# ADR-017 Protected issued catalog and application requests

Status: implemented source and isolated native contract qualified under P05B-R1; Delphi runtime deferred.

008 omits stable product identity. Add versioned catalog 011 using issued label -> box -> item -> PRODUCT_ID, without joining mutable product text/active status. Freeze issued item/box UPDATE/DELETE relationships; retain existing preview/proof signatures and role boundaries. Add a scalar protected approval/hold read and requester-aware receipt read. Ordinary principals receive no base-table SELECT; agent/admin permissions do not expand. Preserve 001-010 and all historical checksum catalogs; the current eleven-version catalog extends the ten-version prefix.

Application service orchestration uses dependency-injected catalog, repository, proof validator and journal. Reuse 009 GTT/ENQUEUE and its exact Q1 algorithm. Persist UUID, immutable parameters, database/principal and durable submission intent before transaction entry. Uncertain outcomes permit requester/fingerprint/epoch-verified readback only. No automatic enqueue or new UUID on restart. Source journal uses exclusive leases, bounded JSON, flushed temporary file and atomic replacement; hardware/filesystem behavior remains unqualified.

Historical summaries use frozen proof fields. Full and scoped selections preserve item/box identities; product selection spans every matching issued item. Copy expansion remains the database queue's responsibility after application-side bounded count validation. No claim/spool/render-reconstruction/UI is introduced. Static/native and Delphi runtime boundaries are separate. See docs/evidence/P05B-R1-exit-review.md for remaining qualifications, including supersession race limitations.

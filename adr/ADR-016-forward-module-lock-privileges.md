# ADR-016 Forward correction of module locking privileges

Status: implemented under P05-A-R3 authorization to correct discovered defects. Native qualification is recorded in the R3 exit review; Delphi runtime remains pending.

Authenticated permitted product saving and draft saving at the accepted 009 prefix failed with SQLSTATE 28000. Firebird requires UPDATE permission for SELECT WITH LOCK. The existing module SELECT grants did not provide that permission. Source review identified the same omission in delivery-address saving, draft loading and correction creation.

Preserve every accepted migration 001–009 and its checksum. Add ordinary transactional migration 010 with seven column UPDATE grants to five existing procedures. No user, role or PUBLIC receives durable DML. No business procedure body or actor validation changes. This is a compatible forward privilege correction, not a rewrite or checksum exception. The compiled current package requires version 010; a verified 009 database is upgrade-required.

database/baseline-r3.json extends the preserved R2B nine-version catalog and pins 010. The candidate source/catalog preserve the copy-rehearsal proposal. Backup before applying grants, rehearse on a restored copy, and commit grants with ledger 010 atomically. A precommit failure rolls back. After an acknowledged commit, recover using the verified backup into a new isolated database if required. Do not delete ledger entries or automatically retry an uncertain commit.

Native regressions cover rollback, 009-to-010 copy upgrade, fresh extension, customer delivery address, product/profile creation, draft save/load/correction, absence of role DML, and recovery to prefix 009. Source packaging and functional behavior are separate from unexecuted Delphi runtime evidence.

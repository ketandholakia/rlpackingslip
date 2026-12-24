# P05-D-R1 forward migration 013

Date: 2026-12-21. File:
`database/013_protected_agent_queue_contract.sql`. SHA-256:
`4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039`.
Catalog: `database/baseline-p05d-r1.json` (13 entries, preserving the 12-entry
`baseline-p05b-r2.json` prefix byte-for-byte). Migrations 001-012 were not
modified. Compiled manifest/package were advanced to version 13 with the same
checksum. No migration 014 is proposed.

## Added protected procedures

- `RL_PRINT_CLAIM_V2(P_ATTEMPT_ID BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36))`
  returns `JOB_ID, JOB_ITEM_ID, ATTEMPT_ID, ISSUED_LABEL_ID, DISPATCH_ID,
  DISPATCH_REVISION, COPY_NUMBER, AGENT_ID, AGENT_GENERATION, FENCE_TOKEN,
  RESTORE_EPOCH, PROFILE_ID, PROFILE_REVISION, BINDING_HASH, QUEUE_NAME,
  SUBMISSION_STATE`.
- `RL_PRINT_READ_V2(P_ATTEMPT BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36),
  P_FENCE CHAR(36))` returns complete identity (`JOB_ID, JOB_ITEM_ID,
  ISSUED_LABEL_ID, DISPATCH_ID, DISPATCH_REVISION, COPY_NUMBER, AGENT_ID,
  AGENT_GENERATION, RESTORE_EPOCH, PROFILE_ID, PROFILE_REVISION, BINDING_HASH,
  QUEUE_NAME`) plus stored `SNAPSHOT_JSON, PROOF_BYTES, PROFILE_JSON,
  CONTENT_HASH, PROOF_HASH`.
- `RL_PRINT_ATTEMPT_STATE(P_ATTEMPT_ID BIGINT, P_GENERATION BIGINT, P_EPOCH CHAR(36))`
  returns observation-only state/identity/submission/document/spool/error/queue/
  hold data, with no `FENCE_TOKEN`, proof bytes or customer fields.
- `RL_PRINT_RECOVERY_LIST(P_GENERATION BIGINT, P_EPOCH CHAR(36),
  P_AFTER_ATTEMPT BIGINT, P_MAX_ROWS INTEGER)` returns bounded deterministic
  recovery rows (`RECORD_KIND, RECOVERY_CLASS, OWNERSHIP_CLASS, ...,
  QUEUE_HELD`), max 100 rows per call.

All are `SQL SECURITY INVOKER`, read-only except V2 claim which delegates the
single existing `RL_PRINT_CLAIM` transaction and commits only after complete
identity validation. Existing legacy procedures/signatures/grants remain
compatible (`RL_PRINT_CLAIM`, `RL_PRINT_READ`, arm/finish/receipt/heartbeat/
next-attempt). Grants add only `EXECUTE` to `ROLE RL_AGENT` for the four new
procedures plus procedure-scoped table/helper/exception grants; no role/user/
PUBLIC base-table DML or SELECT is granted. Full grant evidence is in
[security grant matrix](P05D-R1-security-grant-matrix.md).

## Fresh and upgrade verification (isolated Firebird 5.0.4)

Native harness command:
`python -X utf8 -B tests/integration/qualify_p05d_r1.py <verified-5.0.4-ref.zip>`
Exit 0; 76 new013 outcomes + 9 separately counted regression outcomes; cleanup
stopped private server, removed private databases and confirmed shared snapshot
unchanged. Details are in
[native qualification](P05D-R1-native-qualification.md).

- **Fresh 001-013**: database ledger count 13; version 13 checksum matches the
  catalog/file; all four new procedures and retained legacy procedures have
  valid BLR; authenticated grant checks pass.
- **Genuine 012-to-013 upgrade**: backed up 012 disposable database with gbak,
  restored to a new file, verified ledger 12, then dry-run rollback left ledger
  12 and zero new procedures; injected divide-by-zero failure left ledger 12,
  zero new procedures and legacy procedures valid; committed apply reached
  ledger 13 with matching checksum. Full immutable issued-label snapshot/proof
  hash and queue/agent/gate fingerprint matched before/after (no data mutation).
- Existing procedure compatibility: legacy `RL_PRINT_CLAIM` call returned
  expected old outputs; legacy `RL_PRINT_READ` remains callable. No shared or
  production database was touched.

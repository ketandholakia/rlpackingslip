# P05-A security and procedure inventory

> [R1 exit review](P05A-R1-exit-review.md)
> R1 added seven module-only UPDATE grants for locking. RL_REQUIRE_ACTOR receives APP_USER.ACTIVE. RL_REQUIRE_AGENT receives RL_QUEUE_GATE.ON_HOLD and PRINT_AGENT.HEARTBEAT_UTC. RL_PRINT_VALIDATE receives DISPATCH.REVISION, RL_PRINT_APPROVAL.REVOKED, RL_ISSUE_CONTEXT.ACTIVE and PRINTER_PROFILE.REVISION. Native server authentication remains blocked.

All new procedure names below use the RL_PRINT_ prefix. The 20 procedures include 15 public entry points and five module-only helpers. Native roles must also match active APP_USER principals through RL_REQUIRE_ACTOR or its existing dispatch and agent wrappers.

| Principal | Allowed 009 calls | Limits |
|---|---|---|
| RL_OPERATOR | ENQUEUE, LOOKUP, STATUS, OBSERVE | Own originals, receipts and physical/waste observations. No recovery, replacement, release or agent powers. |
| RL_SUPERVISOR | Operator calls plus CANCEL, RECOVER, RECONCILE, RELEASE | All job status and receipts, existing RL_HOLD_QUEUE, reasoned cancellation, isolation attestation, immutable decision and explicit REPRINT via ENQUEUE. No agent impersonation. |
| RL_ADMIN | ROTATE | Requires held gate, new external epoch and expected generation. No release, enqueue or print authority. |
| RL_AGENT | HEARTBEAT, CLAIM, READ, ARM, FINISH, RECEIPT | Active designated principal and generation. Existing RL_NEXT_ATTEMPT only suggests an ID. Proof and mutation require the protected path. No direct durable table access. |
| Procedure modules only | GATE, VALIDATE, ELIGIBLE, AGENT_CHECK, REFRESH | Scoped object grants, invoker checks in entry points. No application role grants to helpers. |
| Database owner | Migration, alias maintenance, provisioning and independently verified approval records | Separate trusted credential. No shared runtime owner. |

Operator and supervisor may INSERT only into transaction-private RL_PRINT_SELECTION among new table grants. A disabled role member may stage temporary input but cannot enqueue it. No persistent application DML grants or new issue, preview, context, publishing or proof staging rights. Existing ledger reads and unrelated protected grants remain intact.

009 revokes agent execution of RL_AGENT_HEARTBEAT, RL_CLAIM_ATTEMPT, RL_READ_CLAIM and RL_FINISH_ATTEMPT and grants these to the corresponding wrappers. Review inherited memberships, direct user grants and PUBLIC on real upgrades. Unexpected grants must block cutover. The static matrix covers repository SQL only.

Appended AUDIT_EVENT rows record UTC, principal and correlation for decisions and transitions. PRINT_OBSERVATION retains physical/waste and replacement evidence. RL_PRINT_DECISION stores a single reasoned supervisor disposition per unknown attempt. Claim/arm identifiers live in RL_ATTEMPT_FENCE, PRINT_ATTEMPT and RL_SUBMISSION. Restrict logs and never expose fences or customer content to unprivileged users.

A database principal is not proof of a physical host. Enforce dedicated credentials, approved host and LAN restrictions, encrypted verified transport, deployment ACLs and host mutex during separate qualification. Real account changes, firewall policy, credential rotation and publication remain outside this work.


## R3 authenticated qualification and forward locking grants

The historical R1 authentication limitation above is superseded for isolated loopback by [R3 results](P05A-R3-effective-permissions.md). Actual Srp256/ChaCha64 authenticated attachments exercised 225 SQL outcomes (31 permitted, 194 expected denials), ten overlaps, runtime PUBLIC/role checks and inherited-role actor rejection. No LAN or Delphi qualification is claimed.

Migration 010 adds UPDATE(ACTIVE) on PACKING_PROFILE to RL_SAVE_PRODUCT, CUSTOMER to RL_SAVE_DELIVERY_ADDRESS and RL_SAVE_DISPATCH_DRAFT, and DELIVERY_ADDRESS to RL_SAVE_DISPATCH_DRAFT; UPDATE(REVISION) on PRODUCT to RL_SAVE_DISPATCH_DRAFT and DISPATCH to RL_LOAD_DISPATCH_DRAFT and RL_CREATE_DISPATCH_CORRECTION. These seven grants serve SELECT WITH LOCK inside existing procedures only. No user/role/PUBLIC durable DML was added. Owner-only agent provisioning, administrator rotation, supervisor recovery/release and operator/agent boundaries remain enforced. Accepted 001–009 grants and checksums remain unchanged.

## P05B-R1 additions

011 grants RL_READ_ISSUED_CATALOG_V1, RL_READ_PRINT_BINDING_V1 and RL_PRINT_LOOKUP_V1 only to RL_OPERATOR/RL_SUPERVISOR. No PUBLIC/admin/agent or direct business-table privileges are added. Active actor validation and requester identity remain mandatory. Authenticated native allowed/denied checks passed; see P05B-R1-authorization-matrix.md. 010 grants and all prior revocations are preserved.

## P05B-R2 additions

012 preserves all role/user/PUBLIC grants and existing `RL_PRINT_VALIDATE` module privileges (verified before/after upgrade by native `rdb$user_privileges` comparison). It adds exactly one module-only lock privilege: `GRANT UPDATE (REVISION) ON DISPATCH TO PROCEDURE RL_RESOLVE_DISPATCH_TRANSITION;` - required for the existing 007 `SELECT ... WITH LOCK` in the protected supervisor cancel/close path, matching migration 010's module-only pattern. No application user/role/PUBLIC privilege, durable table DML or new callable role grant is added. Native fresh/upgrade plus authenticated supervisor cancel/close races passed; Delphi runtime pending. See P05B-R2-native-regression-results.md.

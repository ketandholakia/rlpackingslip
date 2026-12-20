# R1 authorization results

**Database authorization exercised. Server authentication BLOCKED.** contracts.fdb GUID BF089879-CB0B-44DE-BE24-2E3296A62825. The verified embedded provider created genuine non-owner attachments. Each checked CURRENT_USER, CURRENT_ROLE, GUID and local transport. Embedded identity is supplied locally. No SRP login or named-account credential verification occurred. No authorized existing isolated TCP principals were established. The owner R1_OWNER was used for fixture setup, inspection and explicit owner-denial checks. No SYSDBA role result substitutes for ordinary authorization.

| Attachment | Observed boundary |
|---|---|
| T05_OPERATOR / RL_OPERATOR | Original enqueue, idempotent lookup, status and physical evidence permitted. Unconfirmed extra copies, reprint, reconciliation, helper, issue and job DML denied. |
| T05_SUPERVISOR / RL_SUPERVISOR | Cancel, hold, recover, reconcile, linked replacement and release through guarded procedures. History delete denied. |
| T05_ADMIN / RL_ADMIN | Rotation on a held gate permitted. Release and direct gate update denied. |
| T05_AGENT / RL_AGENT | Protected heartbeat, claim, proof read, arm, finish and receipt exercised. Staging/enqueue route, helper, legacy execution and proof edits denied. |
| T05_OTHER, T05_DISABLED, T05_NONE | Unassigned agent, inactive operator and roleless ordinary attachment denied. |

Catalog queries compared all 188 original plus seven additional grant relationships to 204 distinct native rows after column expansion, with no missing edge. All four old entry points lacked role execution and were denied at invocation. The only retained prior queue entry grants found were RL_NEXT_ATTEMPT and RL_HOLD_QUEUE. No unexpected queue role inheritance or RL_ grants to PUBLIC. On upgrade, contract, race and restored databases the [catalog audit](../../tests/integration/fixtures/t05a-r1-catalog.sql) returned 20 invoker procedures, five new foreign keys, four primary keys, 11 check constraints, zero broken references, zero anomalous copy or issue joins and zero direct durable application grants in scope. Production memberships, shared-service authentication and network ACLs remain untested.

## Native contract results

71 named checks, including expected denials. Numeric input IDs refer to the main run's numbered SQL files. These checks are independent of DUnitX. A positive row means the statement and its harness assertions completed. Negative rows require the matching error.

| Input | Case | isql exit | SQLSTATE and expected marker |
|---|---|---|---|
| 051 | original | 0 | Completed |
| 052 | idempotent | 0 | Completed |
| 053 | changed | 1 | HY000 RL_CONFLICT |
| 054 | new_uuid | 1 | HY000 RL_CONFLICT |
| 055 | count0 | 1 | 23000 check constraint |
| 056 | count101 | 1 | 23000 check constraint |
| 057 | consent | 1 | HY000 RL_INVALID_INPUT |
| 058 | confirmed | 0 | Completed |
| 060 | cancel | 0 | Completed |
| 062 | expanded | 1 | HY000 RL_INVALID_INPUT |
| 063 | missing | 1 | HY000 RL_INVALID_INPUT |
| 064 | bad_header | 1 | HY000 RL_INVALID_INPUT |
| 065 | bad_hash | 1 | HY000 RL_INVALID_INPUT |
| 066 | foreign_label | 1 | HY000 RL_INVALID_INPUT |
| 067 | unqualified | 1 | HY000 RL_CONFLICT |
| 068 | rollback | 0 | Completed |
| 070 | disabled | 1 | HY000 RL_ACCESS_DENIED |
| 071 | wrong_agent | 1 | HY000 RL_ACCESS_DENIED |
| 072 | wrong_generation | 1 | HY000 RL_ACCESS_DENIED |
| 073 | wrong_epoch | 1 | HY000 RL_CONFLICT |
| 074 | agent_cannot_enqueue | 1 | 28000 no permission |
| 075 | operator_reconcile | 1 | 28000 no permission |
| 076 | ordinary | 1 | 28000 no permission |
| 077 | admin_no_release | 1 | 28000 no permission |
| 078 | operator_no_job_dml | 1 | 28000 no permission |
| 079 | supervisor_no_history_dml | 1 | 28000 no permission |
| 080 | agent_no_proof_dml | 1 | 28000 no permission |
| 081 | admin_no_gate_dml | 1 | 28000 no permission |
| 082 | owner_immutable | 1 | HY000 RL_IMMUTABLE |
| 083 | private_helper | 1 | 28000 no permission |
| 084 | RL_AGENT_HEARTBEAT | 1 | 28000 no permission |
| 085 | RL_CLAIM_ATTEMPT | 1 | 28000 no permission |
| 086 | RL_READ_CLAIM | 1 | 28000 no permission |
| 087 | RL_FINISH_ATTEMPT | 1 | 28000 no permission |
| 088 | claim | 0 | Completed |
| 089 | stale_fence | 1 | HY000 RL_CONFLICT |
| 090 | wrong_finish_generation | 1 | HY000 RL_ACCESS_DENIED |
| 091 | prearm_receipt | 1 | HY000 RL_INVALID_INPUT |
| 092 | proof_read | 0 | Completed |
| 093 | arm | 0 | Completed |
| 094 | double_arm | 1 | HY000 RL_CONFLICT |
| 095 | unknown | 0 | Completed |
| 097 | early_release | 1 | HY000 RL_CONFLICT |
| 098 | held | 1 | HY000 RL_CONFLICT |
| 099 | held_lookup | 0 | Completed |
| 100 | decision | 0 | Completed |
| 101 | late_finish | 1 | HY000 RL_CONFLICT |
| 102 | unknown_original | 1 | HY000 RL_CONFLICT |
| 103 | operator_reprint | 1 | HY000 RL_ACCESS_DENIED |
| 104 | no_reason | 1 | HY000 RL_ACCESS_DENIED |
| 105 | replacement | 0 | Completed |
| 106 | duplicate_replacement | 1 | HY000 RL_CONFLICT |
| 108 | status | 0 | Completed |
| 109 | receipt | 0 | Completed |
| 110 | wrong_owner | 1 | HY000 RL_ACCESS_DENIED |
| 111 | no_issue | 1 | 28000 no permission |
| 112 | operator_helper | 1 | 28000 no permission |
| 113 | no_selection | 1 | HY000 RL_INVALID_INPUT |
| 114 | bad_uuid | 1 | HY000 RL_INVALID_INPUT |
| 115 | immutable_decision | 1 | HY000 RL_IMMUTABLE |
| 117 | expired_claim | 1 | HY000 RL_ACCESS_DENIED |
| 118 | active_claim | 0 | Completed |
| 119 | no_fake_acceptance | 1 | HY000 RL_INVALID_INPUT |
| 120 | valid_arm | 0 | Completed |
| 121 | submitted | 0 | Completed |
| 123 | physical | 0 | Completed |
| 125 | not_rewritable | 1 | HY000 RL_IMMUTABLE |
| 127 | replacement_claim | 0 | Completed |
| 129 | no_revive | 1 | HY000 RL_ACCESS_DENIED |
| 130 | expired_arm | 1 | HY000 RL_ACCESS_DENIED |
| 131 | expired_finish | 1 | HY000 RL_ACCESS_DENIED |

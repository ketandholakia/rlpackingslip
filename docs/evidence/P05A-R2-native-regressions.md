# R2 native regressions on the proposed lineage

The full candidate command exited 0. All 71 named contract checks completed, comprising 19 permitted operations and 52 expected denials. These are native SQL checks independent of the 49 authored Delphi cases, which remain unexecuted.

contracts.fdb GUID 1D32731A-4F67-4E71-9AF9-68FDF1B4751E. Catalog comparisons validated 195 grant relationships, including 204 rows after update-column expansion, four legacy execution revocations, valid procedures/triggers and no unexpected queue or PUBLIC rights. Embedded non-owner identities exercised role boundaries. SRP, TCP server authentication and FireDAC are not qualified.

Nine overlap scenarios ran against races.fdb GUID F3B12F9D-2AEC-43AF-A3B5-326743BA092E. Separate isql processes used READ COMMITTED RECORD_VERSION NO WAIT with verified READY and identity barriers. All losing statements returned exit 1, SQLSTATE 40001. A separate rollback-only probe under the same overlap captured GDSCODE 335544336 and SQLCODE -913. Winner commits were acknowledged and independently inspected. No conflict generated another ordinary request or attempt.

The results below were copied from the final candidate console capture, and each refers to an independently inspected committed state. The same-UUID loser rolled back and read the original job ID on replay. No automatic retry was used.

| Race | Winner / contender | Native conflict | Persisted state |
|---|---|---|---|
| original | 30 / 31 | 335544336 / -913 / 40001 | 1/1 |
| same_uuid | 34 / 35 | 335544336 / -913 / 40001 | 1/1 |
| cancel_claim | 42 / 43 | 335544336 / -913 / 40001 | CANCELLED |
| replacement | 46 / 47 | 335544336 / -913 / 40001 | 2/2 |
| claim | 50 / 51 | 335544336 / -913 / 40001 | SUBMITTING |
| hold_arm | 54 / 55 | 335544336 / -913 / 40001 | 1/0 |
| reconcile_late | 60 / 61 | 335544336 / -913 / 40001 | UNKNOWN/NO_REPRINT |
| cancel_arm | 68 / 69 | 335544336 / -913 / 40001 | 0/1 |
| generation | 74 / 75 | 335544336 / -913 / 40001 | 8/SUBMITTING |

| Input | Native case | Exit | SQLSTATE and marker |
|---|---|---|---|
| 109 | original | 0 |  Completed |
| 110 | idempotent | 0 |  Completed |
| 111 | changed | 1 | HY000 RL_CONFLICT |
| 112 | new_uuid | 1 | HY000 RL_CONFLICT |
| 113 | count0 | 1 | 23000 check constraint |
| 114 | count101 | 1 | 23000 check constraint |
| 115 | consent | 1 | HY000 RL_INVALID_INPUT |
| 116 | confirmed | 0 |  Completed |
| 118 | cancel | 0 |  Completed |
| 120 | expanded | 1 | HY000 RL_INVALID_INPUT |
| 121 | missing | 1 | HY000 RL_INVALID_INPUT |
| 122 | bad_header | 1 | HY000 RL_INVALID_INPUT |
| 123 | bad_hash | 1 | HY000 RL_INVALID_INPUT |
| 124 | foreign_label | 1 | HY000 RL_INVALID_INPUT |
| 125 | unqualified | 1 | HY000 RL_CONFLICT |
| 126 | rollback | 0 |  Completed |
| 128 | disabled | 1 | HY000 RL_ACCESS_DENIED |
| 129 | wrong_agent | 1 | HY000 RL_ACCESS_DENIED |
| 130 | wrong_generation | 1 | HY000 RL_ACCESS_DENIED |
| 131 | wrong_epoch | 1 | HY000 RL_CONFLICT |
| 132 | agent_cannot_enqueue | 1 | 28000 no permission |
| 133 | operator_reconcile | 1 | 28000 no permission |
| 134 | ordinary | 1 | 28000 no permission |
| 135 | admin_no_release | 1 | 28000 no permission |
| 136 | operator_no_job_dml | 1 | 28000 no permission |
| 137 | supervisor_no_history_dml | 1 | 28000 no permission |
| 138 | agent_no_proof_dml | 1 | 28000 no permission |
| 139 | admin_no_gate_dml | 1 | 28000 no permission |
| 140 | owner_immutable | 1 | HY000 RL_IMMUTABLE |
| 141 | private_helper | 1 | 28000 no permission |
| 142 | RL_AGENT_HEARTBEAT | 1 | 28000 no permission |
| 143 | RL_CLAIM_ATTEMPT | 1 | 28000 no permission |
| 144 | RL_READ_CLAIM | 1 | 28000 no permission |
| 145 | RL_FINISH_ATTEMPT | 1 | 28000 no permission |
| 146 | claim | 0 |  Completed |
| 147 | stale_fence | 1 | HY000 RL_CONFLICT |
| 148 | wrong_finish_generation | 1 | HY000 RL_ACCESS_DENIED |
| 149 | prearm_receipt | 1 | HY000 RL_INVALID_INPUT |
| 150 | proof_read | 0 |  Completed |
| 151 | arm | 0 |  Completed |
| 152 | double_arm | 1 | HY000 RL_CONFLICT |
| 153 | unknown | 0 |  Completed |
| 155 | early_release | 1 | HY000 RL_CONFLICT |
| 156 | held | 1 | HY000 RL_CONFLICT |
| 157 | held_lookup | 0 |  Completed |
| 158 | decision | 0 |  Completed |
| 159 | late_finish | 1 | HY000 RL_CONFLICT |
| 160 | unknown_original | 1 | HY000 RL_CONFLICT |
| 161 | operator_reprint | 1 | HY000 RL_ACCESS_DENIED |
| 162 | no_reason | 1 | HY000 RL_ACCESS_DENIED |
| 163 | replacement | 0 |  Completed |
| 164 | duplicate_replacement | 1 | HY000 RL_CONFLICT |
| 166 | status | 0 |  Completed |
| 167 | receipt | 0 |  Completed |
| 168 | wrong_owner | 1 | HY000 RL_ACCESS_DENIED |
| 169 | no_issue | 1 | 28000 no permission |
| 170 | operator_helper | 1 | 28000 no permission |
| 171 | no_selection | 1 | HY000 RL_INVALID_INPUT |
| 172 | bad_uuid | 1 | HY000 RL_INVALID_INPUT |
| 173 | immutable_decision | 1 | HY000 RL_IMMUTABLE |
| 175 | expired_claim | 1 | HY000 RL_ACCESS_DENIED |
| 176 | active_claim | 0 |  Completed |
| 177 | no_fake_acceptance | 1 | HY000 RL_INVALID_INPUT |
| 178 | valid_arm | 0 |  Completed |
| 179 | submitted | 0 |  Completed |
| 181 | physical | 0 |  Completed |
| 183 | not_rewritable | 1 | HY000 RL_IMMUTABLE |
| 185 | replacement_claim | 0 |  Completed |
| 187 | no_revive | 1 | HY000 RL_ACCESS_DENIED |
| 188 | expired_arm | 1 | HY000 RL_ACCESS_DENIED |
| 189 | expired_finish | 1 | HY000 RL_ACCESS_DENIED |

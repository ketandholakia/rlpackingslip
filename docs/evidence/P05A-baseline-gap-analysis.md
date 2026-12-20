# P05-A baseline and implementation plan

> [R1 exit review](P05A-R1-exit-review.md)
> R1 found native blockers in 002, 003 and the 005 backfill under the original pending-migrations transaction. All predecessor files remain frozen.

Phase 4 b397ac22540b9ee6b824e79c9f6938f6609a919c. Planning 66de9d9500af0eb011767c051f43fa88909d608b. Clean protected-queue branch at fork. The previous source review left toolchain, native authorization, artwork and physical tests open.

| Migration | Existing boundary and reuse |
|---|---|
| 001 initial | APP_USER, PRINTER_PROFILE, PRINT_AGENT (principal, host, active, heartbeat, generation), ISSUE_OPERATION and ISSUED_LABEL, PRINT_JOB unique UUID, PRINT_JOB_ITEM unique job/label/copy, PRINT_ATTEMPT unique item/number, prior link, fence and receipt, PRINT_OBSERVATION and AUDIT_EVENT. Missing cross-job original exclusion, qualification and immutable request digest. |
| 002 authorization | Four roles, RL_REQUIRE_ACTOR, RL_REQUIRE_AGENT, RL_SET_ACCOUNT_ACTIVE, RL_HOLD_QUEUE, RL_AGENT_HEARTBEAT, RL_NEXT_ATTEMPT, RL_CLAIM_ATTEMPT, RL_READ_CLAIM, RL_FINISH_ATTEMPT. Reuse RL_QUEUE_GATE, RL_ATTEMPT_FENCE, RL_ONE_INFLIGHT and immutable terminal, fence, issue and audit triggers. No arm, restore marker or supervised release. Observation immutability needs enforcement. |
| 003 customer masters | Protected customer/address save and search, master reader. No queue writes. |
| 004 catalog masters | Company, product and packing profile save/search. Packing units do not qualify a printer. |
| 005 dispatch drafts | Reuse RL_REQUIRE_DISPATCH_ACTOR and dispatch revision. Draft, correction and number procedures cannot authorize printing. |
| 006 issue | Frozen template, context, profile, field and binary proof SHA-256. Keep candidate, staging and issue grants withheld. Issue hashes alone cannot prove BMP geometry or printer approval. |
| 007 lifecycle | Transition history and dispatch row lock. Recheck eligibility under this lock at claim and arm. No lifecycle rewrite. |
| 008 preview | Protected item listing and one-proof read bounds. Reuse size ceilings and RL.SlipBitmap format. Preview permission conveys no submission authority. |

Plan under ADR-014 and the Phase 5 state machine. Extend the existing gate and jobs, use transaction-local selection and database uniqueness, wrap privileged agent transitions, separate observation and disposition, then register 009 and author isolated tests. Review SQL dependencies, package bytes, registration and diff before stopping. No agent loop, driver, UI, production issue or deployment.

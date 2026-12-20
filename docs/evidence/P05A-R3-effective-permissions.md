# R3 effective permissions

Final corrected-package run: **225 SQL outcome checks passed, 0 failed, 0 skipped**, consisting of 31 permitted outcomes and 194 expected denials. The original 71 queue contracts remain present (19 permitted, 52 denials). Additional checks cover forward-migration regressions, masters/drafts, direct DML, helpers, inherited role mismatch and changed-fingerprint replay. Expected denials include both SQL privilege errors and business validation/conflict errors; they are successful negative tests.

| Requirement | Execution evidence |
|---|---|
| Customer/product management | Admin customer and packing profile/product saves; operator customer search; forbidden operator saves; corrected delivery-address save |
| Draft dispatch | Corrected authenticated save, load and correction creation; active actor checks retained |
| Issue restrictions | Operator direct issue entry point denied; no production issue activation |
| Immutable proof | Agent protected READ, missing/malformed/tampered proof checks; protected proof table mutation denied |
| Enqueue / copies | Original enqueue, matching UUID receipt, changed fingerprint conflict, explicit additional-copy confirmation, bounds and supervisor linked replacement |
| Claim / arm / finish | Designated agent only; one arm; stale fence, generation, epoch and wrong owner denied; synthetic result recording only |
| Cancel / UNKNOWN / replacement | Supervisor cancellation, reconciliation and replacement; operator/administrator misuse denied; immutable decisions and terminal history enforced |
| Hold / release / restore | Supervisor hold/release and administrator epoch/generation rotation; historical prepared work blocks release until cancelled |
| Registration | Owner-only PRINT_AGENT provisioning persisted; direct registration by all five runtime principal categories denied |
| Direct protected mutations | DELETE denials on seven protected tables for five categories; UPDATE denials on nine protected tables for five categories; correction also checks five affected masters/dispatch tables across five categories |
| Helper/legacy surface | All five new internal helpers denied to all five runtime categories; four retired agent execution privileges denied; catalog inspected for PUBLIC and inherited grants |
| Actor substitution | Unmapped role member rejected; session context cannot replace CURRENT_USER; wrong-agent completion and operator supervisor calls denied |

Catalog inspection verified the 195 migration-009 grant relationships (204 column-expanded rows), legacy revocations, valid dependencies and no extra queue/PUBLIC privileges. The forward correction adds only seven module grant edges, statically pinned and exercised by permitted operations. Runtime catalog inspection found zero durable I/U/D grants on the protected target tables for application users, roles and PUBLIC. No role or user table grant was added to fix locking.

Corrective SQL, rollback, upgrade and recovery are described in [findings](P05A-R3-security-findings.md). The source permission authority is the [grant matrix](P05A-security-grant-matrix.md). Native results do not establish FireDAC execution or physical output.


Execution: 2026-12-20, PowerShell 7.7.1, Python 3.13.17, official hash-pinned Firebird 5.0.4.1812 x86 portable runtime. Main command `python -X utf8 -B tests/integration/qualify_p05a_r3.py <pinned-ref.zip>` exited 0. Archive path used: `%TEMP%/rl-r1-f51de7064c09489c80a5c8f56e3d0248/ref.zip`. Main console `%TEMP%/r3-active-final.txt`, SHA-256 `e3a37687014f811a5ae040ac327799dd4dc44dc5e8210ac4f114da78fc687b37`. Private root `C:\Users\ketan\AppData\Local\Temp\RLqueue_R3_fe3cs_ov` retains sanitized numbered SQL, native command output and run.log under db, plus isolation-before.json, isolation.json and cleanup.json. Passwords were never written to these files.

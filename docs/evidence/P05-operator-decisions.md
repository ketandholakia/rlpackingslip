# Phase 5 operator decisions

On 2026-12-20 the operator approved planning, ADR-014 and P05-A source. The accepted architecture governs the proposals below. Automatic logon startup is approved in design only. The following are proposals that need confirmation at their implementation, deployment or hardware gate. There is no implied production approval.

| Decision | Recommendation and evidence needed |
|---|---|
| Phase 5 implementation authorization | Approve staged source scope and whether initial work is mock-only. Keep current production-issue and profile-publication restrictions. Decide who reviews migration 009, protected grants, recovery and stage exits. |
| Host, printer and operating hours | Name the approved USB host, Windows logon account, exact TSC model/serial/firmware, driver and queue. Use an interactive background agent and approve logon startup only after the host test. Confirm whether logged-off operation is genuinely required before reconsidering service mode. |
| Firebird deployment and credentials | Confirm server alias, GUID and two client/agent hosts, approved client and agent LAN IP policy, credential owner, administrator dependency/rotation plan, and isolated Firebird rehearsal credentials. Validate encrypted LAN and least privilege before enabling agents. |
| Identity and hold recovery | Name who can isolate the old host, rotate the generation and restore epoch, determine actual missing labels, release a hold and record evidence. Require two-person review for restore release if local operations policy demands it; propose distinct admin restore and supervisor release responsibilities. |
| Copy and duplicate policy | Confirm maximum copies and labels per job. Use one initial request per immutable label and allow its explicit copy count within that request. Make later copies supervisor-approved and linked. Agree which roles may confirm physical output or report waste. |
| Cancellation and ambiguity | Approve stopping only PREPARED copies as the initial application behavior, grandfathering the one already authorized call. Approve hold-on-UNKNOWN and case-by-case operator review. Defer spool cancellation unless the dedicated queue can support least-privilege, exact-ID cancellation with audit. |
| Profile and layout qualification | Supply original artwork, approved logo/font, stock measurements, thermal settings and approved printer profile. Decide who signs the immutable approval and what capability changes invalidate it. Confirm physical tolerance after measurement; P00 proposes absolute error up to 0.5 mm. |
| Separate hardware session | Name the operator-selected test printer and date, authorize single fiducial label then three serial samples and selected interruption tests. Approve safe USB/stock/spooler interruption procedures and supervision. |
| Timing and optional backend | Consider 5-second heartbeat and 20-second stale indication during controlled testing; confirm suitable timeouts/backoff. Keep Windows driver primary. Consider TSPL only after model/firmware documentation, Windows acceptance and specific opt-in. |

Record decisions with approver, date, affected profile/host/build and scope. Read the [stage gates](P05-implementation-plan.md) and [T05 evidence requirements](P05-test-matrix.md) before authorizing implementation or hardware.

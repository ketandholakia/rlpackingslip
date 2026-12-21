# Current P05B-R1 disposition - 2026-12-21

Implementation sequence completed under the P05B-R1 conditional authorization: independent relationship review; versioned 011 and isolated authenticated rehearsal; selection/Q1/proof/service source; FireDAC/journal source; 49 application and 25 reader test methods; static verification and exit review. No unrelated implementation was introduced.

Actual application units: RL.IssuedLabelCatalog (reader DTO/interface/invariants), RL.PrintRequestTypes (outcomes/DTO/DI seams/default one-copy selection), RL.PrintSelection (item/product/box/range resolution), RL.PrintRequestFingerprint (009 Q1), RL.PrintProofValidation (stored proof checks), RL.PrintRequests (orchestration/recovery/status/supervisor commands). Infrastructure: RL.FireDACPrintRequests (verified worker-owned sessions and protected procedures) and RL.PrintRequestJournalFile (exclusive local journal). Reused: RL.PrintQueue limits, IIssuedSlipReader, historical bitmap/template/stock validators, verified connection factory and migration parser/adapter. Application units depend on application contracts; FireDAC/filesystem stay in infrastructure. The main DPR references source without wiring UI or enabling production. Foundation DPR registers tests; no new project is invented.

Runtime acceptance is deferred. The 011 native gate passed before application service implementation. Historical no-DB-execution language below applied to the earlier planning authorization; the operator separately authorized the isolated 011 qualification reported in R1.

---

## Preserved planning checkpoint record (historical)

# P05-B implementation plan and architectural gate

Status: **BLOCKED at the protected read-contract gate; implementation not started.**

The operator authorized source-only P05-B and directed implementation to proceed after planning provided no architectural blocker is found. The required individual-product selection cannot be implemented faithfully through the accepted protected surface. See B-DB-01 in the [baseline review](P05B-baseline-review.md) and the [separate forward proposal](P05B-protected-read-gap-proposal.md). No substitute repository interface, direct table grant, SQL override or migration edit is introduced to conceal this gap.

## Existing infrastructure

Application code lives in src/application; there is no current src/domain directory. Reuse RL.PrintQueue/TPrintSelection/ValidatePrintSelection for copy limits and prior links; RL.DispatchWorkflow/IIssuedSlipReader and its FireDAC implementation for existing item and immutable-proof reads; RL.FixedSlipModel, RL.SlipGeometry, RL.SlipBitmap and ReadHistoricalSlipProof for strict frozen JSON/hash/stock/bitmap validation; verified per-worker connection factories, explicit FireDAC transactions and Windows credentials. Retain the single database queue and all server-side authorization. No new library, service, UI or print backend is needed.

## Proposed units — none created until the gate closes

| Proposed unit | Responsibility / dependencies |
|---|---|
| RL.PrintRequestTypes | Typed immutable request/receipt/status/summary/outcome records in application layer; no VCL/FireDAC |
| RL.PrintSelection | Resolve seven selection modes against an authoritative issued catalog, checked physical-copy totals and deterministic ordering; reuse RL.PrintQueue |
| RL.PrintRequests | Prepare/validate/submit/status/cancel/replacement/reconcile application orchestration; injected UUID source, pending-request storage, diagnostics and repository seams |
| RL.PrintRequestFingerprint | Exact Q1 canonicalization matching 009; reuse established SHA256UTF8; no alternate digest contract |
| RL.FireDACPrintRequests | Worker-owned verified sessions; actual protected procedures and transaction-local GTT staging only |
| RL.PrintRequestTests | At least 46 planned meaningful DUnitX cases; mock only actual approved repository contracts |

These are planning names, not implemented ports or a claim that the missing catalog exists. Final signatures depend on the approved forward read contract. No project registration is changed while blocked.

## Responsibilities and boundaries

Prepare one logical request UUID and persist its complete immutable command and actor/database/epoch binding before enqueue. Resolve label IDs from authoritative issued item/product/box mappings, validate frozen proof/profile/stock and production safeguards, calculate bounded copies before allocation, build a summary, submit through protected enqueue, compare authoritative fingerprints, and query job/copy status. Supervisor cancellation, linked replacement and reconciliation remain server-authorized. Administrator and agent roles cannot become request operators. No service claims or submits printer jobs.

Reads use independent bounded verified sessions. Enqueue opens one explicit transaction, inserts only RL_PRINT_SELECTION rows, calls RL_PRINT_ENQUEUE and commits once. Known precommit failures roll back. Every ambiguous commit preserves the UUID and command; a fresh attachment calls RL_PRINT_LOOKUP, compares fingerprint/epoch and preserves actor binding. Missing/invisible readback remains RecoveryRequired; no automatic replacement UUID or enqueue retry. Cancel/reconcile are separate short transactions with their own uncertain-commit handling. See [procedure mapping](P05B-procedure-mapping.md) and [recovery contract](P05B-idempotency-and-recovery.md).

## Authorization and validation

Use the existing credential-bound role profile and verified current principal. No role/actor method argument substitutes identities. Operator/supervisor may request originals and read visible status; only supervisor may cancel, replace/reprint or reconcile. Existing 008 historical reads allow closed/cancelled dispatches for preview; P05-B must independently require ISSUED at the expected revision before enqueue and reject cancelled/ineligible dispatches. No draft preview, current master-data reconstruction or unqualified profile may be treated as an issued proof.

## Gate resolution and implementation sequence

1. Review a separate forward migration proposal exposing stable issued product/item/box identities with bounded protected reads; do not change 001–010. Clarify qualification/preflight and structured-denial gaps without weakening server checks.
2. After an approved capability exists, implement selection/value records and the Q1 contract, then the service, pending-request recovery storage and FireDAC adapter against actual signatures.
3. Author/register at least 46 DUnitX cases from the matrix while preserving all prior 67 P05-A cases. Do not count planned cases as authored.
4. Run source-only reference, dependency, signature, test registration, hash and documentation checks; review exception/resource/transaction ownership. No compiler, DUnitX or DB execution under this authorization.
5. Record source exit review. Runtime compilation, actual FireDAC/adapter/recovery tests, native/authenticated qualification of any future schema change, LAN and physical qualification remain deferred/separately authorized.

The architectural gate is a missing protected database capability, not the deferred Delphi toolchain. P05-B is source-only authorized, but its required complete service implementation cannot currently pass this gate. Stop at the blocked exit review; do not fabricate a complete implementation or a passing 40-case suite.

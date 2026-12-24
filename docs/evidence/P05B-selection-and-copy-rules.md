# Current P05B-R2 disposition - 2026-12-21

R2 adds distinct `poDispatchSuperseded` when catalog returns ISSUED state with `PRINT_ELIGIBLE=0` (closed/cancelled remain validation/cancelled outcomes), both in Prepare and SubmitPending preflight. DB 012 independently enforces the same supersession invariant under locks; later claim/ARM revalidates through `RL_PRINT_ELIGIBLE`. Correction draft alone remains non-superseding per approved 011/012 policy; committed successor issuance supersedes. See [supersession review](P05B-R2-supersession-review.md).

---

## Preserved P05B-R1 disposition (historical)

# Current P05B-R1 disposition - 2026-12-21

Implemented in RL.PrintSelection using IIssuedLabelCatalog from 011. Product mode accepts multiple stable product IDs and includes all matching issued items; item mode stays distinct. Box mode requires ItemID plus BoxID; ranges require ItemID and bounded inclusive numbers. Entire dispatch consumes the complete validated catalog. Empty, foreign, duplicate, missing, incomplete or out-of-order identities fail explicitly. Input mode is a single discriminant; repeated IDs/boxes are rejected rather than merged. Line/box order is preserved and identical displayed numbers remain distinct.

DefaultPrintSelection supplies one copy. Explicit zero/negative/above-100 or unconfirmed additional copies fail. Int64 bounds are checked using N <= 10000 div copies before multiplication or allocating result rows; 10000 expanded physical labels is the ceiling. No original packing quantity changes. The returned compact per-label copy rows are staged once; the existing protected queue performs physical-copy expansion. REPRINT requires supervisor, confirmed reason and exactly one linked prior attempt/copy per label. Existing RL.PrintQueue remains the common policy validator.

---

## Preserved planning checkpoint record (historical)

# P05-B selection and copy rules

Planning contract only; no selection engine was authored because the authoritative product relationship is unavailable (B-DB-01).

| Mode | Required scope |
|---|---|
| Entire dispatch | All eligible issued labels within the exact dispatch, with explicit truncation detection |
| Selected items | Stable item identities verified within that dispatch |
| Individual product | Stable product ID mapped to all matching distinct items; currently blocked |
| One box | Dispatch + item + stable box/issued-label identity |
| Multiple boxes | Unique stable issued-label identities; reject overlapping/duplicate selections |
| Contiguous range | Inclusive ordered box range within one explicitly identified item; validate endpoints, gaps and ownership |
| Additional copies | Explicit confirmation and bounded counts on the same immutable labels |

Never identify a box by its display number alone. Item A box 01 and item B box 01 are different labels; repeated appearances of the same product also remain separate items. Preserve item line/box/label ordering for presentation and sort numeric LABEL_ID independently for Q1 canonicalization. Reject empty/foreign/missing/duplicate identities and cancelled, closed or otherwise ineligible enqueue state. The historical preview reader's broader lifecycle access is not print eligibility.

Actual 009 policy: default one copy, 1–100 per label, total at most 10,000. Additional copies above one require explicit confirmation. REPRINT requires supervisor, reason, confirmation, one copy per selected label and a positive same-label prior attempt link; one prior attempt may have one successor. Reuse ValidatePrintSelection after successful authoritative resolution. It already bounds rows to 10,000 and counts to 100; sum is technically bounded but a new service should use checked Int64 accumulation and reject before any expanded collection allocation. Do not multiply or mutate original box quantities. Reject nonpositive/overflowing/over-limit input early.

ReadHistoricalSlipProof, ReadSlipFields/ReadSlipStock, SHA256Bytes/SHA256UTF8, template binding and ValidateMonochromeProof can validate existing immutable content without rerendering. Require matching label/template/profile revision and geometry, available bounded bitmap and correct proof/field hashes. Renderer/profile qualification remains externally approved and server-authoritative; neither a draft preview nor caller-provided qualified flag can satisfy it. No current masters are used to regenerate historical labels.

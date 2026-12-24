# P05-F immutable preview integration

Date: 2026-12-22. Source-only; no visual/runtime acceptance.

## Reuse of Phase 4 rendering and preview

Print Center reads issued proofs only through `IIssuedLabelCatalog.ReadProof`
and validates/deserializes them through existing `RL.SlipPreviewData`,
`RL.FixedSlipModel`, `RL.SlipRender.ReadHistoricalSlipProof`,
`RL.SlipGeometry` and `RL.SlipBitmap` contracts. It never renders historical
labels from mutable masters or current profile data. The actual VCL form only
loads the validated `BitmapBytes` into `TImage.Picture.Bitmap`; zoom and fit
change display bounds only, never the stored proof geometry.

Preview kinds:
- `pcpkDraft`: draft/non-issued dispatch context; Print Center does not treat a
  draft as an immutable issued proof and displays a non-issued state (draft
  previewing remains in the P04 `TSlipPreviewForm`/Dispatch editor).
- `pcpkHistorical`: closed/cancelled or superseded historical labels; read-only
  inspection and marked not printable.
- `pcpkPrintableIssued`: issued eligible label with valid stored proof/stock
  and approved non-held binding; still subject to production gate and explicit
  confirmation before any request.

## Validation and explicit error states

`TPrintCenterController.BuildPreview` validates identity (label/template/
profile/revision/box), fields hash, proof checksum and canonical bitmap, then
maps failures to explicit states:

| Condition | Error code | Result |
|---|---|---|
| Empty/missing proof bytes or fields | `PREVIEW_MISSING_BITMAP` | Invalid; no bitmap displayed |
| Proof or fields SHA-256 mismatch | `PREVIEW_INVALID_CHECKSUM` | Invalid |
| Corrupted fields JSON/identity/geometry/bitmap | `PREVIEW_CORRUPTED_PROOF` | Invalid |
| Profile/revision mismatch with issued context | `PREVIEW_UNSUPPORTED_PROFILE` | Invalid |
| Missing/invalid stock dimensions | `PREVIEW_MISSING_STOCK_DIMENSIONS` | Invalid |
| Stock unqualified or binding not approved/held | `PREVIEW_UNQUALIFIED_PRINTER` | Valid bitmap may show with error banner; Printable=False |
| Issued dispatch ineligible/superseded | `PREVIEW_SUPERSEDED_DISPATCH` | Historical bitmap may show; Printable=False |
| Draft/non-issued catalog row | `PREVIEW_DISPATCH_NOT_ISSUED` | Not an immutable issued proof |

A valid `pcpkHistorical` preview is never marked printable. A valid issued
preview missing binding/stock qualification shows explicit unqualified-printer
error and blocks print confirmation/selection submission gate. Superseded
issued labels are displayed as historical error states and excluded from
selection.

## Navigation and highlighting

Navigation uses stable LabelIDs in selected-box order when selection exists;
otherwise catalog line/box order. Methods cover First, Previous, Next, Last,
and direct box number navigation scoped by ItemID (`PreviewByItemBox`), avoiding
ambiguity for duplicate box numbers across items. The current label ID, box
number/total and navigation count are shown. Changing tabs/panels does not lose
selection or current preview.

## Cache, release and stale results

- `PrintCenterMaxPreviewCacheEntries = 32`; applying previews adds to a bounded
  cache and evicts the oldest non-current bitmap, clearing its bytes. Current
  preview is separately replaced on navigation. No unbounded bitmap cache is
  kept; metadata proof bytes are not retained in the UI metadata dictionary.
- `ReleasePreviewResources` clears cached bitmaps/current preview. Changing
  dispatch clears selection/cache; form destruction releases preview resources
  and controller/form ownership cleanly.
- Preview reads are asynchronous from the form through worker thread reading
  `ReadProofPreviewByLabel`/`ReadProofPreviewByItemBox`; the UI applies
  `ApplyProofPreview(Token,...)` on the main thread only after completion.
  Generation tokens reject stale results when another dispatch/preview action
  or cancellation occurred; closing cancels requests and waits for worker
  settlement before destroying the form. No late callback mutates a destroyed
  form.

# Phase 4 rendering test matrix

DUnitX inventory consists of 14 T04 cases registered in the foundation runner, plus one issued-reader Firebird case in the dispatch integration runner. All are authored and unexecuted.

| Requirement | T04 test source and evidence | Runtime status |
|---|---|---|
| RL-112 absolute physical geometry | `DensityAndAbsoluteRounding` pins 1199 x 799 dots at 203 DPI and 1772 x 1181 dots at 300 DPI, shared edges, half-away-from-zero rounding and BMP byte counts. | Pending |
| RL-112 invalid stock and geometry | `DimensionsAndResolutionAreBounded`, `OrientationAndOffset` check invalid shape, mismatched stock, zero/excessive resolution, all four rotations and offset clipping. | Pending |
| RL-112 fixed slots and separators | `GoldenBorderAndAllRegions` pins 12 border/divider rectangles and checks required slots, bounds and square logo proportions. The golden geometry fixture is embedded in the unit. | Pending |
| RL-112 content fit and formatting | `WrappingAndMixedPacking`, `MinimumFontAndOverflow`, `DatesAndBoxNumbers` exercise explicit line breaks, long names, mixed-roll text, named overflow, the minimum size, dates and numbering through 109. | Pending |
| RL-113 draft preview | `DraftPreviewIsItemScopedAndIsolated` checks full and partial boxes, selection boundaries and detachment from mutable caller data. | Pending |
| RL-113 historical preview | `HistoricalProofIsImmutable` checks frozen fields, bitmap hash and copying. `IssuedProofReadIsScopedAndReadOnly` checks protected retrieval, item and dispatch scope, role denial and stable issue rows on disposable Firebird. | Pending |
| RL-114 assets, fonts and issue | `InvalidLogoAndFonts` covers missing/tampered logo, substituted font, missing glyph and Windows missing-font failure. `ProductionRequiresApprovalAndQualifiedStock` checks unqualified stock and missing approval provider. | Pending |
| RL-113/RL-114 proof and lifetime | `DeviceReleasedOnFailure` checks injected failures and device lifetime. `DeterministicSceneAndProof` compares scene primitives and bitmap hashes. `WindowsOffscreenProofIsRepeatable` checks repeat rendering and GDI object count after warm-up with Arial. | Pending |
| RL-113 VCL controls and DPI | Follow the preview checklist for draft refresh, issued navigation, direct selection, fit, zoom, status, focus, sizing and repeated opening. | Pending |
| RL-004/RL-114 artwork, physical size and published appearance | Operator validates original artwork, stock measurements, logo, font, exact output and profile evidence. | Pending operator and hardware qualification |

The mock backend tests geometry and orchestration. The Windows case uses only an offscreen DC. A same-host bitmap hash or VCL display is software evidence and cannot establish physical output acceptance.

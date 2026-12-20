# Phase 4 implementation report

Baseline `codex/phase-04-render-preview` at `9d4723c`. Source-only continuation was authorized after the Phase 3 source exit. The initial seven Pascal units, implementation plan and P04 backlog entries remain in the workspace.

## Rendering

The fixed scene follows the 1771 x 1181 reference proportions. It includes the logo, company heading and location, customer, delivery, product, quantity, packing, dispatch date, box count, PO fields and separators. Layout fits and wraps measured runs with a minimum font size and a named failure for content that cannot fit. It quantizes absolute edges at the target axis densities, rotates into the physical raster and applies offsets once. Bitmap dimensions, format, hash and palette are checked. The source is independent of Windows printer state.

The available workspace contained the [normalized layout guide](../../evidence/layout-reference.md). The original raster, clean production logo, approved font fingerprint and measured stock were unavailable for comparison. The 150 x 100 mm draft fixture uses a placeholder monochrome mark and location, the Radhe Labels heading and a provisional 12 dots/mm profile. The fixture dimensions have no production significance.

## Preview

The dispatch editor opens the linked preview for the selected item and box. Reopening after packing changes captures the latest packed data and unsaved header values, without saving those values. The preview supports first, previous, next, last, direct selection, fit, zoom, dot dimensions and a status warning. Rendering and historical reads run on workers. One proof is held per preview request. The modal window waits for an active request to finish before closing, so its session cannot be freed by a late result.

The dispatch list offers issued preview for issued, closed and cancelled dispatches with issue records. The operator selects an item if there are several. The dialog reads a single box from the database and displays the original verified proof using its frozen profile and fields. Legacy rows without complete immutable proof prerequisites produce a warning.

## Deployment impact

The application verifies the schema ledger through 008. Rendering itself requires no schema changes. Migration 008 adds the protected read path for issued preview. It requires fresh and upgrade qualification before use, and changes no existing data or production issue grant. The T03 disposable host now expects the 008 manifest. See [ADR-013](../../adr/ADR-013-fixed-slip-preview.md) and the [migration rehearsal](../../database/README.md#issued-proof-preview-migration-008).

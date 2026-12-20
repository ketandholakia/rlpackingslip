# Phase 4 fixed renderer and preview implementation plan

Branch `codex/phase-04-render-preview` starts at approved Phase 3 commit `9d4723c`. The operator approved source-only Phase 4 on 2026-12-18. Delphi compilation, DUnitX execution, Firebird qualification, measured stock and physical printer proof remain pending. Follow specifications 08 and 09 and the [relative artwork guides](../../evidence/layout-reference.md).

1. Define typed fixed template, printer profile, immutable fields and embedded logo contracts. Parse only whitelisted JSON fields, verify exact template/asset hashes and enforce finite positive geometry and allocation bounds.
2. Build a canonical scene in integer micrometres with fixed regions, absolute edge quantization, ordered text runs, exact font resolution and measured fit or named overflow failure. Use injected text metrics and a proof device. Implement all four stock orientations and calibrated offsets with explicit bounds checks.
3. Implement the Windows offscreen proof device using built-in GDI and PNG decoding. Resolve an exact font fingerprint, reject missing glyphs or font substitutions, preserve logo aspect and write a deterministic one-bit BMP at the selected stock's dot dimensions. No printer context or spool submission belongs in this phase.
4. Connect the canonical scene and proof service to a first/last/arbitrary box preview with zoom and status for unqualified stock. Supply the Phase 3 `IDispatchIssueLayoutValidator` adapter for future approved context publication. Keep the actual issue grants and active stock publication withheld until qualification. A synthetic preview fixture is for layout review only.
5. Author T04 fixtures for geometry, orientation, wrapping, missing fonts, asset hash, invalid shape and proof sizing. Record static source validation and unexecuted Delphi cases in the exit review. No new migrations are required for the renderer or fixture preview. P07 owns administrative appearance settings and actual template publication.

## Completion review

The renderer and seven original units remain the baseline. The existing draft preview flattened items and had no VCL entry point. The issued bitmap reader checked the proof hash but lacked a dispatch history data source. Migration 007 provides only the dispatch list and the list's issue indicator. Implement item-scoped draft sessions with a modal offscreen preview, and add source-only migration 008 for bounded historical reads under existing dispatch roles. The migration does not publish stock or a template, change stored records, or grant production issue. Preserve the no-migration design for rendering and fixture preview themselves.

Verify dependency paths, schema shapes and golden geometry statically. Record authored Delphi and Firebird cases separately from executed checks. Use the normalized artwork guides for initial region geometry because the original raster and production assets were absent from the available repository.

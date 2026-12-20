# Phase 4 runtime qualification checklist

All items below remain pending.

- Verify the genuine, licensed Delphi 12 Athens Win64 toolchain and FireDAC entitlement under the Phase 0 integrity review. Record explicit compiler path, edition, build and file hashes. Finding Studio 23.0 on PATH did not resolve the open entitlement and integrity evidence.
- With separate runtime authorization, compile the Win64 application, migration runner and foundation and dispatch test projects. Record exact commands, compiler logs, dependency versions and exit codes.
- Run the foundation DUnitX runner including T04. Record Windows build and Arial file/version/fingerprint, suite counts, report and exact results. Reproduce any mismatches in wrap, metrics, glyph availability or bitmap bytes. Measure repeated successful and failed preview requests for GDI object stability and latency.
- Rehearse migration 008 fresh and from a verified 007 backup restore. Verify grants, negative access, unchanged snapshot rows and rollback recovery. Run the disposable T03 suite on both databases and retain native Firebird results. Run only against isolated fixtures.
- Open the dispatch editor at 100%, 150% and 200% scaling. Verify keyboard traversal, labels and buttons at 1280 x 720, first/previous/next/last and direct box entry, invalid box warnings, multiple items, full and partial boxes, fit, scroll and zoom. Reopen after regenerated and manual packing. Verify unsaved PO fields are previewed and are neither discarded nor persisted by the preview.
- Open issued, closed and cancelled synthetic snapshots using operator and supervisor roles. Verify old fields remain visible after master/profile changes, stored BMP fidelity survives installed font changes, and legacy/incomplete proofs show a warning. Check repeated opening, close during an outstanding request, and that no Windows spooler activity occurs.
- Obtain the original artwork, a clean approved PNG logo, exact installed font identity, measured width/height, axis resolution, approved profile and renderer approval record. Compare every required field and separator with the supplied artwork at those dimensions. Review fit for long fields and mixed packing at the approved minimum.
- Obtain separate operator approval for the eventual physical test and an operator-selected test printer. Record driver, firmware, stock, measured output, clipping and fiducials under the appropriate physical test phase. Continue withholding production issue and publication while any prerequisite remains open.


R4 follow-up: fresh toolchain inventory remains blocked by current provenance/integrity findings. Actual target paths, guarded Debug/Release builds, 119-case foundation XML output, disposable integration setup and pending actual FireDAC probes are specified in [R4 runtime checklist](P05A-R4-runtime-qualification-checklist.md). No P04 runtime or visual item above is closed by source validation or the six Python report-verifier tests.

# P05-E baseline review

Date: 2026-12-22. Repository: `D:\github\RLpackingslip`.
Branch: `codex/phase-05e-windows-printer-backend`.
Base checkpoint: `6dab573` (`feat(p05d): add migration 013 protected agent queue contract and FireDAC adapter`).
Scope: P05-E source-only Windows driver/GDI printer backend implementation and
static verification. No Delphi compiler/DUnitX execution, toolchain discovery,
migration change, database operation, production activation, spooler/USB/printer
access, calibration, service/startup registration, push or merge occurred.

## Accepted baseline reused

- Migrations 001-013 are pinned by `database/baseline-p05d-r1.json`; 001-012 are
  byte-preserved and 013 SHA-256 is
  `4874e56bd790fff8a177c5b0c8e050df882b8dc21071028ed3f666f1cd4e6039`.
- Existing protected agent queue contract (migration 013, FireDAC V2 adapter,
  startup recovery inspection) remains unchanged. No database contract change
  is required for P05-E.
- Existing application printing contracts in `RL.PrintBackend.pas`:
  `IPrinterBackend`, `IPrinterClock`, availability/capability snapshot,
  immutable proof submission request/receipt/state, observation and
  cancellation records, proof/checksum validation and safe/uncertain
  classification. P05-E implements these interfaces rather than adding a
  competing printing contract.
- Existing immutable proof stack: `RL.FixedSlipModel.pas`, `RL.SlipGeometry.pas`,
  `RL.SlipBitmap.pas`, `RL.FixedSlipLayout.pas`, `RL.SlipRender.pas` and
  `RL.WindowsSlipProof.pas`. The proof is a canonical bottom-up 1-bit BMP at
  physical stock dots with orientation and calibrated offsets already applied.
- Existing P05-D runtime remains fail-closed: production `RadhePrintAgent.dpr`
  passes a nil backend and reports `BackendUnavailable`; no mock or
  qualification unit is linked into production.
- Existing `fixtures/printer-profile.synthetic.json` is explicitly synthetic
  (150 x 100 mm, 12 dots/mm, `qualified: false`, `MOCK`) and is not production
  evidence. TSC TTP-384MT nominal resolution is 300 DPI
  (11.811023622... dots/mm) subject to nameplate, driver and measured-stock
  qualification.
- Prior authored Delphi inventory: **480 methods = 423 unit + 57 integration**,
  zero executed. Prior P05-C native 28 and P05-B-R2/P05-D-R1 native outcomes
  remain historical evidence only.

## Baseline gaps addressed by P05-E

No Windows printer API abstraction, queue/capability discovery, approved profile
model, per-job private DEVMODE contract, physical geometry/ink clip validation,
document submission state machine, failure classification, read-only spool
observation, verified-best-effort cancellation, exception-safe resource
ownership, production qualification gate, or deterministic Windows backend test
source existed. P05-E adds these while keeping real Windows APIs isolated behind
an injectable boundary and keeping production submission disabled.

# Radhe Labels — development specification bundle
Revision 1.0 | 2026-12-17 | Status: proposed baseline, ready for Phase 0 feasibility, not production software.

Phase 4 source on `codex/phase-04-render-preview` adds fixed-slip rendering and draft and issued preview. See the [Phase 4 exit review](docs/evidence/P04-exit-review.md) for source evidence and remaining qualification. The specification below remains the original bundle baseline.

## Purpose
Independent Windows desktop packing, dispatch, packing-slip printing and reprinting system replacing day-to-day BarTender/Excel use. Delphi 12 VCL Win64; FireDAC; Firebird 5 candidate; multi-user Windows LAN; TSC 384MT via USB. Existing workbook and user-supplied packing-slip artwork are migration references. No dependency on BarTender at runtime. No proprietary .btw import promised.

Printing stays USB-only for production. The supervised physical test path additionally permits a direct-network connection from the approved computer's local Windows queue through a Standard TCP/IP port to one operator-approved printer address, only when the issued test session names that connection type and exact IPv4 address (ADR-031); the port's real configuration is re-read read-only immediately before every submission, and anything else is refused. No physical print has been performed; physical acceptance remains a separate operator approval.

## Start here
1. Read AGENTS.md and specs/01-scope.md.
2. Review specs/02-source-audit.md and specs/03-hardware.md.
3. Confirm decisions in evidence/operator-decisions.md.
4. Open prompts/P00-feasibility.md in OpenCode/Codex. Do not begin P01 before explicit approval.
5. Use backlog.csv and specs/16-acceptance.md for delivery gates.
6. Validate schemas/ and fixtures/ with tools/validate_bundle.py (Python + jsonschema); execute database migration on an isolated local Firebird instance in P00/P01.

## Contents
- specs: normative functional, data, rendering, printing, import, security, recovery and delivery requirements.
- adr: architectural decisions; proposed until Phase 0 approves the baseline.
- database: draft Firebird DDL, migration order and conventions.
- schemas: versioned contracts for fixed packing-slip layouts, profiles, imports and print-job snapshots.
- fixtures: source-derived and synthetic test cases, not production seed data.
- prompts: one coding prompt per phase, with approval gates.
- evidence: source references, decisions and acceptance evidence templates.
- backlog.csv: implementation work and dependencies, IDs mapped to specs.
- tools: reproducible static bundle check.

Precedence: explicit operator decisions > approved ADRs > specs > schemas/DDL > prompts/backlog. Conflicts become a documented blocker; do not silently resolve discrepancies. No real print, Delphi build, Firebird migration execution or physical calibration has been performed when preparing this bundle.

# P05-F-R1 approved printer binding discovery

Date: 2026-12-22. Source/static and isolated Firebird 5.0.4 native evidence.

## Protected contracts

`RL_LIST_PRINT_BINDINGS_V1(P_INCLUDE_INACTIVE,P_AFTER_HASH,P_MAX_ROWS)` and
`RL_READ_PRINT_BINDING_V2(P_BINDING)` are read-only invoker-rights procedures
granted only to `RL_OPERATOR`/`RL_SUPERVISOR`.

Exposed minimal metadata (no credentials, profile JSON/config, host secrets or
agent-private data):

- binding identity/hash, context ID;
- profile ID, revision, name and approved profile hash;
- permitted printer display identity (approval queue name);
- stock identity (immutable issue context ID) and stock revision (issued profile
  revision); no separate stock table exists in the schema;
- active/revoked flags, qualification state and approval status, approved UTC.

Qualification/approval state is computed server-side from live rows:
`APPROVED_ACTIVE`, `REVOKED`, `CONTEXT_MISSING`, `CONTEXT_INACTIVE`,
`PROFILE_MISSING`, `PROFILE_REVISION_MISMATCH`, `PROFILE_HASH_MISMATCH`;
approval status `APPROVED`/`REVOKED`/`STALE`. It represents database approval
invariants, not physical hardware qualification; production printing remains
disabled.

## Discovery, selection and revalidation

- List is ordered by unique `BINDING_HASH`, bounded max 100 with after-hash
  keyset; active list excludes revoked/stale rows; include-inactive returns
  their explicit state.
- Delphi `IPrintCenterBindingReader` and `RL.FireDACPrintCenterReaders` map
  list/exact `TFDQuery` calls with parameterized hashes and typed DB errors.
- `TPrintCenterController.RefreshBindings` requires operator/supervisor
  authorization, loads metadata without selecting anything.
  `SelectBinding` requires exact 64-hex hash, authoritative active/approved
  state and never substitutes another binding. `SetApprovedBinding` with a
  reader ignores caller-supplied queue/profile/flags and uses authoritative
  metadata. Submit/replacement paths call `RevalidateSelectedBinding` before
  gate/evaluation, blocking revocation/stale changes after selection.
- `RL.PrintCenterForm` has explicit binding combo/refresh status; no automatic
  selection when multiple bindings exist.
- Existing protected write validation remains authoritative and rejects
  revoked bindings (`RL_CONFLICT`).

## Boundaries and native outcomes

Production `DefaultPrintCenterProductionPolicy` remains all false and
`Default(TPrintCenterApprovedBinding)` starts unavailable. Discovery alone
never enables submission.

Native outcomes: single active list/exact read; multiple approved bindings
deterministic pagination; invalid hash rejected; revocation excludes from active
list, exposes revoked state and existing enqueue rejects; profile revision
mismatch and profile hash drift mark stale; agent/admin/ordinary role denial
and no base-table DML/SELECT grants.

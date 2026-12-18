# ADR-009: Identity, roles and server-side database authorization
Status: Phase 1 source implementation authorized. Provisioning and live qualification remain pending.

## Context
The retained Firebird 5.0.4.1812 x86 instance currently accepts the product's default local administrator credential (value redacted), has no Radhe Labels dedicated database/alias, and has no least-privilege application accounts, native roles, protected procedures or authorization negative tests. `specs/12-security-operations.md` prohibits hard-coded SYSDBA/master credentials and universal client DBA accounts, and requires server-side enforcement rather than hidden UI controls. The shared security database may also serve other applications on this host; rotating the default credential without an impact assessment could disrupt them.

## Decision
- Create a dedicated Radhe Labels UTF8 database on local server disk with an approved alias; never use SMB/embedded database for production.
- Use named per-user Firebird logins mapped to `APP_USER` with native least-privilege roles for operator, supervisor, administrator and a dedicated print-agent principal; keep instance administration (`SYSDBA`/break-glass DBA) out of application/agent runtime.
- Enforce business transitions and queue ownership through server-side stored procedures/protected grants: issue/correct/close dispatch, enqueue print request with request UUID idempotency, claim attempt with CAS + fence token, finalize result with stale-token/terminal-history guards, observation/reprint with reason/role checks, template/settings/admin operations, maintenance/restore hold.
- Revoke direct INSERT/UPDATE/DELETE on immutable/issued/history/audit/queue objects from application roles; grant only minimum SELECT/EXECUTE; append-only audit; parameterized SQL only.
- Require encrypted LAN transport (SRP256 auth + approved WireCrypt policy), firewall allowlist restricted to approved client IPs/subnet, and verify `MON$ATTACHMENTS` from real LAN clients.
- Store credentials only in OS Credential Manager/DPAPI/approved vault; no passwords in source/config/logs/evidence/Git; rotate the shared default admin credential only after dependency inventory, migration, backup/break-glass and rollback plans are approved.
- Implement and pass unauthorized-SQL negative tests and positive role/authorization tests on disposable/staging databases before production cutover.

Migration `002_authorization.sql` implements four native application roles. Protected operations require an exact active role and an active named principal. Invoker-security procedures receive object-specific privileges so application roles cannot write business tables directly. Queue claims also require the designated agent generation, a held-by-default gate and a unique in-flight attempt. The migration creates no logins or role assignments. Issue, enqueue, hold release and reprint workflows will use the same authorization boundary in their owning phases.

Migration `003_customer_masters.sql` uses the same boundary for customer and delivery-address operations. Active administrators can maintain both masters and inspect inactive rows. Active operators and supervisors can search active rows. Address maintenance keeps ownership fixed and serializes with customer deactivation. App roles receive procedure execution grants and administrators' successful writes append audit events in the same transaction.

Migration `004_catalog_masters.sql` extends that boundary to company, product and packing-profile operations. Product saves lock the selected profile when assigning it or reactivating a product with a profile. Deactivation preserves linked product rows and active-only profile lookup excludes the retired profile.

## Consequences
Application access becomes role- and procedure-mediated, auditable and protected against direct SQL bypass; implementation requires P01 migrations/procedures and operator-approved credential rotation/account provisioning. Existing applications sharing the instance must be inventoried before rotation. Backup/restore must include security/config state and preserve maintenance/hold semantics.

## Verification
- R2 plan: `docs/evidence/P00-R2-database-security-plan.md`; operator approval checklist: `docs/evidence/P00-R2-operator-action-checklist.md`.
- P01 must deliver migrations, protected procedures/grants, negative SQL tests and two-client integration evidence; no production privilege/credential changes until operator approval.

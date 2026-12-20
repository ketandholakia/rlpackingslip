# R2B risk register

| Risk | Status and required qualification |
|---|---|
| Original checksum dependencies | Closed for this activation by explicit operator pre-release confirmation. Original hashes and R1/R2 history retained. |
| 005 interruption and partial completion | Native recovery exercised. Delphi source enforces explicit provisioning, metadata and backfill states. Runtime fault injection remains pending. |
| Stage access privileges | Four role SELECT grants allow startup validation without durable DML. Authenticated accounts and inherited privilege exposure require R3. |
| Uncertain commit | No automatic retry. Maintain isolation and reconcile stage/ledger on a new verified attachment. Delphi exception and transport behavior remain unexecuted. |
| Exclusive migration owner | Source requires named owner and single-user shutdown. Real server attachment exclusion requires R3 and Delphi execution. |
| Compiler and FireDAC | Toolchain integrity and entitlement qualification pending. No compiler invoked. |
| Restore replay | Native open-gate restore demonstrated the need for external isolation, hold and epoch rotation before reconnect. Operational procedure remains mandatory. |
| External printing | Previously authorized I/O can outlive database fences. Driver, spooler, physical proof and production issue remain unqualified. |

These entries supplement historical P00 and R1/R2 risk evidence. No shared Firebird installation or unrelated application was changed.


R3 follow-up: isolated authenticated loopback and native single-user attachment exclusion were executed. Two missing module lock privilege defects were corrected by forward 010, preserving the R2B prefix. Current risks and qualification limits are recorded in [R3 risk register](P05A-R3-risk-register.md); historical R2B evidence remains unchanged.

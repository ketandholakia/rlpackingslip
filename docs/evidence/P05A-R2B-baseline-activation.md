# R2B baseline activation

Operator confirmed there are no production installations, distributed packages or persistent RLpackingslip databases requiring the original checksums. Activation is authorized on codex/phase-05a-protected-queue at 66de9d9500af0eb011767c051f43fa88909d608b. Existing implementation, candidate sources and historical R1/R2 evidence were retained.

Promoted 002, 003 and 005 bytes match the qualified candidate SHA-256 exactly. 001, 004, 006, 007 and 008 match HEAD bytes. 009 remains unchanged at 5d162a1d224728fdb542962ea051cb18651c77cfbdb14bbc30dd558ed22a59b5.

| Migration | Original checksum | Active checksum |
|---|---|---|
| 002 | 185be0c4fbba77a604e94c8b87beb16d32309d7bf7652246a1f80466129bcef1 | c7202f031574998ecf1b727ac00890eb4535166c1980f5bfd6d84bc394a25f89 |
| 003 | ebff4499b334e2e3011104ba6dcb43e2d438d74b64060c25ce760d51bed5f983 | 2d7676b4ce937010313488f803d46b8c9094c21adad0eedc3efb77fedd0f186f |
| 005 | 91c101d5a0fa7b360f65e698da54743b3f87922c12262d1d8c17c5a0ff2b71f7 | 41fc2610a16e19adccaa9c32164fd5f66468e15d2bbffa5c80bbc3c5d7eb4c88 |

The active catalog is database/baseline-active.json. database/baseline-r2.json preserves original hashes and qualified candidate locations. The compiled manifest and migration source resolver pin the active SQL and all three supplemental stage sources in database/stages. The stage ledger and backfill bytes match the candidate. A separately pinned stage access file grants only SELECT to the four existing application roles so startup can inspect stage status. It grants no mutation.

The 002 timestamp cast and 003 output receiver corrections remain scoped to the approved defects. 005 DDL is separated from fixed backfill execution. Parser support allows exactly that backfill statement. All other arbitrary UPDATE commands remain rejected by migration packaging.

Old ledgers with changed predecessor checksums are incompatible and remain rejected. There is no legacy acceptance list or checksum rewrite. The fixture checksum guard in t03-actors-and-limits.sql and current migration documentation were updated. Historical reports, pinned historical runbooks and R1 harnesses retain their original context and are not qualification entry points for the new package.

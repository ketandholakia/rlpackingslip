# R2 correction candidate

The repository candidate contains exact SQL sources. There are no runtime substitutions, diagnostic ledger entries or temporary SQL edits in this run. The candidate catalog enforces its own hashes. The active application continues enforcing the original manifest.

| Version | Original SHA-256 | Candidate SHA-256 |
|---|---|---|
| 002 | 185be0c4fbba77a604e94c8b87beb16d32309d7bf7652246a1f80466129bcef1 | c7202f031574998ecf1b727ac00890eb4535166c1980f5bfd6d84bc394a25f89 |
| 003 | ebff4499b334e2e3011104ba6dcb43e2d438d74b64060c25ce760d51bed5f983 | 2d7676b4ce937010313488f803d46b8c9094c21adad0eedc3efb77fedd0f186f |
| 005 | 91c101d5a0fa7b360f65e698da54743b3f87922c12262d1d8c17c5a0ff2b71f7 | 41fc2610a16e19adccaa9c32164fd5f66468e15d2bbffa5c80bbc3c5d7eb4c88 |

002 replaces the invalid timestamp literal with an explicit cast. 003 declares two local receivers and supplies RETURNING_VALUES in RL_REQUIRE_MASTER_READER. Source review found all other direct RL_REQUIRE_ACTOR callers already receive both results. Candidate native compilation covered their dependencies.

005 separates schema creation from execution of the backfill. It retains nullable LINE_UUID and the unique index. The separately pinned fixed UPDATE sets UUIDs only where NULL and preserves any existing identity. No user text, interpolation or arbitrary runtime script enters this operation. See [transaction strategy](P05A-R2-transaction-strategy.md).

001, 004, 006, 007 and 008 are used directly from the active repository and match HEAD bytes. 009 remains at SHA-256 5d162a1d224728fdb542962ea051cb18651c77cfbdb14bbc30dd558ed22a59b5. Its 195 grant relationships and four legacy revocations were rechecked against native metadata.

The active Delphi migration adapter is intentionally not activated for the candidate. It still uses one transaction for all pending files, rejects the changed ledger and does not understand durable 005 stages. Integration remains required after the baseline governance decision.

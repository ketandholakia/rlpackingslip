# R1 recovery and external effects

## Native evidence

- Stale heartbeat rejected claim, renewal during SUBMITTING, arm and finish. The active row remained SUBMITTING for supervised recovery. Expiry did not create an attempt.
- UNKNOWN atomically held the queue. Early release failed. After reconciliation a new ordinary UUID still failed for the original label. Replacement required supervisor, reason, confirmation, same-label prior link and permitted disposition. Duplicate successor failed.
- A late callback after disposition failed. The overlapping reconciliation and generation tests preserved the terminal state or retained an unresolved active claim. All four retired agent procedures denied direct execution.
- A synthetic SUBMITTED receipt produced zero physical observations. Adding a physical observation separately preserved SUBMITTED. These were database records only.

## Real backup of an open diagnostic 009 database

The [restore-only run](P05A-R1-fresh-install.md) used RLqueue_n3hqk7ef. Native gbak.exe -b -user R1_OWNER open9.fdb open9.fbk and gbak.exe -c -user R1_OWNER open9.fbk restored9.fdb exited 0. The GUID changed from 0414F355-B18B-44D6-AED6-68AFC709EB7C to B3F68A21-9DAF-4A67-8C3D-6AC2C6D76B12. The historical gate was **open** after restore. No client or agent was allowed to run work against that state.

Under external isolation a supervisor committed the hold. An administrator rotated epoch and generation 7 to 8. The held gate and new epoch were verified before agent probes. Old generation, old epoch with new generation, release with old pending work, and claim after cancellation each failed (inputs 017, 018, 019, 021, exit 1, HY000). Cancel and controlled release succeeded. Attempt 98001 stayed CANCELLED. The catalog and linkage checks succeeded.

A backup cannot detect its own restoration. Keep runtime connections and login startup disabled, isolate old workers and printer access before cutover, verify new identity, establish hold and rotate the independent marker before reconnecting. Compare retained evidence and disposition every historical copy. See [transaction and restore boundaries](P05A-transaction-boundaries.md).

## Windows spooler risk

Database fencing cannot prevent a previously authorized worker from completing external I/O. A delayed spool job may still print after reconnect. Missing spool evidence cannot prove no output. Confirm isolation, inspect tag, queue, timestamps, receipt and physical count before any supervisor replacement. No live agent, Windows startup, spooler, USB, calibration or printer operation was exercised.

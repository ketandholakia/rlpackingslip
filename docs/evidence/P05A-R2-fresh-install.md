# R2 candidate fresh installation

Command from the repository root on PowerShell 7.7.1, Python 3.13.17, Git 2.56.1.windows.2 follows. The pinned official Firebird 5.0.4.1812 x86 ZIP from R1 was rehashed before extraction. No installed service, server principal or shared configuration was changed.

```powershell
python -X utf8 -B tests/integration/qualify_p05a_r2.py "$env:TEMP\rl-r1-f51de7064c09489c80a5c8f56e3d0248\ref.zip"
```

The complete candidate run exited 0. Work directory RLqueue_R2_77hi_0mg is outside Git. Its run.log records exact isql and gbak commands, numbered SQL inputs, exit codes and sanitized output. The console capture candidate-r2.txt has SHA-256 5ec50224b13cccbf3501417896fd411c9b13eaeb4f83399efc5c794c5419c4fa. No credentials were retrieved or printed.

fresh.fdb GUID 517C29ED-1DDD-4EE7-981A-B5359A1AFA47 reached candidate ledger 9 with all exact source hashes verified after reconnect. Catalog checks validated new procedure and trigger BLR, grant columns, indexes, dependencies, role permissions and revocations. The candidate uses repository 001, 004, 006–009 plus the pinned candidate 002, 003 and staged 005.

All database paths are generated nonexistent files in the random restricted temporary directory. Only embedded Engine13 is enabled. Classic mode permits the independent race processes. Every attachment verifies GUID, role, principal and local protocol. No server authentication is claimed.

The accepted active chain was preserved and was not relabeled as corrected. Its R1 blockers remain. Candidate fresh success cannot be reported as qualification of the current Delphi package.

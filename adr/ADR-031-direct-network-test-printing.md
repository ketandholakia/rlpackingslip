# ADR-031: Supervised direct-network test printing to one approved printer
Status: Proposed — awaiting operator review (Stage 2B-1, fakes only)

## Context

ADR-004 restricted packing-slip printing to the designated USB TSC agent on one
approved computer, and the physical test-printing seam (ADR-030, Stage 1/2A,
RL-129) refused anything but a local USB queue. The operator has now approved a
bounded extension, Stage 2B-1: the supervised physical test path may print
through the LOCAL Windows print queue on the approved computer when that queue
is connected by a Standard TCP/IP port to exactly one approved printer address
on the site LAN. USB printing must keep working exactly as before. No real
printer, driver, Windows queue, spooler or network access is exercised in this
stage; all proof is fake-based unit tests. Physical printing remains a separate
operator approval.

## Decision

1. **Approval lives in the test session, never in code or settings.** The
   physical test session file format is extended from version 1 to version 2
   with two additional fields, `connectionType` (`USB` or `DIRECT_NETWORK`)
   and `printerAddress` (the exact approved IPv4 address). Version 1 files
   stay valid and remain USB-only forever; they are never treated as approving
   a network connection. A version 2 USB session must not name an address; a
   version 2 DIRECT_NETWORK session must carry an exact IPv4 dotted-quad
   address (host names, leading zeros and anything else are refused). The
   session is local per-session JSON; the database binding hash, schema and
   ledger format are unchanged, so no migration is required.
2. **Port names are not proof.** The queue's port is verified by reading the
   port's actual stored configuration read-only through the injectable Windows
   API boundary (`IWindowsPrintApi.QueryTcpIpPort`, registry
   `HKLM\SYSTEM\CurrentControlSet\Control\Print\Monitors\Standard TCP/IP
   Port\Ports\<name>`: `IPAddress`, `HostName`, `PortNumber`, `Protocol`).
   The real implementation never writes, creates or changes any printer,
   port, driver or setting.
3. **Approved protocol and port are pinned constants.** RAW protocol
   (`ApprovedNetworkPortProtocolRawValue = 1`) on port 9100
   (`ApprovedNetworkPortNumber`, the TSC default). Any other protocol or port
   number is refused. The operator's approval wording binds only the
   connection type and the exact address to the session; protocol and port
   are fixed by this ADR.
4. **Refusal rules.** Refused: shared printer connections (`\\server\printer`,
   any non-local queue), WSD or other non-Standard-TCP/IP ports, host names or
   other non-IPv4 text in either port address field, pooled ports
   (comma-separated), missing or unreadable port settings, any address
   mismatch, and any USB port presented to a network-approval session (and
   vice versa). The Windows Standard TCP/IP port monitor commonly stores the
   address in `HostName` with `IPAddress` present but empty; that layout is
   accepted when `HostName` is the exact approved IPv4 and every other check
   passes. The effective address is `IPAddress` when non-empty, otherwise
   `HostName`, and every non-empty address field must equal the approved
   address.
5. **Recheck immediately before sending.** Discovery
   (`TWindowsPrintBackend.DiscoverLive`), which every `Submit` executes before
   `OpenJob`, validates the session approval, queue selection, capabilities
   and live port configuration. For direct-network sessions only, `Submit`
   additionally re-enumerates the approved local queue, re-validates queue
   selection, and re-reads the queue's current port and that port's live
   configuration immediately after `OpenJob` succeeds and before
   `StartDocument`, applying the same address, pooled-port, protocol,
   port-number and readable-configuration rules. On mismatch, read failure or
   exception, `StartDocument` is not called, the opened session is safely
   closed, and a safe before-acceptance refusal is returned. USB sessions make
   no extra network API calls and keep their existing path. The geometry plan
   gate (`PlanPhysicalGeometry`) takes the session's connection type so the
   correct validator applies; the USB path stays byte-identical.
6. **No weakening of existing protections.** Host, queue, profile, binding,
   label-limit, no-retry, ledger and qualification gates are unchanged.

## Consequences and accepted risks

- **Other computers can print directly to this printer.** A direct-network
  printer on the LAN accepts jobs from any host that can reach its address;
  the session approval constrains only this application's submissions.
- **The printer address must be reserved and confirmed by the operator.**
  A Standard TCP/IP port keeps its configured address even if DHCP later
  assigns that address to a different device; the application reads only the
  port configuration and cannot detect a different device at the same
  address. Reserving the printer's address on the site router (DHCP
  reservation) is mandatory. Before each test, the operator must confirm the
  printer's own displayed address matches the address in the issued session.
- **A job accepted by Windows while the printer is off may print later.**
  Once the spooler accepts a job, Windows may hold and print it when the
  printer returns; this stage's receipts already never claim physical output.
- **A blocking Windows API call is not timed out or forced.** All
  `IWindowsPrintApi` calls run on the single agent worker thread. A call that
  blocks stops heartbeats and makes `Stop` return after the configured
  shutdown timeout without terminating the call; the host lock/lease and the
  `SUBMITTING` attempt remain owned until the call returns, and no automatic
  retry occurs. Once sending may have started, a failure is recorded `UNKNOWN`
  (or stays `SUBMITTING` until supervisor recovery if persistence cannot
  complete). A bounded timeout needs the out-of-process design described in
  the Stage 2B-1 review, as a separately approved change.

## Verification

Fake-based tests only (913 unit tests; 68 integration tests unchanged):
correct address accepted; wrong address refused; Windows port layout with the
approved IPv4 in `HostName` and empty `IPAddress` accepted, and a different
`HostName` refused; misleading port name with a different real address
refused; each refused connection type; address changed between submissions
sends nothing; a port changed inside a single `Submit` after `OpenJob` and
before `StartDocument` (address, pooled port, protocol or port number), or a
failing/raising second port read, is refused safely before `StartDocument`
with zero `StartDocument`/draw/`EndDocument` calls and the opened session
closed safely; blocked discovery, port-read and `StartDocument` calls leave
`OpenJob` untouched until release and map a post-boundary failure to
`UNKNOWN` with one abort; a runtime worker blocked in `StartDocument` stops
heartbeats, times out shutdown without releasing its lease, and ends `UNKNOWN`
with no automatic retry after release; all previous USB tests unchanged and
passing; 148×100 mm / 2.75 mm gap / thermal transfer / 300 dpi label geometry
tests with no scaling or rounding of the label size; and a full sample slip
rendered at 148×100 mm / 2.75 mm gap / 300 dpi proving every fixed field and
primitive fits inside the label with no clipping. Physical printing, driver,
spooler and network access are not tested in this stage. Any deviation
requires a superseding ADR.

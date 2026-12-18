# 01 Scope and product requirements
## Confirmed
Delphi 12 VCL Win64 Windows LAN clients; centralized Firebird server; TSC 384MT connected by USB to designated printing workstation; packing-slip printing only. Brand working title Radhe Labels (not confirmed as software name). Existing 10-field slip artwork is reference. Multiple users can enter dispatch and submit print requests; one authorized print agent on USB host submits them to Windows spooler.
## Release scope
- REQ-01 Customer, delivery address, product, packing profile and company masters.
- REQ-02 Draft dispatch header (PO/date/customer/address), multiple product lines, automatic and manual box packing.
- REQ-03 Excel/CSV import, mapping preview, duplicate/missing sequence validation.
- REQ-04 Fixed versioned packing-slip template, company logo and fields, configurable physical stock, preview and deterministic rendering. No visual designer or arbitrary templates.
- REQ-05 USB printer on designated Windows workstation; central durable print queue, explicit print requests, operator-approved media qualification.
- REQ-06 Immutable issued snapshots, durable per-box attempts, reprint and unknown recovery.
- REQ-07 Server backup/restore, client/print-host installer, reports and diagnostics.
- REQ-08 Authenticated LAN users, roles, concurrency, server and network failure handling.
## Non-goals
Full label designer, arbitrary templates, barcode/QR generation, product label printing, inventory accounting, invoicing/GST, ERP integration, .btw conversion, web/mobile, cloud, WAN exposure, multiple physical printers in v1, remote direct hardware access. Optional PDF export only if approved after core scope.
## Success
Several authorized operators can work simultaneously; print requests are durable and routed only through designated USB host, no duplicate box or blind retry. User can enter packing details once and generate individual labels, print preview and reproduce historical content without BarTender/Excel dependency. Physical printing verified on actual stock.

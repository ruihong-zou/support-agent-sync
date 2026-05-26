# WMS Code Learning Index

Use this folder only after logs, DB, interfaces, and business rules have narrowed the suspect layer. Code learning is a navigation aid, not the first evidence source.

Current baseline:

- This WMS code map is learned from support evidence, logs, SQL, and known class names.
- It is not yet tied to one full source-code tag.
- If a project provides a specific WMS source version, verify class names, package names, and SQL mapper locations in that version before making a code-level conclusion.

Read order for code-backed WMS troubleshooting:

1. Start with `wms-backend-code-map.md` to decide whether the break point belongs to Beetle API, station execution, strategy, upload/callback, scheduled task, DAO, or RMS boundary.
2. Read `wms-log-to-code-entrypoints.md` when a log keyword, URL, class name, stack trace, or slow SQL needs to be mapped to source.
3. Read `wms-frontend-code-map.md` when the issue involves WMS UI behavior, browser request behavior, search page slowness, duplicate submission, i18n, dictionary, or print configuration.

Version handling:

- Treat these notes as a support baseline, not absolute truth.
- If the active issue directory provides project source code, inspect that code before relying on these notes.
- If source code differs from these notes, prefer the project-specific source.
- If only business logs are available, state that code entrypoints are inferred from class names and request URLs.
- If only built frontend artifacts are available, do not claim exact Vue component behavior unless the source or sourcemap proves it.

Evidence-first rule:

- Start with logs and SQL.
- Use code to explain why the observed break point happened.
- Avoid reading code first to guess a root cause.

Recommended code search anchors:

- request URL, such as `/api_v1/pickwork/queryPickOrder`
- controller or service class from logs, such as `RequestLogFilter` or `OutOrderUploadServiceImpl`
- stack trace class and method, such as `ReceiptStrategyRealizeServiceImpl.initShelfModelList`
- table name from slow SQL, such as `t_inventory_transactional`
- business object id, such as `order_no`, `wave_no`, `picklistDetailId`, `taskId`, or `stationId`

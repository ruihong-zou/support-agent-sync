# WMS Log To Code Entrypoints

Use this file after the incident timeline is anchored by object id and timestamp. The goal is to map the earliest abnormal log, URL, class name, stack trace, or slow SQL to the most likely WMS code layer without broad source reading.

## Quick Mapping

| Log keyword / URL / SQL anchor | Likely layer | Code entrypoint to inspect | Support interpretation |
|---|---|---|---|
| `RequestLogFilter` with high `cost` | Beetle API ingress/egress | request filter, matched controller, matched service | Proves the HTTP request completed slowly. If status is `200`, service degraded but did not fully fail. |
| `/beetle/api_v1/pickwork/queryPickOrder` | Frontend outbound query -> Beetle backend | pickwork controller/service/mapper | User search or pickwork page query. Check request filters, query params, mapper SQL, and slow log. |
| `/beetle/api_v1/pickwork/queryUnstartWork` | Frontend unstarted-work query | pickwork controller/service/mapper | Slow page query can directly explain UI lag. Correlate with `t_pick_order`, `t_pick_task`, and wave tables. |
| `/beetle/api/outorder/converToPick` | outbound conversion | outbound order controller/service | If slow, check conversion logic, order/wave locks, and DB slow SQL around same time. |
| `/beetle/api/outorder/upload` | outbound feedback/upload | `OutOrderUploadServiceImpl` and upload controller | Returned `200` but high cost means feedback path is slow, not necessarily failed. |
| `assembleFeedBackByOrder` | outbound feedback assembly | `OutOrderUploadServiceImpl` | Use sub-step cost logs to identify which load/update phase slowed. |
| `/beetle/api/inventoryBack/upload` | inventory feedback | inventory feedback controller/service | If slow, check inventory transaction tables and feedback scheduling. |
| `/beetle/api/receipt/upload` or `/receipt/converToAsn` | receipt/ASN interface | receipt controller/service | Use when inbound upload or ASN conversion is slow or mismatched. |
| `/beetle/api/coreresource/i18n/getLangItems/v1` | UI language/i18n | i18n controller/service/cache | Slow i18n can be general DB/cache pressure or language table scan. Check `t_i18n_langitem` and cache stats. |
| `/beetle/api_v1/dict/*` | dictionary frontend support | dictionary controller/service/cache | Slow dictionary APIs usually affect page load/dropdowns. |
| `BasePrintConfigController` | print config UI | print config controller/service | WARN-level "query completed" may be normal logging; judge by cost and symptom. |
| `GeekExceptionResolver` and `mvc-exception` | MVC exception handling | exception resolver plus original controller | A wrapper log. Find the request URL and the prior stack or service error. |
| `ReceiptStrategyRealizeServiceImpl.initShelfModelList` | putaway/replenishment strategy | shelf loading logic | Timeout suggests strategy worker cannot load shelf data fast enough. Correlate with DB/resource pressure before blaming rule logic. |
| `ReceiptStrategyRealizeServiceImpl.filterCanUseShelfForEachDetail` | putaway/replenishment strategy | shelf/bin filtering logic | Timeout suggests filtering worker impact. Check task detail, shelf candidates, and DB pressure. |
| `vertx-blocked-thread-checker` with `FutureTask.get` under `ReceiptStrategyRealizeServiceImpl` | Putaway/replenishment strategy + station eventloop | `JobManager.callMoreShelfToReplenish` and strategy implementation | If the stack runs on `vert.x-eventloop-thread-*`, the direct issue is synchronous strategy waiting on the eventloop. Check candidate shelf count, strategy worker pool settings, mapper SQL, and move heavy work to worker execution. |
| `ReceiptStrategyFilterShelfForDetailCallable` | strategy worker thread | callable worker used by receipt strategy | Useful for thread timeout and per-detail shelf filtering. |
| `StationMsgRcvr` | station frontend message receive | station message receiver/handler | Duplicate or repeated station messages usually indicate delayed ack, repeated frontend action, or idempotency behavior. |
| `鍓嶇鍙戦€侀噸澶嶄换鍔utPickTask` | station duplicate submit | station message handler and task idempotency | Treat as business impact unless proven to be frontend-only bug. Verify task status and duplicate handling. |
| `WorkStationController` | station operation controller | station operation handling | Use for picking/putaway task completion, fetch/put task, and station state changes. |
| `JobManager` | station task orchestration | job manager / station task scheduler | Use for task pool, station working state, send task, and background station logs. |
| `singlecell station is not working` | station state check | `JobManager` or station scheduler | Usually a status signal. Frequent repetition during slowness may indicate degraded station workflow. |
| `RobotTaskCallbackFacadeImpl` with `submit task` | RMS callback boundary into WMS/station | robot task callback facade | Proves callbacks still reach WMS/station. Do not infer RMS path behavior from this alone. |
| `t_inventory_transactional` slow SQL | DB/mapper/inventory feedback | mapper/service containing inventory transaction query | Search by table name and `UNIX_TIMESTAMP(creation_time)`. High scan + low lock means query/index problem. |
| `t_pick_order`, `t_pick_wave`, `t_pick_task` slow SQL | outbound/pick work DB layer | pickwork/outbound mapper/service | Check page query conditions, pagination, joins, and indexes. |

## Search Method

Use precise anchors:

1. Search the exact log class name.
2. Search the exact URL path.
3. Search the table name and distinctive SQL fragment.
4. Search the stack trace method.
5. Read only the controller/service/mapper around the log or SQL.

Example search anchors:

- `RequestLogFilter`
- `queryPickOrder`
- `queryUnstartWork`
- `converToPick`
- `OutOrderUploadServiceImpl`
- `ReceiptStrategyRealizeServiceImpl`
- `StationMsgRcvr`
- `t_inventory_transactional`
- `UNIX_TIMESTAMP(creation_time)`
- `REPLACE(UNIX_TIMESTAMP`

## Interpretation Rules

- High API `cost` + status `200` means degraded performance, not healthy behavior.
- High `Query_time` + huge `Rows_examined` + tiny `Lock_time` means expensive scan before lock contention.
- `TimeoutException` in strategy code proves business worker impact, but not necessarily code defect.
- Duplicate station or frontend messages may be downstream symptoms of slow response.
- If WMS API and DB are already slow, do not hand the case to RMS unless robot movement/path evidence is the earliest break point.



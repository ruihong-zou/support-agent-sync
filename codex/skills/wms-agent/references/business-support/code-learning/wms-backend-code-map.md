# WMS Backend Code Map

Use this map after evidence has narrowed the issue enough that source inspection is useful.

## Normal Backend Chain

Typical WMS chain:

`frontend/API request -> controller/filter -> service/facade -> strategy or business rule -> DAO/mapper -> DB state -> downstream upload/callback -> station or RMS boundary -> final status convergence`

For WMS global slowness:

`host pressure -> DB slow SQL -> API latency -> strategy/worker timeout -> duplicate frontend or station messages -> user-visible slowdown`

## Beetle API / Web Backend Layer

Main responsibility:

- Receives browser and internal HTTP requests.
- Exposes WMS pages and business APIs.
- Logs request URL, request parameters, response status, and cost through `RequestLogFilter`.

Important log/code anchors:

- `RequestLogFilter`
- `GeekExceptionResolver`
- `BasePrintConfigController`
- `/beetle/api_v1/pickwork/queryPickOrder`
- `/beetle/api_v1/pickwork/queryUnstartWork`
- `/beetle/api_v1/sysparam/query`
- `/beetle/api_v1/dict/queryDetails`
- `/beetle/api_v1/dict/batchQuery`
- `/beetle/api/coreresource/i18n/getLangItems/v1`

Support meaning:

- Use this layer when a user says the page is slow, a query page hangs, i18n/dictionary loading is abnormal, print config behaves strangely, or a browser request is slow but returns `200`.
- A `200` response with `cost=20000+` ms means the service is degraded, not healthy.
- If the slow URL maps to a DB-heavy query, continue to DAO/mapper and slow SQL evidence.

## Outbound / Feedback / Upload Layer

Main responsibility:

- Handles outbound feedback, upload, order conversion, inventory feedback, ASN/receipt conversion, and synchronization APIs.

Important log/code anchors:

- `OutOrderUploadServiceImpl`
- `assembleFeedBackByOrder`
- `feedback by order cost`
- `feedback by container cost`
- `/beetle/api/outorder/upload`
- `/beetle/api/outorder/converToPick`
- `/beetle/api/outorder/updateSync`
- `/beetle/api/inventoryBack/upload`
- `/beetle/api/receipt/upload`
- `/beetle/api/receipt/converToAsn`

Support meaning:

- Use this layer when orders or receipts are not uploaded, upload is slow, feedback is delayed, or conversion APIs become slow.
- Separate "upload returned 200 but slow" from "upload failed".
- If upload slowness aligns with MySQL slow log or resource pressure, treat it as downstream impact unless logs show business validation rejection.

## Station Execution Layer

Main responsibility:

- Handles workstation messages, pick/put actions, station task state, station UI messages, and task feedback from operators or station front-end.

Important log/code anchors:

- `StationMsgRcvr`
- `WorkStationController`
- `WorkStation`
- `JobManager`
- `PickComponent`
- `ShelfComponent`
- `PutPickTask`
- `MergedFetchPickTask`
- `singlecell station is not working`
- `front-end duplicate task` or `鍓嶇鍙戦€侀噸澶嶄换鍔

Support meaning:

- Use this layer when station behavior is slow, repeated, missing, or duplicated.
- Repeated duplicate `PutPickTask` usually means the station/front-end repeated a message or the backend response/state convergence was delayed.
- If station callbacks and completions continue, classify the state as degraded rather than fully down.

## Putaway / Replenishment / Strategy Layer

Main responsibility:

- Selects shelves and bins for putaway/replenishment.
- Applies shelf/bin filtering rules.
- Creates task details and checks usable shelves/locations.

Important log/code anchors:

- `ReceiptStrategyRealizeServiceImpl`
- `ReceiptStrategyFilterShelfForDetailCallable`
- `initShelfModelList`
- `filterCanUseShelfForEachDetail`
- `getDetailCanUseShelfListMap`
- `consumeReplenishBatch`
- `FutureTask.get`
- `TimeoutException`
- `vertx-blocked-thread-checker`
- `Thread blocked`
- `JobManager.callMoreShelfToReplenish`
- Chinese log fragments such as `涓婃灦绛栫暐`, `璐ф灦淇℃伅鍔犺浇瀛愮嚎绋媊, `涓婃灦浠诲姟鏄庣粏杩囨护璐ф灦瀛愮嚎绋媊

Support meaning:

- Use this layer when putaway/replenishment task generation is slow, times out, or cannot choose usable shelf/bin.
- `TimeoutException` in this layer proves strategy worker impact, not necessarily a rule defect.
- If a stack shows `JobManager.callMoreShelfToReplenish -> consumeReplenishBatch -> initShelfModelList/filterCanUseShelfForEachDetail -> FutureTask.get` on `vert.x-eventloop-thread-*`, the immediate break point is an eventloop-blocking strategy wait.
- In that case, check candidate shelf count logs, worker pool-size logs, `receipt_strategy_shelf_query_max_num`, `receipt_strategy_shelf_init_pool_size`, `receipt_strategy_detail_filter_pool_size`, mapper SQL, and whether the call should run on a Vert.x worker / `executeBlocking` path.
- Correlate with DB slow SQL and host pressure, but do not present a persistent background slow SQL as the sole direct cause unless the mapper/SQL in the strategy stack is proven.

## DAO / Mapper / Database Layer

Main responsibility:

- Executes SQL for orders, waves, pick tasks, inventory, putaway, station, dictionary, and system parameters.

Common table anchors from WMS support:

- `t_inventory_transactional`
- `t_pick_order`
- `t_pick_task`
- `t_pick_wave`
- `t_pick_wave_detail`
- `t_pick_order_detail`
- `t_pick_list`
- `t_diy_column_data`
- `t_i18n_langitem`

Support meaning:

- Use slow SQL and table names to find mapper methods.
- For expensive scans, search by table name and stable WHERE fragments instead of only the full SQL.
- If `Query_time` is high, `Rows_examined` is huge, and `Lock_time` is tiny, inspect SQL shape, index use, and function-wrapped columns before checking lock logic.

Example slow SQL pattern:

```sql
SELECT *
FROM t_inventory_transactional
WHERE bin_code <> ''
  AND warehouse_area_id IN (1)
  AND REPLACE(UNIX_TIMESTAMP(creation_time),'.','') > ?
```

Support meaning:

- Function-wrapping `creation_time` can make index use poor.
- `SELECT *` plus a broad inventory transaction table can produce repeated heavy scans.
- The code entrypoint should be found by searching `t_inventory_transactional`, `UNIX_TIMESTAMP(creation_time)`, or the service that triggers inventory feedback/update scans.

## RMS Boundary Layer

Main responsibility:

- WMS/station side receives or sends task-related events to RMS.
- WMS tracks business status, while RMS owns robot dispatch, path planning, movement, and robot execution.

Important log/code anchors:

- `RobotTaskCallbackFacadeImpl`
- `submit task`
- `DELIVER_SHELF_TO_STATION`
- `GO_SOMEWHERE_TO_STAY`
- `taskStatus`
- `taskPhase`
- `robotId`
- `shelfCode`

Support meaning:

- If WMS logs show task callbacks and completions continue, the WMS layer is not fully stopped.
- Do not diagnose RMS path planning from WMS `submit task` logs alone.
- If the break point is robot movement, path, queue, elevator, charger, or map resource, hand off to RMS support.

## Scheduled / Background Task Layer

Main responsibility:

- Periodic feedback, upload, inventory synchronization, wave/order polling, and station housekeeping.

Important evidence:

- repeated API calls at fixed intervals
- repeated slow SQL with the same pattern
- recurring upload feedback logs
- periodic memory/statistic logs

Support meaning:

- Repeated slow SQL may come from a scheduled job rather than user interaction.
- Confirm periodicity before blaming one operator action.
- If a scheduled job runs every minute and each execution takes 26-29s, it can become a continuous database pressure source.


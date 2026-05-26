# WMS Frontend Code Map

Use this map when the issue involves WMS UI behavior, browser requests, page slowness, duplicate submission, i18n, dictionary, print config, or front-end request patterns.

Current baseline:

- This note is based on WMS request logs and support evidence.
- If full frontend source is unavailable, treat component names and page ownership as inferred from URLs.
- Browser HAR, screenshots, request URLs, and session ids are stronger evidence than guessed component names.

## Frontend To Backend Chain

Typical UI chain:

`user action -> route/page component -> API wrapper -> HTTP request -> Beetle controller/service -> DB or downstream service -> response -> UI state update`

Support interpretation:

- A request returning `200` with a very high `cost` means the backend eventually responded, but the user still experienced slowness.
- Duplicate frontend submissions often happen after delayed response, repeated clicks, polling, retry logic, or station front-end resending an unacknowledged message.
- Do not call it a frontend bug until the backend response time and business idempotency behavior are checked.

## Useful Request URL Groups

### Pick Work / Outbound Query Pages

Likely UI area:

- outbound order search
- pick work query
- unstarted work query
- wave or pick order workbench

Request anchors:

- `/beetle/api_v1/pickwork/queryPickOrder`
- `/beetle/api_v1/pickwork/queryUnstartWork`
- `/beetle/api/outorder/converToPick`

Support meaning:

- If these requests are slow, inspect query parameters first: `skuCode`, `outOrderNo`, `status`, `currentPage`, `pageSize`, `generateTimeQuery`, `completedTimeQuery`.
- Then map to backend query service and MySQL slow log.
- If user repeatedly searches during DB pressure, UI slowness is expected.

### Dictionary / System Parameter / i18n

Likely UI area:

- page initialization
- dropdown loading
- language package loading
- dictionary data
- system parameter lookup

Request anchors:

- `/beetle/api_v1/dict/queryDetails`
- `/beetle/api_v1/dict/batchQuery`
- `/beetle/api_v1/sysparam/query`
- `/beetle/api/coreresource/i18n/getLangItems/v1`

Support meaning:

- If i18n or dictionary APIs become slow at the same time as business APIs, it suggests general backend/DB pressure rather than one page-specific defect.
- If only i18n fails, inspect language cache, `t_i18n_langitem`, and cache hit rate.

### Print Configuration

Likely UI area:

- print config page or print setup dialog

Request/log anchors:

- `BasePrintConfigController`
- `打印配置 查询已完成`

Support meaning:

- A WARN-level "query completed" log may be normal project logging rather than an error.
- Judge it by request cost, response status, and user symptom.

### Station Frontend / Workstation Messages

Likely UI area:

- picking station
- putaway/replenishment station
- station task confirmation

Request/log anchors:

- `StationMsgRcvr`
- `PutPickTask`
- `MergedFetchPickTask`
- `前端发送重复任务`

Support meaning:

- Repeated station messages may be caused by backend slowness or delayed acknowledgement.
- Check whether the task was already `COMPLETED` or whether backend idempotency handled it safely.
- If duplicate frontend message appears together with API timeout and DB pressure, it is usually a symptom, not root cause.

## How To Inspect Frontend Source When Available

Use targeted search:

- search exact request URL first
- search API wrapper names such as `queryPickOrder`, `queryUnstartWork`, `converToPick`, `getLangItems`
- search route or page titles from the screenshot
- search parameter names from the request query
- inspect the component method that triggers the request

Do not:

- read all frontend source broadly
- infer backend root cause from frontend code alone
- assume duplicate requests are frontend defects before checking backend response delay

## What To Ask For If Frontend Evidence Is Missing

Ask for only what is needed:

- screenshot with exact page and operation
- browser HAR for the slow operation
- request URL and payload
- response body and status
- frontend source for the specific version if source-level analysis is required

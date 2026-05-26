# JP_DHL 2026-04-14 End-to-End Slow System Case

Use this case when:

- the project is `JP_DHL`
- the date is `2026-04-14`
- the symptom is "system especially slow"
- the evidence includes `atop`, `mysql-slow.log`, `beetle`, `apollo-station`, or WMS backend code around `ReceiptStrategyRealizeServiceImpl` / `JobManager`

## Issue Summary

- Site: `JP_DHL`
- Date: `2026-04-14`
- Timezone for reasoning: `JST`
- User symptom: WMS was globally slow around `11:30` to `11:36`

## Analysis Path

Follow this order:

1. `atop`
2. `mysql-slow.log`
3. business logs
4. WMS code around the first abnormal stack, when stack traces identify a class or method

Reason:

- `atop` tells whether host pressure exists
- slow log tells whether DB pressure exists and whether a SQL pattern is isolated or persistent
- business logs tell whether users and workflows were actually affected
- code inspection tells whether the visible timeout is a business worker timeout, an eventloop blocking issue, a DB call, or a strategy rule issue

## Findings

### 1. `atop`

`atop` showed:

- the server was already in a long-running high-memory state by `11:30 JST`
- memory was tight in the incident window
- no strong evidence of sudden OOM or a sharp memory-collapse event beginning exactly at `11:30`

Meaning:

- host pressure existed
- but `11:30` was not proven to be the start of the host issue

### 2. `mysql-slow.log`

The dominant slow SQL pattern was:

```sql
SELECT *
FROM t_inventory_transactional
WHERE bin_code <> ''
  AND warehouse_area_id IN (1)
  AND REPLACE(UNIX_TIMESTAMP(creation_time),'.','') > ?
```

Key facts from revalidation:

- the SQL appeared `842` times in the available slow log
- only `7` executions were inside `2026-04-14 11:30:00 <= t < 11:37:00 JST`
- `835` executions were outside that window: `491` before and `344` after
- first observed target execution: `2026-04-14 03:19:28 JST`
- last observed target execution: `2026-04-14 17:23:27 JST`
- single query commonly took about `26s` to `29s`
- each execution scanned about `19.7 million` rows
- `Lock_time` was very low, so the main problem was scan cost rather than lock contention

Meaning:

- DB pressure was real and persistent
- this SQL was not isolated to the `11:30` to `11:36 JST` complaint window
- do not present this SQL alone as the direct trigger of the `11:31` station-side timeout; treat it as background DB pressure unless code/SQL evidence connects it to the strategy call

### 3. `beetle` Business Log

`beetle` showed:

- API requests still returned `200`
- but several requests became extremely slow, for example around `20s`, `35s`, and even `55s`
- application memory statistics rose sharply in the same window

Meaning:

- service was degraded, not fully down
- users could still get responses, but response time was already abnormal

### 4. `apollo-station` Business Log

`apollo-station` showed direct putaway strategy impact:

- `2026-04-14 11:30:46.254 JST`: started consuming replenishment/putaway work `R17761333481444190`
- `2026-04-14 11:30:46.266 JST`: strategy listed `396` candidate shelves for details `1284568, 1284571, 1284572`
- `2026-04-14 11:30:46.268 JST`: shelf-info loading worker pool was created with size `2`
- `2026-04-14 11:31:05.873 JST`: `ReceiptStrategyRealizeServiceImpl.initShelfModelList` timed out at `FutureTask.get`
- blocked-thread evidence at `2026-04-14 11:31:05.876 JST` showed `vert.x-eventloop-thread-8` blocked for about `19694 ms`
- similar strategy timeouts repeated at `11:34:08.878 JST` and `11:34:26.486 JST`; the latter was in `filterCanUseShelfForEachDetail`

Meaning:

- the direct break point in the complaint window is the putaway/replenishment strategy waiting for shelf loading/filtering work
- the wait happened on a Vert.x eventloop path, so the eventloop was blocked while `FutureTask.get` waited
- this proves station/strategy workflow impact, not a pure frontend or RMS movement issue

### 5. WMS Code Evidence

In the uploaded `3.3.1.9.61.1` WMS backend source:

- `JobManager` registers an eventbus consumer for replenishment shelf allocation
- that consumer directly calls `callMoreShelfToReplenish(...)`
- `callMoreShelfToReplenish(...)` synchronously calls `receiptStrategyController.consumeReplenishBatch(...)`
- the stack trace then enters `ReceiptStrategyRealizeServiceImpl.consumeReplenishBatch -> getDetailCanUseShelfListMap -> initShelfModelList/filterCanUseShelfForEachDetail -> FutureTask.get`
- the uploaded package did not include `ReceiptStrategyRealizeServiceImpl.java`, so the exact SQL/DAO inside line `571` must be verified from the missing implementation module

Meaning:

- even when strategy work is delegated to subthreads, the parent eventloop still waits synchronously
- increasing timeout alone can make the eventloop block longer
- the correct code-review question is whether strategy consumption should run on a worker executor / Vert.x `executeBlocking` path and whether shelf loading/filtering SQL is efficient

## Cross-Layer Conclusion

Use this refined chain:

`long-running host/DB pressure` + `persistent heavy MySQL scan SQL` + `putaway strategy processing a large candidate shelf set` -> `ReceiptStrategyRealizeServiceImpl shelf loading/filtering waits on FutureTask` -> `Vert.x eventloop blocked for about 20s` -> `station workflow timeout/delay and user-visible slowness`

Do not simplify the conclusion to only:

`slow SQL caused the incident`

or only:

`not a slowlog problem`

The safer conclusion is:

`The known inventory slow SQL was persistent background DB pressure, but the direct station-side break point in the 11:30-11:36 JST window was putaway/replenishment strategy shelf loading/filtering timing out while the Vert.x eventloop waited synchronously.`

## Practical Conclusion

Use wording close to:

`The slow log still proves persistent DB pressure, but the direct abnormal stack at 11:31 JST is in ReceiptStrategyRealizeServiceImpl.initShelfModelList, reached from JobManager.callMoreShelfToReplenish on vert.x-eventloop-thread-8. The eventloop waited about 19.7s on FutureTask.get and then logged a TimeoutException. This points to WMS putaway/replenishment strategy processing as the immediate workflow break point. To prove the precise root cause, we still need the ReceiptStrategyRealizeServiceImpl implementation, the mapper SQL used for shelf loading/filtering, and the site values of receipt_strategy_shelf_query_max_num / receipt_strategy_shelf_init_pool_size / receipt_strategy_detail_filter_pool_size and related timeout settings.`

## Recovery And Next Step Direction

- first reduce or pause repeated putaway/replenishment strategy calls that process very large candidate shelf sets
- check whether the same replenishment work is repeatedly retried after timeout
- collect the missing `ReceiptStrategyRealizeServiceImpl.java`, `ReceiptStrategyFilterShelfForDetailCallable.java`, and mapper XML/DAO used by `initShelfModelList`
- export site values for `receipt_strategy_shelf_query_max_num`, `receipt_strategy_shelf_init_pool_size`, `receipt_strategy_detail_filter_pool_size`, `receipt_strategy_stationMaxShelfNum`, and related timeout parameters
- do not simply increase timeout; this can extend eventloop blocking
- long term: move `consumeReplenishBatch` off Vert.x eventloop, use a bounded worker executor, log candidate shelf count/batch count/per-batch SQL time/per-Future wait time, and optimize the shelf/bin loading SQL or cache static shelf/bin data where safe

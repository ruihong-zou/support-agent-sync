# Case: PL LPP BDG 工作站箱到站后不离站，根因为 WMS 拣货明细 `invalidPutQuantity`
## Project And Symptom

- Project: `PL_LPP_BDG`
- Issue: `WS32` 和 `WS33` 的机器人把箱送到工作站后一直不离开。
- Local time: `2026-04-23 22:26-22:39 CEST`
- RMS symptom:
  - `WS32` robot `1558908` reached station and stayed at `STAYING_STATION + BOX_ARRIVED`
  - `WS33` robot `1553942` reached station and stayed at `STAYING_STATION + BOX_ARRIVED`
- WMS symptom:
  - `WS32` abnormal detail: `60434397`, box `A000439974`
  - `WS33` abnormal detail: `60434947`, box `A000367007`
  - Both tasks finally retained exactly one detail with `isDeliverBack=false`
- Hang-up status:
  - This case is not a user hang-up flow.
  - The relevant logs stayed at `挂起标识:0`, `hangUpStatus=0`, or `hangupStatus=0`.

## Expected WMS Flow

For station picking after the box reaches the workstation:

1. RMS sends `BOX_ARRIVED`.
2. WMS creates station picking operations for the arrived box.
3. Operator frontend confirms scan / qty / put, or the system auto-confirms only once when that path is enabled.
4. WMS updates the picking detail quantities consistently:
   - `planQty`
   - `fetchQty`
   - `putQty`
5. All details for the box complete `deliver-back`.
6. WMS sends the downstream return / leave-station intent.
7. RMS leaves `BOX_ARRIVED` and the robot exits the station.

## Evidence Timeline

Use station/server local log time `CEST`.

### WS32 / robot `1558908` / box `A000439974` / detail `60434397`

- `2026-04-23 22:26:13.263`: RMS/Athena logged `BOX_ARRIVED` for station `32`.
- `2026-04-23 22:26:13.414`: Beetle received the arrived callback and started station business handling.
- `2026-04-23 22:26:13.525`: WMS created the picking detail with `planQty=1`. The whole box task had `totalQty=8`, but the abnormal detail itself was planned as one unit.
- `2026-04-23 22:27:04.972`: Frontend submitted a normal operation confirm for scan code `A000439974F`. Operator was `032`, source was `FRONTEND`.
- `2026-04-23 22:27:04.987`: WMS logged `扫码数量自动确认执行结果`, showing the auto-confirm path also ran.
- `2026-04-23 22:27:05.039`: The same abnormal detail received a `system` `FETCH_QTY_CONFIRMATION`.
- `2026-04-23 22:27:05.051`: The detail state had already been pushed to `fetchQty=2`.
- `2026-04-23 22:27:05.122`: Put confirmation started to fail with `invalidPutQuantity`.
- `2026-04-23 22:27:08.837`: WMS continued to emit `planQty less then 0 ignored`, showing the quantity state had already diverged.
- `2026-04-23 22:36:18` to `22:38:19`: RMS still showed the robot at `STAYING_STATION + BOX_ARRIVED`.
- `2026-04-23 22:43:35.849`: When the task was removed, only detail `60434397` still had `isDeliverBack=false`.

### WS33 / robot `1553942` / box `A000367007` / detail `60434947`

- `2026-04-23 22:28:53.976`: RMS/Athena logged `BOX_ARRIVED` for station `33`.
- `2026-04-23 22:28:54.071`: Beetle received the arrived callback and created station business operations.
- `2026-04-23 22:28:54.388`: WMS created the abnormal detail with `planQty=1`. The whole box task had `totalQty=8`, but the abnormal detail itself was planned as one unit.
- `2026-04-23 22:29:08.278`: The same abnormal detail entered `FetchSkuScanOperationEventListener` with operator `system`.
- `2026-04-23 22:29:08.287`: The same abnormal detail entered `FetchSkuScanOperationEventListener` again, still with operator `system`.
- `2026-04-23 22:29:08.330`: The same detail also received repeated system-side qty confirmation.
- `2026-04-23 22:29:08.434`: Put confirmation failed with `invalidPutQuantity`.
- `2026-04-23 22:29:10.825`: WMS logged `planQty less then 0 ignored`, showing the detail quantity state had already diverged.
- `2026-04-23 22:35:24.220`: The residual map for the task kept only detail `60434947`.
- `2026-04-23 22:35:19` to `22:38:19`: RMS still showed the robot at `STAYING_STATION + BOX_ARRIVED`.
- `2026-04-23 22:43:39.639`: When the task was removed, only detail `60434947` still had `isDeliverBack=false`.

## Break Point

The break point is inside WMS station picking quantity convergence, not in RMS dispatch or robot motion.

More precisely:

1. RMS delivered both boxes to the correct stations.
2. WMS received `BOX_ARRIVED` and created station picking work normally.
3. The abnormal details were processed more than once on the fetch-confirm path.
4. This made the detail quantity state diverge to `planQty=1, fetchQty=2, putQty=0`.
5. The put-confirm branch then rejected the detail with `invalidPutQuantity`.
6. Because one detail never finished `deliver-back`, the full box never converged to a leave-station state.
7. RMS therefore stayed at `BOX_ARRIVED / STAYING_STATION`.

## Code Pattern

Relevant WMS code pattern:

- `PickingFlow.groovy`
  - The `FETCH_SKU_COUNT_DONE` path calls `taskManagerService.addFetchedCount(...)`.
  - The put-confirm path checks:
    - `putQty < 1` -> reject
    - `putQty != taskDetail.fetchedNotPutQty()` -> throw `invalidPutQuantity`

- `TaskManagerServiceImpl.addFetchedCount(...)`
  - This path accumulates the detail fetch quantity through `addPickingTaskDetailFetchQtyAndLackQty(...)`.
  - If the same logical confirmation is consumed twice, `fetchQty` can be incremented twice.

- `PickingTaskDetail.fetchedNotPutQty()`
  - Defined as `fetchQty - putQty`.
  - Once `fetchQty` is duplicated, the put-confirm path expects more put quantity than the operator actually intends to confirm.

- Listener layer
  - `FetchSkuScanOperationEventListener`
  - `FetchSkuCountOperationEventListener`
  - The case evidence suggests these paths lacked strong idempotency protection for the same logical detail confirmation.

## Root Cause

Root cause belongs to WMS station picking quantity handling.

The decisive issue is not that RMS failed to send the robot away, and not that the user explicitly hung up the task. The actual failure pattern is:

1. A normal frontend operation occurred for the arrived box.
2. The same abnormal detail was then processed again by a `system` auto-confirm or repeated backend consume path.
3. This duplicated the fetch-side quantity update for a detail whose planned quantity was only `1`.
4. The detail state diverged to `planQty=1, fetchQty=2, putQty=0`.
5. Put confirmation then failed by design with `invalidPutQuantity`.
6. The detail could not complete `deliver-back`, so the box remained in operation and RMS kept the robot at the station.

This case should therefore be classified as:

- not a pure customer misoperation case
- not a hang-up case
- not an RMS robot execution root cause
- a WMS duplicate-confirm / missing-idempotency case on station picking detail quantity flow

## Recovery

Before recovery, verify:

- RMS has no hidden motion problem and the robot is really waiting at `BOX_ARRIVED`.
- WMS has only one residual detail blocking `deliver-back`.
- The box contents and station physical status are safe.

Then recover by:

1. correcting or cleaning the abnormal residual detail state in WMS
2. making the box task converge to completed / deliver-back
3. re-triggering the correct leave-station / return flow instead of only doing RMS `RESET`

Avoid using repeated `RESET` as the main recovery, because it does not fix the WMS quantity divergence.

## Long-Term Fix

Recommended WMS code fixes:

1. Add idempotency protection on the fetch-confirm path.
   - Guard repeated consume for the same logical detail confirm.
   - Prefer a DB conditional update or version-based compare-and-set, not only in-memory protection.

2. Add a dedupe key for station picking confirm events.
   - Candidate key: `detailId + operationType + operationCode`
   - Alternative key: `detailId + requestId`
   - Only one logical fetch confirmation should be allowed to update the same detail quantity.

3. Make frontend qty confirmation and auto qty confirmation mutually exclusive.
   - If `skipQtyConfirm=true` auto-confirm is used, do not let a second path write the same fetch quantity again.
   - If frontend confirmation has already been accepted, suppress the auto-confirm branch for that detail.

4. Keep `invalidPutQuantity` validation, but improve earlier diagnostics.
   - The put validation itself is correct because it exposes the broken quantity state.
   - Add clearer logs when a detail is about to be fetch-confirmed again after the first successful update.

## Ownership Decision

This case belongs to WMS, not RMS.

RMS correctly delivered the boxes to the stations and then waited because WMS business convergence never produced a valid leave-station continuation.

## Future Recognition Rule

When all these signals appear together, suspect this exact WMS duplicate-confirm pattern:

- RMS shows `BOX_ARRIVED` and the robot keeps waiting at the station.
- WMS has one residual detail with `isDeliverBack=false`.
- The abnormal detail started with `planQty=1`.
- Later logs show the same detail at `fetchQty=2`.
- Put confirmation fails with `invalidPutQuantity`.
- The logs show one normal frontend confirmation followed by `system` auto-confirm, or repeated `system` fetch events for the same detail.
- There is no evidence of `hangUpStatus=1`.

Investigation shortcut:

1. Confirm the RMS side really reached `BOX_ARRIVED`.
2. Find the single residual WMS detail that stayed `isDeliverBack=false`.
3. Check whether its original `planQty` was `1`.
4. Search for duplicate `FETCH_SKU_SCAN_DONE` / `FETCH_SKU_COUNT_DONE` handling or `system` operator events.
5. Check whether put-confirm fails with `invalidPutQuantity`.
6. Treat the issue as WMS quantity convergence first, not as an RMS movement failure.

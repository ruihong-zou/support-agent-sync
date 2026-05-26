# Case: IE Clipper 10号工作站上架退出提示有未完成任务

## Project And Symptom

- Project: IE Clipper
- Issue: 10号工作站上架退出报错，提示有未完成任务。
- Station: `10`
- Shelf: `A000362`
- Robot task: `12509506`
- Station type: `MultitaskReplenish`
- Current memory symptom: WMS station memory `unfinishedRobotTasks` still has task `12509506`, shelf `A000362`, `taskType=DELIVER_SHELF_TO_STATION`, `taskState=EXECUTING`, `shelfState=GO_RETURN`.
- Current RMS/DB symptom: RMS and WMS DB no longer show an active task for the same task or shelf.

## Expected Flow

For multitask replenishment:

1. WMS dispatches `DELIVER_SHELF_TO_STATION` to RMS.
2. WMS puts the robot task into station memory `unfinishedRobotTasks`.
3. RMS sends callbacks such as `GO_FETCHING`, `SHELF_FETCHED`, `GO_DELIVERING`, `SHELF_ARRIVED`.
4. When WMS stops putaway or returns all shelves, WMS confirms `CANCEL` or `GO_RETURN` with RMS.
5. When the task is canceled, completed, or no longer exists in RMS, WMS station memory must converge by removing the task from `unfinishedRobotTasks`.
6. Station logout checks memory. If `unfinishedRobotTasks` is non-empty, logout is blocked with the unfinished-task message.

## Evidence Timeline

Use log server time. In this case, the station memory millisecond timestamp was in UTC milliseconds, while log text was in server local time. Convert carefully before deciding which log hour to pull.

- `2026-04-18 15:48:23.384`: WMS `robotTaskFacede.assign()` returned success with `taskId=12509506`.
- `2026-04-18 15:48:23.385`: WMS logged that it put task `12509506` into unfinished robot tasks.
- `2026-04-18 15:55:14.051`: 10号站 frontend log showed user `FAlhassan` clicked `Done`.
- `2026-04-18 15:55:14.084`: WMS `/returnAllShelf?stationId=10` canceled task `12509506` successfully. RMS returned `code=0 Success`.
- `2026-04-18 15:55:14.080-15:55:14.087`: At nearly the same time, RMS/Athena produced and WMS received `SHELF_ARRIVED` for task `12509506`, shelf `A000362`.
- `2026-04-18 15:55:14.139`: WMS processed the arrived shelf and sent `GO_RETURN` for the same task.
- `2026-04-18 15:55:15-15:55:19`: Repeated station `Stop Putaway`/`returnAllShelf` attempts received RMS `2144 Cancel repeatedly`; WMS marked the task `GO_RETURN`.
- `2026-04-18 15:58:29.126`: RMS/Athena published final callback `taskStatus=CANCELED`.
- `2026-04-18 15:58:29.135`: WMS received `CANCELED + SHELF_ARRIVED` for the same task and still logged `shelfArrivedDispatch`.
- `2026-04-18 16:04+`: Later WMS cancel attempts received RMS `2021 Robot task not exists`; WMS only marked the residual task as `GO_RETURN`.

## Break Point

The break point is in WMS station callback and cleanup convergence, not in RMS manual operation.

RMS did not appear to be manually canceled by an RMS operator. The cancel was triggered by WMS station operation:

`frontend Done / Stop Putaway -> WMS returnAllShelf -> WMS calls RMS confirm(CANCEL/GO_RETURN)`.

The decisive break is a race:

1. WMS successfully canceled or began canceling task `12509506`.
2. The shelf arrived callback for the same task was processed almost immediately afterward.
3. The WMS callback branch treated `SHELF_ARRIVED` as an arrived shelf dispatch and reintroduced or kept the task in station memory.
4. RMS eventually sent `CANCELED`, but WMS did not use that final state to remove the task from `unfinishedRobotTasks`.
5. Later, when RMS returned `2021 task not exists`, WMS treated it as cancel failure and only marked `GO_RETURN`, so the residual memory entry continued to block logout.

## Code Pattern

Relevant WMS code pattern:

- `RobotTaskCallbackFacadeImpl.callback`
  - For `TaskPhase.SHELF_ARRIVED`, the code checks `taskType=DELIVER_SHELF_TO_STATION` and `taskStatus != COMPLETED`, then calls `shelfDispatchService.shelfArrivedDispatch(...)`.
  - Because `CANCELED != COMPLETED`, a `CANCELED + SHELF_ARRIVED` callback can still enter the arrived-shelf branch.
  - There is no early cleanup branch for `taskStatus=CANCELED` in this path.

- `MultitaskReplenishServiceImpl.cancelOrReturnRobotTask`
  - On RMS `result == 0`, WMS removes the task from unfinished tasks.
  - On RMS `2021 Robot task not exists`, WMS goes to the generic failure branch, sets `requestId=null`, marks `shelfState=GO_RETURN`, and does not remove the unfinished task.

- `MultitaskReplenishController.logout`
  - Logout checks whether `station.getUnfinishedRobotTasks()` is non-empty.
  - It does not ignore residual `GO_RETURN` entries for type `1` multitask replenishment stations.

## Root Cause

WMS has a callback cleanup gap during the race between stop-putaway cancel and shelf-arrived callback.

When a shelf is arriving at the station and the operator stops putaway at nearly the same moment, RMS can accept cancellation while also sending `SHELF_ARRIVED` and then final `CANCELED` callbacks. In this case, WMS handled `CANCELED + SHELF_ARRIVED` as shelf-arrived dispatch instead of cleanup, leaving `12509506/A000362` in `unfinishedRobotTasks`. Later cancel retries received `2021 Robot task not exists`, but WMS still did not remove the memory entry, so workstation logout continued to report unfinished tasks.

## Recovery

Before manual recovery, verify:

- RMS has no active task for `taskId=12509506`.
- WMS DB has no non-completed/non-canceled robot task for shelf `A000362` or task `12509506`.
- The physical shelf/robot state is safe and the shelf is not actually bound to station execution.

Then clear the station memory residue for station `10`, task `12509506` from `unfinishedRobotTasks`, or use the approved workstation memory cleanup tool if available.

## Long-Term Fix

Recommended WMS code fixes:

1. In `RobotTaskCallbackFacadeImpl.callback`, handle `taskStatus=CANCELED` before the `SHELF_ARRIVED` dispatch branch. For multitask replenishment, remove the task from `unfinishedRobotTasks` and avoid re-adding or dispatching it as an arrived shelf.
2. In the `SHELF_ARRIVED` condition, exclude both `COMPLETED` and `CANCELED` when deciding whether to call `shelfArrivedDispatch`.
3. In `cancelOrReturnRobotTask`, treat RMS `2021 task not exists` as a converged state when local DB/RMS checks show no active task, and remove the stale unfinished task instead of marking only `GO_RETURN`.
4. In logout/unfinish count logic for type `1` multitask replenishment station, consider filtering stale `GO_RETURN` entries or validating them against RMS/DB before blocking logout.

## Future Recognition Rule

When all these signals appear together, suspect this exact race/cleanup-gap pattern:

- Workstation logout says there are unfinished tasks.
- WMS memory has `unfinishedRobotTasks` with `shelfState=GO_RETURN`.
- Current RMS says task does not exist, or WMS cancel attempts return `2021 Robot task not exists`.
- The original window shows user `Done` or `Stop Putaway`, `returnAllShelf`, or cancel success around the same seconds as `SHELF_ARRIVED`.
- RMS later sends `CANCELED`, but WMS station memory still retains the task.

Investigation shortcut:

1. Convert station memory `createTime` to the log server timezone.
2. Search WMS station logs for `taskId`, `shelfCode`, `returnAllShelf`, `Done`, `Stop Putaway`, `SHELF_ARRIVED`, `CANCELED`, `GO_RETURN`.
3. Search RMS/Athena logs for the same task and compare cancel, arrived, and canceled callback order.
4. Check `RobotTaskCallbackFacadeImpl` and `cancelOrReturnRobotTask` branch behavior before assigning responsibility to RMS.


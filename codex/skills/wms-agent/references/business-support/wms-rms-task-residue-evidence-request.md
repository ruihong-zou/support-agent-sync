# WMS/RMS Task Residue Evidence Request

Use this when WMS station memory shows an unfinished robot task, but current RMS/DB evidence no longer shows an active task. The goal is to avoid guessing why the old task was not cleared and to ask the user for the smallest useful evidence package, centered on the exact time window.

## When Current Evidence Is Enough

Current evidence can support a limited conclusion when it shows:

- WMS station memory still has `unfinishedRobotTasks` for `task_id`, `shelf_code`, and `station_id`.
- RMS current state has no active task for the same `task_id`.
- WMS DB has no non-completed/non-canceled robot task for the same shelf or task.
- WMS logs show a later cleanup attempt such as `Robot task not exists` or cancel failure, but do not cover the original creation/callback time.

Conclusion wording:

```text
The current evidence proves a WMS station-memory residue, but it does not prove why the task first became residual. The original break point needs logs around the task creation/callback time.
```

## Derive The Pull Window

Prefer deriving the pull window from the task's own timestamp instead of the report time.

Use these anchors in priority order:

1. `unfinishedRobotTasks.<taskId>.createTime` from station memory.
2. First WMS log line for `taskId` or `shelf_code`.
3. RMS task create time from RMS SQL or task detail.
4. User-reported incident time only when no object timestamp exists.

Request a tight window first:

```text
T-5 minutes to T+15 minutes around the task create time.
```

If there may have been retry, restart, or delayed callback, request:

```text
T-30 minutes to T+30 minutes, plus service restart time if any.
```

## Ask For Evidence In This Order

Ask only for the next useful packet, not everything blindly.

1. WMS station logs for the derived window:
   - `apollo-station` logs around `taskId`, `shelf_code`, `station_id`.
   - Search keywords: `taskId`, `shelf_code`, `RobotTaskCallbackFacadeImpl`, `submit task`, `addSubmitTasks`, `removeUnfinishedRobotTask`, `returnAllShelf`, `logout`.
2. RMS task lifecycle logs for the same window:
   - task creation, allocation, execution, completion, cancel, and callback send result.
   - Search keywords: `taskId`, `robotTaskId`, `warehouseJobId`, `robotId`, `shelfCode`, callback URL or callback response.
3. DB state:
   - WMS robot task table by `task_id` and `shelf_code`.
   - RMS task/job tables by `task_id` or mapped RMS job id.
   - Station/work/task business tables if WMS business state may still be working.
4. Code/version evidence only after logs or DB narrow the layer:
   - WMS station callback handler, station memory holder, cancel/return shelf service, logout validation.
   - RMS callback sender and task status convergence code.

## What Each Packet Proves

- WMS station memory proves what WMS currently believes.
- WMS station logs prove whether WMS received and processed the RMS callback.
- RMS logs prove whether RMS created, completed, canceled, or deleted the task and whether it sent a callback.
- DB proves whether durable task/business state converged.
- Source code explains the branch only after evidence identifies which branch ran.

## Root Cause Language By Evidence

Use precise language based on the evidence level.

If the original window is missing:

```text
Current evidence can confirm WMS memory residue, but cannot confirm whether the original cause was missing RMS callback, WMS callback handling failure, restart/cache recovery residue, or a cleanup branch defect. Please pull the logs around <time window> for task <taskId>.
```

If RMS sent callback and WMS did not receive it:

```text
The original break point is callback delivery from RMS to WMS. RMS completed/canceled the task, but WMS station did not receive the callback, so the station memory entry was not removed.
```

If WMS received callback but did not remove the memory entry:

```text
The original break point is WMS callback handling. WMS received the RMS callback, but the callback branch did not execute `removeUnfinishedRobotTask`, so the station memory entry remained.
```

If only later cancel shows `task not exists`:

```text
The later recovery path has a cleanup defect. RMS reported that the task no longer exists, but WMS treated it as cancel failure and only marked the task `GO_RETURN` without removing it from `unfinishedRobotTasks`.
```

If stop putaway overlaps with shelf arrival/cancel callback:

```text
The original break point is a WMS callback cleanup race. The operator stopped putaway while the shelf was arriving. RMS accepted the cancel/return instruction and later sent a `CANCELED` callback, but WMS handled `SHELF_ARRIVED` or `CANCELED + SHELF_ARRIVED` as arrived-shelf dispatch instead of removing the task from `unfinishedRobotTasks`. Later RMS `task not exists` responses only exposed the residue.
```

Reference case:

- `case-ie-clipper-2026-04-18-station-unfinished-robot-task-residue.md`

## Copyable Request Template

```text
Current logs can only prove the WMS station-memory residue; they do not cover the original task lifecycle.

Please pull evidence for:
Project:
Station:
Task ID:
Shelf code:
Derived task create time:
Required time window:

WMS:
- apollo-station logs for the required window
- search keywords: taskId, shelf_code, stationId, RobotTaskCallbackFacadeImpl, submit task, returnAllShelf, logout
- WMS DB result for robot task/business task by task_id and shelf_code

RMS:
- RMS task lifecycle logs for the same window
- creation/allocation/execution/completion/cancel/callback send result
- RMS DB result for task/job by task_id or mapped robot task id

Code/version if available:
- WMS station version/source path
- RMS version/source path
- service restart time if WMS/RMS restarted near the window
```

# RMS Task Lifecycle Evidence Request

Use this when a case involves a WMS/RMS mismatch, robot task residue, missing callback, task not found, or task state convergence issue, and the current evidence is too late to prove the original break point.

## Principle

Do not infer the original RMS break point from a later "task not exists" or current no-task result. Current state can prove the task is gone now; it cannot prove whether the task was completed, canceled, deleted, failed callback delivery, or was never created unless the lifecycle window is available.

Always anchor the evidence request on time:

1. Use the task create time if available.
2. Otherwise use the first log line for the task id / shelf code / robot id.
3. Otherwise use the user's incident time.

Preferred pull window:

```text
T-5 minutes to T+15 minutes around the task create time.
```

Wider pull window when there are retries, restarts, delayed callbacks, or unclear timezone:

```text
T-30 minutes to T+30 minutes, plus WMS/RMS restart timestamps.
```

## Evidence To Request

Request this packet when current evidence is insufficient:

- RMS logs for the derived window:
  - task creation/generation
  - robot allocation
  - path/resource allocation
  - instruction dispatch
  - robot execution
  - task completion/cancel/deletion
  - callback send result to WMS
- RMS DB:
  - task/job rows by `task_id`, `warehouse_job_id`, `robot_job_id`, `exeTaskId`, or mapped id
  - robot id, shelf/container id, station id, final status, create/modify times
- WMS logs for the same window when callback/state convergence is involved:
  - callback receive logs
  - station memory update logs
  - cancel/return shelf logs
  - logout or unfinished-task validation logs
- WMS DB:
  - durable robot task/business task rows by task id, shelf/container, station, or business object
- Code/version only after logs/DB identify the suspect branch:
  - RMS callback sender/status convergence code
  - WMS callback receiver/station memory cleanup code
  - exact deployed version or source path

## Search Keywords

Use the objects available in the case:

```text
taskId / robotTaskId / exeTaskId
warehouseJobId / robotJobId
robotId
shelfCode / containerCode
stationId
callback
taskStatus / taskPhase
COMPLETED / CANCELED / EXECUTING
task not exists
```

## Evidence-Level Wording

If the original lifecycle logs are missing:

```text
The current evidence proves the task is not active now, but it does not prove why WMS/RMS state diverged originally. Please pull the lifecycle logs around <time window>; otherwise the root cause can only be stated as a state mismatch/residue, not the original break point.
```

If RMS completed/canceled and callback send failed:

```text
The RMS task lifecycle completed/canceled, but the callback delivery to WMS failed. The break point is RMS-to-WMS callback delivery.
```

If RMS sent callback successfully and WMS did not converge:

```text
RMS completed/canceled the task and sent the callback successfully. The break point is WMS callback handling or WMS station-memory cleanup.
```

If RMS never created the task:

```text
The break point is before RMS task execution: WMS/current upstream evidence references a task id that RMS never created in the lifecycle window.
```

## Copyable Request Template

```text
Current evidence is too late to prove the original task lifecycle. Please pull the following by time window:

Project:
Task / job id:
Robot id:
Shelf/container:
Station:
Derived time:
Required window:

RMS:
- lifecycle logs for creation, allocation, execution, completion/cancel/deletion, callback send result
- DB rows for task/job by all known ids

WMS:
- station/callback logs for the same window
- DB rows for robot task/business task by task id, shelf/container, station

Version/restart:
- RMS deployed version/source path
- WMS deployed version/source path
- WMS/RMS restart timestamps near the window
```

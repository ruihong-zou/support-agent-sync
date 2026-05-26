# Athena RMS Log Understanding And Troubleshooting Playbook

Use this reference when the user wants not only one RCA, but also a reusable understanding of how Athena-style RMS logs map to the real execution chain.

Goal:
- understand what each high-value log type proves
- know how to locate the real break point instead of just the visible symptom
- explain route anomalies, queue waits, obstacle handling, and callback issues more precisely

## 1. RMS troubleshooting mindset

Always think in this chain:

`business intent -> job allocation -> robot task creation -> exeTask creation -> path planning -> path dispatch -> robot callback -> state convergence or fallback handling`

If you skip this chain, it is easy to misread symptoms:
- a robot "has a task" does not mean it has a current executable path
- a weird cell in replay does not mean the destination was configured to that cell
- a blocked robot is often not the first failing object

## 2. Important identifier meanings

Athena logs often mix several task-like identifiers. Distinguish them carefully.

- `jId` or `jobId`
  Usually the robot job id in logs. Field users often call this the "robot task number".

- `taskId`
  Often the internal robot task id, for example `84439761`.

- `exeTaskId`
  The executable path segment object, for example `165153672`.

- `commCount` / `task_sequence_id`
  A robot/control instruction sequence number. It is often shown in control tables or screenshots as a task-like number, but it is not the same thing as RMS `taskId` or `exeTaskId`.
  One RMS exeTask may send multiple consecutive `commCount` / `task_sequence_id` values as rolling route windows.
  Completion is normally judged at the exeTask boundary, not after every intermediate control sequence.

- external business task ids
  The user may provide a warehouse task id, container task id, wave id, or upstream task id. These may not be the same as the log `jId`.

Support rule:
- when a user says "task id", do not assume it is the internal `taskId`
- first identify whether the number is a job id, robot task id, warehouse job id, or upstream business id
- when a user points to control `task_sequence_id`, align it with `commCount`, then confirm the surrounding `jobId`, RMS `taskId`, and `exeTaskId`

### Control sequence and complete logs

Do not require every `commCount` / `task_sequence_id` to have its own `complete` log before the next sequence is sent.

Normal pattern:
- one exeTask can be dispatched in several route windows
- each route window may use a new `commCount`
- the next window may start exactly from the previous window endpoint
- `handleCompletedExeTask` appears only after the robot received the last path, finished the path, and reported task completed

Abnormal pattern:
- the last path was sent and the robot physically completed it, but no later `handleCompletedExeTask` appears
- then investigate robot callback reception, task state convergence, and RMS persistence rather than blaming the intermediate control sequence itself

## 3. Which log lines prove what

### Allocation and job creation

Typical lines:
- `DefaultAlgoJobMatchDestOnlyResultApplyHandler`
- `DefaultAlgoJobMatchRobotOnlyResultApplyHandler`
- `DefaultJob - allocateRobot`
- `RTSRobot - addJob`

What they prove:
- a job was generated or allocated
- which robot got the job
- what the destination or charger or station was at allocation time

### Robot task and executable task creation

Typical lines:
- `RobotTaskFacadeImpl - assign`
- `RCSRobot - addTask`
- `RCSRobot - addExeTask`

What they prove:
- the robot really received a task body from RMS
- the RMS task object exists
- the executable movement task was created

If these lines are missing, do not jump directly to "robot did not receive the command". The chain may have broken earlier at allocation or task creation.

### Initial path planning

Typical lines:
- `AbstractRobotExeTaskPlanPathInNewInStrategy - firstPlan`
- `AbstractRobotExeTaskPlanPathInNewInStrategy - planPath`

What they prove:
- where the initial start cell was
- what the planned destination really was
- whether the first path existed or failed

Important interpretation:
- `PATH_NOT_CONNECTED` early in a charging or moving task does not always mean a permanent map defect
- it may mean a temporary routing state, lock, or local infeasibility that later re-plan can recover from

### Realtime re-planning

Typical lines:
- `AbstractRealtimeRePlanPathResultDealStrategy - planPath`
- `PathPlanningUtil - bridgeJointRoute`

What they prove:
- the planner is changing the route while the task is already executing
- the direct trigger is usually the `planReason`
- if a strange cell suddenly appears, this is often the first place that explains why

Very important rule:
- when the user asks "why did it go to this weird cell", the answer usually lives in the first `re-plan succeeded` line that introduces that cell
- repeated later `re-plan failed` lines only prove persistence, not the original trigger

### Path dispatch installation

Typical lines:
- `DefaultPathDispatchInitializer - initialize`
- `DefaultPathDispatcherInReceivedInHandler - handleReceivePath`

What they prove:
- RMS accepted the current route and installed it into the dispatch model
- a new waypoint sequence became active

### Actual instruction sending

Typical lines:
- `DispatchInstrSender - (a:SDI, ...)`

What they prove:
- RMS actually sent movement instructions
- the `wp` field is the next waypoint and next cell actually being sent
- this is one of the best lines for proving "did RMS dispatch or not"

When a user says the robot had a task but did not receive RMS commands:
- if `DispatchInstrSender` exists for that object and time, RMS did dispatch
- then the issue is elsewhere, such as replanning, waiting, or physical execution

### Runtime snapshot

Typical lines:
- `RobotInfoPrintPoller`
- `RCSRuntimeBootstrap`
- `RTSRuntimeBootstrap`

What they prove:
- current robot state
- current cell and next waypoint
- current task, exeTask, and job
- planner dispatch model details
- waiting robot ids, waiting cells, validators, disable area, and resource allocation state

These are the best lines for persistent-state questions like:
- why is the robot not moving
- which robot is it waiting for
- is it carrying a shelf or empty
- what cell is it occupying now

## 4. How to read key fields

### Position and route

- `pos=([1, x, y], cellCode, angle)`
  Current robot pose and current cell

- `wp=([x, y], nextCell, distance)`
  Next waypoint or next movement cell

- `path=LINESTRING (...)`
  Planned geometry. Very useful for seeing when the route shape changes.

### Current business objects

- `currTask`
  Internal robot task

- `currExeTask`
  Executable movement segment

- `currJob`
  Current job. Usually the most useful object to align with the user's "robot task number".

### Planner/dispatch model

- `pdm`
  Path dispatch model state

- `allocNodes`
  Cells already allocated to this path segment

- `wrIds`
  Waiting robot ids or robots affecting the segment

- `wCells`
  Waiting cells or conflicting cells

- `failedSeg`
  The segment and validator that blocked progress

- `disableArea`
  Internal blocked area geometry used by the planner

## 5. Plan reason interpretation

These meanings are support interpretations, not source-code definitions. Use them as evidence-guided heuristics.

- `FIND_BETTER_PATH`
  Planner found a preferable route and is updating it

- `MAPCELL_LOCK`
  A cell-level lock or occupancy state forced a route change

- `EXCEPTION_FOR_WAITROBOT`
  The route change is directly caused by a wait-robot dependency in front of the robot

- `EXCEPTION_FOR_NEXT_WAITROBOT`
  The dependency is on the next waiting relationship deeper in the chain, not just the robot's immediate next step

- `DETECTION_DEADLOCK`
  Planner believes there is a local deadlock pattern and is searching an escape route

- `DISPATCH_TIMEOUT`
  The current dispatch or local progress was too slow, so planner tries another route

- `WAIT_TIME_STEP_TOO_LONG`
  The robot stayed too long on the same waiting step or local position

- `THROUGH_DETOURS_CELL`
  The planner is trying or evaluating a detour corridor but still cannot get useful progress

Important interpretation:
- `obstacles:[]` does not prove the path is physically clear
- the problem may still be wait-robot relations, validators, disableArea, local reservation, or other internal planner constraints

## 6. How to answer "why did it route to this strange cell"

Use this exact method:

1. find the first normal route to the real destination
2. find the upper-layer or previous cell before the strange cell appears
3. find the first `re-plan succeeded` line that introduces the strange cell
4. capture the `planReason` on that line
5. confirm the next `DispatchInstrSender` points to the same strange cell
6. then treat later repeated failures as persistence, not the original root cause

Example pattern:
- upper layer cell such as `16751015`
- re-plan changes route to `143.324 108.461 -> 143.324 107.061`
- next dispatch points to `16751005`

Then the precise statement is:
- the lower cell was introduced by realtime re-planning
- the direct trigger was the `planReason` on that first route-change line

## 7. How to answer "robot had a task but looked idle"

Use this method:

1. check `currJob`, `currTask`, `currExeTask`
2. check whether the current job is a business task, charging task, or common task such as `GO_SOMEWHERE_TO_STAY`
3. check whether `DispatchInstrSender` exists in the same window
4. if the robot is empty, verify `mechanism=[load=false]`
5. if the current task is `GO_SOMEWHERE_TO_STAY`, do not describe it as a normal station queue task

This prevents a common support mistake:
- the field sees "robot with a task"
- but the log shows it is an obstacle-handling or charge-recovery task, not the expected business action

## 8. Cross-file investigation strategy

Athena incidents often cross file boundaries.

Typical pattern:
- one file contains task creation and first planning
- the next file contains repeated replans
- the next file contains cancel, obstacle handling, or recovery

So the investigation should usually be:
- `creation file`
- `degradation file`
- `cancel or recovery file`

Do not conclude too early from only one file if the object keeps appearing across adjacent files.

## 9. Writing a precise support conclusion

Prefer this structure:
- what object really had the original problem
- what line first introduced the abnormal route or state
- which `planReason` or validator directly triggered it
- whether the final visible symptom was upstream cause or downstream fallout

Good example:
- the visible symptom was an empty robot blocking a workstation
- the actual break point was earlier: its charging task was dynamically re-planned from the upper corridor into the lower waiting corridor because of `DISPATCH_TIMEOUT`
- a second charging robot was then forced into the same lower corridor because of `EXCEPTION_FOR_WAITROBOT`

This style is more useful than vague statements like:
- path planning abnormal
- system routed incorrectly
- the robot got stuck for unknown reason

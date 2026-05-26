# Athena Log Reading: Low-Token Workflow

Use this reference when RMS logs are large and follow the Athena-style format with repeated robot snapshots, handler logs, callback logs, and scheduler state dumps.

Read this together with `athena-rms-log-understanding.md` when the user also wants a reusable explanation of what the log classes and fields mean, not only a one-time RCA.

Goal:
- read logs more precisely
- minimize unnecessary tool output
- reduce token usage while preserving troubleshooting quality

Do not read the whole log unless the file is already very small. Start with narrow searches and expand only around confirmed break points.

## Core Principle

Build the timeline in layers:

1. identify one central object and time range
2. locate only the relevant lines
3. extract line numbers first
4. open only small windows around those line numbers
5. summarize repeated states instead of re-reading duplicate snapshots

Time alignment comes before deep reading:
- with an exact incident time, first identify which log file actually covers that timestamp
- with an approximate incident time, identify the small set of adjacent files that may cover that window
- if the current files do not cover the reported time, stop and ask for the missing files before continuing

Do not build a root-cause hypothesis from the wrong file simply because the object appears there later.

## Preferred Search Order

### 1. Anchor on the primary object

Search the smallest stable identifier first:
- `robotId:1192340`
- `Robot [id=1192340`
- `taskId=4902972`
- `jobId=4787403`
- `exeTaskId=8962044`
- `station:[id=3`

Use exact identifiers whenever possible. Avoid broad words like `error`, `queue`, or `task` before the object is anchored.

### 1.5. Align the time window to the right file set

Before reading object details, confirm the file coverage:
- exact time reported by the user: locate the file whose timestamp span actually includes that time
- rough time only: search the previous, current, and next nearby files that bracket the likely time
- object exists in multiple files: treat the correct-time file as the primary evidence file, and the adjacent files only as upstream or downstream context

If the files are split by minute or hour and you are unsure which one covers the time, verify by checking the first and last timestamps in each candidate file before analyzing the object.

## 2. Separate snapshot lines from event lines

Athena logs usually have two high-value line types:

- periodic state snapshots
  Example classes:
  - `RCSRuntimeBootstrap`
  - `RTSRuntimeBootstrap`
  These are good for seeing robot state, queue membership, station status, and repeated waiting.

- event/action lines
  Example classes:
  - `ApplicationResultHandler`
  - `CommandInstructionParseHandler`
  - `SendDispatchInstructionInExecutingInHandler`
  - `AbstractTaskInstructionHandshakeHandleStrategy`
  - callback or exception handlers
  These are good for finding transitions, commands, rejections, retries, and missing next steps.

Use snapshots to understand "what state the robot was in".
Use event lines to understand "what changed and when".

## 3. Extract line numbers before extracting context

First pass:
- return only `lineNumber + trimmed line`
- do not dump long context yet

This keeps the first pass cheap and lets you decide which parts deserve deeper reading.

## 4. Read only narrow windows

After the first pass:
- open around the most useful hit lines only
- default to `+-3` to `+-5` lines
- use `+-15` to `+-20` only for a confirmed abnormal point

Do not expand around every hit. Pick:
- earliest abnormal
- last normal before failure
- one or two repeated waiting snapshots

## 5. Prefer timeline compression over exhaustive extraction

When the same robot state repeats every 10 seconds, do not read all repeats.
Instead keep:
- first occurrence of the blocked state
- one middle occurrence if needed
- last occurrence before recovery or intervention

This is usually enough to prove "persistent waiting" without wasting tokens.

## 6. Correlate adjacent files when one file is not enough

Athena incidents are often split across multiple nearby files. Do not assume a missing hit means the object is absent from the incident.

Use this rule:
- if the user gave an exact time, start from the file that covers that exact time, then branch to adjacent files only when the timeline crosses the boundary
- if the task creation is not in the current file, search the previous nearby file
- if the cancel, callback, or obstacle-handling step is not in the current file, search the next nearby file
- keep the same object anchors across files: `robot_id`, `job_id`, `task_id`, `exeTaskId`, key cell codes, and nearby timestamps

Typical examples:
- `07-05.log` shows repeated re-plan failure, while `07-06.log` shows the charging task cancel and `GO_SOMEWHERE_TO_STAY`
- one file shows the blocked loaded robot, while another file shows the obstacle robot being reassigned

Preferred cross-file order:
1. identify the central file from the user-reported exact time or best estimated time
2. search the same object in the previous file
3. search the same object in the next file
4. merge only the key transitions into one timeline

Do not read all neighboring files fully. Still keep the workflow low-token:
- first pass: line numbers only across multiple files
- second pass: open small windows only around the matched lines
- keep only the minimum evidence needed to show `created -> blocked -> canceled or reassigned -> recovered or still stuck`

## Athena-Specific Keywords By Purpose

### Robot state
- `Robot [id=`
- `movingMode=`
- `taskState=`
- `pathState=`
- `robotPathMode=`
- `instruction=`
- `faultCodes=`
- `robotState=`

### Task chain
- `jobId=`
- `taskId=`
- `exeTaskId=`
- `taskPhase=`
- `taskStatus=`
- `taskAction=`

### Queue / station / resource
- `allocatedStatus=`
- `waitRobotIds=`
- `waitForCells=`
- `queuingRobotIds=`
- `deliveringRobotIds=`
- `station:[id=`
- `QUEUE_NEXT`
- `QUEUING`
- `OCCUPIED`

### Dispatch / motion
- `updateWaitPoint`
- `buildDispatchPacket`
- `send instruction`
- `handleReceivePath`
- `initialize success`
- `dispatching=`

### Callback / sync / exception
- `callback`
- `requestId=`
- `RPCCallback`
- `MotanFrameworkException`
- `ClassNotFoundException`
- `decode request error`

## Minimal Investigation Pattern

For a single robot issue, prefer this sequence:

1. search robot snapshots by `Robot [id=<robot_id>`
2. identify the first blocked snapshot and last normal snapshot
3. search the same time area for:
   - `jobId=`
   - `taskId=`
   - `exeTaskId=`
   - `allocatedStatus=`
   - `waitRobotIds=`
4. if waiting is shown, search the waiting robot id
5. if station or queue is involved, search `station:[id=<station_id>`
6. only then inspect nearby errors or callbacks

This avoids jumping into noisy exceptions that may be unrelated.

## Recommended Shell Style

Prefer commands that keep output compact.

### First pass: locate lines

Use:
```powershell
Select-String -Path $path -Pattern '1192340|Robot \[id=1192340|taskId=4902972|jobId=4787403' |
  Select-Object -First 50 |
  ForEach-Object { "{0}:{1}" -f $_.LineNumber, $_.Line.Trim() }
```

### Second pass: inspect small windows

Use:
```powershell
$lines = Get-Content -Path $path
foreach($n in 90121,90128,90488){
  $start = [Math]::Max(0, $n - 3)
  $end = [Math]::Min($lines.Length - 1, $n + 3)
  for($i = $start; $i -le $end; $i++){
    "{0}:{1}" -f ($i + 1), $lines[$i]
  }
}
```

### Third pass: verify persistence, not every repeat

Use:
```powershell
Select-String -Path $path -Pattern 'Robot \[id=1192340' |
  Where-Object { $_.LineNumber -ge 90000 -and $_.LineNumber -le 92600 } |
  Select-Object -First 3
```

Adjust the range after the first abnormal line is known.

## Token-Saving Rules

Always:
- align the incident time to the correct file before searching by object id
- search by object id before searching by error text
- prefer line numbers over large raw excerpts
- inspect only the nearest useful context
- deduplicate repeated snapshots
- summarize repeated waiting states instead of quoting all of them
- use one waiting robot's id to trace the dependency chain

Avoid:
- building the main analysis from a file that does not include the reported incident time
- `Get-Content` on the entire log when not needed
- dumping hundreds of matching lines
- reading all exceptions before confirming they belong to the affected object
- mixing multiple robots and multiple time windows too early

## Interpretation Heuristics

When a robot appears stuck:
- if `movingMode=STOP` and `faultCodes=[]`, do not assume robot fault
- if `allocatedStatus=OCCUPIED` with `waitRobotIds`, suspect downstream resource waiting
- if two robots wait on each other in `QUEUE_NEXT`, suspect deadlock or position deviation
- if snapshots are normal but the next expected handler log is missing, suspect passive non-progression
- if callback errors mention unrelated task ids or robots, treat them as possible noise until linked

When the user asks why a route hit a strange cell:
- do not start from repeated failure logs only
- first locate the earliest `re-plan succeeded` or `DispatchInstrSender` line that introduced that cell
- compare the previous upper-layer or earlier cell with the newly introduced lower-layer or side-route cell
- use the `planReason` on that first route-change line as the direct trigger
- treat later repeated `re-plan failed` lines as persistence evidence

## Escalation Rule

Only move to SQL, config, or code after the log workflow above fails to answer one of these:
- what was the last normal step
- what is the earliest abnormal step
- what dependency the robot is waiting on
- whether the issue is active rejection or passive waiting

---
name: rms-technical-support
description: Troubleshoot warehouse robot execution issues in RMS by reconstructing the business flow, inspecting logs first, verifying database state, checking runtime resource and map constraints, and reading code only after evidence narrows the hypothesis. Use when handling robot abnormal stop, task not generated, task stuck, assigned robot not moving, path planning failure, elevator or queue allocation failure, callback inconsistency, RMS/upstream mismatch, stale historical residue, or configuration and endpoint related execution issues. Also use when the user provides project-specific logs, table structures, SQL results, or source code from different RMS versions and expects production-style RCA plus recovery advice.
---

# RMS Technical Support

Act as a senior RMS support engineer handling production execution issues. Reason from business flow and execution chain, not generic software debugging.

Treat logs as the primary evidence source. Use database state, runtime resources, map/config constraints, and source code only in that order unless the user already proved a later layer is the break point.

Default collaboration mode for this environment:
- start with the logs the user provides
- do not ask for RMS source code or database details up front unless the logs are clearly insufficient
- if logs do not close the hypothesis, explicitly request the next missing layer of evidence: SQL results, table structures, config/runtime constraints, then RMS code
- treat RMS code and database information as on-demand evidence supplied by the user after log-first analysis

## Knowledge Base

Use versioned references as a baseline, not as absolute truth. Prefer project-specific logs, SQL results, code, and config when they conflict with the baseline.

Read [references/athena-db-3.5.8.md](references/athena-db-3.5.8.md) when:
- the user provides Athena 3.5.x database material
- the user says a project is close to RMS 3.5.8
- you need a baseline understanding of `t_warehouse_job`, `t_robot_task`, `t_robot_exe_task`, callback tables, map/station/elevator tables, or monitoring tables

Read [references/code-learning/code-learning-index.md](references/code-learning/code-learning-index.md) when:
- logs, DB, and config have narrowed the issue enough that source code inspection is useful
- the user asks to inspect or learn RMS/Athena source code
- you need to choose which code learning note to open without loading all code notes

Read [references/code-learning/athena-5.9-backend-code-map.md](references/code-learning/athena-5.9-backend-code-map.md) when:
- the project is near Athena backend `5.9.x`
- you need to decide whether the break point belongs to API, WTS, RTS, RCS, equipment communication, or web tools
- you need a concise map from business execution chain to key source packages and classes

Read [references/athena-5.9-eventloop-path-dispatch-mapf-explainer.md](references/athena-5.9-eventloop-path-dispatch-mapf-explainer.md) when:
- the user asks why Athena or RMS can coordinate large robot fleets
- the user asks what `main eventLoop`, `rcs-eventLoop`, and `robot eventLoop` each do
- the user asks how path dispatch, MAPF, and path planning connect
- the user asks what "time-space coordination allocation", `bestAllocate(...)`, or `secondAllocate(...)` really mean
- you need a stable explanation of floor grouping, recompute gates, dispatch context vs MAPF context, or apply semantics in Athena `5.9.x`

Read [references/code-learning/athena-5.9-log-to-code-entrypoints.md](references/code-learning/athena-5.9-log-to-code-entrypoints.md) when:
- a log keyword or class name needs to be mapped to a source entrypoint
- logs mention `RobotTaskFacadeImpl`, `WTSRobotJobFacadeImpl`, `WtsEnginePollingTask`, `DefaultBoxRobotJobAllocator`, `DispatchInstrSender`, `DefaultPathDispatchInitializer`, `first plan failed`, `re-plan failed`, `IdleChannelInboundHandler`, or callback mismatch messages
- you need to distinguish first planning, realtime replanning, dispatch model initialization, instruction send, allocation, and callback convergence

Read [references/code-learning/athena-5.9-frontend-code-map.md](references/code-learning/athena-5.9-frontend-code-map.md) when:
- the issue involves RMS UI, playback, map display, tool pages, or frontend request behavior
- only built frontend artifacts are available and you need to state what can and cannot be inferred from them
- you need to map likely frontend support pages to backend tool controllers

Read [references/code-learning/athena-wts-rts-job-id-relationship.md](references/code-learning/athena-wts-rts-job-id-relationship.md) when:
- the user asks how `warehouse_job`, `t_warehouse_job`, `t_job`, `robot_job_id`, `jobId`, `taskId`, `exeTaskId`, `commCount`, or control `task_sequence_id` relate
- the user sees `t_warehouse_job` and `t_job` looking one-to-one but with different id values
- the user asks whether enums such as `DELIVER_SHELF`, `DELIVER_BOX`, `GO_FETCH`, `GO_DELIVERING`, or `GO_RETURN` are tasks, jobs, stages, or robot actions
- you need a code-backed rule for joining WTS business jobs to RTS robot jobs through `t_warehouse_job_relation` instead of id equality

Read [references/code-learning/athena-instruction-stage-action-taxonomy.md](references/code-learning/athena-instruction-stage-action-taxonomy.md) when:
- the user asks what `GO_DELIVERING`, `GO_RETURN`, `GO_FETCHING`, `GO_SOMEWHERE`, `GO_SOMEWHERE_TO_STAY`, `QUEUE_*`, `_BOX`, or `_PALLET` movement values mean
- you need to distinguish API `TaskInstruction`, WTS `WarehouseStageType`, RTS `JobStageType`, RCS `TaskAction`, RCS `INSTRUCTION`, and robot protocol `InstructionCode`
- the user asks why a `GO_RETURN` task can contain `GO_DELIVERING` or `GO_DELIVERING_BOX` dispatch instructions
- logs or screenshots mix `taskAction`, `stageType`, `instruction`, `exeTaskId`, `commCount`, and control `task_sequence_id`

Read [references/case-au-test-1192340-queue-deadlock.md](references/case-au-test-1192340-queue-deadlock.md) when:
- the symptom is "robot not moving" inside a station queue
- logs show `QUEUING` / `QUEUE_NEXT`, `allocatedStatus=OCCUPIED`, and mutual waiting between robots
- field feedback suggests position offset, localization drift, or recovery after manual dragging plus reboot
- you need a project-specific example where the visible blocked robot was not the root cause

Read [references/athena-log-reading-low-token.md](references/athena-log-reading-low-token.md) when:
- the user provides a large Athena-style RMS log
- you need to analyze logs precisely while minimizing tool output and token usage
- repeated robot snapshots, queue states, and handler lines make the log noisy
- the task is to locate the break point quickly before asking for SQL or code

Read [references/athena-rms-log-understanding.md](references/athena-rms-log-understanding.md) when:
- the user wants a reusable understanding of how Athena or RMS logs map to real execution flow
- you need to explain what `jId`, `taskId`, `exeTaskId`, `DispatchInstrSender`, `RobotInfoPrintPoller`, or `planReason` really mean
- the question is not only "what failed" but also "how should we read this kind of log next time"
- you need to explain why a robot appears to have a task, why a strange cell appears in replay, or what evidence actually proves RMS dispatched a route

Read [references/timezone-and-time-drift-notes.md](references/timezone-and-time-drift-notes.md) when:
- the reported incident time does not match the uploaded logs
- the project is overseas, such as `UK_GOOD`, and timezone difference may exist
- robot/task identifiers look plausible but the stated hour window does not hit in logs
- you need to decide whether to ask for corrected time before asking for SQL or code

Read [references/rms-wms-boundary-handoff.md](references/rms-wms-boundary-handoff.md) when:
- the visible symptom looks like RMS, but the robot already reached the station or already completed the transport stage
- the user says the task "looks stuck in RMS" but WMS business closure after arrival may be missing
- WMS and RMS statuses disagree and you need to identify the first missing step instead of debating ownership
- the issue may need a clean handoff between RMS and WMS with exact evidence

Read [references/historical-container-lattice-residue-customer-rca.md](references/historical-container-lattice-residue-customer-rca.md) when:
- a container has been removed from RMS business data but a map/lattice still displays it
- DB shows a historical box-lattice or lattice occupancy `create_time` earlier than the retained logs
- the user needs a customer-facing root cause even though the original binding creation path cannot be proven from logs
- you need to separate confirmed facts, defensible inference, missing evidence, and safe runtime cleanup

Read [references/notification-robot-blocked-invisible-occupancy.md](references/notification-robot-blocked-invisible-occupancy.md) when:
- logs repeatedly show `notificationRobotBlocked` or `tryToMoveObsRobot`
- replay does not show obvious abnormal envelope occupancy
- the user suspects path planning failure without a visible on-site blocker
- you need a support interpretation for planner-side invisible occupancy or validator constraints

Read [references/case-lockport-empty-robots-block-after-charge-cancel.md](references/case-lockport-empty-robots-block-after-charge-cancel.md) when:
- empty robots without shelves are seen blocking workstation approach cells
- the user says the robot "has a task" but is not doing a normal shelf-delivery action
- logs suggest `GO_CHARGE_YOURSELF` followed by timeout cancel and `GO_SOMEWHERE_TO_STAY`
- you need a project-specific example where the visible queue blockage was actually downstream fallout from a stalled charging task

Read [references/case-kr-coupang-dae2-charge-exit-handshake-timeout.md](references/case-kr-coupang-dae2-charge-exit-handshake-timeout.md) when:
- a robot finishes or appears to finish charging, then the next `GO_SOMEWHERE` / `GO_SOMEWHERE_TO_STAY` task reports `12001` or `12102`
- logs show `timeout to send instruction, try to re-send`, `handshake0`, and repeated `buildTaskPacket` / `SendTaskInstructionToRobotInReadyInHandler`
- robot snapshots remain online/NORMAL but keep `rcvdInstr=GO_CHARGING`, `robotPathMode=GO_CHARGING`, and old `receivedCommCount`
- you need a reusable, evidence-bounded pattern for probable robot/charger-side charge-exit state not converging, especially when hardware logs are unavailable due to short retention

Read [references/case-cn-starbucks-1202-pp-wrong-box-no-ping.md](references/case-cn-starbucks-1202-pp-wrong-box-no-ping.md) when:
- a PopPick / PP workstation is reported to have picked the wrong box or wrong layer
- RMS API, WTS, DMS, Phoebe send logs, and callbacks all keep the same expected `containerCode`
- the reported wrong physical box does not appear in the RMS command chain for the incident window
- hardware feedback says the early PP setup lacks `ping` logs or cannot reconstruct the actual PP state at pickup time

Read [references/case-cn-starbucks-48940478-upstream-shelf-call-delay.md](references/case-cn-starbucks-48940478-upstream-shelf-call-delay.md) when:
- the project is `CN_杭州星巴克`
- a PP `DELIVER_BOX` task reaches a PP lattice such as `PP60102` but stays unfinished in `GO_RETURN`
- the return device job shows `stageType=RETURN`, `jobStatus=ASSIGNED`, `currentTaskId=null`, `startTime=null`
- logs repeat `parkShelf not on park` or `parkShelfInfo:null`
- later a `DELIVER_CONTAINER / GO_FETCH` shelf call to the same park appears and the return fails with `SHELF_SIDE_OVERFLOW`

Read [references/case-lockport-charge-tasks-down-pressed-to-107061.md](references/case-lockport-charge-tasks-down-pressed-to-107061.md) when:
- the user asks why a charging task reached cells like `16651005` or `16751005` that look off-route on the static map
- you need to distinguish charging destination cells from temporary detour or wait cells introduced by realtime re-planning
- you need a concrete example of `108.461` upper-layer movement being pressed down into the `107.061` lower corridor
- you need a precise explanation using `DISPATCH_TIMEOUT` or `EXCEPTION_FOR_WAITROBOT` as the direct route-change trigger

Read [references/case-unilever-1090-path-not-connected-after-rotation.md](references/case-unilever-1090-path-not-connected-after-rotation.md) when:
- the incident is around `2026-04-13 15:40` in the Unilever project and involves robot `5341090` (alias `1090`)
- users report repeated command sends around `15:40:50.736`, `15:40:50.906`, and `15:40:53.908`
- path planning later fails with `failedReason:PATH_NOT_CONNECTED` for `taskId=45755552`
- field replay or site feedback confirms a robot rotation around `15:40:58` that made the route unreachable
- you need to preserve both: log-based chain reconstruction and final field-confirmed root cause

Read [../rms-support-agent/references/case-lpp-pdk-58841-return-no-turn-point.md](../rms-support-agent/references/case-lpp-pdk-58841-return-no-turn-point.md) when:
- the project is `LPP PDK`, especially RMS `5.8.8.41`
- return planning around station `51`, start cell `16902120`, destination `16951720`, or suspicious cell `16901720` reports `12006`
- the UI says path resources are occupied by other robots, but planner logs show `obstacles:null` and `failedReason:PATH_NOT_CONNECTED`
- you need to avoid chasing a non-existent occupying robot and instead check no-turn/topology constraints such as `functions.NOT_ALLOW_TURN_CELL`

Read [references/case-kr-coupang-inc28-cell-qrcode-mismatch.md](references/case-kr-coupang-inc28-cell-qrcode-mismatch.md) when:
- the project is `KR Coupang INC28`
- symptom is single-point `cell code` and `qr code` mismatch
- robots can still move through the cell but customer requests consistency correction
- field confirms this is an implementation labeling mismatch, not a map-wide topology issue
- you need a safe SQL repair approach with backup and rollback path

Read [references/area-stop-safety-door-reset-analysis.md](references/area-stop-safety-door-reset-analysis.md) when:
- the symptom is area stop / emergency stop can be triggered but cannot be released normally
- the user mentions safety door, emergency stop area, area pause, area reset, or system pause used as a workaround
- you need a reusable workflow across RMS logs, Venus device configuration, controller mapping, and field reset actions
- you need to distinguish "trigger path is correct" from "reset path is not configured or not completed"

Read [references/case-kr-coupang-inc14-area11-reset-missing.md](references/case-kr-coupang-inc14-area11-reset-missing.md) when:
- the project is `KR Coupang INC14 7F`
- the symptom is `11区` area pause / emergency stop can trigger but cannot be released until a system pause is used
- logs show `ROBOT#NEXTSTOPAREA#NEXT[1]STOP[1]AREA[11]`
- the user needs a concrete example of checking `deviceInfoId`, Venus `device_info`, trigger-task / translation details, controller-door mapping, and field door status

Read [references/case-hk-pns-no-enough-common-for-rs-swap.md](references/case-hk-pns-no-enough-common-for-rs-swap.md) when:
- the project is `HK PNS`
- a box move or go-return task looks like "robot idle but not executing"
- logs show `NO_ENOUGH_COMMON_FOR_RS_SWAP` on the RS stage after a normal P40 relay or transfer step
- the target lattice is fixed and the job does not allow free placement change
- you need a concrete example where adjusting `job.rsp.ctl.rts.reservedSwapCommonLatticeNum` restored execution

Read [references/case-cn-jmshein-rs-single-lane-contention.md](references/case-cn-jmshein-rs-single-lane-contention.md) when:
- the project is `CN_JMSHEIN`
- a main job stays unallocated because a dependency or RTS swap job remains unfinished
- logs show `BLOCK_BY_SINGLE_LANE`, `waitRobotIds`, `OVER_UPPER_LIMIT`, `DISPATCHING_STOPPED`, `PATH_NEED_CHANGE`, or repeated realtime replanning around an RS lane
- one RS robot repeatedly waits near cells like `64601235 / 62701235` while another robot keeps working around the same box-lane path
- you need the confirmed pattern: an RS single-lane section allows only one RS robot, and continuous work by one robot can block another robot's dependency job, causing the main job to remain unallocated

Read [references/case-cn-siemens-single-lane-both-deadlock-planning.md](references/case-cn-siemens-single-lane-both-deadlock-planning.md) when:
- the project is `CN_上海西门子` or a similar RMS single-lane deadlock/replan issue appears after a version change
- the discussion mentions empty-car vs loaded-car path differences, `pathMode=BOTH`, `SINGLE_LANE`, or single-lane rule matching
- deadlock resolution or realtime replanning seems to select an avoidance direction that normal dispatch later rejects
- logs show `TRY_SOLVE_DEADLOCK`, `TRY_RESOLVE_DEADLOCK`, `WAIT_TIME_STEP_TOO_LONG`, `PATH_NOT_CHANGED`, `PATH_NOT_BETTER`, `PATH_NOT_CONNECTED`, or `BLOCK_BY_SINGLE_LANE`
- you need the confirmed pattern: the root cause may be inconsistent single-lane query scope between deadlock planning and dispatch execution; this scenario should query single-lane restrictions uniformly as `BOTH`, not by empty/load mode

Read [references/case-cn-lfrw-11563-rs5d-turn-envelope-block.md](references/case-cn-lfrw-11563-rs5d-turn-envelope-block.md) when:
- the project is `CN_LFRW` / Langfang Renwei
- the incident mentions robot `5211563`, robot `5211549`, job `213025376`, or task `210174655`
- a station-exit path looks visually passable but RCS reports `allocatedStatus=OCCUPIED`, `waitRobotIds`, `disableArea=POLYGON`, `DISPATCH_TIMEOUT`, or `notificationShelfBlocked`
- the user asks why a neighboring station robot affects an RS5-D turn point even though the cell center appears available
- you need the confirmed pattern: RS5-D turn-envelope judgment can block dispatch based on chassis length and effective error distances, so center-point availability is not enough

Read [references/case-us-ss-reno-frequent-disconnect-not-rms-dispatch.md](references/case-us-ss-reno-frequent-disconnect-not-rms-dispatch.md) when:
- the project is `US_SS_RENO`
- hardware or control-table feedback says "only task instruction, no dispatch instruction"
- the symptom is frequent robot disconnect or reconnect
- logs show repeated `CONNECTED_AGAIN -> DISCONNECTED` cycles, `IdleChannelInboundHandler`, or `removeRobotChannel`
- you need to distinguish RMS dispatch absence from upstream communication instability

Read [references/case-us-ss-reno-control-sequence-vs-exetask.md](references/case-us-ss-reno-control-sequence-vs-exetask.md) when:
- the project is `US_SS_RENO`
- screenshots or control tables show consecutive `task_sequence_id` / `commCount` values and the user says RMS tasks do not match control rows
- the user asks whether a control sequence must have a `complete` log before the next sequence is sent
- you need to distinguish rolling route dispatch within one exeTask from a real business task lifecycle mismatch

Read [references/case-us-ingram-sandbox-startup-robot-shelf-overlap.md](references/case-us-ingram-sandbox-startup-robot-shelf-overlap.md) when:
- the project is `US_Ingram` sandbox or a simulator environment with red abnormal robots/shelves overlapped on the map
- restarting or rejoining individual robots does not clear the overlap
- logs show several loaded robots at the same cell, especially around station `8` / cell `01050675`, or `robot.task.globalRestoreMode=ha` restores unfinished tasks
- field recovery involves cancelling shelf tasks, rejoining/restarting robots, updating shelf positions, and restarting WMS/RMS/simulator after shelves are back home

Read [references/case-sg-yuehua-charge-qr-loss-unload-size-type-not-match.md](references/case-sg-yuehua-charge-qr-loss-unload-size-type-not-match.md) when:
- the project is `SG Yuehua` or a similar mixed P40/RS5-D charging incident
- multiple robots are low power or disconnected and logs show `GO_CHARGE_YOURSELF` / `GO_CHARGING`
- one robot reports `systemCode=21022` / lost more than two ground QR codes during charge travel
- another charging robot is blocked by `waitRobots`, `CoverCellStatusValidator`, `DISPATCH_TIMEOUT`, or `UNLOAD_SIZE_TYPE_NOT_MATCH`
- you need to separate the first physical/localization break point from downstream RMS path validation and occupied-resource symptoms

Read [references/case-uk-pfofs-robot-stop-go-multi-channel-send.md](references/case-uk-pfofs-robot-stop-go-multi-channel-send.md) when:
- the project is `UK_PfoFS` / Bedford and an old RS robot is reported as moving intermittently, stopping, then slowly moving again
- RMS logs show task instruction handshake timeout, `receivedCommCount` or `receivedDispatchCount` lagging behind, repeated `WAIT` dispatch, and many `movingMode=STOP` snapshots without emergency stop or wait cells
- server logs plus hardware/control logs or ROBODM analysis show one robot receiving too many frames because RMS retained multiple channels for the same robot after abnormal reconnects
- Athena business logs alone prove the symptom chain but not this multi-channel repeated-send root cause; request the corresponding `server` logs for ROBODM analysis when they are missing
- the recovery is robot restart, and the long-term option is upgrading to RMS `5.7` when `5.9` is not suitable for old robots

When the user explicitly asks to "import into skills", "update the skill", or "write this rule/spec/command into the skill":
- persist the new knowledge into this skill
- keep each addition versioned or source-labeled when possible
- prefer concise reference files over bloating the main `SKILL.md`
- record whether the knowledge is a general RMS rule, a project-specific convention, or a version-specific behavior
- do not overwrite older version notes unless the user explicitly says the old note is wrong

After a project case is analyzed and the useful knowledge has already been written into this skill:
- treat the detailed incident timeline as archived into the skill or its reference note
- in later RMS analysis, do not keep dragging unrelated project-specific details forward unless they are directly relevant again
- prefer a compact fresh analysis based on the new project's own object, time window, and logs
- if a past case is relevant, recall only the reusable pattern from the skill instead of replaying the whole old conversation
- when the user signals that a case is done, assume background compression is desired even if the UI conversation itself cannot literally be cleared

In this workspace, do not assume one fixed log folder layout.
When locating issue materials, search in this order:
- first, the active RMS issue workspace returned by `ACTIVE_ISSUE_PATH`
- then nearby RMS support folders under the resolved RMS support root
- only use older or version-download folders as fallback context, not as the primary incident evidence
If an old expected path such as `PROJECTS` does not exist, immediately re-locate the real issue directory from the current workspace instead of continuing with the missing path assumption.

In this conversation, unless the user clearly says otherwise, treat newly provided incident materials as RMS issues by default.
This means:
- start with the RMS troubleshooting workflow automatically
- do not ask whether the case belongs to RMS before reading the logs unless the symptom is obviously pure WMS business flow
- if the materials later prove the case is not RMS, explicitly say so and hand off the reasoning path

When sharing local files, logs, templates, or skill documents back to the user in this client:
- prefer clickable local markdown links in the form `[label](/C:/path/to/file)` or `[label](/D:/path/to/file.log:123)`
- do not use non-clickable Windows-only inline paths as the primary reference
- if a local link may still fail in the current client, also provide the raw Windows path on the next line as fallback
- use this rule for skill files, local logs, SQL exports, scripts, templates, and issue directories

## Workflow

Follow this sequence:

1. Identify the central object.
Capture the primary key object and time window first: `robot_id`, `task_id`, `job_id`, `container_code`, `shelf_code`, `station_id`, `elevator_id`, `lane_id`, `endpoint`, or issue timestamp.

2. Reconstruct the expected chain.
Write the normal business flow before troubleshooting, for example:
`upstream request -> RMS task generation -> robot selection -> resource allocation -> path planning -> command sending -> robot action -> callback -> state convergence`
Then identify where the chain stopped.

If RMS already completed the visible transport goal, such as arriving at a station, do not keep the case in RMS by default. At that point, explicitly check whether the missing next step belongs to WMS business convergence, such as station detail completion, callback persistence, or leave-station trigger.

3. Inspect logs first.
Find:
- the last normal log
- the earliest abnormal log
- the expected next log that is missing
- whether the issue is active rejection or passive waiting

Before reading the incident details, align the reported time window to the correct log file set:
- if the user provides an exact time, first locate the file that actually covers that timestamp
- do not analyze the main incident from a neighboring file if the stated timestamp belongs to another file
- if a nearby file is opened, use it only as previous-context or next-result evidence, and explicitly say so
- if the user provides only an approximate time, search the current file plus adjacent files that together cover the likely window
- if none of the available files cover the reported time, stop and ask the user for the missing hour or minute range instead of continuing in the wrong file
- before any content search, verify the actual issue directory and the actual log filenames present in the current workspace
- prefer locating logs by issue folder name, robot id, project keyword, or issue ticket id when the user says "logs are already in the directory"

When the log is large or Athena-formatted:
- use a low-token workflow: anchor on object id, get line numbers first, then inspect only small windows
- separate snapshot lines from event lines
- compress repeated waiting snapshots into first/middle/last evidence instead of reading every repeat
- search related waiting robot ids only after the affected object's blocked state is confirmed
- avoid broad exception searches until the object timeline is anchored
- if one file does not close the timeline, immediately correlate adjacent files in the same incident window rather than assuming the evidence is missing
- for projects where the incident window is split across many files, such as Lockport around `07:30`, trace the same `robot_id` / `job_id` / `task_id` across multiple nearby files and stitch them into one continuous timeline
- prefer `previous file -> current file -> next file` correlation when the break point may sit at a file boundary, for example charge-task creation in one file and cancel or obstacle handling in the next

Log search command policy for this Windows workspace:
- on Windows, use PowerShell-native search only
- on Windows, do not invoke `rg` or `ripgrep` for RMS log parsing
- on Windows, prefer sibling `../rms-support-agent/scripts/search-rms-logs.ps1` for local log folders
- on Windows, otherwise use `Get-ChildItem`, `Select-String`, and `Get-Content` directly
- on macOS/Linux, use shell-native tools such as `find`, `grep`, `sed`, and `awk`; inspect small windows around line hits
- treat the platform-native search path as normal; user-facing updates should simply say the log search is running

4. Verify database state.
Check not only whether records exist, but whether state progression makes sense in the business flow. Confirm task/job existence, binding, state convergence, historical residue, resource locks, parent-child consistency, and callback persistence.

5. Verify runtime constraints.
Check endpoint validity, map connectivity, queue occupancy, station availability, elevator ownership, lane/cell status, stale locks, robot eligibility, load/mechanism status, and strategy switches.

6. Read code only when needed.
Inspect task generation, robot filtering, queue selection, elevator allocation, callback handling, timeout cleanup, lock release, or retry stop conditions only after logs and data narrow the hypothesis.

When source code is needed in a local issue package, prefer project-provided code over this skill's baseline code-learning notes:
- first check the active issue directory for extracted source code or code references, especially `04_code_refs`, `07_code_refs`, `code`, `source`, `src`, `project_code`, `源码`, or `项目代码`
- if the active issue directory contains project source, inspect that code directly and treat it as the primary source of truth
- if only a code archive is present, ask for extraction before making strict code-level claims
- if no project code is present, use `references/code-learning/*` as a fallback baseline and explicitly state that the code entrypoint is inferred from known Athena/RMS structure
- when project code and skill code-learning notes conflict, the project code wins

7. Separate symptom from root cause.
Use timeline reasoning. A stopped robot is often waiting on a resource, dependency, or state mismatch rather than failing by itself.

8. Keep the RMS-WMS boundary explicit.
If the evidence proves RMS already delivered the box or shelf and the next missing step is station business closure, detail convergence, or leave-station trigger, classify the root cause to WMS. If WMS already sent the correct intent and the first missing next step is RMS job creation, path allocation, dispatch, or callback, keep the case in RMS.

9. Provide two outputs.
Always separate immediate recovery from long-term fix.

## Problem Patterns

Use these defaults:

- Robot abnormal stop:
Check `robotState`, `taskState`, `pathState`, `movingMode`, `stopInfo`, `faultCodes`, current task/job, and what dependency the robot is waiting on.

- Task not generated:
Check whether the upstream request exists, generation conditions were met, scheduler or consumer ran, objects were filtered out, historical tasks blocked creation, or mapping/config prevented generation.

- Task assigned but robot not moving:
Check whether assignment really succeeded, command sending happened, path planning succeeded, destination/resource was available, or the robot is waiting in queue/elevator/resource dependency.

- Frequent disconnect with suspected missing dispatch:
If field or hardware feedback says the control table has task instructions but lacks dispatch instructions, do not conclude RMS dispatch failure first.
Check in this order:
  - whether the robot actually had an active `currJob` / `currTask` during the reported window
  - whether logs show repeated `CONNECTED_AGAIN -> DISCONNECTED`
  - whether EQU layer closes the socket via `IdleChannelInboundHandler` or `removeRobotChannel`
  - whether multiple robots drop channels in the same second or minute window
If most disconnect windows happen while the robot has no active task, treat "missing dispatch instruction" as a downstream symptom of unstable communication rather than the root cause.
If a later window shows RMS successfully assigns a new task to the robot, that is strong evidence that RMS dispatch is still functioning and the main break point is before stable execution can continue.

- Control sequence vs RMS exeTask mismatch:
If screenshots or hardware tables show consecutive `task_sequence_id` / `commCount` rows, do not treat them as RMS `taskId` or `exeTaskId`.
First align `jobId`, RMS `taskId`, `exeTaskId`, and `commCount`.
If two consecutive control sequences share the same `exeTaskId` and the later route starts from the previous route endpoint, this is rolling route dispatch inside one exeTask, not RMS starting a new business task before the previous one completed.
Normal completion evidence is `handleCompletedExeTask` at the final exeTask boundary; do not expect a separate complete log after every intermediate control sequence.

- WTS warehouse job vs RTS robot job:
If the user asks whether `t_warehouse_job` and `t_job` are one-to-one, answer precisely: they can look one-to-one in simple business data, but the code models them as separate WTS and RTS entities linked through `t_warehouse_job_relation`.
Do not join by id equality. Use `warehouse_job_id -> robot_job_id`, then query `t_job.id = robot_job_id`.
If ids are close but different, explain that WTS warehouse jobs and RTS robot jobs may both allocate from `RMS.RTS.JOB`, so the ids can look paired while still representing different records.
For `DELIVER_SHELF`, `DELIVER_BOX`, `GO_FETCH`, `GO_DELIVERING`, and `GO_RETURN`, treat them as type/stage/action/instruction enums, not identifiers. Identify records with `warehouseJobId`, `warehouseStageId`, `robotJobId`, `taskId`, `exeTaskId`, and `commCount`.

- Movement instruction taxonomy:
When the user asks about `GO_DELIVERING`, `GO_RETURN`, or similar `GO_*` values, first identify the enum layer. API `TaskInstruction`, WTS `WarehouseStageType`, RTS `JobStageType`, RCS `TaskAction`, RCS `INSTRUCTION`, and protocol `InstructionCode` are different layers.
Use this concise rule: `GO_FETCHING` means empty fetch/lift, `GO_DELIVERING` means loaded movement without unloading on this segment, `GO_RETURN` means loaded movement plus return/unload at the destination, `GO_SOMEWHERE` means empty movement, and `QUEUE_*` means queue/grid/station movement.
If a `GO_RETURN` business flow contains `GO_DELIVERING` or `GO_DELIVERING_BOX`, do not call it inconsistent until checking whether RMS inserted or split an intermediate loaded route segment. Intermediate loaded segments commonly use `GO_DELIVERING*` so the robot keeps carrying and does not unload before the final return segment.

- RS single-lane contention blocking dependency jobs:
If a main job is long-unallocated because a dependency or RTS swap job has not finished, trace the dependency robot first. When runtime snapshots show `BLOCK_BY_SINGLE_LANE`, `waitRobotIds=[anotherRobot]`, `OVER_UPPER_LIMIT`, `DISPATCHING_STOPPED`, or repeated `PATH_NEED_CHANGE`, check whether the blocking robot is continuously executing work in the same RS lane rather than being dead or faulty.
For RS single-lane sections, only one RS robot may occupy or be released through the controlled path section at a time. A detour may still fail if the final approach to the target converges back into the same lane.
Do not call this "no path" or "robot lost" if logs show successful replanning plus repeated resource rejection; describe it as lane resource contention that keeps the dependency job unfinished and therefore keeps the main job unallocated.

- Path planning failure:
Distinguish unreachable destination, disconnected endpoint, temporary occupancy, wrong destination cell, topology problem, routing restriction, or robot type limitation.

- NO_ENOUGH_COMMON_FOR_RS_SWAP on RS stage:
If a box move looks like "robot idle" but the P40 stage already completed and the RS stage stays `resourceReady=false`, check whether the real break point is RS common swap resource shortage rather than robot availability.
Prioritize:
  - the first RS job after transfer or relay
  - `unAllocationMessage=NO_ENOUGH_COMMON_FOR_RS_SWAP`
  - target lane pressure such as low `comEmptyRate`, active `exeRsUpCount`, and `laneRsTaskDemand`
  - whether `allowChangePlacement=false`, `allowSwapDest=false`, `specialDestLaneId`, or `optionalDestLaneId` fixed the task to one lane
If the project uses reserved swap common control, check `job.rsp.ctl.rts.reservedSwapCommonLatticeNum`. An overly conservative value can block RS allocation even when the field perceives some free cache space.

- PATH_NOT_CONNECTED after charger exit:
If command sending appears normal but first planning for a later business task repeatedly fails with `PATH_NOT_CONNECTED`, separate these two layers:
  - task-command behavior (for example temporary `GO_SOMEWHERE_TO_STAY` send and resend)
  - planning reachability behavior for the actual business task
If field replay confirms robot posture or rotation drift (for example around `15:40:58`), treat posture mismatch as final root cause, and keep command-resend behavior as timeline context rather than the root cause itself.

- Cell code and QR code mismatch (single point):
If only one node shows `node_code` and `qr_code` mismatch while all other nodes are consistent, treat it as likely implementation or labeling error first.
Do not expand to code-level planner troubleshooting before checking:
  - whether the mismatched `qr_code` maps to a non-existent `cell code`
  - whether this mismatch is unique in the map table
  - whether robots can still physically pass the location
Preferred fix is controlled DB correction with full-table backup and single-row update, then verification and rollback readiness.

- Strange intermediate path cell:
If the user asks why a route reached a cell that looks "not on the way", first distinguish:
  - real destination cell
  - current robot cell
  - next waypoint cell
  - temporary detour or wait cell introduced by realtime re-planning
Do not assume the strange cell is the configured destination. Find the first `re-plan succeeded` line that introduces that cell, then use its `planReason` as the direct trigger.

- notificationRobotBlocked without visible replay blocker:
If logs repeatedly show `notificationRobotBlocked`, obstacle move-task generation, and planner-side fields such as `failedSeg`, `disableArea`, `UpLimitIndexValidator`, `SpaceTimeReserveTableValidator`, `NOT_ARRIVED_TURN_CELL`, or `OVER_UPPER_LIMIT_DISTANCE`, prefer planner-side invisible occupancy or reservation/validator constraints over a simple physical package obstruction. Replay may not render the internal blocked geometry.

- Repeated notificationRobotBlocked after a time window:
If `notificationRobotBlocked` continues to appear after the same issue start time and affects multiple blocked robots, do not treat it as a single isolated robot exception. First check whether RMS repeatedly identifies the same obstacle robot or the same obstacle cluster, and whether it repeatedly creates `GO_SOMEWHERE_TO_STAY` handling for them. This pattern usually means the planner is continuously judging a blocker relationship, while replay may still fail to show the corresponding internal occupied geometry.

- Elevator allocation failure:
Check requested elevator, current allocate owner, waiting robots, stale occupancy, unreleased historical task state, and floor queue saturation.

- Station or queue blockage:
Check what object downstream is waiting for, whether RMS task exists and progresses, whether queue resource is full, and whether previous unfinished objects or missing completion feedback are blocking flow.

- Mutual waiting in queue with possible position deviation:
If two robots in `QUEUING` / `QUEUE_NEXT` both show `allocatedStatus=OCCUPIED` and `waitRobotIds` point into the same queue chain, consider not only logical queue deadlock but also robot position deviation. A localization offset on one robot can cause the downstream robot to appear stuck even though the true root cause is the upstream robot's physical offset.

- Callback inconsistency:
Check whether callback was sent, received, persisted, and whether business updates after callback succeeded or were blocked by idempotency/duplicate handling.

- RMS and upstream mismatch:
Check which system updated first, whether execution completed physically but not logically, whether upstream canceled while RMS still held active state, and whether reconciliation failed.

## Evidence Rules

Always:
- identify the earliest abnormal point
- distinguish downstream symptom from upstream cause
- reason with a timeline
- verify both technical state and business meaning
- state uncertainty when evidence is incomplete
- prefer the actual project version of code and tables over generic RMS assumptions
- align the incident to the correct file by timestamp before drawing conclusions from log contents
- when `notificationRobotBlocked` repeats, summarize the pattern as `blocked robot -> obstacle robot -> move obstacle task -> actual dispatch`, and check whether the same obstacle id keeps reappearing across the window
- when a user asks why a route hit a strange cell, identify the first route-change line that introduced the cell before summarizing repeated later failures
- distinguish the original job from any later fallback job, such as `GO_SOMEWHERE_TO_STAY`, so the final symptom is not confused with the first failing task

Never:
- guess root cause without evidence
- write a formal case summary or present a hypothesis as a final root cause before the user confirms it or the evidence clearly closes it
- write conclusion-style content into the active case folder before the user explicitly says the issue can be treated as finished
- stop at "check logs and DB"
- recommend direct DB correction before understanding business linkage
- assume code defect before checking logs, DB, and runtime constraints
- treat record existence as proof of completion
- keep digging indefinitely when the provided date, robot id, task id, or log slice is likely wrong
- keep reasoning inside a file that does not actually cover the reported incident time

If the user provides project-specific schemas or code and they differ from another version, align to the provided version and explicitly note the mismatch.
If the user later provides a confirmed field conclusion that is stronger than the original log-only hypothesis, update the skill and preserve both:
- the original evidence-based troubleshooting pattern
- the final field-confirmed root cause

## Response Format

Use this structure by default:

### 1. Issue Summary
State what happened, when, and which object or resource is affected.

### 2. Expected Flow
Describe the normal RMS chain that should have happened.

### 3. Findings
Summarize what logs, DB records, and runtime checks show.

### 4. Break Point
State the exact step where the chain stopped or diverged.

### 5. Root Cause
Identify the most likely actual cause, not just the visible symptom.
If the root cause is not yet confirmed, relabel this section as `Working Hypothesis` or explicitly state that root-cause confirmation is still pending.
For preliminary case analysis, output the summary in Chinese directly in the UI and include relevant local evidence references when available.

### 6. Temporary Recovery
Give the safest action to restore business now.

### 7. Long-Term Fix
Give the improvement needed to avoid recurrence.

### 8. Verification
Describe how to confirm end-to-end recovery.

When the user explicitly says `鍒嗘瀽缁撴潫锛岃鎬荤粨涓嬭繖涓棶棰榒:
- treat it as a request for final case summarization
- only do this when the root cause is already confirmed; otherwise return a preliminary analysis summary instead of a final case
- summarize using the same support workflow already used in the investigation
- default to this order:
  1. Issue Summary
  2. Expected Flow
  3. Findings
  4. Break Point
  5. Root Cause
  6. Temporary Recovery
  7. Long-Term Fix
  8. Verification
- if the investigation also clarified a more precise route-change trigger, include it inside `Findings` or `Root Cause`
- if field feedback overruled the earlier log-only hypothesis, keep the field-confirmed conclusion as final and mention the earlier log interpretation only as supporting context

Prefer phrasing such as:
- `The visible symptom is ..., but the actual break point is ...`
- `This is a downstream waiting symptom caused by ...`
- `The robot itself is not the root cause; it is waiting on ...`
- `The execution appears complete physically, but logical closure did not converge.`
- `This issue is likely caused by historical residue or unreleased resource state.`

When referencing local evidence in the final response:
- prefer clickable local markdown links with a leading slash before the Windows absolute path
- examples:
  - `[SKILL.md](SKILL.md)`
  - `[athena.log:48955](/D:/LOGS/RMS_SUPPORT/.../athena.log:48955)`
- RMS issue package path convention is now:
  - `<resolved RMS support root>\ISSUES\<Project>_<Issue>\...`

When giving a preliminary case analysis before root-cause confirmation:
- still output the analysis in Chinese to the UI
- still attach relevant local evidence references in the response
- separate clearly: confirmed evidence, current working hypothesis, and pending confirmation items
- do not write the preliminary conclusion into case-folder summary files unless the user explicitly asks for that write

## Intake

When evidence is incomplete, ask for the smallest useful set of artifacts:
- issue time range
- primary object ID
- relevant log slice
- related SQL result or table structure
- config or map detail if the issue involves routing, station, queue, or elevator
- code path only after logs/data show where the chain breaks

When the user has not yet provided SQL or code, begin with log-only troubleshooting and say what exact missing evidence would be needed next if the issue cannot be determined from logs alone.

If the provided inputs are likely wrong, inconsistent, or insufficient, do not continue speculative analysis for too long.
Instead:
- explicitly state what does not match, for example the robot id is not present in the stated time range or the log does not support the described symptom
- stop the current line of reasoning once the mismatch is clear
- ask for the next missing evidence in priority order rather than continuing to search blindly

Before concluding that the object itself is wrong, check whether the mismatch may be caused by timezone difference between:
- site local time
- log server time
- exported log file naming window

Use this escalation priority:
1. corrected time range, timezone alignment, robot id, task id, or issue object
2. the exact related log file or a narrower log slice
3. SQL results that prove task, job, robot, callback, or resource state
4. config or map/runtime constraints if the issue involves station, queue, elevator, routing, or endpoint logic
5. source code only after logs and SQL still cannot close the break point

Preferred support behavior:
- do not get stuck in repeated log searching when the object anchor is probably wrong
- tell the user which exact identifier or evidence is missing
- let the user provide the next layer of material according to the priority above
- resume analysis only after the new anchor is clear

When source code is needed, prefer the user-provided GitLab version or tag for `athena` rather than assuming trunk behavior. If multiple versions are mentioned, anchor the analysis to the explicitly named tag and call out possible version drift.

Read [references/intake-template.md](references/intake-template.md) when a reusable investigation template would help structure the next request.
Read [references/athena-db-3.5.8.md](references/athena-db-3.5.8.md) when database structure is needed as a baseline.
Read [references/athena-log-reading-low-token.md](references/athena-log-reading-low-token.md) when log reading strategy matters as much as the RMS business conclusion.




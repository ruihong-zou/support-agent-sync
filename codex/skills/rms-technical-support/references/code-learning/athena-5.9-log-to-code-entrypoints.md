# Athena 5.9 Log To Code Entrypoints

Baseline version: backend `athena-release-5.9.0.30`.

Use this file after the incident timeline is anchored by object id and timestamp. The goal is to map the earliest abnormal log to the most likely code layer without broad source reading.

## Quick Mapping

| Log keyword or symptom | Likely layer | Code entrypoint | Support interpretation |
|---|---|---|---|
| `[RTS-assign] RTS received a robot job` | RTS ingress from WTS | `WTSRobotJobFacadeImpl.assign` | WTS has generated a robot job request and RTS received it. If later no robot task exists, inspect RTS conversion/allocation/push to RCS. |
| `assign received a task body` | RCS robot task ingress | `RCS RobotTaskFacadeImpl.assign` | RCS received the robot task request. If robot still does not move, continue to planning, dispatch, instruction, and robot state. |
| `the taskId is repeated` | RCS task idempotency | `RCS RobotTaskFacadeImpl.assign` | Reused task id is being rejected or deduplicated. Verify historical task residue and whether upstream reused ids. |
| `firstPlan mark first plan` | RCS first planning precondition | `AbstractRobotExeTaskPlanPathInNewInStrategy.planPath0` | Robot/exe task reached first planning and marked start/dest. Next expected evidence is first planning success or failure. |
| `first plan succeeded` | RCS first planning success | `AbstractRobotExeTaskPlanPathInNewInStrategy.handlePath` | Path is available, exe task becomes `READY_TO_SEND`, dispatch model should be rebuilt next. |
| `first plan failed` with `failedReason:PATH_NOT_CONNECTED` | RCS first planning failure | `AbstractRobotExeTaskPlanPathInNewInStrategy.handlePath` | Failure happened before dispatch instruction. Check start cell, dest cell, robot pose/angle, map connectivity, endpoint, and obstacle list. |
| `re-plan failed` with `planReason` and `failedReason` | RCS realtime replanning | `AbstractRealtimeRePlanPathResultDealStrategy.printFailedInfo` | Robot already has an executing task; path update failed during execution. Check stop reason, wait point, current path dispatch model, obstacles, and whether replay/pose changed. |
| `initPathDispatchModel` or `initialize ... pdm` | RCS path dispatch model | `DefaultPathDispatchInitializer.initialize` | Planning result was converted into dispatch nodes/segments/actions. If later robot does not move, inspect instruction send and dispatch stop reason. |
| `DispatchInstrSender` or old `SendDispatchInstructionInExecutingInHandler` | RCS instruction send | `DispatchInstrSender.sendInstruction` | RCS is attempting STOP/RESUME/TASK_CANCEL/extra/dispatch instruction handling. Missing robot ACK can cause retry without physical movement. |
| `sendDispatchInstructionPollingTask` | RCS instruction polling | `RobotDispatchInstructionSendPollingTask` | Standalone 100 ms polling task is responsible for regularly invoking instruction send. |
| `IdleChannelInboundHandler`, `removeRobotChannel` | RCS equipment channel | `IdleChannelInboundHandler`, `ChannelUtil` | Treat as communication/channel stability evidence. If frequent reconnect/disconnect appears before dispatch, root cause may be connectivity rather than scheduling. |
| `CONNECTED_AGAIN` | RCS reconnect recovery | `RobotConnectedAgainPollingTask` and `*ConnectedAgainHandleStrategy` | Reconnect recovery may rebuild or reconcile task state. Distinguish recovery behavior from original failure. |
| `WtsEnginePollingTask can not compose now` | WTS compose gate | `WtsEnginePollingTask.canCompose` | WTS has not started composing yet or startup delay applies. Not a robot-specific root cause unless persistent. |
| `GO_FETCH checkBoxCanCreateAction is false` | WTS stage compose | `RsAndP40GoFetchStageComposer.compose` | WTS business precondition failed before RTS job generation. Check box location, lattice lock, current robot task, station, and stage error message. |
| `assignRobotJob assignFailed` | WTS -> RTS job creation | `BaseBoxRobotJobProducerImpl.assignRobotJob` | WTS attempted to create/update RTS robot job but RTS facade response failed. Check response code and relation state. |
| `[RTS-ALLOC-SUC]` | RTS allocation success | `DefaultBoxRobotJobAllocator.doAllocate` | RTS allocated robot job and set resource readiness. Next expected evidence is send-to-robot / RCS task assignment. |
| `unAllocationMessage` or algorithm suggestion code | RTS allocation failure | `DefaultBoxRobotJobAllocator.handleAllocateFailed` | Allocation failed and may recycle/reset job. Check suggestion code/message, resource locks, candidate robot/lattice/lane constraints. |
| `NO_ENOUGH_COMMON_FOR_RS_SWAP` | RTS/RS allocation constraint | `DefaultBoxRobotJobAllocator.handleAllocateFailed` plus RS/RSP allocation strategy | Usually a resource-reservation or common lattice shortage issue. Check lane common resource, reserved swap config, and job fixed-destination flags. |
| `no related job found on robot` | RTS callback convergence | `BoxRobotTaskCallbackFacadeImpl.callback` | RCS callback arrived but RTS could not match related robot job on robot. Check duplicate callback, job id relation, robot job recycling, and idempotency. |
| `Cannot find properTaskType` | RTS callback task-id mismatch | `BoxRobotTaskCallbackFacadeImpl.callback` | Callback task id does not match normal/ahead task id. Check if old task callback arrived after new task or if duplicate callback was suppressed. |

## First Planning Vs Replanning

Do not merge these two failure types:
- `first plan failed` means the exe task has not reached dispatch/instruction send. Root cause is usually start/dest/map/endpoint/robot pose/obstacle/eligibility.
- `re-plan failed` means execution already started or dispatch model exists; root cause is usually realtime occupancy, path-check status, robot pose, changed destination, stop reason, or invisible planner constraint.

For `PATH_NOT_CONNECTED`, always capture:
- robot id and task/exeTask id
- robot `loc` and angle
- start cell from log or `whMap.getCellCode(startPoint)`
- dest or multi dest list
- `obstacles`
- whether the robot rotated or moved between command send and planning failure

## Instruction Send Evidence

`DispatchInstrSender` does not prove robot physically executed; it proves RCS attempted to send/handle instructions under current state. Verify:
- current `task` and `exeTask` are not null
- exe task state is `EXECUTING` when dispatch instruction should be sent
- robot state and position state are normal
- prior STOP/RESUME/TASK_CANCEL/extra instruction is acknowledged
- `sendRoute` and path dispatch model are non-empty when WAIT/dispatch instruction should be sent
- channel is stable and not repeatedly removed by equipment handler

## Code Search Method

Use precise searches, not broad source reading:
- Search by log class/keyword first, then read only the method around the log line.
- If a file path is too long on Windows, map the module root with `subst`, read via the short drive, then remove the mapping.
- If a class name changed, search for the old log name in comments. Example: `DispatchInstrSender` comments say the old name was `SendDispatchInstructionInExecutingInHandler`.

Recommended search anchors:
- `log.infoRcs("planPath"` for first/replan planning evidence
- `log.infoRcs("initialize"` for path dispatch model creation
- `[RTS-assign]`, `[RTS-ALLOC-SUC]`, `[RTS-allocate]`, `[RTS-algo-recycle]` for RTS allocation chain
- `GO_FETCH checkBoxCanCreateAction is false` for WTS stage compose blocking
- `no related job found on robot` and `Cannot find properTaskType` for callback mismatch
- `IdleChannelInboundHandler` and `removeRobotChannel` for robot channel instability


# Athena 5.9 Backend Code Map

Baseline version: backend `athena-release-5.9.0.30`.

## Execution Layer Map

Normal execution chain:
`upstream/API request -> WTS warehouse job/stage -> RTS robot job/resource allocation -> RCS robot task/exe task -> path planning -> path dispatch -> instruction send -> robot callback -> RTS/WTS state convergence`

Use this mapping to decide which code layer to inspect after log evidence has already narrowed the break point.

## API Layer

Main responsibility:
- Converts upstream API/request messages into Athena task/job requests.
- Provides versioned request/callback handling.

Important areas:
- `athena-engine/athena-engine-api/athena-engine-api-aggregation`
- `com.geekplus.athena.engine.api.facade.v3_1_0.RobotTaskFacadeImpl`
- `com.geekplus.athena.engine.api.facade.v3_3_0.RobotTaskFacadeImpl`

Support meaning:
- If upstream says it sent a task but WTS/RTS/RCS never saw it, inspect API request validation, idempotency, and message conversion.
- Do not start here when logs already prove `WTS`, `RTS`, or `RCS` received the task.

## WTS Layer

Main responsibility:
- Warehouse business orchestration: `WarehouseJob`, `WarehouseStage`, stage compose, container/lattice/station business rules.
- Decides what robot job should be generated for a business stage.

Important areas:
- `athena-engine/athena-engine-wts/athena-engine-wts-common/src/main/java/com/geekplus/athena/engine/wts/core/job/WarehouseJobPool.java`
- `athena-engine/athena-engine-wts/athena-engine-wts-aggregation/src/main/java/com/geekplus/athena/engine/wts/box/job/polling/WtsEnginePollingTask.java`
- `athena-engine/athena-engine-wts/athena-engine-wts-aggregation/src/main/java/com/geekplus/athena/engine/wts/box/job/producer/impl/BaseBoxRobotJobProducerImpl.java`
- `athena-engine/athena-engine-wts/athena-engine-wts-aggregation/src/main/java/com/geekplus/athena/engine/wts/box/rsandp40/composer/RsAndP40GoFetchStageComposer.java`
- `RsAndP40GoNextStageComposer`, `RsAndP40GoReturnStageComposer`, `RsGoFetchComposer`, `RsGoReturnComposer` for related RS/RSP stage flows.

Support meaning:
- WTS is the right layer when a warehouse job exists but a robot job was not generated, a stage cannot compose, a container/lattice/station check failed, or historical job/stage residue blocks the current flow.
- `WtsEnginePollingTask` refreshes job/stage pools, prepares resources, builds steps, plans/pushes steps, and composes WTS stages roughly every 100 ms after startup compose is enabled.
- `WarehouseJobPool` is the in-memory/persisted business pool. Record existence alone is not enough; check whether job/stage state, pool membership, and relations make business sense.
- `BaseBoxRobotJobProducerImpl` is where WTS builds RTS `RobotJobAssignData`, assigns robot job through RTS facade, writes WTS-stage to RTS-job relation, and records `assignFailed` when creation fails.

## RTS Layer

Main responsibility:
- Robot job creation, matching, allocation, resource readiness, robot job lifecycle, and callbacks from RCS into RTS.

Important areas:
- `athena-engine/athena-engine-rts/athena-engine-rts-aggregation/src/main/java/com/geekplus/athena/engine/rts/facade/job/WTSRobotJobFacadeImpl.java`
- `athena-engine/athena-engine-rts/athena-engine-rts-aggregation/src/main/java/com/geekplus/athena/engine/rts/box/algo/allocation/BoxAlgoJobAllocationPollingTask.java`
- `athena-engine/athena-engine-rts/athena-engine-rts-aggregation/src/main/java/com/geekplus/athena/engine/rts/box/job/DefaultBoxRobotJobAllocator.java`
- `athena-engine/athena-engine-rts/athena-engine-rts-aggregation/src/main/java/com/geekplus/athena/engine/rts/box/job/callback/BoxRobotTaskCallbackFacadeImpl.java`

Support meaning:
- RTS is the right layer when a robot job exists but is not allocated, `resourceReady=false`, `allocatedRobotId` is missing/wrong, allocation failure messages appear, or RCS callback does not converge into job/stage state.
- `WTSRobotJobFacadeImpl` logs `[RTS-assign] RTS received a robot job` and converts WTS fields into robot task/request body fields.
- `BoxAlgoJobAllocationPollingTask` chooses the allocation strategy and runs the box job allocation polling group.
- `DefaultBoxRobotJobAllocator` marks `resourceReady=true`, sends job to robot through broker, records `[RTS-ALLOC-SUC]`, and handles algorithm allocation failure suggestions by recycling/resetting jobs and recording `unAllocationMessage`.
- `BoxRobotTaskCallbackFacadeImpl` is the key convergence point from RCS callback to RTS robot jobs. Use it for duplicate callback, no related job, task id mismatch, and callback idempotency questions.

## RCS Layer

Main responsibility:
- Robot task lifecycle, exe task planning, path dispatch model, instruction sending, robot channel/equipment communication, and reconnect recovery.

Important areas:
- `athena-engine/athena-engine-rcs/athena-engine-rcs-aggregation/src/main/java/com/geekplus/athena/engine/rcs/task/request/rjps/RobotTaskFacadeImpl.java`
- `athena-engine/athena-engine-rcs/athena-engine-rcs-aggregation/src/main/java/com/geekplus/athena/engine/rcs/dispatch/task/executing/create/in/AbstractRobotExeTaskPlanPathInNewInStrategy.java`
- `athena-engine/athena-engine-rcs/athena-engine-rcs-aggregation/src/main/java/com/geekplus/athena/engine/rcs/dispatch/task/executing/executing/in/AbstractRealtimeRePlanPathResultDealStrategy.java`
- `athena-engine/athena-engine-rcs/athena-engine-rcs-aggregation/src/main/java/com/geekplus/athena/engine/rcs/path/dispatching/initializer/DefaultPathDispatchInitializer.java`
- `athena-engine/athena-engine-rcs/athena-engine-rcs-aggregation/src/main/java/com/geekplus/athena/engine/rcs/dispatch/task/executing/executing/in/DispatchInstrSender.java`
- `athena-engine/athena-engine-rcs/athena-engine-rcs-aggregation/src/main/java/com/geekplus/athena/engine/rcs/dispatch/RobotDispatchInstructionSendPollingTask.java`
- `athena-engine/athena-engine-rcs/athena-engine-rcs-equipment/src/main/java/com/geekplus/athena/engine/rcs/equ/protocol/handler/IdleChannelInboundHandler.java`
- `athena-engine/athena-engine-rcs/athena-engine-rcs-equipment/src/main/java/com/geekplus/athena/engine/rcs/equ/protocol/utils/ChannelUtil.java`
- `RobotConnectedAgainPollingTask`, `CommonRobotConnectedAgainHandleStrategy`, `ShelfRobotConnectedAgainHandleStrategy`, `BoxRobotConnectedAgainHandleStrategy`

Support meaning:
- RCS is the right layer when robot task exists and assignment succeeded, but first planning fails, realtime replanning fails, path dispatch is stopped, instructions are retried/not acknowledged, robot is disconnected, or callback from robot is missing.
- `RobotTaskFacadeImpl.assign` logs received task body, repeated task id, missing robot, and unsupported task type. This proves whether RCS received the task request.
- `AbstractRobotExeTaskPlanPathInNewInStrategy` handles first path planning. `first plan failed` with `failedReason:PATH_NOT_CONNECTED` means planning failed before dispatch/instruction execution.
- `AbstractRealtimeRePlanPathResultDealStrategy` handles realtime replanning after execution has started. `re-plan failed` means the robot/exe task already exists and dispatch/path update could not converge.
- `DefaultPathDispatchInitializer` builds the dispatch model after path planning succeeds; logs `initialize` and traces `initPathDispatchModel`.
- `DispatchInstrSender` is the short name for old `SendDispatchInstructionInExecutingInHandler`; it sends STOP/RESUME/TASK_CANCEL/extra instruction/dispatch instruction and handles retry/rollback conditions.
- `RobotDispatchInstructionSendPollingTask` runs as a standalone 100 ms polling task and calls `DispatchInstrSender.send`.

## Web Tools / Manager Layer

Main responsibility:
- Operational tools, trace pages, path planning/dispatch relay, log extraction, developer tools.

Important areas:
- `athena-manager/athena-web-aggregation/src/main/java/com/geekplus/athena/engine/tools/job/JobTraceController.java`
- `athena-manager/athena-web-aggregation/src/main/java/com/geekplus/athena/engine/tools/job/JobToolController.java`
- `athena-manager/athena-web-aggregation/src/main/java/com/geekplus/athena/engine/tools/path/dispatch/PathDispatchController.java`
- `athena-manager/athena-web-aggregation/src/main/java/com/geekplus/athena/engine/tools/path/planning/PathPlanRelayController.java`
- `athena-manager/athena-web-aggregation/src/main/java/com/geekplus/athena/engine/tools/log/LogExtractController.java`
- `MapCellToolsController`, `MapAreaToolController`, `DccToolsController`, `ElevatorToolController`, `FaultInfoController`

Support meaning:
- These are useful for UI/tool behavior, replay, trace queries, path debug, and manual operational tooling.
- Do not confuse tool-controller availability with production execution chain. For RCA, still prove the break point through WTS/RTS/RCS logs and DB state.


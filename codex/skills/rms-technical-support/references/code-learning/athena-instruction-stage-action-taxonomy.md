# Athena Instruction / Stage / Action Taxonomy

## Scope

Use this note when the user asks:
- what `GO_DELIVERING`, `GO_RETURN`, `GO_FETCHING`, `GO_SOMEWHERE`, or `QUEUE_*` means
- how API `TaskInstruction`, WTS `WarehouseStageType`, RTS `JobStageType`, RCS `TaskAction`, RCS `INSTRUCTION`, and robot protocol `InstructionCode` differ
- why a `GO_RETURN` business task may contain `GO_DELIVERING` or `GO_DELIVERING_BOX` executable instructions
- whether a `GO_*` string in a log is a business job type, stage type, task action, executable instruction, or robot protocol command

Code evidence was checked against `athena-release-5.7.10.25` from the SS Reno case. Treat the taxonomy as a reusable Athena pattern, but verify the enum files in the active project tag before making strict version-specific claims.

## Core Rule

Do not interpret `GO_*` only by name. First identify which enum or field the value came from.

The same string can exist at different layers:

```text
API TaskInstruction
  -> WTS WarehouseStageType
    -> RTS JobStageType
      -> RCS TaskAction
        -> RCS INSTRUCTION
          -> robot protocol InstructionCode
```

For troubleshooting, the most important distinction is:

```text
GO_FETCHING   = go empty to fetch or lift target object
GO_DELIVERING = move while loaded, but do not unload at this segment
GO_RETURN     = move while loaded and unload / return at destination
GO_SOMEWHERE  = move empty to somewhere
QUEUE_*       = queue or grid/station movement, not the main business transfer
```

## Enum Layers And Counts

Counts below are for `athena-release-5.7.10.25`.

| Layer | Main enum | Count | What it means |
|---|---:|---:|---|
| API request/update instruction | `com.geekplus.athena.api.msg.body.TaskInstruction` | 39 | What upstream/API requests or updates |
| WTS warehouse stage | `com.geekplus.athena.engine.common.WarehouseStageType` | 12 | Business execution stage under a warehouse job |
| RTS robot job stage | `com.geekplus.athena.engine.rts.job.JobStageType` | 22 | Robot job stage/state meaning in RTS |
| RCS task action | `com.geekplus.athena.engine.rcs.task.TaskAction` | 22 | RCS task action semantics |
| RCS executable instruction | `com.geekplus.athena.engine.resource.robot.INSTRUCTION` | 35 | Executable instruction on `exeTask`; closest to RMS dispatch log meaning |
| Robot protocol instruction code | `com.geekplus.athena.engine.equipment.protocol.api.InstructionCode` | version-specific | Final protocol code sent to the robot |

When a log line says `instruction:GO_RETURN` around `exeTaskId`, treat it as RCS `INSTRUCTION` unless the class/log context proves it is API or WTS.

When a DB row says `stage_type=GO_RETURN`, determine which table it came from:
- `t_warehouse_job_stage`: likely WTS `WarehouseStageType`
- `t_job`: likely RTS `JobStageType`
- `t_robot_task`: likely RCS `TaskAction` or related task field
- `t_robot_exe_task`: likely RCS `INSTRUCTION`

## Common Movement Families

### Shelf / classic goods-to-person

```text
GO_FETCHING    empty robot goes to fetch/lift shelf
GO_DELIVERING  loaded robot moves with shelf, no unload in this segment
GO_RETURN      loaded robot moves and unloads/returns shelf
```

Relevant code:
- `INSTRUCTION.GO_FETCHING`, `GO_DELIVERING`, `GO_RETURN`
- `InstructionCode.GO_FETCHING(1)`, `GO_DELIVERING(2)`, `GO_RETURN(3)`
- `ShelfRobotTaskInstructionBuilderStrategy` maps shelf `INSTRUCTION` to protocol `InstructionCode`

### Box / tote

```text
GO_FETCHING_BOX    empty/box robot goes to fetch box
GO_DELIVERING_BOX  robot moves with box, no unload in this segment
GO_RETURN_BOX      robot moves with box and returns/unloads box
```

Relevant code:
- `INSTRUCTION.GO_FETCHING_BOX`, `GO_DELIVERING_BOX`, `GO_RETURN_BOX`
- `InstructionCode.GO_FETCHING_BOX(15)`, `GO_DELIVERING_BOX(16)`, `GO_RETURN_BOX(17)`
- `BoxRobotTaskInstructionBuilderStrategy` maps box `INSTRUCTION` to protocol `InstructionCode`
- `BoxRobotExeTaskFactoryImpl` creates `GO_DELIVERING_BOX` for deliver-only and `GO_RETURN_BOX` for return box

### Pallet / forklift

```text
GO_FETCHING_PALLET    empty robot goes to fetch pallet
GO_DELIVERING_PALLET  robot moves with pallet, no unload in this segment
GO_RETURN_PALLET      robot moves with pallet and returns/unloads pallet
```

Relevant code:
- `INSTRUCTION.GO_FETCHING_PALLET`, `GO_DELIVERING_PALLET`, `GO_RETURN_PALLET`
- `InstructionCode.GO_FETCHING_PALLET(20)`, `GO_DELIVERING_PALLET(21)`, `GO_RETURN_PALLET(22)`
- `DefaultPalletRobotExeTaskFactory` uses these for pallet/forklift execution

### Empty movement, queue, charging, and control

```text
GO_SOMEWHERE       empty movement to a point
GO_CHARGING        move to charger
START_CHARGE       open/start charging relay or charge action
STOP_CHARGE        stop charging
GO_INSPECTION      inspection movement
GO_SCAN_CELL       scan cell
QUEUE_NEXT         queue to next point, often loaded shelf queue movement
QUEUE_INFIELD      enter grid center
QUEUE_OUTFIELD     leave grid
QUEUE_BACKTOFIELD  re-enter grid center
QUEUE_PREBACKTOFIELD pre-return-to-field queue movement
QUEUE_TURN         shelf/grid turn
ROBOT_TURN         robot body turn
TASK_CANCEL        cancel task instruction
ADJUST_MECHANISM_HEIGHT adjust mechanism height
RISE_BOARD         box robot board/rise action
```

`InstructionUtil.needSendPath(...)` says the no-path instruction set includes:

```text
QUEUE_TURN
RISE_BOARD
ROBOT_TURN
TASK_CANCEL
ADJUST_MECHANISM_HEIGHT
```

So these may be real executable instructions but not normal path-dispatch movement.

## Why GO_RETURN May Contain GO_DELIVERING

In runtime path splitting or inserted exeTasks, RMS may convert a loaded movement into `GO_DELIVERING` even when the business action is still `GO_RETURN`.

Support meaning:
- `GO_RETURN`: final segment should unload/return the object
- inserted or intermediate loaded route segment: use `GO_DELIVERING` / `GO_DELIVERING_BOX` / `GO_DELIVERING_PALLET` so the robot keeps carrying and does not unload yet

Code patterns:

Shelf:

```java
if (currInstr == INSTRUCTION.GO_DELIVERING || currInstr == INSTRUCTION.GO_RETURN) {
    return INSTRUCTION.GO_DELIVERING;
}
```

Box:

```java
if (currInstr == INSTRUCTION.GO_DELIVERING_BOX || currInstr == INSTRUCTION.GO_RETURN_BOX) {
    return INSTRUCTION.GO_DELIVERING_BOX;
}
```

Pallet:

```java
if (currInstr == INSTRUCTION.GO_DELIVERING_PALLET || currInstr == INSTRUCTION.GO_RETURN_PALLET) {
    return INSTRUCTION.GO_DELIVERING_PALLET;
}
```

Therefore, when logs show a `GO_RETURN` business/task flow plus `GO_DELIVERING` dispatch windows, do not call it inconsistent immediately. Check whether:
- the same `taskId` and `exeTaskId` continues
- the later route begins from the previous route endpoint
- final `GO_RETURN` or final completion appears later
- the robot remained loaded during the intermediate segment

## Practical Log Reading Rules

When analyzing a log:

1. Identify the field name first.

```text
taskAction=GO_RETURN       -> RCS task action
stageType=GO_RETURN        -> WTS or RTS stage depending on table/class
instruction=GO_RETURN      -> usually RCS executable instruction if near exeTask
InstructionCode.GO_RETURN  -> robot protocol command
task_sequence_id/commCount -> control instruction sequence, not an RMS task id
```

2. Anchor by ids.

Use this tuple whenever possible:

```text
warehouseJobId + robotJobId/jobId + taskId + exeTaskId + instruction + commCount
```

3. Separate business stage from route segment.

Example support wording:

`The business action is GO_RETURN, but the intermediate path window can be sent as GO_DELIVERING because the robot is still loaded and should not unload on that segment. GO_RETURN should appear at the final return/unload boundary or be reflected by the final exeTask completion.`

4. Do not count every `GO_*` as a new business task.

`GO_*` values may appear at API, WTS, RTS, RCS task, RCS exeTask, and robot protocol layers. A repeated or changed `GO_*` instruction can be only a route window or inserted exeTask, not a new warehouse job.

## Quick Lookup

| Value | Usually means | Common layer |
|---|---|---|
| `GO_FETCH` | business action/stage to fetch object | API/WTS/RTS/RCS action |
| `GO_FETCHING` | actual empty robot fetch/lift instruction | RCS exeTask/protocol |
| `GO_DELIVERING` | actual loaded movement without unload | RCS exeTask/protocol |
| `GO_RETURN` | return/unload business action or final executable return instruction | API/WTS/RTS/RCS/protocol, verify field |
| `GO_NEXT` | move/update target, often no load/unload action | API/WTS/RTS/RCS action |
| `GO_SOMEWHERE` | empty move to a point | RCS exeTask/protocol |
| `GO_SOMEWHERE_TO_STAY` | support/log wording for empty move to stay/wait; map to code context | RTS/RCS business convention |
| `QUEUE_*` | queue/grid/station movement | RCS exeTask/protocol |
| `_BOX` suffix | tote/box-specific executable instruction | RCS exeTask/protocol |
| `_PALLET` suffix | pallet/forklift-specific executable instruction | RCS exeTask/protocol |

## Common Pitfalls

- Do not say `GO_DELIVERING` is an API task instruction. API `TaskInstruction` has `GO_RETURN`, `GO_FETCH`, `GO_NEXT`, etc., but not `GO_DELIVERING`.
- Do not say `GO_RETURN` always means the robot is unloading at this exact log line. It depends on whether the field is business action or final executable instruction.
- Do not compare `TaskInstruction`, `WarehouseStageType`, `JobStageType`, `TaskAction`, and `INSTRUCTION` as if they are one enum.
- Do not infer a new RMS task only because robot control `task_sequence_id` advanced.
- In support output, explicitly name the layer: "API instruction", "WTS stage", "RTS job stage", "RCS task action", "RCS exeTask instruction", or "robot protocol instruction".

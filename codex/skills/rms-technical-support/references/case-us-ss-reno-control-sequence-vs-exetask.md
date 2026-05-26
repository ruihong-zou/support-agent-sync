# US SS RENO: control task_sequence_id is not one RMS exeTask

## Scope

Use this note when:
- the project is `US_SS_RENO`
- screenshots or control tables show consecutive `task_sequence_id` values such as `127352`, `127353`, `127354`
- the user says one sequence is still `Pathing` or `Processing`, but the next sequence already appears
- hardware or field feedback says RMS task state and control table state do not match
- the user asks whether every control sequence should have its own `complete` log before the next sequence is sent

## Central Example

- Robot: `1355416`
- Date: `2026-04-09`
- RMS backend version checked: `athena-release-5.7.10.25`
- Job: `55798213`
- Symptom: control/status screenshots made it look like task `127353` had not completed before `127354` started.

## Key Interpretation

Do not treat `task_sequence_id` / `commCount` as a one-to-one RMS business task or RMS exeTask id.

In this case:
- `127352` was the final control instruction sequence of the previous `GO_DELIVERING` exeTask.
- `127353` was the first dispatched route window of the new `GO_RETURN` exeTask.
- `127354` was the next dispatched route window inside the same `GO_RETURN` exeTask.

So the relationship is:

`jobId -> robot task -> exeTask -> multiple control instruction sequences / commCounts -> one final exeTask complete`

The visible symptom is a control-table interpretation mismatch. The actual RMS execution chain did not start a new business task before the previous business stage completed.

## Log Evidence Pattern

For this example, the correct timeline is:

1. `127352` completed normally.
   - `2026-04-09 06:20:19.707`
   - `handleCompletedExeTask`
   - `instruction:GO_DELIVERING`
   - `commCount:127352`

2. RMS switched to `GO_RETURN` and sent `127353`.
   - `2026-04-09 06:21:53.741`
   - same `jobId:55798213`
   - `exeTaskId:54883446`
   - route window begins at about `x=53.326, y=98.661` and reaches about `x=53.326, y=103.461`

3. RMS then sent `127354` as the next route window of the same `GO_RETURN` exeTask.
   - `2026-04-09 06:21:56.442`
   - same `jobId:55798213`
   - same `exeTaskId:54883446`
   - route starts from the previous window endpoint, about `x=53.326, y=103.461`, and continues to about `x=53.326, y=104.861`

4. The `GO_RETURN` exeTask completed later, not at `127353` or `127354`.
   - `2026-04-09 06:22:52.174`
   - `handleCompletedExeTask`
   - `instruction:GO_RETURN`
   - `commCount:127365`

Support conclusion:
- `127352 -> 127353` is a stage boundary: previous exeTask finished, next exeTask started.
- `127353 -> 127354` is not a stage boundary: it is rolling route dispatch within the same exeTask.

## Code Evidence Pattern

In `athena-release-5.7.10.25`:

- `RobotDispatchInstructionSendPollingTask.run(...)` loops normal robots and calls `sendDispatchInstructionInExecutingInHandler.sendInstruction(warehouse, whMap, robot, currTask, currExeTask)`.
- `AbstractMonitorExeTaskFinishHandler.isRobotCompletedTaskInstruction(...)` marks completion only when all of these are true:
  - `robot.isReceivedLastPath(exeTask)`
  - `robot.isPathAccomp()`
  - `robot.getTaskState() == TASK_STATE.COMPLETED`
- `AbstractMonitorExeTaskFinishHandler.handleCompletedExeTask(...)` sets the exeTask state to `COMPLETED` and logs:
  - `the robot informed that path and task completed`

Important limitation:
- In the downloaded `5.7.10.25` source package for this case, the referenced `SendDispatchInstructionInExecutingInHandler` class body was not present. Do not invent its internals from this source package.
- The conclusion above is still supported by the available polling code, completion code, and incident logs.

## How To Troubleshoot Similar Cases

1. Anchor on the robot id and the reported control `task_sequence_id`.
2. Search the RMS log for the same number as `commCount` or task instruction count.
3. Identify the surrounding `jobId`, `taskId`, and `exeTaskId`.
4. Compare whether consecutive sequence ids share the same `exeTaskId`.
5. If the next sequence starts from the previous route endpoint and has the same `exeTaskId`, treat it as rolling route dispatch.
6. Search for `handleCompletedExeTask` by `robotId`, `jobId`, and `exeTaskId`.
7. If final `handleCompletedExeTask` exists at a later commCount, the chain converged normally.
8. If final `handleCompletedExeTask` is missing after the last path was sent and physically completed, investigate callback/state convergence.

## Expected Complete Logs

Normal RMS execution should have `complete` evidence at the exeTask level, but not necessarily after every control sequence.

Do not require:
- `127353 complete` before `127354`

Do require:
- a later `handleCompletedExeTask` for the whole exeTask after the robot received the last path and reported task completion

Recommended wording:

`The visible mismatch is caused by reading control task_sequence_id as if it were RMS task_id or exeTaskId. 127353 and 127354 are consecutive control instruction windows in the same GO_RETURN exeTask. Complete is expected at the final exeTask boundary, not after every control sequence.`

## Recovery And Follow-Up

Temporary recovery:
- If the robot is currently stuck, first check whether the latest exeTask has a final complete log and whether the robot is still connected.
- If the final complete is missing but the robot physically finished, check callback reception and RMS state convergence before touching data.

Long-term fix:
- Improve support tooling or ticket templates to show `jobId`, RMS `taskId`, `exeTaskId`, and control `task_sequence_id/commCount` side by side.
- When coordinating with hardware, explicitly state that control sequence ids are dispatch instruction sequence numbers, not RMS business task lifecycle ids.

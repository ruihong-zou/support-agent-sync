# Case: FINISH Triggers Residual SELF_COMPENSATE GO_RETURN Stage

## When To Use

Use this case when all of the following are true:

- the user reports a container or box cannot move because it still has an unfinished task
- logs show an external or manual `FINISH` update for an executing `warehouseJob`
- RTS rewrites `FINISH` to `CANCEL`
- WTS creates a `SELF_COMPENSATE` `GO_RETURN` stage
- the parent `warehouseJob` becomes `COMPLETED`
- later WTS repeatedly logs `GO_RETURN checkBoxCanCreateAction is false` with `JobFinished`

This pattern is a state-convergence defect, not a simple "task still exists" symptom.

## Recognition Pattern

Typical evidence chain:

1. `RobotTaskUpdateRequestMsg` or similar update request contains:
   - `instruction = FINISH`
   - target `taskId = <warehouseJobId>`
2. `RobotJobFinishUpdateHandler` rewrites finish to cancel.
3. RTS sends WTS a canceled callback for the related `robotJob`.
4. `RsCompensateEventListener` / `RsCompensateHelper` creates a new `GO_RETURN` stage with:
   - `sourceType = SELF_COMPENSATE`
   - `stageStatus = NEW`
   - same parent `jobId`
5. The parent `warehouseJob` is updated to `COMPLETED`.
6. `RsGoReturnComposer` repeatedly rejects the new stage with `JobFinished`.
7. The container stays blocked by an unfinished stage in `containerToStagesView` or equivalent stage view.

Useful log keywords:

- `instruction\": \"FINISH\"`
- `mark the job need to be finished`
- `Received finish redirect to cancel`
- `jobPhase=CANCELED`
- `RsCompensateEventListener`
- `caller:addJobStage(RsCompensateHelper.java`
- `sourceType=SELF_COMPENSATE`
- `GO_RETURN checkBoxCanCreateAction is false`
- `errorMsg='JobFinished'`

## Expected Chain

Expected safe convergence:

`FINISH request -> RTS/WTS agree on final closure path -> if compensation GO_RETURN is created, parent job remains executable until GO_RETURN closes -> parent job completes -> container becomes movable`

## Actual Failure Chain

Observed failure pattern:

`FINISH request -> RTS rewrites FINISH to CANCEL -> WTS receives canceled callback -> WTS creates SELF_COMPENSATE GO_RETURN stage -> parent warehouseJob still becomes COMPLETED -> GO_RETURN stage remains NEW -> composer rejects it as JobFinished -> container stays blocked`

## Exact Break Point

The break point is not the repeated `JobFinished` log itself. That log is only the visible symptom.

The real break point is:

- WTS creates a compensation `GO_RETURN` stage for the same parent job
- but the parent `warehouseJob` is still allowed to finish before that compensation stage converges

This leaves:

- `parent job = COMPLETED`
- `compensation stage = NEW / unfinished`

That combination is logically inconsistent for later scheduling.

## Root Cause

Root cause is a WTS task state-convergence defect in the `FINISH -> CANCEL -> SELF_COMPENSATE GO_RETURN` branch.

An external or manual `FINISH` request can be the trigger, but the blocking residue happens because WTS does not safely converge:

- parent job completion
- compensation stage creation
- compensation stage closure / cleanup

If a compensation stage is created, the parent job should either:

1. stay executable until the compensation stage finishes, or
2. complete only after forcing that compensation stage into a final terminal state

Current behavior can leave an orphan `GO_RETURN` stage that is impossible to compose.

## Recovery

Temporary recovery is to manually cancel or terminal the residual unfinished stage for the affected container, for example by scanning the container-to-stage view and canceling all unfinished stages for that container.

After recovery, verify:

- no unfinished stage remains for the container
- no repeated `GO_RETURN ... JobFinished` log remains for that job/stage
- a new move task can be created successfully

## Long-Term Fix

Recommended fix order:

1. Main fix: guard parent job completion when a new `SELF_COMPENSATE GO_RETURN` stage has just been created.
2. Secondary fix: make compensation-stage creation idempotent for the same `jobId + boxCode`.
3. Secondary fix: if a `SELF_COMPENSATE GO_RETURN` stage exists and the parent job is already finished, auto-clean it into a final state instead of logging forever.
4. Optional upstream hardening: validate whether external/manual `FINISH` is allowed for the current executing state before driving WTS closure.

## Code Anchors

The exact class names may vary by project version, but this pattern usually involves:

- `RobotJobFinishUpdateHandler`
- `RobotJobCancelUpdateHandler`
- `RsCompensateEventListener`
- `RsCompensateHelper`
- `RsGoReturnComposer`
- `AbstractStageComposer.checkBoxCanCreateAction`

## Future Recognition Rule

If the user says:

- "container can be removed and added back, but still cannot move"
- "system says container still has unfinished task"
- "GO_RETURN keeps printing JobFinished"
- "SELF_COMPENSATE stage remains NEW after FINISH"

then immediately check for this exact branch before spending time on generic movement/path/resource analysis.

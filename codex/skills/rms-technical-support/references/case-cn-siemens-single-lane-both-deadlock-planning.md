# CN Siemens: deadlock planner and dispatch used different single-lane query modes

## Scope

Use this note when:
- a robot is stuck after deadlock resolution or realtime replanning
- logs mention single-lane constraints, `PATH_NOT_CHANGED`, `PATH_NOT_BETTER`, `PATH_NOT_CONNECTED`, `WAIT_TIME_STEP_TOO_LONG`, or failed deadlock resolution
- the discussion involves empty-car vs loaded-car path modes
- a direction appears selectable during deadlock planning but cannot execute during normal dispatch
- map single-lane rules include `pathMode=BOTH`, `LOAD`, or `UNLOAD`

## Central Example

Project:
- `CN_上海西门子`

Incident:
- after a version upgrade, multiple robots entered one box lane and formed a deadlock
- representative robots: `5341010`, `5341083`, `5355432`
- representative tasks: `38812578`, `38813584`, `38813576`, `38813579`, `38813600`

Observed symptom:
- deadlock handling or replanning believed a certain avoidance direction could be used
- later dispatch execution could not actually move in that direction
- UI/logs showed repeated replan failure rather than a clean automatic recovery

## Final Confirmed Conclusion

This issue is not primarily that empty robots and loaded robots have very different physical paths.

The core issue is that the earlier deadlock-resolution logic queried single-lane restrictions with a different mode than normal dispatch.

Single-lane rules themselves are not meant to distinguish empty vs loaded robot state for this case. They should be judged consistently by the `BOTH` rule. The old deadlock planner may have queried by empty or loaded type, so it did not hit the configured single-lane restriction and incorrectly believed a certain avoidance direction was available.

When the planned avoidance task reached normal dispatch, dispatch checked the same direction using the `BOTH` rule and found that the direction violated the single-lane constraint. Therefore the avoidance task could not execute.

After changing deadlock planning to query single-lane rules uniformly as `BOTH`, the planning-time judgment and dispatch-time execution judgment use the same standard, so the planner no longer selects a direction that dispatch will later reject.

## Expected Logic

For deadlock resolution involving single-lane sections:

`deadlock candidate direction -> query single-lane restriction -> choose avoidance direction -> dispatch executes the direction`

The query mode must be consistent across planning and execution:

`deadlock planning single-lane check == normal dispatch single-lane check == BOTH`

## Broken Logic Pattern

Old behavior:

`deadlock planning checks by empty/load mode -> single-lane BOTH rule is missed -> avoidance direction is considered available -> dispatch checks BOTH -> dispatch rejects the direction -> task cannot execute -> robot remains stuck or keeps replanning`

This creates an apparent contradiction:
- planner says the route is available
- dispatch refuses to execute it

The contradiction comes from inconsistent rule-query scope, not from the robot suddenly changing physical capability.

## Support Wording

Use this wording when explaining the issue externally:

`This is not because empty and loaded robots naturally have a very different path in this lane. The confirmed problem is that the deadlock-resolution path check and the normal dispatch path check used inconsistent single-lane query modes. The single-lane rule should be treated as BOTH in this scenario. The old deadlock logic may query by empty/load mode and miss the BOTH restriction, so it chooses an avoidance direction that dispatch later rejects. The fix is to make deadlock planning and dispatch execution both query the single-lane rule using BOTH.`

Chinese wording:

`这个问题不是空载车和负载车本身路径差异很大导致的。根因是之前解死锁逻辑在查询单行道限制时，查询口径和正常调度不一致。单行道规则本身在这个场景下不区分空载/负载，应该统一按 BOTH 类型判断。旧逻辑可能按空载或负载类型去查，导致没有命中 BOTH 单行道限制，误以为某个避让方向可走；但实际调度执行时又按 BOTH 规则校验，发现该方向违反单行道限制，所以任务无法执行。统一成 BOTH 后，解死锁规划和调度执行的判断口径一致。`

## Evidence Pattern To Look For

Useful log/config clues:
- deadlock or replan trigger: `TRY_SOLVE_DEADLOCK`, `TRY_RESOLVE_DEADLOCK`, `WAIT_TIME_STEP_TOO_LONG`, `DISPATCH_TIMEOUT`
- failed planning result: `PATH_NOT_CHANGED`, `PATH_NOT_BETTER`, `PATH_NOT_CONNECTED`
- single-lane blocking clue: `BLOCK_BY_SINGLE_LANE`
- map rule clue: `SINGLE_LANE`, `Exclusive`, `NO_THROUGH_ROAD`, `pathMode=BOTH`
- mismatch clue: planning appears to select a direction, but dispatch or later resource validation rejects it

Do not stop at "empty/load path differs" unless the map and dispatch evidence prove a real physical route difference. First check whether planning and dispatch used the same single-lane query mode.

## Recovery And Fix

Temporary recovery:
- manually move one robot only after confirming load state, active task ownership, lane occupancy, and safe direction
- avoid repeatedly issuing normal replans if the selected avoidance direction will be rejected by dispatch

Long-term fix:
- make deadlock-resolution single-lane checks use `BOTH` consistently with dispatch
- add regression tests where deadlock planning proposes an avoidance direction across a `pathMode=BOTH` single-lane section
- verify that the chosen avoidance direction can pass both planner validation and dispatch validation
- when map has split single-lane zones, also verify whether the middle cells are protected by the intended lane rule

## Verification

A fix is verified when:
1. deadlock planning no longer selects an avoidance direction that violates `BOTH` single-lane rules
2. the same candidate direction has the same allowed/blocked result in planning and dispatch
3. logs no longer show a cycle of "deadlock plan selected / dispatch rejected / repeated replan failure" for the same lane
4. repeated multi-robot tests in the affected box lane either prevent illegal entry or produce an executable avoidance move


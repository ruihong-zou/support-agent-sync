# Lockport Case: Charging Tasks Down-Pressed To The `107.061` Corridor

Project:
- `SS_Lockport`

Question:
- why did charging jobs `191893508` and `191893547` end up around `16651005` and `16751005`
- from replay or static map view, those cells look off-route for charging

Core conclusion:
- `16651005` and `16751005` were not the charging destination cells
- they were dynamic detour or wait cells introduced by realtime re-planning
- the planner first moved both robots on the `108.461` layer, then pressed them one layer downward to `107.061` when local progress on the upper layer stopped
- in this case, `107.061` behaved like a local bypass or waiting corridor below the main `108.461` route

## Direct trigger by robot

### `1341917` / `191893508`

Precise answer:
- the robot was first moving on the `108.461` layer
- then `DISPATCH_TIMEOUT` caused the planner to change the route from `16751015` down to `16751005`
- after it was already on `107.061`, the planner kept it there and later advanced it toward `16651005`

Evidence:
- robot already moving toward `16651015` on the upper layer: [athena-2026-04-07-07-05.log:24477](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:24477)
- first down-press to `16751005` happened because `DISPATCH_TIMEOUT` changed the route to `143.324 108.461 -> 143.324 107.061`: [athena-2026-04-07-07-05.log:131166](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:131166)
- actual dispatch to `16751005`: [athena-2026-04-07-07-05.log:131210](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:131210)
- later the robot was already on the lower `107.061` layer and dispatched toward `16651005`: [athena-2026-04-07-07-05.log:172720](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:172720)
- once on the lower layer, the planner continued to re-plan there because of `WAIT_TIME_STEP_TOO_LONG`, `DETECTION_DEADLOCK`, `DISPATCH_TIMEOUT`, `EXCEPTION_FOR_NEXT_WAITROBOT`, and `THROUGH_DETOURS_CELL`: [athena-2026-04-07-07-05.log:172706](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:172706) [athena-2026-04-07-07-05.log:181572](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:181572)

Interpretation:
- `1341917` was the first one forced down into the lower corridor
- this was not because the charging destination changed
- it was because the upper-layer dispatch could not keep progressing, so the planner attempted a one-cell downward bypass

### `1341474` / `191893547`

Precise answer:
- the robot was also moving on the upper `108.461` layer
- at that time, the dispatch already showed a wait relation to `1341917`
- then `EXCEPTION_FOR_WAITROBOT` caused the planner to change the route from `16751015` down to `16751005`

Evidence:
- while heading on the upper layer, dispatch already showed `alloc:6,[1341917]`, which means `1341917` was already affecting this segment: [athena-2026-04-07-07-05.log:136423](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:136423)
- the planner then changed the route to `143.324 108.461 -> 143.324 107.061` because `planReason:EXCEPTION_FOR_WAITROBOT`: [athena-2026-04-07-07-05.log:180278](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:180278)
- actual dispatch to `16751005`: [athena-2026-04-07-07-05.log:180305](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:180305)
- once on `16751005`, subsequent replans continued there with `THROUGH_DETOURS_CELL`, `DETECTION_DEADLOCK`, and `WAIT_TIME_STEP_TOO_LONG`: [athena-2026-04-07-07-05.log:616017](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:616017) [athena-2026-04-07-07-05.log:622180](/D:/LOGS/RMS_SUPPORT/ISSUES/US_LOCKPORT_问题1/00_inbox/athena-2026-04-07-07-05.log:622180)

Interpretation:
- `1341474` was not independently choosing that lower lane
- it was pulled into the same lower bypass pattern after `1341917` had already created a wait-robot conflict on the upper layer

## Root cause summary

Most precise support statement:
- `1341917` was first pressed from the `108.461` layer down to `107.061` because of `DISPATCH_TIMEOUT`
- `1341474` later reached the same upper layer, but because `1341917` was already affecting that segment, it was pressed down to `107.061` because of `EXCEPTION_FOR_WAITROBOT`
- after both robots entered the lower corridor, the planner kept trying to recover from there instead of escaping that local area, which led to long repeated failures and eventually task cancel

This is more precise than saying:
- "the map was wrong"
- "the destination was wrong"
- "the robots randomly ran into those cells"

## Support rule

When the user asks:
- "why did a task plan to this strange cell"
- "why did the route go to a place that looks not on the shortest path"

do not start from the final stuck cell only.

Instead:
1. find the first upper-layer cell before the abnormal lower cell
2. find the first `re-plan succeeded` line that introduces the lower-layer cell
3. use the `planReason` on that line as the direct trigger
4. then confirm it with the following `DispatchInstrSender`

In this case:
- `1341917`: `16651015/16751015 upper layer -> 16751005 lower layer`, direct trigger `DISPATCH_TIMEOUT`
- `1341474`: `16751015 upper layer -> 16751005 lower layer`, direct trigger `EXCEPTION_FOR_WAITROBOT`



# Case: LPP PDK RMS 5.8.8.41 Return Planning Failure at No-Turn Point

Case type:
- closed project conclusion
- map/config planning constraint
- support-agent recognition pattern

Project and scope:
- project: `LPP PDK`
- RMS version: `5.8.8.41`
- symptom: robot briefly failed planning during return
- key cell: `16901720`
- confirmed by: field/R&D follow-up

## Final Conclusion

During robot return, RMS briefly reported path planning failure. Replay-visible robot occupancy was not necessarily the factor that affected planning. In this case, `obstacles=null` in the log is reasonable and should not be treated as proof that the planning log is contradictory.

The issue is more consistent with temporary path disconnection caused by map/config constraints.

Confirmed map/config break point:
- cell `16901720` had a no-turn point enabled
- the corresponding cache position should be configured as locked
- close the no-turn point, then update/reload the map to restore the path

## Map Evidence Pattern

The downloaded DXF map can contain the no-turn evidence. For this case, searching the DXF for `16901720` showed the `MapCell` extension:

```text
"CELL_CODE":"16901720"
"ROBOT_TYPE":"P"
"turnLock":false
"turnLockBefore":false
"functions":{"NOT_ALLOW_TURN_CELL":{"RobotTypes":"P40,P40-V2"}}
```

Important support lesson:
- do not check only `turnLock` / `turnLockBefore`
- no-turn may be represented under `EXTENSION.functions.NOT_ALLOW_TURN_CELL`
- if the UI/replay does not show the no-turn point, inspect the raw map/config extension fields

## Supplement: Station 51 Task 399678161

Additional production evidence from the same LPP PDK pattern:

- local time: `2026-05-18 06:53:42`
- station: `51`
- robot: `1558817`
- warehouse job: `399678160`
- robot job: `399678161`
- task: `146435639`
- exeTask: `233710391`
- action/instruction: `GO_RETURN` / `GO_LIFT_BOX`
- start cell: `16902120`
- destination cell/lattice: `16951720` / `1695172001`
- box: `E000210740`
- UI/detail symptom: `12006 / PATH_PLAN`, sometimes displayed as `At this time, the path resources are being occupied by other robots` / `路径资源正被其他机器人占据`

Support conclusion for this task:

- do not answer "which robot occupied it" from the `12006` UI text alone
- in this task, there is no evidence of an occupying robot for `1558817`
- the direct planner line is `obstacles:null, failedReason:PATH_NOT_CONNECTED`
- the later `12006` is the monitor/front-end fault category for path planning failure, not proof that another robot occupied the route
- the selected destination lattice `1695172001` was claimed by the same robot/job (`ClaimInfo{rId=1558817, jIds=[399678161]}`), so that line is a self-claim, not an external blocker

Evidence chain to recognize this case quickly:

```text
06:53:42.031  GoReturnMatchOnlyDestStrategy allocated lattice 1695172001 to rId=1558817, jId=399678161
06:53:42.032  1695172001 preOccupied by RTS with ClaimInfo{rId=1558817, jIds=[399678161], boxCode='E000210740'}
06:53:42.037  add exeTask 233710391, GO_LIFT_BOX, start 16902120, endpoint 16951720
06:53:42.193  first plan failed, obstacles:null, failedReason:PATH_NOT_CONNECTED
06:53:42.578  FaultContainer added 12006 / PATH_PLAN to robot 1558817
06:53:49.141  nearby robot 1554598 waits for 1558817, waitForRobotIds=[1558817]
06:53:49.154  robot 1558817 remains at 16902120 with faultCodes=[12006]
06:54:38.678  removing robot 1558817 releases 1695172001 and recycles the job
```

Interpretation rule:

- if the affected robot's own planning failure has `obstacles:null` and `failedReason:PATH_NOT_CONNECTED`, treat the break point as topology/config/connectivity until contrary evidence appears
- a real occupying robot should be visible in fields such as `obstacleRobotIds`, `waitForRobotIds`, `waitRobots`, `OCCUPIED`, or a path-dispatch snapshot attached to the affected robot's current exeTask
- if a nearby robot has `waitForRobotIds=[affectedRobot]`, the relationship is inverted: the affected robot is blocking that nearby robot, not being blocked by it
- for station 51, check the route from `16902120` to `16951720`, and especially the raw map/config around `16901720` where `functions.NOT_ALLOW_TURN_CELL` may make the route temporarily disconnected

## Recognition Rule

Use this case when:
- project is `LPP PDK`, or RMS version is around `5.8.8.41`
- symptom is return-to-cache / return-to-storage planning failure
- the user asks which robot occupied the path for `12006`, but the planner line has `obstacles:null`
- the UI/detail says the path resources are occupied by other robots, while backend planning says `PATH_NOT_CONNECTED`
- replay shows possible robot occupancy but planner logs have `obstacles=null`
- a suspicious cell is near `16901720`
- map visual inspection did not show no-turn, but the raw map file may still have `NOT_ALLOW_TURN_CELL`

## Recovery

1. Set the corresponding cache position to locked.
2. Close the no-turn point at/around `16901720`.
3. Update or reload the map according to site process.
4. Reproduce the return path and confirm planning no longer fails at the same segment.

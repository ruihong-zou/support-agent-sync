# Pattern Note: notificationRobotBlocked but replay shows no obvious envelope occupancy

Use this note when logs repeatedly show:
- `notificationRobotBlocked`
- `tryToMoveObsRobot`
- real-time path planning failure or repeated replanning

but replay does not show an obvious physical blocking envelope on site.

## Core Judgment

The visible symptom is repeated `notificationRobotBlocked`, but the actual break point is not always a real on-site physical blocker.

If replay does not show abnormal envelope occupancy, prefer these hypotheses first:
- planner-side invisible occupancy
- validator-generated `disableArea`
- space-time reservation conflict
- turn-cell / lane / reserve-table restriction not visible in replay
- planner state mismatch between real-time calculation and replay rendering

Do not conclude "no blocker exists" only because replay looks clear.

## What The Logs Usually Show

Typical chain:
1. `AbstractPathPlanDecisionStrategy` logs `notificationRobotBlocked`
2. `GenerateGoRestTaskForObstacleRobotMessageConsumer` starts moving obstacle robots
3. `P40RobotFindRestCellByMapGrid` or similar component finds a rest cell for the obstacle robot
4. RMS allocates a `GO_SOMEWHERE_TO_STAY` job to that obstacle robot
5. the obstacle robot receives task / exeTask / dispatch and actually moves

This means the planner did not merely print a warning. It believed a blocker relationship existed strongly enough to trigger obstacle handling.

## Repeated Window Pattern

When the same issue continues after the reported start time, compress the evidence into a repeated chain instead of treating each line as an unrelated event:

`blocked robot -> notificationRobotBlocked -> try move obstacle robots -> findRestCell -> GO_SOMEWHERE_TO_STAY -> actual dispatch`

If this chain appears again and again for different blocked robots, the issue is usually systemic planner-side blocker judgment, not a one-off robot communication miss.

Also check whether:
- the same obstacle robot id keeps reappearing
- the same obstacle cluster is repeatedly selected
- RMS keeps generating obstacle move tasks but replay still looks visually clear

This combination is strong evidence for invisible occupancy, planner reservation, validator-generated blocked area, or replay/planner mismatch.

## Evidence To Prioritize

### 1. blocker and obstacle chain

Look for:
- `notificationRobotBlocked`
- `obstacleRobotIds`
- `try move obstacle robots`
- `findRestCell`
- `caller=tryToMoveObsRobot_obsRobotMsgConsumer_3`

If these are present, the issue is more than a superficial warning.

### 2. planner-side failure details in robot snapshots

Look for snapshot fields such as:
- `failedSeg={(..., UpLimitIndexValidator)...}`
- `failedSeg={(..., SpaceTimeReserveTableValidator)...}`
- `failedSeg={(..., CoverAreaValidator)...}`
- `disableArea=POLYGON (...)`
- `pdm=(..., OVER_UPPER_LIMIT_DISTANCE)`
- `pdm=(..., NOT_ARRIVED_TURN_CELL)`
- `pdm=(..., OCCUPIED)`
- `waitCells=...`

These often explain why replay appears clear:
- the planner may be blocking on logical reserve area or validator-generated geometry
- replay may not render those internal restrictions the same way

## Support Interpretation

When replay shows no abnormal package or envelope occupancy, but the logs show the pattern above, describe it as:

`The visible symptom is repeated notificationRobotBlocked, but replay does not show a real physical blocking envelope. The logs indicate planner-side obstacle judgment and invisible occupancy or validator constraints rather than a simple on-site package obstruction.`

## Example Learned From Logs

Project context:
- `UK_GOOD`

Observed pattern:
- user-confirmed conclusion for this project is still this pattern:
  - real-time path planning failure
  - `notificationRobotBlocked`
  - replay does not show abnormal envelope occupancy
- the relevant window is the `16:00` logs, not the earlier mismatched hour window
- blocked robot logs `notificationRobotBlocked`
- obstacle robot is immediately assigned `GO_SOMEWHERE_TO_STAY`
- obstacle robot actually receives dispatch and moves
- snapshots show planner-side fields like `failedSeg`, `disableArea`, `UpLimitIndexValidator`, `SpaceTimeReserveTableValidator`, `NOT_ARRIVED_TURN_CELL`, or `OVER_UPPER_LIMIT_DISTANCE`
- after `16:00`, this is not a single occurrence; the same pattern repeats many times in the same log window and affects multiple blocked robots

Representative evidence from the `16:00` window:
- `16:00:00` blocked robot `1553892` logs `notificationRobotBlocked`, obstacle `[1555873]`, then RMS immediately tries to move the obstacle robot and later actually dispatches it:
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:64`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:66`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:141`
- `16:00:03` blocked robot `1555552` logs `notificationRobotBlocked`, obstacle `[1555585]`; RMS finds a rest cell, assigns `GO_SOMEWHERE_TO_STAY`, and actually sends `DispatchInstrSender`:
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6743`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6744`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6773`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6779`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:7165`
- in the same `16:00:03` burst, multiple other blocked robots also hit the same pattern, for example:
  - `1553245 -> [1555515]`
  - `5455193 -> [5455009]`
  - `1554583 -> [1555943]`
  - see `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6790`
  - see `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6792`
  - see `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6793`
  - and the corresponding `try move obstacle robots` lines at:
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6796`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6797`
  - `/D:/LOGS/RMS_SUPPORT/ISSUES/UK_GOOD_问题2/01_logs/athena-2026-04-01-16-01.log:6800`

This supports the interpretation that the block may be real to the planner even if replay does not show a visible abnormal envelope.

Correction note:
- if later exploratory analysis suggests another explanation, but the user explicitly confirms that the actual case conclusion remains `notificationRobotBlocked + replay without visible abnormal envelope occupancy`, treat the user-confirmed conclusion as authoritative and discard the conflicting branch

## Temporary Recovery

If business is impacted:
- move or clear the repeatedly identified obstacle robot if safe
- confirm whether the newly created `GO_SOMEWHERE_TO_STAY` task actually executes
- if the same blocker relation repeats, consider clearing stale planner/resource state or reinitializing the affected robot/task chain

## Long-Term Follow-Up

If recurring:
- compare replay rendering against planner `disableArea` and reservation logic
- inspect whether validator-driven blocked areas are exposed in the visualization
- verify robot position, angle, and envelope model consistency between live planning and replay
- inspect stale reserve-table or lane occupancy state

## Reuse Rule

Reuse this pattern when:
- user says replay shows no blocking object
- logs repeatedly show `notificationRobotBlocked`
- obstacle move tasks are generated anyway
- planner snapshots include validator failures or `disableArea`



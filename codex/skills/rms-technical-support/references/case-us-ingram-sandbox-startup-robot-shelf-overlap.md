# US Ingram Sandbox Startup Robot/Shelf Overlap

## Scope

Use this note when a sandbox or simulator environment shows multiple robots/shelves overlapped on the RMS map, robots turn red/abnormal after startup, and rebooting or rejoining a single robot does not clear the state.

Project case:

- Project: `US_Ingram`
- Issue: `Sandbox环境机器人重叠_P260520-0002`
- Main robots: `111123`, `111120`, `111114`, `111111`, `111116`
- Symptom time: `2026-05-19 13:40-13:50` local project log time

## Confirmed Symptom Pattern

The overlap can appear as several loaded robots stopped at the same station-side cell. In this case, station `8` showed four delivering robots at the same cell:

- `111111`
- `111114`
- `111120`
- `111123`

Log pattern:

- `station:[id=8 ... waitCellNumber=0 ... deliveringRobotSize=4], deliveringRobotIds=[111120, 111111, 111114, 111123]`
- Robot snapshots show the same location cell `01050675` / approximate coordinate `(9.916, 76.43)`.
- Affected robots may carry fault codes such as `12011`.
- `sendDelay` can become very large after the stuck state persists or after service restart.

## Root Cause

The confirmed field conclusion is that the overlap was already present during startup: the shelf positions and robot positions restored into RMS/simulator were already inconsistent or overlapping.

RMS then continued or restored unfinished tasks against that bad initial state. In this case, `robot.task.globalRestoreMode=ha` and `system.forcedTask.enabledAutoRecoverDispatching=true` were active, so service restart did not clean task/runtime state. Restarting one robot simulator, removing/rejoining a robot, or cancelling only one robot task did not remove the complete overlap chain.

The station layer amplified the visible symptom because station `8` had no effective waiting queue in the runtime snapshot (`waitCellNumber=0`, `queuingRobotIds=[]`) while multiple delivering robots were still considered active for that station.

## Recovery

The successful field recovery was:

1. Cancel the related shelf/robot tasks for the overlapped robots and shelves.
2. Remove and rejoin the affected robots.
3. Restart the affected robots.
4. Update the overlapped shelf positions so shelves and robot carrying states no longer occupy the same map position.

If server sudo access is unavailable because the sudo password is incorrect, the recommended customer-side recovery is:

1. Ensure shelves are back at their home/original positions.
2. Restart WMS.
3. Restart RMS.
4. Restart the robot simulator.

This sequence is intended to rebuild WMS/RMS/simulator state from a clean physical/logical baseline instead of restoring the already-overlapped state again.

## Verification

After recovery, verify:

- No affected robot remains at the same `location` cell as another loaded robot.
- Station `8` or the affected station no longer shows a stale multi-robot `deliveringRobotIds` list for the same physical endpoint.
- Affected robot task/exeTask records are not still `EXECUTING` for the cancelled overlap jobs.
- Robot and shelf map positions are consistent after simulator restart.

## Future Recognition Rule

When a sandbox overlap persists after robot restart and rejoin, do not treat it as a single robot fault first. Check startup restored robot/shelf positions, HA/global task restore mode, unfinished robot task/exeTask records, and station delivering state. If positions are already overlapped at startup, recover by clearing tasks and correcting shelf/robot positions before restarting services or simulators.
